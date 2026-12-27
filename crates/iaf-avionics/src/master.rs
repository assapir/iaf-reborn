//! The master and HUD modes of the selected store (docs/weapons.md §4; `FUN_0044ec80`, the store keys `FUN_00449810`
//! / `FUN_0044a220`, the MFD page of the mode `FUN_00449810`).

use crate::stores::{GUN, SHELL};

/// The master mode (W+0x..).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Master {
    #[default]
    Nav = 0,
    Bombs = 1,
    AgGun = 2,
    AaGun = 3,
    Missiles = 4,
    LaserBomb = 5,
    Tv = 6,
}

/// The HUD mode.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Hud {
    #[default]
    Nav = 0,
    /// SRM: the IR seeker.
    Srm = 1,
    /// MRM: the radar missiles' circle.
    Mrm = 2,
    /// The AA gun's LCOS.
    AaGun = 3,
    /// The AG gun's strafe pipper.
    AgGun = 4,
    /// CCIP bombs.
    Ccip = 5,
    /// Laser bombs with the FLIR pod.
    Laser = 6,
    Tv = 7,
    Harm = 8,
}

impl Hud {
    pub fn from_index(i: i64) -> Self {
        [Hud::Nav, Hud::Srm, Hud::Mrm, Hud::AaGun, Hud::AgGun, Hud::Ccip, Hud::Laser, Hud::Tv, Hud::Harm]
            .get(usize::try_from(i).unwrap_or(0))
            .copied()
            .unwrap_or_default()
    }
}

pub fn is_aa_missile(type_code: i64) -> bool {
    matches!(type_code, 570 | 580 | 600 | 610)
}

/// What the M key did.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MasterKey {
    Aa,
    Ag,
    Nav,
}

#[derive(Clone, Copy, Debug, Default)]
pub struct Modes {
    pub master: Master,
    pub prev: Master,
    /// The M key's NAV → AA → AG cycle.
    cycle: u8,
    pub hud: Hud,
    /// Ours, Modern IAF's F-16s: the DGFT / MSL OVRD switch's position ([`Modes::throw_override`]).
    pub over: Override,
    /// Ours: the MASTER ARM switch ([`MasterArm`]).
    pub arm: MasterArm,
}

impl Modes {
    /// `FUN_0044ec80`: the master and HUD mode of a store type; `aa_key` = reached by ']'. None (660 / nothing): the
    /// mode stays.
    pub fn for_store(type_code: i64, aa_key: bool, flir_pod: bool) -> Option<(Master, Hud)> {
        Some(match type_code {
            500 | 510 | 560 => (Master::Bombs, Hud::Ccip),
            GUN if aa_key => (Master::AaGun, Hud::AaGun),
            GUN => (Master::AgGun, Hud::AgGun),
            570 | 580 => (Master::Missiles, Hud::Srm),
            600 | 610 => (Master::Missiles, Hud::Mrm),
            590 => (Master::Missiles, Hud::Harm),
            650 => (Master::LaserBomb, if flir_pod { Hud::Laser } else { Hud::Ccip }),
            635 | 640 => (Master::Tv, Hud::Tv),
            _ => return None,
        })
    }

    /// The M key's cycle position: 0 NAV, 1 AA, 2 AG.
    pub fn cycle(&self) -> u8 {
        self.cycle
    }

    /// A new master mode; the previous one is kept when it changes. The HUD mode is the host's to set (its seeker
    /// side effects).
    pub fn set_master(&mut self, m: Master) {
        if m != self.master {
            self.prev = self.master;
        }
        self.master = m;
    }

    /// ']' (event 0x3e): the AA store cycles unless an AA missile is already selected in NAV (the gun counts as AA
    /// unless the last mode was the AG gun).
    pub fn aa_key_cycles(&self, type_code: i64) -> bool {
        let aa = is_aa_missile(type_code) && !(type_code == GUN && self.prev == Master::AgGun);
        self.master != Master::Nav || !aa || type_code == SHELL
    }

    /// '[' (event 0x3c): the AG store cycles unless a non-AA store is already selected in NAV.
    pub fn ag_key_cycles(&self, type_code: i64) -> bool {
        let ag = !is_aa_missile(type_code) && !(type_code != 0 && self.prev == Master::AaGun);
        self.master != Master::Nav || !ag || type_code == SHELL
    }

    /// Ours: the F-16's ICP A-A (`aa`) or A-G button. In that master mode already it returns to NAV, true (the MLU
    /// pilot's guide, "Master Mode Control": "A second depression of the current master mode push-button returns the
    /// master mode to NAV"); else false, the store key's work. The HARM's mode is an A-G one.
    pub fn icp_button(&mut self, aa: bool) -> bool {
        let in_aa = self.master == Master::AaGun || (self.master == Master::Missiles && self.hud != Hud::Harm);
        let back = self.master != Master::Nav && in_aa == aa;
        if back {
            self.nav_key(Master::Nav);
        }
        back
    }

    /// Ours: the DGFT / MSL OVRD switch thrown toward `to` over `stations` ([type, count] each): its new position, the
    /// station and the radar mode it selects ([`Override`]).
    pub fn throw_override(&mut self, to: Override, stations: &[(i64, i64)]) -> (Override, Option<usize>, Option<i64>) {
        self.over = self.over.throw(to);
        (self.over, self.over.station(stations), self.over.radar_mode())
    }

    /// The master-mode keys (M, N, '[') act: not while the DGFT / MSL OVRD switch is thrown, which holds the A-A mode
    /// until it is centred (inferred from dash-34's "override": the switch, not the mode buttons, sets the mode).
    pub fn mode_keys_free(&self) -> bool {
        self.over == Override::Off
    }

    /// M (event 0x63): NAV → AA → AG → NAV; at NAV the master mode goes NAV here.
    pub fn master_key(&mut self) -> MasterKey {
        self.cycle = (self.cycle + 1) % 3;
        match self.cycle {
            1 => MasterKey::Aa,
            2 => MasterKey::Ag,
            _ => {
                self.prev = self.master;
                self.master = Master::Nav;
                MasterKey::Nav
            }
        }
    }

    /// N (event 0x62): the master mode `m`, previous kept unconditionally.
    pub fn nav_key(&mut self, m: Master) {
        self.prev = self.master;
        self.master = m;
    }

    /// `FUN_00449810`: the MFD page of the master mode (NAV 0; bombs / AG gun stores 1; AA gun radar 2; IR missiles
    /// none; radar missiles 2; HARM 10; laser bombs with the FLIR pod 6, else 1; TV weapons 5).
    pub fn mfd_page(&self, type_code: i64, flir_pod: bool) -> Option<u8> {
        match self.master {
            Master::Nav => Some(0),
            Master::Bombs | Master::AgGun => Some(1),
            Master::AaGun => Some(2),
            Master::Missiles => match type_code {
                600 | 610 => Some(2),
                590 => Some(10),
                _ => None,
            },
            Master::LaserBomb => Some(if flir_pod { 6 } else { 1 }),
            Master::Tv => Some(5),
        }
    }
}

/// The M key's MFD pages (`FUN_0044a240` case 0x63 after `FUN_00449810`, `LAB_0044b9fb`) for the cycle position
/// (0 NAV, 1 AA, 2 AG), slot by slot (`ctl+0x68 + i·4`; slot 0 = Left). `n` = active MFDs (`ctl+0x14`: 3, 2, any
/// other count sets slot 0 only), `panel_rwr` = the cockpit's panel RWR (`ctl+0x18`), `harm` = a 590 selected (AG:
/// the HARM page 10 instead of the stores page).
/// NAV: radar / NAV / TSD, 2: radar / TSD, 1: TSD. AA: radar / RWR / TSD, 2: radar / (TSD with a panel RWR, else
/// RWR), 1: radar. AG: radar / stores / TSD, 2: radar / stores, 1: stores.
pub fn m_key_pages(cycle: u8, n: usize, panel_rwr: bool, harm: bool) -> Vec<u8> {
    let ag = if harm { 10 } else { 1 };
    match (cycle, n) {
        (0, 3) => vec![2, 0, 3],
        (0, 2) => vec![2, 3],
        (0, _) => vec![3],
        (1, 3) => vec![2, 7, 3],
        (1, 2) => vec![2, if panel_rwr { 3 } else { 7 }],
        (1, _) => vec![2],
        (_, 3) => vec![2, ag, 3],
        (_, 2) => vec![2, ag],
        _ => vec![ag],
    }
}

/// `FUN_00449f20`: the slot a master mode's page goes to when no active MFD shows it (`FUN_00449f90`), from the
/// active MFDs' pages (slot 0 = Left). The first slot not showing the radar (2); all three on the radar: slot 0.
/// Two MFDs both on the radar: `None` (the exe writes the unused slot `ctl+0x70`, so no MFD shows the page).
pub fn free_slot(pages: &[i64]) -> Option<usize> {
    match pages {
        [a, b] if *a == 2 && *b == 2 => None,
        [_, _] | [_, _, _] => Some(pages.iter().position(|&p| p != 2).unwrap_or(0)),
        _ => Some(0),
    }
}

/// The M key's radar calls (`LAB_0044b9fb`): how many times R (`FUN_004ad8f0`) runs, from the radar's A-A flag
/// (`ctl+0xc4` = radar+0x40) and mode (`ctl+0xb4` = radar+0x30, 0 OFF, 1 STBY). NAV / AA: once when A-G or OFF
/// (→ the last A-A mode). AG with 2 or 3 MFDs: in A-A once, and again while still A-A (a radar not radiating goes
/// to A-A first); other counts leave the radar.
pub fn m_key_radar(cycle: u8, n: usize, aa: bool, mode: u8) -> u8 {
    match cycle {
        0 | 1 => u8::from(!aa || mode == 0),
        _ if aa && (n == 2 || n == 3) => 1 + u8::from(mode < 2),
        _ => 0,
    }
}

/// Ours, Modern IAF's F-16s: the throttle's DGFT / MSL OVRD switch (dash-34 "Dogfight and missile override modes";
/// modern-iaf/docs/ufc.md). DGFT: the A-A mode with the SRM selected (the gun ready on the trigger, its funnel
/// on the HUD) and the radar in ACM; MSL OVRD: the A-A mode with the missiles, the radar in CRM. Centred, the mode,
/// store and radar mode before come back.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Override {
    #[default]
    Off = 0,
    Dgft = 1,
    Msl = 2,
}

impl Override {
    pub fn from_index(i: i64) -> Self {
        match i {
            1 => Override::Dgft,
            2 => Override::Msl,
            _ => Override::Off,
        }
    }

    /// The switch thrown toward `to`: there, or centred when it already was (one key per way).
    pub fn throw(self, to: Override) -> Override {
        if self == to { Override::Off } else { to }
    }

    /// The radar mode it gives (`radar::Mode` numbers: ACM 6, LRS 4 = CRM), None centred.
    pub fn radar_mode(self) -> Option<i64> {
        match self {
            Override::Dgft => Some(6),
            Override::Msl => Some(4),
            Override::Off => None,
        }
    }

    /// The station it selects among `stations` ([type, count] each): DGFT an IR missile (an SRM) first, then any A-A
    /// missile; MSL OVRD a radar missile first, then any A-A missile; None when none is loaded (the gun stays).
    pub fn station(self, stations: &[(i64, i64)]) -> Option<usize> {
        let first = |f: &dyn Fn(i64) -> bool| stations.iter().position(|&(t, n)| n > 0 && f(t));
        let (srm, mrm) = (|t| matches!(t, 570 | 580), |t| matches!(t, 600 | 610));
        match self {
            Override::Dgft => first(&srm).or_else(|| first(&is_aa_missile)),
            Override::Msl => first(&mrm).or_else(|| first(&is_aa_missile)),
            Override::Off => None,
        }
    }
}

/// Ours, the F-15I: the right throttle's weapon mode select switch (TO 1F-15E-1 fig. 1-14 sheet 2): `to` 0 forward
/// MRM, 1 centre SRM, 2 aft GUN. The station it selects among `stations` ([type, count] each): MRM and SRM as MSL OVRD
/// and DGFT pick theirs (`Override::station`: a radar or an IR missile first, else any A/A missile), GUN the gun; None
/// when there is nothing to select.
pub fn weapon_mode_station(to: u8, stations: &[(i64, i64)]) -> Option<usize> {
    match to {
        0 => Override::Msl.station(stations),
        1 => Override::Dgft.station(stations),
        _ => stations.iter().position(|&(t, _)| t == GUN),
    }
}

/// Ours: the MASTER ARM switch, one of three positions (modern-iaf/docs/weapons.md §3). The original game has none,
/// so its jets stay at ARM; Modern IAF starts at OFF (safe), and its F-16s have SIMULATE (safe, the HUD's SIM).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum MasterArm {
    /// SIMULATE: nothing is released or fired, the HUD shows SIM.
    Sim = -1,
    /// OFF: safe.
    Off = 0,
    /// MASTER ARM: the gun and the stores fire.
    #[default]
    Arm = 1,
}

impl MasterArm {
    /// The switch set to ARM (`on`), or from ARM to OFF; SIMULATE stays at a move to safe.
    pub fn armed(self, on: bool) -> Self {
        match (on, self) {
            (true, _) => MasterArm::Arm,
            (false, MasterArm::Arm) => MasterArm::Off,
            (false, at) => at,
        }
    }

    /// The switch set to SIMULATE (`on`), or from SIMULATE to OFF; ARM stays at a move off SIMULATE.
    pub fn simulate(self, on: bool) -> Self {
        match (on, self) {
            (true, _) => MasterArm::Sim,
            (false, MasterArm::Sim) => MasterArm::Off,
            (false, at) => at,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn master_arm_has_three_positions() {
        use MasterArm::*;
        assert_eq!(MasterArm::default(), Arm, "the original game's jets stay armed");
        // The master arm key (command 202): safe <-> armed; from SIMULATE it arms.
        assert_eq!(Off.armed(true), Arm);
        assert_eq!(Arm.armed(false), Off);
        assert_eq!(Sim.armed(true), Arm);
        assert_eq!(Sim.armed(false), Sim, "SIMULATE is already safe");
        // The 3D switch down: SIMULATE, never armed at the same time; up off it: OFF.
        assert_eq!(Arm.simulate(true), Sim);
        assert_eq!(Off.simulate(true), Sim);
        assert_eq!(Sim.simulate(false), Off);
        assert_eq!(Arm.simulate(false), Arm);
        assert_eq!(Off.simulate(false), Off);
    }

    #[test]
    fn dgft_and_msl_override() {
        assert_eq!(Override::Off.throw(Override::Dgft), Override::Dgft);
        assert_eq!(Override::Dgft.throw(Override::Dgft), Override::Off);
        assert_eq!(Override::Dgft.throw(Override::Msl), Override::Msl);
        let st = [(500, 2), (600, 2), (570, 0), (580, 2)];
        assert_eq!(Override::Dgft.station(&st), Some(3), "the SRM with rounds");
        assert_eq!(Override::Msl.station(&st), Some(1));
        assert_eq!(Override::Dgft.station(&[(600, 1)]), Some(0), "no SRM: an MRM");
        assert_eq!(Override::Msl.station(&[(500, 4)]), None);
        assert_eq!((Override::Dgft.radar_mode(), Override::Msl.radar_mode()), (Some(6), Some(4)));
        // The switch's position is kept in Modes; the mode keys wait until it is centred (the statemachines audit,
        // #18).
        let mut m = Modes::default();
        assert_eq!(m.throw_override(Override::Dgft, &st), (Override::Dgft, Some(3), Some(6)));
        assert!(!m.mode_keys_free());
        assert_eq!(m.throw_override(Override::Dgft, &st), (Override::Off, None, None));
        assert!(m.mode_keys_free());
    }

    #[test]
    fn store_modes() {
        assert_eq!(Modes::for_store(GUN, true, false), Some((Master::AaGun, Hud::AaGun)));
        assert_eq!(Modes::for_store(650, false, true), Some((Master::LaserBomb, Hud::Laser)));
        assert_eq!(Modes::for_store(SHELL, false, false), None);
    }

    #[test]
    fn m_key_cycles_and_keys() {
        let mut m = Modes::default();
        assert!(!m.aa_key_cycles(570), "an AIM-9 already selected in NAV");
        assert!(m.aa_key_cycles(500));
        assert_eq!(m.master_key(), MasterKey::Aa);
        m.set_master(Master::Missiles);
        assert_eq!(m.master_key(), MasterKey::Ag);
        assert_eq!(m.master_key(), MasterKey::Nav);
        assert_eq!((m.master, m.prev), (Master::Nav, Master::Missiles));
        assert_eq!(m.mfd_page(570, false), Some(0));
    }

    #[test]
    fn a_second_press_of_the_icp_button_returns_to_nav() {
        let mut m = Modes::default();
        for (store, aa) in
            [(570, true), (600, true), (GUN, true), (GUN, false), (500, false), (590, false), (650, false)]
        {
            assert!(!m.icp_button(aa), "{store}: from NAV into the mode");
            let (master, hud) = Modes::for_store(store, aa, false).unwrap();
            m.set_master(master);
            m.hud = hud;
            assert!(!m.icp_button(!aa), "{store}: the other button changes the mode");
            assert_eq!(m.master, master);
            assert!(m.icp_button(aa), "{store}: its own again");
            assert_eq!(m.master, Master::Nav);
        }
    }

    #[test]
    fn f15_weapon_mode_select() {
        let st = [(GUN, 500), (570, 2), (600, 2), (610, 0)];
        assert_eq!(weapon_mode_station(0, &st), Some(2), "MRM: the AIM-120");
        assert_eq!(weapon_mode_station(1, &st), Some(1), "SRM: the IR missile");
        assert_eq!(weapon_mode_station(2, &st), Some(0), "GUN");
        assert_eq!(weapon_mode_station(0, &[(GUN, 500)]), None);
    }

    #[test]
    fn m_key_layouts() {
        assert_eq!(m_key_pages(0, 3, false, false), [2, 0, 3]);
        assert_eq!(m_key_pages(1, 2, true, false), [2, 3]);
        assert_eq!(m_key_pages(1, 2, false, false), [2, 7]);
        assert_eq!(m_key_pages(2, 2, false, true), [2, 10]);
        assert_eq!(m_key_pages(2, 1, false, false), [1]);
    }

    #[test]
    fn placement_and_radar() {
        assert_eq!(free_slot(&[2, 2, 0]), Some(2));
        assert_eq!(free_slot(&[2, 2, 2]), Some(0));
        assert_eq!(free_slot(&[2, 7, 3]), Some(1));
        assert_eq!(free_slot(&[2, 2]), None);
        assert_eq!(free_slot(&[2]), Some(0));
        assert_eq!(m_key_radar(1, 3, true, 4), 0);
        assert_eq!(m_key_radar(0, 1, false, 7), 1);
        assert_eq!(m_key_radar(1, 2, true, 0), 1);
        assert_eq!(m_key_radar(2, 3, true, 0), 2);
        assert_eq!(m_key_radar(2, 2, true, 5), 1);
        assert_eq!(m_key_radar(2, 1, true, 5), 0);
        assert_eq!(m_key_radar(2, 3, false, 7), 0);
    }
}
