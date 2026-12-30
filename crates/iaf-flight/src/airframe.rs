//! Ours: the aircraft definitions of the modern jets (docs/adding-a-plane.md "Modern planes"). Each is one
//! `shared/extra/planes/<id>/airframe.json`, built into the crate. A definition may name a `base`: it is then a JSON
//! Merge Patch (RFC 7386) on that base, holding only what differs (an object merges key by key, `null` removes a key,
//! any other value replaces). The 1998 type codes reach a definition through [`id_for`]; a 1998 jet without one keeps
//! its type-code tables. The resolved definition is read into [`Airframe`], which rejects an unknown field or a wrong
//! type: a new field means adding it there.

use std::collections::BTreeMap;
use std::sync::LazyLock;

use serde::{Deserialize, Serialize};
use serde_json::Value;

/// [`Airframe::chart_light`]: the lamp and the point it aims at.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct ChartLight {
    pub at: [f32; 3],
    pub aim: [f32; 3],
}

/// [`Airframe::exterior_lights`]: the green formation lights, the red anti-collision lights and the tail floods' [lamp,
/// aim] pairs.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct ExteriorLights {
    /// Strips on the skin: [x (its side), y, z, length, height, its aft end's rise over its fore end], m.
    pub formation: Vec<[f32; 6]>,
    #[serde(default)]
    pub anti_collision: Vec<[f32; 3]>,
    #[serde(default)]
    pub tail_flood: Vec<[[f32; 3]; 2]>,
}

/// A resolved aircraft definition (docs/adding-a-plane.md "Modern planes": what each field decides and who reads it).
/// Every field is optional: a reader without it falls back to the 1998 type-code table.
#[derive(Clone, Debug, Default, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Airframe {
    /// The definition this one patches (in the file only: none once resolved).
    pub base: Option<String>,
    pub name: Option<String>,
    pub doc: Option<String>,
    pub label: Option<String>,
    pub info_tag: Option<String>,
    pub jet_list: Option<JetList>,
    pub flyable: Option<bool>,
    pub cockpit: Option<String>,
    pub hud: Option<String>,
    pub fm: Option<String>,
    pub original_model: Option<String>,
    pub model: Option<String>,
    pub voice: Option<Voice>,
    pub radar: Option<Radar>,
    pub gun_rounds: Option<u32>,
    /// The jet's own gun where the record it fires stands in for it (`real_weapons.gd` `jet_gun`, Weapon data Real).
    pub gun: Option<Gun>,
    pub flir: Option<bool>,
    pub weapons: Option<Weapons>,
    pub hud_3d: Option<String>,
    /// Modern IAF's combiner tint on the 3D cockpit's HUD glass, a fraction of its full tint (cockpit3d.gd
    /// `SIM_TINT` when absent; docs/real-hud.md "Modern IAF's HUD light").
    pub hud_tint: Option<f32>,
    /// Modern IAF's Loadout screen: the energy of the light on the jet seen from beneath (`turntable.gd`
    /// `below_light`; the turntable's sun, 1.6, when absent). A pale belly at the full sun reads near white.
    pub below_light: Option<f32>,
    /// The 3D cockpit's model (Extras "Cockpit": 3D; docs/cockpit.md "3D cockpit").
    pub cockpit_3d: Option<String>,
    pub mfd: Option<String>,
    /// The fly-by-wire flight controls: the roll-rate command and the deep stall in place of the spin (aircraft.rs).
    pub fly_by_wire: Option<bool>,
    /// Modern IAF's canopy: its full opening in degrees about its hinge (`aircraft_model.gd` `canopy_up`; 30 without).
    pub canopy_deg: Option<f32>,
    /// Modern IAF: the sub of the canopy's door sounds (`SFX_DOOR_CLOSE` / `SFX_DOOR_OPEN`, sim_flight.gd `_canopy_sub`;
    /// "None" without; "F15" the F-15I's hydraulic canopy).
    pub canopy_sound: Option<String>,
    /// Modern IAF: the station letters whose radar missile an ejector pushes off before its motor lights
    /// (player_weapons.gd `launch_sound`); the others leave a rail.
    pub ejector_stations: Option<String>,
    /// Modern IAF: the sub of the engine loops' rows (`SFX_START_ENGINE`, `SFX_DRY_THRUST`, `SFX_AFTERBURNER_THRUST`;
    /// flight_sounds.gd `_engine_table`), the F-16's without.
    pub engine_sound: Option<String>,
    /// Modern IAF: MASTER CAUTION pushed puts the HYD light out too (the F-15C's, TO 1F-15A-1 p. 1-22; the F-15E's stays
    /// on, TO 1F-15E-1 p. 1-20).
    pub hyd_light_resets: Option<bool>,
    /// A drag chute (`false`: none, so the flight never asks the flight model for one; terrain_view.gd).
    pub drag_chute: Option<bool>,
    /// Flight data Real: the gear's airspeed limit; above it with the gear down the gear is damaged
    /// (`player_damage.gd` `gear_overspeed`; without it the 1998 450 kt true airspeed).
    pub gear_limit: Option<GearLimit>,
    /// The 6-DoF's speed, gear and rolling g limits by the load aboard (`sixdof::limits::Carriage`, the F-15s').
    pub carriage: Option<crate::sixdof::limits::Carriage>,
    /// The 6-DoF's tail strike: where the tail meets the runway (`sixdof::SixDof::check_ground`); a jet without one
    /// strikes only by the touchdown's pitch limit.
    pub tail_strike: Option<TailStrike>,
    /// The 6-DoF's oxygen, cabin pressure, cockpit temperature and fog (`sixdof::ecs::Ecs`); a jet without it has none.
    pub ecs: Option<EcsSpec>,
    /// The 6-DoF's handling at high angle of attack where it is not the shared control system's
    /// (`sixdof::high_alpha`, the F-15s'); a jet without it keeps the limiter.
    pub high_alpha: Option<crate::sixdof::high_alpha::HighAlpha>,
    /// The 6-DoF's emergencies of the engines, the bleed air, the pumps, the gear and the flaps
    /// (`sixdof::emergencies`, the F-15s'); a jet without it has none.
    pub emergencies: Option<crate::sixdof::emergencies::Spec>,
    /// The 6-DoF's compressor stalls (`sixdof::emergencies::Stall`) and its brakes' heat (`sixdof::limits::BrakeHeat`);
    /// a jet without them has none.
    pub engine_stall: Option<crate::sixdof::emergencies::Stall>,
    pub brake_heat: Option<crate::sixdof::limits::BrakeHeat>,
    /// The 6-DoF's c.g., m behind the model's origin: the flight draws the model this far ahead of the flight model's
    /// position, so the drawn main wheels stand where the 6-DoF's touch (terrain_view.gd `_fit_model_to_flight`,
    /// docs/aircraft-models.md §1.1); none: the model at the flight model's position.
    pub cg_aft_m: Option<f32>,
    /// The engine's spool times in seconds, `[idle_mil, mil_idle, ab_light, ab_fill]` (spool.rs `Spool`).
    pub engine_spool: Option<[f32; 4]>,
    /// The engines' count: 2 is a twin for the damage model's engine systems (ai_flights.gd `_twin`); a jet without
    /// it takes the 1998 type-code table (`PlayerAircraft.TWIN`).
    pub engines: Option<u8>,
    /// Physics "Flight model" on 6-DoF flies this jet on Modern IAF's 6-DoF (`data_set::sixdof`, docs/deviations.md
    /// §2); a jet without it keeps the original model.
    pub sixdof: Option<bool>,
    /// The night-vision goggles' tube whatever the year (terrain_view.gd `TUBES`), its cockpit lit for them.
    pub goggles: Option<String>,
    /// Modern IAF's F-16 EW and identification sets beyond every modern F-16's (`shared/weapons/ews.gd`).
    pub ews: Option<Ews>,
    /// The radar cross-section an enemy radar sees (`iaf_ai::site`); a jet without one takes `site::FIGHTER`.
    pub rcs: Option<Rcs>,
    /// Modern IAF's self-protection jammer: its burn-through on the enemy's radars (`iaf_avionics::ecm`, docs/ai.md
    /// §15.6); a jet without one jams no radar.
    pub jammer: Option<Jammer>,
    /// The air refuelling receptacle, (forward, right, up) m from the model's centre: a jet with one refuels from a
    /// tanker's boom (shared/ai/tanker.gd, modern-iaf/docs/research/air-refuelling.md §8.2).
    pub receptacle: Option<[f32; 3]>,
    /// How the receptacle's door opens, as drawn on the model (shared/aircraft/ar_door.gd): `slipway` (the F-16's: its
    /// aft end down into the fuselage) or `up` (the F-35's: up about its aft edge); none: `slipway`.
    pub receptacle_door: Option<String>,
    /// Slipway lights and a receptacle floodlight, on with the door open (ar_door.gd): the F-15s.
    pub receptacle_lights: Option<bool>,
    /// The cursor keys move the designated ground point with the TSD commanded, or the HUD in an A/G mode
    /// (player_weapons.gd `eo_pan`).
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub cursor_designates: bool,
    /// The chart light's place and aim in the cockpit model's frame (cockpit3d.gd `_cabin_lamps`).
    pub chart_light: Option<ChartLight>,
    /// The jet's own exterior lights (aircraft_model.gd `_spot_lights`), points on its model.
    pub exterior_lights: Option<ExteriorLights>,
    pub guide: Option<String>,
    /// A weapon systems officer in the back seat speaks the radar, threat and bomb-timing calls on the intercom
    /// (modern-iaf/flight/wso.gd, `iaf_tools::calls::Wso`; modern-iaf/docs/research/f15i.md §3.3).
    pub wso: Option<bool>,
    /// Modern IAF's dual ejection: the front seat fires this long after the rear (s; crew_ejections.gd); a jet without it throws its seats together.
    pub front_seat_delay: Option<f32>,
    /// Modern IAF's ejection: the jet's seat (`iaf_ai::eject::seat`): `aces2_f15`, `k36`, `k36_glass`, `us16e`; none:
    /// the ACES II as the F-16D has it.
    pub seat: Option<String>,
    /// Modern IAF's ejection: the seat's canopy, a node of shared/extra/models/parachute (terrain_view.gd `_own_seat`):
    /// `igq6000` (the F-35's US16E); none: `c9` (the ACES II's).
    pub parachute: Option<String>,
    /// The jet's radios heard by channel (`"f15e"`: the F-15E's two UHF radios with guard, the KY-58 and Have Quick;
    /// `iaf_avionics::comms`, radio.gd `radios`, docs/f15i.md §4.5); a jet without it hears every radio call.
    pub radios: Option<String>,
    /// The A/G delivery modes of a jet other than the F-16s (`"f15e"`: CDIP, AUTO, DIRECT and MANUAL with the HUD
    /// reticle setting; `iaf_avionics::delivery`, player_weapons.gd, docs/f15i.md §4.5).
    pub delivery: Option<String>,
    /// The training course's reference figures, which a lesson's graded items are measured against
    /// (`iaf_tools::training`, modern-iaf/docs/training.md §16.6).
    pub course: Option<CourseFigures>,
    /// Each value's source, by field (`"radar.km"`); read by no code.
    pub notes: Option<BTreeMap<String, String>>,
}

/// `jet_list`: the Jet list button, row and description.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct JetList {
    pub title: String,
    pub title_he: Option<String>,
    pub row_he: Option<String>,
    pub desc: String,
}

/// `voice`: the voice warnings and the Real HUD's calls.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Voice {
    pub betty: Option<bool>,
    pub real: Option<String>,
    /// Extras "Real Betty": the real jet's voice set ("vms", "f15", "tones"; `iaf_avionics::betty::real_call`).
    pub real_betty: Option<String>,
}

/// `radar`: the radar table row, the Real range (km), the AI's sensor range (NM); `fcr` the real F-16 fire-control
/// radar's controls (`iaf_avionics::radar::Fcr`, docs/radar.md §9); `auto` a radar with no switch, run by the mission
/// systems (the F-35I): the power rules of docs/radar.md §9.1 in both games.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Radar {
    pub row: Option<u32>,
    pub km: Option<f64>,
    pub ai_nm: Option<f64>,
    pub fcr: Option<Fcr>,
    pub auto: Option<bool>,
}

/// `ews`: the AIFF interrogator and the missile approach warning (modern-iaf/docs/ews.md); `combat_id` the F-35I's
/// fused identity on every track with its data link on from the start (`iaf_avionics::aiff::combat_id`).
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Ews {
    pub aiff: Option<bool>,
    pub maw: Option<bool>,
    pub combat_id: Option<bool>,
}

/// `radar.fcr`: the bugged targets its situation-awareness mode tracks while searching.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Fcr {
    pub sam_tracks: u32,
}

/// `gear_limit`: calibrated airspeed (kt) and Mach, whichever is reached first.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct GearLimit {
    pub kcas: f64,
    pub mach: Option<f64>,
}

/// `tail_strike`: the airframe's lowest aft point, `aft_m` behind the main wheels, on the line that rises `deg` from
/// their bottoms with the struts extended: the pitch at which it meets level ground.
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct TailStrike {
    pub deg: f64,
    pub aft_m: f64,
}

/// `ecs`: a jet's environmental control system and oxygen (`sixdof::ecs`).
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct EcsSpec {
    /// The switches the jet has, of `sixdof::ecs::Ecs::set`'s names.
    pub switches: Vec<String>,
    /// The canopy jettison handle works only with the canopy closed and locked.
    #[serde(default)]
    pub jett_locked: bool,
    pub oxygen: Oxygen,
    /// The air source's positions in the switch's order, and the one a flight starts at.
    pub air_source: Vec<AirSource>,
    pub air_start: u8,
    /// The cockpit temperature at the knob's cold and hot ends, °C.
    pub temp_c: [f64; 2],
    /// The air's temperature with the temperature switch at OFF, °C; none: no air to the cockpit.
    pub temp_off_c: Option<f64>,
    /// The fog's pane before the pilot in the 3D cockpit model's frame (cockpit3d.gd `_fog`): its centre and its width
    /// and height, m.
    pub fog_at: [f32; 3],
    pub fog_size: [f32; 2],
}

/// [`EcsSpec::oxygen`].
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields, rename_all = "snake_case")]
pub enum Oxygen {
    /// Liquid oxygen: the converter's litres, OXY LOW's level, the crew breathing it, and the hours 5 l last one of them
    /// by cabin altitude (every 5,000 ft from 0 to 35,000): at NORMAL, at 100 %, under pressure.
    Lox { full_l: f64, low_l: f64, crew: f64, hours: Box<[[f64; 3]; 8]> },
    /// An on-board generator with a backup supply that takes over when it stops.
    Generator,
}

/// One position of [`EcsSpec::air_source`]: its placard, the engines whose bleed air it takes [left, right] (both: a
/// single engine's), whether it pressurises the cabin, and whether it vents it: smoke in the cockpit goes out.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct AirSource {
    pub name: String,
    pub engines: [bool; 2],
    pub pressure: bool,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub vent: bool,
}

/// `course`: the jet's empty mass (kg) and its take-off speed by gross mass (`[[kg, kt]]`, linear between), the final's
/// angle of attack (deg), the slow flight's speed and the corner speed (kt).
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct CourseFigures {
    pub empty_kg: f64,
    pub takeoff_kt: Vec<[f64; 2]>,
    pub final_aoa_deg: f64,
    pub slow_kt: f64,
    pub corner_kt: f64,
}

/// `jammer`: the burn-through share of a radar's reach against the reference 5 m² (`iaf_avionics::ecm::burn_through`).
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Jammer {
    pub burn_through: f64,
    /// The jammer is the EWWS's (the F-15I's): it works only while the EWWS is enabled and activated.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub ewws: bool,
}

/// `rcs`: the radar cross-section (m²) seen from ahead, from the side and from behind; what the open weapon bays add;
/// what each loaded external station adds (docs/ai.md §15.2).
#[derive(Clone, Copy, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Rcs {
    pub front_m2: f64,
    pub side_m2: f64,
    pub rear_m2: f64,
    #[serde(default)]
    pub bays_open_m2: f64,
    pub store_m2: f64,
}

/// `gun`: rounds a minute (all barrels), muzzle velocity m/s, guns per jet.
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Gun {
    pub rpm: f64,
    pub muzzle: f64,
    pub guns: u32,
}

/// `weapons`: the Arming art, the modern weapons ("always"), their stations: record id -> (count, stations A..I), and
/// the jet's normal release sequence as pylon letters (`stores.rs` `Stores::order`).
#[derive(Clone, Debug, PartialEq, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Weapons {
    pub arm_art: Option<String>,
    pub modern: Option<String>,
    pub loads: Option<BTreeMap<u32, (u32, String)>>,
    pub release_order: Option<String>,
    /// Store needs ([`Weapons::loads`]' records' `needs`) this jet does not have.
    pub waived_needs: Option<Vec<String>>,
    /// One bomb a press (player_weapons.gd): the jet has no PAIRS / SGL control.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub single_release: bool,
}

impl Airframe {
    /// As JSON, without the fields it lacks (what GDScript gets as a Dictionary).
    pub fn to_value(&self) -> Value {
        let mut v = serde_json::to_value(self).expect("an Airframe is JSON");
        strip_nulls(&mut v);
        v
    }
}

fn strip_nulls(v: &mut Value) {
    if let Value::Object(m) = v {
        m.retain(|_, x| !x.is_null());
        m.values_mut().for_each(strip_nulls);
    }
}

/// Every definition: its id (the folder) and the file's text.
const FILES: &[(&str, &str)] = &[
    ("f15", include_str!("../../../shared/extra/planes/f15/airframe.json")),
    ("f15c", include_str!("../../../shared/extra/planes/f15c/airframe.json")),
    ("f15i", include_str!("../../../shared/extra/planes/f15i/airframe.json")),
    ("f16", include_str!("../../../shared/extra/planes/f16/airframe.json")),
    ("f16i", include_str!("../../../shared/extra/planes/f16i/airframe.json")),
    ("f35i", include_str!("../../../shared/extra/planes/f35i/airframe.json")),
    ("mig29a", include_str!("../../../shared/extra/planes/mig29a/airframe.json")),
    ("eitam", include_str!("../../../shared/extra/planes/eitam/airframe.json")),
    ("yak130", include_str!("../../../shared/extra/planes/yak130/airframe.json")),
];

/// The Extras switches that pick a 1998 jet's variant (Settings `f16_variant`, `f15_variant`).
#[derive(Clone, Copy, Debug, Default)]
pub struct Switches<'a> {
    pub f16: &'a str,
    pub f15: &'a str,
}

/// The adapter: the definition a jet of bdb type `type_code` flies as with the Extras switches `s`, None for a 1998
/// jet without one (its tables decide). The F-16 (100): its base `f16` (the Barak), the F-16I `f16i` on Sufa; the F-15
/// (110): its base `f15` (the 1998 Baz), the F-15I `f15i` on Ra'am, Modern IAF's Baz `f15c` on "f15c"; 1000 the
/// F-35I, 1020 Modern IAF's MiG-29A, 1021 its Eitam, 1030 its Yak-130.
pub fn id_for(type_code: i64, s: Switches) -> Option<&'static str> {
    match type_code {
        100 => Some(if s.f16 == "sufa" { "f16i" } else { "f16" }),
        110 => Some(match s.f15 {
            "raam" => "f15i",
            "f15c" => "f15c",
            _ => "f15",
        }),
        1000 => Some("f35i"),
        // Ours: Modern IAF's MiG-29A, an AI jet (the 1998 MiG-29, 180, keeps its tables).
        1020 => Some("mig29a"),
        // Ours: Modern IAF's Eitam (the G550 CAEW), an AI aircraft.
        1021 => Some("eitam"),
        // Ours: Modern IAF's Yak-130, Iran's, an AI jet.
        1030 => Some("yak130"),
        _ => None,
    }
}

/// The resolved definition `id` (its base merged in), None for an unknown id.
pub fn get(id: &str) -> Option<&'static Airframe> {
    RESOLVED.get(id)
}

/// The definition of a jet the flight model flies by type code alone: the switches off (the F-16 and F-15 their 1998
/// bases, which hold no flight-model field; the F-35I its own).
pub fn of_fm_type(type_code: u32) -> Option<&'static Airframe> {
    of_type(type_code as i64, Switches::default())
}

/// Every definition id with its resolved definition.
pub fn all() -> impl Iterator<Item = (&'static str, &'static Airframe)> {
    RESOLVED.iter().map(|(k, v)| (*k, v))
}

/// The resolved definition of a jet (the adapter, then [`get`]).
pub fn of_type(type_code: i64, s: Switches) -> Option<&'static Airframe> {
    get(id_for(type_code, s)?)
}

/// The model drawn in place of the 1998 model file `file` (e.g. "f16_h.gltf"): the `model` of the definition the
/// switches `s` pick for the jet whose `original_model` it is; None to keep the original's.
pub fn model_for(file: &str, s: Switches) -> Option<&'static str> {
    [100, 110, 1000]
        .into_iter()
        .filter_map(|code| of_type(code, s))
        .find(|a| a.original_model.as_deref() == Some(file))?
        .model
        .as_deref()
}

/// Definition `id`'s family: its file's `base`, else the id (the name the cockpit tables key a jet on: the Sufa's and the
/// Barak's "f16").
pub fn family(id: &str) -> String {
    FILES
        .iter()
        .find(|f| f.0 == id)
        .and_then(|f| serde_json::from_str::<Value>(f.1).ok())
        .and_then(|v| v.get("base").and_then(Value::as_str).map(String::from))
        .unwrap_or_else(|| id.to_string())
}

static RESOLVED: LazyLock<BTreeMap<&'static str, Airframe>> = LazyLock::new(|| {
    let raw: BTreeMap<&str, Value> = FILES
        .iter()
        .map(|&(id, text)| (id, serde_json::from_str(text).unwrap_or_else(|e| panic!("{id}/airframe.json: {e}"))))
        .collect();
    raw.keys().map(|&id| (id, parse(id, &resolve(&raw, id, 0)).unwrap_or_else(|e| panic!("{e}")))).collect()
});

/// The resolved definition `v` of `id` as an [`Airframe`]; an unknown field or a wrong type is an error naming the
/// file and the line of the resolved definition that holds it.
fn parse(id: &str, v: &Value) -> Result<Airframe, String> {
    let text = serde_json::to_string_pretty(v).expect("a Value is JSON");
    serde_json::from_str(&text).map_err(|e| {
        let line = text.lines().nth(e.line().saturating_sub(1)).unwrap_or_default().trim();
        format!("shared/extra/planes/{id}/airframe.json (base merged in): {e}: {line}")
    })
}

/// `id` with its bases merged in (at most 8 deep: a loop of bases stops there).
fn resolve(raw: &BTreeMap<&str, Value>, id: &str, depth: usize) -> Value {
    let Some(own) = raw.get(id) else { return Value::Object(Default::default()) };
    let mut out = match own.get("base").and_then(Value::as_str) {
        Some(b) if depth < 8 => resolve(raw, b, depth + 1),
        _ => Value::Object(Default::default()),
    };
    merge(&mut out, own);
    if let Value::Object(m) = &mut out {
        m.remove("base");
    }
    out
}

/// RFC 7386 JSON Merge Patch: `patch` onto `target`.
fn merge(target: &mut Value, patch: &Value) {
    let Value::Object(p) = patch else {
        *target = patch.clone();
        return;
    };
    if !target.is_object() {
        *target = Value::Object(Default::default());
    }
    let Value::Object(t) = target else { return };
    for (k, v) in p {
        if v.is_null() {
            t.remove(k);
        } else {
            merge(t.entry(k.clone()).or_insert(Value::Null), v);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn a_variant_holds_only_what_differs_from_its_base() {
        let raw: BTreeMap<&str, Value> = [
            ("fam", json!({"radar": {"row": 1, "km": 80.0}, "hud": "std", "panels": "a.webp"})),
            ("var", json!({"base": "fam", "radar": {"km": 104.0}, "hud": "wide", "panels": null})),
            ("loop", json!({"base": "loop", "x": 1})),
        ]
        .into_iter()
        .collect();
        assert_eq!(resolve(&raw, "var", 0), json!({"radar": {"row": 1, "km": 104.0}, "hud": "wide"}));
        assert_eq!(resolve(&raw, "fam", 0)["panels"], "a.webp");
        assert_eq!(resolve(&raw, "loop", 0), json!({"x": 1}));
    }

    #[test]
    fn every_file_parses_and_its_base_exists() {
        for &(id, text) in FILES {
            let v: Value = serde_json::from_str(text).unwrap();
            if let Some(b) = v.get("base").and_then(Value::as_str) {
                assert!(get(b).is_some(), "{id}: base {b}");
            }
            assert!(get(id).is_some(), "{id}");
        }
        let auto = |id| get(id).and_then(|a| a.radar.as_ref()).and_then(|r| r.auto);
        assert_eq!((auto("f35i"), auto("f16i")), (Some(true), None), "the F-35I's radar has no switch");
        let f35 = get("f35i").unwrap();
        assert_eq!(f35.radar.as_ref().and_then(|r| r.fcr.as_ref()).map(|f| f.sam_tracks), Some(4));
        assert_eq!(f35.ews.as_ref().and_then(|e| e.combat_id), Some(true), "the F-35I's combat ID");
    }

    /// A misspelt or wrongly typed field fails, naming the file and the field.
    #[test]
    fn a_typo_names_the_file_and_field() {
        let e = parse("x", &json!({"name": "X", "radar": {"row": 1, "kms": 9.0}})).unwrap_err();
        assert!(e.contains("x/airframe.json") && e.contains("kms"), "{e}");
        let e = parse("x", &json!({"radar": {"km": "far"}})).unwrap_err();
        assert!(e.contains("\"km\": \"far\""), "{e}");
        let e = parse("x", &json!({"jet_list": {"title": "X"}})).unwrap_err();
        assert!(e.contains("desc"), "{e}");
        assert!(parse("x", &json!({"weapons": {"loads": {"10x1": [1, "A"]}}})).is_err());
    }

    #[test]
    fn the_adapter() {
        let off = Switches { f16: "barak", f15: "baz" };
        assert_eq!(id_for(1000, off), Some("f35i"));
        assert_eq!(id_for(100, off), Some("f16"));
        assert_eq!(id_for(100, Switches { f16: "sufa", f15: "baz" }), Some("f16i"));
        assert_eq!(id_for(100, Switches { f16: "junk", f15: "" }), Some("f16"));
        assert_eq!(id_for(110, off), Some("f15"));
        assert_eq!(id_for(110, Switches { f16: "barak", f15: "raam" }), Some("f15i"));
        assert_eq!(id_for(110, Switches { f16: "barak", f15: "f15c" }), Some("f15c"));
        // Every other 1998 jet has no definition: its tables decide.
        for code in [120, 130, 140, 150, 160, 170, 180, 190, 200, 210, 220, 230] {
            assert_eq!(id_for(code, off), None, "{code}");
        }
        assert_eq!(of_type(1000, off).and_then(|a| a.radar.as_ref()?.km), Some(148.0));
    }

    /// With every switch off a 1998 jet's definition holds no value its type-code tables decide, so the game reads
    /// exactly the 1998 values; only what the original has no table for (the model file it is, the 3D cockpit and
    /// its HUD) and `drag_chute: false`, as the 1998 F-16 (its model has no `Parach` part, docs/part-animation.md),
    /// `gear_limit` and `carriage`, which only Flight data Real and the 6-DoF read, `rcs`, which only Modern IAF's enemy
    /// radars read (`iaf_ai::site`), `canopy_deg`, which only Modern IAF's cold start reads, and `receptacle`, which
    /// only Modern IAF's tanker reads (shared/ai/tanker.gd: the 1998 game has none), `tail_strike`, `cg_aft_m`, `ecs`,
    /// `high_alpha`, `emergencies`, `engine_stall` and `brake_heat`, which only the 6-DoF reads, `course`, which only
    /// Modern IAF's training course reads (`iaf_tools::training`), `below_light`,
    /// which only Modern IAF's Loadout screen reads, `front_seat_delay`, which only Modern IAF's ejection reads
    /// (crew_ejections.gd; the 1998 game's seats leave together), and `seat` and `parachute`, which only it reads.
    #[test]
    fn switches_off_give_the_1998_values() {
        let off = Switches { f16: "barak", f15: "baz" };
        // Every 1998 type code: those without a definition (None) keep their tables.
        for code in [100, 110, 120, 130, 140, 150, 160, 170, 180, 190, 200, 210, 220, 230] {
            let Some(a) = of_type(code, off).map(Airframe::to_value) else { continue };
            let a = a.as_object().unwrap();
            let keys: Vec<&str> = a.keys().map(String::as_str).collect();
            assert!(
                keys.iter().all(|k| {
                    [
                        "name",
                        "doc",
                        "notes",
                        "original_model",
                        "hud_3d",
                        "cockpit_3d",
                        "drag_chute",
                        "gear_limit",
                        "carriage",
                        "rcs",
                        "canopy_deg",
                        "receptacle",
                        "tail_strike",
                        "cg_aft_m",
                        "ecs",
                        "high_alpha",
                        "emergencies",
                        "engine_stall",
                        "brake_heat",
                        "course",
                        "below_light",
                        "front_seat_delay",
                        "parachute",
                        "seat",
                    ]
                    .contains(k)
                }),
                "{code}: {keys:?}"
            );
        }
        assert_eq!(of_type(100, off).unwrap().hud_3d.as_deref(), Some("HUD_std"));
        // The F-35I flies its definition's engine and flight controls (type 1000 has no 1998 row).
        assert_eq!(crate::spool::of_type("F-35I", 1000).map(|s| s.idle_mil), Some(4.0));
        assert_eq!(crate::spool::engine(1000), None, "the type table holds the 1998 jets only");
        assert_eq!(of_fm_type(1000).and_then(|a| a.fly_by_wire), Some(true));
        let jam = of_fm_type(1000).and_then(|a| a.jammer.map(|j| j.burn_through));
        assert_eq!(jam, Some(0.3), "the Adir jams (docs/f35i.md §7.1)");
    }

    #[test]
    fn a_family_is_the_base() {
        assert_eq!(family("f16i"), "f16");
        assert_eq!(family("f16"), "f16");
        assert_eq!(family("nope"), "nope");
    }

    #[test]
    fn the_sufa_is_the_f16_base_with_its_own_values() {
        let s = of_type(100, Switches { f16: "sufa", f15: "baz" }).unwrap();
        assert_eq!(s.jammer.map(|j| j.burn_through), Some(0.3), "the SPS-3000 in its spine");
        assert_eq!(s.original_model.as_deref(), Some("f16_h.gltf"), "from the base");
        assert_eq!((s.fm.as_deref(), s.hud_3d.as_deref()), (Some("F-16I"), Some("HUD_wide")));
        assert_eq!(s.radar.as_ref().and_then(|r| r.km), Some(104.0));
        assert_eq!(s.weapons.as_ref().and_then(|w| w.loads.as_ref()?.get(&1007).cloned()), Some((4, "CDFG".into())));
        assert!(s.base.is_none());
        let (sufa, barak) = (Switches { f16: "sufa", f15: "baz" }, Switches { f16: "barak", f15: "baz" });
        assert_eq!(model_for("f16_h.gltf", sufa), Some("res://shared/extra/models/f16/f16i.glb"));
        assert_eq!(model_for("f16_h.gltf", barak), None);
        assert_eq!(model_for("f15_h.gltf", sufa), None);
        let raam = Switches { f16: "barak", f15: "raam" };
        assert_eq!(model_for("f15_h.gltf", raam), Some("converted/models/f15/f15i.glb"));
        assert_eq!(model_for("f16_h.gltf", raam), None);
        let r = of_type(110, raam).unwrap();
        assert_eq!((r.original_model.as_deref(), r.fm.as_deref()), (Some("f15_h.gltf"), Some("F-15I")));
        assert_eq!(r.radar.as_ref().map(|r| (r.row, r.km, r.ai_nm)), Some((None, Some(104.0), Some(30.8))));
        assert_eq!(r.gun_rounds, Some(500));
        assert_eq!(r.weapons.as_ref().and_then(|w| w.loads.as_ref()?.get(&1004).cloned()), Some((1, "BCDEFGH".into())));
    }
}
