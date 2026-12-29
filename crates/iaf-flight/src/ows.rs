//! The F-15E's overload warning system (OWS) and its warning tones, as the F-15I Ra'am carries them (TO 1F-15E-1
//! pp. 1-30 to 1-36; docs/f15i.md §6.1). The players stay in Godot (`flight_sounds.gd`): this returns the tone to play.
//!
//! * **OWS:** the maximum allowable g from the gross weight, the Mach number and the stores (the lower of the airplane
//!   chart, figs. A9-26 / A9-27, and the CFT / airplane interface chart by the stores, figs. A9-28 to A9-35; the
//!   Ra'am's CFTs always on); a 900 Hz tone at 85 % of it, or 1 g below it
//!   when that is lower, interrupted at 4 Hz, at 10 Hz from 92 %, and the voice "OVER G, OVER G" from 100 % until the
//!   load falls under it again; the voice shuts down after 30 s of it in all.
//! * **High AOA (gear up):** the same 900 Hz tone, at 4 Hz from 28 units AOA, 10 Hz from 30 and steady from 33; a level
//!   drops only once the AOA is a unit below it.
//! * **Gear-down AOA:** 1600 Hz from 30 units, beeping faster as the AOA rises.
//! * **Departure (gear up):** 900 Hz from a yaw rate of 30°/s, faster to its fastest at 60°/s.
//! * **LAW:** "LOW ALTITUDE" once the radar height falls below the LAW height after the jet was above it, or when the
//!   radar altimeter goes off (OFF, OVERRIDE) with LAW enabled; it re-arms when the jet is above the LAW height again.
//! * **Voice warnings** (TO 1F-15E-1 p. 1-39, [`Call`]): one call at a time. OBSTACLE AHEAD, OVER-G and TF FAILED go
//!   on while their condition lasts; every other call is said once (its clip says it twice with a pause) and comes back
//!   only when its condition clears and recurs. The fire, AMAD and FTIT calls need power (p. 1-39: the JFS generator or
//!   external power for the AMAD fire and FTIT calls, the emergency generator or external power for the others). VW
//!   SILENCE stops the voice and the tones for a minute; a condition still there after it is heard again (p. 1-116).

/// The tone's pitch (Hz): the OWS's, the high-AOA and the departure warning's, and the gear-down AOA tone's.
pub const MID_HZ: f64 = 900.0;
pub const HIGH_HZ: f64 = 1600.0;
/// The OWS's thresholds (fractions of the allowable g).
pub const OWS_FIRST: f64 = 0.85;
pub const OWS_SECOND: f64 = 0.92;
/// The voice's shutdown after this much of it (s).
pub const VOICE_MAX_S: f64 = 30.0;
/// FTIT over this is the OVERTEMP call (°C; the F100-PW-229, TO p. 1-9).
pub const OVERTEMP_C: f64 = 1107.0;
/// The Baz's (the F100-PW-100 / -220, TO 1F-15A-1 section I, "Voice warning system").
pub const OVERTEMP_F15C_C: f64 = 1000.0;
/// VW SILENCE's hush (s).
pub const SILENCE_S: f64 = 60.0;
/// The gear warning tone's pitch in the F-15E, "a low pitch (250 Hz) warning tone" (TO p. 1-21).
pub const GEAR_HZ: f64 = 250.0;
/// The bell's pitch (Hz), its strokes and the time between them (s): inferred, the TO says "a bell tone".
const BELL_HZ: f64 = 1200.0;
const BELL_STROKES: usize = 3;
const BELL_STROKE_S: f64 = 0.35;

/// The LANTIRN's bell as mono 16-bit samples at `rate` a second: strokes that ring out.
pub fn bell(rate: f64) -> Vec<i16> {
    let stroke = (BELL_STROKE_S * rate) as usize;
    (0..BELL_STROKES * stroke)
        .map(|k| {
            let t = (k % stroke) as f64 / rate;
            let w = std::f64::consts::TAU * BELL_HZ * t;
            (9000.0 * (-9.0 * t).exp() * (0.7 * w.sin() + 0.3 * (2.76 * w).sin())) as i16
        })
        .collect()
}

/// The structural ceiling, g.
pub const G_MAX: f64 = 9.0;

/// AOA units from degrees: a user's fit for the F-15 (DCS World forum, second-hand; modern-iaf/docs/flight-model.md,
/// the AOA units): 21 units = 11.4°. The TO gives units only.
pub fn units(alpha_deg: f64) -> f64 {
    0.7728 * alpha_deg + 12.22
}

/// [`units`] the other way: degrees from AOA units.
pub fn degrees(units: f64) -> f64 {
    (units - 12.22) / 0.7728
}

/// Fig. A9-28's horizontal place (the chart's px at 110 dpi, 205 its left edge) at Mach `m`, read off the chart
/// between sea level and 20,000 ft (its altitudes' spread left out: inferred).
const MACH_X: [(f64, f64); 11] = [
    (0.6, 630.0),
    (0.7, 600.0),
    (0.8, 560.0),
    (0.85, 520.0),
    (0.9, 400.0),
    (0.95, 240.0),
    (1.0, 215.0),
    (1.1, 250.0),
    (1.2, 290.0),
    (1.4, 330.0),
    (1.6, 350.0),
];
/// The weight lines' rise with that place (g a px) and their g at the left edge, n·W = this (lb): read off the chart's
/// eight weight lines (37,400 to 81,000 lb), which keep the product within 2 % of it.
const G_PER_PX: f64 = 0.0145;
const NW_LB: f64 = 311_000.0;

/// What the CFTs' store stations carry, for the CFT / airplane interface charts.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Cft {
    /// Fig. A9-28 / A9-29: the CFT store stations clean.
    #[default]
    Clean,
    /// Fig. A9-30 / A9-31: missiles only (the TO's AIM-7s; the Ra'am's AIM-120s read off them, inferred).
    Missiles,
    /// Fig. A9-34 / A9-35: stores on the forward and aft inboard CFT stations (the Ra'am's CFT lower front and rear).
    Stores,
}

/// The external stores as the OWS takes them (the TO: "the external stores configuration must be correctly set").
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Config {
    /// Tanks or stores on wing stations 2 and 8 (figs. A9-27 and the odd CFT charts).
    pub wing: bool,
    pub cft: Cft,
}

impl Config {
    /// From the nine pylon stations, unit stations 1–9 left to right (docs/f15i.md §3): 0 empty, 1 a missile on its
    /// rail, 2 a store on its lugs (a bomb, a tank, a pod). Wing stations 2 / 8 and the CFT stations 3, 4, 6, 7 count;
    /// the wing pylons' rails (1 / 9) and the centreline (5) have no chart of their own and are left out (inferred).
    pub fn of(stations: &[u8]) -> Config {
        let at = |i: usize| stations.get(i).copied().unwrap_or(0);
        let cft = [2, 3, 5, 6].map(at);
        Config {
            wing: at(1) > 0 || at(7) > 0,
            cft: if cft.contains(&2) {
                Cft::Stores
            } else if cft.contains(&1) {
                Cft::Missiles
            } else {
                Cft::Clean
            },
        }
    }
}

/// Each chart's Mach curves against fig. A9-28's (`MACH_X`), chart px: (transonic and up, from Mach 0.95, read at the
/// curves' leftmost point; subsonic, to Mach 0.85, read where the lowest curve crosses Mach 0.6), measured from each
/// chart's left edge on the same scan; between 0.85 and 0.95 the two blend. The weight lines are the same on every
/// chart (read on A9-26 and A9-28; inferred for the rest).
const AIRPLANE: [(f64, f64); 2] = [(20.0, 23.0), (-16.0, -15.0)];
const INTERFACE: [[(f64, f64); 2]; 3] =
    [[(0.0, 0.0), (-21.0, -15.0)], [(-1.0, 14.0), (-22.0, -14.0)], [(-3.0, -58.0), (-5.0, -29.0)]];

/// One chart's allowable g, its Mach curves `shift` from fig. A9-28's.
fn chart_g(weight_lb: f64, mach: f64, shift: (f64, f64)) -> f64 {
    let x = match MACH_X.iter().position(|p| p.0 >= mach) {
        Some(0) => MACH_X[0].1,
        None => MACH_X[MACH_X.len() - 1].1,
        Some(k) => {
            let (a, b) = (MACH_X[k - 1], MACH_X[k]);
            a.1 + (b.1 - a.1) * (mach - a.0) / (b.0 - a.0)
        }
    };
    let t = ((mach - 0.85) / 0.1).clamp(0.0, 1.0);
    let x = x + shift.1 + (shift.0 - shift.1) * t;
    (NW_LB / weight_lb.max(1.0) + G_PER_PX * (x - 205.0)).min(G_MAX)
}

/// The OWS's maximum allowable g at gross weight `weight_lb` and Mach `mach` with the stores `c`: the lower of the
/// airplane chart (fig. A9-26, or A9-27 with wing stores) and the CFT / airplane interface chart (figs. A9-28 to
/// A9-35 by the CFT stations' and wing stations' stores), the TO's "the less of the two"; up to 9 g.
pub fn allowable_g_with(weight_lb: f64, mach: f64, c: Config) -> f64 {
    let w = usize::from(c.wing);
    chart_g(weight_lb, mach, AIRPLANE[w]).min(chart_g(weight_lb, mach, INTERFACE[c.cft as usize][w]))
}

/// The CFT / airplane interface chart is the lower (it sets the limit) rather than the airplane chart.
pub fn interface_limits(weight_lb: f64, mach: f64, c: Config) -> bool {
    let w = usize::from(c.wing);
    chart_g(weight_lb, mach, INTERFACE[c.cft as usize][w]) < chart_g(weight_lb, mach, AIRPLANE[w])
}

/// The weapon types that hang by their lugs (`shared/weapons/stores.gd` `LUGGED`): bombs, guided bombs, tanks, pods.
const LUGGED: [i32; 4] = [500, 510, 650, 660];

/// The stations as `Config::of` takes them from each station's store's weapon type (0 empty): a bomb, guided bomb,
/// tank or pod hangs on its lugs (2), the rest (missiles) on a rail (1).
pub fn station_kinds(types: &[i32]) -> Vec<u8> {
    types
        .iter()
        .map(|t| {
            if *t == 0 {
                0
            } else if LUGGED.contains(t) {
                2
            } else {
                1
            }
        })
        .collect()
}

/// The allowable g clean (no wing or CFT stores: fig. A9-28's, the airplane chart allowing more).
pub fn allowable_g(weight_lb: f64, mach: f64) -> f64 {
    allowable_g_with(weight_lb, mach, Config::default())
}

/// A rising beep rate: 4, 6, 8 or 10 a second as `x` goes from 0 to 1 (steps, so the player changes only at a step).
fn beeps(x: f64) -> f64 {
    4.0 + 2.0 * (3.0 * x.clamp(0.0, 1.0)).floor()
}

/// A tone: its pitch (Hz) and beeps a second (0 steady); `None` silent.
pub type Tone = Option<(f64, f64)>;

/// The F-15E's voice warnings (TO 1F-15E-1 p. 1-39), each a clip of the sim's sound table. The TO lists them
/// alphabetically and gives no order between them; ours, first first (inferred): the ground ahead, the fires and
/// heat, the overload, the fuel.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Call {
    ObstacleAhead,
    TfFailed,
    LowAltitude,
    EngineFireL,
    EngineFireR,
    AmadFire,
    OvertempL,
    OvertempR,
    BurnThruL,
    BurnThruR,
    OverG,
    FuelLow,
    TransferPump,
    BingoFuel,
}

impl Call {
    /// Every call in its order.
    pub const ALL: [Call; 14] = [
        Call::ObstacleAhead,
        Call::TfFailed,
        Call::LowAltitude,
        Call::EngineFireL,
        Call::EngineFireR,
        Call::AmadFire,
        Call::OvertempL,
        Call::OvertempR,
        Call::BurnThruL,
        Call::BurnThruR,
        Call::OverG,
        Call::FuelLow,
        Call::TransferPump,
        Call::BingoFuel,
    ];

    /// The sound table's `VOC_BBETTY` sub code of its clip.
    pub fn sub(self) -> &'static str {
        [
            "BTY_OBSTACLE",
            "BTY_TF_FAILED",
            "BTY_LOW_ALT",
            "BTY_ENGINE_FIRE_L",
            "BTY_ENGINE_FIRE_R",
            "BTY_AMAD_FIRE",
            "BTY_OVERTEMP_L",
            "BTY_OVERTEMP_R",
            "BTY_BURN_THRU_L",
            "BTY_BURN_THRU_R",
            "BTY_OVER_G",
            "BTY_FUEL_LOW",
            "BTY_XFER_PUMP",
            "BTY_BINGO_FUEL",
        ][self as usize]
    }

    /// In the F-15C's voice set (TO 1F-15A-1, after TO 1F-15-857; modern-iaf/docs/research/f15baz.md §10.7): the
    /// engine fires, the AMAD fire, FTIT overtemperature, bingo fuel and fuel low.
    pub fn f15c(self) -> bool {
        use Call::*;
        matches!(self, EngineFireL | EngineFireR | AmadFire | OvertempL | OvertempR | FuelLow | BingoFuel)
    }

    /// Said while its condition lasts (p. 1-39), not once.
    pub fn continuous(self) -> bool {
        matches!(self, Call::ObstacleAhead | Call::TfFailed | Call::OverG)
    }

    /// Spoken from the JFS generator's power too (the AMAD fire and FTIT calls, p. 1-39).
    fn on_jfs(self) -> bool {
        matches!(self, Call::AmadFire | Call::OvertempL | Call::OvertempR)
    }

    fn bit(self) -> u16 {
        1 << self as u16
    }
}

/// What the warnings want this frame: the tone, the voice call to start, and VW SILENCE's stop of the call playing.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Out {
    pub tone: Tone,
    pub call: Option<Call>,
    pub hush: bool,
    /// VW SILENCE's minute runs: every other tone is quiet too (the gear's).
    pub hushed: bool,
    /// The LANTIRN's bell starts: automatic terrain following has reverted to manual (p. 1-39).
    pub bell: bool,
}

/// The voice calls' lights and cautions this frame (TO p. 1-39: the voice comes with its warning light or caution).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Lights {
    /// L / R ENG FIRE, AMAD FIRE, L / R BURN THRU.
    pub fire: [bool; 2],
    pub amad_fire: bool,
    pub burn_thru: [bool; 2],
    /// The navigation pod's fly-ups: OBSTACLE and TF FAIL.
    pub obstacle: bool,
    pub tf_fail: bool,
    /// The FUEL LOW, XFER PUMP and BINGO FUEL cautions.
    pub fuel_low: bool,
    pub xfer_pump: bool,
    pub bingo: bool,
    /// Each engine's FTIT (°C).
    pub ftit_c: [f64; 2],
}

/// One frame's input.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct In {
    pub g: f64,
    pub allowable_g: f64,
    pub alpha_deg: f64,
    pub yaw_rate_dps: f64,
    pub gear_down: bool,
    pub airborne: bool,
    /// The radar altimeter's height (ft), None when it is off or out of track.
    pub agl_ft: Option<f64>,
    /// LAW: enabled, its height (ft).
    pub law: Option<f64>,
    /// The voice still saying the last call.
    pub voice_busy: bool,
    pub lights: Lights,
    /// AC power on the buses (a generator, external power or the emergency generator); the JFS generator runs.
    pub power: bool,
    pub jfs: bool,
    /// VW SILENCE pressed this frame.
    pub silence: bool,
    /// Automatic terrain following flies the jet.
    pub tf_auto: bool,
    /// The F-15C's smaller set ([`Call::f15c`]), its tones without the F-15E's high-AOA steps.
    pub f15c: bool,
    pub dt: f64,
}

/// A low altitude warning's memory: the LAW voice call's and, in the cockpit, the LOW ALT light's.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Law {
    /// Above the height since the last warning.
    armed: bool,
    /// The radar height was valid last frame.
    had_agl: bool,
    /// Below the height since the warning, until above it again.
    low: bool,
}

impl Law {
    /// Armed above its height `law` (ft, None: off), the warning on from the way down through it until above it again;
    /// the radar altimeter turned off (OFF or OVERRIDE) or losing track with LAW enabled (`agl_ft` None) warns too (TO
    /// pp. 1-88, 1-99). True while it warns.
    pub fn step(&mut self, law: Option<f64>, agl_ft: Option<f64>, airborne: bool) -> bool {
        match (law, agl_ft) {
            (Some(law), Some(h)) if airborne => {
                if h > law {
                    (self.armed, self.low) = (true, false);
                } else if self.armed {
                    (self.armed, self.low) = (false, true);
                }
            }
            (Some(_), None) if airborne => {
                self.armed = false;
                self.low |= self.had_agl;
            }
            _ => (self.armed, self.low) = (false, false),
        }
        self.had_agl = agl_ft.is_some();
        self.low
    }

    /// Warning now.
    pub fn low(&self) -> bool {
        self.low
    }
}

/// The warnings' memory.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Warnings {
    /// The high-AOA level: 0 none, 1 4 Hz, 2 10 Hz, 3 steady.
    aoa_level: u8,
    /// The OVER G voice's time in all (s).
    voice_s: f64,
    law: Law,
    /// The calls said once whose condition still holds.
    said: u16,
    /// VW SILENCE's time left (s).
    silence_s: f64,
    /// Automatic terrain following flew last frame.
    tf_auto: bool,
}

impl Warnings {
    pub fn step(&mut self, i: &In) -> Out {
        let mut out = Out::default();
        // The high-AOA level with its one-unit hysteresis.
        let u = units(i.alpha_deg);
        let level = |u: f64| [28.0, 30.0, 33.0].iter().filter(|t| u >= **t).count() as u8;
        let up = level(u);
        self.aoa_level = if up >= self.aoa_level { up } else { level(u + 1.0).min(self.aoa_level) };
        if i.gear_down || !i.airborne || i.f15c {
            self.aoa_level = 0;
        }
        // The OWS: the first tone at 85 % or 1 g below the limit, whichever is lower; no limit given (0), no OWS.
        let lim = i.allowable_g.max(1.0);
        let ows = if !i.airborne || i.allowable_g <= 0.0 || i.g < (OWS_FIRST * lim).min(lim - 1.0) {
            0
        } else if i.g < OWS_SECOND * lim {
            1
        } else if i.g < lim {
            2
        } else {
            3
        };
        let over_g = ows == 3 && self.voice_s < VOICE_MAX_S;
        if over_g && !i.silence && self.silence_s <= 0.0 {
            // Only the voice actually given counts toward its 30 s: VW SILENCE's minute keeps it.
            self.voice_s += i.dt;
        }
        let rate = |level: u8| [4.0, 10.0, 0.0][usize::from(level - 1)];
        out.tone = if ows > 0 {
            Some((MID_HZ, rate(ows.min(2))))
        } else if self.aoa_level > 0 {
            Some((MID_HZ, rate(self.aoa_level)))
        } else if i.airborne && !i.gear_down && i.yaw_rate_dps.abs() >= 30.0 {
            // 4 beeps a second at 30°/s, in steps of 2, to 10 at 60°/s (the TO: "the beep rate increases"; the rates
            // inferred).
            Some((MID_HZ, beeps((i.yaw_rate_dps.abs() - 30.0) / 30.0)))
        } else if i.airborne && i.gear_down && u >= 30.0 {
            // From 30 units, faster with the AOA (4 to 10 beeps a second in steps of 2 over 5 units: inferred).
            Some((HIGH_HZ, beeps((u - 30.0) / 5.0)))
        } else {
            None
        };
        // LAW: the call once as the warning comes on.
        self.law.step(i.law, i.agl_ft, i.airborne);
        // The voice: the first call by the order whose condition holds and that has power, a once-only call not yet
        // said; VW SILENCE hushes the voice and the tones for a minute, then the calls still on are heard again.
        let l = &i.lights;
        let overtemp_c = if i.f15c { OVERTEMP_F15C_C } else { OVERTEMP_C };
        let holds = |c: Call| match c {
            Call::ObstacleAhead => l.obstacle,
            Call::TfFailed => l.tf_fail,
            Call::LowAltitude => self.law.low(),
            Call::EngineFireL => l.fire[0],
            Call::EngineFireR => l.fire[1],
            Call::AmadFire => l.amad_fire,
            Call::OvertempL => l.ftit_c[0] > overtemp_c,
            Call::OvertempR => l.ftit_c[1] > overtemp_c,
            Call::BurnThruL => l.burn_thru[0],
            Call::BurnThruR => l.burn_thru[1],
            Call::OverG => over_g,
            Call::FuelLow => l.fuel_low,
            Call::TransferPump => l.xfer_pump,
            Call::BingoFuel => l.bingo,
        };
        let on = Call::ALL
            .iter()
            .filter(|c| holds(**c) && (!i.f15c || c.f15c()) && (i.power || (i.jfs && c.on_jfs())))
            .fold(0, |m, c| m | c.bit());
        self.said &= on;
        if i.silence {
            self.silence_s = SILENCE_S;
            out.hush = true;
        } else if self.silence_s > 0.0 {
            self.silence_s -= i.dt;
            if self.silence_s <= 0.0 {
                self.said = 0;
            }
        }
        out.hushed = self.silence_s > 0.0;
        out.bell = self.tf_auto && !i.tf_auto && !out.hushed;
        self.tf_auto = i.tf_auto;
        if out.hushed {
            out.tone = None;
        } else if !i.voice_busy {
            out.call =
                Call::ALL.into_iter().find(|c| on & c.bit() != 0 && (c.continuous() || self.said & c.bit() == 0));
            if let Some(c) = out.call.filter(|c| !c.continuous()) {
                self.said |= c.bit();
            }
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn flying() -> In {
        In { g: 1.0, allowable_g: 9.0, alpha_deg: 3.0, airborne: true, power: true, dt: 0.1, ..In::default() }
    }

    #[test]
    fn the_f15c_says_only_its_own_calls() {
        let all = Lights {
            fire: [true, false],
            burn_thru: [true; 2],
            obstacle: true,
            tf_fail: true,
            xfer_pump: true,
            bingo: true,
            ..Lights::default()
        };
        let i = In { f15c: true, allowable_g: 0.0, g: 8.0, alpha_deg: 35.0, lights: all, ..flying() };
        let mut w = Warnings::default();
        let said: Vec<_> = (0..4).map(|_| w.step(&i)).collect();
        assert_eq!(said.iter().filter_map(|o| o.call).collect::<Vec<_>>(), [Call::EngineFireL, Call::BingoFuel]);
        assert!(said.iter().all(|o| o.tone.is_none()), "no OWS tone and none of the F-15E's high-AOA steps");
        let gear = In { gear_down: true, ..i };
        assert_eq!(w.step(&gear).tone.map(|t| t.0), Some(HIGH_HZ), "the 30-unit tone with the gear down");
    }

    #[test]
    fn allowable_g_follows_fig_a9_28() {
        assert_eq!(allowable_g(40_000.0, 0.6), 9.0, "light and slow: the 9 g ceiling");
        let heavy = allowable_g(81_000.0, 1.0);
        assert!(
            (heavy - 3.84 - 0.15).abs() < 0.2,
            "81,000 lb near Mach 1: the chart's 3.8 g at its left edge, {heavy}"
        );
        assert!(allowable_g(60_000.0, 0.95) < allowable_g(60_000.0, 0.8), "the transonic dip");
        assert!(allowable_g(45_000.0, 0.95) > allowable_g(60_000.0, 0.95));
    }

    #[test]
    fn the_stores_pick_the_chart() {
        // Unit stations 1–9: a tank on 2, GBU-31s on the CFTs' 3 and 7, AIM-120s on 4 and 6, missiles on the rails.
        assert_eq!(Config::of(&[1, 0, 0, 0, 0, 0, 0, 0, 1]), Config::default(), "rails and centreline: clean");
        assert_eq!(Config::of(&[0, 0, 0, 1, 0, 1, 0, 0, 0]), Config { wing: false, cft: Cft::Missiles });
        assert_eq!(Config::of(&[0, 2, 2, 1, 0, 1, 2, 0, 0]), Config { wing: true, cft: Cft::Stores });
        let clean = allowable_g(81_000.0, 0.8);
        let bombs = allowable_g_with(81_000.0, 0.8, Config { wing: false, cft: Cft::Stores });
        let tank = allowable_g_with(55_000.0, 1.0, Config { wing: true, cft: Cft::Clean });
        assert!(bombs < clean - 0.5, "CFT stores: fig. A9-34 lower subsonic, {bombs} of {clean}");
        assert!(tank < allowable_g(55_000.0, 1.0), "wing stores: fig. A9-29 lower transonic");
        assert_eq!(clean, chart_g(81_000.0, 0.8, (0.0, 0.0)), "clean: fig. A9-28 alone (A9-26 allows more)");
    }

    #[test]
    fn ows_tones_then_the_voice() {
        let mut w = Warnings::default();
        let at = |w: &mut Warnings, g| w.step(&In { g, ..flying() });
        assert_eq!(at(&mut w, 7.0).tone, None);
        assert_eq!(at(&mut w, 7.7).tone, Some((MID_HZ, 4.0)), "85 %");
        assert_eq!(at(&mut w, 8.3).tone, Some((MID_HZ, 10.0)), "92 %");
        let o = at(&mut w, 9.1);
        assert!(o.call == Some(Call::OverG) && o.tone == Some((MID_HZ, 10.0)));
        // 1 g below a low limit comes first: 3 g of 4 is 75 %.
        let o = w.step(&In { g: 3.0, allowable_g: 4.0, ..flying() });
        assert_eq!(o.tone, Some((MID_HZ, 4.0)));
        for _ in 0..400 {
            at(&mut w, 9.5);
        }
        assert_eq!(at(&mut w, 9.5).call, None, "the voice shut down after 30 s");
    }

    #[test]
    fn the_bell_rings_once_as_automatic_terrain_following_ends() {
        let mut w = Warnings::default();
        let auto = |on| In { tf_auto: on, ..flying() };
        assert!(!w.step(&auto(false)).bell && !w.step(&auto(true)).bell);
        assert!(w.step(&auto(false)).bell, "back to manual");
        assert!(!w.step(&auto(false)).bell, "once");
        w.step(&auto(true));
        let o = w.step(&In { silence: true, ..auto(false) });
        assert!(o.hushed && !o.bell, "VW SILENCE keeps it quiet");
        let b = bell(22050.0);
        assert!(b.iter().any(|s| *s > 4000) && b.last().is_some_and(|s| s.abs() < 1000), "it rings and dies away");
    }

    #[test]
    fn no_limit_no_ows() {
        let o = Warnings::default().step(&In { g: 1.0, allowable_g: 0.0, ..flying() });
        assert!(o.tone.is_none() && o.call.is_none(), "no allowable g given yet: no tone, no Over G");
    }

    #[test]
    fn high_aoa_levels_drop_a_unit_late() {
        let mut w = Warnings::default();
        let deg = |u: f64| (u - 12.22) / 0.7728;
        let at = |w: &mut Warnings, u| w.step(&In { alpha_deg: deg(u), ..flying() }).tone;
        assert_eq!(at(&mut w, 27.5), None);
        assert_eq!(at(&mut w, 28.2), Some((MID_HZ, 4.0)));
        assert_eq!(at(&mut w, 30.1), Some((MID_HZ, 10.0)));
        assert_eq!(at(&mut w, 29.5), Some((MID_HZ, 10.0)), "not yet a unit below 30");
        assert_eq!(at(&mut w, 28.9), Some((MID_HZ, 4.0)));
        assert_eq!(at(&mut w, 33.0), Some((MID_HZ, 0.0)), "steady");
        let gear = w.step(&In { alpha_deg: deg(31.0), gear_down: true, ..flying() }).tone;
        assert_eq!(gear.map(|t| t.0), Some(HIGH_HZ), "gear down: the 1600 Hz tone");
    }

    #[test]
    fn departure_and_law() {
        let mut w = Warnings::default();
        assert_eq!(w.step(&In { yaw_rate_dps: 45.0, ..flying() }).tone, Some((MID_HZ, 6.0)));
        let law = |h| In { agl_ft: Some(h), law: Some(500.0), ..flying() };
        let low = |w: &mut Warnings, i: &In| w.step(i).call == Some(Call::LowAltitude);
        assert!(!low(&mut w, &law(400.0)), "not armed until above it");
        assert!(!low(&mut w, &law(800.0)));
        assert!(low(&mut w, &law(450.0)), "through it on the way down");
        assert!(!low(&mut w, &law(300.0)), "once");
        let off = In { agl_ft: None, law: Some(500.0), ..flying() };
        assert!(!low(&mut w, &law(800.0)));
        assert!(low(&mut w, &off), "the radar altimeter off with LAW on");
        assert!(!low(&mut w, &off), "once");
    }

    #[test]
    fn voice_calls_by_order_once_power_and_silence() {
        let mut w = Warnings::default();
        let lit = |l: Lights| In { lights: l, ..flying() };
        let fires = Lights { fire: [true, true], bingo: true, ..Lights::default() };
        let mut said = Vec::new();
        for _ in 0..5 {
            said.extend(w.step(&lit(fires)).call);
        }
        assert_eq!(said, [Call::EngineFireL, Call::EngineFireR, Call::BingoFuel], "by the order, each once");
        let busy = In { voice_busy: true, ..lit(Lights { obstacle: true, ..fires }) };
        assert_eq!(w.step(&busy).call, None, "one call at a time");
        let obstacle = lit(Lights { obstacle: true, ..fires });
        assert_eq!(w.step(&obstacle).call, Some(Call::ObstacleAhead));
        assert_eq!(w.step(&obstacle).call, Some(Call::ObstacleAhead), "continuous while it lasts");
        w.step(&lit(Lights { fire: [false, true], ..fires }));
        assert_eq!(w.step(&lit(fires)).call, Some(Call::EngineFireL), "cleared and recurred: said again");
        // Power: the JFS generator alone speaks the AMAD fire and FTIT calls only.
        let mut w = Warnings::default();
        let jfs = |l: Lights| In { power: false, jfs: true, airborne: false, lights: l, ..flying() };
        let hot = Lights { fire: [true, false], ftit_c: [1150.0, 600.0], ..Lights::default() };
        assert_eq!(w.step(&jfs(hot)).call, Some(Call::OvertempL));
        assert_eq!(w.step(&jfs(hot)).call, None, "no engine fire call on the JFS generator");
        // VW SILENCE: the voice and tones off for a minute, then the calls still on again.
        let mut w = Warnings::default();
        w.step(&lit(fires));
        let o = w.step(&In { silence: true, g: 9.1, ..lit(fires) });
        assert!(o.hush && o.call.is_none() && o.tone.is_none());
        for _ in 0..590 {
            assert_eq!(w.step(&In { g: 8.3, ..lit(fires) }).tone, None);
        }
        let mut after = Vec::new();
        for _ in 0..20 {
            after.extend(w.step(&lit(fires)).call);
        }
        assert_eq!(after, [Call::EngineFireL, Call::EngineFireR, Call::BingoFuel], "heard again after the minute");
        // Over-G hushed for the minute keeps its 30 s of voice for after it.
        let mut w = Warnings::default();
        w.step(&In { silence: true, ..flying() });
        for _ in 0..600 {
            w.step(&In { g: 9.1, ..flying() });
        }
        assert_eq!(w.step(&In { g: 9.1, ..flying() }).call, Some(Call::OverG), "the voice budget kept while silenced");
    }
}
