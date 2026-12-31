//! Modern IAF's training scoring (modern-iaf/docs/training.md): a recorded flight (the blackbox JSONL,
//! docs/blackbox.schema.json) scored against a training mission (`modern-iaf/data/missions/<id>.json`, its
//! `"training"` rules) into a debrief record with English and Hebrew strings keyed by id.
//!
//! - every mission: a crash, any damage or the wheels off the pavement fails it at once (the recorder's `crash`, `hit`
//!   and `surface` events; the game's live check is `Watch`);
//! - start-up (`"kind": "startup"`): pass when the engine reaches idle with the avionics up within the time budget;
//! - take-off (`"kind": "takeoff"`): pass when airborne with the gear up on the runway heading ± the tolerance, from
//!   the mission's runway, with no runway excursion, within the time budget;
//! - weapons range (`"kind": "range"`): pass once the player has shot down `air_kills` of the range's drones and
//!   destroyed `ground_kills` of its ground targets (the recorder's `kill` events, air or ground) within the time
//!   budget.
//!
//! The record keeps every number; the rules' `goals` name the few the debrief sheet shows.
//!
//! Positions: the recorder logs scene metres (x east, z south) from the terrain's origin; the scorer turns them into
//! the engine frame (origin.x + x, origin.y − z) and the airbase file's runway ends into the same frame, UTM 36N, as
//! the mission compiler places them (`sim.rs place`), so headings compare with the recorded ones directly.

use anyhow::{Context, Result, bail, ensure};
use serde_json::{Map, Value, json};

use crate::calls::{FINAL_CROSS_M, FINAL_DEG, FINAL_M, INITIAL_CROSS_M, INITIAL_M, LEG_DEG, STOPPED_KT};
use crate::combat_log;
use crate::course::{self, Grade, LessonGrade, Limit, Standard};
use crate::sim;
use crate::sim_bases::{self, Base};
use iaf_flight::sixdof::failures::Failure;

// --- Why a flight fails ----------------------------------------------------------------------------------------------

macro_rules! whys {
    ($($(#[$doc:meta])* $name:ident = $id:literal,)*) => {
        /// Why a training flight ended without a pass: every rule that fails one, by its fixed id (the debrief's string
        /// id, STRINGS). A rule's reason is a `Why`, so a new rule needs a name here, and the test
        /// `every_reason_has_its_name` then asks for it in telemetry's schema (telemetry-plan.md §2.3).
        #[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
        pub enum Why {
            $($(#[$doc])* $name,)*
        }

        impl Why {
            pub const ALL: &[Why] = &[$(Why::$name,)*];

            pub fn id(self) -> &'static str {
                match self {
                    $(Why::$name => $id,)*
                }
            }
        }
    };
}

whys! {
    NoStart = "no_start",
    OverTime = "over_time",
    NoLiftoff = "no_liftoff",
    Ejected = "ejected",
    Crash = "crash",
    Damage = "damage",
    OffPavement = "off_pavement",
    NotDone = "not_done",
    LessonNotDone = "lesson_not_done",
    ItemUnsat = "item_unsat",
    NoPower = "no_power",
    JfsSwitch = "jfs_switch",
    JfsAccumulator = "jfs_accumulator",
    HotStart = "hot_start",
    NoRotation = "no_rotation",
    NoFuel = "no_fuel",
    Shutdown = "shutdown",
    StarterHigh = "starter_high",
    NoIpp = "no_ipp",
    IppNotReady = "ipp_not_ready",
    AvionicsEarly = "avionics_early",
    InsNoPower = "ins_no_power",
    SkipMainPower = "skip_main_power",
    SkipStarter = "skip_starter",
    SkipEngine = "skip_engine",
    SkipAvionics = "skip_avionics",
    SkipIns = "skip_ins",
    SkipCanopy = "skip_canopy",
    SkipItem = "skip_item",
    WrongRunway = "wrong_runway",
    Excursion = "excursion",
    GearDown = "gear_down",
    OffHeading = "off_heading",
    ShortAirKills = "short_air_kills",
    ShortGroundKills = "short_ground_kills",
    NoStartClearance = "no_start_clearance",
    NoTaxiClearance = "no_taxi_clearance",
    NoRunwayClearance = "no_runway_clearance",
    NoTakeoffClearance = "no_takeoff_clearance",
    /// The run could not be scored (`SCORE_TRIES`; its line is the front end's string).
    NoScore = "no_score",
    /// Telemetry's only (`Why::sent`), no rule: the jet shot down.
    ShotDown = "shot_down",
    /// Telemetry's only, no rule: the player ended the flight with nothing failed.
    Left = "left",
}

impl PartialEq<&str> for Why {
    fn eq(&self, id: &&str) -> bool {
        self.id() == *id
    }
}

/// How a training flight ended, beside its debrief record (`Why::sent`).
#[derive(Debug, Clone, Copy, Default)]
pub struct Ended {
    /// The player ended it with nothing failed.
    pub left: bool,
    pub ejected: bool,
    pub crashed: bool,
    /// Destroyed by a hit.
    pub shot_down: bool,
}

impl Why {
    pub fn of(id: &str) -> Option<Why> {
        Why::ALL.iter().copied().find(|w| w.id() == id)
    }

    /// What telemetry says of a flight's debrief record `d` (`Debrief::to_json`) and its end: the rule that failed it
    /// first and, for an item graded Unsatisfactory, the first such item's id (course.json). None for a pass.
    pub fn sent(d: &Value, end: Ended) -> Option<(Why, Option<&str>)> {
        if d["pass"] == true {
            return None;
        }
        let lost = if end.ejected {
            Why::Ejected
        } else if end.shot_down {
            Why::ShotDown
        } else if end.crashed {
            Why::Crash
        } else {
            Why::Left
        };
        let why = match d["reasons"][0].as_str().and_then(Why::of) {
            Some(Why::Damage) if end.shot_down => Why::ShotDown,
            Some(w) if !end.left => w,
            _ => lost,
        };
        let unsat =
            || d["graded"].as_array()?.iter().find(|g| g["grade"] == Grade::Unsatisfactory.id())?["id"].as_str();
        Some((why, if why == Why::ItemUnsat { unsat() } else { None }))
    }
}

/// The flight model's ground start: the RPM winds up from 0 at 15 %/s to the 60 % idle (docs/flight-model.md
/// §10.2), so idle comes 4 s after the engine starts. Used while the recorder has no RPM column.
const IDLE_WINDUP_S: f64 = 60.0 / 15.0;
/// The model's idle RPM, % (docs/flight-model.md §10.2), for a recording with an "rpm" column.
pub(crate) const IDLE_RPM: f64 = 60.0;
/// The take-off roll starts at the slowest point before the jet last passes this speed ahead of the lift-off
/// (inferred: above taxi speed).
const ROLL_START_KT: f64 = 30.0;
/// A lift-off holds the jet off the ground this long (inferred: longer than a bump while taxiing).
const LIFTOFF_HOLD_S: f64 = 1.0;
/// Rotation: the first moment of the roll the pitch is this much above the pitch at the roll's start (inferred).
const ROTATION_PITCH_DEG: f64 = 2.0;
/// A lift-off this far from the reference speed is marked on the sheet (kt, inferred: the reference table's own
/// step between weights).
const LIFTOFF_WARN_KT: f64 = 10.0;
/// The "Next time" tip's rotation: this far below the reference take-off speed (kt, inferred: the nose comes up over
/// the last seconds of the roll).
const ROTATE_BEFORE_KT: f64 = 10.0;
/// A throttle step smaller than this between two samples is noise, not a movement.
const THROTTLE_STEP: f64 = 0.005;
/// The engine is being started once its RPM is this high (%): the starter cranks it from 0 (inferred: a cold engine
/// reads 0, the JFS cranks it to 20 %).
pub const ENGINE_TURNING_RPM: f64 = 5.0;
/// The jet has left its parking spot once its centre is this far from where it stood at the start (m, inferred: two
/// thirds of an F-16's length, far more than brake creep or the jolt of the engine start).
pub const TAXI_MOVED_M: f64 = 10.0;
/// A lesson's jet has left its spot without clearance once it is this far from it (m). The jet rolls at idle with the
/// brake off, 30 m in about 8 s: twice that leaves the time to hear the instructor's call and find the brake.
pub const LESSON_MOVED_M: f64 = 60.0;
/// The reasons the instructor warns of in a lesson that forgives, each with the id of its call (lessons/ground.json).
pub const WARNINGS: [(Why, &str); 2] =
    [(Why::NoStartClearance, "early_start"), (Why::NoTaxiClearance, "rolling_early")];
/// Such a fail comes at the earliest this long after its warning has been heard out, s: the time to act on it.
pub const WARNED_S: f64 = 5.0;
/// Lined up on a runway: the jet's heading within this of the runway end's (deg, inferred: a jet turning onto it
/// from a taxiway at 90° is not yet lined up; a backtrack on it is).
pub const LINED_UP_DEG: f64 = 30.0;

// --- Strings ----------------------------------------------------------------------------------------------------------

/// Every debrief string: (id, English, Hebrew).
const STRINGS: &[(&str, &str, &str)] = &[
    ("pass", "Pass", "עבר"),
    ("fail", "Fail", "נכשל"),
    ("grade_unsat", "Unsatisfactory", "לא מספק"),
    ("grade_below", "Below average", "מתחת לממוצע"),
    ("grade_average", "Average", "ממוצע"),
    ("grade_above", "Above average", "מעל לממוצע"),
    ("lesson_unsat", "Unsatisfactory", "לא מספק"),
    ("lesson_marginal", "Marginal", "גבולי"),
    ("lesson_pass", "Pass", "עבר"),
    ("startup", "Start-up", "התנעה"),
    ("takeoff", "Take-off", "המראה"),
    ("range", "Weapons range", "מטווח"),
    ("lesson", "Lesson", "תרגול"),
    ("lesson_not_done", "The lesson did not reach its end.", "התרגול לא הגיע לסופו."),
    (
        "item_unsat",
        "An item was graded Unsatisfactory: the lesson is not passed.",
        "פריט דורג \"לא מספק\": יש לחזור על התרגול.",
    ),
    // Fail reasons.
    ("no_start", "The engine never started.", "המנוע לא הותנע."),
    ("over_time", "Not done within the time budget.", "לא הושלם בזמן שהוקצב."),
    ("no_liftoff", "The jet never left the ground.", "המטוס לא המריא."),
    ("ejected", "The pilot ejected.", "בוצעה נטישה מהמטוס."),
    ("crash", "The jet crashed.", "המטוס התרסק."),
    ("damage", "The jet was damaged.", "המטוס נפגע."),
    ("off_pavement", "The jet left the pavement.", "המטוס ירד מהמשטח הסלול."),
    ("not_done", "The engine never reached idle with the avionics up.", "המנוע לא הגיע לסרק עם אוויוניקה פועלת."),
    // The start-up checklist's faults (iaf_flight start.rs `press`) and skipped steps.
    ("no_power", "The starter had no power: the main power was off.", "למתנע לא היה מתח: המתח הראשי היה כבוי."),
    (
        "jfs_switch",
        "The JFS handle was pulled with the JFS switch at OFF: it did not start.",
        "ידית ה־JFS נמשכה כשמתג ה־JFS ב־OFF: ה־JFS לא הופעל.",
    ),
    (
        "jfs_accumulator",
        "The JFS handle was pulled with both JFS accumulators empty: it did not start.",
        "ידית ה־JFS נמשכה כששני מצברי ה־JFS ריקים: ה־JFS לא הופעל.",
    ),
    (
        "hot_start",
        "Hot start: the throttle went to idle below 20 % RPM; the engine was shut down.",
        "המצערת הועברה לסרק מתחת ל־20% סל\"ד (Hot start); המנוע כובה.",
    ),
    (
        "no_rotation",
        "No light-off: the throttle went to idle with the engine not turning.",
        "אין הצתה: המצערת הועברה לסרק כשהמנוע לא הסתובב.",
    ),
    (
        "no_fuel",
        "No light-off: the throttle went to idle with no fuel to the engine (MASTER FUEL or ENG FEED off).",
        "אין הצתה: המצערת הועברה לסרק בלי דלק למנוע (MASTER FUEL או ENG FEED כבויים).",
    ),
    (
        "shutdown",
        "Engine shutdown: the throttle went to OFF with the engine running.",
        "כיבוי מנוע: המצערת הועברה ל־OFF כשהמנוע פעל.",
    ),
    (
        "starter_high",
        "Starter while the engine wound down above 20 % RPM: it did not engage.",
        "מתנע בזמן שהמנוע האט מעל 20% סל\"ד: הוא לא הופעל.",
    ),
    ("no_ipp", "Engine start without the IPP running.", "התנעת מנוע בלי שה־IPP פועל."),
    ("ipp_not_ready", "Engine start before the IPP was up to speed.", "התנעת מנוע לפני שה־IPP הגיע למהירות."),
    (
        "avionics_early",
        "Avionics power on before the generators: no power for them.",
        "מתח אוויוניקה הופעל לפני הגנרטורים: לא היה להם מתח.",
    ),
    ("ins_no_power", "INS alignment without main power.", "יישור הניווט האינרציאלי ללא מתח ראשי."),
    ("skip_main_power", "Skipped: main power.", "לא בוצע: מתח ראשי."),
    ("skip_starter", "Skipped: the starter.", "לא בוצע: המתנע."),
    ("skip_engine", "Skipped: the engine start.", "לא בוצע: התנעת המנוע."),
    ("skip_avionics", "Skipped: avionics power.", "לא בוצע: מתח אוויוניקה."),
    ("skip_ins", "Skipped: INS alignment.", "לא בוצע: יישור הניווט האינרציאלי."),
    ("skip_canopy", "Skipped: the canopy.", "לא בוצע: החופה."),
    (
        "skip_item",
        "Skipped: a checklist item (the notebook's CHECKLIST page shows which).",
        "לא בוצע: פריט בבד\"ח (עמוד הבד\"ח במחברת מראה איזה).",
    ),
    ("wrong_runway", "The take-off was not from the assigned runway.", "ההמראה לא הייתה מהמסלול שהוקצה."),
    ("excursion", "The jet left the runway during the take-off roll.", "המטוס יצא מהמסלול בזמן ריצת ההמראה."),
    ("gear_down", "The gear was never raised.", "כן הנסע לא נאסף."),
    ("off_heading", "Not on the runway heading with the gear up.", "לא בכיוון המסלול עם כן נסע אסוף."),
    ("short_air_kills", "Fewer drones shot down than the range asks.", "הופלו פחות מל\"טים ממה שהמטווח דורש."),
    (
        "short_ground_kills",
        "Fewer ground targets destroyed than the range asks.",
        "הושמדו פחות מטרות קרקע ממה שהמטווח דורש.",
    ),
    // A phase without the tower's clearance (`Watch::check`, training.md §3.3).
    ("no_start_clearance", "Engine start without start-up clearance.", "התנעה ללא אישור התנעה מהמגדל."),
    ("no_taxi_clearance", "Taxied without clearance.", "הסעה ללא אישור הסעה מהמגדל."),
    ("no_runway_clearance", "Entered the runway without clearance.", "כניסה למסלול ללא אישור מהמגדל."),
    ("no_takeoff_clearance", "Take-off roll without take-off clearance.", "ריצת המראה ללא אישור המראה מהמגדל."),
    // Debrief items.
    ("runway", "Runway", "מסלול"),
    ("time_to_idle", "Time to idle", "זמן עד סרק"),
    ("time_to_avionics", "Time to avionics up", "זמן עד הפעלת האוויוניקה"),
    ("throttle_moves", "Throttle movements", "הזזות מצערת"),
    ("faults", "Faults", "תקלות"),
    ("taxi_time", "Taxi time", "זמן הסעה"),
    ("lineup_heading_error", "Lineup heading error", "סטיית כיוון בהתייצבות"),
    ("roll_start_from_runway_start", "Roll start from the runway start", "תחילת ריצת ההמראה מתחילת המסלול"),
    ("roll_length", "Take-off roll", "אורך ריצת ההמראה"),
    ("runway_left", "Runway left at lift-off", "מסלול שנותר בניתוק"),
    ("rotation_speed", "Rotation speed", "מהירות הרמת האף"),
    ("liftoff_speed", "Lift-off speed", "מהירות ניתוק"),
    ("reference_speed", "Reference take-off speed at this weight", "מהירות המראה מומלצת במשקל זה"),
    ("gross_weight", "Gross weight at lift-off", "משקל כולל בניתוק"),
    ("gear_up_height", "Gear-up height", "גובה איסוף כן הנסע"),
    ("gear_up_time", "Gear-up time after lift-off", "זמן איסוף כן הנסע מהניתוק"),
    ("roll_heading_deviation", "Heading deviation during the roll", "סטיית כיוון בזמן ריצת ההמראה"),
    ("max_centreline_offset", "Max offset from the centreline", "סטייה מרבית מקו המרכז"),
    ("tower_calls", "Tower calls", "קריאות למגדל"),
    ("air_kills", "Drones shot down", "מל\"טים שהופלו"),
    ("ground_kills", "Ground targets destroyed", "מטרות קרקע שהושמדו"),
    ("cut_lines", "Lines cut off at the recording's end, skipped", "שורות קטועות בסוף ההקלטה, שהושמטו"),
    // The sheet's goals ({} the figures of the label).
    ("goal_runway", "Take off from runway {}", "המראה ממסלול {}"),
    ("goal_time", "Within {} min of the start", "תוך {} דקות מההתחלה"),
    ("goal_heading", "Gear up on the runway heading (±{}°)", "איסוף כן הנסע בכיוון המסלול (±{}°)"),
    ("goal_centreline", "Offset from the centreline during the roll", "סטייה מקו המרכז בריצת ההמראה"),
    (
        "goal_liftoff",
        "Lift-off speed against the reference at this weight",
        "מהירות ניתוק מול המהירות המומלצת במשקל זה",
    ),
    ("goal_calls", "Tower calls", "קריאות למגדל"),
    ("goal_startup_time", "Idle with the avionics up within {} min", "סרק ואוויוניקה פועלת תוך {} דקות"),
    ("goal_checklist", "Checklist steps done", "שלבי הבד\"ח שבוצעו"),
    ("goal_air_kills", "Shoot down {} drones", "הפלת {} מל\"טים"),
    ("goal_ground_kills", "Destroy {} ground targets", "השמדת {} מטרות קרקע"),
    ("goal_range_time", "Within {} min of the start", "תוך {} דקות מההתחלה"),
    // The "Next time" tips.
    ("next_runway", "Line up on runway {}, the one the tower names.", "להיכנס למסלול {}, המסלול שהמגדל מציין."),
    (
        "next_time",
        "Ask the tower for the next step as soon as the last one is done: {} min are allowed.",
        "לבקש מהמגדל את השלב הבא מיד עם סיום הקודם: מוקצות {} דקות.",
    ),
    (
        "next_heading",
        "Raise the gear right after the lift-off, on the runway heading, before any turn.",
        "לאסוף את כן הנסע מיד אחרי הניתוק, בכיוון המסלול, לפני כל פנייה.",
    ),
    (
        "next_centreline",
        "Keep the nose on the centreline with the rudder pedals through the whole roll.",
        "לשמור את האף על קו המרכז בעזרת דוושות ההגה לאורך כל הריצה.",
    ),
    (
        "next_fast",
        "Lift-off was {} kt above the reference speed. Start the rotation at {} kt.",
        "הניתוק היה {} קשר מעל המהירות המומלצת. להתחיל להרים את האף ב־{} קשר.",
    ),
    (
        "next_slow",
        "Lift-off was {} kt below the reference speed. Wait for {} kt before the rotation.",
        "הניתוק היה {} קשר מתחת למהירות המומלצת. להמתין ל־{} קשר לפני הרמת האף.",
    ),
    (
        "next_calls",
        "Call the tower before each phase: start-up, taxi, line-up and take-off.",
        "לקרוא למגדל לפני כל שלב: התנעה, הסעה, כניסה למסלול והמראה.",
    ),
    (
        "next_startup_time",
        "Go on to the next step as soon as the last one is done: {} min are allowed.",
        "לעבור לשלב הבא מיד עם סיום הקודם: מוקצות {} דקות.",
    ),
    ("next_checklist", "Work the checklist from the top: every step counts.", "לבצע את הבד\"ח מההתחלה: כל שלב נספר."),
    (
        "next_air_kills",
        "Find a drone on the radar, lock it and close to the gun's range, or launch a missile once the HUD shows it in range.",
        "לאתר מל\"ט במכ\"ם, לנעול עליו ולהתקרב לטווח התותח, או לשגר טיל כשהתצוגה העילית מראה שהוא בטווח.",
    ),
    (
        "next_range_time",
        "Fly to the range right after the take-off: {} min are allowed.",
        "לטוס למטווח מיד אחרי ההמראה: מוקצות {} דקות.",
    ),
    (
        "next_ground_kills",
        "Select the bombs, set the master arm and release with the pipper on the target.",
        "לבחור את הפצצות, להעביר את מתג החימוש הראשי לחמוש ולשחרר כשהכוונת על המטרה.",
    ),
    (
        "next_pavement",
        "Keep the nosewheel on the taxiway's centreline and slow down before each turn.",
        "לשמור את גלגל האף על קו המרכז של המסלול המוביל ולהאט לפני כל פנייה.",
    ),
    ("next_clearance", "Wait for the tower's answer before each phase.", "להמתין לתשובת המגדל לפני כל שלב."),
    (
        "next_start_clearance",
        "Before the starter, ask for start-up (radio menu, Tower) and wait for \"cleared to start\".",
        "לפני הפעלת המתנע יש לבקש התנעה (תפריט הקשר, מגדל) ולהמתין ל\"אישור התנעה\".",
    ),
    (
        "next_taxi_clearance",
        "At idle the jet rolls by itself: ask for taxi (radio menu, Tower) and leave the parking brake on until the tower answers.",
        "בסרק המטוס זז מעצמו: יש לבקש הסעה (תפריט הקשר, מגדל) ולהשאיר את בלם החניה מופעל עד לתשובת המגדל.",
    ),
    (
        "next_hot_start",
        "Leave the throttle at OFF until the RPM reads 20 % (the F-15: 18 %), then move it to idle.",
        "להשאיר את המצערת ב־OFF עד שהסל\"ד מגיע ל־20% (ב־F-15: ‏18%), ורק אז להעביר אותה לסרק.",
    ),
    (
        "next_shutdown",
        "Leave the throttle out of OFF until the checklist comes to the shutdown.",
        "לא להעביר את המצערת ל־OFF עד שהבד\"ח מגיע לכיבוי.",
    ),
    (
        "next_liftoff",
        "Open the throttle to full on the runway and raise the nose as the speed nears the reference.",
        "לפתוח מצערת מלאה על המסלול ולהרים את האף כשהמהירות מתקרבת למהירות המומלצת.",
    ),
    ("next_start", "Start the engine once the tower clears the start-up.", "להתניע את המנוע לאחר אישור ההתנעה מהמגדל."),
    // The flight's phases and marked events (the debrief's map and graphs, `track`).
    ("ph_startup", "Start-up", "התנעה"),
    ("ph_taxi", "Taxi", "הסעה"),
    ("ph_hold", "Hold", "המתנה"),
    ("ph_roll", "Roll", "ריצה"),
    ("ph_airborne", "Airborne", "באוויר"),
    ("ev_liftoff", "lift-off", "ניתוק"),
    ("ev_rotation", "rotation", "הרמת האף"),
    ("ev_gear_up", "gear up", "איסוף כן"),
    ("ev_peak_g", "peak", "שיא"),
    ("ev_touchdown", "touchdown", "נגיעה"),
    ("ev_crash", "crash", "התרסקות"),
    ("ev_hit", "hit", "פגיעה"),
    ("ev_eject", "ejection", "נטישה"),
    // Notes in place of a value.
    ("from_spool", "from the engine start and the model's wind-up", "מהתנעת המנוע וזמן ההאצה של המודל"),
    ("with_idle", "with the engine at idle: no avionics column", "עם המנוע בסרק: אין עמודת אוויוניקה"),
    ("not_reached", "not reached", "לא הושג"),
];

fn en(id: &str) -> &'static str {
    STRINGS.iter().find(|s| s.0 == id).map_or("?", |s| s.1)
}

// --- The rules -------------------------------------------------------------------------------------------------------

/// A training mission's pass / fail rules (the mission file's `"training"`, modern-iaf/docs/data-formats.md §5).
#[derive(Debug, Clone, PartialEq)]
pub struct Rules {
    pub kind: Kind,
    pub time_budget_s: f64,
    /// A fail shows its reason this long before the debrief (a pass: the flight goes on).
    pub end_hold_s: f64,
    /// The debrief items the sheet shows, in order (ids of ITEMS).
    pub goals: Vec<String>,
    /// A start-up lesson: the ids of the jet's checklist card's items it asks for, in order (training.md §7.1, §12);
    /// empty: none.
    pub checklist: Vec<String>,
    /// The phases that need the tower's clearance first (ids of CLEARANCES, training.md §3.3); empty: none.
    pub clearances: Vec<&'static str>,
    /// The course lesson forgives (course.json `forgives`): a switch that did nothing (REFUSED) does not fail it, it has
    /// room to stop a roll without clearance (LESSON_MOVED_M), and a fail the instructor warns of waits for the warning
    /// (WARNED_S).
    pub forgives: bool,
}

impl Rules {
    /// The fault or reason `why` fails the flight.
    fn fails(&self, why: Why) -> bool {
        !(self.forgives && REFUSED.contains(&why))
    }
}

/// The start-up faults of a step that did nothing (start.rs `press`): the switch or handle stays as it was, and the
/// step is taken again in its order.
pub const REFUSED: [Why; 8] = [
    Why::NoPower,
    Why::JfsSwitch,
    Why::JfsAccumulator,
    Why::StarterHigh,
    Why::NoIpp,
    Why::IppNotReady,
    Why::AvionicsEarly,
    Why::InsNoPower,
];

/// Every phase a mission's `clearances` may name: the engine start, leaving the parking spot, entering the runway
/// and the take-off roll ("takeoff": both).
pub const CLEARANCES: [&str; 3] = ["startup", "taxi", "takeoff"];

/// The places a part of the briefing's explanation is done at (a paragraph's `at` in the mission's `briefing.how`; the
/// briefing map's pins): the start (the parking spot), the holding point (the taxi's last point before the lineup,
/// iaf.ibx's `TaxiWayPtsFrom`, as the flight's radio menu takes it), the lineup point.
pub const STEP_PLACES: [&str; 3] = ["start", "hold", "lineup"];

/// The flight model's start-up steps (iaf_flight start.rs `Start::press`): the card's items of these ids are the start
/// itself, each with its own "skipped" line; any other card item skipped is `skip_item`.
pub const STEPS: [&str; 6] = ["main_power", "starter", "engine", "avionics", "ins", "canopy"];

#[derive(Debug, Clone, PartialEq)]
pub enum Kind {
    Startup,
    Takeoff {
        heading_tolerance_deg: f64,
        /// The jet's empty mass and its (gross weight kg, reference take-off speed kt) by weight, interpolated, held
        /// at the ends: its airframe's course figures (`start.unit`).
        empty_kg: f64,
        takeoff_kt: Vec<[f64; 2]>,
    },
    /// The kills the range asks for: drones, then ground targets.
    Range {
        air_kills: usize,
        ground_kills: usize,
    },
    /// A course lesson (training.md §16.2): its end's tests and the radio calls it asks for; its items are graded
    /// against the course's standards.
    Lesson {
        end: Vec<String>,
        calls: Vec<String>,
    },
}

/// Every debrief item id a mission's `goals` may name.
pub const ITEMS: [&str; 21] = [
    "time_to_idle",
    "time_to_avionics",
    "throttle_moves",
    "faults",
    "taxi_time",
    "lineup_heading_error",
    "runway",
    "roll_start_from_runway_start",
    "roll_length",
    "runway_left",
    "rotation_speed",
    "liftoff_speed",
    "reference_speed",
    "gross_weight",
    "gear_up_height",
    "gear_up_time",
    "roll_heading_deviation",
    "max_centreline_offset",
    "tower_calls",
    "air_kills",
    "ground_kills",
];

/// The rules of a readable mission file, or None for a mission without `"training"`.
pub fn rules(mission: &Value) -> Result<Option<Rules>> {
    let t = &mission["training"];
    if t.is_null() {
        return Ok(None);
    }
    let num = |k: &str| -> Result<f64> {
        let v = t[k].as_f64().with_context(|| format!("training: \"{k}\" must be a number"))?;
        ensure!(v >= 0.0, "training: \"{k}\" must not be negative");
        Ok(v)
    };
    let goals: Vec<String> = t["goals"]
        .as_array()
        .context("training: \"goals\" must be a list of debrief item ids")?
        .iter()
        .map(|g| match g.as_str() {
            Some(id) if ITEMS.contains(&id) => Ok(id.to_string()),
            _ => bail!("training: \"goals\": {g} is no debrief item"),
        })
        .collect::<Result<_>>()?;
    let kind = match t["kind"].as_str() {
        Some("startup") => Kind::Startup,
        Some("takeoff") => {
            ensure!(mission["runway"].is_string(), "training: a take-off mission needs \"runway\"");
            // The reference by weight is the jet's own (its airframe's course figures, as the lessons'), one table.
            let unit = mission["start"]["unit"].as_str().unwrap_or("");
            let fig = course::course()
                .figures(unit)
                .with_context(|| format!("training: a take-off mission's jet {unit:?} has no course figures"))?;
            Kind::Takeoff {
                heading_tolerance_deg: num("heading_tolerance_deg")?,
                empty_kg: fig.empty_kg,
                takeoff_kt: fig.takeoff_kt.clone(),
            }
        }
        Some("range") => {
            let kills = |k: &str| {
                t[k].as_u64().map(|n| n as usize).with_context(|| format!("training: \"{k}\" must be a count"))
            };
            let (air_kills, ground_kills) = (kills("air_kills")?, kills("ground_kills")?);
            ensure!(air_kills + ground_kills > 0, "training: a range asks for at least one kill");
            Kind::Range { air_kills, ground_kills }
        }
        Some("lesson") => {
            ensure!(mission["lesson"].is_string(), "training: a lesson mission needs \"lesson\", its course key");
            let list = |k: &str| -> Result<Vec<String>> {
                let a = t[k].as_array().with_context(|| format!("training: \"{k}\" must be a list"))?;
                a.iter()
                    .map(|x| x.as_str().map(String::from).with_context(|| format!("training: \"{k}\": {x}")))
                    .collect()
            };
            let (end, calls) = (list("end")?, list("calls")?);
            ensure!(!end.is_empty(), "training: a lesson needs its \"end\"");
            for e in &end {
                let name = e.split_once(':').map_or(e.as_str(), |(k, _)| k);
                ensure!(
                    crate::calls::Test::of(e).is_ok() && END_TESTS.contains(&name),
                    "training: \"end\": {e} is no test the scorer reads ({END_TESTS:?}, training.md §16.3)"
                );
            }
            // The power off too early ends nothing (training.md §16.2): the engine has also not run before the start.
            ensure!(
                !end.iter().any(|e| e == "power_off") || end.iter().any(|e| e != "power_off" && e != "engine_off"),
                "training: \"end\": power_off needs a step late in the lesson beside it"
            );
            Kind::Lesson { end, calls }
        }
        k => bail!("training: \"kind\" must be \"startup\", \"takeoff\", \"range\" or \"lesson\", not {k:?}"),
    };
    let checklist = t["checklist"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|c| {
            let id = c.as_str().unwrap_or("");
            ensure!(
                !id.is_empty() && id.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'_'),
                "training: checklist {c} is no card item id (the jet's data/checklists file, training.md §12)"
            );
            Ok(id.to_string())
        })
        .collect::<Result<_>>()?;
    let clearances = t["clearances"]
        .as_array()
        .into_iter()
        .flatten()
        .map(|c| {
            let id = CLEARANCES.iter().find(|k| c.as_str() == Some(**k)).copied();
            id.with_context(|| format!("training: \"clearances\": {c} is no phase"))
        })
        .collect::<Result<Vec<_>>>()?;
    ensure!(
        !clearances.contains(&"takeoff") || mission["runway"].is_string(),
        "training: a take-off clearance needs the mission's \"runway\""
    );
    let (time_budget_s, end_hold_s) = (num("time_budget_s")?, num("end_hold_s")?);
    let forgives =
        matches!(kind, Kind::Lesson { .. }) && mission["lesson"].as_str().is_some_and(|k| course::course().forgives(k));
    Ok(Some(Rules { kind, time_budget_s, end_hold_s, goals, checklist, clearances, forgives }))
}

/// The rules' figures, each needing a source in the mission file (data-formats.md §1).
pub const FIGURES: [&str; 5] = [
    "training.air_kills",
    "training.ground_kills",
    "training.time_budget_s",
    "training.end_hold_s",
    "training.heading_tolerance_deg",
];

fn interpolate(table: &[[f64; 2]], x: f64) -> f64 {
    let i = table.partition_point(|p| p[0] <= x);
    match i {
        0 => table[0][1],
        i if i == table.len() => table[i - 1][1],
        i => {
            let ([x0, y0], [x1, y1]) = (table[i - 1], table[i]);
            y0 + (y1 - y0) * (x - x0) / (x1 - x0)
        }
    }
}

// --- The recording ---------------------------------------------------------------------------------------------------

/// One recorded sample (the columns the scorer reads; `rpm` / `avionics` once the recorder has them).
#[derive(Debug, Clone, Default)]
pub struct Sample {
    pub t: f64,
    /// Engine frame, metres (x east, y north).
    pub x: f64,
    pub y: f64,
    pub agl_m: Option<f64>,
    /// The vertical speed, m/s (negative sinking), where the recording has the column.
    pub vs_ms: Option<f64>,
    pub speed_kt: f64,
    /// The load factor (g), where the recording has the column.
    pub g: Option<f64>,
    pub heading: f64,
    pub pitch: f64,
    pub on_ground: bool,
    pub engine: bool,
    pub throttle: f64,
    pub gear: bool,
    pub fuel_kg: f64,
    pub rpm: Option<f64>,
    pub avionics: Option<bool>,
    /// The electrical power: 0 none, 1 the battery, 2 the displays up (version 2 of the recorder).
    pub power: Option<i64>,
    /// The angle of attack (deg), where the recording has the column.
    pub aoa: Option<f64>,
    /// The altitude above sea level (m), where the recording has the column.
    pub alt_m: Option<f64>,
    /// The player's autopilot mode (0: the pilot flies; the instructor's demonstration flies on it).
    pub ap_mode: f64,
}

/// A flight recording: samples and events in time order.
#[derive(Debug, Default)]
pub struct Flight {
    pub samples: Vec<Sample>,
    pub events: Vec<Value>,
    /// A last line cut off mid-write (the game stopped while recording), skipped: 0 or 1.
    pub cut_lines: usize,
}

/// Parses a blackbox JSONL (docs/blackbox.schema.json): the header's `columns` name the row's values. A last line
/// that does not parse (cut off mid-write) is skipped and counted; any other refuses the recording.
pub fn parse_flight(text: &str) -> Result<Flight> {
    let mut lines = text.lines().enumerate().filter(|(_, l)| !l.trim().is_empty()).peekable();
    let head: Value = serde_json::from_str(lines.next().context("empty recording")?.1).context("line 1")?;
    let cols: Vec<&str> =
        head["columns"].as_array().context("header without \"columns\"")?.iter().filter_map(Value::as_str).collect();
    let col = |name: &str| cols.iter().position(|c| *c == name);
    let need = |name: &str| col(name).with_context(|| format!("recording has no \"{name}\" column"));
    let (ox, oy) = (head["origin"][0].as_f64().unwrap_or(0.0), head["origin"][1].as_f64().unwrap_or(0.0));
    let [t, x, z, speed, heading, pitch, ground, engine, throttle, gear, fuel] =
        ["t", "x", "z", "speed_kt", "heading", "pitch", "on_ground", "engine", "throttle", "gear", "fuel_kg"].map(need);
    let (t, x, z, speed, heading, pitch) = (t?, x?, z?, speed?, heading?, pitch?);
    let (ground, engine, throttle, gear, fuel) = (ground?, engine?, throttle?, gear?, fuel?);
    let (agl, g, rpm, avionics, power) = (col("agl_m"), col("g"), col("rpm"), col("avionics"), col("power"));
    let (aoa, ap_mode, alt) = (col("aoa"), col("ap_mode"), col("alt_m"));
    let vs = col("vs_ms");
    let mut f = Flight::default();
    while let Some((i, l)) = lines.next() {
        let v: Value = match serde_json::from_str(l) {
            Ok(v) => v,
            Err(_) if lines.peek().is_none() => {
                f.cut_lines = 1;
                break;
            }
            Err(e) => bail!("line {}: {e}", i + 1),
        };
        let Some(r) = v.as_array() else {
            f.events.push(v);
            continue;
        };
        let n = |i: usize| r.get(i).and_then(Value::as_f64).unwrap_or(0.0);
        let b = |i: usize| r.get(i).and_then(Value::as_bool).unwrap_or(false);
        f.samples.push(Sample {
            t: n(t),
            x: ox + n(x),
            y: oy - n(z),
            agl_m: agl.and_then(|i| r.get(i)?.as_f64()),
            vs_ms: vs.and_then(|i| r.get(i)?.as_f64()),
            speed_kt: n(speed),
            g: g.and_then(|i| r.get(i)?.as_f64()),
            heading: n(heading),
            pitch: n(pitch),
            on_ground: b(ground),
            engine: b(engine),
            throttle: n(throttle),
            gear: b(gear),
            fuel_kg: n(fuel),
            rpm: rpm.and_then(|i| r.get(i)?.as_f64()),
            avionics: avionics.and_then(|i| r.get(i)?.as_bool()),
            power: power.and_then(|i| r.get(i)?.as_i64()),
            aoa: aoa.and_then(|i| r.get(i)?.as_f64()),
            alt_m: alt.and_then(|i| r.get(i)?.as_f64()),
            ap_mode: ap_mode.map_or(0.0, n),
        });
    }
    ensure!(!f.samples.is_empty(), "recording has no samples");
    Ok(f)
}

// --- The runway ------------------------------------------------------------------------------------------------------

/// The mission's runway in the engine frame, from the take-off end.
#[derive(Debug, Clone)]
pub struct Runway {
    pub designator: String,
    /// The take-off end (the way's end) and the unit vector toward the far end.
    pub from: [f64; 2],
    pub dir: [f64; 2],
    pub length_m: f64,
    pub width_m: f64,
    /// The engine-frame heading down the runway.
    pub heading: f64,
    /// Where the declared runway starts from the take-off end, and where it ends seen from the far end
    /// (`runway_start_m` of each end, modern-iaf/docs/airbases.md §4).
    pub start_m: f64,
    pub far_start_m: f64,
}

impl Runway {
    /// (along from the take-off end, right of the centreline), metres.
    pub fn local(&self, x: f64, y: f64) -> (f64, f64) {
        let (dx, dy) = (x - self.from[0], y - self.from[1]);
        (dx * self.dir[0] + dy * self.dir[1], dx * self.dir[1] - dy * self.dir[0])
    }

    pub fn on(&self, x: f64, y: f64) -> bool {
        let (s, d) = self.local(x, y);
        (0.0..=self.length_m).contains(&s) && d.abs() <= self.width_m / 2.0
    }
}

/// The airbase file of the mission's `start.base` (its English name is "<base> Airbase").
pub fn airbase_of<'a>(mission: &Value, airbases: &'a [Value]) -> Result<&'a Value> {
    let base = mission["start"]["base"].as_str().context("mission: \"start.base\" missing")?;
    airbases
        .iter()
        .find(|a| a["name"]["en"].as_str() == Some(&format!("{base} Airbase")))
        .with_context(|| format!("no airbase file named \"{base} Airbase\""))
}

/// The runway end `designator` ("25R") of `airbase`, in the engine frame.
pub fn runway(airbase: &Value, designator: &str) -> Result<Runway> {
    for r in airbase["runways"].as_array().into_iter().flatten() {
        let ends = r["ends"].as_array().context("runway without \"ends\"")?;
        let Some(i) = ends.iter().position(|e| e["designator"].as_str() == Some(designator)) else { continue };
        let (a, b) = (&ends[i], &ends[1 - i]);
        let what = format!("runway {designator}");
        let (from, to) = (sim::place(a, &what)?, sim::place(b, &what)?);
        let length_m = (to[0] - from[0]).hypot(to[1] - from[1]);
        ensure!(length_m > 0.0, "runway {designator}: both ends at one place");
        let dir = [(to[0] - from[0]) / length_m, (to[1] - from[1]) / length_m];
        return Ok(Runway {
            designator: designator.into(),
            from,
            dir,
            length_m,
            width_m: r["width_m"].as_f64().context("runway without \"width_m\"")?,
            heading: dir[0].atan2(dir[1]).to_degrees().rem_euclid(360.0),
            start_m: a["runway_start_m"].as_f64().unwrap_or(0.0),
            far_start_m: b["runway_start_m"].as_f64().unwrap_or(0.0),
        });
    }
    bail!("{}: no runway end {designator}", airbase["icao"])
}

/// Signed difference a − b in degrees, in (−180, 180].
pub(crate) fn angle(a: f64, b: f64) -> f64 {
    180.0 - (b - a + 180.0).rem_euclid(360.0)
}

// --- The debrief -----------------------------------------------------------------------------------------------------

/// One debrief number: a value with its unit, or a note id in place of the value.
#[derive(Debug, Clone, PartialEq)]
pub struct Item {
    pub id: &'static str,
    pub value: Option<f64>,
    /// A value that is a name (the runway used, "25R").
    pub text: Option<String>,
    pub unit: &'static str,
    pub note: Option<&'static str>,
}

fn item(id: &'static str, value: Option<f64>, unit: &'static str) -> Item {
    Item { id, value, text: None, unit, note: value.is_none().then_some("not_reached") }
}

fn noted(id: &'static str, value: Option<f64>, unit: &'static str, note: &'static str) -> Item {
    Item { id, value, text: None, unit, note: Some(note) }
}

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Debrief {
    pub mission: String,
    pub kind: &'static str,
    pub pass: bool,
    /// Fail reason ids, in the order checked.
    pub reasons: Vec<Why>,
    pub items: Vec<Item>,
    /// The items the sheet shows (the rules' `goals`; records from before `checks`).
    pub goals: Vec<String>,
    /// The sheet's goals: what the mission asks against what was flown, marked.
    pub checks: Vec<Check>,
    /// The flight's combat record (`combat_log::count`), `{}` without combat.
    pub combat: Value,
    /// The faults with their place on the track, in time order.
    pub faults: Vec<Fault>,
    /// The course lesson the mission flies (`course::Course::lesson_of`, its key), None outside the course.
    pub lesson: Option<String>,
    /// A course lesson's graded items (training.md §16.2), each against its course standard; empty outside one.
    pub graded: Vec<Graded>,
}

/// A course item graded: its id, its label and standard (course.json) and the flown value (None: not flown).
#[derive(Debug, Clone, PartialEq)]
pub struct Graded {
    pub id: String,
    pub label: Value,
    pub standard: Standard,
    pub flown: Option<f64>,
    /// Where it was flown (the engine frame, [x, y], the track's frame): the sample its value comes from; None for an
    /// item of the whole flight (a count, a share).
    pub at: Option<[f64; 2]>,
    /// The course's item (its comments and tip, `course::Item::comment`).
    pub item: course::Item,
}

/// A fault of the flight (its fail reason) with its place on the track: its time from the start (s) and the
/// sample's place there (the engine frame, m).
#[derive(Debug, Clone, PartialEq)]
pub struct Fault {
    pub id: Why,
    pub t: f64,
    pub at: [f64; 2],
}

/// The fault `id` at sample `i` of `s`.
fn fault(s: &[Sample], i: usize, id: Why) -> Fault {
    Fault { id, t: s[i].t - s[0].t, at: [s[i].x, s[i].y] }
}

/// A figure of a goal: a value with its unit, a name ("25R"), or neither (not reached).
#[derive(Debug, Clone, PartialEq)]
pub struct Figure {
    pub value: Option<f64>,
    pub text: Option<String>,
    pub unit: &'static str,
}

impl Figure {
    fn value(v: f64, unit: &'static str) -> Figure {
        Figure { value: Some(v), text: None, unit }
    }

    fn text(t: &str) -> Figure {
        Figure { value: None, text: Some(t.into()), unit: "" }
    }

    fn none(unit: &'static str) -> Figure {
        Figure { value: None, text: None, unit }
    }

    fn to_json(&self) -> Value {
        let mut v = json!({"value": self.value.map(|v| (v * 10.0).round() / 10.0), "unit": self.unit});
        if let Some(t) = &self.text {
            v["text"] = json!(t);
        }
        v
    }
}

/// How a goal's target reads: as it is ("25R", "159 kt"), an upper limit ("max 10 m") or a value with a tolerance
/// ("247° ±10").
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Bound {
    Exact,
    Max,
    Tol(f64),
}

/// A goal's mark on the sheet: met (✓), off the mark without failing the mission (!), failed (✗).
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Mark {
    Ok,
    Warn,
    Fail,
}

/// A goal row of the debrief sheet: its label (string `id`, each "{}" filled from `args`), the target, the flown
/// figure and the mark.
#[derive(Debug, Clone, PartialEq)]
pub struct Check {
    pub id: &'static str,
    pub args: Vec<String>,
    pub target: Figure,
    pub bound: Bound,
    pub flown: Figure,
    pub mark: Mark,
}

impl Check {
    /// The standard its grade is read against (course::Standard): its tolerance, half of it Above average and
    /// twice it Below average; an upper limit, half of it Above average; the lift-off speed within LIFTOFF_WARN_KT
    /// of the reference, half of it Above average; a count at least the target, fewer Below average. None for a
    /// name ("25R"). Inferred.
    pub fn standard(&self) -> Option<Standard> {
        let t = self.target.value?;
        let (limit, bands) = match self.bound {
            Bound::Tol(tol) => (Limit::Tol(t), [tol / 2.0, tol, 2.0 * tol]),
            Bound::Max => (Limit::Max, [t / 2.0, t, t]),
            Bound::Exact if self.id == "goal_liftoff" => {
                (Limit::Tol(t), [LIFTOFF_WARN_KT / 2.0, LIFTOFF_WARN_KT, f64::INFINITY])
            }
            Bound::Exact => (Limit::Min, [t, t, 0.0]),
        };
        Some(Standard { limit, bands, unit: self.target.unit.to_string() })
    }

    /// Its grade: the standard's, at least Average when met, at most Below average off the mark, Unsatisfactory when
    /// failed; a name: Above average when met.
    pub fn grade(&self) -> Grade {
        let g = self.standard().map_or(Grade::AboveAverage, |s| s.grade(self.flown.value));
        match self.mark {
            Mark::Ok => g.max(Grade::Average),
            Mark::Warn => g.min(Grade::BelowAverage),
            Mark::Fail => Grade::Unsatisfactory,
        }
    }

    /// The gap: the flown value less what should have been flown; None for a name or nothing flown.
    pub fn gap(&self) -> Option<f64> {
        self.standard().zip(self.flown.value).map(|(s, f)| s.gap(f))
    }
}

/// The string `id` in language `lang` (0 English, 1 Hebrew) with each "{}" filled from `args` in turn.
fn fill(id: &str, lang: usize, args: &[String]) -> String {
    let t = STRINGS.iter().find(|s| s.0 == id).map_or("?", |s| if lang == 0 { s.1 } else { s.2 });
    let mut out = String::new();
    let mut parts = t.split("{}");
    out += parts.next().unwrap_or("");
    for (i, p) in parts.enumerate() {
        out += args.get(i).map_or("", String::as_str);
        out += p;
    }
    out
}

impl Debrief {
    /// The record the debrief page renders: values, units, and every string it names in English and Hebrew.
    pub fn to_json(&self) -> Value {
        let grade = self.grade();
        let lesson_id = format!("lesson_{}", grade.id());
        let mut grade_ids: Vec<String> = self.checks.iter().map(|c| format!("grade_{}", c.grade().id())).collect();
        grade_ids.extend(self.graded.iter().map(|g| format!("grade_{}", g.standard.grade(g.flown).id())));
        let mut ids: Vec<&str> = vec![if self.pass { "pass" } else { "fail" }, self.kind, &lesson_id];
        ids.extend(grade_ids.iter().map(String::as_str));
        ids.extend(self.reasons.iter().map(|r| r.id()));
        ids.extend(self.faults.iter().map(|f| f.id.id()));
        ids.extend(self.items.iter().flat_map(|i| [Some(i.id), i.note]).flatten());
        let strings = |lang: usize| -> Map<String, Value> {
            STRINGS
                .iter()
                .filter(|s| ids.contains(&s.0))
                .map(|s| (s.0.to_string(), json!(if lang == 0 { s.1 } else { s.2 })))
                .collect()
        };
        json!({
            "mission": self.mission,
            "kind": self.kind,
            "pass": self.pass,
            "reasons": self.reasons.iter().map(|r| r.id()).collect::<Vec<_>>(),
            "items": self.items.iter().map(|i| {
                let mut v = json!({"id": i.id, "value": i.value.map(|v| (v * 10.0).round() / 10.0), "unit": i.unit});
                if let Some(t) = &i.text {
                    v["text"] = json!(t);
                }
                if let Some(n) = i.note {
                    v["note"] = json!(n);
                }
                v
            }).collect::<Vec<_>>(),
            "goals": self.goals,
            "checks": self.checks.iter().map(|c| {
                let mut target = c.target.to_json();
                match c.bound {
                    Bound::Exact => {}
                    Bound::Max => target["max"] = json!(true),
                    Bound::Tol(t) => target["tol"] = json!(t),
                }
                json!({
                    "id": c.id,
                    "label": {"en": fill(c.id, 0, &c.args), "he": fill(c.id, 1, &c.args)},
                    "target": target,
                    "flown": c.flown.to_json(),
                    "mark": match c.mark { Mark::Ok => "ok", Mark::Warn => "warn", Mark::Fail => "fail" },
                    "gap": c.gap().map(|g| (g * 10.0).round() / 10.0),
                    "grade": c.grade().id(),
                })
            }).collect::<Vec<_>>(),
            "next": self.next().map(|(id, args)| json!({"en": fill(id, 0, &args), "he": fill(id, 1, &args)})),
            "strings": {"en": strings(0), "he": strings(1)},
            "combat": self.combat,
            "grade": grade.id(),
            "lesson": self.lesson,
            "graded": self.graded.iter().map(|g| {
                let (comment, tip) = g.item.comment(g.standard.grade(g.flown));
                json!({
                    "id": g.id,
                    "label": g.label,
                    "standard": g.standard.to_json(),
                    "should": g.standard.should(),
                    "flown": g.flown.map(|v| (v * 10.0).round() / 10.0),
                    "gap": g.flown.map(|f| (g.standard.gap(f) * 10.0).round() / 10.0),
                    "grade": g.standard.grade(g.flown).id(),
                    "at": g.at.map(|a| [(a[0] * 10.0).round() / 10.0, (a[1] * 10.0).round() / 10.0]),
                    "comment": comment,
                    "tip": tip,
                })
            }).collect::<Vec<_>>(),
            "faults": self.faults.iter().map(|f| json!({
                "id": f.id.id(),
                "t": (f.t * 10.0).round() / 10.0,
                "at": [(f.at[0] * 10.0).round() / 10.0, (f.at[1] * 10.0).round() / 10.0],
            })).collect::<Vec<_>>(),
        })
    }

    /// The lesson's grade (course::lesson_grade): from the flight's pass and its checks' grades.
    pub fn grade(&self) -> LessonGrade {
        let mut grades: Vec<Grade> = self.checks.iter().map(Check::grade).collect();
        grades.extend(self.graded.iter().map(|g| g.standard.grade(g.flown)));
        course::lesson_grade(self.pass, &grades)
    }

    /// The "Next time" remark: the tip for the reason that failed it first, else for the first goal not met; None
    /// when every goal is met. (string id, its arguments)
    pub fn next(&self) -> Option<(&'static str, Vec<String>)> {
        let check = |id: &str| self.checks.iter().find(|c| c.id == id);
        let runway = || vec![check("goal_runway").and_then(|c| c.target.text.clone()).unwrap_or_default()];
        for r in &self.reasons {
            match r.id() {
                "off_pavement" => return Some(("next_pavement", vec![])),
                "excursion" => return Some(("next_centreline", vec![])),
                "wrong_runway" => return Some(("next_runway", runway())),
                "no_liftoff" => return Some(("next_liftoff", vec![])),
                "no_start" => return Some(("next_start", vec![])),
                "no_start_clearance" => return Some(("next_start_clearance", vec![])),
                "no_taxi_clearance" => return Some(("next_taxi_clearance", vec![])),
                "hot_start" => return Some(("next_hot_start", vec![])),
                "shutdown" => return Some(("next_shutdown", vec![])),
                r if r.starts_with("no_") && r.ends_with("_clearance") => return Some(("next_clearance", vec![])),
                _ => {}
            }
        }
        let c = self.checks.iter().find(|c| c.mark != Mark::Ok)?;
        let minutes = c.args.first().cloned().unwrap_or_default();
        Some(match c.id {
            "goal_runway" => ("next_runway", runway()),
            "goal_time" => ("next_time", vec![minutes]),
            "goal_heading" => ("next_heading", vec![]),
            "goal_centreline" => ("next_centreline", vec![]),
            "goal_liftoff" => {
                let (flown, target) = (c.flown.value.unwrap_or(0.0), c.target.value.unwrap_or(0.0));
                let rotate = format!("{}", target - ROTATE_BEFORE_KT);
                let d = format!("{}", (flown - target).abs());
                if flown > target { ("next_fast", vec![d, rotate]) } else { ("next_slow", vec![d, rotate]) }
            }
            "goal_calls" => ("next_calls", vec![]),
            "goal_startup_time" => ("next_startup_time", vec![minutes]),
            "goal_air_kills" => ("next_air_kills", vec![]),
            "goal_ground_kills" => ("next_ground_kills", vec![]),
            "goal_range_time" => ("next_range_time", vec![minutes]),
            _ => ("next_checklist", vec![]),
        })
    }

    /// Fails the debrief with `reason` first (the game's live check, `Watch`, ended the mission on it).
    pub fn fail_first(&mut self, reason: Why) {
        self.reasons.retain(|r| *r != reason);
        self.reasons.insert(0, reason);
        self.pass = false;
    }

    /// The English text summary.
    pub fn summary(&self) -> String {
        let mut out = format!("{} {}: {}\n", en(self.kind), self.mission, en(if self.pass { "pass" } else { "fail" }));
        for r in &self.reasons {
            out += &format!("  - {}\n", en(r.id()));
        }
        for i in &self.items {
            let v = i.text.clone().or(i.value.map(|v| format!("{v:.1} {}", i.unit).trim_end().to_string()));
            let line = match (v, i.note) {
                (Some(v), Some(n)) => format!("{v} ({})", en(n)),
                (Some(v), None) => v,
                (None, n) => en(n.unwrap_or("not_reached")).to_string(),
            };
            out += &format!("  {}: {line}\n", en(i.id));
        }
        out
    }
}

// --- Scoring ---------------------------------------------------------------------------------------------------------

/// Scores `flight` against the readable mission `mission` (its `"training"` rules); `airbases` are the airbase
/// files (`modern-iaf/data/airbases/*.json`), read for a take-off.
pub fn score(flight: &Flight, mission: &Value, airbases: &[Value]) -> Result<Debrief> {
    let id = mission["id"].as_str().unwrap_or("?").to_string();
    ensure!(!flight.samples.is_empty(), "the recording has no samples");
    let r = rules(mission)?.with_context(|| format!("{id}: no \"training\" rules"))?;
    let fails = |e: &Value| hard_fail(std::slice::from_ref(e)).filter(|w| r.fails(*w));
    let failed = flight.events.iter().find_map(fails);
    let mut d = match &r.kind {
        Kind::Startup => {
            let mut d = startup(flight, id, r.time_budget_s);
            // A card item not ticked (its last `item` event is not an untick, "on": false) fails it; the switches'
            // own `step` events carry the start-up's faults only.
            let done = |step: &str| {
                let last = flight.events.iter().rev().find(|e| e["event"] == "checklist" && e["item"] == step);
                last.is_some_and(|e| e["on"] != false)
            };
            for step in r.checklist.iter().filter(|s| !done(s.as_str())) {
                d.reasons.push(Why::of(&format!("skip_{step}")).unwrap_or(Why::SkipItem));
            }
            if !r.checklist.is_empty() {
                let n = r.checklist.iter().filter(|s| done(s.as_str())).count();
                d.checks.push(Check {
                    id: "goal_checklist",
                    args: vec![],
                    target: Figure::value(r.checklist.len() as f64, ""),
                    bound: Bound::Exact,
                    flown: Figure::value(n as f64, ""),
                    mark: if n == r.checklist.len() { Mark::Ok } else { Mark::Fail },
                });
            }
            d.pass = d.reasons.is_empty();
            d
        }
        Kind::Takeoff { heading_tolerance_deg, empty_kg, takeoff_kt } => {
            let airbase = airbase_of(mission, airbases)?;
            let base = sim_bases::base(airbase, &format!("{id}: start.base"))?;
            let rw = runway(airbase, base.mission_runway(mission).unwrap_or(""))?;
            let t = Takeoff {
                rw: &rw,
                base: &base,
                tolerance: *heading_tolerance_deg,
                empty_kg: *empty_kg,
                takeoff_kt,
                clearances: &r.clearances,
            };
            takeoff(flight, id, &t, r.time_budget_s, failed.is_some())
        }
        Kind::Range { air_kills, ground_kills } => range(flight, id, [*air_kills, *ground_kills], r.time_budget_s),
        Kind::Lesson { calls, .. } => lesson(flight, id, mission, airbases, &r, calls)?,
    };
    d.goals = r.goals.clone();
    d.combat = combat_log::count(&flight.events);
    if let Some(reason) = failed {
        d.fail_first(reason);
    }
    let s = &flight.samples;
    for e in &flight.events {
        let Some(id) = fails(e) else { continue };
        d.faults.push(fault(s, sample_of(s, e), id));
    }
    // Each fault once, at its first time.
    d.faults.sort_by(|a, b| a.t.total_cmp(&b.t));
    let mut seen = std::collections::HashSet::new();
    d.faults.retain(|f| seen.insert(f.id));
    d.lesson = course::course().lesson_of(mission["start"]["unit"].as_str().unwrap_or(""), &d.mission);
    if flight.cut_lines > 0 {
        d.items.push(item("cut_lines", Some(flight.cut_lines as f64), ""));
    }
    Ok(d)
}

/// The first event that fails any training mission at once: `crash`; a `hit` on the jet ("damage"); a `surface`
/// event with the wheels off the pavement ("off_pavement").
pub fn hard_fail(events: &[Value]) -> Option<Why> {
    events.iter().find_map(|e| match e["event"].as_str() {
        Some("eject") => Some(Why::Ejected),
        Some("crash") => Some(Why::Crash),
        Some("hit") => Some(Why::Damage),
        Some("surface") if e["paved"] == false => Some(Why::OffPavement),
        Some("clearance") => e["reason"].as_str().and_then(Why::of),
        Some("checklist") => e["fault"].as_str().and_then(Why::of),
        _ => None,
    })
}

/// One frame of a training run for `Watch::check`.
#[derive(Debug, Clone, Copy, Default)]
pub struct Now {
    pub on_ground: bool,
    pub x: f64,
    pub y: f64,
    pub crashed: bool,
    pub damage: f64,
    pub ejected: bool,
    /// A start-up checklist step's fault this frame, or None.
    pub fault: Option<Why>,
    /// Engine RPM, %; ground speed, kt; the engine-frame heading, deg.
    pub rpm: f64,
    pub speed_kt: f64,
    pub heading: f64,
    /// The tower's clearances so far.
    pub cleared: Cleared,
    /// The time since each of WARNINGS was heard out, s: None not said, below 0 while it waits its turn or is spoken.
    pub warned: [Option<f64>; WARNINGS.len()],
}

/// The tower's clearances a flight holds: each stays valid once given. A call asked and answered "hold position"
/// clears nothing.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Cleared {
    pub start: bool,
    pub taxi: bool,
    /// Line up (or take-off): the jet may enter the runway.
    pub lineup: bool,
    pub takeoff: bool,
}

impl Cleared {
    /// From the tower's answers so far (radio.gd's templates). `hot`: the flight started with the engine running,
    /// so the start, the taxi and the line-up count as cleared (a ground start at the lineup point).
    pub fn of(answers: &[String], hot: bool) -> Cleared {
        let got = |t: &[&str]| answers.iter().any(|a| t.contains(&a.as_str()));
        let takeoff = got(&["ACFT_CLEAR_TO_TAKEOFF"]);
        Cleared {
            start: hot || got(&["ACFT_CLEAR_TO_START"]),
            taxi: hot || got(&["ACFT_TAXI_TO_RUNWAY"]),
            lineup: hot || takeoff || got(&["ACFT_CLEAR_TO_LINEUP", "ACFT_CLEAR_TO_LINEUP_NW"]),
            takeoff,
        }
    }
}

/// The string `id` in `lang` ("en" / "he"), "" when unknown.
pub fn text(id: &str, lang: &str) -> &'static str {
    STRINGS.iter().find(|s| s.0 == id).map_or("", |s| if lang == "he" { s.2 } else { s.1 })
}

/// The game's live check of a training run (IafTraining): the same fail rules as `hard_fail`, on the frame's state.
pub struct Watch {
    pub rules: Rules,
    /// The mission's base (its pavement).
    pub base: Base,
    /// A take-off or range mission's runway end: (its index in the base's runways, the end's index).
    pub runway: Option<(usize, usize)>,
    /// Where the jet first stood on the ground (engine frame): its parking spot.
    pub spot: Option<[f64; 2]>,
}

impl Watch {
    /// A start-up step's fault as this run counts it: the throttle to OFF with the engine running (`cutoff`'s
    /// `shutdown`) is the shutdown a lesson asks for when its card holds `throttle_off` (its `checklist` names it, or a
    /// lesson that names none flies the whole card) and the card's item to do now (`current`) is it (training.md
    /// §16.2), no fault (""), and so is the one cut-off on the ground after an engine fire (`fire`), which the EMERGENCY
    /// tab asks for; any other fault stands, a cut-off earlier in the lesson too.
    pub fn step_fault<'a>(&self, step: &str, fault: &'a str, current: &str, fire: bool) -> &'a str {
        let whole_card = matches!(self.rules.kind, Kind::Lesson { .. }) && self.rules.checklist.is_empty();
        let asked = whole_card || self.rules.checklist.iter().any(|i| i == "throttle_off");
        let taught = step == "cutoff" && fault == "shutdown" && (fire || asked && current == "throttle_off");
        if taught { "" } else { fault }
    }

    /// The rules of the readable mission file `mission` and its base from the airbase files in `airbases`.
    pub fn open(mission: &std::path::Path, airbases: &std::path::Path) -> Result<Watch> {
        let m: Value =
            serde_json::from_str(&std::fs::read_to_string(mission).with_context(|| mission.display().to_string())?)
                .with_context(|| mission.display().to_string())?;
        let bases: Vec<_> = sim_bases::files(airbases)?;
        let rules = rules(&m)?.with_context(|| format!("{}: no \"training\" rules", mission.display()))?;
        let base = sim_bases::base(airbase_of(&m, &bases)?, &mission.display().to_string())?;
        let runway = match base.mission_runway(&m) {
            Some(d) if !matches!(rules.kind, Kind::Startup) => {
                Some(base.end(d).with_context(|| format!("{}: no runway {d}", mission.display()))?)
            }
            _ => None,
        };
        Ok(Watch { rules, base, runway, spot: None })
    }

    /// The fail reason of this moment, or None: ejected, crashed, any damage (0..1), on the ground off the
    /// pavement at the jet's centre (`x`, `y` in the engine frame), or a phase of the rules' `clearances` without
    /// the tower's clearance (`clearance`). A lesson that forgives waits WARNED_S from the end of the reason's warning;
    /// what was put right by then (cleared, the engine off) fails nothing.
    pub fn check(&mut self, s: &Now) -> Option<Why> {
        let why = self.broken(s)?;
        let warned = WARNINGS.iter().position(|w| w.0 == why).and_then(|i| s.warned[i]);
        (!self.rules.forgives || warned.is_none_or(|t| t >= WARNED_S)).then_some(why)
    }

    /// The rule broken at this moment (`check`).
    fn broken(&mut self, s: &Now) -> Option<Why> {
        let Now { on_ground, x, y, crashed, damage, ejected, .. } = *s;
        if on_ground && self.spot.is_none() {
            self.spot = Some([x, y]);
        }
        if ejected {
            Some(Why::Ejected)
        } else if let Some(fault) = s.fault.filter(|f| self.rules.fails(*f)) {
            Some(fault)
        } else if crashed {
            Some(Why::Crash)
        } else if damage > 0.0 {
            Some(Why::Damage)
        } else if on_ground && !self.base.paved([x, y], sim_bases::PAVEMENT_MARGIN_M) {
            // A forgiving lesson's jet that rolled off its stand without taxi clearance: the clearance is what it lacked.
            let uncleared = self.rules.forgives && self.rules.clearances.contains(&"taxi") && !s.cleared.taxi;
            Some(if uncleared { Why::NoTaxiClearance } else { Why::OffPavement })
        } else if self.wrong_roll(s) {
            Some(Why::WrongRunway)
        } else {
            self.clearance(s)
        }
    }

    /// The runway end the jet runs along: on the ground, its centre on a runway (within half its width of the
    /// centreline), its heading within LINED_UP_DEG of end k's. (runway, end, the distance from end k along the
    /// runway, m), else None; a jet crossing a runway is on none.
    fn aligned(&self, s: &Now) -> Option<(usize, usize, f64)> {
        if !s.on_ground {
            return None;
        }
        let p = [s.x, s.y];
        let (i, r) = self.base.runways.iter().enumerate().find(|(_, r)| r.dist(p) <= r.width / 2.0)?;
        let k = usize::from(angle(r.heading(0), s.heading).abs() > 90.0);
        let (e, d) = (r.ends[k], r.dir(k));
        let along = (p[0] - e[0]) * d[0] + (p[1] - e[1]) * d[1];
        (angle(r.heading(k), s.heading).abs() <= LINED_UP_DEG).then_some((i, k, along))
    }

    /// The runway end the jet is lined up on (`aligned`) in the first half of the runway from that end, where a
    /// take-off from it starts: (runway, end), else None. A backtrack along the runway toward its take-off end (where no
    /// taxiway leads to the start) runs the far half on the other end's heading: not lined up.
    pub fn lined_up(&self, s: &Now) -> Option<(usize, usize)> {
        let (i, k, along) = self.aligned(s)?;
        (along < self.base.runways[i].length() / 2.0).then_some((i, k))
    }

    /// A take-off mission's jet lined up (`lined_up`) on a runway end other than the mission's: that end's designator
    /// ("07L", the airbase file's), else None. The tower warns at once.
    pub fn wrong_runway(&self, s: &Now) -> Option<String> {
        let mine = self.runway?;
        let (i, k) = self.lined_up(s).filter(|e| *e != mine)?;
        Some(self.base.runways[i].designators[k].clone())
    }

    /// A take-off mission's jet rolling (faster than ROLL_START_KT) along (`aligned`, anywhere on it) a runway end
    /// other than the mission's: the mission fails.
    fn wrong_roll(&self, s: &Now) -> bool {
        let mine = self.runway;
        mine.is_some() && s.speed_kt > ROLL_START_KT && self.aligned(s).is_some_and(|(i, k, _)| Some((i, k)) != mine)
    }

    /// The mission's runway end's designator ("25R"), "" for none.
    pub fn runway_designator(&self) -> &str {
        self.runway.map_or("", |(i, k)| &self.base.runways[i].designators[k])
    }

    /// The phase done without its clearance (training.md §3.3): the engine turning (ENGINE_TURNING_RPM) without
    /// start-up clearance; on the ground TAXI_MOVED_M (a lesson: LESSON_MOVED_M) from the spot without taxi clearance; on
    /// the mission's runway end's heading (`aligned`, anywhere along it) past the holding point without line-up or
    /// take-off clearance; so faster than ROLL_START_KT without take-off clearance.
    fn clearance(&self, s: &Now) -> Option<Why> {
        let need = |k: &str| self.rules.clearances.contains(&k);
        let c = s.cleared;
        let limit = if self.rules.forgives { LESSON_MOVED_M } else { TAXI_MOVED_M };
        let moved = self.spot.is_some_and(|p| (s.x - p[0]).hypot(s.y - p[1]) > limit);
        // Entered: lined up on the mission's end and past the holding point, HOLDING_POINT_MARGIN_M short of the
        // lineup point at most (Nevatim's holding point is the runway's end itself, on the centreline).
        let on_runway = self.runway.is_some_and(|(i, k)| {
            let r = &self.base.runways[i];
            let (e, d, l) = (r.ends[k], r.dir(k), r.lineup(k));
            let st = |p: [f64; 2]| (p[0] - e[0]) * d[0] + (p[1] - e[1]) * d[1];
            self.aligned(s).is_some_and(|(j, m, _)| (j, m) == (i, k))
                && st([s.x, s.y]) >= st(l) - HOLDING_POINT_MARGIN_M
        });
        if need("startup") && !c.start && s.rpm >= ENGINE_TURNING_RPM {
            Some(Why::NoStartClearance)
        } else if need("taxi") && !c.taxi && s.on_ground && moved {
            Some(Why::NoTaxiClearance)
        } else if need("takeoff") && s.on_ground && on_runway && !c.lineup {
            Some(Why::NoRunwayClearance)
        } else if need("takeoff") && s.on_ground && on_runway && !c.takeoff && s.speed_kt > ROLL_START_KT {
            Some(Why::NoTakeoffClearance)
        } else {
            None
        }
    }
}

/// At the holding point: no farther from the lineup point than the holding point plus this (m, inferred: a jet's
/// length or two short of it).
pub const HOLDING_POINT_MARGIN_M: f64 = 50.0;
/// The holding point's distance to the lineup point where the base gives none (m): the own iaf.ibx's taxi-out paths
/// end 86–101 m from it.
pub const HOLDING_POINT_M: f64 = 100.0;

/// The moment the radio menu offers its calls for (training.md §8, `radio_calls`).
#[derive(Debug, Clone, Default)]
pub struct RadioNow {
    pub on_ground: bool,
    /// The engine runs (at idle or above).
    pub engine_on: bool,
    pub avionics: bool,
    /// 2-D distance from the jet to the near tower's lineup point, m (INFINITY near no tower).
    pub lineup_m: f64,
    /// The holding point's 2-D distance to that lineup point, m: the base's taxi-out path's last point before the
    /// lineup (iaf.ibx FromTaxiPt n−2).
    pub hold_m: f64,
    /// The tower's answers so far (radio.gd's templates): `ACFT_CLEAR_TO_START`, `ACFT_TAXI_TO_RUNWAY`,
    /// `ACFT_CLEAR_TO_TAKEOFF` mark a call approved.
    pub answers: Vec<String>,
    /// The flight started with the engine running on the ground (at the lineup point, terrain_view.gd's ground
    /// start): taxi counts as approved.
    pub hot: bool,
}

/// The ground calls in their order (the clearances' order, training.md §8).
pub const GROUND_CALLS: [&str; 4] = ["startup", "taxi", "lineup", "takeoff"];

/// The air calls in menu order: the straight-in's "landing" (the original's Ctrl+T), then the overhead pattern's
/// (training.md §8): the initial, the break, downwind with the gear, final for a full stop, a touch-and-go or a low
/// approach, and the go-around.
pub const AIR_CALLS: [&str; 8] =
    ["landing", "initial", "break", "downwind", "final_stop", "final_touch_go", "final_low", "go_around"];

/// The radio menu's calls, in menu order (the user, 2026-11-13: "all radio calls should always be available. on ground
/// show only starting calls, in the air show landing"): every ground call and the radio check on the ground,
/// AIR_CALLS in the air.
pub fn radio_calls(s: &RadioNow) -> Vec<&'static str> {
    if s.on_ground { GROUND_CALLS.iter().copied().chain(["radio_check"]).collect() } else { AIR_CALLS.to_vec() }
}

/// The tower's answer (its template, radio.gd `MSG_TEMPLATES`) to the pattern call `id` (AIR_CALLS but "landing"),
/// None for another call. Initial: the runway, the wind and "report the break"; the break: "report gear down";
/// downwind: "report final", or "check gear down" with the gear up; final: with the runway not clear "go around,
/// runway not clear" (the tower orders the go-around), with the gear up "check gear down", else the clearance the
/// call asks for (to land, touch-and-go, low approach); the pilot's go-around: "roger" (AMC-69 §3.14.2).
pub fn pattern_answer(id: &str, gear_down: bool, runway_clear: bool) -> Option<&'static str> {
    let clear = |t| {
        if !runway_clear {
            "ACFT_GO_AROUND_RUNWAY"
        } else if !gear_down {
            "ACFT_GEARS_NOT_OPEN"
        } else {
            t
        }
    };
    Some(match id {
        "initial" => "ACFT_INITIAL",
        "break" => "ACFT_REPORT_GEAR",
        "downwind" if gear_down => "ACFT_REPORT_FINAL",
        "downwind" => "ACFT_GEARS_NOT_OPEN",
        "final_stop" => clear("ACFT_CLEAR_TO_LAND"),
        "final_touch_go" => clear("ACFT_CLEAR_TOUCH_GO"),
        "final_low" => clear("ACFT_CLEAR_LOW_APPROACH"),
        "go_around" => "ACFT_TOWER_ROGER",
        _ => return None,
    })
}

/// The ground call a call `id` needs first, in GROUND_CALLS' order, while its clearance is missing (the tower then
/// answers "negative, hold position, request … first"), else None: take-off before line-up, line-up before taxi, taxi
/// before start-up.
pub fn missing_before(id: &str, answers: &[String], hot: bool) -> Option<&'static str> {
    let c = Cleared::of(answers, hot);
    let held = [c.start, c.taxi, c.lineup, c.takeoff];
    let i = GROUND_CALLS.iter().position(|g| *g == id)?;
    (0..i).find(|&k| !held[k]).map(|k| GROUND_CALLS[k])
}

/// The call the moment expects next, marked in the training missions' menu: "startup" on the ground with the engine
/// off; "taxi" on the ground with the engine running, the avionics up and taxi not yet; at the holding point or past
/// it (no farther from the lineup point than `hold_m` + HOLDING_POINT_MARGIN_M) "lineup" with taxi approved and
/// line-up not yet, then "takeoff" with line-up approved and take-off not yet; "landing" in the air. A hot ground
/// start has taxi and line-up approved. None between the calls.
pub fn next_call(s: &RadioNow) -> Option<&'static str> {
    let Cleared { taxi, lineup, takeoff, .. } = Cleared::of(&s.answers, s.hot);
    let g = s.on_ground;
    let hold = g && s.lineup_m <= s.hold_m + HOLDING_POINT_MARGIN_M;
    [
        ("startup", g && !s.engine_on),
        ("taxi", g && s.engine_on && s.avionics && !taxi),
        ("lineup", hold && taxi && !lineup),
        ("takeoff", hold && lineup && !takeoff),
        ("landing", !g),
    ]
    .into_iter()
    .find_map(|(id, on)| on.then_some(id))
}

/// Scores the recording at `flight` against the readable mission file `mission` with the airbase files in `airbases`
/// (the CLI `iaf-training score` and the game's `IafTraining`).
pub fn score_files(flight: &std::path::Path, mission: &std::path::Path, airbases: &std::path::Path) -> Result<Debrief> {
    ensure!(airbases.is_dir(), "no airbases folder {} (give it as the third argument)", airbases.display());
    let read = |p: &std::path::Path| std::fs::read_to_string(p).with_context(|| p.display().to_string());
    let f = parse_flight(&read(flight)?).with_context(|| flight.display().to_string())?;
    let m: Value = serde_json::from_str(&read(mission)?).with_context(|| mission.display().to_string())?;
    let bases: Vec<_> = sim_bases::files(airbases)?;
    score(&f, &m, &bases)
}

// --- The flight's track ----------------------------------------------------------------------------------------------

/// The flight's phases, in the order they come (`track`).
pub const PHASES: [&str; 5] = ["startup", "taxi", "hold", "roll", "airborne"];
/// The jet moves on the ground faster than this (kt; the take-off's own figure for the taxi's start).
const MOVING_KT: f64 = 1.0;
/// A stop on the ground shorter than this is part of the taxi (s, inferred: a pause at a turn is not a hold).
const HOLD_MIN_S: f64 = 5.0;
/// The highest load in the air is marked from this many g (inferred: above a gentle turn's 1.15 g).
const PEAK_G_MIN: f64 = 1.3;
/// The track keeps at most this many samples (inferred: a point a pixel or two across the debrief's graphs).
const TRACK_POINTS: usize = 1200;
const FT_PER_M: f64 = 3.28084;

/// A marked moment of the flight: its event id (`ev_*` without the prefix), its time from the start (s), the graph it
/// marks ("speed", "agl", "g", or "" all three) and the value there (kt, ft or g).
#[derive(Debug, Clone, PartialEq)]
pub struct Moment {
    pub id: &'static str,
    pub t: f64,
    pub graph: &'static str,
    pub value: f64,
}

/// The debrief's view of a recording (modern-iaf/docs/front-end.md §13): its samples thinned to TRACK_POINTS, each with its phase
/// (index of PHASES); the phases' runs; the marked events; the lift-off's sample (in the thinned samples).
#[derive(Debug, Default)]
pub struct Track {
    pub samples: Vec<Sample>,
    pub phase: Vec<usize>,
    /// (phase, from, to): times from the start, s.
    pub runs: Vec<(usize, f64, f64)>,
    pub marks: Vec<Moment>,
    pub lift: Option<usize>,
}

/// The phases of every sample: the start-up until the jet first moves; on the ground then the taxi, a hold where it
/// stands HOLD_MIN_S or longer, the take-off roll from its start (`roll_start` on the mission's runway `rw`, else the
/// last moment below ROLL_START_KT) to the lift-off; airborne after it.
fn phases(s: &[Sample], lift: Option<usize>, rw: Option<&Runway>) -> Vec<usize> {
    let roll = lift.map(|l| match rw {
        Some(rw) => roll_start(s, l, rw).0,
        None => s[..l].iter().rposition(|x| x.speed_kt < ROLL_START_KT).unwrap_or(0),
    });
    let moved = s.iter().position(|x| x.speed_kt > MOVING_KT || !x.on_ground);
    let mut ph: Vec<usize> = (0..s.len())
        .map(|i| {
            if lift.is_some_and(|l| i >= l) && !s[i].on_ground {
                4
            } else if roll.is_some_and(|r| i >= r) && lift.is_some_and(|l| i < l) {
                3
            } else if moved.is_none_or(|m| i < m) {
                0
            } else if s[i].speed_kt <= MOVING_KT {
                2
            } else {
                1
            }
        })
        .collect();
    // A short stop is taxi.
    let mut i = 0;
    while i < ph.len() {
        let end = i + ph[i..].iter().take_while(|p| **p == ph[i]).count();
        if ph[i] == 2 && s[end - 1].t - s[i].t < HOLD_MIN_S {
            ph[i..end].fill(1);
        }
        i = end;
    }
    ph
}

/// The track of flight `f`, its take-off roll on the runway `rw` (a take-off mission's).
pub fn track(f: &Flight, rw: Option<&Runway>) -> Track {
    let s = &f.samples;
    if s.is_empty() {
        return Track::default();
    }
    let t0 = s[0].t;
    let lift = liftoff(s);
    let ph = phases(s, lift, rw);
    let mut runs: Vec<(usize, f64, f64)> = vec![];
    for (i, p) in ph.iter().enumerate() {
        match runs.last_mut() {
            Some(r) if r.0 == *p => r.2 = s[i].t - t0,
            _ => {
                if let Some(r) = runs.last_mut() {
                    r.2 = s[i].t - t0;
                }
                runs.push((*p, s[i].t - t0, s[i].t - t0));
            }
        }
    }
    let mut marks = vec![];
    let at = |i: usize, id: &'static str, graph: &'static str, value: f64| Moment { id, t: s[i].t - t0, graph, value };
    if let Some(l) = lift {
        marks.push(at(l, "liftoff", "speed", s[l].speed_kt.round()));
        let roll = ph.iter().position(|p| *p == 3).unwrap_or(l);
        if let Some(r) = rotation(s, roll, l).filter(|&r| s[r].g.is_some()) {
            marks.push(at(r, "rotation", "g", s[r].g.unwrap_or(1.0)));
        }
        if let Some(i) = (l..s.len()).find(|&i| !s[i].gear && !s[i].on_ground) {
            marks.push(at(i, "gear_up", "agl", (s[i].agl_m.unwrap_or(0.0) * FT_PER_M).round()));
        }
        let peak = (l..s.len())
            .filter(|&i| !s[i].on_ground)
            .max_by(|&a, &b| s[a].g.unwrap_or(0.0).total_cmp(&s[b].g.unwrap_or(0.0)));
        if let Some(p) = peak.filter(|&p| s[p].g.unwrap_or(0.0) >= PEAK_G_MIN) {
            marks.push(at(p, "peak_g", "g", s[p].g.unwrap_or(0.0)));
        }
    }
    for e in &f.events {
        let id = match e["event"].as_str() {
            Some("touchdown") => "touchdown",
            Some("crash") => "crash",
            Some("hit") => "hit",
            Some("eject") => "eject",
            _ => continue,
        };
        marks.push(Moment { id, t: e["t"].as_f64().unwrap_or(t0) - t0, graph: "", value: 0.0 });
    }
    marks.sort_by(|a, b| a.t.total_cmp(&b.t));
    // Thinned: every step-th sample and the last; the lift-off's sample kept.
    let step = s.len().div_ceil(TRACK_POINTS).max(1);
    let keep: Vec<usize> = (0..s.len()).filter(|&i| i % step == 0 || i + 1 == s.len() || Some(i) == lift).collect();
    Track {
        lift: lift.and_then(|l| keep.iter().position(|&i| i == l)),
        samples: keep.iter().map(|&i| s[i].clone()).collect(),
        phase: keep.iter().map(|&i| ph[i]).collect(),
        runs,
        marks,
    }
}

impl Track {
    /// As JSON for the debrief: times from the start (s) and the places (the sim's frame, a flat [x, y, …]) of the
    /// samples, their speed (kt), height above the ground (ft), load (g; empty without the column) and phase (index
    /// of `phases`); the phases' runs; the marks; the pins (start, lift-off, end: a sample's index); every phase's and
    /// mark's name in English and Hebrew.
    pub fn to_json(&self) -> Value {
        let r1 = |v: f64| (v * 10.0).round() / 10.0;
        let s = &self.samples;
        let t0 = s.first().map_or(0.0, |x| x.t);
        let has_g = s.iter().any(|x| x.g.is_some());
        let mut pins = vec![json!({"id": "start", "i": 0})];
        if let Some(l) = self.lift {
            pins.push(json!({"id": "liftoff", "i": l}));
        }
        if s.len() > 1 {
            pins.push(json!({"id": "end", "i": s.len() - 1}));
        }
        let ids: Vec<String> =
            PHASES.iter().map(|p| format!("ph_{p}")).chain(self.marks.iter().map(|m| format!("ev_{}", m.id))).collect();
        let strings = |lang: usize| -> Map<String, Value> {
            ids.iter().map(|id| (id.clone(), json!(fill(id, lang, &[])))).collect()
        };
        json!({
            "t": s.iter().map(|x| r1(x.t - t0)).collect::<Vec<_>>(),
            "at": s.iter().flat_map(|x| [r1(x.x), r1(x.y)]).collect::<Vec<_>>(),
            "speed_kt": s.iter().map(|x| x.speed_kt.round()).collect::<Vec<_>>(),
            "agl_ft": s.iter().map(|x| (x.agl_m.unwrap_or(0.0).max(0.0) * FT_PER_M).round()).collect::<Vec<_>>(),
            "g": if has_g { s.iter().map(|x| (x.g.unwrap_or(1.0) * 100.0).round() / 100.0).collect::<Vec<f64>>() } else { vec![] },
            "phase": self.phase,
            "phases": PHASES,
            "runs": self.runs.iter().map(|r| json!({"phase": r.0, "from": r1(r.1), "to": r1(r.2)})).collect::<Vec<_>>(),
            "marks": self.marks.iter().map(|m| json!({"id": m.id, "t": r1(m.t), "graph": m.graph, "value": (m.value * 10.0).round() / 10.0})).collect::<Vec<_>>(),
            "pins": pins,
            "strings": {"en": strings(0), "he": strings(1)},
        })
    }
}

/// The track of the recording at `flight` (`track`), its roll on the runway of the readable mission file `mission`
/// (a take-off's; the airbase files in `airbases`), else without one.
pub fn track_files(flight: &std::path::Path, mission: &std::path::Path, airbases: &std::path::Path) -> Result<Track> {
    let read = |p: &std::path::Path| std::fs::read_to_string(p).with_context(|| p.display().to_string());
    let f = parse_flight(&read(flight)?).with_context(|| flight.display().to_string())?;
    let rw = (|| -> Result<Runway> {
        let m: Value = serde_json::from_str(&read(mission)?)?;
        let bases: Vec<_> = sim_bases::files(airbases)?;
        let airbase = airbase_of(&m, &bases)?;
        let base = sim_bases::base(airbase, &mission.display().to_string())?;
        runway(airbase, base.mission_runway(&m).context("no runway")?)
    })()
    .ok();
    Ok(track(&f, rw.as_ref()))
}

/// Every fault the start-up switches and the cut-off recorded (`checklist` events with a `fault`, start.rs `press`).
fn start_faults(events: &[Value]) -> f64 {
    events.iter().filter(|e| e["event"] == "checklist" && e["fault"].is_string()).count() as f64
}

/// Throttle movements: the runs of samples in which the lever moves.
fn throttle_moves(s: &[Sample]) -> f64 {
    let mut moving = false;
    let mut n = 0;
    for w in s.windows(2) {
        let m = (w[1].throttle - w[0].throttle).abs() > THROTTLE_STEP;
        n += usize::from(m && !moving);
        moving = m;
    }
    n as f64
}

fn startup(f: &Flight, mission: String, budget: f64) -> Debrief {
    let s = &f.samples;
    let t0 = s[0].t;
    let has_rpm = s.iter().any(|x| x.rpm.is_some());
    let idle = if has_rpm {
        s.iter().find(|x| x.engine && x.rpm.unwrap_or(0.0) >= IDLE_RPM).map(|x| x.t - t0)
    } else {
        s.iter().find(|x| x.engine).map(|x| x.t - t0 + IDLE_WINDUP_S)
    };
    let has_avionics = s.iter().any(|x| x.avionics.is_some());
    let avionics = if has_avionics { s.iter().find(|x| x.avionics == Some(true)).map(|x| x.t - t0) } else { idle };
    let mut reasons = vec![];
    let up = idle.zip(avionics).map(|(i, a)| i.max(a));
    let checks = vec![Check {
        id: "goal_startup_time",
        args: vec![format!("{}", (budget / 60.0).round())],
        target: Figure::value(budget, "s"),
        bound: Bound::Max,
        flown: Figure { value: up, ..Figure::none("s") },
        mark: if up.is_some_and(|u| u <= budget) { Mark::Ok } else { Mark::Fail },
    }];
    match idle.zip(avionics) {
        _ if !s.iter().any(|x| x.engine) => reasons.push(Why::NoStart),
        None => reasons.push(Why::NotDone),
        Some((i, a)) if i.max(a) > budget => reasons.push(Why::OverTime),
        Some(_) => {}
    }
    // The model's figure is noted when the recording has no column of its own.
    let idle_item = match (has_rpm, idle) {
        (false, Some(_)) => noted("time_to_idle", idle, "s", "from_spool"),
        _ => item("time_to_idle", idle, "s"),
    };
    let av_item = match (has_avionics, avionics) {
        (false, Some(_)) => noted("time_to_avionics", avionics, "s", "with_idle"),
        _ => item("time_to_avionics", avionics, "s"),
    };
    Debrief {
        mission,
        kind: "startup",
        pass: reasons.is_empty(),
        reasons,
        items: vec![
            idle_item,
            av_item,
            item("throttle_moves", Some(throttle_moves(s)), ""),
            item("faults", Some(start_faults(&f.events)), ""),
        ],
        checks,
        combat: json!({}),
        ..Default::default()
    }
}

/// The player as a wingman is in position within this of its slot, m (iaf-ai flight.rs IN_POSITION_M at the standard
/// spacing).
const FORMATION_IN_M: f64 = 50.0;

/// The tests a lesson's `end` may name: the ones `holds` reads from the recording (training.md §16.3).
pub const END_TESTS: [&str; 9] =
    ["power_off", "engine_off", "idle", "aligned", "parked", "item", "called", "flight_landed", "tanker"];

/// Parked: on the ground, stopped, within this of the spot the flight started from, m (inferred: a shelter's pad).
pub const PARKED_M: f64 = 30.0;

/// Test `test` (END_TESTS) at sample `i` of the recording, in a flight of `count` jets.
// ponytail: each event test scans the events at every sample (samples x events per score); walk them once alongside
// the samples if a long lesson's score shows in the frame time.
fn holds(f: &Flight, i: usize, test: &str, count: usize) -> bool {
    let (s, x) = (&f.samples, &f.samples[i]);
    let before = |e: &&Value| e["t"].as_f64().is_some_and(|t| t <= x.t);
    let (name, arg) = test.split_once(':').unwrap_or((test, ""));
    match name {
        "power_off" => x.power == Some(0),
        // The fuel cut, whatever the RPM still is: the lesson ends with the instructor's closing words, not after the
        // spool-down (the user, 31 Dec 2026).
        "engine_off" => !x.engine,
        "idle" => x.engine && x.rpm.unwrap_or(0.0) >= IDLE_RPM,
        "aligned" => {
            let ins = |e: &&Value| e["event"] == "checklist" && e["step"] == "ins" && e["fault"].is_null();
            f.events.iter().filter(before).any(|e| ins(&e))
        }
        "parked" => x.on_ground && x.speed_kt < 1.0 && (x.x - s[0].x).hypot(x.y - s[0].y) <= PARKED_M,
        "item" => {
            let last = f.events.iter().rev().filter(before).find(|e| e["event"] == "checklist" && e["item"] == arg);
            last.is_some_and(|e| e["on"] != false)
        }
        // A call no one answered (the radio off or on another frequency) is not made, as in `Calls`' `called`.
        "called" => {
            (f.events.iter().filter(before)).any(|e| e["event"] == "radio" && e["call"] == arg && e["answer"] != "none")
        }
        // Every jet of the player's flight down: each AI jet's `landed` event (ai_flights.gd, the stop after its
        // roll) or its `flight_lost` (a jet lost counts for none: IafAi.facts' rule), and the player on the ground
        // after its flight.
        "flight_landed" => {
            let mut landed: Vec<u64> = (f.events.iter().filter(before))
                .filter(|e| e["event"] == "landed" || e["event"] == "flight_lost")
                .filter_map(|e| e["number"].as_u64())
                .collect();
            landed.sort_unstable();
            landed.dedup();
            let flew = s[..=i].iter().any(|y| !y.on_ground);
            x.on_ground && flew && landed.len() + 1 >= count
        }
        "tanker" => f.events.iter().filter(before).any(|e| e["event"] == "tanker" && e["call"] == arg),
        _ => false,
    }
}

/// The time from the start the lesson's end came (training.md §16.2): the first sample where every test of `end` has
/// failed at least once since the start and all hold; None before it.
pub fn end_at(f: &Flight, end: &[String], count: usize) -> Option<f64> {
    let mut failed = vec![false; end.len()];
    for i in 0..f.samples.len() {
        let now: Vec<bool> = end.iter().map(|t| holds(f, i, t, count)).collect();
        for (k, h) in now.iter().enumerate() {
            failed[k] |= !h;
        }
        if failed.iter().all(|x| *x) && now.iter().all(|x| *x) {
            return Some(f.samples[i].t - f.samples[0].t);
        }
    }
    None
}

/// A course lesson (training.md §16.2): passed when its end came (`end_at`) within the time budget; each of the
/// lesson's course items graded against its standard from what `measure` reads of the recording.
fn lesson(
    f: &Flight,
    mission_id: String,
    mission: &Value,
    airbases: &[Value],
    r: &Rules,
    calls: &[String],
) -> Result<Debrief> {
    let key = mission["lesson"].as_str().unwrap_or("");
    let c = course::course();
    // The pattern items' field: a mission with a runway has one; a lesson on the ground, without, has none.
    let field = if mission["runway"].is_string() { Some(Field::of(mission, airbases)?) } else { None };
    let jet = mission["start"]["unit"].as_str().unwrap_or("");
    let figures = c.figures(jet);
    let (p, l) = c.find(key).with_context(|| format!("{mission_id}: \"lesson\" {key} is no lesson of the course"))?;
    let Kind::Lesson { end, .. } = &r.kind else { bail!("{mission_id}: not a lesson") };
    let end = end_at(f, end, mission["start"]["count"].as_u64().unwrap_or(1) as usize);
    let mut reasons = vec![];
    match end {
        None => reasons.push(Why::LessonNotDone),
        Some(t) if t > r.time_budget_s => reasons.push(Why::OverTime),
        Some(_) => {}
    }
    let check_ride = c.is_check_ride(key);
    let came_at = failures(f);
    // Phase 3's items (a route's steerpoints, the ILS) in any lesson that grades them: its own and the later check
    // rides.
    let nav = Nav::of(f, mission, airbases).ok();
    let came = &came_at;
    let came: Vec<(&str, bool)> = came.iter().map(|x| (x.0.as_str(), f.samples[x.1].on_ground)).collect();
    let graded = c
        .graded_items(p, l, mission, &came)
        .into_iter()
        .filter_map(|id| {
            let i = c.item(&id)?;
            let (mut flown, mut at) = match nav.as_ref().and_then(|n| n.measure(f, &id, &came_at)) {
                Some(v) => v,
                None => measure(f, &id, mission, r, calls),
            };
            if let (None, Some(fd)) = (flown, &field) {
                (flown, at) = self::flown(f, &id, fd, figures);
            }
            // A check ride's emergency item its emergency gave no occasion for (course.rs emergency_only).
            if flown.is_none() && check_ride && c.emergency_only(p, &id) {
                return None;
            }
            if flown.is_none() && check_ride && no_bomb_left(f, &id) {
                return None;
            }
            let at = at.map(|k| [f.samples[k].x, f.samples[k].y]);
            Some(Graded { label: i.label.clone(), standard: i.standard(jet), flown, at, item: i.clone(), id })
        })
        .collect::<Vec<Graded>>();
    // A lesson passes when no item is Unsatisfactory (training.md §18.2.4): its end come with one is a fail.
    if reasons.is_empty() && graded.iter().any(|g| g.standard.grade(g.flown) == Grade::Unsatisfactory) {
        reasons.push(Why::ItemUnsat);
    }
    Ok(Debrief {
        mission: mission_id,
        kind: "lesson",
        pass: reasons.is_empty(),
        reasons,
        combat: json!({}),
        graded,
        ..Default::default()
    })
}

/// The bombs' item `id` could not be flown: the jet's last bomb of its kind hung on its station (the `hung` event's
/// `left`: the ones of the same name that can still leave).
fn no_bomb_left(f: &Flight, id: &str) -> bool {
    ["bomb_hits", "dive_angle_error", "release_height_error", "guided_hits"].contains(&id)
        && f.events.iter().any(|e| e["event"] == "hung" && e["left"].as_f64() == Some(0.0))
}

/// A lesson's targets to shoot down (training.md §16.11): its drones, and its aggressor round's engagements (one
/// aggressor to kill in each).
fn targets(mission: &Value) -> usize {
    let drones: u64 =
        mission["drones"].as_array().into_iter().flatten().map(|d| d["count"].as_u64().unwrap_or(1)).sum();
    drones as usize + mission["aggressor"]["setups"].as_array().map_or(0, Vec::len)
}

/// A course item's flown value from the recording (training.md §16.2), with the sample it was flown at (None for an
/// item of the whole flight); None: not flown, or no measure for the item yet (each phase adds its items' measures
/// here). An item None is Unsatisfactory, which fails its lesson (`item_unsat`).
fn measure(f: &Flight, id: &str, mission: &Value, r: &Rules, calls: &[String]) -> (Option<f64>, Option<usize>) {
    let s = &f.samples;
    let t0 = s[0].t;
    // (Nothing asked: the item is met, as a check ride flown in another's flight asks for no tower call.)
    let pct = |done: usize, of: usize| Some(if of == 0 { 100.0 } else { 100.0 * done as f64 / of as f64 });
    let ticked = |item: &str| {
        let last = f.events.iter().rev().find(|e| e["event"] == "checklist" && e["item"] == item);
        last.is_some_and(|e| e["on"] != false)
    };
    // The taxi's start: the first sample on the ground farther than TAXI_MOVED_M from the start.
    let moved = s.iter().find(|x| x.on_ground && (x.x - s[0].x).hypot(x.y - s[0].y) > TAXI_MOVED_M).map(|x| x.t);
    let whole = |v: Option<f64>| (v, None);
    match id {
        "checklist_items" => whole(pct(r.checklist.iter().filter(|i| ticked(i)).count(), r.checklist.len())),
        "tower_calls" | "flight_commands" => {
            // A flight command is "<command>:<addressee number>" (sim_flight.gd's radio event); a tower call has no
            // colon.
            let command = |c: &&String| c.rsplit_once(':').is_some_and(|(_, n)| n.parse::<u8>().is_ok());
            let asked: Vec<&String> = calls.iter().filter(|c| command(c) == (id == "flight_commands")).collect();
            let made = |c: &&String| f.events.iter().any(|e| e["event"] == "radio" && e["call"] == c.as_str());
            whole(pct(asked.iter().filter(|c| made(c)).count(), asked.len()))
        }
        // The player as a wingman (the recording's `formation` events, one a second in the air): the mean distance
        // from its slot once in position, within FORMATION_IN_M, after each of the lead's orders and outside its
        // tactical turns and the lead's turns in line abreast (`turning`); none before the first time in position.
        "formation_position" => {
            let (mut settled, mut sum, mut n) = (false, 0.0, 0usize);
            for e in &f.events {
                if e["event"] == "lead_order" {
                    settled = false;
                }
                if e["event"] != "formation" {
                    continue;
                }
                let Some(d) = e["slot_m"].as_f64() else { continue };
                if e["turning"] == true {
                    settled = false;
                    continue;
                }
                settled |= d <= FORMATION_IN_M;
                if settled {
                    (sum, n) = (sum + d, n + 1);
                }
            }
            whole((n > 0).then(|| sum / n as f64))
        }
        // From each of the lead's "rejoin" orders to the first second in position after it, s: the longest; none
        // without a rejoin order or with one never made.
        "rejoin_time" => {
            let mut worst: Option<f64> = None;
            let mut never = false;
            for (i, e) in f.events.iter().enumerate() {
                if !(e["event"] == "lead_order" && e["order"] == "rejoin") {
                    continue;
                }
                let t = e["t"].as_f64().unwrap_or(0.0);
                let back = f.events[i + 1..]
                    .iter()
                    .find(|x| x["event"] == "formation" && x["slot_m"].as_f64().is_some_and(|d| d <= FORMATION_IN_M));
                match back.and_then(|x| x["t"].as_f64()) {
                    Some(b) => worst = Some(worst.unwrap_or(0.0).max(b - t)),
                    None => never = true,
                }
            }
            whole(worst.filter(|_| !never))
        }
        // 1 when every jet of the player's flight landed by the recording's end (`holds`), else 0.
        "flight_landed" => {
            let count = mission["start"]["count"].as_u64().unwrap_or(1) as usize;
            whole(Some(if holds(f, s.len() - 1, "flight_landed", count) { 1.0 } else { 0.0 }))
        }
        // Placed where the later of the two came.
        "startup_time" => {
            let idle = s.iter().position(|x| x.engine && x.rpm.unwrap_or(0.0) >= IDLE_RPM);
            let av = s.iter().position(|x| x.avionics == Some(true));
            match (idle, av) {
                (Some(i), Some(a)) => (Some(s[i.max(a)].t - t0), Some(i.max(a))),
                _ => (None, None),
            }
        }
        // The INS knob's step (a lesson that asks for the `ins` item); without one (the F-35I) the self test's end,
        // the avionics up.
        "ins_aligned" => {
            let at = if r.checklist.iter().any(|i| i == "ins") {
                let ins = |e: &&Value| e["event"] == "checklist" && e["step"] == "ins" && e["fault"].is_null();
                f.events.iter().find(ins).and_then(|e| e["t"].as_f64())
            } else {
                s.iter().find(|x| x.avionics == Some(true)).map(|x| x.t)
            };
            whole(Some(if at.is_some_and(|t| moved.is_none_or(|m| t <= m)) { 1.0 } else { 0.0 }))
        }
        // The night lesson's lighting items (data/checklists' lesson-only items) the lesson asks for, all ticked.
        "night_lighting" => {
            let asked: Vec<&String> =
                r.checklist.iter().filter(|i| course::NIGHT_ITEMS.contains(&i.as_str())).collect();
            whole((!asked.is_empty()).then(|| if asked.iter().all(|i| ticked(i)) { 1.0 } else { 0.0 }))
        }
        "awacs_checkin" => whole(Some(awacs_checkin(f))),
        "vector_heading_error" => whole(vector_heading_error(f)),
        "tanker_contact_time" => whole(tanker_contact_time(f)),
        "tanker_disconnects" => whole(tanker_disconnects(f)),
        "fuel_taken" => whole(fuel_taken(f)),
        // The air-to-air phase (§16.11): the player's own kills (a drone shot down, an aggressor's simulated kill)
        // against the lesson's targets.
        "targets_killed" => {
            let mine = |e: &&Value| {
                (e["event"] == "kill" && e["air"] == true && e["assist"] != true)
                    || (e["event"] == "sim_kill" && e["by"] == "player")
            };
            let targets = targets(mission);
            whole(pct(f.events.iter().filter(mine).count().min(targets), targets))
        }
        // The air-to-air missiles fired with the target inside the missile's reach (its DLZ at the launch).
        "shots_in_reach" => {
            let shots: Vec<&Value> = f.events.iter().filter(|e| e["event"] == "shot").collect();
            let inside = |e: &&&Value| match (e["range_m"].as_f64(), e["min_m"].as_f64(), e["max_m"].as_f64()) {
                (Some(r), Some(lo), Some(hi)) => (lo..=hi).contains(&r),
                _ => false,
            };
            whole((!shots.is_empty()).then(|| 100.0 * shots.iter().filter(inside).count() as f64 / shots.len() as f64))
        }
        // Shot down: the aggressor's simulated kills of the player, and a real shoot-down.
        "times_killed" => {
            let killed = |e: &&Value| (e["event"] == "sim_kill" && e["by"] == "aggressor") || e["event"] == "shot_down";
            whole(Some(f.events.iter().filter(killed).count() as f64))
        }
        // The gun's tracking time over the round's engagements (aggressor.rs `tracking`); none flown: not flown.
        "tracking_time" => {
            let t: Vec<f64> = f
                .events
                .iter()
                .filter(|e| e["event"] == "engagement")
                .map(|e| e["tracked_s"].as_f64().unwrap_or(0.0))
                .collect();
            whole((!t.is_empty()).then(|| t.iter().sum()))
        }
        // The air-to-ground phase (§16.6): the dive deliveries' bombs on a target, their mean dive and height at the
        // release, placed at the first.
        "bomb_hits" | "dive_angle_error" | "release_height_error" => {
            let rel = releases(f);
            let dives: Vec<&Release> = rel.iter().filter(|r| r.dive_deg >= DIVE_MIN_DEG).collect();
            let mean = |v: &dyn Fn(&Release) -> f64| dives.iter().map(|r| v(r)).sum::<f64>() / dives.len() as f64;
            let v = match id {
                "bomb_hits" => share(dives.iter().map(|r| (r.hits, r.n))),
                _ if dives.is_empty() => None,
                "dive_angle_error" => Some(mean(&|r| r.dive_deg)),
                _ => Some(mean(&|r| s[r.k].agl_m.unwrap_or(0.0) * FT_PER_M)),
            };
            (v, dives.first().map(|r| r.k))
        }
        // The guided bombs (a GBU) released out of a dive, on a target.
        "guided_hits" => {
            let rel = releases(f);
            let guided = rel.iter().filter(|r| r.weapon.starts_with("GBU-") && r.dive_deg < DIVE_MIN_DEG);
            whole(share(guided.map(|r| (r.hits, r.n))))
        }
        // The gun's bursts with a round on a target: an `impact` of the gun from 5 s before the burst's end (the
        // recorder writes a burst at its end) to 3 s after.
        "strafe_hits" => {
            let bursts: Vec<f64> =
                f.events.iter().filter(|e| e["event"] == "fire" && e["gun"] == true).map(time).collect();
            let hit = |t: &f64| {
                f.events
                    .iter()
                    .any(|e| e["event"] == "impact" && e["gun"] == true && (t - 5.0..=t + 3.0).contains(&time(e)))
            };
            whole(
                (!bursts.is_empty())
                    .then(|| 100.0 * bursts.iter().filter(|t| hit(t)).count() as f64 / bursts.len() as f64),
            )
        }
        // The lowest height above the ground in the 15 s after each pass (a burst, a dive delivery), ft; placed there.
        "recovery_height" => {
            let mut passes: Vec<f64> =
                f.events.iter().filter(|e| e["event"] == "fire" && e["gun"] == true).map(time).collect();
            passes.extend(releases(f).iter().filter(|r| r.dive_deg >= DIVE_MIN_DEG).map(|r| s[r.k].t));
            let after = |k: &usize| passes.iter().any(|t| (*t..=t + 15.0).contains(&s[*k].t));
            let low = (0..s.len()).filter(|k| !s[*k].on_ground && s[*k].agl_m.is_some() && after(k));
            let k = low.min_by(|a, b| s[*a].agl_m.unwrap_or(0.0).total_cmp(&s[*b].agl_m.unwrap_or(0.0)));
            (k.and_then(|k| s[k].agl_m).map(|m| m * FT_PER_M), k)
        }
        // The threats phase (§16.13): the hits on the jet by an air-defence site's part (`hit` keyed `ad:N`, the
        // shooter; docs/ai.md §15), placed at the first; the time a site's part saw the jet in the air; the parts
        // the player destroyed (`kill` of an `ad:` key).
        // Not flown (None) without a site's `in_sight` or hit: the jet never came within a site's reach.
        "sam_hits" => {
            let seen = f.events.iter().any(|e| (e["event"] == "in_sight" || e["event"] == "hit") && site_key(e));
            let hits: Vec<&Value> = f.events.iter().filter(|e| e["event"] == "hit" && site_key(e)).collect();
            (seen.then_some(hits.len() as f64), hits.first().map(|e| sample_of(s, e)))
        }
        "inside_sam_reach" => seen_by_sites(f),
        // Lesson 8.1: from a site's first launch at the jet (`launch` keyed `ad:N`, the game's launch warning) to the
        // player's first countermeasure key at or after it (`countermeasure`), s; never pressed counts to the
        // recording's end. Placed at the launch; not flown without a site's launch.
        "countermeasure_time" => {
            let Some(l) = f.events.iter().find(|e| e["event"] == "launch" && site_key(e)) else { return (None, None) };
            let pressed =
                f.events.iter().filter(|e| e["event"] == "countermeasure").map(time).filter(|t| *t >= time(l));
            let end = s.last().map_or(time(l), |x| x.t);
            (Some(pressed.reduce(f64::min).unwrap_or(end) - time(l)), Some(sample_of(s, l)))
        }
        "sam_site_destroyed" => {
            whole(Some(f.events.iter().filter(|e| e["event"] == "kill" && site_key(e)).count() as f64))
        }
        _ => (None, None),
    }
}

/// An event about an air-defence site's part (docs/ai.md §15: its parts are the mission entities `ad:N`).
fn site_key(e: &Value) -> bool {
    e["key"].as_str().is_some_and(|k| k.starts_with("ad:"))
}

/// The time in the air a site's part saw the jet, s: from a part's `in_sight` to its `masked` (the recorder writes
/// them for an enemy within its sensor or weapon reach; the jet leaving the reach is a `masked`), any part counting;
/// placed where it began. None without a site's sight event.
fn seen_by_sites(f: &Flight) -> (Option<f64>, Option<usize>) {
    let sight: Vec<&Value> =
        f.events.iter().filter(|e| (e["event"] == "in_sight" || e["event"] == "masked") && site_key(e)).collect();
    if sight.is_empty() {
        return (None, None);
    }
    let (mut seeing, mut next) = (std::collections::BTreeSet::new(), 0);
    let (mut total, mut first) = (0.0, None);
    for k in 1..f.samples.len() {
        let x = &f.samples[k];
        while next < sight.len() && time(sight[next]) <= f.samples[k - 1].t {
            let key = sight[next]["key"].as_str().unwrap_or("");
            if sight[next]["event"] == "in_sight" {
                seeing.insert(key);
            } else {
                seeing.remove(key);
            }
            next += 1;
        }
        if !seeing.is_empty() && !x.on_ground {
            total += x.t - f.samples[k - 1].t;
            first.get_or_insert(k - 1);
        }
    }
    (Some(total), first)
}

// --- The flown items of the pattern phase (training.md §16.6) -------------------------------------------------------

/// The pattern's height above the field, ft (training.md §14: the initial at 1,500 ft).
const PATTERN_FT: f64 = 1_500.0;
/// The final's samples are graded from 50 to 1,000 ft above the ground (inferred: above the flare, below the final
/// turn's roll-out).
const FINAL_AGL_M: [f64; 2] = [15.0, 305.0];
/// Slow flight is flown above this height (m, about 3,000 ft: clear of the pattern; inferred) and held for this long
/// (s; inferred).
const SLOW_AGL_M: f64 = 900.0;
const SLOW_HOLD_S: f64 = 30.0;
/// A turn at the corner speed: the samples at this load factor or more (g; inferred: two thirds of 9 g).
const CORNER_G: f64 = 6.0;
/// A final left without a touchdown within this long is a go-around (s; inferred: the flare and float take less).
const GO_AROUND_S: f64 = 20.0;

/// The mission's airbase: every runway end (a touchdown on any counts), the runway in use (the initial and the final
/// are flown to it, as the call engine's tests: calls.rs `Calls::holds`) and the field's elevation (m).
struct Field {
    ends: Vec<Runway>,
    used: Runway,
    elevation_m: f64,
    /// The jet's gear-down speed limit, kt calibrated (its aircraft definition's `gear_limit`).
    gear_kcas: Option<f64>,
}

impl Field {
    fn of(mission: &Value, airbases: &[Value]) -> Result<Field> {
        let airbase = airbase_of(mission, airbases)?;
        let base = sim_bases::base(airbase, "start.base")?;
        let ends = base.runways.iter().flat_map(|r| r.designators.clone()).map(|d| runway(airbase, &d));
        let used = runway(airbase, base.mission_runway(mission).unwrap_or(""))?;
        let airframe = course::course().jets.get(mission["start"]["unit"].as_str().unwrap_or("")).cloned();
        let gear_kcas = airframe
            .and_then(|j| iaf_flight::airframe::get(j["airframe"].as_str()?)?.gear_limit.as_ref().map(|g| g.kcas));
        Ok(Field { ends: ends.collect::<Result<_>>()?, used, elevation_m: base.elevation, gear_kcas })
    }

    /// The runway end the jet at `x` is on, rolling or landing on its heading (within LEG_DEG).
    fn on(&self, x: &Sample) -> Option<&Runway> {
        self.ends.iter().find(|r| r.on(x.x, x.y) && angle(x.heading, r.heading).abs() <= LEG_DEG)
    }

    /// The jet at `x` flies toward the runway in use on its heading within `deg`: (m before the threshold, m off the
    /// centreline).
    fn toward(&self, x: &Sample, deg: f64) -> Option<(f64, f64)> {
        let r = &self.used;
        let (along, cross) = r.local(x.x, x.y);
        (angle(x.heading, r.heading).abs() <= deg && along < r.start_m).then_some((r.start_m - along, cross.abs()))
    }

    fn on_final(&self, x: &Sample) -> bool {
        let low = x.agl_m.is_some_and(|h| (FINAL_AGL_M[0]..=FINAL_AGL_M[1]).contains(&h));
        !x.on_ground && low && self.toward(x, FINAL_DEG).is_some_and(|(out, c)| out <= FINAL_M && c <= FINAL_CROSS_M)
    }
}

// --- The navigation and instruments phase's items (training.md §16.10) -----------------------------------------------

/// A steerpoint's turn: the samples within this of a steerpoint (m) are left out of the height held (inferred: a turn
/// to the next leg at 420 kt and 45° of bank is about 2 NM across).
const STEER_TURN_M: f64 = 1_852.0;
/// A steerpoint's pass is looked for on the first approach within 5 NM of it, m (inferred: a later leg home may come
/// nearer).
const PASS_M: f64 = 9_260.0;
/// One dot of the ILS: the ADI's full scale is two dots, ±2.5° on the localizer and ±0.7° on the glide slope
/// (iaf_flight::instruments::PNP_LOC_FULL_DEG, PNP_GS_FULL_DEG).
const LOC_DOT_DEG: f64 = 1.25;
const GS_DOT_DEG: f64 = 0.35;
/// The approach is graded from this far before the threshold (m, 4 NM) down to the decision height above the field
/// (ft; inferred).
const APPROACH_OUT_M: f64 = 7_408.0;
const DECISION_FT: f64 = 200.0;
/// The instrument approach's speed before the gear comes down, kt indicated (inferred).
pub const APPROACH_KT: f64 = 300.0;
/// The standby gains' limits (training.md §15): an angle of attack of 12° at most, 240 to 650 kt with the gear up.
const STBY_AOA_DEG: f64 = 12.0;
const STBY_KT: [f64; 2] = [240.0, 650.0];
/// The F-15s' flight control failure: below this, kt (TO 1F-15E-1 p. 3-24), from this long after it, s (inferred: the
/// lesson's cruise with the throttles brought back).
const CAS_KT: f64 = 250.0;
const CAS_SLOW_S: f64 = 120.0;
/// A fire at the engine start: the engine off this soon after it, s (inferred).
const FIRE_CUT_S: f64 = 60.0;

/// A steerpoint of the mission's route: its place in the engine frame, its altitude (m), its planned speed (km/h),
/// on a low-level leg the height above the ground it is flown at (`agl_ft`, ft), and whether it is the route's target
/// (`target`: a strike's aim, released on from afar, not overflown).
struct Steer {
    at: [f64; 2],
    alt_m: f64,
    kmh: f64,
    agl_ft: Option<f64>,
    target: bool,
}

/// The mission's route and runway for the navigation phase's items (training.md §16.10), and the field's elevation (m).
struct Nav {
    route: Vec<Steer>,
    runway: Option<Runway>,
    field_m: f64,
}

/// The time a failure's altitude is graded from its start, s (inferred: the first minute, while the pilot reads the
/// lights and runs the steps).
const FAILURE_HOLD_S: f64 = 60.0;

impl Nav {
    fn of(f: &Flight, mission: &Value, airbases: &[Value]) -> Result<Nav> {
        let mut route = vec![];
        for p in mission["route"].as_array().into_iter().flatten() {
            route.push(Steer {
                at: sim::place(p, "route")?,
                alt_m: p["alt_m"].as_f64().unwrap_or(0.0),
                kmh: p["speed_kmh"].as_f64().unwrap_or(0.0),
                agl_ft: p["agl_ft"].as_f64(),
                target: p["target"].as_bool().unwrap_or(false),
            });
        }
        let runway = match mission["runway"].as_str() {
            Some(d) => Some(runway(airbase_of(mission, airbases)?, d)?),
            None => None,
        };
        let s0 = &f.samples[0];
        Ok(Nav { route, runway, field_m: s0.alt_m.unwrap_or(0.0) - s0.agl_m.unwrap_or(0.0) })
    }

    /// Each steerpoint's pass in order: the airborne sample nearest it after the pass before, with its distance (m).
    fn passes(&self, s: &[Sample]) -> Vec<(usize, f64)> {
        let mut out: Vec<(usize, f64)> = vec![];
        for p in &self.route {
            let from = out.last().map_or(0, |x| x.0);
            let d = |i: usize| (i, (s[i].x - p.at[0]).hypot(s[i].y - p.at[1]));
            let air = || (from..s.len()).filter(|&i| !s[i].on_ground).map(d);
            // The nearest sample of the first approach within PASS_M, else the nearest of the rest of the flight.
            let near = match air().find(|x| x.1 <= PASS_M) {
                Some((a, _)) => (a..s.len())
                    .take_while(|&i| !s[i].on_ground && d(i).1 <= PASS_M)
                    .map(d)
                    .min_by(|a, b| a.1.total_cmp(&b.1)),
                None => air().min_by(|a, b| a.1.total_cmp(&b.1)),
            };
            match near {
                Some(n) => out.push(n),
                None => break,
            }
        }
        out
    }

    /// The planned time from steerpoint 1 to the last, s: each leg at the speed of the steerpoint it flies to.
    fn planned_s(&self) -> f64 {
        let leg = |w: &[Steer]| (w[1].at[0] - w[0].at[0]).hypot(w[1].at[1] - w[0].at[1]) / (w[1].kmh / 3.6);
        self.route.windows(2).filter(|w| w[1].kmh > 0.0).map(leg).sum()
    }

    /// Phase 3's item `id` (training.md §16.10): (the flown value, its sample); None for an item this does not
    /// measure. `came`: the flight's failures with the sample each came at.
    fn measure(&self, f: &Flight, id: &str, came: &[(String, usize)]) -> Option<(Option<f64>, Option<usize>)> {
        let s = &f.samples;
        let own = |i: &usize| s[*i].ap_mode == 0.0 && !s[*i].on_ground;
        // The largest of (value, sample) by magnitude, its sign kept.
        let worst = |v: &mut dyn Iterator<Item = (f64, usize)>| -> (Option<f64>, Option<usize>) {
            match v.max_by(|a, b| a.0.abs().total_cmp(&b.0.abs())) {
                Some((x, i)) => (Some(x), Some(i)),
                None => (None, None),
            }
        };
        let passes = self.passes(s);
        let whole = passes.len() == self.route.len() && self.route.len() > 1;
        // The pilot's samples on leg k (from steerpoint k-1 to k, 1 the second), out of each steerpoint's turn.
        let leg = |k: usize| {
            let (a, b) = (passes[k - 1].0, passes[k].0);
            (a..=b)
                .filter(own)
                .filter(move |&i| self.route.iter().all(|p| (s[i].x - p.at[0]).hypot(s[i].y - p.at[1]) > STEER_TURN_M))
        };
        let v = match id {
            // A target steerpoint is released on from afar (lesson 8.3's site), so its miss is not graded.
            "steerpoint_miss" if !self.route.is_empty() => worst(
                &mut passes
                    .iter()
                    .enumerate()
                    .filter(|(k, _)| !self.route[*k].target)
                    .map(|(_, &(i, d))| (d / 1852.0, i)),
            ),
            "time_on_target" if whole => {
                let (a, b) = (passes[0].0, passes[passes.len() - 1].0);
                (Some(s[b].t - s[a].t - self.planned_s()), Some(b))
            }
            // The failures' first minute in the air (a failure on the ground left out); without one, the level legs
            // between two steerpoints at one altitude, neither of them low.
            "altitude_error" if !came.is_empty() || whole => {
                let air: Vec<usize> = came.iter().map(|c| c.1).filter(|&i| !s[i].on_ground).collect();
                if !air.is_empty() {
                    worst(&mut air.iter().flat_map(|&i| {
                        (i..s.len())
                            .take_while(move |&k| s[k].t - s[i].t <= FAILURE_HOLD_S)
                            .filter(own)
                            .map(move |k| ((s[k].alt_m.unwrap_or(0.0) - s[i].alt_m.unwrap_or(0.0)) * FT_PER_M, k))
                    }))
                } else {
                    let level = |k: &usize| {
                        let (a, b) = (&self.route[k - 1], &self.route[*k]);
                        course::level_leg([a.agl_ft.is_some(), b.agl_ft.is_some()], [a.alt_m, b.alt_m])
                    };
                    // A lesson's fight (the aggressor's round, its `fight` event) ends the route's legs.
                    let fight = f
                        .events
                        .iter()
                        .find(|e| e["event"] == "fight" && e["state"] == "on")
                        .and_then(|e| e["t"].as_f64())
                        .unwrap_or(f64::INFINITY);
                    worst(&mut (1..passes.len()).filter(level).flat_map(|k| {
                        let alt = self.route[k].alt_m;
                        leg(k)
                            .filter(move |&i| s[i].t < fight)
                            .map(move |i| ((s[i].alt_m.unwrap_or(0.0) - alt) * FT_PER_M, i))
                    }))
                }
            }
            "low_level_height_error" if whole => {
                let low = |k: &usize| self.route[k - 1].agl_ft.is_some() && self.route[*k].agl_ft.is_some();
                worst(&mut (1..passes.len()).filter(low).flat_map(|k| {
                    let h = self.route[k].agl_ft.unwrap_or(0.0);
                    leg(k).filter_map(move |i| Some((s[i].agl_m? * FT_PER_M - h, i)))
                }))
            }
            "localizer_deviation" | "glideslope_deviation" | "approach_speed_error" => {
                let rw = self.runway.as_ref()?;
                let lineup = rw.start_m + sim_bases::LINEUP_IN_M;
                // (along before the lineup point m, the localizer's and the glide slope's deviation, deg).
                let ils = |x: &Sample| {
                    let (along, right) = rw.local(x.x, x.y);
                    let out = lineup - along;
                    // The sim's localizer runs down the runway's heading through the lineup point (`airbase::ils`).
                    let loc = -right.atan2(out).to_degrees();
                    let gs =
                        (x.alt_m.unwrap_or(0.0) - self.field_m).atan2(out).to_degrees() - sim_bases::GLIDE_PATH_DEG;
                    (out, loc, gs)
                };
                let toward = |x: &Sample| angle(x.heading, rw.heading).abs() <= 30.0;
                let final_ = |i: &usize| {
                    let (out, _, _) = ils(&s[*i]);
                    let h = s[*i].agl_m.unwrap_or(0.0) * FT_PER_M;
                    toward(&s[*i]) && (0.0..=APPROACH_OUT_M).contains(&out) && h >= DECISION_FT
                };
                match id {
                    "localizer_deviation" => worst(
                        &mut (0..s.len()).filter(own).filter(final_).map(|i| (ils(&s[i]).1.abs() / LOC_DOT_DEG, i)),
                    ),
                    "glideslope_deviation" => worst(
                        &mut (0..s.len()).filter(own).filter(final_).map(|i| (ils(&s[i]).2.abs() / GS_DOT_DEG, i)),
                    ),
                    // Before the gear: from the last steerpoint (the approach fix) to the gear down.
                    "approach_speed_error" => {
                        let from = passes.last().map_or(0, |p| p.0);
                        let to = (from..s.len()).find(|&i| s[i].gear && !s[i].on_ground).unwrap_or(from);
                        worst(&mut (from..to).filter(own).map(|i| {
                            (
                                iaf_avionics::release::kcas(s[i].speed_kt / 1.943_844, s[i].alt_m.unwrap_or(0.0))
                                    - APPROACH_KT,
                                i,
                            )
                        }))
                    }
                    _ => (None, None),
                }
            }
            _ => return None,
        };
        Some(v)
    }
}

/// The flight's failure events: (its id, the sample it came at).
fn failures(f: &Flight) -> Vec<(String, usize)> {
    let s = &f.samples;
    f.events
        .iter()
        .filter(|e| e["event"] == "failure")
        .map(|e| (e["failure"].as_str().unwrap_or("").to_string(), sample_of(s, e)))
        .collect()
}

/// The jet's mass (kg) at the lift-off at sample `lift` as flown: the lift-off event's `mass_kg` (its empty mass, the
/// fuel and the stores); None in a recording without it.
fn liftoff_mass(f: &Flight, lift: usize) -> Option<f64> {
    let s = &f.samples;
    f.events
        .iter()
        .filter(|e| e["event"] == "lift-off")
        .find(|e| sample_of(s, e).abs_diff(lift) <= 2)
        .and_then(|e| e["mass_kg"].as_f64())
}

/// Sample `x`'s calibrated airspeed (kt): its speed at its altitude (the course's references are calibrated).
fn kcas(x: &Sample) -> f64 {
    iaf_avionics::release::kcas(x.speed_kt / 1.943_844, x.alt_m.unwrap_or(0.0))
}

/// The sample at event `e`'s time (the first at or after it; the last after the recording's end).
fn sample_of(s: &[Sample], e: &Value) -> usize {
    let t = e["t"].as_f64().unwrap_or(s[0].t);
    s.partition_point(|x| x.t < t).min(s.len() - 1)
}

/// The largest of `v` (value, sample) with its sample.
fn worst(v: impl Iterator<Item = (f64, usize)>) -> (Option<f64>, Option<usize>) {
    v.max_by(|a, b| a.0.total_cmp(&b.0)).map_or((None, None), |(x, i)| (Some(x), Some(i)))
}

/// A pattern-phase item's flown value (training.md §16.6) against the mission's field and the jet's figures, with the
/// sample it was flown at for the debrief's marker (the lift-off for the take-off's items, the worst touchdown for the
/// landing's, the highest load, the failure's start; None for an item of a stretch of the flight). None: not flown,
/// or an item of another phase. The samples the instructor flies (the autopilot on: the demonstration) are left out.
fn flown(
    f: &Flight,
    id: &str,
    field: &Field,
    fig: Option<&iaf_flight::airframe::CourseFigures>,
) -> (Option<f64>, Option<usize>) {
    let s = &f.samples;
    let own = |x: &Sample| x.ap_mode == 0.0;
    let air = || s.iter().enumerate().filter(|(_, x)| own(x) && !x.on_ground);
    let ft = |m: f64| m * FT_PER_M;
    let at = |v: Option<f64>, i: usize| (v, v.map(|_| i));
    // The pilot's touchdowns on a runway: (the end, the sample, the sink rate m/s).
    let touchdowns = || {
        f.events.iter().filter(|e| e["event"] == "touchdown").filter_map(|e| {
            let i = sample_of(s, e);
            let rw = field.on(&s[i]).filter(|_| own(&s[i]))?;
            Some((rw, i, e["sink_ms"].as_f64().unwrap_or(0.0)))
        })
    };
    // The pilot's first take-off: the lift-off and the runway end it rolled on.
    let takeoff = (1..s.len())
        .find(|&i| s[i - 1].on_ground && !s[i].on_ground && own(&s[i]))
        .and_then(|lift| Some((lift, field.on(&s[lift - 1])?)));
    let after = |id: &'static str| failures(f).into_iter().filter(move |(k, _)| k == id).map(|(_, i)| i);
    let idle = |x: &Sample| x.engine && x.rpm.unwrap_or(0.0) >= IDLE_RPM;
    // After a flameout: the first sample of the engine at idle again in the air, once it had run down.
    let relit = |r: &[Sample]| {
        let down = r.iter().position(|x| !idle(x))?;
        r[down..].iter().position(|x| !x.on_ground && idle(x)).map(|k| down + k)
    };
    let lever = iaf_flight::sixdof::failures::FIRE_MIN_LEVER;
    // A fire of the engine start or the taxi, not of the take-off roll.
    let standing = |x: &Sample| x.on_ground && x.speed_kt < iaf_flight::sixdof::failures::ROLL_START_KT;
    let none = (None, None);
    match id {
        "max_centreline_offset" => {
            let Some((lift, rw)) = takeoff else { return none };
            let (roll, _) = roll_start(s, lift, rw);
            let v = s[roll..lift].iter().map(|x| rw.local(x.x, x.y).1.abs()).reduce(f64::max);
            at(v, lift)
        }
        "liftoff_speed_error" => {
            let (Some((lift, _)), Some(fig)) = (takeoff, fig) else { return none };
            // The jet's mass at the lift-off as flown (its event's `mass_kg`: the jet's own empty mass, the fuel and the
            // stores), else the course's empty mass and the fuel; calibrated, as the reference (the model's lift-off at
            // sea level): Ramon's 2,100 ft adds 3 % true.
            let kg = liftoff_mass(f, lift).unwrap_or(fig.empty_kg + s[lift].fuel_kg);
            at(Some(kcas(&s[lift]) - interpolate(&fig.takeoff_kt, kg)), lift)
        }
        "gear_up_time" => {
            let Some((lift, _)) = takeoff else { return none };
            at(s[lift..].iter().find(|x| !x.gear && !x.on_ground).map(|x| x.t - s[lift].t), lift)
        }
        "touchdown_distance" => {
            worst(touchdowns().map(|(rw, i, _)| ((rw.local(s[i].x, s[i].y).0 - rw.start_m).abs(), i)))
        }
        "landing_centreline" => worst(touchdowns().map(|(rw, i, _)| (rw.local(s[i].x, s[i].y).1.abs(), i))),
        "sink_rate" => worst(touchdowns().map(|(_, i, sink)| (ft(sink.abs()), i))),
        "pattern_altitude_error" => worst(air().filter(|(_, x)| !x.gear).filter_map(|(i, x)| {
            let (out, cross) = field.toward(x, LEG_DEG)?;
            let on = (INITIAL_M[0]..=INITIAL_M[1]).contains(&out) && cross <= INITIAL_CROSS_M;
            let above = ft(x.alt_m? - field.elevation_m);
            on.then(|| ((above - PATTERN_FT).abs(), i))
        })),
        "final_aoa_error" => {
            let Some(fig) = fig else { return none };
            let a: Vec<f64> = air().filter(|(_, x)| x.gear && field.on_final(x)).filter_map(|(_, x)| x.aoa).collect();
            ((!a.is_empty()).then(|| a.iter().sum::<f64>() / a.len() as f64 - fig.final_aoa_deg), None)
        }
        "go_around_height" => {
            // Each run of the pilot's samples on final not followed by a touchdown within GO_AROUND_S: a go-around;
            // its lowest height.
            let mut lowest: Option<(f64, usize)> = None;
            let mut run: Option<(f64, usize)> = None;
            for (i, x) in s.iter().enumerate().filter(|(_, x)| own(x)) {
                if field.on_final(x) {
                    let h = x.agl_m.unwrap_or(0.0);
                    run = Some(run.filter(|r| r.0 <= h).unwrap_or((h, i)));
                } else if let Some(r) = run.take() {
                    let landed = s[i..].iter().take_while(|y| y.t - x.t <= GO_AROUND_S).any(|y| y.on_ground);
                    if !landed && lowest.is_none_or(|l| r.0 < l.0) {
                        lowest = Some(r);
                    }
                }
            }
            lowest.map_or(none, |(h, i)| (Some(ft(h)), Some(i)))
        }
        "max_g" => worst(air().filter_map(|(i, x)| Some((x.g?, i)))),
        "airspeed_error" => {
            // The slow flight: the SLOW_HOLD_S stretch above SLOW_AGL_M held nearest the jet's slow speed, its largest
            // deviation from it. ponytail: every window is scanned, O(n × window); fine for a lesson's recording.
            let Some(fig) = fig else { return none };
            let high: Vec<&Sample> =
                air().map(|(_, x)| x).filter(|x| x.agl_m.is_some_and(|h| h >= SLOW_AGL_M)).collect();
            let mut best: Option<f64> = None;
            for (i, a) in high.iter().enumerate() {
                let w: Vec<&&Sample> = high[i..].iter().take_while(|b| b.t - a.t <= SLOW_HOLD_S).collect();
                if w.last().is_none_or(|b| b.t - a.t < SLOW_HOLD_S * 0.9) {
                    continue;
                }
                let dev = w.iter().map(|b| (kcas(b) - fig.slow_kt).abs()).fold(0.0, f64::max);
                best = Some(best.map_or(dev, |d| d.min(dev)));
            }
            (best, None)
        }
        "corner_speed_error" => {
            let Some(fig) = fig else { return none };
            let v: Vec<f64> = air().filter(|(_, x)| x.g.is_some_and(|g| g >= CORNER_G)).map(|(_, x)| kcas(x)).collect();
            ((!v.is_empty()).then(|| v.iter().sum::<f64>() / v.len() as f64 - fig.corner_kt), None)
        }
        "abort_stopped" => {
            // A fire on the take-off roll (one at the engine start gives no abort): stopped on the runway before any lift-off.
            let Some(i) = after("engine_fire").find(|&i| s[i].on_ground && !standing(&s[i])) else {
                return none;
            };
            let rest = &s[i..];
            let lift = rest.iter().position(|x| !x.on_ground).unwrap_or(rest.len());
            let stopped = rest[..lift].iter().any(|x| x.speed_kt < STOPPED_KT && field.on(x).is_some());
            at(Some(if stopped { 1.0 } else { 0.0 }), i)
        }
        "fire_throttle_time" => {
            // Each fire, the worst: never throttled back counts to the recording's end. One at the start: the engine off.
            let end = s[s.len() - 1].t;
            worst(after("engine_fire").map(|i| {
                let start = standing(&s[i]);
                let back = |x: &&Sample| if start { !x.engine } else { x.throttle <= lever };
                (s[i..].iter().find(back).map_or(end, |x| x.t) - s[i].t, i)
            }))
        }
        "emergency_checklist" => {
            // The steps of each failure the recording shows, done after it (ponytail: the throttle, the stop, the
            // engine and the relight only; switches the recording lacks, MASTER FUEL or the JFS, are not counted).
            let (mut done, mut of) = (0, 0);
            for (id, i) in failures(f) {
                let rest = &s[i..];
                let steps: Vec<bool> = match id.as_str() {
                    // At the start: the engine off soon, not at the parking.
                    "engine_fire" if standing(&s[i]) => {
                        vec![rest.iter().any(|x| !x.engine && x.t - s[i].t <= FIRE_CUT_S)]
                    }
                    "engine_fire" if s[i].on_ground => vec![
                        rest.iter().any(|x| x.throttle <= lever),
                        rest.iter().any(|x| x.on_ground && x.speed_kt < STOPPED_KT),
                        rest.iter().any(|x| x.on_ground && !x.engine),
                    ],
                    "engine_fire" => vec![rest.iter().any(|x| x.throttle <= lever), rest.iter().any(|x| x.on_ground)],
                    // The throttle to OFF, then the engine relit in the air. A twin's failed engine has a throttle of
                    // its own (the F-15I's, keys.json record 301) that the recording does not carry; a relight needs
                    // the throttle through OFF on every jet (flight.rs `start_step`), so the relight counts it.
                    "flameout" => {
                        let relit = relit(rest);
                        // The landing's idle after the relight is no OFF step.
                        let off = rest.iter().position(|x| x.throttle <= 0.0);
                        let back = off.filter(|o| relit.is_none_or(|r| *o <= r)).or(relit);
                        vec![back.is_some(), back.is_some_and(|k| relit.is_some_and(|r| r >= k))]
                    }
                    // The systems failures (training.md §16.10): their limits held after them, and a landing on a runway.
                    "standby_gains" => vec![
                        rest.iter()
                            .filter(|x| own(x) && !x.on_ground)
                            .all(|x| x.aoa.is_none_or(|a| a <= STBY_AOA_DEG + 0.5)),
                        rest.iter()
                            .filter(|x| own(x) && !x.on_ground && !x.gear)
                            .all(|x| (STBY_KT[0] - 10.0..=STBY_KT[1]).contains(&kcas(x))),
                        touchdowns().any(|(_, k, _)| k > i),
                    ],
                    // The displays back on the EPU: the power down below the displays', then up again.
                    "gen_epu" => {
                        let dark = rest.iter().position(|x| x.power.is_some_and(|p| p < 2));
                        vec![
                            dark.is_some_and(|k| rest[k..].iter().any(|x| x.power == Some(2))),
                            touchdowns().any(|(_, k, _)| k > i),
                        ]
                    }
                    // The F-15s' CAS axes and ratios: slowed below 250 kt (TO 1F-15E-1 p. 3-24), and a landing.
                    l if l.starts_with("cas_") || l.ends_with("_ratio") => vec![
                        rest.iter()
                            .filter(|x| own(x) && !x.on_ground && x.t >= s[i].t + CAS_SLOW_S)
                            .all(|x| kcas(x) <= CAS_KT + 10.0),
                        touchdowns().any(|(_, k, _)| k > i),
                    ],
                    "gear_fault" => vec![
                        rest.iter()
                            .filter(|x| own(x) && !x.on_ground)
                            .all(|x| field.gear_kcas.is_none_or(|g| kcas(x) <= g + 10.0)),
                        touchdowns().any(|(_, k, _)| k > i),
                    ],
                    "hyd_a" | "hyd_b" | "gen_main" | "gen_both" | "trim_runaway" | "xfer_pump" | "ab_blowout"
                    | "ab_no_relight" | "hung_store" | "hung_store_stuck" | "gear_unsafe_l" | "gear_unsafe_r" => {
                        vec![touchdowns().any(|(_, k, _)| k > i)]
                    }
                    // The F-15s' emergencies (TO 1F-15E-1 section III): the steps that end one ended it (the
                    // recording's `failure_over`), and a landing.
                    l if Failure::from_id(l).is_some_and(Failure::emergency) => {
                        let landed = touchdowns().any(|(_, k, _)| k > i);
                        let over = f
                            .events
                            .iter()
                            .any(|e| e["event"] == "failure_over" && e["failure"] == l && sample_of(s, e) >= i);
                        if Failure::from_id(l).is_some_and(Failure::has_end) {
                            vec![over, landed]
                        } else {
                            vec![landed]
                        }
                    }
                    l if l.starts_with("leak_") => vec![touchdowns().any(|(_, k, _)| k > i)],
                    _ => vec![],
                };
                of += steps.len();
                done += steps.iter().filter(|d| **d).count();
            }
            ((of > 0).then(|| 100.0 * done as f64 / of as f64), None)
        }
        "airstart_done" => {
            let Some(i) = after("flameout").next() else { return none };
            at(Some(if relit(&s[i..]).is_some() { 1.0 } else { 0.0 }), i)
        }
        "flameout_landing" => {
            let Some(i) = after("flameout").next() else { return none };
            at(Some(if touchdowns().any(|(_, k, _)| k > i) { 1.0 } else { 0.0 }), i)
        }
        // On the ground off the runways (a take-off roll or a landing's roll-out on a runway end's heading is no taxi).
        "taxi_speed" => worst(
            s.iter()
                .enumerate()
                .filter(|(_, x)| own(x) && x.on_ground && field.on(x).is_none())
                .map(|(i, x)| (x.speed_kt, i)),
        ),
        _ => none,
    }
}

/// The flight's AWACS requests (the `radio` events `awacs:<request>`, docs/ai.md §24.5): (time, request, answer).
fn awacs_calls(f: &Flight) -> impl Iterator<Item = (f64, &str, &str)> {
    f.events.iter().filter_map(|e| {
        let r = e["call"].as_str()?.strip_prefix("awacs:")?;
        (e["event"] == "radio").then(|| (e["t"].as_f64().unwrap_or(0.0), r, e["answer"].as_str().unwrap_or("")))
    })
}

/// `awacs_checkin`: 1 when the pilot checked in with the AWACS before any other request to it, else 0.
fn awacs_checkin(f: &Flight) -> f64 {
    if awacs_calls(f).next().is_some_and(|c| c.1 == "checkin") { 1.0 } else { 0.0 }
}

/// A vector is flown from this long after it was given (the turn onto it) to this long after, or to the next AWACS
/// request, s (inferred: a turn of 180° at 3°/s takes a minute).
const VECTOR_FROM_S: f64 = 30.0;
const VECTOR_TO_S: f64 = 90.0;

/// `vector_heading_error`: over each vector the controller gave (an answer with its heading, "vector 040"), the mean
/// distance of the jet's heading from it in the air while it is flown (`VECTOR_FROM_S` to `VECTOR_TO_S` after it, to
/// the next request); the mean over the vectors, deg. None without a vector flown.
fn vector_heading_error(f: &Flight) -> Option<f64> {
    let calls: Vec<(f64, &str, &str)> = awacs_calls(f).collect();
    let mut per = vec![];
    for (k, &(t, req, answer)) in calls.iter().enumerate() {
        // The heading, the answer's first three-digit number ("Kidon 1, vector 040, 25 miles, target.").
        let Some(h) = req.starts_with("vector_").then(|| vector_of(answer)).flatten() else { continue };
        let end = calls.get(k + 1).map_or(t + VECTOR_TO_S, |c| c.0.min(t + VECTOR_TO_S));
        let errs: Vec<f64> = f
            .samples
            .iter()
            .filter(|x| !x.on_ground && x.t >= t + VECTOR_FROM_S && x.t <= end)
            .map(|x| angle(x.heading, h).abs())
            .collect();
        if !errs.is_empty() {
            per.push(errs.iter().sum::<f64>() / errs.len() as f64);
        }
    }
    (!per.is_empty()).then(|| per.iter().sum::<f64>() / per.len() as f64)
}

/// The heading a vector's answer names: its first run of exactly three digits.
fn vector_of(answer: &str) -> Option<f64> {
    answer.split(|c: char| !c.is_ascii_digit()).find(|w| w.len() == 3).and_then(|w| w.parse().ok())
}

/// The tanker's events for the player (`tanker` events, shared/ai/tanker.gd): (time, call, the event).
fn tanker_events(f: &Flight) -> impl Iterator<Item = (f64, &str, &Value)> {
    f.events
        .iter()
        .filter(|e| e["event"] == "tanker")
        .map(|e| (e["t"].as_f64().unwrap_or(0.0), e["call"].as_str().unwrap_or(""), e))
}

/// `tanker_contact_time`: from the join-up (within 1 NM of the tanker) to the boom's first contact, s.
fn tanker_contact_time(f: &Flight) -> Option<f64> {
    let joined = tanker_events(f).find(|e| e.1 == "joined")?.0;
    Some(tanker_events(f).find(|e| e.1 == "contact" && e.0 >= joined)?.0 - joined)
}

/// The disconnects the pilot planned: the tanks full, the disconnect button, the door closed (`iaf_ai::tanker`'s
/// reason, the event's `why`).
const PLANNED_DISCONNECTS: [&str; 3] = ["full", "button", "door"];

/// `tanker_disconnects`: the unplanned ones, a breakaway or the boom's envelope left; a breakaway's own disconnect
/// (the same moment) counts once. None before the first contact.
fn tanker_disconnects(f: &Flight) -> Option<f64> {
    tanker_events(f).find(|e| e.1 == "contact")?;
    let breakaways: Vec<f64> = tanker_events(f).filter(|e| e.1 == "breakaway").map(|e| e.0).collect();
    let limits = tanker_events(f).filter(|e| {
        e.1 == "disconnect"
            && !PLANNED_DISCONNECTS.contains(&e.2["why"].as_str().unwrap_or(""))
            && !breakaways.iter().any(|t| (t - e.0).abs() < 0.5)
    });
    Some((breakaways.len() + limits.count()) as f64)
}

/// `fuel_taken`: the fuel the boom gave (the last disconnect's `kg`, the sum so far) of the room the jet had at its
/// first contact (`room_kg`: the planned offload is the tanks filled), %, at most 100 (the burn while in contact adds
/// room). None before the first contact.
fn fuel_taken(f: &Flight) -> Option<f64> {
    let room = tanker_events(f).find(|e| e.1 == "contact")?.2["room_kg"].as_f64()?;
    let given = tanker_events(f).filter(|e| e.1 == "disconnect").filter_map(|e| e.2["kg"].as_f64()).fold(0.0, f64::max);
    (room > 0.0).then(|| (100.0 * given / room).min(100.0))
}

/// A release in a dive this steep or more is a dive delivery (CCIP); a shallower one a level release (inferred).
const DIVE_MIN_DEG: f64 = 10.0;

/// An event's time, s.
fn time(e: &Value) -> f64 {
    e["t"].as_f64().unwrap_or(0.0)
}

/// The % of bombs on a target over `(hits, released)` pairs; None with none released.
fn share(v: impl Iterator<Item = (f64, f64)>) -> Option<f64> {
    let (hits, n) = v.fold((0.0, 0.0), |(h, n), (a, b)| (h + a, n + b));
    (n > 0.0).then(|| 100.0 * hits / n)
}

/// One of the player's store releases (a `fire` event, the gun's left out): its sample `k`, the dive of the flight
/// path then (degrees down; from the climb rate, else the pitch), the bombs and those of them that burst on a target
/// (`impact` events of the same weapon after it, each credited to the earliest release of it with a bomb not yet
/// counted, so a pair's two impacts count for both).
struct Release {
    k: usize,
    weapon: String,
    n: f64,
    hits: f64,
    dive_deg: f64,
}

fn releases(f: &Flight) -> Vec<Release> {
    let s = &f.samples;
    let mut out: Vec<Release> = vec![];
    for e in &f.events {
        let weapon = e["weapon"].as_str().unwrap_or("").to_string();
        let n = e["n"].as_f64().unwrap_or(1.0);
        if e["event"] == "fire" && e["gun"] != true {
            let k = s.partition_point(|x| x.t <= time(e)).saturating_sub(1);
            let tas = s[k].speed_kt * 0.514444;
            let dive = match s[k].vs_ms {
                Some(vs) if tas > 1.0 => -(vs / tas).clamp(-1.0, 1.0).asin().to_degrees(),
                _ => -s[k].pitch,
            };
            out.push(Release { k, weapon, n, hits: 0.0, dive_deg: dive });
        } else if e["event"] == "impact"
            && e["gun"] != true
            && let Some(r) = out.iter_mut().find(|r| r.weapon == weapon && r.hits < r.n)
        {
            r.hits = (r.hits + n).min(r.n);
        }
    }
    out
}

/// A weapons range: the recorder's `kill` events by the player, air (`"air": true`) and ground, against `need` [air,
/// ground]; the time the last kill it needs came, against the budget.
fn range(f: &Flight, mission: String, need: [usize; 2], budget: f64) -> Debrief {
    let t0 = f.samples[0].t;
    let kills: Vec<(bool, f64)> = f
        .events
        .iter()
        // A unit a friendly finished after the player hit it (`assist`) is a shared kill in the combat logbook, not the
        // player's kill on the range.
        .filter(|e| e["event"] == "kill" && e["assist"] != true)
        .map(|e| (e["air"].as_bool().unwrap_or(false), e["t"].as_f64().unwrap_or(0.0) - t0))
        .collect();
    let got = |air: bool| kills.iter().filter(|k| k.0 == air).count();
    // When the kills it needs were made: the need-th kill of each kind.
    let done_at = |air: bool, n: usize| {
        if n == 0 { Some(0.0) } else { kills.iter().filter(|k| k.0 == air).nth(n - 1).map(|k| k.1) }
    };
    let done = done_at(true, need[0]).zip(done_at(false, need[1])).map(|(a, g)| a.max(g));
    let mut reasons = vec![];
    if !f.samples.iter().any(|s| !s.on_ground) {
        reasons.push(Why::NoLiftoff);
    }
    let kill_check = |id, air: bool, n: usize, short| {
        let mark = if got(air) >= n { Mark::Ok } else { Mark::Fail };
        (n > 0).then(|| {
            (
                Check {
                    id,
                    args: vec![n.to_string()],
                    target: Figure::value(n as f64, ""),
                    bound: Bound::Exact,
                    flown: Figure::value(got(air) as f64, ""),
                    mark,
                },
                (mark == Mark::Fail).then_some(short),
            )
        })
    };
    let mut checks = vec![];
    for (c, short) in [
        kill_check("goal_air_kills", true, need[0], Why::ShortAirKills),
        kill_check("goal_ground_kills", false, need[1], Why::ShortGroundKills),
    ]
    .into_iter()
    .flatten()
    {
        checks.push(c);
        reasons.extend(short);
    }
    if done.is_some_and(|d| d > budget) {
        reasons.push(Why::OverTime);
    }
    checks.push(Check {
        id: "goal_range_time",
        args: vec![format!("{}", (budget / 60.0).round())],
        target: Figure::value(budget, "s"),
        bound: Bound::Max,
        flown: Figure { value: done, ..Figure::none("s") },
        mark: if done.is_some_and(|d| d <= budget) { Mark::Ok } else { Mark::Fail },
    });
    Debrief {
        mission,
        kind: "range",
        pass: reasons.is_empty(),
        reasons,
        items: vec![
            item("air_kills", Some(got(true) as f64), ""),
            item("ground_kills", Some(got(false) as f64), ""),
            item("tower_calls", Some(f.events.iter().filter(|e| e["event"] == "radio").count() as f64), ""),
        ],
        checks,
        combat: json!({}),
        ..Default::default()
    }
}

/// A take-off mission's runway, base and figures.
struct Takeoff<'a> {
    rw: &'a Runway,
    base: &'a Base,
    tolerance: f64,
    empty_kg: f64,
    takeoff_kt: &'a [[f64; 2]],
    /// The phases that need the tower's clearance (the rules' `clearances`).
    clearances: &'a [&'static str],
}

/// The runway end the roll from `a` toward `b` ran on ("25R"), or None off every runway of the base.
fn runway_used(base: &Base, a: [f64; 2], b: [f64; 2]) -> Option<String> {
    let heading = (b[0] - a[0]).atan2(b[1] - a[1]).to_degrees();
    let r = base.runways.iter().find(|r| r.dist(a) <= r.width / 2.0)?;
    let k = usize::from(angle(r.heading(0), heading).abs() > 90.0);
    Some(r.designators[k].clone())
}

/// The lift-off: the first sample off the ground after one on it that starts LIFTOFF_HOLD_S airborne (or stays
/// airborne to the recording's end), so a one-sample glitch on the ground is not one.
fn liftoff(s: &[Sample]) -> Option<usize> {
    let held = |i: usize| {
        let run = s[i..].iter().take_while(|x| !x.on_ground).count();
        i + run == s.len() || s[i + run - 1].t - s[i].t >= LIFTOFF_HOLD_S
    };
    (1..s.len()).find(|&i| s[i - 1].on_ground && !s[i].on_ground && held(i))
}

/// The take-off roll's first sample before the lift-off `lift`, and its last sample below ROLL_START_KT: the slowest
/// sample on the runway (the latest of equals) between the jet's entry onto the runway and that last slow sample (the
/// stop on the lineup point, or the entry of a rolling take-off). A jet below ROLL_START_KT off the runway starts its
/// roll there.
fn roll_start(s: &[Sample], lift: usize, rw: &Runway) -> (usize, usize) {
    let k = s[..lift].iter().rposition(|x| x.speed_kt < ROLL_START_KT).unwrap_or(0);
    let mut entry = k;
    while entry > 0 && rw.on(s[k].x, s[k].y) && rw.on(s[entry - 1].x, s[entry - 1].y) {
        entry -= 1;
    }
    ((entry..=k).rev().min_by(|&a, &b| s[a].speed_kt.total_cmp(&s[b].speed_kt)).unwrap_or(k), k)
}

/// The rotation: the first sample of the roll `roll..=lift` with the pitch ROTATION_PITCH_DEG above the roll's start.
fn rotation(s: &[Sample], roll: usize, lift: usize) -> Option<usize> {
    (roll..=lift).find(|&i| s[i].pitch >= s[roll].pitch + ROTATION_PITCH_DEG)
}

/// The tower calls a mission's `clearances` need: one each for the start-up and the taxi, two for the take-off (the
/// line-up and the take-off).
fn calls_needed(clearances: &[&str]) -> usize {
    clearances.iter().map(|c| if *c == "takeoff" { 2 } else { 1 }).sum()
}

/// `ended`: a hard fail (`hard_fail`) ended the mission, so the climb-out is not judged.
fn takeoff(f: &Flight, mission: String, t: &Takeoff, budget: f64, ended: bool) -> Debrief {
    let (rw, tolerance) = (t.rw, t.tolerance);
    let s = &f.samples;
    let t0 = s[0].t;
    let radio = f.events.iter().filter(|e| e["event"] == "radio").count();
    let tower = item("tower_calls", Some(radio as f64), "");
    let needed = calls_needed(t.clearances);
    let calls = (needed > 0).then(|| Check {
        id: "goal_calls",
        args: vec![],
        target: Figure::value(needed as f64, ""),
        bound: Bound::Exact,
        flown: Figure::value(radio as f64, ""),
        mark: if radio >= needed { Mark::Ok } else { Mark::Warn },
    });
    let mut reasons = vec![];
    // The goals with nothing flown: the jet never left the ground.
    let runway_check = |used: Option<String>| Check {
        id: "goal_runway",
        args: vec![rw.designator.clone()],
        mark: if used.as_deref() == Some(rw.designator.as_str()) { Mark::Ok } else { Mark::Fail },
        target: Figure::text(&rw.designator),
        bound: Bound::Exact,
        flown: Figure { text: used, ..Figure::none("") },
    };
    let time_check = |flown: Option<f64>| Check {
        id: "goal_time",
        args: vec![format!("{}", (budget / 60.0).round())],
        target: Figure::value(budget, "s"),
        bound: Bound::Max,
        mark: if flown.is_some_and(|v| v <= budget) { Mark::Ok } else { Mark::Fail },
        flown: Figure { value: flown, ..Figure::none("s") },
    };
    // The sheet reads true headings, as the HUD does (the grid's turn at the runway added, `frame::true_heading`).
    let true_deg = |h: f64| iaf_avionics::frame::true_heading(rw.from[0], rw.from[1], h).round();
    let heading_check = |flown: Option<f64>, ok: bool| Check {
        id: "goal_heading",
        args: vec![format!("{}", tolerance.round())],
        target: Figure::value(true_deg(rw.heading), "deg"),
        bound: Bound::Tol(tolerance),
        mark: if ok { Mark::Ok } else { Mark::Fail },
        flown: Figure { value: flown.map(true_deg), ..Figure::none("deg") },
    };
    let Some(lift) = liftoff(s) else {
        reasons.push(Why::NoLiftoff);
        let mut checks = vec![runway_check(None), time_check(None), heading_check(None, false)];
        checks.extend(calls);
        return Debrief {
            mission,
            kind: "takeoff",
            pass: false,
            reasons,
            items: vec![tower],
            checks,
            combat: json!({}),
            ..Default::default()
        };
    };
    let (roll, k) = roll_start(s, lift, rw);
    // The lineup heading: at the stop, or (a rolling take-off) where the roll passes ROLL_START_KT.
    let lineup = if s[roll].speed_kt < 1.0 { roll } else { k };
    let rolls = &s[roll..lift];
    let (s_roll, _) = rw.local(s[roll].x, s[roll].y);
    let (s_lift, _) = rw.local(s[lift].x, s[lift].y);
    let moved = s.iter().position(|x| x.speed_kt > 1.0).unwrap_or(roll).min(roll);
    let mut faults = vec![];
    if !rw.on(s[roll].x, s[roll].y) || s_lift <= s_roll {
        reasons.push(Why::WrongRunway);
        faults.push(fault(s, roll, Why::WrongRunway));
    } else if let Some(off) = rolls.iter().position(|x| !rw.on(x.x, x.y)) {
        reasons.push(Why::Excursion);
        faults.push(fault(s, roll + off, Why::Excursion));
    }
    // Calibrated, as the reference (the model's lift-off at sea level): Ramon's 2,100 ft adds 3 % true.
    let rot = rotation(s, roll, lift).map(|i| kcas(&s[i]));
    let lift_kt = kcas(&s[lift]);
    let gear_up = s[lift..].iter().find(|x| !x.gear && !x.on_ground);
    // The first airborne sample with the gear up on the runway heading; the earliest, so the budget is checked on it.
    let climb = s[lift..].iter().find(|x| !x.on_ground && !x.gear && angle(x.heading, rw.heading).abs() <= tolerance);
    if !ended {
        match climb {
            None if gear_up.is_none() => reasons.push(Why::GearDown),
            None => reasons.push(Why::OffHeading),
            Some(x) if x.t - t0 > budget => reasons.push(Why::OverTime),
            Some(_) => {}
        }
    }
    let gross = liftoff_mass(f, lift).unwrap_or(t.empty_kg + s[lift].fuel_kg);
    let reference = interpolate(t.takeoff_kt, gross);
    let used = runway_used(t.base, [s[roll].x, s[roll].y], [s[lift].x, s[lift].y]);
    let max = |g: &dyn Fn(&Sample) -> f64| rolls.iter().map(g).fold(0.0, f64::max);
    let offset = max(&|x| rw.local(x.x, x.y).1.abs());
    let mut checks = vec![
        runway_check(used.clone()),
        time_check(climb.map(|x| x.t - t0)),
        heading_check(climb.or(gear_up).map(|x| x.heading), climb.is_some()),
        Check {
            id: "goal_centreline",
            args: vec![],
            target: Figure::value(rw.width_m / 2.0, "m"),
            bound: Bound::Max,
            flown: Figure::value(offset, "m"),
            mark: if reasons.contains(&Why::Excursion) { Mark::Fail } else { Mark::Ok },
        },
        Check {
            id: "goal_liftoff",
            args: vec![],
            target: Figure::value(reference.round(), "kt"),
            bound: Bound::Exact,
            flown: Figure::value(lift_kt.round(), "kt"),
            mark: if (lift_kt - reference).abs() > LIFTOFF_WARN_KT { Mark::Warn } else { Mark::Ok },
        },
    ];
    if reasons.contains(&Why::WrongRunway) {
        checks[0].mark = Mark::Fail;
    }
    checks.extend(calls);
    let items = vec![
        item("taxi_time", Some(s[roll].t - s[moved].t), "s"),
        item("lineup_heading_error", Some(angle(s[lineup].heading, rw.heading)), "deg"),
        Item { id: "runway", value: None, note: used.is_none().then_some("not_reached"), text: used, unit: "" },
        item("roll_start_from_runway_start", Some(s_roll - rw.start_m), "m"),
        item("roll_length", Some(s_lift - s_roll), "m"),
        item("runway_left", Some(rw.length_m - rw.far_start_m - s_lift), "m"),
        item("rotation_speed", rot, "kt"),
        item("liftoff_speed", Some(lift_kt), "kt"),
        item("gross_weight", Some(gross), "kg"),
        item("reference_speed", Some(reference), "kt"),
        item("gear_up_height", gear_up.and_then(|x| x.agl_m), "m"),
        item("gear_up_time", gear_up.map(|x| x.t - s[lift].t), "s"),
        item("roll_heading_deviation", Some(max(&|x| angle(x.heading, rw.heading).abs())), "deg"),
        item("max_centreline_offset", Some(offset), "m"),
        tower,
    ];
    Debrief {
        mission,
        kind: "takeoff",
        pass: reasons.is_empty(),
        reasons,
        items,
        checks,
        combat: json!({}),
        faults,
        ..Default::default()
    }
}

/// How often the game scores a training run that waits to pass or to end, s (modern-iaf/docs/training.md §4).
pub const SCORE_EVERY: f64 = 3.0;
/// A run whose score fails this many times in a row ends, failed: "no_score" in the debrief.
pub const SCORE_TRIES: u32 = 3;
/// A ready run is scored once the recorder has written a sample of it (10 a second), s.
pub const RECORDED_S: f64 = 0.25;

/// Where the game's training run is (sim_flight.gd; the statemachines audit #9).
#[derive(Clone, Debug, Default, PartialEq)]
pub enum Phase {
    /// Flying, its end not reached (not ready to be scored).
    #[default]
    Flying,
    /// Ready to be scored since `at` (the recording's s): a start-up done, a take-off airborne, or past its budget.
    Ready { at: f64 },
    /// The live check's fail `why` (`Watch::check`): the run is scored at once, retried every SCORE_EVERY s.
    Failing { why: String },
    /// Scored, passed: the flight goes on.
    Passed,
    /// Scored, failed: the debrief at `end_at` (sim s, so a pause or the time compression holds it; INFINITY once
    /// opened or none set).
    Failed { end_at: f64 },
}

/// The game's training run: its phase, when it is scored next and its failed scores in a row.
#[derive(Clone, Debug, Default)]
pub struct Run {
    pub phase: Phase,
    next_score: f64,
    fails: u32,
}

impl Run {
    /// Scored (passed or failed): nothing more is checked.
    pub fn finished(&self) -> bool {
        matches!(self.phase, Phase::Passed | Phase::Failed { .. })
    }

    /// The live check's fail reason, "" while none.
    pub fn why(&self) -> &str {
        match &self.phase {
            Phase::Failing { why } => why.as_str(),
            _ => "",
        }
    }

    /// The live check found `why` ("" none): a run not yet failing or scored ends now.
    pub fn fail(&mut self, why: &str) {
        if !why.is_empty() && matches!(self.phase, Phase::Flying | Phase::Ready { .. }) {
            self.phase = Phase::Failing { why: why.into() };
        }
    }

    /// A flying run's frame at `t` (the recording's s), `ready` its end reached: true when it is scored now (due,
    /// ready for RECORDED_S); the next score is SCORE_EVERY later.
    pub fn tick(&mut self, t: f64, ready: bool) -> bool {
        if t < self.next_score || !matches!(self.phase, Phase::Flying | Phase::Ready { .. }) {
            return false;
        }
        if !ready {
            self.phase = Phase::Flying;
            return false;
        }
        let at = match self.phase {
            Phase::Ready { at } => at.min(t),
            _ => t,
        };
        self.phase = Phase::Ready { at };
        if t - at < RECORDED_S {
            return false;
        }
        self.next_score = t + SCORE_EVERY;
        true
    }

    /// An ending run's score is due at `t` (`now`: whenever, the player ending the flight): true when it is scored
    /// now; the next try SCORE_EVERY later.
    pub fn due(&mut self, t: f64, now: bool) -> bool {
        if !now && t < self.next_score {
            return false;
        }
        self.next_score = t + SCORE_EVERY;
        true
    }

    /// A score came out: the failures in a row start again.
    pub fn scored(&mut self) {
        self.fails = 0;
    }

    /// A score failed: true when it is the SCORE_TRIES'th in a row of a run not yet scored (it ends, failed with
    /// "no_score").
    pub fn score_failed(&mut self) -> bool {
        self.fails += 1;
        self.fails >= SCORE_TRIES && !self.finished()
    }

    /// The failed scores in a row.
    pub fn fails(&self) -> u32 {
        self.fails
    }

    /// Scored: passed, or failed with the debrief at `end_at` (sim s).
    pub fn finish(&mut self, pass: bool, end_at: f64) {
        self.phase = if pass { Phase::Passed } else { Phase::Failed { end_at } };
    }

    /// When a failed run opens the debrief (sim s), INFINITY none.
    pub fn end_at(&self) -> f64 {
        match self.phase {
            Phase::Failed { end_at } => end_at,
            _ => f64::INFINITY,
        }
    }

    /// The debrief opened: no second end.
    pub fn ended(&mut self) {
        if let Phase::Failed { end_at } = &mut self.phase {
            *end_at = f64::INFINITY;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The formation items from a recording (training.md §16.8): the slot's mean once in position after each lead
    /// order, outside the turns; the rejoin's time to in position; the flight landed; the commands' share.
    #[test]
    fn formation_items_from_the_recording() {
        let air = Sample { on_ground: false, engine: true, ..Default::default() };
        let mut f =
            Flight { samples: (0..200).map(|t| Sample { t: t as f64, ..air.clone() }).collect(), ..Default::default() };
        f.samples[0].on_ground = true;
        f.samples[199].on_ground = true;
        let mut events = vec![];
        for t in 1..200 {
            let (slot, turning) = match t {
                1..=9 => (200.0, false),     // the join-up: not counted before in position
                10..=49 => (10.0, false),    // fingertip: 10 m
                50..=59 => (300.0, true),    // a tactical turn: left out
                60..=99 => (30.0, false),    // after the turn: 30 m
                101..=129 => (600.0, false), // trail, ordered at 100, then the rejoin at 130
                _ => (if t < 160 { 400.0 } else { 20.0 }, false),
            };
            if t == 100 {
                events.push(json!({"event": "lead_order", "order": "trail", "t": 100.0}));
            }
            if t == 130 {
                events.push(json!({"event": "lead_order", "order": "rejoin", "t": 130.0}));
            }
            events.push(json!({"event": "formation", "slot_m": slot, "turning": turning, "t": t as f64}));
        }
        events.push(json!({"event": "radio", "call": "fingertip:0", "t": 20.0}));
        events.push(json!({"event": "touchdown", "t": 190.0}));
        events.push(json!({"event": "landed", "number": 1, "t": 195.0}));
        f.events = events;
        let m = json!({"start": {"count": 2}, "training": {"kind": "lesson", "lesson": "x", "end": ["parked"]}});
        let r = Rules {
            kind: Kind::Lesson { end: vec![], calls: vec![] },
            time_budget_s: 1e9,
            end_hold_s: 0.0,
            goals: vec![],
            checklist: vec![],
            clearances: vec![],
            forgives: true,
        };
        let calls = vec!["fingertip:0".to_string(), "line_abreast:0".to_string(), "startup".to_string()];
        // 40 s at 10 m, 40 s at 30 m (after the turn), 30 s at 600 m in trail (in position never: none counted after
        // the trail order), then 40 s at 20 m after the rejoin: (400 + 1200 + 800) / 120.
        let pos = measure(&f, "formation_position", &m, &r, &calls).0.unwrap();
        assert!((pos - 20.0).abs() < 0.01, "{pos}");
        assert_eq!(measure(&f, "rejoin_time", &m, &r, &calls).0, Some(30.0));
        assert_eq!(measure(&f, "flight_landed", &m, &r, &calls).0, Some(1.0));
        assert_eq!(measure(&f, "flight_commands", &m, &r, &calls).0, Some(50.0));
        assert_eq!(measure(&f, "tower_calls", &m, &r, &calls).0, Some(0.0));
        let four = json!({"start": {"count": 4}});
        assert_eq!(measure(&f, "flight_landed", &four, &r, &calls).0, Some(0.0), "two jets still in the air");
    }

    /// A lesson's shutdown ends with the power off while the engine still spools down (15 % RPM); a running engine or
    /// one never started does not.
    #[test]
    fn a_shutdown_lesson_ends_before_the_engine_has_spooled_down() {
        let end = ["engine_off".to_string(), "power_off".to_string()];
        let flight = |x: &[(bool, f64, i64)]| Flight {
            samples: (x.iter().enumerate())
                .map(|(t, &(engine, rpm, power))| {
                    let (rpm, power) = (Some(rpm), Some(power));
                    Sample { t: t as f64, on_ground: true, engine, rpm, power, ..Default::default() }
                })
                .collect(),
            events: vec![],
            ..Default::default()
        };
        let shut = flight(&[(false, 0.0, 1), (true, 65.0, 1), (false, 40.0, 1), (false, 15.0, 0)]);
        assert_eq!(end_at(&shut, &end, 1), Some(3.0));
        assert_eq!(end_at(&flight(&[(true, 65.0, 1), (true, 15.0, 0)]), &end, 1), None, "running");
        assert_eq!(end_at(&flight(&[(false, 0.0, 1), (false, 0.0, 0)]), &end, 1), None, "never started");
    }

    /// Lesson 1.1's end (training.md §16.2): the power off before the radio check ends nothing; back on, the check
    /// made and off again, the lesson has ended; left off, it never does.
    #[test]
    fn an_early_power_off_does_not_end_the_cockpit_lesson() {
        let end = ["called:radio_check".to_string(), "power_off".to_string()];
        let flight = |power: &[i64]| Flight {
            samples: (power.iter().enumerate())
                .map(|(t, p)| Sample { t: t as f64, on_ground: true, power: Some(*p), ..Default::default() })
                .collect(),
            events: vec![],
            ..Default::default()
        };
        let mut f = flight(&[0, 1, 0, 0, 1, 1, 0]);
        assert_eq!(end_at(&f, &end, 1), None, "no radio check");
        f.events = vec![json!({"event": "radio", "call": "radio_check", "t": 5.0})];
        assert_eq!(end_at(&f, &end, 1), Some(6.0), "off, on again, the check, off");
        f.events[0]["answer"] = "none".into();
        assert_eq!(end_at(&f, &end, 1), None, "the check with no answer");
        assert_eq!(end_at(&flight(&[0, 1, 0, 0, 0, 0, 0]), &end, 1), None, "off and left off");
        let early = json!({"lesson": "ground.cockpit", "training": {"kind": "lesson", "goals": [],
            "end": ["engine_off", "power_off"], "calls": []}});
        assert!(rules(&early).is_err_and(|e| e.to_string().contains("power_off")), "refused where it is read");
    }

    use std::path::{Path, PathBuf};

    const KT: f64 = 1852.0 / 3600.0; // m/s per knot
    const COLUMNS: [&str; 10] =
        ["t", "x", "z", "agl_m", "speed_kt", "heading", "pitch", "on_ground", "engine", "throttle"];

    fn data() -> PathBuf {
        Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data")
    }

    fn mission(id: &str) -> Value {
        serde_json::from_str(&std::fs::read_to_string(data().join(format!("missions/{id}.json"))).unwrap()).unwrap()
    }

    fn airbases() -> Vec<Value> {
        sim_bases::files(&data().join("airbases")).unwrap()
    }

    /// A recording as the game writes it (header, rows of COLUMNS + gear + fuel_kg) from engine-frame samples.
    fn jsonl(samples: &[Sample]) -> String {
        let mut cols: Vec<&str> = COLUMNS.to_vec();
        cols.extend(["gear", "fuel_kg"]);
        let head = json!({"blackbox": 1, "date": "synthetic", "mission": -1, "jet": "F-16", "origin": [0.0, 0.0],
            "columns": cols});
        let mut out = head.to_string() + "\n";
        for (i, s) in samples.iter().enumerate() {
            if i > 0 && samples[i - 1].on_ground && !s.on_ground {
                let e =
                    json!({"t": s.t, "event": "lift-off", "agl_m": s.agl_m, "speed_kt": s.speed_kt, "pitch": s.pitch});
                out += &format!("{e}\n");
            }
            let row = json!([
                s.t,
                s.x,
                -s.y,
                s.agl_m,
                s.speed_kt,
                s.heading,
                s.pitch,
                s.on_ground,
                s.engine,
                s.throttle,
                s.gear,
                s.fuel_kg
            ]);
            out += &format!("{row}\n");
        }
        out
    }

    /// Writes a synthetic flight where `IAF_TRAINING_WRITE` names a folder (for the CLI and the timeline picture).
    fn keep(name: &str, text: &str) {
        if let Ok(dir) = std::env::var("IAF_TRAINING_WRITE") {
            std::fs::write(Path::new(&dir).join(name), text).unwrap();
        }
    }

    /// How a synthetic take-off from Ramon 25R goes (`takeoff`).
    #[derive(Clone, Copy)]
    struct Opts {
        gear_up: bool,
        /// Drift right of the centreline, metres per 1500 m of roll.
        drift_m: f64,
        /// No stop on the lineup point: the taxi accelerates from a stop 450 m off the runway onto the roll.
        rolling: bool,
        /// The speed from which the pitch rises, and its rise per sample.
        rotate_kt: f64,
        pitch_step: f64,
        /// A sample of the taxi recorded off the ground (a one-row glitch).
        glitch: bool,
    }

    const CLEAN: Opts =
        Opts { gear_up: true, drift_m: 0.0, rolling: false, rotate_kt: 150.0, pitch_step: 0.3, glitch: false };

    /// A take-off from Ramon 25R: a 60 s taxi in from 450 m right of the lineup point (at 7.5 m/s, or from a stop
    /// at 0.25 m/s² when rolling), 10 s lined up 2° off (none when rolling), a roll at 3 m/s² drifting `drift_m` to
    /// the right, the pitch rising from `rotate_kt`, lift-off at 165 kt, a 30 s climb with the gear up after 3 s
    /// (or never).
    fn takeoff(o: Opts) -> (String, Runway) {
        let rw = runway(airbase_of(&mission("ramon_takeoff"), &airbases()).unwrap(), "25R").unwrap();
        let right = [rw.dir[1], -rw.dir[0]];
        let at =
            |s: f64, d: f64| [rw.from[0] + s * rw.dir[0] + d * right[0], rw.from[1] + s * rw.dir[1] + d * right[1]];
        let line = rw.start_m + 100.0;
        let base =
            Sample { engine: true, throttle: 0.3, gear: true, fuel_kg: 3000.0, on_ground: true, ..Default::default() };
        let mut out = vec![];
        let mut t = 0.0;
        while t < 60.0 {
            let (d, v) = if o.rolling { (450.0 - 0.125 * t * t, 0.25 * t) } else { (450.0 * (1.0 - t / 60.0), 7.5) };
            let [x, y] = at(line, d);
            let on_ground = !(o.glitch && out.len() == 300);
            out.push(Sample {
                t,
                x,
                y,
                agl_m: Some(1.0),
                speed_kt: v / KT,
                heading: rw.heading - 90.0,
                on_ground,
                ..base.clone()
            });
            t += 0.1;
        }
        let [x, y] = at(line, 0.0);
        while !o.rolling && t < 70.0 {
            out.push(Sample { t, x, y, agl_m: Some(1.0), heading: rw.heading + 2.0, ..base.clone() });
            t += 0.1;
        }
        // The roll, the lift-off and the climb.
        let v0 = if o.rolling { 15.0 } else { 0.0 };
        let (mut s, mut v, mut pitch, mut agl, mut air) = (line, v0, 0.0, 1.0, 0.0);
        while air < 30.0 {
            let ground = v < 165.0 * KT;
            if v >= o.rotate_kt * KT {
                pitch = f64::min(pitch + o.pitch_step, 10.0);
            }
            if ground {
                v += 3.0 * 0.1;
            } else {
                air += 0.1;
                agl += 10.0 * 0.1;
            }
            s += v * 0.1;
            let [x, y] = at(s, o.drift_m * (s - line) / 1500.0);
            out.push(Sample {
                t,
                x,
                y,
                agl_m: Some(agl),
                speed_kt: v / KT,
                heading: rw.heading,
                pitch,
                on_ground: ground,
                throttle: 1.0,
                gear: !(o.gear_up && air > 3.0),
                ..base.clone()
            });
            t += 0.1;
        }
        (jsonl(&out), rw)
    }

    /// The pattern phase's measures (training.md §16.6) on a synthetic Sufa flight at Ramon on 25R: the initial at
    /// 1,550 ft above the field, a final at 12° to a touchdown 200 m past the threshold and 2 m right at 1.5 m/s, then
    /// a second final left at 164 ft (a go-around); 7 g at 380 kt; an airborne fire throttled back after 4 s.
    #[test]
    fn the_pattern_items_are_measured_from_the_flight() {
        let m = mission("f16i_pattern_touch_and_go");
        let field = Field::of(&m, &airbases()).unwrap();
        let fig = course::course().figures("f16i");
        let rw = field.used.clone();
        let p = |along: f64, right: f64| {
            let a = rw.start_m + along;
            [rw.from[0] + rw.dir[0] * a + rw.dir[1] * right, rw.from[1] + rw.dir[1] * a - rw.dir[0] * right]
        };
        let elev = field.elevation_m;
        let mut s: Vec<Sample> = vec![];
        let hdg = rw.heading;
        let put = |s: &mut Vec<Sample>, at: [f64; 2], agl: f64, x: Sample| {
            let t = s.len() as f64 + 1.0;
            s.push(Sample { t, x: at[0], y: at[1], heading: hdg, agl_m: Some(agl), alt_m: Some(elev + agl), ..x });
        };
        let flying = Sample { speed_kt: 300.0, engine: true, rpm: Some(80.0), throttle: 0.6, ..Default::default() };
        for k in 0..8 {
            put(&mut s, p(-9_000.0 + 600.0 * k as f64, 0.0), 1_550.0 / FT_PER_M, flying.clone());
        }
        let fin = Sample { gear: true, aoa: Some(12.0), speed_kt: 160.0, ..flying.clone() };
        for k in 0..5 {
            put(&mut s, p(-2_500.0 + 500.0 * k as f64, 0.0), 250.0 - 50.0 * k as f64, fin.clone());
        }
        put(&mut s, p(200.0, 2.0), 0.0, Sample { on_ground: true, ..fin.clone() });
        let touch = s.len() - 1;
        for k in 0..5 {
            put(&mut s, p(-2_500.0 + 500.0 * k as f64, 0.0), (250.0 - 50.0 * k as f64).max(46.0), fin.clone());
        }
        for k in 0..25 {
            put(&mut s, p(1_000.0 + 300.0 * k as f64, 0.0), 300.0, Sample { gear: false, ..flying.clone() });
        }
        put(
            &mut s,
            p(9_000.0, 0.0),
            3_000.0,
            Sample { g: Some(7.0), speed_kt: 380.0, throttle: 1.0, ..flying.clone() },
        );
        let fire = s.len();
        for k in 0..6 {
            let thr = if k < 4 { 1.0 } else { 0.2 };
            put(&mut s, p(9_500.0 + 100.0 * k as f64, 0.0), 3_000.0, Sample { throttle: thr, ..flying.clone() });
        }
        let f = Flight {
            events: vec![
                json!({"event": "touchdown", "t": s[touch].t, "sink_ms": -1.5}),
                json!({"event": "failure", "failure": "engine_fire", "t": s[fire].t}),
            ],
            samples: s,
            cut_lines: 0,
        };
        let v = |id: &str| flown(&f, id, &field, fig).0;
        assert!((v("pattern_altitude_error").unwrap() - 50.0).abs() < 1.0, "{:?}", v("pattern_altitude_error"));
        assert!((v("touchdown_distance").unwrap() - 200.0).abs() < 1.0);
        assert!((v("landing_centreline").unwrap() - 2.0).abs() < 0.1);
        assert!((v("sink_rate").unwrap() - 1.5 * FT_PER_M).abs() < 0.01);
        assert!((v("final_aoa_error").unwrap() + 1.0).abs() < 0.01, "12° against the Sufa's 13°");
        assert!((v("go_around_height").unwrap() - 50.0 * FT_PER_M).abs() < 1.0, "{:?}", v("go_around_height"));
        assert_eq!(v("max_g"), Some(7.0));
        let turn = kcas(&f.samples[fire - 1]);
        assert!(turn < 340.0, "380 kt true at 3,000 m reads {turn:.0} on the HUD");
        assert!((v("corner_speed_error").unwrap() - (turn - 385.0)).abs() < 0.01, "against the Sufa's 385 calibrated");
        assert_eq!(v("fire_throttle_time"), Some(4.0));
        assert_eq!(v("abort_stopped"), None, "a fire in the air: no abort");
        assert_eq!(flown(&f, "touchdown_distance", &field, fig).1, Some(touch), "the marker at the touchdown");
    }

    /// A lesson on the ground (no mission runway) is scored: its items without the pattern's field.
    #[test]
    fn a_ground_lesson_is_scored_without_a_runway() {
        let m = mission("f16i_ground_cockpit");
        assert!(m["runway"].is_null());
        let s = Sample { t: 1.0, on_ground: true, ..Default::default() };
        let f = Flight { samples: vec![s.clone(), Sample { t: 2.0, ..s }], events: vec![], cut_lines: 0 };
        let d = score(&f, &m, &airbases()).unwrap();
        assert!(!d.pass && !d.graded.is_empty(), "scored: {:?}", d.reasons);
    }

    fn scored(text: &str, id: &str) -> Debrief {
        let d = score(&parse_flight(text).unwrap(), &mission(id), &airbases()).unwrap();
        println!("{}", d.summary());
        d
    }

    fn value(d: &Debrief, id: &str) -> f64 {
        d.items.iter().find(|i| i.id == id).and_then(|i| i.value).unwrap_or(f64::NAN)
    }

    /// Check ride 8's route (training.md §16.13): steerpoint 1 passed 300 m off, then the run-in towards the site,
    /// the release 12 km out and the turn away: the target steerpoint's 12 km is no miss, steerpoint 1's 300 m is.
    #[test]
    fn a_target_steerpoint_is_no_miss() {
        let ab = airbases();
        let m = mission("f16i_threats_check");
        let ground =
            Sample { alt_m: Some(648.0), agl_m: Some(0.0), on_ground: true, engine: true, ..Default::default() };
        let mut f = Flight { samples: vec![ground.clone()], ..Default::default() };
        let pts: Vec<[f64; 2]> = m["route"].as_array().unwrap().iter().map(|p| sim::place(p, "t").unwrap()).collect();
        let (a, b) = (pts[0], pts[1]);
        let len = (b[0] - a[0]).hypot(b[1] - a[1]);
        let air = Sample { on_ground: false, agl_m: Some(7000.0), alt_m: Some(7600.0), ..ground.clone() };
        let mut t = 100.0;
        let mut along = -5000.0;
        while along < len - 12_000.0 {
            let w = along / len;
            f.samples.push(Sample {
                t,
                x: a[0] + (b[0] - a[0]) * w + 300.0,
                y: a[1] + (b[1] - a[1]) * w,
                ..air.clone()
            });
            along += 250.0;
            t += 1.0;
        }
        let nav = Nav::of(&f, &m, &ab).unwrap();
        let miss = nav.measure(&f, "steerpoint_miss", &[]).unwrap().0.unwrap();
        assert!(miss < 0.2, "steerpoint_miss {miss} NM");
        assert!(nav.route[1].target && !nav.route[0].target);
    }

    /// Phase 3's items from synthetic flights (training.md §16.10): lesson 3.1's route flown 300 m off each steerpoint,
    /// 50 m high and 10 s late; lesson 3.3's final one dot high and half a dot right, its touchdown 200 m past the
    /// threshold; the generators and the EPU's start failed, the EPU started by hand and the jet landed.
    #[test]
    fn navigation_items_are_measured() {
        let ab = airbases();
        let m = mission("f16i_navigation_steerpoints");
        let ground =
            Sample { alt_m: Some(648.0), agl_m: Some(0.0), on_ground: true, engine: true, ..Default::default() };
        let mut f = Flight { samples: vec![ground.clone()], ..Default::default() };
        let pts: Vec<[f64; 2]> = m["route"].as_array().unwrap().iter().map(|p| sim::place(p, "t").unwrap()).collect();
        let v = 778.0 / 3.6;
        let mut t = 100.0;
        for k in 0..pts.len() {
            let (a, b) = (if k == 0 { pts[0] } else { pts[k - 1] }, pts[k]);
            let n = ((b[0] - a[0]).hypot(b[1] - a[1]) / v).round().max(1.0) as usize;
            for i in 1..=n {
                let w = i as f64 / n as f64;
                let air =
                    Sample { on_ground: false, agl_m: Some(3000.0), alt_m: Some(4572.0 + 50.0), ..ground.clone() };
                f.samples.push(Sample { t, x: a[0] + (b[0] - a[0]) * w + 300.0, y: a[1] + (b[1] - a[1]) * w, ..air });
                t += 1.0;
            }
            if k == 1 {
                t += 10.0;
            }
        }
        let nav = Nav::of(&f, &m, &ab).unwrap();
        let get = |id: &str, came: &[(String, usize)]| nav.measure(&f, id, came).unwrap().0.unwrap();
        assert!((get("steerpoint_miss", &[]) - 300.0 / 1852.0).abs() < 0.01, "{}", get("steerpoint_miss", &[]));
        assert!((get("altitude_error", &[]) - 50.0 * FT_PER_M).abs() < 1.0, "{}", get("altitude_error", &[]));
        // A fight on the leg (check ride 7's, 5,000 ft lower) ends it: the altitude is graded up to the fight.
        let mid = f.samples.len() / 2;
        let fight = json!({"event": "fight", "state": "on", "t": f.samples[mid].t});
        let mut fought = Flight { samples: f.samples.clone(), events: vec![fight], ..Default::default() };
        for x in &mut fought.samples[mid..] {
            x.alt_m = Some(4572.0 - 1524.0);
        }
        let a = nav.measure(&fought, "altitude_error", &[]).unwrap().0.unwrap();
        assert!((a - 50.0 * FT_PER_M).abs() < 1.0, "{a}");
        assert!((get("time_on_target", &[]) - 10.0).abs() < 3.0, "{}", get("time_on_target", &[]));
        assert!(nav.measure(&f, "low_level_height_error", &[]).unwrap().0.is_none(), "no low leg in 3.1");
        // Lesson 3.3's final.
        let m = mission("f16i_navigation_instruments");
        let rw = runway(airbase_of(&m, &ab).unwrap(), "25R").unwrap();
        let lineup = rw.start_m + sim_bases::LINEUP_IN_M;
        let mut f = Flight { samples: vec![ground.clone()], ..Default::default() };
        for (i, out) in (500..7000).step_by(100).rev().enumerate() {
            let out = out as f64;
            let right = out * (-0.625_f64).to_radians().tan();
            let h = out * (sim_bases::GLIDE_PATH_DEG + 0.35).to_radians().tan();
            let along = lineup - out;
            let (x, y) = (
                rw.from[0] + rw.dir[0] * along + rw.dir[1] * right,
                rw.from[1] + rw.dir[1] * along - rw.dir[0] * right,
            );
            let s = Sample {
                t: 200.0 + i as f64,
                x,
                y,
                alt_m: Some(648.0 + h),
                agl_m: Some(h),
                heading: rw.heading,
                gear: true,
                on_ground: false,
                ..ground.clone()
            };
            f.samples.push(s);
        }
        let nav = Nav::of(&f, &m, &ab).unwrap();
        let get = |id: &str| nav.measure(&f, id, &[]).unwrap().0.unwrap();
        assert!((get("glideslope_deviation") - 1.0).abs() < 0.05, "{}", get("glideslope_deviation"));
        assert!((get("localizer_deviation") - 0.5).abs() < 0.05, "{}", get("localizer_deviation"));
        // The HUD's localizer reads the same there.
        let base = iaf_flight::airbase::Airbase {
            lineup: [(rw.from[0] + rw.dir[0] * lineup) as f32, (rw.from[1] + rw.dir[1] * lineup) as f32, 648.0],
            runway_deg: rw.heading as f32,
            glide_path_deg: Some(sim_bases::GLIDE_PATH_DEG as f32),
            ..Default::default()
        };
        let far = &f.samples[1];
        let p = [far.x as f32, far.y as f32, far.alt_m.unwrap() as f32];
        let (loc, _) = iaf_flight::airbase::ils(&[base], p).unwrap();
        assert!((loc.to_degrees().abs() - 0.625).abs() < 0.02, "{}", loc.to_degrees());
        assert!(nav.measure(&f, "touchdown_distance", &[]).is_none(), "the field's own measure");
        // The EPU started by hand (the displays dark, then back) and the landing: every step done; without it, half.
        let td = rw.start_m + 200.0;
        let (x, y) = (rw.from[0] + rw.dir[0] * td, rw.from[1] + rw.dir[1] * td);
        let mut f2 = Flight { samples: f.samples.clone(), ..Default::default() };
        f2.samples.push(Sample { t: 300.0, x, y, heading: rw.heading, gear: true, ..ground.clone() });
        f2.events.push(json!({"t": 300.0, "event": "touchdown", "sink_ms": 2.0}));
        f2.events.push(json!({"t": f2.samples[5].t, "event": "failure", "failure": "gen_epu"}));
        for s in &mut f2.samples[5..] {
            s.power = Some(1);
        }
        let field = Field::of(&m, &ab).unwrap();
        assert_eq!(flown(&f2, "emergency_checklist", &field, None).0, Some(50.0));
        f2.samples[20].power = Some(2);
        assert_eq!(flown(&f2, "emergency_checklist", &field, None).0, Some(100.0));
        // The F-15I's trim runaway, transfer pump and hydraulic leaks: the step is the landing.
        for id in ["trim_runaway", "xfer_pump", "leak_pc1_a", "leak_utl_b"] {
            let mut f4 = Flight { samples: f2.samples.clone(), ..Default::default() };
            f4.events.push(f2.events[0].clone());
            f4.events.push(json!({"t": f4.samples[5].t, "event": "failure", "failure": id}));
            assert_eq!(flown(&f4, "emergency_checklist", &field, None).0, Some(100.0), "{id}");
        }
        // An F-15's emergency with steps that end it: half without them.
        let mut f5 = Flight { samples: f2.samples.clone(), ..Default::default() };
        f5.events.push(f2.events[0].clone());
        f5.events.push(json!({"t": f5.samples[5].t, "event": "failure", "failure": "amad_fire"}));
        assert_eq!(flown(&f5, "emergency_checklist", &field, None).0, Some(50.0));
        f5.events.push(json!({"t": f5.samples[9].t, "event": "failure_over", "failure": "amad_fire"}));
        assert_eq!(flown(&f5, "emergency_checklist", &field, None).0, Some(100.0));
        f5.events[1]["failure"] = json!("split_flap");
        assert_eq!(flown(&f5, "emergency_checklist", &field, None).0, Some(100.0));
        // The fire at the start: the engine off soon after it, not at the parking.
        let parked = Sample { engine: true, throttle: 0.0, speed_kt: 0.0, ..ground.clone() };
        let samples = (0..200).map(|k| Sample { t: k as f64, engine: k < 190, ..parked.clone() }).collect();
        let event = json!({"t": 5.0, "event": "failure", "failure": "engine_fire"});
        let mut fire = Flight { samples, events: vec![event], ..Default::default() };
        assert_eq!(flown(&fire, "emergency_checklist", &field, None).0, Some(0.0));
        assert_eq!(flown(&fire, "fire_throttle_time", &field, None).0, Some(185.0));
        assert_eq!(flown(&fire, "abort_stopped", &field, None).0, None);
        fire.samples.iter_mut().skip(9).for_each(|x| x.engine = false);
        assert_eq!(flown(&fire, "emergency_checklist", &field, None).0, Some(100.0));
        assert_eq!(flown(&fire, "fire_throttle_time", &field, None).0, Some(4.0));
        // A twin's flameout: the other engine keeps the throttles up; the failed one's own throttle (not recorded)
        // cut and relit counts its OFF step. No relight: neither step, no air start.
        let mut f3 = Flight { samples: f.samples.clone(), ..Default::default() };
        f3.events.push(json!({"t": f3.samples[5].t, "event": "failure", "failure": "flameout"}));
        for (k, s) in f3.samples.iter_mut().enumerate() {
            (s.throttle, s.engine, s.rpm) = (0.6, k < 6, Some(if k < 6 { 90.0 } else { 30.0 }));
        }
        assert_eq!(flown(&f3, "emergency_checklist", &field, None).0, Some(0.0));
        assert_eq!(flown(&f3, "airstart_done", &field, None).0, Some(0.0));
        (f3.samples[20].engine, f3.samples[20].rpm) = (true, Some(IDLE_RPM));
        assert_eq!(flown(&f3, "emergency_checklist", &field, None).0, Some(100.0));
        f3.samples.last_mut().unwrap().throttle = 0.0;
        assert_eq!(flown(&f3, "emergency_checklist", &field, None).0, Some(100.0), "the landing's idle");
        assert_eq!(flown(&f3, "airstart_done", &field, None).0, Some(1.0));
        // The taxi speed: the landing's roll-out on the runway is no taxi; a taxi off it is.
        let td_roll = Sample { t: 301.0, speed_kt: 140.0, ..f2.samples[f2.samples.len() - 1].clone() };
        f2.samples.push(td_roll);
        f2.samples.push(Sample { t: 400.0, x: x + 500.0, y: y + 500.0, speed_kt: 18.0, ..ground.clone() });
        assert_eq!(flown(&f2, "taxi_speed", &field, None).0, Some(18.0));
        let came = vec![("gen_epu".to_string(), 5)];
        // A failure's minute: the altitude held from its start.
        f2.samples[6].alt_m = f2.samples[5].alt_m.map(|a| a - 30.0);
        let a = nav.measure(&f2, "altitude_error", &came).unwrap().0.unwrap();
        assert!(a < -98.0, "{a}");
    }

    /// The air-to-ground items (training.md §16.6) read the passes: the dive deliveries apart from the level guided
    /// releases, the bombs on a target by their weapon's impacts, the gun's bursts with a hit, the lowest height after.
    #[test]
    fn the_air_to_ground_items_read_the_passes() {
        let at = |t: f64, vs: f64, agl: f64| Sample {
            t,
            vs_ms: Some(vs),
            speed_kt: 450.0,
            agl_m: Some(agl),
            ..Sample::default()
        };
        // 450 kt = 231.5 m/s: -115.7 m/s is a 30° dive, -173.6 m/s 48.6°.
        let samples = vec![
            at(0.0, 0.0, 3000.0),
            at(10.0, -115.7, 1372.0),
            at(12.0, 0.0, 400.0),
            at(20.0, -173.6, 1600.0),
            at(25.0, 0.0, 120.0),
            at(40.0, 0.0, 2000.0),
            at(60.0, -40.0, 300.0),
            at(64.0, 0.0, 90.0),
            at(70.0, 0.0, 1000.0),
        ];
        let events = vec![
            json!({"t": 10.0, "event": "fire", "weapon": "MK-82", "n": 1}),
            json!({"t": 20.0, "event": "fire", "weapon": "MK-82", "n": 1}),
            json!({"t": 30.0, "event": "impact", "weapon": "MK-82", "n": 1}),
            json!({"t": 40.0, "event": "fire", "weapon": "GBU-31", "n": 1}),
            json!({"t": 40.5, "event": "fire", "weapon": "GBU-12", "n": 1}),
            json!({"t": 70.0, "event": "impact", "weapon": "GBU-31", "n": 1}),
            json!({"t": 61.0, "event": "fire", "weapon": "20 MM", "n": 80, "gun": true}),
            json!({"t": 60.5, "event": "impact", "weapon": "20 MM", "n": 4, "gun": true}),
            json!({"t": 69.0, "event": "fire", "weapon": "20 MM", "n": 80, "gun": true}),
        ];
        let f = Flight { samples, events, cut_lines: 0 };
        let r = rules(&json!({"lesson": "ground_attack.ccip", "training": {"kind": "lesson", "end": ["parked"],
            "calls": [], "time_budget_s": 60, "end_hold_s": 5, "goals": []}}))
        .unwrap()
        .unwrap();
        let m = |id| measure(&f, id, &json!({}), &r, &[]);
        assert_eq!(m("bomb_hits"), (Some(50.0), Some(1)), "one of the two dive bombs, the later impact its own");
        assert!((m("dive_angle_error").0.unwrap() - 39.3).abs() < 0.1, "{:?}", m("dive_angle_error"));
        assert!((m("release_height_error").0.unwrap() - 4875.0).abs() < 1.0, "{:?}", m("release_height_error"));
        assert_eq!(m("guided_hits").0, Some(50.0), "the GBU-31 on, the GBU-12 off; both level");
        assert_eq!(m("strafe_hits").0, Some(50.0), "the first burst hit, the second not");
        assert_eq!(m("recovery_height"), (Some(90.0 * FT_PER_M), Some(7)), "the lowest within 15 s of a pass");
        // A pair: two releases a moment apart, then both impacts.
        let mut pair = Flight { samples: f.samples.clone(), ..Flight::default() };
        pair.events =
            [10.0, 10.1].iter().map(|t| json!({"t": t, "event": "fire", "weapon": "MK-82", "n": 1})).collect();
        pair.events.extend([30.0, 30.1].iter().map(|t| json!({"t": t, "event": "impact", "weapon": "MK-82", "n": 1})));
        assert_eq!(measure(&pair, "bomb_hits", &json!({}), &r, &[]).0, Some(100.0), "both of a pair");
        let none = Flight { samples: f.samples.clone(), ..Flight::default() };
        for id in ["bomb_hits", "dive_angle_error", "guided_hits", "strafe_hits"] {
            assert_eq!(measure(&none, id, &json!({}), &r, &[]).0, None, "{id}: no release, not flown");
        }
        // The Baz's one bomb hung: nothing to grade; with others left the item stays (Unsatisfactory when not flown).
        let hung = |left: i64| Flight {
            samples: f.samples.clone(),
            events: vec![json!({"t": 5.0, "event": "hung", "weapon": "GBU-31", "left": left})],
            ..Flight::default()
        };
        assert!(no_bomb_left(&hung(0), "guided_hits") && !no_bomb_left(&hung(2), "guided_hits"));
        assert!(!no_bomb_left(&hung(0), "strafe_hits") && !no_bomb_left(&none, "guided_hits"));
    }

    /// The threat items (training.md §16.13) read the sites' events: the hits by a site's part (not another's), the
    /// time in the air between a part's `in_sight` and its `masked`, the parts destroyed.
    #[test]
    fn the_threat_items_read_the_sites() {
        let at = |t: f64, on_ground: bool| Sample { t, on_ground, speed_kt: 400.0, ..Sample::default() };
        let samples = (0..=10).map(|k| at(10.0 * k as f64, k == 0)).collect();
        let events = vec![
            json!({"t": 5.0, "event": "in_sight", "key": "ad:3"}),
            json!({"t": 12.0, "event": "in_sight", "key": "ad:4"}),
            json!({"t": 22.0, "event": "masked", "key": "ad:3"}),
            json!({"t": 33.0, "event": "masked", "key": "ad:4"}),
            json!({"t": 55.0, "event": "in_sight", "key": "ad:3"}),
            json!({"t": 61.0, "event": "masked", "key": "ad:3"}),
            json!({"t": 41.0, "event": "hit", "key": "ad:4", "kind": "missile"}),
            json!({"t": 45.0, "event": "hit", "key": "mig29:1", "kind": "missile"}),
            json!({"t": 80.0, "event": "kill", "key": "ad:4"}),
            json!({"t": 81.0, "event": "kill", "key": "target:2"}),
        ];
        let f = Flight { samples, events, cut_lines: 0 };
        let r = rules(&json!({"lesson": "threats.defeat_sam", "training": {"kind": "lesson", "end": ["parked"],
            "calls": [], "time_budget_s": 60, "end_hold_s": 5, "goals": []}}))
        .unwrap()
        .unwrap();
        let m = |id| measure(&f, id, &json!({}), &r, &[]);
        assert_eq!(m("sam_hits"), (Some(1.0), Some(5)), "the site's hit, at the sample after it");
        // Seen over the samples 10 to 40 (ad:3 from 5, ad:4 to 33) and 60 to 70 (ad:3 from 55 to 61): 40 s.
        assert_eq!(m("inside_sam_reach"), (Some(40.0), Some(1)));
        assert_eq!(m("sam_site_destroyed").0, Some(1.0));
        let none = Flight { samples: f.samples.clone(), ..Flight::default() };
        assert_eq!(measure(&none, "inside_sam_reach", &json!({}), &r, &[]).0, None, "no site: not flown");
        assert_eq!(measure(&none, "sam_hits", &json!({}), &r, &[]).0, None, "never in a site's sight: not flown");
    }

    /// Lesson 8.1's countermeasure time: from a site's first launch to the first countermeasure key at or after it (a
    /// key before it, or another unit's launch, does not count); never pressed, to the recording's end; no site's
    /// launch, not flown.
    #[test]
    fn the_countermeasure_time_reads_the_keys() {
        let samples: Vec<Sample> = (0..=10).map(|k| Sample { t: 10.0 * k as f64, ..Sample::default() }).collect();
        let r = rules(&json!({"lesson": "threats.rwr", "training": {"kind": "lesson", "end": ["parked"],
            "calls": [], "time_budget_s": 60, "end_hold_s": 5, "goals": []}}))
        .unwrap()
        .unwrap();
        let cm = |events: Vec<Value>| {
            measure(
                &Flight { samples: samples.clone(), events, cut_lines: 0 },
                "countermeasure_time",
                &json!({}),
                &r,
                &[],
            )
        };
        let launch = |t: f64, key: &str| json!({"t": t, "event": "launch", "key": key, "type": 630});
        let key = |t: f64| json!({"t": t, "event": "countermeasure", "input": "chaff"});
        let flown =
            vec![key(5.0), launch(20.0, "mig29:1"), launch(31.0, "ad:3"), key(33.5), launch(40.0, "ad:3"), key(50.0)];
        assert_eq!(
            cm(flown),
            (Some(2.5), Some(4)),
            "the first key after the site's first launch, placed at the launch"
        );
        assert_eq!(cm(vec![key(5.0), launch(31.0, "ad:3")]).0, Some(69.0), "never pressed: to the recording's end");
        assert_eq!(cm(vec![key(5.0), launch(20.0, "mig29:1")]).0, None, "no site's launch: not flown");
    }

    /// Every lesson's `checklist` names items of its jet's checklist card (training.md §12), once each, in the card's
    /// order, and holds the flight model's six start-up steps.
    #[test]
    fn the_air_to_air_items_read_the_fight() {
        let m = json!({"drones": [{"count": 2}], "aggressor": {"setups": ["offensive", "defensive"]}});
        assert_eq!(targets(&m), 4);
        let at = |t: f64, g: f64, on_ground: bool| Sample { t, g: Some(g), on_ground, ..Sample::default() };
        let f = Flight {
            samples: vec![at(0.0, 1.0, true), at(10.0, 1.0, false)],
            events: vec![
                json!({"event": "shot", "range_m": 30000.0, "max_m": 60000.0, "min_m": 1000.0}),
                json!({"event": "shot", "range_m": 70000.0, "max_m": 60000.0, "min_m": 1000.0}),
                json!({"event": "shot"}),
                json!({"event": "kill", "air": true}),
                json!({"event": "kill", "air": true, "assist": true}),
                json!({"event": "kill", "air": false}),
                json!({"event": "sim_kill", "by": "player", "how": "gun"}),
                json!({"event": "sim_kill", "by": "aggressor", "how": "missile"}),
                json!({"event": "engagement", "n": 1, "tracked_s": 2.5}),
                json!({"event": "engagement", "n": 2, "tracked_s": 1.0}),
            ],
            cut_lines: 0,
        };
        let r = rules(&json!({"lesson": "air_to_air.drone", "training": {"kind": "lesson", "end": ["parked"],
            "calls": [], "time_budget_s": 60, "end_hold_s": 5, "goals": []}}))
        .unwrap()
        .unwrap();
        let mission = json!({"drones": [{"count": 2}], "aggressor": {"setups": ["offensive", "defensive"]}});
        let m = |id| measure(&f, id, &mission, &r, &[]).0;
        assert_eq!(m("targets_killed"), Some(50.0), "a drone and an aggressor of four");
        assert_eq!(m("shots_in_reach").map(f64::round), Some(33.0), "one of three inside the DLZ");
        assert_eq!(m("times_killed"), Some(1.0));
        assert_eq!(m("tracking_time"), Some(3.5));
        let none = Flight { samples: f.samples.clone(), ..Flight::default() };
        assert_eq!(measure(&none, "tracking_time", &json!({}), &r, &[]).0, None, "no engagement: not flown");
        assert_eq!(measure(&none, "shots_in_reach", &json!({}), &r, &[]).0, None, "no shot: not flown");
    }

    #[test]
    fn lessons_name_their_jets_card_items() {
        let cards = crate::sim::read_dir(&data().join("checklists")).unwrap();
        for m in crate::sim::read_dir(&data().join("missions")).unwrap() {
            let Some(r) = rules(&m.v).unwrap() else { continue };
            if r.checklist.is_empty() {
                continue;
            }
            let unit = m.v["start"]["unit"].as_str().unwrap();
            let card = cards.iter().find(|c| c.v["jets"].as_array().unwrap().iter().any(|j| j == unit)).unwrap();
            let ids: Vec<&str> = card.v["sections"]
                .as_array()
                .unwrap()
                .iter()
                .flat_map(|s| s["items"].as_array().unwrap())
                .map(|it| it["id"].as_str().unwrap())
                .collect();
            let at: Vec<usize> = r.checklist.iter().map(|c| ids.iter().position(|i| i == c).unwrap()).collect();
            assert!(at.windows(2).all(|w| w[0] < w[1]), "{unit}: {:?} in the card's order", r.checklist);
            // A start-up mission asks for the whole start; a course lesson for what it teaches.
            if r.kind == Kind::Startup {
                let need = if unit == "f35i" { 4 } else { 6 };
                assert_eq!(STEPS.iter().filter(|s| r.checklist.iter().any(|c| c == *s)).count(), need, "{unit}");
            }
        }
    }

    #[test]
    fn a_clean_takeoff_passes_with_its_numbers() {
        let (text, rw) = takeoff(CLEAN);
        keep("clean_takeoff.jsonl", &text);
        let d = scored(&text, "ramon_takeoff");
        assert!(d.pass, "{:?}", d.reasons);
        let near =
            |id: &str, want: f64, tol: f64| assert!((value(&d, id) - want).abs() <= tol, "{id}: {}", value(&d, id));
        near("taxi_time", 70.0, 0.2);
        near("lineup_heading_error", 2.0, 0.01);
        near("roll_start_from_runway_start", 100.0, 1.0);
        // v² / 2a at 165 kt and 3 m/s².
        near("roll_length", (165.0 * KT).powi(2) / 6.0, 15.0);
        near("liftoff_speed", 165.0, 1.0);
        // The pitch passes 2° on the seventh 0.3° step from 150 kt, 0.6 s later at 3 m/s².
        near("rotation_speed", 150.0 + 2.1 / KT, 1.0);
        near("gear_up_time", 3.0, 0.2);
        near("gear_up_height", 31.0, 2.0);
        near("max_centreline_offset", 0.0, 0.1);
        near("gross_weight", 8573.0 + 3000.0, 0.1);
        // The Sufa's course figures (its airframe's `course.takeoff_kt`).
        near("reference_speed", 147.0 + 52.0 * (11573.0 - 9072.0) / 12700.0, 0.1);
        let left = rw.length_m - rw.far_start_m - (rw.start_m + 100.0 + value(&d, "roll_length"));
        near("runway_left", left, 1.0);
        // The debrief record names every string it uses in both languages.
        let j = d.to_json();
        for lang in ["en", "he"] {
            for i in j["items"].as_array().unwrap() {
                assert!(j["strings"][lang][i["id"].as_str().unwrap()].is_string(), "{lang}: {}", i["id"]);
            }
        }
        assert_eq!(j["strings"]["en"]["tower_calls"], "Tower calls");
        assert_eq!(value(&d, "tower_calls"), 0.0);
        let runway = d.items.iter().find(|i| i.id == "runway").unwrap();
        assert_eq!(runway.text.as_deref(), Some("25R"));
        // The sheet's goals: the rules' list, each an item of the record.
        assert_eq!(
            j["goals"],
            json!(["runway", "liftoff_speed", "reference_speed", "max_centreline_offset", "tower_calls"])
        );
        for g in j["goals"].as_array().unwrap() {
            assert!(d.items.iter().any(|i| i.id == g), "{g}");
        }
    }

    /// A recording with `events` (JSON objects) appended.
    fn with(text: &str, events: &[Value]) -> String {
        events.iter().fold(text.to_string(), |t, e| t + &format!("{e}\n"))
    }

    /// The range (`ramon_range`): the take-off, then the recorder's kill events; passes once its kills are made,
    /// within the budget, and names the kills still missing.
    #[test]
    fn a_range_passes_on_its_kills() {
        let (text, _) = takeoff(CLEAN);
        let m = mission("ramon_range");
        let Some(Rules { kind: Kind::Range { air_kills, ground_kills }, .. }) = rules(&m).unwrap() else {
            panic!("ramon_range is no range")
        };
        let kill = |air: bool, t: f64| format!("{}\n", json!({"event": "kill", "air": air, "t": t}));
        let all: String = (0..air_kills).map(|i| kill(true, 200.0 + i as f64)).collect::<String>()
            + &(0..ground_kills).map(|i| kill(false, 300.0 + i as f64)).collect::<String>();
        let d = scored(&(text.clone() + &all), "ramon_range");
        assert!(d.pass, "{:?}", d.reasons);
        assert_eq!(value(&d, "air_kills"), air_kills as f64);
        assert_eq!(value(&d, "ground_kills"), ground_kills as f64);
        assert!(d.checks.iter().all(|c| c.mark == Mark::Ok));
        // One drone short and no ground kill: both named, the drones' tip first.
        let d = scored(&(text + &kill(true, 200.0).repeat(air_kills - 1)), "ramon_range");
        assert!(!d.pass);
        assert_eq!(d.reasons, ["short_air_kills", "short_ground_kills"]);
        assert_eq!(d.next().unwrap().0, "next_air_kills");
    }

    #[test]
    fn a_crashed_takeoff_fails_at_once_with_the_crash_first() {
        // A crash on the roll, before any lift-off.
        let text = with(&takeoff(CLEAN).0, &[json!({"t": 75.0, "event": "crash", "reason": "tail strike"})]);
        let d = scored(&text, "ramon_takeoff");
        assert!(!d.pass);
        assert_eq!(d.reasons[0], "crash");
        assert!(!d.reasons.contains(&Why::GearDown), "{:?}", d.reasons);
    }

    #[test]
    fn an_ejection_fails_with_its_reason_first() {
        let text = with(&takeoff(CLEAN).0, &[json!({"t": 40.0, "event": "eject", "short": true})]);
        assert_eq!(scored(&text, "ramon_takeoff").reasons, ["ejected"]);
    }

    #[test]
    fn damage_fails() {
        let text = with(&takeoff(CLEAN).0, &[json!({"t": 80.0, "event": "hit", "kind": "gun", "damage": 0.1})]);
        assert_eq!(scored(&text, "ramon_takeoff").reasons, ["damage"]);
    }

    #[test]
    fn leaving_the_pavement_fails() {
        let text = with(&takeoff(CLEAN).0, &[json!({"t": 30.0, "event": "surface", "paved": false})]);
        assert_eq!(scored(&text, "ramon_takeoff").reasons, ["off_pavement"]);
        // The live check: the parking spot and the lineup point paved, 200 m beside the runway not.
        let data = data();
        let mut w = Watch::open(&data.join("missions/ramon_takeoff.json"), &data.join("airbases")).unwrap();
        w.rules.clearances.clear(); // the pavement alone (the clearances: a_phase_without_clearance_fails)
        let rw = runway(airbase_of(&mission("ramon_takeoff"), &airbases()).unwrap(), "25R").unwrap();
        let at =
            |s: f64, d: f64| [rw.from[0] + s * rw.dir[0] + d * rw.dir[1], rw.from[1] + s * rw.dir[1] - d * rw.dir[0]];
        let [x, y] = at(rw.start_m + 100.0, 0.0);
        assert_eq!(
            w.check(&Now {
                on_ground: true,
                x,
                y,
                crashed: false,
                damage: 0.0,
                ejected: false,
                fault: None,
                ..Default::default()
            }),
            None
        );
        let spot = w.base.parking[0].at;
        assert_eq!(
            w.check(&Now {
                on_ground: true,
                x: spot[0],
                y: spot[1],
                crashed: false,
                damage: 0.0,
                ejected: false,
                fault: None,
                ..Default::default()
            }),
            None
        );
        let [x, y] = at(1000.0, 200.0);
        assert_eq!(
            w.check(&Now {
                on_ground: true,
                x,
                y,
                crashed: false,
                damage: 0.0,
                ejected: false,
                fault: None,
                ..Default::default()
            }),
            Some(Why::OffPavement)
        );
        assert_eq!(
            w.check(&Now {
                on_ground: false,
                x,
                y,
                crashed: false,
                damage: 0.0,
                ejected: false,
                fault: None,
                ..Default::default()
            }),
            None,
            "airborne"
        );
        assert_eq!(
            w.check(&Now {
                on_ground: true,
                x: spot[0],
                y: spot[1],
                crashed: false,
                damage: 0.2,
                ejected: false,
                fault: None,
                ..Default::default()
            }),
            Some(Why::Damage)
        );
        assert_eq!(
            w.check(&Now {
                on_ground: true,
                x,
                y,
                crashed: true,
                damage: 0.0,
                ejected: false,
                fault: None,
                ..Default::default()
            }),
            Some(Why::Crash)
        );
        let out = Now { on_ground: false, x, y, ejected: true, ..Default::default() };
        assert_eq!(w.check(&out), Some(Why::Ejected));
        assert_eq!(w.rules.end_hold_s, 5.0);
    }

    /// A rolling take-off: from a stop 450 m off the runway the jet accelerates without stopping; the roll starts
    /// where it enters the runway.
    #[test]
    fn a_rolling_takeoff_starts_its_roll_on_the_runway() {
        let (text, rw) = takeoff(Opts { rolling: true, ..CLEAN });
        let d = scored(&text, "ramon_takeoff");
        assert!(d.pass, "{:?}", d.reasons);
        // The entry: the first taxi sample within half the width of the centreline, 100 m in from the runway start.
        assert!((value(&d, "roll_start_from_runway_start") - 100.0).abs() < 1.0);
        assert!(value(&d, "lineup_heading_error").abs() < 0.01);
        assert!(value(&d, "max_centreline_offset") <= rw.width_m / 2.0);
    }

    /// One taxi sample recorded off the ground is no lift-off: the take-off scores as the clean one.
    #[test]
    fn a_glitch_off_the_ground_is_no_liftoff() {
        let d = scored(&takeoff(Opts { glitch: true, ..CLEAN }).0, "ramon_takeoff");
        let clean = scored(&takeoff(CLEAN).0, "ramon_takeoff");
        assert!(d.pass, "{:?}", d.reasons);
        assert_eq!(d.items, clean.items);
    }

    /// A rotation that first passes 2° on the lift-off sample is found there.
    #[test]
    fn a_rotation_on_the_liftoff_sample_counts() {
        let d = scored(&takeoff(Opts { rotate_kt: 165.0, pitch_step: 3.0, ..CLEAN }).0, "ramon_takeoff");
        assert_eq!(value(&d, "rotation_speed"), value(&d, "liftoff_speed"));
    }

    /// A recording cut mid-line at its end scores, the cut line counted; a bad line in the middle refuses it.
    #[test]
    fn a_cut_last_line_is_skipped() {
        let text = takeoff(CLEAN).0;
        let cut = format!("{text}[123.4, 56");
        let d = scored(&cut, "ramon_takeoff");
        assert!(d.pass, "{:?}", d.reasons);
        assert_eq!(value(&d, "cut_lines"), 1.0);
        let mut lines: Vec<&str> = text.lines().collect();
        lines.insert(5, "[1, 2");
        let e = parse_flight(&lines.join("\n")).unwrap_err().to_string();
        assert!(e.starts_with("line 6:"), "{e}");
    }

    #[test]
    fn a_flight_without_samples_is_refused() {
        let empty = Flight::default();
        assert!(score(&empty, &mission("ramon_startup"), &[]).is_err());
    }

    #[test]
    fn a_gear_down_climb_out_fails() {
        let (text, _) = takeoff(Opts { gear_up: false, ..CLEAN });
        keep("gear_down_takeoff.jsonl", &text);
        let d = scored(&text, "ramon_takeoff");
        assert_eq!(d.reasons, ["gear_down"]);
        assert!(value(&d, "gear_up_time").is_nan());
    }

    #[test]
    fn a_runway_excursion_fails() {
        let (text, _) = takeoff(Opts { drift_m: 40.0, ..CLEAN });
        keep("excursion_takeoff.jsonl", &text);
        let d = scored(&text, "ramon_takeoff");
        assert_eq!(d.reasons, ["excursion"]);
        assert!(value(&d, "max_centreline_offset") > 22.6);
        // The fault's place: the first sample of the roll off the runway, on the track's frame.
        let f = &d.faults[0];
        assert_eq!(f.id, "excursion");
        let off = d.checks.iter().find(|c| c.id == "goal_centreline").unwrap();
        assert_eq!(off.grade(), Grade::Unsatisfactory);
        assert_eq!(d.grade(), LessonGrade::Unsatisfactory);
        let j = d.to_json();
        assert_eq!(j["faults"][0]["id"], "excursion");
        assert!(j["faults"][0]["t"].as_f64().unwrap() > 70.0 && j["faults"][0]["at"].as_array().unwrap().len() == 2);
    }

    #[test]
    fn the_faults_are_placed_on_the_track_once_each() {
        let text = with(
            &takeoff(CLEAN).0,
            &[
                json!({"t": 40.0, "event": "hit"}),
                json!({"t": 45.0, "event": "hit"}),
                json!({"t": 75.0, "event": "crash"}),
            ],
        );
        let d = scored(&text, "ramon_takeoff");
        assert_eq!(d.faults.iter().map(|f| f.id).collect::<Vec<_>>(), ["damage", "crash"]);
        let f = parse_flight(&text).unwrap();
        let at = f.samples.iter().find(|x| x.t >= 40.0).unwrap();
        assert_eq!((d.faults[0].t, d.faults[0].at), (at.t - f.samples[0].t, [at.x, at.y]));
        assert_eq!(d.grade(), LessonGrade::Unsatisfactory, "a crash fails the lesson");
        assert_eq!(d.to_json()["strings"]["he"]["damage"], fill("damage", 1, &[]));
    }

    #[test]
    fn a_phase_without_clearance_fails() {
        let data = data();
        let open = || Watch::open(&data.join("missions/ramon_takeoff.json"), &data.join("airbases")).unwrap();
        let w = open();
        assert_eq!(w.rules.clearances, ["startup", "taxi", "takeoff"]);
        let rw = runway(airbase_of(&mission("ramon_takeoff"), &airbases()).unwrap(), "25R").unwrap();
        let spot = w.base.parking.iter().find(|p| p.unit == "f16i").unwrap().at;
        let lineup = [rw.from[0] + (rw.start_m + 100.0) * rw.dir[0], rw.from[1] + (rw.start_m + 100.0) * rw.dir[1]];
        let answers = |a: &[&str]| a.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        let cleared = |a: &[&str]| Cleared::of(&answers(a), false);
        let h = rw.heading;
        let at = |p: [f64; 2], c: Cleared| Now {
            on_ground: true,
            x: p[0],
            y: p[1],
            heading: h,
            cleared: c,
            ..Default::default()
        };
        let start = cleared(&["ACFT_CLEAR_TO_START"]);
        let taxi = cleared(&["ACFT_CLEAR_TO_START", "ACFT_TAXI_TO_RUNWAY"]);
        let lined = cleared(&["ACFT_CLEAR_TO_START", "ACFT_TAXI_TO_RUNWAY", "ACFT_CLEAR_TO_LINEUP_NW"]);
        let all = cleared(&["ACFT_CLEAR_TO_START", "ACFT_TAXI_TO_RUNWAY", "ACFT_CLEAR_TO_TAKEOFF"]);
        // The engine start: the starter turning the engine without start-up clearance; asked and told to hold, too.
        let mut w = open();
        let turning = Now { rpm: 3.0, ..at(spot, Cleared::default()) };
        assert_eq!(w.check(&turning), None, "below 5 % RPM: not started");
        assert_eq!(w.check(&Now { rpm: 6.0, ..turning }), Some(Why::NoStartClearance));
        let held = cleared(&["ACFT_HOLD_POS"]);
        assert_eq!(open().check(&Now { rpm: 20.0, ..at(spot, held) }), Some(Why::NoStartClearance));
        assert_eq!(open().check(&Now { rpm: 60.0, ..at(spot, start) }), None);
        // Leaving the spot: 10 m from where the jet first stood; brake creep within it is no taxi.
        let mut w = open();
        let idle = Now { rpm: 60.0, ..at(spot, start) };
        assert_eq!(w.check(&idle), None);
        assert_eq!(w.check(&Now { x: spot[0] + 6.0, y: spot[1] + 6.0, ..idle }), None, "8.5 m: creep");
        assert_eq!(w.check(&Now { x: spot[0] + 11.0, ..idle }), Some(Why::NoTaxiClearance));
        let mut w = open();
        assert_eq!(w.check(&Now { rpm: 60.0, ..at(spot, taxi) }), None);
        assert_eq!(w.check(&Now { x: spot[0] + 11.0, rpm: 60.0, ..at(spot, taxi) }), None, "taxi cleared");
        // The runway: entering it needs line-up (or take-off) clearance, the roll take-off clearance.
        let mut w = open();
        assert_eq!(w.check(&Now { rpm: 60.0, ..at(spot, taxi) }), None);
        let hold = [lineup[0] - 100.0 * rw.dir[0], lineup[1] - 100.0 * rw.dir[1]];
        assert_eq!(w.check(&Now { rpm: 60.0, ..at(hold, taxi) }), None, "the holding point on the centreline");
        assert_eq!(w.check(&Now { rpm: 60.0, ..at(lineup, taxi) }), Some(Why::NoRunwayClearance));
        let mid = [lineup[0] + 1500.0 * rw.dir[0], lineup[1] + 1500.0 * rw.dir[1]];
        assert_eq!(open().check(&Now { rpm: 60.0, ..at(mid, taxi) }), Some(Why::NoRunwayClearance), "past midfield");
        let mut w = open();
        assert_eq!(w.check(&Now { rpm: 60.0, ..at(spot, lined) }), None);
        assert_eq!(w.check(&Now { rpm: 60.0, speed_kt: 10.0, ..at(lineup, lined) }), None, "lining up");
        assert_eq!(w.check(&Now { rpm: 100.0, speed_kt: 35.0, ..at(lineup, lined) }), Some(Why::NoTakeoffClearance));
        let mut w = open();
        assert_eq!(w.check(&Now { rpm: 60.0, ..at(spot, all) }), None);
        assert_eq!(w.check(&Now { rpm: 100.0, speed_kt: 120.0, ..at(lineup, all) }), None, "the clean roll");
        // A hot start holds the start, taxi and line-up; a start-up mission needs the start-up and taxi clearances.
        let mut w = open();
        let hot = Cleared::of(&[], true);
        assert_eq!(w.check(&Now { rpm: 60.0, ..at(lineup, hot) }), None);
        assert_eq!(w.check(&Now { rpm: 100.0, speed_kt: 40.0, ..at(lineup, hot) }), Some(Why::NoTakeoffClearance));
        let s = Watch::open(&data.join("missions/ramon_startup.json"), &data.join("airbases")).unwrap();
        assert_eq!(s.rules.clearances, ["startup", "taxi"]);
        // The recording carries the live check's reason: the CLI's score fails with it first.
        let text = with(&takeoff(CLEAN).0, &[json!({"t": 5.0, "event": "clearance", "reason": "no_taxi_clearance"})]);
        let d = scored(&text, "ramon_takeoff");
        assert_eq!(d.reasons[0], "no_taxi_clearance");
        assert_eq!(d.to_json()["strings"]["he"]["no_taxi_clearance"], "הסעה ללא אישור הסעה מהמגדל.");
    }

    /// The lesson's shutdown is no fault at the card's throttle_off, in a lesson whose checklist names it (1.2) and in
    /// one that names none (2.1: the whole card); elsewhere and earlier it stands.
    #[test]
    fn a_lesson_shutdown_at_its_card_item_is_no_fault() {
        let data = data();
        let open = |m: &str| Watch::open(&data.join(format!("missions/{m}.json")), &data.join("airbases")).unwrap();
        for m in ["f16i_ground_engine", "f16i_pattern_first_flight", "f35i_air_to_air_drone"] {
            let w = open(m);
            assert_eq!(w.step_fault("cutoff", "shutdown", "throttle_off", false), "", "{m}: the card's shutdown");
            assert_eq!(w.step_fault("cutoff", "shutdown", "gear_up", false), "shutdown", "{m}: a cut-off before it");
            assert_eq!(
                w.step_fault("cutoff", "shutdown", "gear_up", true),
                "",
                "{m}: on the ground after an engine fire"
            );
            assert_eq!(w.step_fault("starter", "no_fuel", "throttle_off", true), "no_fuel", "{m}: another fault");
        }
        assert_eq!(
            open("ramon_takeoff").step_fault("cutoff", "shutdown", "throttle_off", false),
            "shutdown",
            "no lesson"
        );
    }

    #[test]
    fn a_wrong_runway_warns_lined_up_and_fails_at_the_roll() {
        let data = data();
        let mut w = Watch::open(&data.join("missions/ramon_takeoff.json"), &data.join("airbases")).unwrap();
        assert_eq!(w.runway_designator(), "25R");
        let rw = runway(airbase_of(&mission("ramon_takeoff"), &airbases()).unwrap(), "25R").unwrap();
        let p = [rw.from[0] + (rw.start_m + 100.0) * rw.dir[0], rw.from[1] + (rw.start_m + 100.0) * rw.dir[1]];
        let all = Cleared::of(&[], true);
        let now = |heading: f64, speed_kt: f64| Now {
            on_ground: true,
            x: p[0],
            y: p[1],
            heading,
            speed_kt,
            rpm: 80.0,
            cleared: all,
            ..Default::default()
        };
        assert_eq!(w.wrong_runway(&now(rw.heading, 0.0)), None, "lined up on 25R");
        assert_eq!(w.wrong_runway(&now(rw.heading + 90.0, 0.0)), None, "crossing it");
        let back = rw.heading + 180.0;
        assert_eq!(w.wrong_runway(&now(back, 0.0)), None, "a backtrack toward the 25R end: 07L's far half");
        assert_eq!(w.check(&now(back, 35.0)), Some(Why::WrongRunway), "but a roll there fails");
        let far = rw.length_m - rw.far_start_m - 100.0;
        let q = [rw.from[0] + far * rw.dir[0], rw.from[1] + far * rw.dir[1]];
        let at07 = |speed_kt: f64| Now { x: q[0], y: q[1], ..now(back, speed_kt) };
        assert_eq!(w.wrong_runway(&at07(0.0)).as_deref(), Some("07L"), "lined up on the far end");
        assert_eq!(w.check(&at07(10.0)), None, "lined up: a warning only");
        assert_eq!(w.check(&at07(35.0)), Some(Why::WrongRunway), "the roll fails");
        assert_eq!(w.wrong_runway(&Now { on_ground: false, ..at07(150.0) }), None, "airborne");
    }

    /// The mission's wind turns its runway (sim_bases::Base::mission_runway, the tower's rule): a wind from 066° makes
    /// Ramon's 25R take-off a 07L one, so 07L is the assigned end and a line-up on 25R is the wrong one.
    #[test]
    fn the_assigned_runway_turns_into_the_wind() {
        let data = data();
        let mut m = mission("ramon_takeoff");
        (m["wind_kt"], m["wind_from"]) = (json!(15), json!(66));
        let dir = std::env::temp_dir().join(format!("iaf-train-wind-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("ramon_takeoff_wind.json");
        std::fs::write(&path, m.to_string()).unwrap();
        let w = Watch::open(&path, &data.join("airbases")).unwrap();
        std::fs::remove_dir_all(&dir).unwrap();
        assert_eq!(w.runway_designator(), "07L");
        let rw = runway(airbase_of(&m, &airbases()).unwrap(), "25R").unwrap();
        let p = [rw.from[0] + (rw.start_m + 100.0) * rw.dir[0], rw.from[1] + (rw.start_m + 100.0) * rw.dir[1]];
        let now = Now { on_ground: true, x: p[0], y: p[1], heading: rw.heading, rpm: 80.0, ..Default::default() };
        assert_eq!(w.wrong_runway(&now).as_deref(), Some("25R"), "lined up on 25R in a wind from 066°");
    }

    #[test]
    fn the_menu_marks_the_call_that_fits() {
        let answers = |a: &[&str]| a.iter().map(|s| s.to_string()).collect();
        // Nevatim: the parking spot 337 m from the lineup point, the holding point 86 m.
        let mut s = RadioNow { on_ground: true, lineup_m: 337.0, hold_m: 86.0, ..Default::default() };
        assert_eq!(next_call(&s), Some("startup"));
        s.answers = answers(&["ACFT_CLEAR_TO_START"]);
        s.engine_on = true;
        assert!(next_call(&s).is_none(), "idle without the avionics: nothing");
        s.avionics = true;
        assert_eq!(next_call(&s), Some("taxi"));
        s.answers = answers(&["ACFT_CLEAR_TO_START", "ACFT_TAXI_TO_RUNWAY"]);
        assert!(next_call(&s).is_none(), "taxiing, short of the holding point: nothing");
        s.lineup_m = 158.0;
        assert!(next_call(&s).is_none(), "the taxi's last turns, short of the holding point: nothing");
        s.lineup_m = 90.0;
        assert_eq!(next_call(&s), Some("lineup"), "at the holding point: line-up");
        s.answers.push("ACFT_HOLD_POS".into());
        assert_eq!(next_call(&s), Some("lineup"), "told to hold: line-up again");
        s.answers.push("ACFT_CLEAR_TO_LINEUP_NW".into());
        assert_eq!(next_call(&s), Some("takeoff"), "line-up approved: take-off");
        s.lineup_m = 0.0;
        assert_eq!(next_call(&s), Some("takeoff"), "lined up: still take-off");
        s.answers = vec![];
        assert_eq!(next_call(&s), Some("taxi"), "started without start-up approval: taxi still offered");
        s.answers = answers(&["ACFT_CLEAR_TO_START", "ACFT_TAXI_TO_RUNWAY"]);
        assert_eq!(next_call(&s), Some("lineup"), "lined up without line-up approval: line-up");
        s.answers = answers(&["ACFT_CLEAR_TO_START"]);
        assert_eq!(next_call(&s), Some("taxi"), "at the holding point without taxi approved: no take-off");
        s.answers = answers(&["ACFT_CLEAR_TO_START", "ACFT_TAXI_TO_RUNWAY", "ACFT_CLEAR_TO_TAKEOFF"]);
        assert!(next_call(&s).is_none());
        s.on_ground = false;
        assert_eq!(next_call(&s), Some("landing"));
        // A hot ground start at the lineup point: take-off at once.
        let hot = RadioNow { on_ground: true, engine_on: true, avionics: true, hot: true, ..Default::default() };
        assert_eq!(next_call(&hot), Some("takeoff"));
        // The menu itself: every ground call on the ground, landing in the air.
        assert_eq!(radio_calls(&hot), ["startup", "taxi", "lineup", "takeoff", "radio_check"]);
        assert_eq!(radio_calls(&RadioNow::default()), AIR_CALLS);
        // A call out of order: the one it needs first.
        let a = |l: &[&str]| l.iter().map(|x| x.to_string()).collect::<Vec<_>>();
        assert_eq!(missing_before("takeoff", &[], false), Some("startup"));
        assert_eq!(
            missing_before("takeoff", &a(&["ACFT_CLEAR_TO_START", "ACFT_TAXI_TO_RUNWAY"]), false),
            Some("lineup")
        );
        assert_eq!(missing_before("taxi", &a(&["ACFT_CLEAR_TO_START"]), false), None);
        assert_eq!(missing_before("startup", &[], false), None);
        assert_eq!(missing_before("takeoff", &[], true), None, "a hot start");
    }

    /// The overhead pattern's calls in order and the tower's answers (training.md §8): the initial, the break,
    /// downwind with the gear, final for each of the three, the go-around; the gear up and a runway not clear.
    #[test]
    fn the_pattern_calls_get_their_answers() {
        let seq = [
            ("initial", true, true, "ACFT_INITIAL"),
            ("break", false, true, "ACFT_REPORT_GEAR"),
            ("downwind", false, true, "ACFT_GEARS_NOT_OPEN"),
            ("downwind", true, true, "ACFT_REPORT_FINAL"),
            ("final_touch_go", true, true, "ACFT_CLEAR_TOUCH_GO"),
            ("final_low", true, true, "ACFT_CLEAR_LOW_APPROACH"),
            ("final_low", true, false, "ACFT_GO_AROUND_RUNWAY"),
            ("go_around", true, true, "ACFT_TOWER_ROGER"),
            ("final_stop", false, true, "ACFT_GEARS_NOT_OPEN"),
            ("final_stop", true, false, "ACFT_GO_AROUND_RUNWAY"),
            ("final_stop", true, true, "ACFT_CLEAR_TO_LAND"),
        ];
        for (id, gear, clear, want) in seq {
            assert_eq!(pattern_answer(id, gear, clear), Some(want), "{id} gear {gear} clear {clear}");
        }
        assert_eq!(pattern_answer("landing", true, true), None, "the straight-in keeps the original's Ctrl+T");
        assert_eq!(pattern_answer("taxi", true, true), None);
        let air = radio_calls(&RadioNow::default());
        assert!(air.iter().skip(1).all(|c| pattern_answer(c, true, true).is_some()), "every pattern call answered");
    }

    #[test]
    fn the_startup_counts_from_the_engine_start() {
        // 20 s cold, then the throttle to idle (the engine starts) and two more moves.
        let samples: Vec<Sample> = (0..600)
            .map(|i| {
                let t = i as f64 * 0.1;
                let throttle = if t < 20.0 {
                    0.0
                } else if t < 40.0 {
                    0.1
                } else if t < 50.0 {
                    0.3
                } else {
                    0.0
                };
                Sample { t, engine: t >= 20.0, throttle, on_ground: true, gear: true, ..Default::default() }
            })
            .collect();
        let card = rules(&mission("ramon_startup")).unwrap().unwrap().checklist;
        assert!(STEPS.iter().all(|s| card.iter().any(|c| c == s)), "the lesson asks for the start's steps");
        let steps: Vec<Value> = card.iter().map(|s| json!({"t": 20.0, "event": "checklist", "item": s})).collect();
        let bare = jsonl(&samples);
        let text = with(&bare, &steps);
        keep("startup.jsonl", &text);
        // The checklist not flown: each step skipped.
        let skipped = scored(&bare, "ramon_startup");
        assert!(skipped.reasons.contains(&Why::SkipMainPower));
        assert_eq!(skipped.reasons.len(), card.len());
        // A hot start fails it first.
        let hot = json!({"t": 21.0, "event": "checklist", "step": "engine", "fault": "hot_start"});
        let hot_d = scored(&with(&text, &[hot]), "ramon_startup");
        assert_eq!(hot_d.reasons, ["hot_start"]);
        let faults = |d: &Debrief| d.items.iter().find(|i| i.id == "faults").and_then(|i| i.value);
        assert_eq!(
            (faults(&hot_d), faults(&scored(&text, "ramon_startup"))),
            (Some(1.0), Some(0.0)),
            "the faults counted"
        );
        // The throttle to OFF with the engine running (the shutdown, start.rs `cut_off`) fails it too.
        let off = json!({"t": 30.0, "event": "checklist", "step": "cutoff", "fault": "shutdown"});
        assert_eq!(scored(&with(&text, &[off]), "ramon_startup").reasons, ["shutdown"]);
        // A switch put back off fails its step; on again, it is done (the switches audit's M2).
        let off = json!({"t": 25.0, "event": "checklist", "item": "avionics", "on": false});
        assert_eq!(scored(&with(&text, std::slice::from_ref(&off)), "ramon_startup").reasons, ["skip_avionics"]);
        let again = json!({"t": 26.0, "event": "checklist", "item": "avionics"});
        assert!(scored(&with(&text, &[off, again]), "ramon_startup").pass);
        let d = scored(&text, "ramon_startup");
        assert!(d.pass, "a clean start-up passes at its end");
        assert!(d.goals.is_empty(), "the start-up's sheet: pass / fail and the reason");
        assert!((value(&d, "time_to_idle") - 24.0).abs() < 1e-9);
        // A crash fails it with the crash first, even with the engine at idle.
        let crashed = scored(&with(&text, &[json!({"t": 50.0, "event": "crash"})]), "ramon_startup");
        assert_eq!(crashed.reasons, ["crash"]);
        assert_eq!(value(&d, "throttle_moves"), 3.0);
        let mut m = mission("ramon_startup");
        m["training"]["time_budget_s"] = json!(10);
        let late = score(&parse_flight(&text).unwrap(), &m, &[]).unwrap();
        assert_eq!(late.reasons, ["over_time"]);
        let cold: Vec<Sample> = samples.iter().map(|s| Sample { engine: false, ..s.clone() }).collect();
        assert_eq!(scored(&with(&jsonl(&cold), &steps), "ramon_startup").reasons, ["no_start"]);
    }

    /// Every reason a flight can fail by and every course item is on telemetry's lists, every reason has its line; a name missing there would drop the
    /// flight's whole event.
    #[test]
    fn every_reason_has_its_name() {
        // Read, not built in: the setup stamps count what this file builds in (stamp.rs).
        let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
        let path = path.join("../../backend/telemetry/schema/events.schema.json");
        let schema: Value = serde_json::from_str(&std::fs::read_to_string(path).unwrap()).unwrap();
        let ids: Vec<&str> = Why::ALL.iter().map(|w| w.id()).collect();
        assert_eq!(schema["$defs"]["flight"]["properties"]["why"]["enum"], json!(ids));
        let items: Vec<&str> = course::course().items.iter().map(|i| i.0.as_str()).collect();
        let mut listed: Vec<&str> = (schema["$defs"]["flight"]["properties"]["why_item"]["enum"].as_array().unwrap())
            .iter()
            .map(|v| v.as_str().unwrap())
            .collect();
        listed.sort_by_key(|id| items.iter().position(|i| i == id));
        assert_eq!(listed, items, "the course's items");
        for w in Why::ALL {
            assert_eq!(Why::of(w.id()), Some(*w));
            let elsewhere = matches!(w, Why::NoScore | Why::ShotDown | Why::Left);
            assert_eq!(text(w.id(), "en").is_empty(), elsewhere, "{w:?}");
        }
    }

    #[test]
    fn telemetry_gets_the_rule_that_failed_first() {
        let d = |r: &[&str]| json!({"pass": false, "reasons": r});
        let end = Ended::default();
        for w in Why::ALL {
            assert_eq!(Why::sent(&d(&[w.id(), "over_time"]), end), Some((*w, None)));
        }
        // A pass sends none, also when the jet is lost after it.
        for crashed in [false, true] {
            assert_eq!(Why::sent(&json!({"pass": true, "reasons": []}), Ended { crashed, ..end }), None);
        }
        // An item graded Unsatisfactory goes with its id.
        let graded = json!([{"id": "taxi_speed", "grade": "average"}, {"id": "sink_rate", "grade": "unsat"}]);
        let unsat = json!({"pass": false, "reasons": ["item_unsat"], "graded": graded});
        assert_eq!(Why::sent(&unsat, end), Some((Why::ItemUnsat, Some("sink_rate"))));
        // Left with nothing failed: not what the score of the unfinished lesson says; a lost jet is named.
        let left = Ended { left: true, ..end };
        assert_eq!(Why::sent(&d(&["lesson_not_done"]), left), Some((Why::Left, None)));
        assert_eq!(Why::sent(&json!({}), end), Some((Why::Left, None)));
        assert_eq!(Why::sent(&d(&["lesson_not_done"]), Ended { crashed: true, ..left }), Some((Why::Crash, None)));
        // The rule stands when the jet is lost after it; a hit that destroyed the jet shot it down.
        let shot = Ended { shot_down: true, ..end };
        assert_eq!(Why::sent(&d(&["hot_start"]), shot), Some((Why::HotStart, None)));
        assert_eq!(Why::sent(&d(&["damage"]), shot), Some((Why::ShotDown, None)));
        // Never a string that is no name.
        assert_eq!(Why::sent(&d(&["/home/someone"]), end), Some((Why::Left, None)));
    }

    /// The debrief's sample flight (modern-iaf/tests/data/sample_flight.py writes it): a whole take-off at Ramon as
    /// the game records it, lifting off 18 kt above the reference speed, with a 1.8 g turn in the climb.
    fn sample_takeoff() -> String {
        std::fs::read_to_string(data().join("../tests/data/ramon_takeoff_flight.jsonl")).unwrap()
    }

    #[test]
    fn the_sample_flight_scores_with_its_goals_and_next_time() {
        let d = scored(&sample_takeoff(), "ramon_takeoff");
        assert!(d.pass, "{:?}", d.reasons);
        let ids: Vec<_> = d.checks.iter().map(|c| (c.id, c.mark)).collect();
        assert_eq!(
            ids,
            [
                ("goal_runway", Mark::Ok),
                ("goal_time", Mark::Ok),
                ("goal_heading", Mark::Ok),
                ("goal_centreline", Mark::Ok),
                ("goal_liftoff", Mark::Warn),
                ("goal_calls", Mark::Ok),
            ]
        );
        let j = d.to_json();
        // Each goal graded against its standard: what should have been flown, what was, the gap and the grade.
        let grades: Vec<&str> = j["checks"].as_array().unwrap().iter().map(|c| c["grade"].as_str().unwrap()).collect();
        assert_eq!(grades[4], "below", "the lift-off off the mark");
        assert!(grades.iter().enumerate().all(|(i, g)| i == 4 || ["average", "above"].contains(g)), "{grades:?}");
        let lift = &j["checks"][4];
        let gap = lift["flown"]["value"].as_f64().unwrap() - lift["target"]["value"].as_f64().unwrap();
        assert_eq!(lift["gap"].as_f64(), Some(gap));
        assert!(j["checks"][0]["gap"].is_null(), "a runway's name has no gap");
        assert_eq!(j["grade"], "marginal");
        assert!(j["lesson"].is_null(), "the existing missions are no course lesson");
        assert_eq!(j["strings"]["he"]["lesson_marginal"], "גבולי");
        assert_eq!(j["strings"]["en"]["grade_below"], "Below average");
        assert_eq!(j["checks"][0]["label"]["en"], "Take off from runway 25R");
        assert_eq!(j["checks"][2]["target"]["tol"], 10.0);
        assert_eq!(j["checks"][3]["target"]["max"], true);
        assert_eq!(j["checks"][5]["target"]["value"], 4.0);
        let next = j["next"]["en"].as_str().unwrap();
        assert!(next.starts_with("Lift-off was ") && next.contains("above the reference speed"), "{next}");
        assert!(j["next"]["he"].as_str().unwrap().contains("מעל המהירות המומלצת"));
    }

    #[test]
    fn the_track_has_the_phases_and_the_marks() {
        let f = parse_flight(&sample_takeoff()).unwrap();
        let m = mission("ramon_takeoff");
        let rw = runway(airbase_of(&m, &airbases()).unwrap(), "25R").unwrap();
        let tr = track(&f, Some(&rw));
        let order: Vec<&str> = tr.runs.iter().map(|r| PHASES[r.0]).collect();
        assert_eq!(order, ["startup", "taxi", "hold", "taxi", "hold", "roll", "airborne"]);
        assert_eq!(tr.runs[0].1, 0.0);
        let marks: Vec<&str> = tr.marks.iter().map(|m| m.id).collect();
        assert_eq!(marks, ["rotation", "liftoff", "gear_up", "peak_g"]);
        assert!((tr.marks[3].value - 1.8).abs() < 0.01, "{:?}", tr.marks[3]);
        let l = tr.lift.unwrap();
        assert!(!tr.samples[l].on_ground && tr.samples[l - 1].on_ground);
        let j = tr.to_json();
        assert_eq!(j["at"].as_array().unwrap().len(), 2 * j["t"].as_array().unwrap().len());
        assert_eq!(j["strings"]["he"]["ph_roll"], "ריצה");
        assert_eq!(j["pins"][1]["id"], "liftoff");
        // Without the runway, the roll starts at the last moment below the roll's speed.
        let bare = track(&f, None);
        assert_eq!(bare.runs.iter().map(|r| PHASES[r.0]).next_back(), Some("airborne"));
    }

    /// A lesson that forgives takes a switch that did nothing and has LESSON_MOVED_M to stop a roll without
    /// clearance; a hot start fails it, and a check ride fails on each.
    #[test]
    fn a_lesson_forgives_a_refused_switch_and_a_short_roll() {
        let data = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data");
        let open = |m: &str| Watch::open(&data.join(format!("missions/{m}.json")), &data.join("airbases")).unwrap();
        for jet in ["f16d", "f16i", "f35i", "f15i", "f15c"] {
            let (lesson, ride) = (format!("{jet}_ground_taxi"), format!("{jet}_ground_check"));
            let (mut w, mut c) = (open(&lesson), open(&ride));
            assert!(w.rules.forgives && !c.rules.forgives, "{jet}");
            let path = w.base.runways[0].clone();
            let p = [path.ends[0][0] + 200.0 * path.dir(0)[0], path.ends[0][1] + 200.0 * path.dir(0)[1]];
            // Across the runway's heading, so no line-up rule plays: the pavement under the jet is all that matters.
            let heading = path.heading(0) + 90.0;
            let start = Cleared { start: true, ..Cleared::default() };
            let at = |m: f64| Now {
                on_ground: true,
                x: p[0] + m * path.dir(0)[0],
                y: p[1] + m * path.dir(0)[1],
                heading,
                rpm: 60.0,
                cleared: start,
                ..Default::default()
            };
            assert_eq!((w.check(&at(0.0)), c.check(&at(0.0))), (None, None));
            for f in REFUSED {
                let fault = Some(f);
                assert_eq!(w.check(&Now { fault, ..at(0.0) }), None, "{jet} {f:?}");
                assert_eq!(c.check(&Now { fault, ..at(0.0) }), fault, "{ride} {f:?}");
            }
            let hot = Now { fault: Some(Why::HotStart), ..at(0.0) };
            assert_eq!(w.check(&hot), Some(Why::HotStart));
            assert_eq!(w.check(&at(55.0)), None, "{jet}: room to stop");
            assert_eq!(c.check(&at(25.0)), Some(Why::NoTaxiClearance));
            assert_eq!(w.check(&at(61.0)), Some(Why::NoTaxiClearance));
            // Off the pavement: for want of the clearance until it is given, then for the pavement.
            let sand = Now { x: p[0] + 1.0e5, ..at(0.0) };
            assert_eq!((w.check(&sand), c.check(&sand)), (Some(Why::NoTaxiClearance), Some(Why::OffPavement)));
            let cleared = Cleared { taxi: true, ..start };
            assert_eq!(w.check(&Now { cleared, ..sand }), Some(Why::OffPavement));
            // The fail waits for its warning: queued or spoken, then WARNED_S; put right by then, it fails nothing.
            let (roll, turn) = (at(61.0), Now { cleared: Cleared::default(), ..at(0.0) });
            for (t, waits) in [(-1.0, true), (WARNED_S - 0.1, true), (WARNED_S, false)] {
                let warned = [Some(t); WARNINGS.len()];
                for (s, why) in
                    [(&roll, Why::NoTaxiClearance), (&sand, Why::NoTaxiClearance), (&turn, Why::NoStartClearance)]
                {
                    assert_eq!(w.check(&Now { warned, ..*s }), (!waits).then_some(why), "{jet} {t}");
                }
                assert_eq!(w.check(&Now { warned, cleared, ..roll }), None);
                assert_eq!(c.check(&Now { warned, ..roll }), Some(Why::NoTaxiClearance), "{ride} waits for nothing");
                assert_eq!(
                    w.check(&Now { warned, crashed: true, ..roll }),
                    Some(Why::Crash),
                    "a crash waits for nothing"
                );
            }
        }
    }

    /// Only lessons 1.2 to 1.4 forgive (course.json `forgives`); every other lesson fails at once, warned or not: on a
    /// refused switch, TAXI_MOVED_M from the spot, the engine turning, and off the pavement for the pavement.
    #[test]
    fn the_other_lessons_forgive_nothing() {
        let data = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data");
        let mut forgiving = vec![];
        let mut judged = 0;
        for (p, phase) in course::course().phases.iter().enumerate() {
            for (l, lesson) in phase.lessons.iter().enumerate() {
                let key = course::course().key(p, l);
                if lesson.forgives {
                    forgiving.push(key);
                    continue;
                }
                for m in lesson.missions.values().filter_map(Value::as_str) {
                    let mut w = Watch::open(&data.join(format!("missions/{m}.json")), &data.join("airbases")).unwrap();
                    assert!(!w.rules.forgives, "{m}");
                    let r = w.base.runways[0].clone();
                    let at = |d: f64| Now {
                        on_ground: true,
                        x: r.ends[0][0] + (200.0 + d) * r.dir(0)[0],
                        y: r.ends[0][1] + (200.0 + d) * r.dir(0)[1],
                        heading: r.heading(0) + 90.0,
                        cleared: Cleared { start: true, ..Cleared::default() },
                        warned: [Some(-1.0); WARNINGS.len()],
                        ..Default::default()
                    };
                    assert_eq!(w.check(&at(0.0)), None, "{m}");
                    for f in REFUSED {
                        assert_eq!(w.check(&Now { fault: Some(f), ..at(0.0) }), Some(f), "{m}");
                    }
                    let sand = Now { x: 0.0, y: 0.0, ..at(0.0) };
                    assert_eq!(w.check(&sand), Some(Why::OffPavement), "{m}");
                    if w.rules.clearances.contains(&"startup") {
                        let turn = Now { rpm: ENGINE_TURNING_RPM, cleared: Cleared::default(), ..at(0.0) };
                        assert_eq!(w.check(&turn), Some(Why::NoStartClearance), "{m}");
                    }
                    if w.rules.clearances.contains(&"taxi") {
                        assert_eq!(w.check(&at(TAXI_MOVED_M + 1.0)), Some(Why::NoTaxiClearance), "{m}");
                        judged += 1;
                    }
                }
            }
        }
        assert_eq!(forgiving, ["ground.engine", "ground.taxi", "ground.night"]);
        assert!(judged > 0);
    }

    /// The recording of a lesson scores as its live check: a refused switch is no fail reason.
    #[test]
    fn a_lessons_score_forgives_a_refused_switch() {
        let press = |f: &str| json!({"t": 5.0, "event": "checklist", "step": "avionics", "fault": f});
        let text = |f: &str| with(&takeoff(CLEAN).0, &[press(f)]);
        let d = scored(&text("avionics_early"), "f16i_ground_taxi");
        assert!(!d.reasons.contains(&Why::AvionicsEarly) && d.faults.iter().all(|f| f.id != Why::AvionicsEarly));
        assert_eq!(scored(&text("hot_start"), "f16i_ground_taxi").reasons[0], "hot_start");
        assert_eq!(scored(&text("avionics_early"), "f16i_ground_check").reasons[0], "avionics_early");
    }

    #[test]
    fn next_time_names_the_step_never_reached() {
        let d = |reason: &'static str| Debrief {
            mission: "m".into(),
            kind: "takeoff",
            pass: false,
            reasons: vec![Why::of(reason).unwrap()],
            combat: json!({}),
            ..Default::default()
        };
        assert_eq!(d("no_liftoff").next().map(|n| n.0), Some("next_liftoff"));
        assert_eq!(d("no_start").next().map(|n| n.0), Some("next_start"));
        assert_eq!(d("no_start_clearance").next().map(|n| n.0), Some("next_start_clearance"));
        assert_eq!(d("no_taxi_clearance").next().map(|n| n.0), Some("next_taxi_clearance"));
        assert_eq!(d("no_runway_clearance").next().map(|n| n.0), Some("next_clearance"));
        assert_eq!(d("hot_start").next().map(|n| n.0), Some("next_hot_start"));
    }

    /// A lesson's item below average carries the course's comment, tip and place; one above average its comment only.
    #[test]
    fn a_graded_item_below_average_has_its_comment_and_place() {
        let c = course::course();
        let g = |id: &str, flown: f64, at: Option<[f64; 2]>| {
            let i = c.item(id).unwrap();
            Graded {
                id: id.into(),
                label: i.label.clone(),
                standard: i.standard.clone(),
                flown: Some(flown),
                at,
                item: i.clone(),
            }
        };
        let d = Debrief {
            mission: "m".into(),
            kind: "lesson",
            pass: true,
            combat: json!({}),
            lesson: Some("ground.taxi".into()),
            graded: vec![g("taxi_speed", 28.0, Some([10.04, 20.0])), g("checklist_items", 100.0, None)],
            ..Default::default()
        };
        let j = d.to_json();
        assert_eq!(j["grade"], "marginal");
        assert_eq!(j["graded"][0]["grade"], "below");
        let taxi = c.item("taxi_speed").unwrap();
        assert_eq!(j["graded"][0]["comment"], taxi.comments.as_ref().unwrap()["below"]);
        assert_eq!(j["graded"][0]["tip"], taxi.tip.clone().unwrap());
        assert_eq!(j["graded"][0]["at"], json!([10.0, 20.0]));
        // The checklist done in full: Above average, its comment and no tip.
        assert_eq!(j["graded"][1]["grade"], "above");
        assert_eq!(j["graded"][1]["comment"], c.item("checklist_items").unwrap().comments.as_ref().unwrap()["above"]);
        assert!(j["graded"][1]["tip"].is_null() && j["graded"][1]["at"].is_null());
        assert_eq!(j["strings"]["he"]["grade_below"], "מתחת לממוצע");
    }

    #[test]
    fn the_liftoff_mass_is_its_events() {
        let at = |t: f64, on_ground: bool| Sample { t, on_ground, ..Default::default() };
        let mut f = Flight { samples: vec![at(0.0, true), at(1.0, true), at(2.0, false)], ..Default::default() };
        assert_eq!(liftoff_mass(&f, 2), None, "an older recording");
        f.events.push(json!({"t": 2.0, "event": "lift-off", "mass_kg": 14333.0}));
        assert_eq!(liftoff_mass(&f, 2), Some(14333.0));
    }

    #[test]
    fn a_long_flight_is_thinned_keeping_the_liftoff() {
        let mut f = parse_flight(&sample_takeoff()).unwrap();
        let mut more = f.samples.clone();
        for k in 1..8 {
            let dt = (k as f64) * 10_000.0;
            more.extend(f.samples.iter().filter(|x| !x.on_ground).map(|x| Sample { t: x.t + dt, ..x.clone() }));
        }
        f.samples = more;
        let tr = track(&f, None);
        assert!(tr.samples.len() <= TRACK_POINTS + 2, "{}", tr.samples.len());
        assert!(tr.lift.is_some_and(|l| !tr.samples[l].on_ground));
    }

    /// The players' flights folders (user://flights) of both games' Godot projects, "Modern IAF" and "iaf-reborn",
    /// on Linux, macOS and Windows, after `IAF_FLIGHTS`.
    fn flights_dirs() -> Vec<String> {
        let home = std::env::var("HOME").unwrap_or_default();
        let appdata = std::env::var("APPDATA").unwrap_or_default();
        let mut dirs = vec![std::env::var("IAF_FLIGHTS").unwrap_or_default()];
        for project in ["Modern IAF", "iaf-reborn"] {
            dirs.push(format!("{home}/.local/share/godot/app_userdata/{project}/flights"));
            dirs.push(format!("{home}/Library/Application Support/Godot/app_userdata/{project}/flights"));
            dirs.push(format!("{appdata}/Godot/app_userdata/{project}/flights"));
        }
        dirs
    }

    #[test]
    fn the_flights_folders_are_both_games() {
        let dirs = flights_dirs();
        assert!(dirs.iter().any(|d| d.ends_with("app_userdata/Modern IAF/flights")));
        assert!(dirs.iter().any(|d| d.ends_with("app_userdata/iaf-reborn/flights")));
    }

    /// The newest recording in the players' flights folders (`flights_dirs`, docs/blackbox.schema.json) scores
    /// against Ramon's take-off without an error; skipped when the folders hold none.
    #[test]
    fn a_real_recorded_flight_scores() {
        let newest = flights_dirs()
            .iter()
            .filter(|d| !d.is_empty())
            .flat_map(|d| std::fs::read_dir(d).into_iter().flatten().flatten().map(|e| e.path()))
            .filter(|p| p.file_name().is_some_and(|n| n.to_string_lossy().starts_with("flight-")))
            .max_by_key(|p| p.file_name().map(|n| n.to_os_string())); // flight-<date>_<time>: the newest, any folder
        let Some(path) = newest else {
            println!("skipped: no recorded flight in the flights folder (set IAF_FLIGHTS to one)");
            return;
        };
        println!("{}", path.display());
        let text = std::fs::read_to_string(&path).unwrap();
        let d = scored(&text, "ramon_takeoff");
        assert!(!d.items.is_empty());
    }

    #[test]
    fn run_is_scored_once_ready_and_recorded() {
        let mut r = Run::default();
        assert!(!r.tick(0.0, false));
        assert_eq!(r.phase, Phase::Flying);
        assert!(!r.tick(1.0, true), "ready: waits for the recorder's sample");
        assert_eq!(r.phase, Phase::Ready { at: 1.0 });
        assert!(!r.tick(1.2, true));
        assert!(r.tick(1.25, true), "scored RECORDED_S after it became ready");
        assert!(!r.tick(4.0, true), "the next score SCORE_EVERY later");
        assert!(!r.tick(4.25, false), "not ready again: back to flying");
        assert_eq!(r.phase, Phase::Flying);
        assert!(!r.tick(5.0, true));
        assert!(r.tick(5.25, true));
        r.scored();
        r.finish(true, f64::INFINITY);
        assert!(r.finished() && r.end_at().is_infinite());
        assert!(!r.tick(100.0, true), "a pass flies on, not scored again");
        r.fail("crash");
        assert_eq!(r.phase, Phase::Passed, "a pass stays");
    }

    #[test]
    fn a_fail_ends_the_run_and_holds_on_sim_time() {
        let mut r = Run::default();
        r.fail("");
        assert_eq!(r.why(), "");
        r.fail("off_pavement");
        assert_eq!(r.why(), "off_pavement");
        r.fail("crash");
        assert_eq!(r.why(), "off_pavement", "the first reason stays");
        assert!(!r.tick(10.0, true), "a failing run is not scored as a flying one");
        assert!(r.due(10.0, false));
        assert!(!r.due(12.0, false));
        assert!(r.due(13.0, false));
        r.finish(false, 20.0);
        assert_eq!(r.end_at(), 20.0);
        r.ended();
        assert!(r.end_at().is_infinite() && r.finished());
        // The player ending the flight scores it whenever.
        let mut r = Run::default();
        assert!(r.due(0.0, true));
        assert!(r.due(0.0, true));
    }

    #[test]
    fn a_run_that_cannot_be_scored_gives_up_after_score_tries() {
        let mut r = Run::default();
        r.fail("off_pavement");
        for i in 1..SCORE_TRIES {
            assert!(!r.score_failed(), "try {i}");
        }
        assert!(r.score_failed(), "the third failure in a row ends it (no_score)");
        assert_eq!(r.fails(), SCORE_TRIES);
        // A score in between starts the count again.
        let mut r = Run::default();
        assert!(!r.score_failed() && !r.score_failed());
        r.scored();
        assert!(!r.score_failed() && !r.score_failed());
        assert!(r.score_failed());
        // A finished run does not end twice.
        r.finish(true, f64::INFINITY);
        assert!(!r.score_failed());
    }

    /// Phase 6's items (training.md §16.9): the AWACS check-in first, the vectors flown, the tanker's join-up to
    /// contact, the unplanned disconnects and the fuel taken, from the recording's `radio` and `tanker` events.
    #[test]
    fn the_controller_and_tanker_items_read_the_events() {
        let air = |t: f64, heading: f64| Sample { t, heading, engine: true, fuel_kg: 2000.0, ..Default::default() };
        let mut f = Flight {
            samples: (0..300).map(|t| air(t as f64, if t < 100 { 90.0 } else { 44.0 })).collect(),
            ..Default::default()
        };
        let radio =
            |t: f64, call: &str, answer: &str| json!({"t": t, "event": "radio", "call": call, "answer": answer});
        f.events = vec![
            radio(10.0, "awacs:checkin", "Kidon 1, radar contact."),
            radio(20.0, "awacs:picture", "Kidon 1, single group."),
            radio(60.0, "awacs:vector_target", "Kidon 1, vector 040, 25 miles, target."),
        ];
        assert_eq!(awacs_checkin(&f), 1.0);
        // The vector from 30 s after it to 90 s: 90° to 99 s (50° off), then 44° (4° off).
        let e = vector_heading_error(&f).unwrap();
        assert!((e - (10.0 * 50.0 + 51.0 * 4.0) / 61.0).abs() < 1e-9, "{e}");
        assert_eq!(vector_of("כידון 1, כיוון 360, 100 מייל, מטרה."), Some(360.0));
        f.events.insert(0, radio(5.0, "awacs:picture", ""));
        assert_eq!(awacs_checkin(&f), 0.0, "a request before the check-in");
        // The tanker: joined at 200 s, contact at 290 s; a breakaway (with its disconnect), a disconnect off the
        // envelope, then full.
        assert_eq!((tanker_contact_time(&f), tanker_disconnects(&f), fuel_taken(&f)), (None, None, None));
        let tk = |t: f64, call: &str, more: Value| {
            let mut e = json!({"t": t, "event": "tanker", "call": call});
            e.as_object_mut().unwrap().extend(more.as_object().unwrap().clone());
            e
        };
        f.events.extend([
            tk(200.0, "joined", json!({})),
            tk(290.0, "contact", json!({"room_kg": 1500.0})),
            tk(300.0, "disconnect", json!({"why": "full", "kg": 200.0})),
            tk(300.0, "breakaway", json!({})),
            tk(330.0, "contact", json!({"room_kg": 1400.0})),
            tk(
                340.0,
                "disconnect",
                json!({"why": "limits: elevation 41.0° azimuth 0.0° extension 3.00 m", "kg": 500.0}),
            ),
            tk(360.0, "disconnect", json!({"why": "full", "kg": 1540.0})),
            tk(360.0, "complete", json!({"kg": 1540.0})),
        ]);
        assert_eq!(tanker_contact_time(&f), Some(90.0));
        assert_eq!(tanker_disconnects(&f), Some(2.0));
        assert_eq!(fuel_taken(&f), Some(100.0), "the tanks filled, the burn's room too");
        let early: Vec<Value> = f.events.iter().filter(|e| e["t"].as_f64() < Some(345.0)).cloned().collect();
        f.events = early;
        assert!((fuel_taken(&f).unwrap() - 100.0 * 500.0 / 1500.0).abs() < 1e-9);
        let rec =
            Flight { samples: vec![air(0.0, 0.0), air(400.0, 0.0)], events: f.events.clone(), ..Default::default() };
        assert!(
            holds(&rec, 1, "tanker:contact", 1)
                && !holds(&rec, 0, "tanker:joined", 1)
                && !holds(&rec, 1, "tanker:complete", 1)
        );
    }
}
