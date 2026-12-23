//! The F-15E's environmental control and oxygen (TO 1F-15E-1 pp. 1-141 to 1-147): the air source and the cabin's
//! pressure, the cockpit temperature, the windshield anti-fog, the anti-g valve's test, the oxygen regulator and the
//! liquid oxygen (LOX) converter, and hypoxia without oxygen. Icing is not modelled: the anti-ice switches move only.

use crate::instruments::cabin_altitude_ft;

/// The LOX converter's capacity, l (inferred: the TO's gauge reads litres and OXY LOW comes below 4; a 10 l
/// converter as other fighters').
pub const LOX_FULL_L: f64 = 10.0;
/// The OXY LOW caution's level, l (p. 1-141).
pub const LOX_LOW_L: f64 = 4.0;
/// The hours 5 l last one crew member by cabin altitude, ft: at NORMAL, at 100 %, at EMERGENCY. The F-100D manual's
/// oxygen duration table (docs/f15i.md); the F-15E on it is inferred, its own TO gives no figure.
const LOX_HOURS: [[f64; 4]; 8] = [
    [0.0, 30.2, 5.5, 3.2],
    [5_000.0, 30.2, 6.8, 3.9],
    [10_000.0, 30.2, 8.6, 4.8],
    [15_000.0, 30.2, 10.7, 6.0],
    [20_000.0, 25.0, 13.3, 7.6],
    [25_000.0, 22.0, 17.5, 9.8],
    [30_000.0, 23.3, 22.7, 12.8],
    [35_000.0, 31.4, 31.4, 12.8],
];
/// The cabin's altitude follows the jet's with the pressurisation off (AIR SOURCE OFF), time constant, s (inferred).
const DEPRESS_S: f64 = 20.0;
/// The time of useful consciousness without oxygen by cabin altitude (ft, s): FAA AC 61-107B's table (the lower
/// ends of its ranges). Below the first, none.
const TUC: [(f64, f64); 7] = [
    (18_000.0, 1_200.0),
    (22_000.0, 300.0),
    (25_000.0, 180.0),
    (28_000.0, 150.0),
    (30_000.0, 60.0),
    (35_000.0, 30.0),
    (40_000.0, 15.0),
];
/// Hypoxia's onset altitude and its recovery on oxygen, s from full to none (inferred).
const HYPOXIA_FT: f64 = 10_000.0;
const RECOVER_S: f64 = 15.0;
/// The cockpit's temperature: the knob's range, °C, and its time constant, s (inferred: the TO gives no figures).
const TEMP_C: (f64, f64) = (15.0, 30.0);
const TEMP_S: f64 = 60.0;
/// The anti-g test's suit inflation, 0…1 per s (inferred).
const ANTI_G_S: f64 = 1.0;

/// [`LOX_HOURS`]' column at a cabin altitude, straight between its rows.
fn lox_hours(cabin_ft: f64, col: usize) -> f64 {
    let x = (cabin_ft / 5_000.0).clamp(0.0, 7.0);
    let i = (x as usize).min(6);
    LOX_HOURS[i][col] + (LOX_HOURS[i + 1][col] - LOX_HOURS[i][col]) * (x - i as f64)
}

/// The ECS panel, the oxygen regulator and their state.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Ecs {
    /// The regulator's supply lever ON, diluter at 100 %, the emergency lever (0 EMERGENCY, 1 NORMAL, 2 TEST MASK: both
    /// ends give oxygen under pressure, p. 1-141); the LOX gauge's test held.
    pub oxy_on: bool,
    pub oxy_100: bool,
    pub oxy_emerg: u8,
    pub lox_test: bool,
    /// The LOX left, l, and the gauge's needle (it runs down to 0 under the test and back).
    pub lox_l: f64,
    pub lox_shown: f64,
    /// AIR SOURCE: 0 BOTH, 1 L ENG, 2 R ENG, 3 OFF; bleed air reaching the ECS at the last step.
    pub air_source: u8,
    pub air_on: bool,
    /// The cockpit temperature switch (0 AUTO, 1 MAN, 2 OFF), its knob 0…1 (cold…hot), and the cockpit's
    /// temperature, °C.
    pub temp_mode: u8,
    pub temp_knob: f64,
    pub cabin_c: f64,
    /// The anti-fog switch: 0 COLD, 1 NORMAL, 2 HOT (the cockpit's node's order).
    pub anti_fog: u8,
    /// The anti-g valve's test button held, and the suit's inflation 0…1.
    pub anti_g_test: bool,
    pub suit: f64,
    /// The cabin's altitude, ft, and the crew's hypoxia 0 (none) … 1 (unconscious).
    pub cabin_ft: f64,
    pub hypoxia: f64,
}

impl Default for Ecs {
    fn default() -> Ecs {
        Ecs {
            oxy_on: true,
            oxy_100: false,
            oxy_emerg: 1,
            lox_test: false,
            lox_l: LOX_FULL_L,
            lox_shown: LOX_FULL_L,
            air_source: 0,
            air_on: true,
            temp_mode: 0,
            temp_knob: 0.5,
            cabin_c: 22.5,
            anti_fog: 1,
            anti_g_test: false,
            suit: 0.0,
            cabin_ft: 0.0,
            hypoxia: 0.0,
        }
    }
}

/// What the ECS needs each step.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct EcsInputs {
    /// The jet's pressure altitude, ft; the engines running [left, right]; the outside air, °C; the load factor, g.
    pub alt_ft: f64,
    pub engines: [bool; 2],
    pub oat_c: f64,
    pub g: f64,
}

impl Ecs {
    /// A switch set: "oxy_supply", "oxy_100", "lox_test", "anti_g_test" 0 / 1; "oxy_emerg"
    /// 0 EMERGENCY, 1 NORMAL, 2 TEST MASK; "temp_mode" 0 AUTO, 1 MAN, 2 OFF;
    /// "air_source" 0 BOTH … 3 OFF; "anti_fog" 0 COLD, 1 NORMAL, 2 HOT; "temp_knob" 0…100. False for another name.
    pub fn set(&mut self, name: &str, pos: i8) -> bool {
        let b = |now: bool| super::fuel::next_pos(i8::from(now), pos, 2) == 1;
        match name {
            "oxy_supply" => self.oxy_on = b(self.oxy_on),
            "oxy_100" => self.oxy_100 = b(self.oxy_100),
            "oxy_emerg" => self.oxy_emerg = super::fuel::next_pos(self.oxy_emerg as i8, pos, 3) as u8,
            "lox_test" => self.lox_test = b(self.lox_test),
            "temp_mode" => self.temp_mode = super::fuel::next_pos(self.temp_mode as i8, pos, 3) as u8,
            "anti_g_test" => self.anti_g_test = b(self.anti_g_test),
            "air_source" => self.air_source = super::fuel::next_pos(self.air_source as i8, pos, 4) as u8,
            "anti_fog" => self.anti_fog = super::fuel::next_pos(self.anti_fog as i8, pos, 3) as u8,
            "temp_knob" => self.temp_knob = pos.clamp(0, 100) as f64 / 100.0,
            _ => return false,
        }
        true
    }

    /// A switch's position ([`Ecs::set`]'s values); None for another name.
    pub fn get(&self, name: &str) -> Option<i8> {
        Some(match name {
            "oxy_supply" => i8::from(self.oxy_on),
            "oxy_100" => i8::from(self.oxy_100),
            "oxy_emerg" => self.oxy_emerg as i8,
            "lox_test" => i8::from(self.lox_test),
            "temp_mode" => self.temp_mode as i8,
            "anti_g_test" => i8::from(self.anti_g_test),
            "air_source" => self.air_source as i8,
            "anti_fog" => self.anti_fog as i8,
            "temp_knob" => (self.temp_knob * 100.0).round() as i8,
            _ => return None,
        })
    }

    /// Bleed air reaches the ECS: AIR SOURCE not OFF with its engine (or either at BOTH) running (p. 1-143).
    pub fn air(&self, engines: [bool; 2]) -> bool {
        match self.air_source {
            0 => engines[0] || engines[1],
            1 => engines[0],
            2 => engines[1],
            _ => false,
        }
    }

    /// Oxygen reaches the mask: the supply ON with LOX left.
    pub fn oxygen(&self) -> bool {
        self.oxy_on && self.lox_l > 0.0
    }

    /// A step of `dt` s.
    pub fn step(&mut self, dt: f64, i: &EcsInputs) {
        let air = self.air(i.engines);
        self.air_on = air;
        // The cabin: the pressure schedule with bleed air, else it leaks up (down) to the jet's altitude.
        let target = if air { cabin_altitude_ft(i.alt_ft as f32) as f64 } else { i.alt_ft };
        let k = if air { 1.0 } else { 1.0 - (-dt / DEPRESS_S).exp() };
        self.cabin_ft += (target - self.cabin_ft) * k;
        // The oxygen: two crew, each on half the converter.
        if self.oxygen() {
            let col = if self.oxy_emerg != 1 { 3 } else { 1 + self.oxy_100 as usize };
            let hours = lox_hours(self.cabin_ft, col);
            self.lox_l = (self.lox_l - LOX_FULL_L / (hours * 3_600.0) * dt).max(0.0);
        }
        // The gauge's test runs the needle to 0, the release back (inferred: 2 l/s).
        let to = if self.lox_test { 0.0 } else { self.lox_l };
        self.lox_shown += (to - self.lox_shown).clamp(-2.0 * dt, 2.0 * dt);
        // Hypoxia: above 10,000 ft without oxygen it grows to unconsciousness in the time of useful consciousness.
        if !self.oxygen() && self.cabin_ft > HYPOXIA_FT {
            let tuc = TUC.iter().rev().find(|(ft, _)| self.cabin_ft >= *ft).map_or(1_800.0, |t| t.1);
            self.hypoxia = (self.hypoxia + dt / tuc).min(1.0);
        } else {
            self.hypoxia = (self.hypoxia - dt / RECOVER_S).max(0.0);
        }
        // The cockpit's temperature: AUTO holds the knob's; MAN sets the inlet air, the outside air pulls on it
        // (inferred: a quarter); no air or OFF ("no air to the cockpit", p. 1-143), it drifts to the outside's. OFF
        // keeps the pressure (inferred).
        let want = TEMP_C.0 + (TEMP_C.1 - TEMP_C.0) * self.temp_knob;
        let goal = match (air, self.temp_mode) {
            (true, 0) => want,
            (true, 1) => want + 0.25 * (i.oat_c - want),
            _ => i.oat_c,
        };
        self.cabin_c += (goal - self.cabin_c) * (1.0 - (-dt / TEMP_S).exp());
        // The anti-g suit: the test inflates it fully, else with the load factor above 2 g (inferred schedule).
        let suit = if self.anti_g_test { 1.0 } else { ((i.g - 2.0) / 5.0).clamp(0.0, 1.0) };
        self.suit += (suit - self.suit).clamp(-dt / ANTI_G_S, dt / ANTI_G_S);
    }

    /// The OXY LOW caution: the gauge's needle under 4 l (the test lights it too, p. 1-141).
    pub fn oxy_low(&self) -> bool {
        self.lox_shown < LOX_LOW_L
    }
}

/// The F-15E's own systems beside the airframe's ([`super::flight::SixDof`] carries them on a jet with the F-15E's
/// tank set): the fuel panel, the brakes and the hook, the CAS panel, the ECS and oxygen, the AHRS.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct F15Systems {
    pub fuel: super::fuel::F15Fuel,
    pub brakes: super::gear::F15Brakes,
    pub cas: super::fcs::CasPanel,
    pub ecs: Ecs,
    pub ahrs: crate::instruments::Ahrs,
    /// The latitude the AHRS's earth-rate drift takes, deg (31.5: the theatre's, Israel's centre, inferred; the game's
    /// world frame carries none).
    pub lat_deg: f64,
}

impl Default for F15Systems {
    fn default() -> F15Systems {
        F15Systems {
            fuel: Default::default(),
            brakes: Default::default(),
            cas: Default::default(),
            ecs: Default::default(),
            ahrs: Default::default(),
            lat_deg: 31.5,
        }
    }
}

impl F15Systems {
    /// A switch set by name (each part's `set`); "fuel_qty_sel" is the F-15E's quantity selector (the F-16's key).
    pub fn set(&mut self, name: &str, pos: i8, on_ground: bool) -> bool {
        let name = if name == "fuel_qty_sel" { "fuel_qty15" } else { name };
        self.fuel.set(name, pos)
            || self.brakes.set(name, pos, on_ground)
            || self.cas.set(name, pos)
            || self.ecs.set(name, pos)
            || self.ahrs.set(name, pos)
    }

    /// A switch's position by name; None for another name.
    pub fn get(&self, name: &str) -> Option<i8> {
        let name = if name == "fuel_qty_sel" { "fuel_qty15" } else { name };
        self.fuel
            .get(name)
            .or_else(|| self.brakes.get(name))
            .or_else(|| self.cas.get(name))
            .or_else(|| self.ecs.get(name))
            .or_else(|| self.ahrs.get(name))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn air_source_off_depressurises_and_hypoxia_comes_without_oxygen() {
        let mut e = Ecs::default();
        let i = EcsInputs { alt_ft: 31_000.0, engines: [true; 2], oat_c: -45.0, g: 1.0 };
        e.step(1.0, &i);
        assert!((e.cabin_ft - cabin_altitude_ft(31_000.0) as f64).abs() < 1.0);
        e.set("air_source", 3);
        for _ in 0..120 {
            e.step(1.0, &i);
        }
        assert!(e.cabin_ft > 30_900.0 && e.hypoxia == 0.0, "on oxygen");
        e.set("oxy_supply", 0);
        for _ in 0..30 {
            e.step(1.0, &i);
        }
        assert!((e.hypoxia - 0.5).abs() < 0.01, "{}", e.hypoxia);
        e.set("oxy_supply", 1);
        e.step(10.0, &i);
        assert!(e.hypoxia == 0.0 && e.cabin_c < 22.0);
        // One engine's bleed air at L ENG; the gauge's test.
        e.set("air_source", 1);
        assert!(e.air([true, false]) && !e.air([false, true]));
        e.set("lox_test", 1);
        for _ in 0..10 {
            e.step(1.0, &i);
        }
        assert!(e.oxy_low() && e.lox_shown == 0.0 && e.lox_l > 9.9);
        e.set("lox_test", 0);
        e.step(1.0, &i);
        assert!(e.oxy_low() && e.lox_shown == 2.0, "on its way back");
        for _ in 0..5 {
            e.step(1.0, &i);
        }
        assert!(!e.oxy_low() && (e.lox_shown - e.lox_l).abs() < 1e-9, "the quantity again");
    }

    #[test]
    fn the_lox_lasts_longer_on_normal() {
        let (mut a, mut b) = (Ecs::default(), Ecs { oxy_100: true, ..Ecs::default() });
        let i = EcsInputs { alt_ft: 5_000.0, engines: [true; 2], ..EcsInputs::default() };
        for _ in 0..3_600 {
            a.step(1.0, &i);
            b.step(1.0, &i);
        }
        let used = |l: f64, hours: f64| (10.0 - l - 10.0 / hours).abs() < 0.01;
        assert!(used(a.lox_l, 30.2) && used(b.lox_l, 6.8), "{} {}", a.lox_l, b.lox_l);
        assert!((lox_hours(22_500.0, 2) - 15.4).abs() < 1e-9 && lox_hours(50_000.0, 3) == 12.8);
    }
}
