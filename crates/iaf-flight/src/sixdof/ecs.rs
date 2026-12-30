//! A jet's environmental control and oxygen: the air source and the cabin's pressure, the cockpit temperature, the
//! windshield's or canopy's fog, the anti-g valve's test, the oxygen regulator and its liquid oxygen (LOX) converter or
//! generator, and hypoxia without oxygen. One system for every jet; what differs is its definition's `ecs`
//! ([`EcsSpec`]). Sources: the F-15E's TO 1F-15E-1 pp. 1-141 to 1-147 (docs/f15i.md §4.1), the F-16's T.O. GR1F-16CJ-1
//! pp. 1-78 to 1-82 and 1-177 to 1-180, the F-35I's modern-iaf/docs/cockpit.md §5.14. Icing is not modelled: the
//! anti-ice switches move only.

use crate::airframe::{EcsSpec, Oxygen};
use crate::instruments::cabin_altitude_ft;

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
/// The hypoxia past which the crew no longer flies the jet (inferred).
const UNCONSCIOUS: f64 = 0.95;
/// The cockpit temperature's time constant, s (inferred: the manuals give no figure).
const TEMP_S: f64 = 60.0;
/// The cockpit's air past which the crew says so (°C; inferred).
const HOT_C: f64 = 30.0;
const COLD_C: f64 = 10.0;
/// The anti-g test's suit inflation, 0…1 per s (inferred).
const ANTI_G_S: f64 = 1.0;

/// The cockpit's smoke, s: from none to full with its source on, from full to none under the emergency vent and by the
/// cabin's own air once the source is off, and to unconsciousness breathing it (inferred: the TO gives no times).
const SMOKE_S: f64 = 25.0;
const SMOKE_VENT_S: f64 = 15.0;
const SMOKE_CLEAR_S: f64 = 90.0;
const SMOKE_TUC_S: f64 = 180.0;

/// The windshield's fog (inferred throughout: the TO names the anti-fog air and "a condition where windshield fogging
/// is anticipated", p. 1-143, no figures): the glass follows the outside air (time constant, s), mists when it is this
/// much colder than that air (°C) without enough anti-fog air, and clears on it (s from full, NORMAL and HOT).
const GLASS_S: f64 = 180.0;
const FOG_DT_C: f64 = 8.0;
const FOG_ON_S: f64 = 20.0;
const FOG_CLEAR_S: f64 = 30.0;
const FOG_CLEAR_HOT_S: f64 = 8.0;
/// A DEFOG lever (MIN 0 … MAX 1; the F-16's, the F-35I's) under the first gives too little air to keep the glass clear,
/// from the second on the most (inferred).
const DEFOG: (f64, f64) = (0.25, 0.75);
/// The regulator's supply pressure with oxygen left, psi (FlightGear's F-16).
const OXY_PSI: f64 = 75.0;

/// The hours 5 l last one crew member ([`Oxygen::Lox`]'s table, column `col`) at a cabin altitude, straight between its
/// rows.
fn lox_hours(hours: &[[f64; 3]; 8], cabin_ft: f64, col: usize) -> f64 {
    let x = (cabin_ft / 5_000.0).clamp(0.0, 7.0);
    let i = (x as usize).min(6);
    hours[i][col] + (hours[i + 1][col] - hours[i][col]) * (x - i as f64)
}

/// The ECS panel, the oxygen regulator and their state.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Ecs {
    /// The jet's definition.
    pub spec: &'static EcsSpec,
    /// The regulator's supply lever (0 OFF, 1 ON, 2 the F-16's PBG), diluter at 100 %, the emergency lever (0 EMERGENCY,
    /// 1 NORMAL, 2 TEST MASK: both ends give oxygen under pressure, p. 1-141); the LOX gauge's test held.
    pub oxy_supply: u8,
    pub oxy_100: bool,
    pub oxy_emerg: u8,
    pub lox_test: bool,
    /// The LOX left, l, and the gauge's needle (it runs down to 0 under the test and back).
    pub lox_l: f64,
    pub lox_shown: f64,
    /// The air source's position ([`EcsSpec::air_source`]'s index); conditioned air reaching the cockpit at the last step.
    pub air_source: u8,
    /// The F-35I's IPP shut down (its switch at OFF or IPP EMER OFF, `SixDof::start_switch`): its pressurisation and
    /// oxygen generator with it.
    pub ipp_cut: bool,
    pub air_on: bool,
    /// The cockpit temperature switch (0 AUTO, 1 MAN, 2 OFF), its knob 0…1 (cold…hot), and the cockpit's
    /// temperature, °C.
    pub temp_mode: u8,
    pub temp_knob: f64,
    pub cabin_c: f64,
    /// The anti-fog switch: 0 COLD, 1 NORMAL, 2 HOT (the cockpit's node's order).
    pub anti_fog: u8,
    /// The DEFOG lever, 0 MIN … 1 MAX, on a jet with one in the anti-fog switch's place.
    pub defog: f64,
    /// The emergency vent handle pulled: the cabin dumped, ram air in the cockpit, hot anti-fog air (p. 1-143).
    pub emer_vent: bool,
    /// The canopy jettisoned (the internal jettison handle, pulled aft, stays: p. 1-158).
    pub canopy_off: bool,
    /// The windshield's glass, °C (None before the first step), and its fog 0…1.
    pub glass_c: Option<f64>,
    pub fog: f64,
    /// The anti-g valve's test button held, and the suit's inflation 0…1.
    pub anti_g_test: bool,
    pub suit: f64,
    /// The smoke in the cockpit, 0 … 1.
    pub smoke: f64,
    /// Bleed air in the last step (the suit's too).
    pub bleed: bool,
    /// The cabin's altitude, ft, and the crew's hypoxia 0 (none) … 1 (unconscious).
    pub cabin_ft: f64,
    pub hypoxia: f64,
}

impl Ecs {
    /// `spec`'s jet as a flight starts, cold or hot: oxygen on, the air source at its start position, the fog's control
    /// where it keeps the glass clear.
    pub fn new(spec: &'static EcsSpec) -> Ecs {
        let lox = match spec.oxygen {
            Oxygen::Lox { full_l, .. } => full_l,
            Oxygen::Generator => 0.0,
        };
        Ecs {
            spec,
            oxy_supply: 1,
            oxy_100: false,
            oxy_emerg: 1,
            lox_test: false,
            lox_l: lox,
            lox_shown: lox,
            air_source: spec.air_start,
            ipp_cut: false,
            air_on: true,
            temp_mode: 0,
            temp_knob: 0.5,
            cabin_c: (spec.temp_c[0] + spec.temp_c[1]) / 2.0,
            anti_fog: 1,
            defog: 0.5,
            emer_vent: false,
            canopy_off: false,
            glass_c: None,
            fog: 0.0,
            anti_g_test: false,
            suit: 0.0,
            smoke: 0.0,
            bleed: false,
            cabin_ft: 0.0,
            hypoxia: 0.0,
        }
    }
}

/// What the ECS needs each step.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct EcsInputs {
    /// The jet's pressure altitude, ft; the engines giving bleed air [left, right] (the F-35I's: its IPP running); the
    /// outside air, °C; the load factor, g.
    pub alt_ft: f64,
    pub engines: [bool; 2],
    pub oat_c: f64,
    pub g: f64,
    /// A source of smoke in the cockpit: oil in its conditioned air, an electrical one.
    pub smoke_oil: bool,
    pub smoke_electrical: bool,
}

impl Ecs {
    /// The jet has switch `name`.
    fn has(&self, name: &str) -> bool {
        self.spec.switches.iter().any(|s| s == name)
    }

    /// A switch set: "oxy_supply" 0 OFF, 1 ON, 2 PBG (-1: OFF / ON); "oxy_100", "lox_test", "anti_g_test" 0 / 1;
    /// "oxy_emerg" 0 EMERGENCY, 1 NORMAL, 2 TEST MASK; "temp_mode" 0 AUTO, 1 MAN, 2 OFF; "air_source" and "cabin_press"
    /// (the F-35I's name for it) [`EcsSpec::air_source`]'s index; "anti_fog" 0 COLD, 1 NORMAL, 2 HOT; "emer_vent" 0 / 1;
    /// "canopy_jett" 1 (once); "temp_knob", "defog" 0…100. False for another name, or one the jet lacks.
    pub fn set(&mut self, name: &str, pos: i8) -> bool {
        if !self.has(name) {
            return false;
        }
        let b = |now: bool| super::fuel::next_pos(i8::from(now), pos, 2) == 1;
        match name {
            "oxy_supply" if pos < 0 => self.oxy_supply = u8::from(self.oxy_supply == 0),
            "oxy_supply" => self.oxy_supply = pos.min(2) as u8,
            "oxy_100" => self.oxy_100 = b(self.oxy_100),
            "oxy_emerg" => self.oxy_emerg = super::fuel::next_pos(self.oxy_emerg as i8, pos, 3) as u8,
            "lox_test" => self.lox_test = b(self.lox_test),
            "temp_mode" => self.temp_mode = super::fuel::next_pos(self.temp_mode as i8, pos, 3) as u8,
            "anti_g_test" => self.anti_g_test = b(self.anti_g_test),
            "air_source" | "cabin_press" => {
                let n = self.spec.air_source.len() as i8;
                self.air_source = super::fuel::next_pos(self.air_source as i8, pos, n) as u8;
            }
            "defog" => self.defog = pos.clamp(0, 100) as f64 / 100.0,
            "anti_fog" => self.anti_fog = super::fuel::next_pos(self.anti_fog as i8, pos, 3) as u8,
            "emer_vent" => self.emer_vent = b(self.emer_vent),
            "canopy_jett" => self.canopy_off |= pos != 0,
            "temp_knob" => self.temp_knob = pos.clamp(0, 100) as f64 / 100.0,
            _ => return false,
        }
        true
    }

    /// A switch's position ([`Ecs::set`]'s values); None for another name, or one the jet lacks.
    pub fn get(&self, name: &str) -> Option<i8> {
        if !self.has(name) {
            return None;
        }
        Some(match name {
            "oxy_supply" => self.oxy_supply as i8,
            "oxy_100" => i8::from(self.oxy_100),
            "oxy_emerg" => self.oxy_emerg as i8,
            "lox_test" => i8::from(self.lox_test),
            "temp_mode" => self.temp_mode as i8,
            "anti_g_test" => i8::from(self.anti_g_test),
            "air_source" | "cabin_press" => self.air_source as i8,
            "defog" => (self.defog * 100.0).round() as i8,
            "anti_fog" => self.anti_fog as i8,
            "emer_vent" => i8::from(self.emer_vent),
            "canopy_jett" => i8::from(self.canopy_off),
            "temp_knob" => (self.temp_knob * 100.0).round() as i8,
            _ => return None,
        })
    }

    /// The engines the air source's position takes bleed air from, none with the IPP shut down.
    pub fn source(&self) -> [bool; 2] {
        if self.ipp_cut { [false; 2] } else { self.spec.air_source[self.air_source as usize].engines }
    }

    /// Bleed air reaches the ECS: the air source at a position whose engine (either, with both) runs (p. 1-143).
    pub fn air(&self, engines: [bool; 2]) -> bool {
        let from = self.source();
        (from[0] && engines[0]) || (from[1] && engines[1])
    }

    /// Ram air cools the avionics: the air source or the cockpit temperature switch at OFF, or the vent handle pulled
    /// (TO 1F-15E-1 p. 1-140; TO 1F-15A-1 p. 3-19).
    pub fn ram_air(&self) -> bool {
        self.source() == [false; 2] || self.temp_mode == 2 || self.emer_vent
    }

    /// Outside air blows through the cockpit and carries its smoke out: the vent handle, or the air source at a
    /// position that vents ([`crate::airframe::AirSource::vent`]).
    pub fn venting(&self) -> bool {
        self.emer_vent || self.spec.air_source[self.air_source as usize].vent
    }

    /// Oxygen reaches the mask: the supply on with LOX left; a generator's backup supply holds it when it stops.
    pub fn oxygen(&self) -> bool {
        match self.spec.oxygen {
            Oxygen::Lox { .. } => self.oxy_supply > 0 && self.lox_l > 0.0,
            Oxygen::Generator => true,
        }
    }

    /// The regulator's supply pressure gauge, psi: none with the converter empty.
    pub fn oxy_psi(&self) -> f64 {
        if self.lox_l > 0.0 { OXY_PSI } else { 0.0 }
    }

    /// A step of `dt` s.
    pub fn step(&mut self, dt: f64, i: &EcsInputs) {
        // The vent handle shuts the cockpit's ECS air; the anti-fog air stays.
        let bleed = self.air(i.engines);
        self.bleed = bleed;
        let air = bleed && !self.emer_vent && !self.canopy_off;
        self.air_on = air;
        // The cabin: the pressure schedule with bleed air, else (and with the air source's dump valve open) it leaks up
        // (down) to the jet's altitude.
        let held = air && self.spec.air_source[self.air_source as usize].pressure;
        let target = if held { cabin_altitude_ft(i.alt_ft as f32) as f64 } else { i.alt_ft };
        let k = if held || self.canopy_off { 1.0 } else { 1.0 - (-dt / DEPRESS_S).exp() };
        self.cabin_ft += (target - self.cabin_ft) * k;
        // The liquid oxygen, shared by the crew.
        if let Oxygen::Lox { crew, hours, .. } = &self.spec.oxygen
            && self.oxygen()
        {
            let col = if self.oxy_emerg != 1 { 2 } else { self.oxy_100 as usize };
            let hours = lox_hours(hours, self.cabin_ft, col);
            self.lox_l = (self.lox_l - crew * 5.0 / (hours * 3_600.0) * dt).max(0.0);
        }
        // The gauge's test runs the needle to 0, the release back (inferred: 2 l/s).
        let to = if self.lox_test { 0.0 } else { self.lox_l };
        self.lox_shown += (to - self.lox_shown).clamp(-2.0 * dt, 2.0 * dt);
        // The smoke: the vent carries it out faster than a source makes it (inferred), the canopy gone at once.
        let source = i.smoke_electrical || i.smoke_oil && air;
        self.smoke = match (self.canopy_off, self.venting(), source) {
            (true, ..) => 0.0,
            (_, true, _) => self.smoke - dt / SMOKE_VENT_S,
            (.., true) => self.smoke + dt / SMOKE_S,
            _ => self.smoke - dt / SMOKE_CLEAR_S,
        }
        .clamp(0.0, 1.0);
        // The mask on cockpit air (the diluter at NORM without EMERGENCY's pressure) breathes the smoke; a jet without
        // the regulator's switches gives its pilot oxygen alone (the F-35I; inferred).
        let pure = !self.has("oxy_100") || self.oxy_100 || self.oxy_emerg == 0;
        let choking = self.smoke > 0.5 && !(self.oxygen() && pure);
        // Hypoxia: above 10,000 ft without oxygen it grows to unconsciousness in the time of useful consciousness.
        if !self.oxygen() && self.cabin_ft > HYPOXIA_FT {
            let tuc = TUC.iter().rev().find(|(ft, _)| self.cabin_ft >= *ft).map_or(1_800.0, |t| t.1);
            self.hypoxia = (self.hypoxia + dt / tuc).min(1.0);
        } else if choking {
            self.hypoxia = (self.hypoxia + dt / SMOKE_TUC_S).min(1.0);
        } else {
            self.hypoxia = (self.hypoxia - dt / RECOVER_S).max(0.0);
        }
        // The cockpit's temperature: AUTO holds the knob's; MAN sets the inlet air, the outside air pulls on it
        // (inferred: a quarter); no air or OFF ("no air to the cockpit", p. 1-143), it drifts to the outside's. OFF
        // keeps the pressure (inferred).
        let [cold, hot] = self.spec.temp_c;
        let want = cold + (hot - cold) * self.temp_knob;
        let goal = match (air, self.temp_mode) {
            (true, 0) => want,
            (true, 1) => want + 0.25 * (i.oat_c - want),
            (true, _) => self.spec.temp_off_c.unwrap_or(i.oat_c),
            _ => i.oat_c,
        };
        self.cabin_c += (goal - self.cabin_c) * (1.0 - (-dt / TEMP_S).exp());
        // The windshield: COLD's air is the temperature knob's (its lower half too cold to keep the glass clear).
        let glass = self.glass_c.unwrap_or(i.oat_c);
        let glass = glass + (i.oat_c - glass) * (1.0 - (-dt / GLASS_S).exp());
        self.glass_c = Some(glass);
        // A DEFOG lever's jet mists only where the pilot set it to: the lever toward MIN, or an air source without bleed
        // air (inferred: an engine out alone leaves the glass clear, so that no failure blinds a correct cockpit).
        let lever = self.has("defog");
        let clear_s = match (bleed, self.emer_vent, self.anti_fog) {
            _ if lever && (self.source() == [false; 2] || self.defog < DEFOG.0) => None,
            _ if lever => Some(if self.defog < DEFOG.1 { FOG_CLEAR_S } else { FOG_CLEAR_HOT_S }),
            (false, ..) => None,
            (true, true, _) | (true, false, 2) => Some(FOG_CLEAR_HOT_S),
            (true, false, 0) if self.temp_knob < 0.5 => None,
            _ => Some(FOG_CLEAR_S),
        };
        self.fog = match clear_s {
            Some(s) => (self.fog - dt / s).max(0.0),
            None if i.oat_c - glass > FOG_DT_C => (self.fog + dt / FOG_ON_S).min(1.0),
            None => (self.fog - dt / FOG_CLEAR_S).max(0.0),
        };
        if lever && self.canopy_off {
            self.fog = 0.0; // the glass itself is gone (the F-16's one-piece canopy)
        }
        // The anti-g suit: the test inflates it fully, else with the load factor above 2 g (inferred schedule).
        let suit = match (bleed, self.anti_g_test) {
            (false, _) => 0.0,
            (_, true) => 1.0,
            _ => ((i.g - 2.0) / 5.0).clamp(0.0, 1.0),
        };
        self.suit += (suit - self.suit).clamp(-dt / ANTI_G_S, dt / ANTI_G_S);
    }

    /// What the crew feels of the cockpit's air: "hot", "cold" or "".
    pub fn felt(&self) -> &'static str {
        match self.cabin_c {
            c if c > HOT_C => "hot",
            c if c < COLD_C => "cold",
            _ => "",
        }
    }

    /// Hypoxia has taken the crew's consciousness (they come to as it falls back).
    pub fn unconscious(&self) -> bool {
        self.hypoxia > UNCONSCIOUS
    }

    /// The OXY LOW caution: the gauge's needle under its level (the test lights it too, p. 1-141).
    pub fn oxy_low(&self) -> bool {
        matches!(self.spec.oxygen, Oxygen::Lox { low_l, .. } if self.lox_shown < low_l)
    }
}

/// The F-15E's own systems beside the airframe's ([`super::flight::SixDof`] carries them on a jet with the F-15E's
/// tank set): the fuel panel, the brakes and the hook, the CAS panel, the AHRS.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct F15Systems {
    pub fuel: super::fuel::F15Fuel,
    pub brakes: super::gear::F15Brakes,
    pub cas: super::fcs::CasPanel,
    pub ahrs: crate::instruments::Ahrs,
    /// The latitude the AHRS's earth-rate drift takes, deg (31.5: the theatre's, Israel's centre, inferred; the game's
    /// world frame carries none).
    pub lat_deg: f64,
    /// The standby attitude indicator.
    pub standby: super::standby::Standby,
    /// The ejection controls' safety lever at ARMED (TO 1F-15E-1 section I, "Ejection controls safety lever"); LOCKED
    /// on a cold jet.
    pub seat_armed: bool,
}

impl Default for F15Systems {
    fn default() -> F15Systems {
        F15Systems {
            fuel: Default::default(),
            brakes: Default::default(),
            cas: Default::default(),
            ahrs: Default::default(),
            lat_deg: 31.5,
            standby: Default::default(),
            seat_armed: true,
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
            || self.ahrs.set(name, pos)
            || match name {
                "seat_arm" => {
                    self.seat_armed = if pos < 0 { !self.seat_armed } else { pos > 0 };
                    true
                }
                "sby_cage" => {
                    self.standby.caged = pos > 0;
                    true
                }
                _ => false,
            }
    }

    /// A switch's position by name; None for another name.
    pub fn get(&self, name: &str) -> Option<i8> {
        let name = if name == "fuel_qty_sel" { "fuel_qty15" } else { name };
        self.fuel
            .get(name)
            .or_else(|| self.brakes.get(name))
            .or_else(|| self.cas.get(name))
            .or_else(|| self.ahrs.get(name))
            .or_else(|| match name {
                "seat_arm" => Some(i8::from(self.seat_armed)),
                "sby_cage" => Some(i8::from(self.standby.caged)),
                _ => None,
            })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn jet(id: &str) -> Ecs {
        Ecs::new(crate::airframe::get(id).unwrap().ecs.as_ref().unwrap())
    }

    /// The F-15E's hours table.
    fn table() -> &'static [[f64; 3]; 8] {
        match &jet("f15i").spec.oxygen {
            Oxygen::Lox { hours, .. } => hours,
            Oxygen::Generator => panic!(),
        }
    }

    #[test]
    fn air_source_off_depressurises_and_hypoxia_comes_without_oxygen() {
        let mut e = jet("f15i");
        let i = EcsInputs { alt_ft: 31_000.0, engines: [true; 2], oat_c: -45.0, g: 1.0, ..EcsInputs::default() };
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
        let (mut a, mut b) = (jet("f15i"), Ecs { oxy_100: true, ..jet("f15i") });
        let i = EcsInputs { alt_ft: 5_000.0, engines: [true; 2], ..EcsInputs::default() };
        for _ in 0..3_600 {
            a.step(1.0, &i);
            b.step(1.0, &i);
        }
        let used = |l: f64, hours: f64| (10.0 - l - 10.0 / hours).abs() < 0.01;
        assert!(used(a.lox_l, 30.2) && used(b.lox_l, 6.8), "{} {}", a.lox_l, b.lox_l);
        assert!((lox_hours(table(), 22_500.0, 1) - 15.4).abs() < 1e-9 && lox_hours(table(), 50_000.0, 2) == 12.8);
    }

    #[test]
    fn the_windshield_fogs_on_cold_air_and_hot_or_the_vent_clears_it() {
        let mut e = jet("f15i");
        let high = EcsInputs { alt_ft: 30_000.0, engines: [true; 2], oat_c: -44.0, g: 1.0, ..EcsInputs::default() };
        let low = EcsInputs { alt_ft: 1_000.0, engines: [true; 2], oat_c: 25.0, g: 1.0, ..EcsInputs::default() };
        let run = |e: &mut Ecs, i: &EcsInputs, s: u32| (0..s).for_each(|_| e.step(1.0, i));
        // NORMAL (the start's position) never mists.
        run(&mut e, &high, 600);
        run(&mut e, &low, 30);
        assert!(e.fog == 0.0);
        e.set("anti_fog", 0);
        e.set("temp_knob", 0);
        run(&mut e, &high, 600);
        run(&mut e, &low, 30);
        assert!(e.fog > 0.9, "{}", e.fog);
        e.set("anti_fog", 2);
        run(&mut e, &low, 10);
        assert!(e.fog == 0.0);
        // The vent handle dumps the cabin, shuts the cockpit's air and blows hot anti-fog air.
        e.set("anti_fog", 0);
        run(&mut e, &high, 600);
        run(&mut e, &low, 30);
        e.set("emer_vent", 1);
        run(&mut e, &low, 10);
        assert!(e.fog == 0.0 && !e.air_on && e.cabin_ft < 1_100.0);
        // The canopy jettisoned: the cockpit at the jet's altitude at once, and the handle stays pulled.
        e.set("canopy_jett", 1);
        e.set("canopy_jett", 0);
        e.step(0.1, &high);
        assert!(e.get("canopy_jett") == Some(1) && (e.cabin_ft - 30_000.0).abs() < 1.0);
    }

    #[test]
    fn no_suit_without_bleed_air_and_no_crew_without_oxygen() {
        let mut e = jet("f15i");
        let i = EcsInputs { alt_ft: 40_000.0, engines: [true; 2], oat_c: -56.0, g: 6.0, ..EcsInputs::default() };
        e.step(2.0, &i);
        assert!(e.suit > 0.7);
        e.set("air_source", 3);
        e.set("oxy_supply", 0);
        e.step(2.0, &i);
        assert!(e.suit == 0.0 && !e.unconscious());
        (0..60).for_each(|_| e.step(1.0, &i));
        assert!(e.unconscious());
    }

    /// Every jet with its switches as the flight starts: 40,000 ft and back down for the runway, an engine out on the
    /// way, a start on the ground with the engine off: nobody passes out, nothing mists, no OXY LOW.
    #[test]
    fn a_normal_flight_never_punishes_the_crew() {
        for id in ["f16", "f16i", "f35i", "f15i", "f15c"] {
            let mut e = jet(id);
            let run = |e: &mut Ecs, s: u32, alt_ft: f64, on: bool| {
                let i = EcsInputs {
                    alt_ft,
                    engines: [on; 2],
                    oat_c: 15.0 - 0.00198 * alt_ft,
                    g: 1.0,
                    ..EcsInputs::default()
                };
                for _ in 0..s {
                    e.step(1.0, &i);
                    assert!(e.hypoxia == 0.0 && !e.oxy_low() && e.oxygen(), "{id} at {alt_ft}");
                }
            };
            run(&mut e, 1_800, 4_500.0, false);
            run(&mut e, 600, 100.0, true);
            run(&mut e, 7_200, 40_000.0, true);
            run(&mut e, 600, 500.0, true);
            assert!(e.fog == 0.0 && e.felt() == "", "{id}: {} {}", e.fog, e.cabin_c);
            run(&mut e, 600, 40_000.0, true);
            run(&mut e, 300, 30_000.0, false);
            assert!(e.cabin_ft > 29_000.0, "{id}: no bleed air, no pressure");
            // An engine out leaves the F-16s' and the F-35I's glass clear.
            run(&mut e, 120, 2_000.0, false);
            assert!(e.fog == 0.0 || id.starts_with("f15"), "{id}");
        }
    }

    #[test]
    fn the_f16s_regulator_air_source_and_canopy() {
        let mut e = jet("f16i");
        assert_eq!(e.spec, jet("f16").spec, "the F-16s share it");
        let high = EcsInputs { alt_ft: 35_000.0, engines: [true; 2], oat_c: -54.0, g: 1.0, ..EcsInputs::default() };
        let low = EcsInputs { alt_ft: 1_000.0, engines: [true; 2], oat_c: 15.0, g: 1.0, ..EcsInputs::default() };
        let run = |e: &mut Ecs, i: &EcsInputs, s: u32| (0..s).for_each(|_| e.step(1.0, i));
        // Two crew on 5 l: half the table's hours for one (T.O. GR1F-16CJ-1 figure 1-72).
        e.set("oxy_100", 1);
        run(&mut e, &low, 3_600);
        assert!((5.0 - e.lox_l - 10.0 / 8.53).abs() < 0.01, "{}", e.lox_l);
        // DUMP: conditioned air and no pressure; on oxygen no harm, the lever at OFF the crew passes out.
        assert!(e.set("air_source", 2) && e.spec.air_source[2].name == "DUMP");
        run(&mut e, &high, 200);
        assert!(e.cabin_ft > 34_900.0 && e.air_on && e.hypoxia == 0.0);
        e.set("oxy_supply", 0);
        run(&mut e, &high, 60);
        assert!(e.unconscious());
        e.set("oxy_supply", 2);
        run(&mut e, &high, 20);
        assert!(e.hypoxia == 0.0 && e.get("oxy_supply") == Some(2), "PBG");
        // An empty converter.
        e.lox_l = 0.0;
        run(&mut e, &high, 60);
        assert!(e.unconscious() && e.oxy_low() && e.oxy_psi() == 0.0);
        // DEFOG at MIN mists on the way down, MAX clears; no F-15 switch, no F-15 anti-fog.
        let mut e = jet("f16");
        assert!(!e.set("anti_fog", 0) && !e.set("emer_vent", 1) && e.get("temp_knob").is_none());
        e.set("defog", 0);
        run(&mut e, &high, 600);
        run(&mut e, &low, 30);
        assert!(e.fog > 0.9);
        e.set("defog", 100);
        run(&mut e, &low, 10);
        assert!(e.fog == 0.0);
        // Jettisoned: no pressure, no glass to mist.
        e.set("defog", 0);
        run(&mut e, &high, 600);
        assert!(e.set("canopy_jett", 1));
        run(&mut e, &low, 30);
        assert!(e.fog == 0.0 && e.cabin_ft == 1_000.0);
    }

    #[test]
    fn the_f35i_lives_on_its_ipp() {
        let mut e = jet("f35i");
        let high = EcsInputs { alt_ft: 35_000.0, engines: [true; 2], oat_c: -54.0, g: 1.0, ..EcsInputs::default() };
        let run = |e: &mut Ecs, s: u32| (0..s).for_each(|_| e.step(1.0, &high));
        run(&mut e, 1);
        assert!(e.cabin_ft < 20_000.0);
        e.ipp_cut = true;
        run(&mut e, 200);
        assert!(e.cabin_ft > 34_900.0 && e.oxygen() && e.hypoxia == 0.0, "the backup oxygen");
        e.ipp_cut = false;
        run(&mut e, 1);
        assert!(e.cabin_ft < 20_000.0);
        assert!(e.set("cabin_press", 0));
        run(&mut e, 200);
        assert!(e.cabin_ft > 34_900.0, "DUMP");
        assert!(!e.set("canopy_jett", 1) && !e.set("oxy_supply", 0) && !e.oxy_low(), "none of these");
    }
}
