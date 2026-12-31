//! `IafFlight`: the flight model exposed to GDScript: the original's, or the Modern IAF sim's 6-DoF when the flight
//! data asks for it (`iaf_flight::fm::Fm`).
//!
//! Godot frame: X east, Y up, Z south (−north), metres — the same frame as the terrain.

use godot::prelude::*;
use iaf_flight::airbase::Airbase;
use iaf_flight::autopilot::{self, Autopilot, Host, Leader, Waypoint};
use iaf_flight::fm::Fm;
use iaf_flight::player_ap::{self, PlayerAp, Stick};
use iaf_flight::{Aircraft, Controls, Start, Vec3};

/// A 6-DoF engine's afterburner stage from its power level, 0..2.
fn ab_stage(power: f64) -> i32 {
    if power > 75.0 { 2 } else { i32::from(power > 50.0) }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafFlight {
    aircraft: Option<Fm>,
    /// The AI's autopilot (docs/ai.md), in the FM's frame: world minus `origin`.
    ap: Option<Autopilot>,
    origin: (f64, f64),
    /// `ap_set_ground_field`: the control loops' ground from the Rust height field (terrain_view.gd `scene_ground`),
    /// this height where no node is loaded; None: no ground (0).
    ground_field: Option<f64>,
    /// IAF_AI_CHECK: the old callable, answered beside the field and compared (`ground_check`).
    ground_check: Option<Callable>,
    /// The terrain instances whose height nodes the field's ground reads (`IafHeights.at_scene`).
    ground_holders: PackedInt64Array,
    /// The Better cockpit's engine temperatures (iaf_flight::instruments::EngineTemps).
    temps: iaf_flight::instruments::EngineTemps,
    /// The NOZ POS gauges' nozzle positions (iaf_flight::instruments::NozzleLag).
    nozzle: iaf_flight::instruments::NozzleLag,
    /// The F-16 3D cockpit's turn needle and slip ball (iaf_flight::instruments::TurnSlip).
    turn_slip: iaf_flight::instruments::TurnSlip,
    /// The MiG-29 AoA / g meter's max-g memory (iaf_flight::instruments::g_memory); reset by `start`.
    g_max: f32,
    /// The player's autopilot switch: its mode and the AP lamp (`iaf_flight::player_ap`); kept by `start`.
    pap: player_ap::Switch,
}

/// IAF_AI_CHECK: [compared, mismatches] of the field's ground against the old callable's.
static GROUND_CHECKS: [std::sync::atomic::AtomicU64; 2] = [const { std::sync::atomic::AtomicU64::new(0) }; 2];

fn ground_check(new: f32, old: f32, p: Vector3) {
    use std::sync::atomic::Ordering::Relaxed;
    GROUND_CHECKS[0].fetch_add(1, Relaxed);
    if new.to_bits() != old.to_bits() && GROUND_CHECKS[1].fetch_add(1, Relaxed) < 20 {
        godot_print!("AICHECK MISMATCH ground: {p} field {new} old {old}");
    }
}

/// Logs once per feature that the Modern IAF 6-DoF does not model it (modern-iaf/docs/flight-model.md §9.6).
fn sixdof_lacks(what: &'static str) {
    static SEEN: std::sync::Mutex<Vec<&'static str>> = std::sync::Mutex::new(Vec::new());
    let mut seen = SEEN.lock().unwrap_or_else(|e| e.into_inner());
    if !seen.contains(&what) {
        seen.push(what);
        godot_print!("IafFlight: the 6-DoF does not model {what} yet (modern-iaf/docs/flight-model.md §9.6)");
    }
}

/// Godot scene position → the FM's ENU frame.
pub(crate) fn to_enu(v: Vector3) -> Vec3 {
    Vec3::new(v.x as f64, -v.z as f64, v.y as f64)
}

/// ENU (east, north, up) → Godot (x, y, z) = (east, up, −north).
pub(crate) fn to_godot(v: Vec3) -> Vector3 {
    Vector3::new(v[0] as f32, v[2] as f32, -v[1] as f32)
}

impl IafFlight {
    /// The flight model and the autopilot, for `IafAi` (crates/iaf-godot/src/ai.rs); None before `start` and
    /// `ap_setup`.
    pub(crate) fn parts(&mut self) -> Option<(&mut Fm, &mut Autopilot)> {
        self.aircraft.as_mut().zip(self.ap.as_mut())
    }
}

#[godot_api]
impl IafFlight {
    /// Loads `section` (e.g. "F-16") from `<install>/resource/md` and starts it (`FUN_005a5820`,
    /// docs/flight-model.md §15.6.4) at `position` (Godot frame) with `attitude_deg` (pitch, roll,
    /// heading clockwise from north), and `velocity` (Godot frame, m/s; the horizontal speed is
    /// re-aimed along the heading). `flags` = {airborne, engine_on, real_data}: `airborne`: see
    /// `is_airborne_start`; a ground start has gear down, full flaps, brakes on, throttle 0, RPM 0
    /// and the engine running only if `engine_on`. `real_data` picks the corrected real-world data
    /// set (chosen before the flight); `f16_variant` / `f15_variant` (the Extras switches) pick the aircraft
    /// definition's flight-model type (`data_set::variant`: an F-16 as the F-16I on Sufa, docs/f16i.md), whatever the
    /// data set. `sixdof_data` (Physics "Flight model" on 6-DoF, docs/deviations.md §2): Modern IAF's own data
    /// folder, which a modern jet (`data_set::sixdof`) loads from in place of `install`, so its `Model = 6dof`
    /// sections fly the 6-DoF; "" or a 1998 jet: `install`. `cft` puts on the conformal tanks of a jet that has them as
    /// an option (the F-15C), full. Returns an error string or "" on success.
    #[func]
    fn start(
        &mut self,
        install: GString,
        section: GString,
        position: Vector3,
        attitude_deg: Vector3,
        velocity: Vector3,
        flags: VarDictionary,
    ) -> GString {
        let flag = |k: &str| flags.get(k).is_some_and(|v| v.booleanize());
        let (airborne, engine_on, real_data) = (flag("airborne"), flag("engine_on"), flag("real_data"));
        let set = if real_data { iaf_flight::DataSet::Real } else { iaf_flight::DataSet::Original };
        // The game session's parameter blocks (iaf_flight::data_set::Blocks): this process is one session.
        static BLOCKS: std::sync::Mutex<iaf_flight::data_set::Blocks> =
            std::sync::Mutex::new(iaf_flight::data_set::Blocks::new());
        let mut blocks = BLOCKS.lock().unwrap_or_else(|e| e.into_inner());
        let section = section.to_string();
        let text = |k: &str| flags.get(k).and_then(|v| v.try_to::<GString>().ok()).unwrap_or_default().to_string();
        let (f16, f15) = (text("f16_variant"), text("f15_variant"));
        let switches = iaf_flight::airframe::Switches { f16: &f16, f15: &f15 };
        let name = iaf_flight::data_set::variant(&section, switches);
        let own = text("sixdof_data");
        let dir =
            if !own.is_empty() && iaf_flight::data_set::sixdof(&section, switches) { own } else { install.to_string() };
        match iaf_flight::load_in(std::path::Path::new(&dir), name, set, &mut blocks) {
            Ok((params, envelope)) => {
                let st = Start {
                    position: to_enu(position),
                    pitch: attitude_deg.x.to_radians(),
                    roll: attitude_deg.y.to_radians(),
                    heading: attitude_deg.z.to_radians(),
                    velocity: to_enu(velocity),
                    airborne,
                    engine_on,
                };
                self.aircraft = Some(Fm::start_with(name, params, envelope, st, flag("cft")));
                self.g_max = 0.0;
                GString::new()
            }
            Err(e) => GString::from(e.as_str()),
        }
    }

    /// The flight-model name `start` takes for a bdb type code on the data in `install` (`iaf_flight::fm_name_in`,
    /// the Real or Original set): "F-16", "F-15", "F-35I"…; "" when that bd.ibx has no section for it. Modern IAF's
    /// player jets (Settings.fm_section in modern-iaf/sim_settings.gd).
    #[func]
    fn fm_type(install: GString, type_code: i64, real_data: bool) -> GString {
        let set = if real_data { iaf_flight::DataSet::Real } else { iaf_flight::DataSet::Original };
        iaf_flight::fm_name_in(std::path::Path::new(&install.to_string()), type_code, set).unwrap_or_default().into()
    }

    /// The start rule's base tests (`FUN_005a5820`, docs/ai.md §7.1): the base is the one whose lineup point
    /// (iaf.ibx) is nearest; x = at the base (within 5000 m horizontally and 15 m vertically of its tower),
    /// y = the engine runs (within 100 m of its lineup point). World coordinates.
    #[func]
    fn start_rule(install: GString, x: f64, y: f64, z: f64) -> Vector2i {
        let path = std::path::PathBuf::from(install.to_string()).join("iaf.ibx");
        let mut bases = std::fs::read(path).map(|b| Airbase::load_all(&b)).unwrap_or_default();
        crate::bases::map_airbases(&mut bases);
        let Some(b) = Airbase::nearest(&bases, [x as f32, y as f32, z as f32]) else { return Vector2i::ZERO };
        let near =
            (b.tower[0] as f64 - x).hypot(b.tower[1] as f64 - y) < 5000.0 && (z - b.tower[2] as f64).abs() < 15.0;
        let engine = (b.lineup[0] as f64 - x).hypot(b.lineup[1] as f64 - y) <= 100.0;
        Vector2i::new(near as i32, engine as i32)
    }

    /// The original's start decision: airborne ⇔ altitude > 800 m and not at a base.
    #[func]
    fn is_airborne_start(altitude: f64, near_base: bool) -> bool {
        Aircraft::start_is_airborne(altitude as f32, near_base)
    }

    /// Ours (Devices "Throttle rocker" = Roll trim): the rocker −1..1 held for `dt` s moves the roll trim.
    #[func]
    fn trim_roll(&mut self, rocker: f64, dt: f64) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.trim_roll(rocker as f32, dt as f32),
            Some(Fm::SixDof(s)) => s.trim_roll(rocker as f32, dt as f32),
            None => {}
        }
    }

    /// The stick's pitch trim switch, −1 nose down..1 nose up, held for `dt` s (the 6-DoF jets).
    #[func]
    fn trim_pitch(&mut self, rocker: f64, dt: f64) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.trim_pitch(rocker as f32, dt as f32);
        }
    }

    /// The pitch trim (stick units, nose up positive; 0 on the original model).
    #[func]
    fn pitch_trim(&self) -> f64 {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_ref() { s.pitch_trim() as f64 } else { 0.0 }
    }

    /// The roll trim −1..1 (stick units; 0 without a jet).
    #[func]
    fn roll_trim(&self) -> f64 {
        self.aircraft.as_ref().map_or(0.0, |ac| ac.roll_trim() as f64)
    }

    /// The 6-DoF's MANUAL PITCH override (held) and STORES CONFIG switch (CAT III on); the original model has neither.
    #[func]
    fn set_fcs_switches(&mut self, mpo: bool, cat3: bool) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            (s.mpo, s.cat3) = (mpo, cat3);
        }
    }

    /// The 6-DoF's load category (`stores.gd` `loading_category`: 3 for category III), for its departure resistance
    /// and its rolling g limit (`sixdof::limits`); the original model has none.
    #[func]
    fn set_load_category(&mut self, category: i64) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.cat3_load = category == 3;
        }
    }

    /// The player's load on the 6-DoF, each station's store's weapon type (0 empty): the F-15s' speed, gear and rolling
    /// g limits (`sixdof::limits::Carriage`).
    #[func]
    fn set_load(&mut self, types: PackedInt32Array) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.set_load(types.as_slice());
        }
    }

    /// The 6-DoF F-16's autopilot switch `axis` (0 PITCH: 1 ALT HOLD, 0 A/P OFF, −1 ATT HOLD; 1 ROLL: 1 HDG SEL,
    /// 0 ATT HOLD, −1 STRG SEL) moved to `pos` (modern-iaf/docs/research/f16-autopilot.md). Returns "" or why the
    /// PITCH switch drops back to A/P OFF; "" on the original model, which has no such switches.
    #[func]
    fn set_ap_switch(&mut self, axis: i64, pos: i64) -> GString {
        match self.aircraft.as_mut() {
            Some(Fm::SixDof(s)) => {
                s.ap_switch(axis.clamp(0, 1) as u8, pos.clamp(-1, 1) as i8).err().unwrap_or("").into()
            }
            _ => GString::new(),
        }
    }

    /// The F-16's EPU runs (cockpit3d.gd `_epu`, each frame): on the 6-DoF in the air it holds the displays' power
    /// with the generators off line (modern-iaf/docs/training.md §7.2).
    #[func]
    fn set_epu(&mut self, run: bool) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.set_epu(run);
        }
    }

    /// The player's stores hold a hung store, or no longer (IafStores.hold; the failure `hung_store`).
    #[func]
    fn set_hung_store(&mut self, hung: bool) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.failures.set_hung(hung);
        }
    }

    /// Plans a lesson's failure (modern-iaf/docs/training.md §15): `id` a `Failure` name ("engine_fire", "flameout",
    /// "hyd_a", "hyd_b", "gen_main", "gen_both", "gen_epu", "standby_gains"), `on` "time" (`value` s of flight time),
    /// "takeoff_roll" (`value` kt), "takeoff_roll_s" (`value` s into the roll), "engine_start" (`value` s after the first engine runs on the ground) or "airborne" (`value` s after lift-off). "" when planned, else why not:
    /// "unknown_failure", "unknown_when", "original_model", or the jet's refusal (`Failure::allowed`).
    #[func]
    fn plan_failure(&mut self, id: GString, on: GString, value: f64) -> GString {
        use iaf_flight::sixdof::failures::{Failure, When};
        let Some(f) = Failure::from_id(&id.to_string()) else { return "unknown_failure".into() };
        let Some(w) = When::parse(&on.to_string(), value) else { return "unknown_when".into() };
        self.plan_checked(f, Some(w))
    }

    /// Plans `f` to come `w` (`None`: starts it now) unless the model or the jet refuses it ("" when done).
    fn plan_checked(
        &mut self,
        f: iaf_flight::sixdof::failures::Failure,
        w: Option<iaf_flight::sixdof::failures::When>,
    ) -> GString {
        let Some(Fm::SixDof(s)) = self.aircraft.as_mut() else { return "original_model".into() };
        if let Err(e) = f.allowed(s.jet.systems, s.jet.burn_through()) {
            return e.into();
        }
        match w {
            Some(w) => s.failures.plan(f, w),
            None => s.failures.start(f),
        }
        GString::new()
    }

    /// Plans a course emergency, as the check ride's pick gives it (`IafTraining.check_ride_emergency`: `id`, `at`
    /// "roll" or "airborne", `after_s`), through `failures::from_course` (`seed` picks hydraulic system A or B, the
    /// EPU's automatic start or not). "" when planned, else why not (`no_failure` for an emergency with none here).
    #[func]
    fn plan_course_emergency(&mut self, id: GString, at: GString, after_s: f64, seed: i64) -> GString {
        use iaf_flight::sixdof::failures::from_course;
        let Some((f, w)) = from_course(&id.to_string(), &at.to_string(), after_s, seed as u64) else {
            return "no_failure".into();
        };
        self.plan_checked(f, Some(w))
    }

    /// Starts a lesson's failure now (the dev hook; `plan_failure`'s names and refusals).
    #[func]
    fn start_failure(&mut self, id: GString) -> GString {
        let Some(f) = iaf_flight::sixdof::failures::Failure::from_id(&id.to_string()) else {
            return "unknown_failure".into();
        };
        self.plan_checked(f, None)
    }

    /// The F-16's ALT GEAR handle pulled: the gear comes down with hydraulic system B lost (sixdof/failures.rs). A latch:
    /// once pulled it stays for the rest of the flight (the stored air is spent into the gear; a handle let go does not
    /// stop it halfway), and `pulled` false does nothing. The F-15's emergency handle, with its RESET, is the switch
    /// "alt_gear" (`set_switch`).
    #[func]
    fn set_alt_gear(&mut self, pulled: bool) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.alt_gear |= pulled;
        }
    }

    /// The F-15's gear down whatever its lever's position (`SixDof::gear_kept_down`); false on every other jet.
    #[func]
    fn gear_kept_down(&self) -> bool {
        matches!(self.aircraft.as_ref(), Some(Fm::SixDof(s)) if s.gear_kept_down())
    }

    /// The lesson's failures (sixdof/failures.rs): `active` the started ones' names, `warnings` those of them that
    /// light a warning light, `fire` (ENG FIRE lit), `seized`
    /// (the engine failed for good), `hyd` (systems A, B up; the F-15I's PC1 and the utility system's circuit A),
    /// `gens` (the main, the standby generator up; the F-15I's left and right), `epu_auto` (the EPU, or the F-15I's
    /// emergency generator, gets its automatic start), `standby_gains`, `accumulator_s` (the brakes' application left), `gear_held` (the gear does not move), `hang_store` (the release failure: 0 none, 1 a jettison frees the hung store, 2 nothing does). Empty on
    /// the original model.
    #[func]
    fn failures(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(Fm::SixDof(s)) = self.aircraft.as_ref() else { return d };
        let f = &s.failures;
        let ids = |warning_only: bool| -> PackedStringArray {
            iaf_flight::sixdof::failures::Failure::ALL
                .iter()
                .filter(|x| f.on(**x) && (!warning_only || x.warning(s.jet.systems)))
                .map(|x| GString::from(x.id()))
                .collect()
        };
        d.set("active", &ids(false));
        // Of them, the ones that light a warning light (the voice's "Warning"; the rest "Caution").
        d.set("warnings", &ids(true));
        // Of them, the ones without a sign of their own when they come.
        let quiet = iaf_flight::sixdof::failures::Failure::ALL.iter().filter(|x| f.on(**x) && x.quiet());
        d.set("quiet", &quiet.map(|x| GString::from(x.id())).collect::<PackedStringArray>());
        // Of them, the ones whose sign shows now: their steps are still to do.
        let now = iaf_flight::sixdof::failures::Failure::ALL.iter().filter(|x| f.now(**x));
        d.set("now", &now.map(|x| GString::from(x.id())).collect::<PackedStringArray>());
        d.set("fire", f.fire());
        d.set("seized", f.seized());
        // The F-15s' own emergencies (sixdof/emergencies.rs): the AMAD FIRE and the L, R BURN THRU lights, the leg jammed
        // up (0 nose, 1 left, 2 right, -1 none), the radar failed by its heat, the compressor's bangs so far.
        let em = &f.em;
        let [burn_r, burn_l] = em.burn_through();
        d.set("amad_fire", em.amad_fire());
        d.set("burn_through", &varray![burn_l, burn_r]);
        d.set("leg_up", em.leg_up().map_or(-1, |n| n as i64));
        // The leg down and locked whose light says unsafe (1 left, 2 right), -1 none.
        d.set("unsafe_leg", em.unsafe_leg.map_or(-1, |n| n as i64));
        d.set("radar_hot", em.radar_hot());
        d.set("bangs", em.bangs());
        // An engine without thrust, its compressor stalled or stagnated.
        d.set("stalled", em.no_thrust(0) || em.no_thrust(1));
        d.set("hang_store", i64::from(f.hang_store()));
        let ([ha, hb], [gm, gs]) = (f.hyd_ok(), f.gens_ok());
        d.set("hyd", &varray![ha, hb]);
        d.set("gens", &varray![gm, gs]);
        d.set("epu_auto", f.epu_auto());
        d.set("standby_gains", f.standby_gains());
        d.set("accumulator_s", f.accumulator_s());
        // The gear stays where it is: hydraulic system B lost (unless ALT GEAR is pulled with the handle down), the gear
        // fault.
        d.set("gear_held", f.gear_held(s.alt_gear && s.controls().gear_down || s.switch("alt_gear") == 1));
        d.set("gear_fault", f.on(iaf_flight::sixdof::failures::Failure::GearFault));
        d
    }

    /// The F-16 autopilot's other inputs, each frame: the stick's paddle held, TRIM/AP DISC at DISC, AIR REFUEL open,
    /// the EHSI's heading marker and the steerpoint's bearing (deg; negative: none).
    #[func]
    fn set_ap_panel(&mut self, paddle: bool, disc: bool, air_refuel: bool, hdg_bug: f64, steer: f64) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            let deg = |d: f64| (d >= 0.0).then_some(d);
            s.ap_panel = iaf_flight::sixdof::autopilot::Panel {
                paddle,
                disc,
                air_refuel,
                hdg_bug: deg(hdg_bug),
                steer: deg(steer),
            };
        }
    }

    /// The F-15I's autopilot modes of its own (`SixDof::f15_ap`): 0 off, 1 basic in a bank, 2 coupled steering, 3
    /// radar altitude hold, 4 radar altitude select of `ft`. False: refused.
    #[func]
    fn f15_ap(&mut self, mode: i64, ft: f64) -> bool {
        match self.aircraft.as_mut() {
            Some(Fm::SixDof(s)) => s.f15_ap(mode.clamp(0, 4) as u8, ft),
            _ => false,
        }
    }

    #[func]
    fn f15_ap_ralt(&self) -> bool {
        matches!(self.aircraft.as_ref(), Some(Fm::SixDof(s)) if s.f15_ap_ralt())
    }

    #[func]
    fn f15_ap_on(&self) -> bool {
        matches!(self.aircraft.as_ref(), Some(Fm::SixDof(s)) if s.f15_ap_on())
    }

    /// The coupled steering this frame (`SixDof::f15_ap_steer`): the course (deg, grid) and, TCN, the station's
    /// bearing (-1: GT).
    #[func]
    fn f15_ap_steer(&mut self, course: f64, bearing: f64) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.f15_ap_steer(course, (bearing >= 0.0).then_some(bearing));
        }
    }

    /// The FLCS RESET switch: clears the autopilot's A/P FAIL (once its cause has) and A/P DEGR.
    #[func]
    fn flcs_reset(&mut self) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.flcs_reset();
        }
    }

    /// The F-16 autopilot: `pitch` and `roll` (the switches' positions, as `set_ap_switch`), `fail` (FLCS A/P FAIL) and
    /// `degr` (FLCS A/P DEGR); empty on the original model.
    #[func]
    fn ap_state(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        if let Some(Fm::SixDof(s)) = self.aircraft.as_ref() {
            let a = &s.autopilot;
            d.set("pitch", a.pitch_sw as i64);
            d.set("roll", a.roll_sw as i64);
            d.set("fail", a.fail);
            d.set("degr", a.degr);
        }
        d
    }

    /// The 6-DoF's SPD BRK switch (`SixDof::sb_switch`): 1 held aft (opens while held), 0 centred, −1 forward (closes).
    /// From its first call the brake control is the wheel brakes only. Returns the speed brake's opening, deg. The
    /// original model's brake control stays both (0).
    #[func]
    fn set_speed_brake_switch(&mut self, sw: i64) -> f64 {
        match self.aircraft.as_mut() {
            Some(Fm::SixDof(s)) => {
                s.sb_switch = Some(sw.signum() as i8);
                s.surfaces().dsb
            }
            _ => 0.0,
        }
    }

    /// The keyboard's speed-brake key pressed or let go (`SixDof::set_speed_brake_key`); nothing on the original model.
    #[func]
    fn set_speed_brake_key(&mut self, down: bool) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.set_speed_brake_key(down);
        }
    }

    /// Stick x/y −1..1 (y: pull positive), rudder −1..1, throttle 0..1 (0.74 military, ≥0.75 AB).
    #[func]
    fn set_controls(&mut self, stick: Vector2, rudder: f64, throttle: f64, flaps: f64, gear_down: bool, brakes: bool) {
        if let Some(ac) = &mut self.aircraft {
            ac.set_controls(Controls {
                stick_x: stick.x,
                stick_y: stick.y,
                rudder: rudder as f32,
                throttle: throttle as f32,
                flaps: flaps as f32,
                gear_down,
                brakes,
            });
        }
    }

    /// The pilot's systems damage flags 0..24 (docs/damage.md §5.2, `player_damage.gd` flags) and whether the
    /// jet has two engines: engines / afterburner / fuel leak (thrust), hydraulics / total flight control
    /// (stick, spin).
    #[func]
    fn set_damage(&mut self, flags: VarArray, twin: bool) {
        let mask = (0..flags.len().min(25))
            .filter(|&i| flags.get(i).is_some_and(|v| v.booleanize()))
            .fold(0u32, |m, i| m | 1 << i);
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.set_damage(mask, twin),
            Some(Fm::SixDof(s)) => s.set_damage(mask, twin),
            None => {}
        }
    }

    /// Terrain elevation under the aircraft (metres).
    #[func]
    fn set_ground_height(&mut self, height: f64) {
        if let Some(ac) = &mut self.aircraft {
            ac.set_ground_height(height as f32);
        }
    }

    /// The ground height passed in is scenery (a roof or a tree top, docs/scenery.md §4): meeting it is a crash.
    #[func]
    fn set_ground_obstacle(&mut self, on: bool) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.ground_obstacle = on,
            Some(Fm::SixDof(s)) => s.ground_obstacle = on,
            None => {}
        }
    }

    /// Height of the aircraft origin above its wheels (the model's `height` helper); the 6-DoF stands its gear there
    /// (`SixDof::set_wheel_height`: the drawn tyres on the ground).
    #[func]
    fn set_gear_clearance(&mut self, metres: f64) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.gear_clearance = metres as f32,
            Some(Fm::SixDof(s)) => s.set_wheel_height(metres as f32),
            None => {}
        }
    }

    /// The runways' arresting cables in the scene frame (east, north of one end, then of the other, per cable): the
    /// 6-DoF's hook catches them (`gear.rs` `Arrest`).
    #[func]
    fn set_cables(&mut self, ends: PackedFloat64Array) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.arrest.cables = ends.as_slice().as_chunks::<4>().0.iter().map(|c| [[c[1], c[0]], [c[3], c[2]]]).collect();
        }
    }

    /// The ground's slope under the jet: its height's rise per metre east and per metre north (the 6-DoF's wheels each
    /// meet the ground under themselves; the original model has one ground height).
    #[func]
    fn set_ground_slope(&mut self, east: f64, north: f64) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.set_ground_slope(east as f32, north as f32);
        }
    }

    /// The mission's wind for Better physics `wind`: `knots` from `from_deg` (true); 0 knots for NO WIND
    /// (docs/flight-model.md §10).
    #[func]
    fn set_wind(&mut self, knots: f64, from_deg: f64) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.set_wind(knots as f32, from_deg as f32),
            Some(Fm::SixDof(s)) => s.set_wind(knots as f32, from_deg as f32),
            None => {}
        }
    }

    /// The true-size gear clearance (the `height` helper at scale 1) for the ground effect's wing height: the
    /// physics is the same in both world scales (docs/flight-model.md §10).
    #[func]
    fn set_true_gear_clearance(&mut self, metres: f64) {
        if let Some(ac) = self.aircraft.as_mut().and_then(Fm::original) {
            ac.true_clearance = Some(metres as f32);
        }
    }

    /// Terrain under the player's jet: the surface normal's vertical share `nz/|n|` (1 = flat; the
    /// landing check fails above 10° of slope) and the terraintype.dat flags (terrain.gd `surface_at`: water,
    /// runway, rough ground, map edge; docs/flight-model.md §15.6.2).
    #[func]
    fn set_ground_surface(&mut self, normal_z: f64, flags: i64) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => {
                ac.ground_normal_z = normal_z as f32;
                ac.ground_flags = Some(flags as u32);
            }
            Some(Fm::SixDof(s)) => s.set_ground_surface(normal_z as f32, flags as u32),
            None => {}
        }
    }

    /// Drag chute deployed (Shift+B on the ground): its drag under the Real data set (`Params::chute_cd`).
    #[func]
    fn set_drag_chute(&mut self, on: bool) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.drag_chute = on,
            Some(Fm::SixDof(_)) => sixdof_lacks("the drag chute"),
            None => {}
        }
    }

    /// "Better physics" option: opt-in fixes of original quirks (docs/flight-model.md §10, §15.11).
    #[func]
    fn set_better_physics(&mut self, on: bool) {
        if let Some(ac) = self.aircraft.as_mut().and_then(Fm::original) {
            ac.set_better_physics(on);
        }
    }

    /// One "better physics" option by its id (see `better_options`); set the start options right
    /// after `start`. Returns false for an unknown id.
    #[func]
    fn set_better_option(&mut self, name: GString, on: bool) -> bool {
        self.aircraft.as_mut().and_then(Fm::original).is_some_and(|ac| ac.set_better_option(&name.to_string(), on))
    }

    /// The ids of the "better physics" options (stable snake_case, menu order).
    #[func]
    fn better_options() -> PackedStringArray {
        iaf_flight::BetterPhysics::OPTIONS.iter().map(|(id, _)| GString::from(*id)).collect()
    }

    /// Preferences (docs/flight-model.md §15.7): No stalls, No spins, Easy landing, Invulnerable,
    /// No crashes, Unlimited fuel.
    #[func]
    fn set_no_stalls(&mut self, on: bool) {
        if let Some(ac) = self.aircraft.as_mut().and_then(Fm::original) {
            ac.no_stalls = on;
        }
    }

    #[func]
    fn set_no_spins(&mut self, on: bool) {
        if let Some(ac) = self.aircraft.as_mut().and_then(Fm::original) {
            ac.no_spins = on;
        }
    }

    /// The player's autopilot is flying the landing (see `Aircraft::ap_landing`).
    #[func]
    fn set_ap_landing(&mut self, on: bool) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.ap_landing = on,
            Some(Fm::SixDof(s)) => s.ap_landing = on,
            None => {}
        }
    }

    #[func]
    fn set_easy_landing(&mut self, on: bool) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.easy_landing = on,
            Some(Fm::SixDof(s)) => s.easy_landing = on,
            None => {}
        }
    }

    #[func]
    fn set_invulnerable(&mut self, on: bool) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.invulnerable = on,
            Some(Fm::SixDof(s)) => (s.invulnerable, s.no_crashes) = (on, s.no_crashes || on),
            None => {}
        }
    }

    /// The jet's `gear_limit` (its aircraft definition): the 6-DoF's gear speed limit, KCAS and Mach.
    #[func]
    fn set_gear_limit(&mut self, kcas: f64, mach: f64) {
        if let Some(Fm::SixDof(s)) = self.aircraft.as_mut() {
            s.set_gear_limit(kcas, mach);
        }
    }

    #[func]
    fn set_no_crashes(&mut self, on: bool) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.no_crashes = on,
            Some(Fm::SixDof(s)) => s.no_crashes = on || s.invulnerable,
            None => {}
        }
    }

    #[func]
    fn set_unlimited_fuel(&mut self, on: bool) {
        if let Some(ac) = &mut self.aircraft {
            ac.set_unlimited_fuel(on);
        }
    }

    /// External stores (docs/weapons.md "Weight and drag"): extra mass `S+0x424` in kg and the left /
    /// right wing stores drag index `S+0x42c` / `S+0x428` (×1e-4 applied). Read at the next aero update.
    #[func]
    fn set_stores(&mut self, mass_kg: f64, di_left: f64, di_right: f64) {
        if let Some(ac) = &mut self.aircraft {
            ac.set_stores(mass_kg as f32, di_left as f32, di_right as f32);
        }
    }

    /// Better physics "Asymmetric stores": the stores' lateral moment (kg·m, + right wing heavier) and the fuel tanks'
    /// at full fuel, after every `set_stores`. A change takes effect at once (an aero update) with the switch on and
    /// the jet airborne.
    #[func]
    fn set_stores_moment(&mut self, kg_m: f64, tanks_kg_m: f64) {
        match self.aircraft.as_mut() {
            Some(Fm::Original(ac)) => ac.set_stores_moment(kg_m as f32, tanks_kg_m as f32),
            Some(Fm::SixDof(s)) => s.set_stores_moment(kg_m as f32, tanks_kg_m as f32),
            None => {}
        }
    }

    /// External fuel tanks at the start: fuel maximum = FuelWeight + `extra_kg`, filled (FUN_005a8980
    /// then the start, docs/weapons.md "Fuel tanks"); `centre_kg` of it in the centreline tank (stores.gd
    /// `tank_fuel_centre`; the 6-DoF's EXT CTR gauge).
    #[func]
    fn set_fuel_capacity(&mut self, extra_kg: f64, centre_kg: f64) {
        if let Some(ac) = &mut self.aircraft {
            ac.set_fuel_capacity(extra_kg as f32, centre_kg as f32);
        }
    }

    /// Ours: tanks jettisoned with their fuel, `ext_kg` of external capacity staying, `centre_kg` of it the
    /// centreline's (6-DoF; false: use `set_fuel`).
    #[func]
    fn jettison_tanks(&mut self, ext_kg: f64, centre_kg: f64) -> bool {
        self.aircraft.as_mut().is_some_and(|ac| ac.jettison_tanks(ext_kg as f32, centre_kg as f32))
    }

    /// Motion 0x18: fuel and its maximum := `kg` (tank jettison).
    #[func]
    fn set_fuel(&mut self, kg: f64) {
        if let Some(ac) = &mut self.aircraft {
            ac.set_fuel(kg as f32);
        }
    }

    /// Ours (tests): `kg` aboard, the tanks' capacity kept.
    #[func]
    fn set_fuel_aboard(&mut self, kg: f64) {
        if let Some(ac) = &mut self.aircraft {
            ac.set_fuel_aboard(kg as f32);
        }
    }

    /// Ours (Modern IAF's air refuelling, shared/ai/tanker.gd): `kg` more fuel, up to the tanks' capacity.
    #[func]
    fn add_fuel(&mut self, kg: f64) {
        if let Some(ac) = &mut self.aircraft {
            ac.add_fuel(kg as f32);
        }
    }

    /// The fuel the tanks have room for, kg (their capacity less the fuel aboard).
    #[func]
    fn fuel_room(&self) -> f64 {
        self.aircraft.as_ref().map_or(0.0, |ac| (ac.fuel_capacity_kg() - ac.state().fuel_kg).max(0.0) as f64)
    }

    /// Engine running or off (a ground start begins with the engine off).
    #[func]
    fn set_engine_on(&mut self, on: bool) {
        if let Some(ac) = &mut self.aircraft {
            ac.set_engine_on(on);
        }
    }

    /// Modern IAF's "start engine" command (its keys.json, command 200): the 6-DoF runs its jet's start sequence
    /// (modern-iaf/docs/training.md §7); nothing on the original model.
    #[func]
    fn start_engine(&mut self) {
        if let Some(ac) = &mut self.aircraft {
            ac.start_engine();
        }
    }

    /// Modern IAF's start-up checklist step by its key (commands 210–215, modern-iaf/docs/training.md §7.1):
    /// "main_power", "starter", "engine", "avionics", "ins", "canopy". The fault id of a step out of order, "" else.
    #[func]
    fn start_step(&mut self, step: GString) -> GString {
        let r = self.aircraft.as_mut().map_or(Ok(()), |ac| ac.start_step(&step.to_string()));
        GString::from(r.err().unwrap_or(""))
    }

    /// A start-up checklist switch (commands 210–215, modern-iaf/docs/cockpit.md §5.2) set: `want` 1 on, -1 off, 0
    /// the other way from its position; the INS knob (214) a position on, back, or on round to OFF. The fault id of a
    /// step out of order, "" else.
    #[func]
    fn start_switch(&mut self, step: GString, want: i64) -> GString {
        let want = want.signum() as i8;
        let r = self.aircraft.as_mut().map_or(Ok(()), |ac| ac.start_switch(&step.to_string(), want));
        GString::from(r.err().unwrap_or(""))
    }

    /// The position of start-up checklist step `step`'s switch (the one source the checklist and the cockpit read).
    #[func]
    fn start_on(&self, step: GString) -> bool {
        self.aircraft.as_ref().is_none_or(|ac| ac.start_on(&step.to_string()))
    }

    /// The position of the F-16's switch of three positions `step`, FlightGear's value: "main_power" 0 OFF, 1 BATT,
    /// 2 MAIN PWR; "starter" -1 START 1, 0 OFF, 1 START 2; "rdr_alt" 0 OFF, 1 STBY, 2 RDR ALT (finish list C3).
    #[func]
    fn start_position(&self, step: GString) -> i64 {
        let step = step.to_string();
        self.aircraft.as_ref().map_or(2 * i64::from(step != "starter"), |ac| i64::from(ac.start_position(&step)))
    }

    /// The INS knob's position, FlightGear's `f16/avionics/ins-knob` value (0 OFF, 1 STOR HDG, 2 NORM, 3 NAV, 4 IN FLT
    /// ALIGN, 5 ATT; modern-iaf/docs/cockpit.md §5.2).
    #[func]
    fn ins_knob(&self) -> i64 {
        self.aircraft.as_ref().map_or(3, |ac| i64::from(ac.ins_knob()))
    }

    /// The canopy (iaf-flight start.rs `Canopy`, modern-iaf/docs/cockpit.md §5.6): [its opening 0 shut .. 1 up, its run
    /// -1 down / 0 stopped / 1 up]. The original model's is shut.
    #[func]
    fn canopy(&self) -> VarArray {
        let q = self.aircraft.as_ref().and_then(Fm::sequence);
        varray![q.map_or(0.0, |q| q.canopy_open()), i64::from(q.map_or(0, |q| q.canopy_run()))]
    }

    /// The canopy runs `dt` s of the game's frame (sim_flight.gd `_canopy`, each frame: frozen, stopped or crashed too);
    /// true when the whole sequence lifted the F-16's lever over an open canopy since the last call (start.rs
    /// `canopy_tick`), recorded as the lever up.
    #[func]
    fn canopy_tick(&mut self, dt: f64) -> bool {
        self.aircraft.as_mut().and_then(Fm::sequence_mut).is_some_and(|q| q.canopy_tick(dt))
    }

    /// The jet has the F-16's canopy lock lever (its 3D cockpit's `canopy_lock` control; sim_flight.gd, each frame):
    /// the canopy step is the lever, else the one CANOPY switch; `hot`: the flight started hot (a jet without the
    /// lever keeps its canopy shut). Flags only: the canopy's travel stays the flight model's.
    #[func]
    fn set_canopy_lever(&mut self, lever: bool, hot: bool) {
        if let Some(q) = self.aircraft.as_mut().and_then(Fm::sequence_mut) {
            (q.canopy_lever, q.canopy_hot) = (lever, hot);
        }
    }

    /// The F-16's canopy switch held at `v` (1 OPEN, -1 CLOSE) or let go (0): the canopy runs while it is held.
    #[func]
    fn canopy_switch(&mut self, v: i64) {
        if let Some(q) = self.aircraft.as_mut().and_then(Fm::sequence_mut) {
            q.canopy_switch(v.signum() as i8);
        }
    }

    /// The canopy put at `open` (0 shut .. 1 up) by another hand than its controls (a test, a picture's helper).
    #[func]
    fn set_canopy_open(&mut self, open: f64) {
        if let Some(q) = self.aircraft.as_mut().and_then(Fm::sequence_mut) {
            q.set_canopy_open(open);
        }
    }

    /// A 6-DoF jet's fuel or brake switch set (command 270, modern-iaf/docs/cockpit.md §5.7): "parking_brake",
    /// "master_fuel", "eng_feed", "fuel_qty_sel"; `pos` its position, -1 the next one round. False when the jet has none.
    #[func]
    fn set_switch(&mut self, name: GString, pos: i64) -> bool {
        let pos = pos.clamp(-1, 127) as i8;
        self.aircraft.as_mut().is_some_and(|ac| ac.set_switch(&name.to_string(), pos))
    }

    /// A fuel or brake switch's position (`set_switch`'s values), -1 when the jet has none.
    #[func]
    fn switch(&self, name: GString) -> i64 {
        self.aircraft.as_ref().map_or(-1, |ac| i64::from(ac.switch(&name.to_string())))
    }

    /// The positions of `names`, as `switch` (the 3D cockpit's controls, once a frame).
    #[func]
    fn switches(&self, names: PackedStringArray) -> PackedInt64Array {
        let at = |n: &GString| self.aircraft.as_ref().map_or(-1, |ac| i64::from(ac.switch(&n.to_string())));
        names.as_slice().iter().map(at).collect()
    }

    /// The cabin's air and the oxygen (iaf-flight `sixdof::ecs::Ecs`; modern-iaf/docs/cockpit.md §5.14): `cabin_alt_ft`,
    /// `cabin_c`, `cabin_felt` ("hot", "cold", ""), `hypoxia` (0…1), `oxygen` (reaching the mask), `lox_l`, `lox_shown`
    /// (the gauge), `oxy_psi`, `oxy_low`, `ecs_air`, `suit` (0…1), `bleed`, `fog` (the glass's, 0…1), `canopy_off`
    /// (jettisoned). Empty on a jet without them.
    #[func]
    fn cabin(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(Fm::SixDof(s)) = self.aircraft.as_ref() else { return d };
        let Some(e) = s.ecs() else { return d };
        d.set("cabin_alt_ft", e.cabin_ft);
        d.set("cabin_c", e.cabin_c);
        d.set("cabin_felt", e.felt());
        d.set("hypoxia", e.hypoxia);
        d.set("oxygen", e.oxygen());
        d.set("lox_l", e.lox_l);
        d.set("lox_shown", e.lox_shown);
        d.set("oxy_psi", e.oxy_psi());
        d.set("oxy_low", e.oxy_low());
        d.set("ecs_air", e.air_on);
        d.set("suit", e.suit);
        d.set("bleed", e.bleed);
        d.set("fog", e.fog);
        d.set("smoke", e.smoke);
        d.set("canopy_off", e.canopy_off);
        d
    }

    /// The F-15I's own systems (iaf-flight `sixdof::ecs::F15Systems`; docs/f15i.md §4.1): `fuel_gauge` (pointer,
    /// TOTAL, LEFT, RIGHT, lb, at the quantity selector), `fuel_low`, `bingo`, `xfer_pump`, `dump`, `emer_ar`;
    /// `anti_skid` (its caution with the gear down), `emer_brake`, `nws_high`, `hook` (0 up … 1 down), `hook_caution`;
    /// `cas_off` (pitch, roll, yaw disengaged), `pitch_ratio` (the indicator, 0…1), `pitch_ratio_caution`,
    /// `roll_ratio_caution`, `rudder_limited`, `to_trim_light`, `bit` (0 not run, 1 in test, 2 GO, 3 NO GO);
    /// [`Self::cabin`]'s; `flaps` (the surfaces' travel, 0 up … 1 down); `ahrs_heading`, `ahrs_sync` (the sync meter, deg), `ahrs_mode`, the F-15C's `gear_warning`; `sby` the standby attitude's (roll,
    /// pitch, OFF flag). Empty on
    /// another jet.
    #[func]
    fn f15_systems(&self) -> VarDictionary {
        let mut d = self.cabin();
        let Some(Fm::SixDof(s)) = self.aircraft.as_ref() else { return d };
        let (Some(r), Some(g), Some(rat)) = (s.f15(), s.fuel_gauge15(), s.ratios15()) else {
            return VarDictionary::new();
        };
        let gear_down = s.controls().gear_down;
        let [bingo, xfer] = s.fuel_cautions15();
        d.set("fuel_gauge", &PackedFloat32Array::from(&g.map(|x| x as f32)[..]));
        let (roll, pitch, off) = r.standby.shown();
        d.set("sby", Vector3::new(roll as f32, pitch as f32, f32::from(u8::from(off))));
        d.set("fuel_low", s.fuel_low().contains(&true));
        d.set("bingo", bingo);
        d.set("bingo_lb", r.fuel.bingo_lb);
        d.set("xfer_pump", xfer);
        d.set("dump", r.fuel.dump);
        d.set("emer_ar", r.fuel.emer_ar);
        d.set("anti_skid", r.brakes.caution(gear_down));
        d.set("emer_brake", r.brakes.emer);
        d.set("nws_high", r.brakes.nws_high);
        d.set("hook", r.brakes.hook);
        d.set("hook_caution", r.brakes.hook_caution());
        d.set("cas_off", &PackedByteArray::from(&r.cas.engaged.map(|e| u8::from(!e))[..]));
        d.set("pitch_ratio", rat.0);
        d.set("pitch_ratio_caution", rat.1);
        d.set("roll_ratio_caution", rat.2);
        d.set("rudder_limited", rat.3);
        d.set("to_trim_light", rat.4);
        d.set("bit", r.cas.bit as i64);
        d.set("flaps", s.flap_travel());
        let heading = s.heading_deg();
        d.set("ahrs_heading", r.ahrs.heading(heading));
        d.set("ahrs_sync", r.ahrs.sync_error(heading));
        d.set("ahrs_mode", r.ahrs.mode as i64);
        d.set("gear_warning", s.gear_warning());
        d
    }

    /// An F-15C hold switch went off by itself since the last call (AUTO PLT).
    #[func]
    fn take_ap_drop(&mut self) -> bool {
        match self.aircraft.as_mut() {
            Some(Fm::SixDof(s)) => s.take_ap_drop(),
            _ => false,
        }
    }

    /// The F-15C's gear warning tone sounds (until its silence button).
    #[func]
    fn gear_tone(&self) -> bool {
        matches!(self.aircraft.as_ref(), Some(Fm::SixDof(s)) if s.gear_tone())
    }

    /// The F-15I's cautions on now: the MPD / MPCD cautions' legends, then the caution lights panel's ENGINE, FLT CONTR
    /// and HYD (iaf-flight `SixDof::cautions15`, docs/f15i.md §4.1); empty on another jet.
    #[func]
    fn f15_cautions(&self) -> PackedStringArray {
        match self.aircraft.as_ref() {
            Some(Fm::SixDof(s)) => s.cautions15().into_iter().map(GString::from).collect(),
            _ => PackedStringArray::new(),
        }
    }

    /// The F-16's fuel quantity indicator at its FUEL QTY SEL knob (the switch "fuel_qty_sel"): (the FR pointer, the
    /// AL pointer, the totalizer), lb (iaf-flight `Fm::fuel_gauge`).
    #[func]
    fn fuel_gauge(&self) -> Vector3 {
        let [f, a, t] = self.aircraft.as_ref().map_or([0.0; 3], |ac| ac.fuel_gauge());
        Vector3::new(f as f32, a as f32, t as f32)
    }

    /// The F-16's AFT and FWD FUEL LOW caution lights: the reservoirs low or FUEL QTY SEL at TEST (`Fm::fuel_low`).
    #[func]
    fn fuel_low(&self) -> VarArray {
        let [a, f] = self.aircraft.as_ref().map_or([false; 2], |ac| ac.fuel_low());
        varray![a, f]
    }

    /// A twin's engines, left then right (the engine monitor display's values, modern-iaf/docs/flight-model.md §9.25):
    /// [rpm %, fuel flow lb/h, power 0-100, running, sec, phase] each; empty for a single-engine jet. Its FTIT, nozzle
    /// and oil come with `instruments`' "engines".
    #[func]
    fn engines(&self) -> VarArray {
        let Some(Fm::SixDof(f)) = self.aircraft.as_ref() else { return VarArray::new() };
        f.engines()
            .iter()
            .map(|v| varray![v.rpm, v.fuel_flow_pph, v.power, v.running, v.sec, v.phase].to_variant())
            .collect()
    }

    /// A twin's electrical power (sixdof twin.rs `Power`): gen_on [right, left], ext_on, emer_gen, jfs_gen, the buses
    /// main, essential, emer_ess, gps1, rear, and the cautions gen_caution [right, left], emer_bst_on, bst_sys_mal,
    /// atdps; empty for a single-engine jet.
    #[func]
    fn twin_power(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(Fm::SixDof(f)) = self.aircraft.as_ref() else { return d };
        if !f.twin_split() {
            return d;
        }
        let p = f.twin_sys.power;
        d.set("gen_on", &varray![p.gen_on[0], p.gen_on[1]]);
        d.set("gen_caution", &varray![p.gen_caution[0], p.gen_caution[1]]);
        for (k, v) in [
            ("ext_on", p.ext_on),
            ("emer_gen", p.emer_gen),
            ("jfs_gen", p.jfs_gen),
            ("jfs_ready", p.jfs_gen && !f.failures.em.start.ready_out()), // its READY light
            ("main", p.main),
            ("essential", p.essential),
            ("emer_ess", p.emer_ess),
            ("gps1", p.gps1),
            ("rear", p.rear),
            ("emer_bst_on", p.emer_bst_on),
            ("bst_sys_mal", p.bst_sys_mal),
            ("atdps", f.twin_sys.atdps),
        ] {
            d.set(k, v);
        }
        d
    }

    /// A twin's hydraulics (sixdof twin.rs `Hydraulics`): pc1, pc2, utl (psi), pump_low [right, left] (the R / L PUMP
    /// cautions), pc_low [PC1, PC2]; empty for a single-engine jet.
    #[func]
    fn hydraulics(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(Fm::SixDof(f)) = self.aircraft.as_ref() else { return d };
        if !f.twin_split() {
            return d;
        }
        let h = f.twin_sys.hyd;
        d.set("pc1", h.pc1);
        d.set("pc2", h.pc2);
        d.set("utl", h.utl);
        d.set("pump_low", &varray![h.pump_low[0], h.pump_low[1]]);
        d.set("pc_low", &varray![h.pc_low[0], h.pc_low[1]]);
        d
    }

    /// The INS alignment for the DED's INS page: [seconds run, its length, done] (start.rs `ins_status`).
    #[func]
    fn ins_status(&self) -> VarArray {
        let (ran, need, done) = self.aircraft.as_ref().map_or((0.0, 0.0, true), |ac| ac.ins_status());
        varray![ran, need, done]
    }

    /// The F-15E's INS (start.rs `ins_mode`, docs/f15i.md §4.5): [on HOLD, a GC alignment, navigating degraded].
    #[func]
    fn ins_mode(&self) -> VarArray {
        let (held, gc, degd) = self.aircraft.as_ref().map_or((false, false, false), |ac| ac.ins_mode());
        varray![held, gc, degd]
    }

    /// A present position entered on the F-15I's UFC: its INS starts a GC alignment again when it is aligning on the
    /// ground (start.rs `ins_new_pp`); true when it did.
    #[func]
    fn ins_new_pp(&mut self) -> bool {
        self.aircraft.as_mut().is_some_and(|ac| ac.ins_new_pp())
    }

    // --- AI (docs/ai.md) ------------------------------------------------------------------------------

    /// An AI jet: the FM's AI "team" test (not on the player's side) and the Preferences AI level (0..2).
    #[func]
    fn set_ai(&mut self, team: bool, level: i64) {
        if let Some(ac) = self.aircraft.as_mut().and_then(Fm::original) {
            ac.ai_team = team;
            ac.ai_level = level.clamp(0, 2) as u8;
        }
    }

    /// The AI jet's damage is ≤ 0.1 (crash immunity).
    #[func]
    fn set_ai_damage(&mut self, low: bool) {
        if let Some(ac) = self.aircraft.as_mut().and_then(Fm::original) {
            ac.ai_low_damage = low;
        }
    }

    /// Current fuel flow, kg/s.
    #[func]
    fn fuel_flow(&self) -> f64 {
        self.aircraft.as_ref().map_or(0.0, |ac| ac.fuel_flow() as f64)
    }

    /// The main wheels' places on the runway (scene), left and right; empty without the 6-DoF.
    #[func]
    fn main_wheels(&self) -> PackedVector3Array {
        let Some(Fm::SixDof(f)) = self.aircraft.as_ref() else { return PackedVector3Array::new() };
        f.main_wheels().into_iter().map(to_godot).collect()
    }

    /// Aircraft `id`'s wake for this jet to cross (iaf_flight sixdof wake.rs), fed once a frame after its step: another
    /// jet's flight.
    #[func]
    fn wake_of(&mut self, id: i64, other: Gd<IafFlight>) {
        let other = other.bind();
        if let (Some(Fm::SixDof(f)), Some(Fm::SixDof(o))) = (self.aircraft.as_mut(), other.aircraft.as_ref()) {
            f.wake_of(id, o.wake_source());
        }
    }

    /// As [`IafFlight::wake_of`], an aircraft without a flight model (the tanker): its place, velocity and right wing's
    /// direction (scene), its mass (kg) and span (m), in level flight.
    #[func]
    fn wake_at(&mut self, id: i64, pos: Vector3, vel: Vector3, right: Vector3, size: Vector2) {
        if let Some(Fm::SixDof(f)) = self.aircraft.as_mut() {
            let (pos, vel, right) = (to_enu(pos), to_enu(vel), to_enu(right));
            let (mass_kg, span) = (size.x as f64, size.y as f64);
            f.wake_of(id, iaf_flight::sixdof::wake::Source { pos, vel, right, mass_kg, g: 1.0, span });
        }
    }

    /// The scene frame's origin moved by `d` (world east, north, m; terrain_view.gd `_move_origin`, rendering.md §11):
    /// the jet, its autopilot and the cached origin, so the path goes on unchanged.
    #[func]
    fn rebase_origin(&mut self, d: Vector2) {
        let d = [f64::from(d.x), f64::from(d.y)];
        if let Some(fm) = &mut self.aircraft {
            fm.rebase_origin(d);
        }
        if let Some(ap) = &mut self.ap {
            ap.rebase_origin(d);
        }
        self.origin = (self.origin.0 + d[0], self.origin.1 + d[1]);
    }

    /// Creates the autopilot: `[Autopilot]` of bd.ibx and the airbases of iaf.ibx; world coordinates (X east,
    /// Y north) are shifted by the terrain origin into the FM's frame.
    #[func]
    fn ap_setup(&mut self, install: GString, origin_x: f64, origin_y: f64) {
        let dir = std::path::PathBuf::from(install.to_string());
        let mut ap = Autopilot::new(autopilot::Config::load(&dir));
        let mut bases = std::fs::read(dir.join("iaf.ibx")).map(|b| Airbase::load_all(&b)).unwrap_or_default();
        crate::bases::map_airbases(&mut bases);
        ap.bases = bases;
        ap.rebase_origin([origin_x, origin_y]);
        ap.align_final = crate::bases::MOVES.read().unwrap().is_some();
        self.ap = Some(ap);
        self.origin = (origin_x, origin_y);
    }

    /// The player's landing flare (`Autopilot::player_flare`, docs/autopilot.md §2.3): on when the player has left
    /// the original (World scale Real, Real flight data or a Better physics switch).
    #[func]
    fn ap_set_flare(&mut self, on: bool) {
        if let Some(ap) = &mut self.ap {
            ap.player_flare = on;
        }
    }

    /// Ours (Modern IAF's instructor): the landing flies the overhead pattern (`Autopilot::overhead`,
    /// modern-iaf/docs/training.md "The instructor flies"); false: the original's circuit.
    #[func]
    fn ap_set_overhead(&mut self, on: bool) {
        if let Some(ap) = &mut self.ap {
            ap.overhead = on;
        }
    }

    /// Ours (a jet that leaves its flight's IafAi, ai_flights.gd `leave_flight`): the flight's last orders cleared (its
    /// leader, pull-away, holds, pace and steer), so its own loops fly it.
    #[func]
    fn ap_clear_orders(&mut self) {
        if let Some(ap) = &mut self.ap {
            ap.leader = None;
            ap.avoid = None;
            ap.hold = false;
            ap.hold_short = false;
            ap.pace = None;
            ap.steer = None;
        }
    }

    /// The overhead pattern's initial point (world, m) of the base nearest `world`; NaN without the autopilot's bases.
    #[func]
    fn ap_overhead_initial(&self, world: Vector3) -> Vector3 {
        let (ox, oy) = self.origin;
        let near = Vec3::new(world.x as f64 - ox, world.y as f64 - oy, world.z as f64);
        match self.ap.as_ref().and_then(|ap| ap.overhead_initial(near)) {
            Some(p) => Vector3::new((p[0] + ox) as f32, (p[1] + oy) as f32, p[2] as f32),
            None => Vector3::new(f32::NAN, f32::NAN, f32::NAN),
        }
    }

    /// The landing pattern's step (`Autopilot::phase`: 3 the initial, 4 the break, 7 the downwind, 11 the turn to
    /// final, 13 the final, 14 StopPlane), −1 outside the landing.
    #[func]
    fn ap_landing_step(&self) -> i64 {
        match self.ap.as_ref() {
            Some(ap) if ap.stage().starts_with("landing") => ap.phase().map_or(-1, |p| p as i64),
            _ => -1,
        }
    }

    /// Terrain height for the control loops from the Rust height field (terrain_view.gd `scene_ground`: the terrain
    /// plus the scenery's roofs and trees, under the scene position with the `ap_setup` origin), −1e9 where no node is
    /// loaded until `ap_set_ground_fallback`; `holders` the terrain instances whose nodes answer (terrain.gd
    /// `holders`). `check` (IAF_AI_CHECK; an invalid one: none) is the old callable, answered beside it and compared.
    #[func]
    fn ap_set_ground_field(&mut self, holders: PackedInt64Array, check: Callable) {
        self.ground_field = Some(-1.0e9);
        self.ground_holders = holders;
        self.ground_check = check.is_valid().then_some(check);
    }

    /// The field's ground where no node is loaded (an AI jet's last ground, ai_flights.gd `p.ground`).
    #[func]
    fn ap_set_ground_fallback(&mut self, h: f64) {
        if self.ground_field.is_some() {
            self.ground_field = Some(h);
        }
    }

    /// IAF_AI_CHECK: the ground answers compared by `ap_set_ground_field`'s check, and how many differed.
    #[func]
    fn ground_check_counts() -> PackedInt64Array {
        use std::sync::atomic::Ordering::Relaxed;
        PackedInt64Array::from([GROUND_CHECKS[0].load(Relaxed) as i64, GROUND_CHECKS[1].load(Relaxed) as i64])
    }

    /// The formation's route: [X, Y, alt, T, action] per waypoint (world coordinates, T = arrival time s).
    #[func]
    fn ap_set_route(&mut self, flat: PackedFloat64Array) {
        let (ox, oy) = self.origin;
        if let Some(ap) = &mut self.ap {
            ap.route = flat
                .as_slice()
                .as_chunks::<5>()
                .0
                .iter()
                .map(|w| Waypoint { x: w[0] - ox, y: w[1] - oy, z: w[2], t: w[3], action: w[4] as i32 })
                .collect();
        }
    }

    /// The mission editor's "takes off" rule: a take-off held by wp0's late planned time starts now (ours).
    #[func]
    fn ap_release_takeoff(&mut self, now: f64) {
        if let Some(ap) = &mut self.ap {
            ap.release_takeoff(now);
        }
    }

    /// `setMode` (docs/ai.md §5, §8.1); an identical mode is ignored.
    #[func]
    fn ap_set_mode(&mut self, mode: i64, _now: f64) {
        if let (Some(ap), Some(ac)) = (&mut self.ap, &mut self.aircraft) {
            ap.set_mode(ac, mode.clamp(0, 255) as u8);
        }
    }

    /// An AI pilot's setMode with its argument (`Autopilot::set_mode_arg`; `arg` the unit id of its target, leader or
    /// own unit, -1 none): false when it was ignored (the same mode and argument; true without an autopilot).
    #[func]
    fn ap_set_mode_arg(&mut self, mode: i64, arg: i64) -> bool {
        match (&mut self.ap, &mut self.aircraft) {
            (Some(ap), Some(ac)) => ap.set_mode_arg(ac, mode.clamp(0, 255) as u8, arg),
            _ => true,
        }
    }

    #[func]
    fn ap_mode(&self) -> i64 {
        self.ap.as_ref().map_or(0, |ap| ap.mode() as i64)
    }

    /// Runs the control loop's tick when due (call before `step`). Returns the commands the tick posted (keys
    /// stick_x / stick_y (pull +), throttle, rudder, gear_down, flaps, brakes, ap_key; absent = not posted), which
    /// the player's host mirrors on its levers (docs/autopilot.md).
    #[func]
    fn ap_step(&mut self, _now: f64) -> VarDictionary {
        let mut d = VarDictionary::new();
        let (Some(ap), Some(ac)) = (&mut self.ap, &mut self.aircraft) else { return d };
        let (field, check, holders) = (self.ground_field, self.ground_check.clone(), self.ground_holders.clone());
        let origin = Vector2::new(self.origin.0 as f32, self.origin.1 as f32);
        let g = move |x: f64, y: f64| -> f32 {
            let p = Vector3::new(x as f32, 0.0, -y as f32);
            let call = |f: &Callable| f.call(&[p.to_variant()]).try_to::<f32>().unwrap_or(-1.0e9);
            match field {
                Some(fallback) => {
                    let at = crate::heights::scene_ground(p.x, p.y, p.z, origin, holders.as_slice());
                    let h = at.unwrap_or(fallback) as f32;
                    if let Some(c) = &check {
                        ground_check(h, call(c), p);
                    }
                    h
                }
                None => 0.0,
            }
        };
        let o = ap.step(ac, &g);
        if o.release {
            d.set("release", true);
        }
        if let Some((y, x)) = o.stick {
            d.set("stick_x", x);
            d.set("stick_y", -y);
        }
        if let Some(t) = o.thr {
            d.set("throttle", t);
        }
        if let Some(r) = o.rudder {
            d.set("rudder", r);
        }
        if let Some(g) = o.gear {
            d.set("gear_down", g);
        }
        if let Some(f) = o.flaps {
            d.set("flaps", f);
        }
        if let Some(b) = o.brakes {
            d.set("brakes", b);
        }
        if o.ap_key {
            d.set("ap_key", true);
        }
        d
    }

    /// The player's autopilot (FM motion 0xf, `5a1e40`): 0 off, 1 level, 2 NAV to route waypoint `wp` (GoHome and
    /// the landing when its action is 7). Needs `ap_setup` and the route.
    #[func]
    fn ap_player_mode(&mut self, mode: i64, wp: i64) {
        if let (Some(ap), Some(ac)) = (&mut self.ap, &mut self.aircraft) {
            ap.player_mode(ac, mode.clamp(0, 2) as u8, wp.max(0) as usize);
        }
    }

    /// The player's autopilot switch (`iaf_flight::player_ap`, docs/autopilot.md §2): `mode` (0 off, 1 level, 2 NAV)
    /// set, the AP lamp lit unless off, and its loop started on route waypoint `wp` (`ap_player_mode`).
    #[func]
    fn ap_engage(&mut self, mode: i64, wp: i64) {
        self.pap.engage(PlayerAp::from_index(mode));
        self.ap_player_mode(self.pap.mode as i64, wp);
    }

    /// The A key (GEV 0x10; the caller refuses it while the autopilot is damaged): the next mode (off on the ground)
    /// and its loop on route waypoint `wp`. True when the throttle re-syncs (the mode went off).
    #[func]
    fn ap_key(&mut self, wp: i64) -> bool {
        let on_ground = self.aircraft.as_ref().is_some_and(|ac| ac.state().on_ground);
        let (mode, resync) = self.pap.key(on_ground);
        self.ap_player_mode(mode as i64, wp);
        resync
    }

    /// A stick event `v` (±1 = ±100): 0 dropped (the autopilot keeps the stick), 1 it reaches the jet, 2 it reaches
    /// the jet and the autopilot went off with a throttle re-sync (`player_ap::Stick`).
    #[func]
    fn ap_stick(&mut self, v: Vector2) -> i64 {
        match self.pap.stick(v.x.into(), v.y.into()) {
            Stick::Drop => 0,
            Stick::Pass => 1,
            Stick::Off { resync } => {
                self.ap_player_mode(0, 0);
                if resync { 2 } else { 1 }
            }
        }
    }

    /// A rudder event `r` (±1): beyond ±51 with the AP lamp on the autopilot goes off.
    #[func]
    fn ap_rudder(&mut self, r: f64) {
        if self.pap.rudder(r) {
            self.ap_player_mode(0, 0);
        }
    }

    /// The throttle keys reach the jet: not in NAV, also with the lamp out after damage (the exe's gate).
    #[func]
    fn ap_throttle_allowed(&self) -> bool {
        self.pap.throttle_allowed()
    }

    /// Autopilot damage (system 6): the AP lamp out and the loop stopped; the mode stays.
    #[func]
    fn ap_damaged(&mut self) {
        if self.pap.damaged() {
            self.ap_player_mode(0, 0);
        }
    }

    /// The player's autopilot mode: 0 off, 1 level, 2 NAV (kept after damage and ejection, as the exe's ctl+0x974).
    #[func]
    fn ap_player(&self) -> i64 {
        self.pap.mode as i64
    }

    /// The AP lamp (indicator 8).
    #[func]
    fn ap_lamp(&self) -> bool {
        self.pap.lamp
    }

    /// The control loop the player's autopilot runs, for logs and tests ("none" when off).
    #[func]
    pub(crate) fn ap_stage(&self) -> GString {
        self.ap.as_ref().map_or("none".into(), |ap| ap.stage()).as_str().into()
    }

    /// The HUD ILS deviations in degrees (x = localizer, y = glideslope; `iaf_flight::airbase::ils`, docs/cockpit.md
    /// "ILS") from the airbases of `ap_setup`; ZERO without them.
    #[func]
    fn ils(&self) -> Vector2 {
        self.ils_deg()
    }

    /// The base whose localizer reaches the jet (`iaf_flight::airbase::localizer`), "" none.
    #[func]
    fn localizer(&self) -> GString {
        let (Some(ap), Some(ac)) = (&self.ap, &self.aircraft) else { return GString::new() };
        let p = ac.state().position;
        let b = iaf_flight::airbase::localizer(&ap.bases, [p[0] as f32, p[1] as f32, p[2] as f32]);
        b.map_or_else(GString::new, |b| b.name.as_str().into())
    }

    fn ils_deg(&self) -> Vector2 {
        let (Some(ap), Some(ac)) = (&self.ap, &self.aircraft) else { return Vector2::ZERO };
        let p = ac.state().position;
        match iaf_flight::airbase::ils(&ap.bases, [p[0] as f32, p[1] as f32, p[2] as f32]) {
            Some((loc, gs)) => Vector2::new(loc.to_degrees(), gs.to_degrees()),
            None => Vector2::ZERO,
        }
    }

    /// The current waypoint index (brain +0x88).
    #[func]
    fn ap_waypoint_index(&self) -> i64 {
        self.ap.as_ref().map_or(0, |ap| ap.wp_index as i64)
    }

    #[func]
    fn ap_set_waypoint_index(&mut self, i: i64) {
        if let Some(ap) = &mut self.ap {
            ap.wp_index = i.max(0) as usize;
        }
    }

    /// The formation leader (member 0) for the formation / taxi / take-off loops: scene position and
    /// velocity, attitude (pitch, roll, heading) in degrees; `has` false = I lead (or no formation).
    #[func]
    fn ap_set_leader(&mut self, has: bool, active: bool, pos: Vector3, vel: Vector3, attitude_deg: Vector3) {
        if let Some(ap) = &mut self.ap {
            ap.leader = has.then(|| Leader {
                pos: to_enu(pos),
                vel: to_enu(vel),
                att: [attitude_deg.x.to_radians(), attitude_deg.y.to_radians(), attitude_deg.z.to_radians()],
                active,
            });
        }
    }

    /// The combat manoeuvres' target (brain +0x70), as `ap_set_leader`; `has` false = none.
    #[func]
    fn ap_set_target(&mut self, has: bool, pos: Vector3, vel: Vector3, pitch: f64, roll: f64, heading: f64) {
        if let Some(ap) = &mut self.ap {
            ap.target = has.then(|| Leader {
                pos: to_enu(pos),
                vel: to_enu(vel),
                att: [(pitch as f32).to_radians(), (roll as f32).to_radians(), (heading as f32).to_radians()],
                active: true,
            });
        }
    }

    /// Dogchase has its nose on the aim point (condition 20 for the gun).
    #[func]
    fn ap_nose_on(&self) -> bool {
        self.ap.as_ref().is_some_and(|ap| ap.nose_on)
    }

    /// The landing's StopPlane has run (the landed handler, controller +0xe0).
    #[func]
    fn ap_landed(&self) -> bool {
        self.ap.as_ref().is_some_and(|ap| ap.landed)
    }

    /// TakeoffCL has finished above 100 m AGL (the AirborneReport, docs/radio.md §4).
    #[func]
    fn ap_airborne(&self) -> bool {
        self.ap.as_ref().is_some_and(|ap| ap.airborne)
    }

    /// Frees every airbase hangar (a new mission, `54f920`).
    #[func]
    fn ap_reset_hangars() {
        autopilot::reset_hangars();
    }

    #[func]
    fn step(&mut self, dt: f64) {
        if let Some(ac) = &mut self.aircraft {
            ac.step(dt.clamp(0.0, 0.25));
        }
    }

    /// The cockpit state the panel / HUD / MFDs draw (iaf_flight::instruments, docs/cockpit.md): speeds in kt
    /// (`tas_kt`, `ground_kt`, `ias_kt`), `vs_fpm`, `agl_ft`, `fuel_fill`, and `engines` = [THROTTLE, RPM, TEMP]
    /// left then right (6 floats). `damage`: the player's damage flags 0..24 (docs/damage.md §5), or empty.
    /// Better cockpit (ours): `engines_better` (the same 6 floats from the FM's own values,
    /// `better_engine_needles`), `engine_temp_c` (2 floats, °C), `fuel_fill_total` (fuel / capacity with tanks),
    /// `nozzle_oil` (left nozzle %, left oil psi, then right; `nozzle_and_oil`), `fuel_flow_pph` (the FM's fuel
    /// flow, lb/h: the 3D cockpit's fuel flow indicator), `engine_rpm` (0..1) and `engine_ff_pph` (lb/h), each engine's
    /// own, left then right. The F-16 3D cockpit's (`TurnSlip`, docs/cockpit.md
    /// "3D cockpit"): `yaw_rate_dps` (the body yaw rate, °/s, right +), `lateral_g` / `normal_g` (the specific force
    /// along the right wing / the body's up axis, g), `cabin_alt_ft` (`cabin_altitude_ft`), `failures` (the 6-DoF's), `hyd_ab` (systems A, B:
    /// pressure / normal, `hydraulic_systems`).
    #[func]
    fn instruments(&mut self, damage: VarArray) -> VarDictionary {
        use iaf_flight::instruments::{self, EngineDamage};
        let mut d = VarDictionary::new();
        let Some(ac) = &self.aircraft else { return d };
        let flag = |i: usize| damage.get(i).is_some_and(|v| v.booleanize());
        let engine = |e: usize| EngineDamage {
            cut_out: flag(2 + e),
            fire: flag(16 + e),
            permanent: flag(22 + e),
            afterburner: flag(8 + e),
        };
        let dmg = [engine(0), engine(1)];
        let s = ac.state();
        let i = instruments::instruments(
            &s,
            ac.ground_height(),
            ac.gear_clearance(),
            ac.internal_fuel_kg(),
            ac.fuel_capacity_kg(),
            ac.params().ias_low_speed_fix,
            dmg,
        );
        let rpm = s.rpm * 0.01;
        // A twin's engines apart (sixdof `SixDof::engines`, left then right): each gauge its own engine's RPM and
        // afterburner stage; otherwise both the one engine's.
        let twin = match self.aircraft.as_ref() {
            Some(Fm::SixDof(f)) => f.engines(),
            _ => Vec::new(),
        };
        let (rpms, abs) = match twin.as_slice() {
            [l, r] => {
                ([l.rpm as f32 * 0.01, r.rpm as f32 * 0.01], [ab_stage(l.power), ab_stage(r.power)].map(|a| a as u8))
            }
            _ => ([rpm; 2], [s.afterburner; 2]),
        };
        // The F-15s' emergencies drive an engine's temperature and oil pressure (`engines()`'s order: left, right).
        let six = match self.aircraft.as_ref() {
            Some(Fm::SixDof(f)) if f.twin_split() => Some(f),
            _ => None,
        };
        self.temps.forced = match self.aircraft.as_ref() {
            Some(Fm::SixDof(f)) if f.twin_split() => [1, 0].map(|k| f.forced_ftit_c(k)),
            // The one engine's gauge is both.
            Some(Fm::SixDof(f)) => [f.forced_ftit_c(0); 2],
            _ => [None; 2],
        };
        let temps = self.temps.update_each(s.time, rpms, abs, dmg);
        let better: Vec<f32> =
            (0..2).flat_map(|e| instruments::better_engine_needles(rpms[e], abs[e], temps[e], dmg[e])).collect();
        d.set("engines_better", &PackedFloat32Array::from(better.as_slice()));
        d.set("engine_temp_c", &PackedFloat32Array::from(temps.as_slice()));
        let no: Vec<f32> = (0..2)
            .flat_map(|e| {
                let [noz, oil] = instruments::nozzle_and_oil(better[3 * e + 1], abs[e], s.gear <= 0.0, dmg[e]);
                [noz, six.map_or(oil, |f| f.oil_psi(1 - e, oil))]
            })
            .collect();
        // In SEC the nozzle closes to its minimum (sixdof twin.rs `SEC_NOZZLE`).
        let single_sec = matches!(self.aircraft.as_ref(), Some(Fm::SixDof(f)) if f.engine_sec());
        d.set("engine_sec", single_sec);
        let sec = |e: usize| twin.get(e).map_or(single_sec, |v| v.sec);
        let target = [0, 1].map(|e| if sec(e) { iaf_flight::sixdof::twin::SEC_NOZZLE } else { no[2 * e] });
        let noz = self.nozzle.update(s.time, target);
        d.set("nozzle_oil", &PackedFloat32Array::from(&[noz[0], no[1], noz[1], no[3]][..]));
        d.set("fuel_fill_total", i.fuel_fill_total);
        let flow = ac.fuel_flow() * 3600.0 / 0.45359;
        d.set("fuel_flow_pph", flow);
        // Each engine's own RPM (0..1) and fuel flow, left then right; both the one engine's on a jet not a twin.
        let flows = match twin.as_slice() {
            [l, r] => [l.fuel_flow_pph as f32, r.fuel_flow_pph as f32],
            _ => [flow; 2],
        };
        d.set("engine_rpm", &PackedFloat32Array::from(&rpms[..]));
        d.set("engine_ff_pph", &PackedFloat32Array::from(&flows[..]));
        let v = Vec3::new(s.velocity[0] as f64, s.velocity[1] as f64, s.velocity[2] as f64);
        self.turn_slip.update(s.time, v, s.forward, s.right, s.up);
        d.set("yaw_rate_dps", self.turn_slip.yaw_rate_dps);
        d.set("lateral_g", self.turn_slip.lateral_g);
        d.set("normal_g", self.turn_slip.normal_g);
        // A jet's ECS keeps its own cabin (AIR SOURCE OFF depressurises it); without one the schedule.
        let cabin = match self.aircraft.as_ref() {
            Some(Fm::SixDof(f)) => f.ecs().map(|e| e.cabin_ft as f32),
            _ => None,
        };
        d.set("cabin_alt_ft", cabin.unwrap_or_else(|| instruments::cabin_altitude_ft(s.position[2] as f32 * 3.281)));
        // A lesson's failed hydraulic system reads zero (sixdof/failures.rs).
        let mut hyd = instruments::hydraulic_systems(rpm, flag(18));
        if let Some(Fm::SixDof(f)) = self.aircraft.as_ref() {
            for (p, ok) in hyd.iter_mut().zip(f.failures.hyd_ok()) {
                *p = if ok { *p } else { 0.0 };
            }
        }
        // A twin: PC1, PC2 and the utility system, each its own pumps' (sixdof twin.rs `Hydraulics`), of 3,000 psi.
        let hyd: Vec<f32> = match self.aircraft.as_ref() {
            Some(Fm::SixDof(f)) if f.twin_split() => {
                let h = f.twin_sys.hyd;
                [h.pc1, h.pc2, h.utl].iter().map(|p| p / iaf_flight::sixdof::twin::PC_PSI).collect()
            }
            _ => hyd.to_vec(),
        };
        d.set("hyd_ab", &PackedFloat32Array::from(hyd.as_slice()));
        if twin.len() == 2 {
            // Each engine's FTIT for the F-15I's voice warnings (OVERTEMP).
            d.set("ftit_c", &PackedFloat32Array::from(&temps[..]));
            // The engine monitor display's readouts (iaf_avionics::emd), left then right: [[RPM, TEMP, FF, OIL] text,
            // the nozzle 0-1 or -1 blank]; [] without its power (the ground power switch 1 bus, or the JFS generator
            // during a start: TO p. 1-13 shows RPM and TEMP then; the JFS generator as their source is inferred); all of
            // them with the main buses up (a generator or external power), else RPM and TEMP only.
            let power = match self.aircraft.as_ref() {
                Some(Fm::SixDof(f)) => Some(f.twin_sys.power),
                _ => None,
            };
            let emd: VarArray = match power {
                Some(p) if p.gps1 || p.jfs_gen => (0..2)
                    .map(|e| {
                        let v = &twin[e];
                        let r = iaf_avionics::emd::readout(
                            &iaf_avionics::emd::Engine {
                                rpm: v.rpm as f32,
                                ftit_c: temps[e],
                                fuel_flow_pph: v.fuel_flow_pph as f32,
                                nozzle_pct: noz[e],
                                oil_psi: no[2 * e + 1],
                            },
                            p.main,
                        );
                        let text: PackedStringArray = r.text.iter().map(GString::from).collect();
                        varray![&text, r.nozzle.unwrap_or(-1.0)].to_variant()
                    })
                    .collect(),
                _ => VarArray::new(),
            };
            d.set("emd", &emd);
        }
        // The lesson's failures for the cockpit's lamps and lists (cockpit.gd `failure_flags`); none on the original.
        let failures = self.failures();
        if !failures.is_empty() {
            d.set("failures", &failures);
        }
        d.set("tas_kt", i.tas_kt);
        d.set("ground_kt", i.ground_kt);
        d.set("ias_kt", i.ias_kt);
        d.set("vs_fpm", i.vs_fpm);
        // The F-15s' failed air data, INS and central computer (sixdof emergencies.rs): what the instruments show, the
        // F-15C's main airspeed indicator and altimeter apart from the standby ones.
        let alt_ft = s.position[2] as f32 * 3.28084;
        let six = match self.aircraft.as_ref() {
            Some(Fm::SixDof(f)) if f.twin_split() => Some(f),
            _ => None,
        };
        let air = six.and_then(|f| f.air_shown());
        if let Some(a) = air {
            d.set("ias_kt", a.cas_kt);
            d.set("mach", a.mach);
            d.set("vs_fpm", a.vs_fpm);
        }
        d.set("main_ias_kt", air.map_or(i.ias_kt, |a| a.main_cas_kt));
        d.set("main_alt_ft", air.map_or(alt_ft, |a| a.main_alt_ft));
        d.set("adc_out", air.is_some_and(|a| a.adc));
        d.set("ins_out", six.is_some_and(|f| f.failures.em.ins));
        d.set("cc_failed", six.is_some_and(|f| f.cc_failed()));
        d.set("agl_ft", i.agl_ft);
        d.set("fuel_fill", i.fuel_fill);
        d.set("engines", &PackedFloat32Array::from(i.engines.concat().as_slice()));
        d
    }

    /// Ours, the "Better cockpit" values (iaf_flight::instruments, docs/cockpit.md "Better cockpit"): `aoa_index`
    /// (0 no indexer, 1 slow, 2 on speed, 3 fast), the lamps `flcs`, `to_ldg_config` and `ar_nws`; the MiG gauges
    /// `fuel_l` / `fuel_l_total` (litres), `radalt_m` / `radalt_valid` / `radalt_danger`, `hyd` (kgf/cm²),
    /// `pnp_bars` (the ПНП's К / Г bars, −1..1) and `g_max` (the max-g memory). `damage`: as `instruments`.
    #[func]
    fn better_instruments(&mut self, damage: VarArray) -> VarDictionary {
        use iaf_flight::instruments;
        let mut d = VarDictionary::new();
        let Some(ac) = &self.aircraft else { return d };
        let s = ac.state();
        let flags: Vec<bool> = damage.iter_shared().map(|v| v.booleanize()).collect();
        let i = instruments::instruments(
            &s,
            ac.ground_height(),
            ac.gear_clearance(),
            ac.internal_fuel_kg(),
            ac.fuel_capacity_kg(),
            ac.params().ias_low_speed_fix,
            Default::default(),
        );
        let w = instruments::warnings(s.on_ground, s.position[2] as f32 * 3.281, i.ias_kt, i.vs_fpm, s.gear, &flags);
        d.set("aoa_index", instruments::aoa_indexer(ac.params().type_code, ac.indicated_aoa()) as i64);
        d.set("flcs", w.flcs);
        d.set("to_ldg_config", w.to_ldg_config);
        d.set("ar_nws", w.ar_nws);
        // The MiG gauges (docs/mig-cockpits.md §4): the litre fuel gauge, without / with the tanks.
        d.set("fuel_l", instruments::fuel_litres(s.fuel_kg, ac.internal_fuel_kg(), false));
        d.set("fuel_l_total", instruments::fuel_litres(s.fuel_kg, ac.internal_fuel_kg(), true));
        let (radalt_m, radalt_valid) = instruments::radar_altimeter(i.agl_ft, s.roll.to_degrees());
        d.set("radalt_m", radalt_m);
        d.set("radalt_valid", radalt_valid);
        d.set("radalt_danger", instruments::radar_alt_danger(radalt_m, radalt_valid));
        d.set("hyd", instruments::hydraulic_pressure(s.rpm * 0.01, flags.get(18).copied().unwrap_or(false)));
        let ils = self.ils_deg();
        let [k, g] = instruments::pnp_bars(ils.x, ils.y);
        d.set("pnp_bars", Vector2::new(k, g));
        self.g_max = instruments::g_memory(self.g_max, s.g, s.on_ground);
        d.set("g_max", self.g_max);
        d
    }

    /// Current state for the renderer and instruments.
    #[func]
    fn state(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        let Some(ac) = &self.aircraft else { return d };
        let s = ac.state();
        let v = s.velocity;
        d.set("position", to_godot(s.position));
        d.set("velocity", to_godot(Vec3::new(v[0] as f64, v[1] as f64, v[2] as f64)));
        d.set("forward", to_godot(s.forward));
        d.set("right", to_godot(s.right));
        d.set("up", to_godot(s.up));
        d.set("speed", s.speed);
        d.set("speed_kt", s.speed * 1.943844);
        d.set("mach", s.mach);
        // Calibrated airspeed (ISA, no position error): the real gear limit's measure (`player_damage.gd`).
        d.set("cas_kt", iaf_flight::atmosphere::cas(s.speed, s.position[2] as f32) * 1.943844);
        d.set("alt_ft", s.position[2] as f32 * 3.28084);
        d.set("vs_fpm", v[2] * 196.85);
        d.set("pitch", s.pitch.to_degrees());
        d.set("roll", s.roll.to_degrees());
        d.set("heading", s.heading.to_degrees());
        if let Some(t) = ac.tef_deg() {
            d.set("tef", t); // the 6-DoF's trailing-edge flaps, deg down (the flaperons' droop)
        }
        d.set("aoa", ac.indicated_aoa()); // the cockpit's AoA: the 6-DoF's probe (modern-iaf/docs/cockpit.md §5.4)
        d.set("g", s.g);
        d.set("g_limit", ac.params().max_g_m1 + 1.0); // the flight data's MaxG (the F-15I row's +8.1)
        d.set("rpm", s.rpm / 100.0);
        d.set("throttle", s.throttle);
        d.set("afterburner", s.afterburner as i64);
        d.set("fuel_lbs", s.fuel_kg / 0.45359);
        d.set("mass_kg", s.mass_kg);
        d.set("internal_fuel_kg", ac.internal_fuel_kg());
        d.set("stalled", s.stalled);
        d.set("buffet", s.buffet);
        // The F-15s' buffet at high angle of attack, 0…1 (the stores' over it), which shakes the cockpit's view.
        d.set("buffet_level", ac.buffet_level());
        d.set("drag_x", s.drag_x);
        d.set("over_g", s.over_g);
        d.set("on_ground", s.on_ground);
        d.set("spinning", s.spinning);
        d.set("gear", s.gear);
        d.set("crashed", s.crashed.is_some());
        d.set("crash_reason", s.crashed.map_or("", |c| c.name()));
        // Successful gear-down touchdowns so far: the mission's landed handler fires on each (v1.1).
        d.set("landings", s.landings as i64);
        // Of them, the hard ones (past the gear's design sink speed): the game damages the gear (docs/damage.md §5.2).
        d.set("hard_landings", s.hard_landings as i64);
        // The 6-DoF's limits (modern-iaf/docs/flight-model.md §9.20): the structure 0 sound … 3 failed, the gear past
        // its speed, the burst tyres, the brakes' heat and the c.g.
        if let Some(l) = ac.limits() {
            d.set("structure", l.structure as i64);
            d.set("over_g_count", l.over_g as i64);
            d.set("over_speed_count", l.over_speed as i64);
            d.set("gear_overspeed", l.gear_overspeed);
            d.set("tyres_burst", l.tyres_burst as i64);
            d.set("brakes_left", l.brakes_left);
            // Each main wheel [left, right]: its brake's energy (million ft-lb), hot, on fire.
            d.set("brake_energy", &varray![l.brake_energy[0], l.brake_energy[1]]);
            d.set("brake_hot", &varray![l.brake_hot[0], l.brake_hot[1]]);
            d.set("wheel_fire", &varray![l.wheel_fire[0], l.wheel_fire[1]]);
            d.set("xcg", l.xcg);
            d.set("cg_aft", l.cg_aft);
        }
        // The "Tornado" map-edge push-back and the EndWorld.wav count (docs/flight-model.md §15.5a).
        d.set("tornado", s.tornado);
        d.set("end_worlds", s.end_worlds as i64);
        d.set("time", s.time);
        d.set("alpha", s.alpha);
        d.set("beta", s.beta);
        // The pilot's controls as the flight model holds them (the part animation reads these).
        let c = ac.controls();
        // The stick the FM holds: on the ground a pedal event sets x = pedal, y = 0 (v1.1 59f5a0).
        let (sx, sy) = ac.stick();
        d.set("stick_x", sx);
        d.set("stick_y", sy);
        // Ours: the roll trim, and the stick the roll command takes in the air (stick + trim; the ailerons show it).
        d.set("roll_trim", ac.roll_trim());
        d.set("roll_stick", if s.on_ground { sx } else { ac.roll_stick() });
        d.set("rudder", c.rudder);
        d.set("flaps", c.flaps);
        d.set("gear_down", c.gear_down);
        d.set("brakes", c.brakes);
        d.set("engine_on", ac.engine_on());
        // The 6-DoF's ground start (modern-iaf/docs/training.md §7): power 0 none / 1 battery / 2 displays up, the
        // avionics up, each system up, the sequence's step. Absent for the original model (readers default to 2, true).
        if ac.original_ref().is_none() {
            d.set("power", ac.power() as i64);
            d.set("avionics", ac.avionics());
            // The F-16's per-system power switches each up (modern-iaf/docs/cockpit.md §5.2): name -> bool.
            let mut sys = VarDictionary::new();
            for n in iaf_flight::sixdof::start::SYSTEMS {
                sys.set(n, ac.system(n));
            }
            d.set("systems", &sys.to_variant());
            d.set("start_phase", ac.start_phase());
            // A twin's engines apart, left then right (the F-15's sounds, modern-iaf/docs/sound.md §1.4): each one's
            // start phase and RPM (0..1).
            if let Fm::SixDof(f) = ac
                && let [l, r] = f.engines().as_slice()
            {
                d.set("twin_phase", &PackedStringArray::from(&[GString::from(l.phase), GString::from(r.phase)][..]));
                d.set("twin_rpm", &PackedFloat32Array::from(&[(l.rpm / 100.0) as f32, (r.rpm / 100.0) as f32][..]));
                // Each one's afterburner stage, 0..2.
                d.set("twin_ab", &PackedInt32Array::from(&[ab_stage(l.power), ab_stage(r.power)][..]));
            }
            // The RPM the throttle goes to idle at in the start (0..1): the F-15I's 18 %, the F-16s' 20 %.
            d.set("lightoff_rpm", ac.lightoff_rpm() / 100.0);
        }
        d.set("vortex", ac.vortex());
        // The other aircraft's wakes here: the air's speed (m/s) and the roll rate it gives the wing (deg/s).
        if let Fm::SixDof(f) = ac {
            let w = f.wake();
            d.set("wake", Vector2::new(w.wind.length() as f32, w.roll.to_degrees() as f32));
        }
        // A twin in the air on its emergency generator alone, both main generators off line (TO 1F-15E-1 p. 3-23).
        if let Fm::SixDof(f) = ac {
            let p = f.twin_sys.power;
            d.set("emer_gen_only", f.twin_split() && p.emer_gen && !p.main && !s.on_ground);
        }
        // Which model flies (iaf_flight::fm::Fm): "original" or "6dof".
        d.set("model", if ac.original_ref().is_some() { "original" } else { "6dof" });
        d
    }
}
