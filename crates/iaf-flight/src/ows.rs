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
//!   radar altimeter goes off (OFF, OVERRIDE) with LAW enabled.

/// The tone's pitch (Hz): the OWS's, the high-AOA and the departure warning's, and the gear-down AOA tone's.
pub const MID_HZ: f64 = 900.0;
pub const HIGH_HZ: f64 = 1600.0;
/// The OWS's thresholds (fractions of the allowable g).
pub const OWS_FIRST: f64 = 0.85;
pub const OWS_SECOND: f64 = 0.92;
/// The voice's shutdown after this much of it (s).
pub const VOICE_MAX_S: f64 = 30.0;
/// The structural ceiling, g.
pub const G_MAX: f64 = 9.0;

/// AOA units from degrees: a user's fit for the F-15 (DCS World forum, second-hand; modern-iaf/docs/flight-model.md,
/// the AOA units): 21 units = 11.4°. The TO gives units only.
pub fn units(alpha_deg: f64) -> f64 {
    0.7728 * alpha_deg + 12.22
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

/// What the warnings want this frame: the tone, and the voice calls to start (OVER G, LOW ALTITUDE).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Out {
    pub tone: Tone,
    pub over_g: bool,
    pub low_alt: bool,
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
    /// The voice still saying the last OVER G.
    pub voice_busy: bool,
    pub dt: f64,
}

/// The warnings' memory.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Warnings {
    /// The high-AOA level: 0 none, 1 4 Hz, 2 10 Hz, 3 steady.
    aoa_level: u8,
    /// The OVER G voice's time in all (s).
    voice_s: f64,
    /// Above the LAW height since the last warning.
    law_armed: bool,
    /// The radar height was valid last frame.
    had_agl: bool,
}

impl Warnings {
    pub fn step(&mut self, i: &In) -> Out {
        let mut out = Out::default();
        // The high-AOA level with its one-unit hysteresis.
        let u = units(i.alpha_deg);
        let level = |u: f64| [28.0, 30.0, 33.0].iter().filter(|t| u >= **t).count() as u8;
        let up = level(u);
        self.aoa_level = if up >= self.aoa_level { up } else { level(u + 1.0).min(self.aoa_level) };
        if i.gear_down || !i.airborne {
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
        if ows == 3 && self.voice_s < VOICE_MAX_S {
            self.voice_s += i.dt;
            out.over_g = !i.voice_busy;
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
        // LAW: armed above its height, the call once on the way down through it; the radar altimeter turned off (OFF
        // or OVERRIDE) or losing track with LAW enabled calls it too (TO p. 1-88).
        match (i.law, i.agl_ft) {
            (Some(law), Some(h)) if i.airborne => {
                if h > law {
                    self.law_armed = true;
                } else if self.law_armed {
                    self.law_armed = false;
                    out.low_alt = true;
                }
            }
            (Some(_), None) if i.airborne && self.had_agl => {
                self.law_armed = false;
                out.low_alt = true;
            }
            _ => self.law_armed = false,
        }
        self.had_agl = i.agl_ft.is_some();
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn flying() -> In {
        In { g: 1.0, allowable_g: 9.0, alpha_deg: 3.0, airborne: true, dt: 0.1, ..In::default() }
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
        assert!(o.over_g && o.tone == Some((MID_HZ, 10.0)));
        // 1 g below a low limit comes first: 3 g of 4 is 75 %.
        let o = w.step(&In { g: 3.0, allowable_g: 4.0, ..flying() });
        assert_eq!(o.tone, Some((MID_HZ, 4.0)));
        for _ in 0..400 {
            at(&mut w, 9.5);
        }
        assert!(!at(&mut w, 9.5).over_g, "the voice shut down after 30 s");
    }

    #[test]
    fn no_limit_no_ows() {
        let o = Warnings::default().step(&In { g: 1.0, allowable_g: 0.0, ..flying() });
        assert!(o.tone.is_none() && !o.over_g, "no allowable g given yet: no tone, no Over G");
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
        assert!(!w.step(&law(400.0)).low_alt, "not armed until above it");
        assert!(!w.step(&law(800.0)).low_alt);
        assert!(w.step(&law(450.0)).low_alt, "through it on the way down");
        assert!(!w.step(&law(300.0)).low_alt, "once");
        let off = In { agl_ft: None, law: Some(500.0), ..flying() };
        assert!(w.step(&off).low_alt, "the radar altimeter off with LAW on");
        assert!(!w.step(&off).low_alt, "once");
    }
}
