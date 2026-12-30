//! The flight sounds' per-frame rules (`shared/audio/flight_sounds.gd`, docs/sound.md): the engine loop's code, pitch
//! and gain (FUN_004c3e00; Extras' afterburner rise and cut, Modern IAF's dry loop by the RPM), the swapped-out loop's
//! fade, the JFS whine's spool, the wind's level, the lever sounds, the AoA tone, the Betty calls' timers
//! (FUN_0044fe30, MCockpitSoundEvent), the fuel calls (FUN_0045aa80) and the touchdown (FUN_005bb9f0). The players
//! stay in Godot: these return what to play, stop, or set.

const PITCH_INTR_PERCENT: f64 = 0.25;
const PITCH_INTR_SHIFT: f64 = 0.5;
const AB1_PITCH: f64 = 0.8;
const AB2_PITCH: f64 = 1.2;
/// The burner's rise after the light-off and the cut's fade, s; the rise's floor, dB under the row's level.
pub const AB_RISE: f64 = 1.5;
pub const AB_CUT: f64 = 1.3;
const AB_FLOOR_DB: f64 = -12.0;
const DRY_IDLE_RPM: f64 = 0.6;
const DRY_MIL_PITCH: f64 = 1.3;
const DRY_MIN_PITCH: f64 = 0.3;
const DRY_IDLE_DB: f64 = -6.0;
const JFS_SPOOL: f64 = 10.0;
const JFS_STOP: f64 = 3.0;
const JFS_OFF_RPM: f64 = 0.52;
const JFS_PHASES: [&str; 4] = ["starter", "crank", "light-off", "accel"];
/// The F-15's JFS coupled to an engine: its whine 8 % over the free-running JFS's (freesound 221664: 1778 against
/// 1648 Hz; TO 1F-15E-1 p. 2-7 "a higher pitch than before"); the dip at the clutch's engagement, its depth and
/// length, and the pitch's glide between the two, per s (inferred).
pub const JFS_COUPLED: f64 = 1.08;
const JFS_DIP: f64 = 0.12;
const JFS_DIP_S: f64 = 0.8;
const JFS_GLIDE: f64 = 0.1;
const WIND_KT: f64 = 450.0;
const WIND_MIN_KT: f64 = 30.0;
const BETTY_PERIOD: f64 = 4.0;
const ALT_WARN_FT: f64 = 100.0;
const PULL_UP_DEG_PER_FT: f64 = 0.01;
const AOA_DRAG_X: f64 = 0.5;
const FUEL_LOW_LB: f64 = 1000.0;
const FUEL_VERY_LOW_LB: f64 = 500.0;
const GEAR_DOWN_EPS: f64 = 1e-5;

/// Godot's `db_to_linear` / `linear_to_db` (the same constants, so the results agree to the bit).
pub fn db_to_linear(db: f64) -> f64 {
    (db * 0.115_129_254_649_702_28).exp()
}

pub fn linear_to_db(l: f64) -> f64 {
    l.ln() * 8.685_889_638_065_037
}

/// Godot's `smoothstep(from, to, x)` for from < to.
fn smoothstep(from: f64, to: f64, x: f64) -> f64 {
    let s = ((x - from) / (to - from)).clamp(0.0, 1.0);
    s * s * (3.0 - 2.0 * s)
}

/// The engine slot's sound rows.
#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum EngineCode {
    #[default]
    None,
    Landing,
    Start,
    Dry,
    Burner,
}

impl EngineCode {
    pub fn name(self) -> &'static str {
        match self {
            EngineCode::None => "",
            EngineCode::Landing => "SFX_LANDING",
            EngineCode::Start => "SFX_START_ENGINE",
            EngineCode::Dry => "SFX_DRY_THRUST",
            EngineCode::Burner => "SFX_AFTERBURNER_THRUST",
        }
    }

    /// The burner's rows (Extras' Real afterburner sound swaps between them without a restart).
    fn is_ab(self) -> bool {
        matches!(self, EngineCode::Dry | EngineCode::Burner)
    }
}

/// What `Sounds::engine` asks the engine player to do (bits of its result).
pub const ENGINE_ROW: i64 = 1; // the row changed, the stream goes on (burner stage 1 <-> 2)
pub const ENGINE_RESTART: i64 = 2; // stop, the new row's stream, play (at the tail's position with ENGINE_AT_TAIL)
pub const ENGINE_AT_TAIL: i64 = 4;
pub const ENGINE_START_TAIL: i64 = 8; // the playing loop goes on on the tail player, fading over `tail_fade`
pub const ENGINE_LIGHT: i64 = 16; // SFX_AB_LIGHT

/// Bits of `Sounds::levers`.
pub const LEVER_GEAR: i64 = 1;
pub const LEVER_FLAPS: i64 = 2;
pub const LEVER_BRAKES: i64 = 4;
pub const LEVER_TOUCHDOWN: i64 = 8;

/// Bits of `Sounds::altitude` / `Sounds::real_warning`: the Betty call to play.
pub const BETTY_ALT: i64 = 1;
pub const BETTY_PULL_UP: i64 = 2;

/// The flight sounds' state between frames.
#[derive(Clone, Debug)]
pub struct Sounds {
    /// The jet carries the Betty voice warnings (flight_sounds.gd has_betty).
    pub betty: bool,
    pub code: EngineCode,
    pub pitch: f64,
    /// param_1[10]: the last RPM or AB pitch the pitch was set from.
    last: f64,
    /// s since the light-off while the burner rises, else < 0; the level the rise starts from, dB.
    rise: f64,
    rise_db: f64,
    /// The engine loop's ramp gain this frame.
    pub gain: f64,
    tail_gain: f64,
    tail_age: f64,
    pub tail_fade: f64,
    tail_ab: bool,
    jfs_spin: f64,
    start_phase: String,
    /// The twin's JFS: running (from the first start to the second's end), its pitch factor, the clutch's dip
    /// (1 at the engagement .. 0), coupled last frame, and each engine's start phase (left, right).
    jfs_pitch: f64,
    jfs_dip: f64,
    jfs_coupled: bool,
    twin_phase: [String; 2],
    alt_timer: f64,
    pull_timer: f64,
    alt_reset: bool,
    gaaf_on: bool,
    fuel_flags: [bool; 2],
    /// The levers last frame: gear_down, flaps, flaps_state, brakes, airborne (None before the first).
    was: Option<(bool, f64, i64, bool, bool)>,
}

impl Default for Sounds {
    fn default() -> Self {
        Sounds {
            betty: true,
            code: EngineCode::None,
            pitch: 1.0,
            last: 0.0,
            rise: -1.0,
            rise_db: AB_FLOOR_DB,
            gain: 1.0,
            tail_gain: 1.0,
            tail_age: 0.0,
            tail_fade: 1.0,
            tail_ab: false,
            jfs_spin: 0.0,
            start_phase: String::new(),
            jfs_pitch: 1.0,
            jfs_dip: 0.0,
            jfs_coupled: false,
            twin_phase: Default::default(),
            alt_timer: -1.0,
            pull_timer: -1.0,
            alt_reset: false,
            gaaf_on: false,
            fuel_flags: [true, true],
            was: None,
        }
    }
}

/// Modern IAF's dry loop pitch by the RPM (fraction): its own at idle, DRY_MIL_PITCH at military, the RPM's share of
/// idle below it.
pub fn dry_pitch(rpm: f64) -> f64 {
    if rpm < DRY_IDLE_RPM {
        return (rpm / DRY_IDLE_RPM).max(DRY_MIN_PITCH);
    }
    let w = ((rpm - DRY_IDLE_RPM) / (1.0 - DRY_IDLE_RPM)).min(1.0);
    1.0 + (DRY_MIL_PITCH - 1.0) * w
}

/// Modern IAF's dry loop gain: DRY_IDLE_DB at idle, 1 at military, falling as RPM^1.5 below idle.
pub fn dry_gain(rpm: f64) -> f64 {
    let k = ((rpm - DRY_IDLE_RPM) / (1.0 - DRY_IDLE_RPM)).clamp(0.0, 1.0);
    let g = db_to_linear(DRY_IDLE_DB * (1.0 - k));
    if rpm < DRY_IDLE_RPM { g * (rpm / DRY_IDLE_RPM).clamp(0.0, 1.0).powf(1.5) } else { g }
}

/// FUN_0044fe30's pull-up rule (also the HUD's break X, S+0x1024): outside the "altitude" case (below 100 ft with the
/// gear handle up), the nose below the horizon by more than h_ft·0.01 degrees in HUD mode 4, 5 or 6.
pub fn pull_up(h_ft: f64, gear_down: bool, pitch_deg: f64, hud_mode: i64) -> bool {
    if h_ft < ALT_WARN_FT && !gear_down {
        return false;
    }
    matches!(hud_mode, 4..=6) && pitch_deg < 0.0 && -pitch_deg > h_ft * PULL_UP_DEG_PER_FT
}

/// The wind loop's share of its row's level at `kcas` (the dynamic pressure, at most 1); None below WIND_MIN_KT.
pub fn wind(kcas: f64) -> Option<f64> {
    (kcas >= WIND_MIN_KT).then(|| (kcas / WIND_KT).powf(2.0).min(1.0))
}

/// The AoA tone (SFX_WARNING / WRN_AOA, @449247): on while the drag exceeds AOA_DRAG_X in the air.
pub fn aoa(drag_x: f64, airborne: bool) -> bool {
    drag_x > AOA_DRAG_X && airborne
}

/// FUN_005bb9f0 @5bbd1e: the touchdown sound: 1 SFX_TOUCHDOWN (gear fully down), 2 SFX_SCREECH (belly on a runway),
/// 0 none.
pub fn touchdown(gear: f64, on_runway: bool) -> i64 {
    if gear.abs() < GEAR_DOWN_EPS {
        1
    } else if on_runway {
        2
    } else {
        0
    }
}

impl Sounds {
    /// The engine rule (FUN_004c3e00 via FUN_004c3c10) for afterburner `stage`, `rpm` (fraction); `core` Modern
    /// IAF's dry loop, `real` Extras' afterburner sound; `engine_playing` / `tail_playing` the players now. Returns the
    /// ENGINE_* bits; `code`, `pitch`, `gain` hold the result.
    pub fn engine(&mut self, stage: i64, rpm: f64, flags: (bool, bool), players: (bool, bool), dt: f64) -> i64 {
        let (core, real) = flags;
        let (engine_playing, tail_playing) = players;
        let mut code = self.code;
        if stage < 1 {
            if rpm != self.last {
                code = EngineCode::Landing;
                if rpm > 0.0 {
                    self.pitch = (rpm + PITCH_INTR_SHIFT) * PITCH_INTR_PERCENT + 1.0;
                    code = EngineCode::Start;
                }
                self.last = rpm;
            }
            if rpm <= 0.0 {
                code = EngineCode::Landing;
            }
        } else if stage == 1 {
            code = EngineCode::Dry;
            if self.last != AB1_PITCH {
                self.pitch = AB1_PITCH;
                self.last = AB1_PITCH;
            }
        } else if stage == 2 {
            code = EngineCode::Burner;
            if self.last != AB2_PITCH {
                self.pitch = AB2_PITCH;
                self.last = AB2_PITCH;
            }
        }
        let core = core && code == EngineCode::Start;
        if core {
            self.pitch = dry_pitch(rpm);
        }
        let was_ab = self.code.is_ab();
        let is_ab = code.is_ab();
        if real && is_ab {
            self.pitch = 1.0;
        }
        let mut out = 0;
        if real && was_ab && is_ab {
            // Stage 1 <-> 2: the same burner, no restart.
            self.code = code;
            out |= ENGINE_ROW;
        } else if code != self.code {
            self.rise_db = AB_FLOOR_DB;
            if real && is_ab && tail_playing && self.tail_ab {
                // Re-lit while the cut's tail fades: the burner goes on from where the tail is, at its level.
                out |= ENGINE_AT_TAIL;
                self.rise_db = linear_to_db(self.tail_level().max(0.0001)).clamp(AB_FLOOR_DB, 0.0);
            }
            if real && was_ab != is_ab && engine_playing {
                out |= ENGINE_START_TAIL;
                self.tail_ab = was_ab;
                self.tail_gain = self.gain;
                self.tail_age = 0.0;
                self.tail_fade = if was_ab { AB_CUT } else { AB_RISE };
            }
            self.rise = if real && is_ab { 0.0 } else { -1.0 };
            if self.rise == 0.0 {
                out |= ENGINE_LIGHT;
            }
            self.code = code;
            out |= ENGINE_RESTART;
        }
        let mut gain = if core { dry_gain(rpm) } else { 1.0 };
        if self.rise >= 0.0 {
            let k = smoothstep(0.0, AB_RISE, self.rise);
            gain = db_to_linear(self.rise_db * (1.0 - k));
            self.rise = if k < 1.0 { self.rise + dt } else { -1.0 };
        }
        self.gain = gain;
        out
    }

    /// The engine slot stopped (an AI jet destroyed, the player's crash): the next rule starts a row again.
    pub fn engine_stop(&mut self) {
        self.code = EngineCode::None;
    }

    /// The tail's gain now: its start gain under a raised-cosine fade.
    pub fn tail_level(&self) -> f64 {
        self.tail_gain * 0.5 * (1.0 + (std::f64::consts::PI * (self.tail_age / self.tail_fade).min(1.0)).cos())
    }

    /// One frame of the playing tail: None when its fade is over (stop it), else its gain, and the fade goes on `dt`.
    pub fn tail(&mut self, dt: f64) -> Option<f64> {
        if self.tail_age >= self.tail_fade {
            return None;
        }
        let l = self.tail_level();
        self.tail_age += dt;
        Some(l)
    }

    /// The light-off (the start's "accel" phase begins): true once, for the low thump.
    pub fn jfs_light(&mut self, phase: &str) -> bool {
        let light = phase == "accel" && self.start_phase != "accel";
        phase.clone_into(&mut self.start_phase);
        light
    }

    /// The JFS whine's spool (0 stopped .. 1 at speed): up while the start runs below JFS_OFF_RPM, down after.
    pub fn jfs(&mut self, phase: &str, rpm: f64, dt: f64) -> f64 {
        let on = JFS_PHASES.contains(&phase) && rpm < JFS_OFF_RPM;
        self.jfs_spin = (self.jfs_spin + if on { dt / JFS_SPOOL } else { -dt / JFS_STOP }).clamp(0.0, 1.0);
        self.jfs_spin
    }

    /// A twin's light-off: true once when engine `i`'s (0 left, 1 right) "accel" phase begins.
    pub fn twin_light(&mut self, i: usize, phase: &str) -> bool {
        let light = phase == "accel" && self.twin_phase[i] != "accel";
        phase.clone_into(&mut self.twin_phase[i]);
        light
    }

    /// The F-15's one JFS for both engines (TO 1F-15E-1 p. 1-9, 2-7), from the engines' start phases (left, right)
    /// and whether it runs (`sixdof::twin`'s `jfs_run`): (its spool 0..1, its pitch factor, 1 free-running). Coupled to
    /// an engine (its start's phases) the whine dips at the clutch's engagement and comes back `JFS_COUPLED` higher.
    pub fn jfs_twin(&mut self, phases: [&str; 2], runs: bool, dt: f64) -> (f64, f64) {
        let coupled = phases.iter().any(|p| JFS_PHASES.contains(p));
        if coupled && !self.jfs_coupled {
            self.jfs_dip = 1.0;
        }
        self.jfs_coupled = coupled;
        self.jfs_dip = (self.jfs_dip - dt / JFS_DIP_S).max(0.0);
        let target = if coupled { JFS_COUPLED } else { 1.0 };
        let step = JFS_GLIDE * dt;
        self.jfs_pitch = if self.jfs_dip > 0.0 {
            self.jfs_pitch
        } else {
            (self.jfs_pitch + (target - self.jfs_pitch).clamp(-step, step)).clamp(1.0, JFS_COUPLED)
        };
        // The dip: down and straight back up over JFS_DIP_S, then the glide up to the coupled pitch.
        let dip = 1.0 - JFS_DIP * (std::f64::consts::PI * self.jfs_dip).sin();
        let on = if runs { dt / JFS_SPOOL } else { -dt / JFS_STOP };
        self.jfs_spin = (self.jfs_spin + on).clamp(0.0, 1.0);
        (self.jfs_spin, self.jfs_pitch * dip)
    }

    /// The levers' sounds this frame (LEVER_* bits): the gear lever both ways (GEV 0xe), the flaps lever while not
    /// moving (GEV 0xc), the air brake toggle (GEV 0x11), the touchdown. The first frame only records.
    pub fn levers(&mut self, gear_down: bool, flaps: f64, flaps_state: i64, brakes: bool, airborne: bool) -> i64 {
        let mut out = 0;
        if let Some((g, f, fs, b, a)) = self.was {
            if gear_down != g {
                out |= LEVER_GEAR;
            }
            if flaps != f && fs != 1 {
                out |= LEVER_FLAPS;
            }
            if brakes != b {
                out |= LEVER_BRAKES;
            }
            if airborne != a && !airborne {
                out |= LEVER_TOUCHDOWN;
            }
        }
        self.was = Some((gear_down, flaps, flaps_state, brakes, airborne));
        out
    }

    /// MCockpitSoundEvent: the Betty call due at `t` plays (true) when `now` has come; `t` goes on by BETTY_PERIOD.
    fn betty_tick(t: &mut f64, now: f64) -> bool {
        if *t >= 0.0 && now >= *t {
            *t += BETTY_PERIOD;
            if *t <= now {
                *t = now + BETTY_PERIOD;
            }
            return true;
        }
        false
    }

    /// FUN_0044fe30: `low` with the gear handle up, Betty "altitude" at once and every 4 s (only on jets with
    /// Betty, `betty`); otherwise diving in an air-to-ground HUD mode, "pull up" at once and every 4 s. Returns BETTY_* bits.
    pub fn altitude(&mut self, low: bool, h_ft: f64, gear_down: bool, now: f64, pitch: f64, mode: i64) -> i64 {
        let betty = self.betty;
        if low && !gear_down {
            self.pull_timer = -1.0;
            if betty && self.alt_timer < 0.0 {
                self.alt_timer = now;
            }
            return if Self::betty_tick(&mut self.alt_timer, now) { BETTY_ALT } else { 0 };
        }
        self.alt_timer = -1.0;
        if !pull_up(h_ft, gear_down, pitch, mode) {
            self.pull_timer = -1.0;
            return 0;
        }
        if betty && !gear_down && self.pull_timer < 0.0 {
            self.pull_timer = now;
        }
        if Self::betty_tick(&mut self.pull_timer, now) { BETTY_PULL_UP } else { 0 }
    }

    /// The Real HUD's calls: "Altitude" every 4 s while `alow` (the F-16's CARA ALOW, IafRealHud.alow) holds, not
    /// after a WARN RESET; "Pull up" once when the GAAF advisory `gaaf` starts. Returns BETTY_* bits.
    pub fn real_warning(&mut self, alow: bool, gaaf: bool, now: f64) -> i64 {
        self.pull_timer = -1.0;
        let mut out = 0;
        if alow {
            if self.alt_timer < 0.0 {
                self.alt_timer = now;
            }
            if !self.alt_reset && Self::betty_tick(&mut self.alt_timer, now) {
                out |= BETTY_ALT;
            }
        } else {
            self.alt_timer = -1.0;
            self.alt_reset = false;
        }
        if gaaf && !self.gaaf_on {
            out |= BETTY_PULL_UP;
        }
        self.gaaf_on = gaaf;
        out
    }

    /// The F-16 ICP's WARN RESET: the repeating "Altitude" stops until its condition comes again.
    pub fn warn_reset(&mut self) {
        self.alt_reset = self.alt_timer >= 0.0;
    }

    /// The Real "Altitude" call's timer and its WARN RESET (tests set them).
    pub fn set_alt(&mut self, timer: f64, reset: bool) {
        self.alt_timer = timer;
        self.alt_reset = reset;
    }

    pub fn alt_reset(&self) -> bool {
        self.alt_reset
    }

    /// The crash: the Betty timers stop.
    pub fn crash(&mut self) {
        self.code = EngineCode::None;
        self.alt_timer = -1.0;
        self.pull_timer = -1.0;
    }

    /// FUN_0045aa80: Betty "fuel" once between 1000 and 500 lb, and once below 500 (true: play it).
    pub fn fuel(&mut self, lbs: f64) -> bool {
        let mut play = false;
        if lbs < FUEL_LOW_LB && lbs > FUEL_VERY_LOW_LB && self.fuel_flags[0] {
            play = true;
            self.fuel_flags[0] = false;
        }
        if lbs < FUEL_VERY_LOW_LB && self.fuel_flags[1] {
            play = true;
            self.fuel_flags = [false, false];
        }
        play
    }
}

/// The launch sound of missile `name` (the soundprop.json sub code) and the seconds until its motor lights, as in the
/// clip (modern-iaf/docs/sound.md §1.15): thrown up out of its canister by a catapult (the S-300's and the Tor's,
/// docs/real-weapons.md §2.7), popped out of a `shoulder` tube, pushed off by an ejector (`ejected`), else its motor lit
/// on the rail.
pub fn launch(name: &str, shoulder: bool, ejected: bool) -> (&'static str, f64) {
    match name {
        "48N6E2" | "9M331" => ("LAUNCH_COLD", 1.0),
        _ if shoulder => ("LAUNCH_SHOULDER", 0.35),
        _ if ejected => ("LAUNCH_EJECT", 0.45),
        _ => ("LAUNCH_RAIL", 0.0),
    }
}

/// The burst's sound of a bomb or a missile by its record's `power` (its explosive, 50 a kg): the 1,000 lb class and up
/// is large.
pub fn burst(power: f64) -> &'static str {
    if power >= 8000.0 { "BURST_LARGE" } else { "BURST_SMALL" }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn launches_and_bursts_have_their_own_sounds() {
        assert_eq!(launch("48N6E2", false, false).0, "LAUNCH_COLD");
        assert_eq!(launch("IGLA", true, false).0, "LAUNCH_SHOULDER");
        assert_eq!(launch("AIM-120", false, true), ("LAUNCH_EJECT", 0.45));
        assert_eq!(launch("AIM-120", false, false), ("LAUNCH_RAIL", 0.0)); // the F-16's wing rail
        assert_eq!(launch("TAMIR", false, false).0, "LAUNCH_RAIL");
        // The weapon records' powers: Mk-83 and Mk-84; Mk-82, GBU-39 and a missile.
        assert_eq!([10100.0, 21450.0].map(burst), ["BURST_LARGE"; 2]);
        assert_eq!([4350.0, 800.0, 400.0].map(burst), ["BURST_SMALL"; 3]);
    }

    #[test]
    fn twin_jfs_runs_between_the_starts() {
        let mut s = Sounds::default();
        let run = |s: &mut Sounds, p: [&str; 2], runs: bool, secs: f64| {
            let mut out = (0.0, 0.0);
            for _ in 0..(secs * 10.0) as usize {
                out = s.jfs_twin(p, runs, 0.1);
            }
            out
        };
        assert_eq!(run(&mut s, ["off", "off"], false, 1.0).0, 0.0, "silent before the start");
        let first = s.jfs_twin(["off", "starter"], true, 0.1).1;
        assert!(first < 1.0, "the clutch engages: the whine dips ({first})");
        let (spin, pitch) = run(&mut s, ["off", "crank"], true, 15.0);
        assert!(spin > 0.9 && (pitch - JFS_COUPLED).abs() < 1e-9, "coupled: up to speed, 8 % higher ({spin}, {pitch})");
        assert!(
            s.twin_light(1, "accel") && !s.twin_light(1, "accel") && !s.twin_light(0, "off"),
            "right light-off once"
        );
        let (spin, pitch) = run(&mut s, ["off", "running"], true, 5.0);
        assert!(spin == 1.0 && (pitch - 1.0).abs() < 1e-9, "between the starts: free-running ({spin}, {pitch})");
        assert!(s.jfs_twin(["starter", "running"], true, 0.1).1 < 1.0, "the second engagement dips too");
        run(&mut s, ["accel", "running"], true, 10.0);
        let (spin, _) = run(&mut s, ["running", "running"], false, JFS_STOP);
        assert!(spin < 1e-9, "shut down it runs down ({spin})");
    }

    #[test]
    fn engine_codes_and_pitch() {
        let mut s = Sounds::default();
        assert_eq!(s.engine(0, 0.0, (false, false), (false, false), 0.016) & ENGINE_RESTART, ENGINE_RESTART);
        assert_eq!(s.code, EngineCode::Landing);
        s.engine(0, 0.1, (false, false), (true, false), 0.016);
        assert_eq!(s.code, EngineCode::Start);
        assert!((s.pitch - 1.15).abs() < 1e-12);
        s.engine(1, 0.9, (false, false), (true, false), 0.016);
        assert_eq!((s.code, s.pitch), (EngineCode::Dry, 0.8));
        // Extras' real burner: stage 1 -> 2 keeps the stream.
        let r = s.engine(2, 0.9, (false, true), (true, false), 0.016);
        assert_eq!(r, ENGINE_ROW);
        assert_eq!(s.pitch, 1.0);
    }

    #[test]
    fn burner_rise_and_cut_tail() {
        let mut s = Sounds::default();
        s.engine(0, 0.9, (false, true), (true, false), 0.1);
        let r = s.engine(2, 0.9, (false, true), (true, false), 0.1);
        assert_eq!(
            r & (ENGINE_START_TAIL | ENGINE_LIGHT | ENGINE_RESTART),
            ENGINE_START_TAIL | ENGINE_LIGHT | ENGINE_RESTART
        );
        assert_eq!(s.tail_fade, AB_RISE);
        assert!((s.gain - db_to_linear(AB_FLOOR_DB)).abs() < 1e-12);
        assert_eq!(s.tail(0.1), Some(1.0));
        // The cut: the burner's tail fades over AB_CUT.
        let r = s.engine(0, 0.85, (false, true), (true, true), 0.1);
        assert_ne!(r & ENGINE_START_TAIL, 0);
        assert_eq!(s.tail_fade, AB_CUT);
    }

    #[test]
    fn betty_timers() {
        let mut s = Sounds::default();
        assert_eq!(s.altitude(true, 50.0, false, 10.0, 0.0, 0), BETTY_ALT);
        assert_eq!(s.altitude(true, 50.0, false, 12.0, 0.0, 0), 0);
        assert_eq!(s.altitude(true, 50.0, false, 14.0, 0.0, 0), BETTY_ALT);
        assert_eq!(s.altitude(false, 2000.0, false, 15.0, -30.0, 5), BETTY_PULL_UP);
        assert!(
            pull_up(2000.0, false, -30.0, 5) && !pull_up(2000.0, false, -15.0, 5) && !pull_up(50.0, false, -30.0, 5)
        );
        assert!(s.fuel(900.0) && !s.fuel(800.0) && s.fuel(400.0) && !s.fuel(300.0));
    }

    #[test]
    fn levers_and_wind() {
        let mut s = Sounds::default();
        assert_eq!(s.levers(false, 0.0, 0, false, true), 0);
        assert_eq!(s.levers(true, 1.0, 0, true, false), LEVER_GEAR | LEVER_FLAPS | LEVER_BRAKES | LEVER_TOUCHDOWN);
        assert_eq!(wind(20.0), None);
        assert_eq!(wind(900.0), Some(1.0));
        assert_eq!(touchdown(0.0, false), 1);
    }
}
