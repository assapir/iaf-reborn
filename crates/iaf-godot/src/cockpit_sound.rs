//! `IafCockpitSound`: Modern IAF's cockpit sound model (`iaf_flight::cockpit_sound`, modern-iaf/docs/sound.md §1.9) for
//! `shared/audio/sound_buses.gd`.

use crate::world::{get, num};
use godot::prelude::*;
use iaf_flight::cockpit_sound::{self, Class};
use iaf_flight::ows::{self, Warnings};
use iaf_flight::sound_rules::{self, Sounds};

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct IafCockpitSound {}

#[godot_api]
impl IafCockpitSound {
    /// The class of a sound table row: "inside", "engine", "airframe", "weapons" or "world".
    #[func]
    fn class_of(code: GString, sub: GString) -> GString {
        cockpit_sound::class_of(&code.to_string(), &sub.to_string()).name().into()
    }

    /// The class's level in the cockpit, dB (0 for an unknown name).
    #[func]
    fn gain_db(class: GString) -> f64 {
        Class::from_name(&class.to_string()).map_or(0.0, cockpit_sound::gain_db)
    }

    /// The sound key-table command `command` makes as the hand works its cockpit control ("" none):
    /// `iaf_flight::cockpit_sound::switch_sound`.
    #[func]
    fn switch_sound(command: i32) -> GString {
        cockpit_sound::switch_sound(command).into()
    }

    /// The cutoff of the 12 dB per octave low-pass (resonance 0.5) an outside class goes through, Hz.
    #[func]
    fn lowpass_hz(class: GString) -> f64 {
        cockpit_sound::lowpass_hz(Class::from_name(&class.to_string()).unwrap_or(Class::World))
    }
}

/// `IafFlightSounds`: the flight sounds' per-frame rules (`iaf_flight::sound_rules`) for `shared/audio/flight_sounds.gd`,
/// which keeps the players and applies what these return.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct IafFlightSounds {
    s: Sounds,
    /// The F-15I's OWS and warning tones (`iaf_flight::ows`).
    warnings: Warnings,
}

#[godot_api]
impl IafFlightSounds {
    /// Modern IAF: the launch sound's sub code and the seconds until the motor lights (`sound_rules::launch`).
    #[func]
    fn launch(name: GString, shoulder: bool, ejected: bool) -> VarArray {
        let (sub, lit) = sound_rules::launch(&name.to_string(), shoulder, ejected);
        varray![sub, lit]
    }

    /// Modern IAF: the burst's sound by the weapon's `power` (`sound_rules::burst`).
    #[func]
    fn burst(power: f64) -> GString {
        sound_rules::burst(power).into()
    }

    /// The F-15I's OWS maximum allowable g at gross weight `weight_lb` and Mach `mach` (`iaf_flight::ows`).
    #[func]
    fn allowable_g(weight_lb: f64, mach: f64) -> f64 {
        ows::allowable_g(weight_lb, mach)
    }

    /// The same with the stores: `types` the nine pylon stations', unit stations 1–9, each its store's weapon type (0
    /// empty): a bomb, guided bomb, tank or pod (`ows::station_kinds`) hangs on its lugs, the rest (missiles) on a rail
    /// (`ows::Config::of`).
    #[func]
    fn allowable_g_stores(weight_lb: f64, mach: f64, types: PackedInt32Array) -> f64 {
        ows::allowable_g_with(weight_lb, mach, ows::Config::of(&ows::station_kinds(types.as_slice())))
    }

    /// The F-15I's warnings this frame (`iaf_flight::ows`): `i` {g, allowable_g, alpha_deg, yaw_rate_dps, gear_down,
    /// airborne, agl_ft (absent: no radar height), law_ft (absent: LAW off), voice_busy, dt; the voice calls' lights
    /// eng_fire_l / _r, amad_fire, burn_thru_l / _r, obstacle, tf_fail, fuel_low, xfer_pump, bingo, ftit_c [left,
    /// right]; power, jfs, silence, f15c (the F-15C's set)}. Returns {hz, rate (beeps a second, 0 steady; hz 0: no
    /// tone), call (the clip's VOC_BBETTY sub code, "" none), hush (VW SILENCE: stop the call playing)}.
    #[func]
    fn f15_warnings(&mut self, i: VarDictionary) -> VarDictionary {
        let f = |k: &str| num(&i, k).unwrap_or_default();
        let b = |k: &str| get::<bool>(&i, k).unwrap_or(false);
        let o = self.warnings.step(&ows::In {
            g: f("g"),
            allowable_g: f("allowable_g"),
            alpha_deg: f("alpha_deg"),
            yaw_rate_dps: f("yaw_rate_dps"),
            gear_down: b("gear_down"),
            airborne: b("airborne"),
            agl_ft: num(&i, "agl_ft"),
            law: num(&i, "law_ft"),
            voice_busy: b("voice_busy"),
            lights: ows::Lights {
                fire: [b("eng_fire_l"), b("eng_fire_r")],
                amad_fire: b("amad_fire"),
                burn_thru: [b("burn_thru_l"), b("burn_thru_r")],
                obstacle: b("obstacle"),
                tf_fail: b("tf_fail"),
                fuel_low: b("fuel_low"),
                xfer_pump: b("xfer_pump"),
                bingo: b("bingo"),
                ftit_c: get::<PackedFloat32Array>(&i, "ftit_c")
                    .map_or([0.0; 2], |t| [0, 1].map(|e| t.get(e).unwrap_or_default() as f64)),
            },
            power: b("power"),
            jfs: b("jfs"),
            silence: b("silence"),
            tf_auto: b("tf_auto"),
            f15c: b("f15c"),
            dt: f("dt"),
        });
        let (hz, rate) = o.tone.unwrap_or((0.0, 0.0));
        let call = o.call.map_or("", ows::Call::sub);
        vdict! { "hz" => hz, "rate" => rate, "call" => call, "hush" => o.hush, "hushed" => o.hushed, "bell" => o.bell }
    }

    /// The LANTIRN's bell, 16-bit mono samples at `rate` a second (`ows::bell`).
    #[func]
    fn bell(rate: f64) -> PackedByteArray {
        ows::bell(rate).iter().flat_map(|v| v.to_le_bytes()).collect()
    }

    /// The F-15E's gear warning tone, Hz (`ows::GEAR_HZ`).
    #[func]
    fn gear_hz() -> f64 {
        ows::GEAR_HZ
    }

    /// The jet carries the Betty voice warnings.
    #[func]
    fn set_betty(&mut self, on: bool) {
        self.s.betty = on;
    }

    /// The engine rule: afterburner `stage`, `rpm`, `core` (Modern IAF's dry loop), `real` (Extras' afterburner
    /// sound), `playing` the players now (bit 1 the engine's, 2 the tail's). Returns `iaf_flight::sound_rules::ENGINE_*` bits: 1 the row
    /// changed (no restart), 2 restart, 4 at the tail's position, 8 start the tail, 16 SFX_AB_LIGHT.
    #[func]
    fn engine(&mut self, stage: i64, rpm: f64, core: bool, real: bool, playing: i64, dt: f64) -> i64 {
        self.s.engine(stage, rpm, (core, real), (playing & 1 != 0, playing & 2 != 0), dt)
    }

    /// The engine slot's row code ("" none).
    #[func]
    fn code(&self) -> GString {
        self.s.code.name().into()
    }

    #[func]
    fn pitch(&self) -> f64 {
        self.s.pitch
    }

    /// The engine loop's ramp gain this frame.
    #[func]
    fn gain(&self) -> f64 {
        self.s.gain
    }

    /// The tail's gain now (its start gain at the start).
    #[func]
    fn tail_level(&self) -> f64 {
        self.s.tail_level()
    }

    /// One frame of the playing tail: its gain, or -1 when its fade is over (stop it).
    #[func]
    fn tail(&mut self, dt: f64) -> f64 {
        self.s.tail(dt).unwrap_or(-1.0)
    }

    #[func]
    fn engine_stop(&mut self) {
        self.s.engine_stop();
    }

    #[func]
    fn crash(&mut self) {
        self.s.crash();
    }

    /// True once when the start's "accel" phase begins (the light-off's thump).
    #[func]
    fn jfs_light(&mut self, phase: GString) -> bool {
        self.s.jfs_light(&phase.to_string())
    }

    /// The JFS whine's spool, 0..1.
    #[func]
    fn jfs(&mut self, phase: GString, rpm: f64, dt: f64) -> f64 {
        self.s.jfs(&phase.to_string(), rpm, dt)
    }

    /// A twin's light-off: true once when engine `i`'s (0 left, 1 right) start's "accel" phase begins.
    #[func]
    fn twin_light(&mut self, i: i64, phase: GString) -> bool {
        self.s.twin_light(i.clamp(0, 1) as usize, &phase.to_string())
    }

    /// The F-15's one JFS from the engines' start phases (left, right) and whether it `runs`
    /// (IafFlight.twin_power `jfs_gen`): (spool 0..1, pitch factor, 1 free-running).
    #[func]
    fn jfs_twin(&mut self, left: GString, right: GString, runs: bool, dt: f64) -> Vector2 {
        let (spin, pitch) = self.s.jfs_twin([&left.to_string(), &right.to_string()], runs, dt);
        Vector2::new(spin as f32, pitch as f32)
    }

    /// The wind loop's share of its row's level, -1 below its speed (stop it).
    #[func]
    fn wind(kcas: f64) -> f64 {
        sound_rules::wind(kcas).unwrap_or(-1.0)
    }

    #[func]
    fn aoa(drag_x: f64, airborne: bool) -> bool {
        sound_rules::aoa(drag_x, airborne)
    }

    /// 1 SFX_TOUCHDOWN, 2 SFX_SCREECH, 0 none.
    #[func]
    fn touchdown(gear: f64, on_runway: bool) -> i64 {
        sound_rules::touchdown(gear, on_runway)
    }

    #[func]
    fn pull_up(h_ft: f64, gear_down: bool, pitch_deg: f64, hud_mode: i64) -> bool {
        sound_rules::pull_up(h_ft, gear_down, pitch_deg, hud_mode)
    }

    /// The levers' sounds: bits 1 gear, 2 flaps, 4 air brake toggle, 8 touchdown.
    #[func]
    fn levers(&mut self, gear_down: bool, flaps: f64, flaps_state: i64, brakes: bool, airborne: bool) -> i64 {
        self.s.levers(gear_down, flaps, flaps_state, brakes, airborne)
    }

    /// The original's height and dive calls: bits 1 BTY_ALT, 2 BTY_PULL_UP.
    #[func]
    fn altitude(&mut self, low: bool, h_ft: f64, gear_down: bool, now: f64, pitch: f64, mode: i64) -> i64 {
        self.s.altitude(low, h_ft, gear_down, now, pitch, mode)
    }

    /// The Real HUD's calls: bits 1 BTY_ALT, 2 the GAAF's "Pull up".
    #[func]
    fn real_warning(&mut self, alow: bool, gaaf: bool, now: f64) -> i64 {
        self.s.real_warning(alow, gaaf, now)
    }

    #[func]
    fn warn_reset(&mut self) {
        self.s.warn_reset();
    }

    /// The Real "Altitude" call's timer (< 0 off) and its WARN RESET.
    #[func]
    fn set_alt(&mut self, timer: f64, reset: bool) {
        self.s.set_alt(timer, reset);
    }

    #[func]
    fn alt_reset(&self) -> bool {
        self.s.alt_reset()
    }

    /// Betty "fuel" now.
    #[func]
    fn fuel(&mut self, lbs: f64) -> bool {
        self.s.fuel(lbs)
    }
}
