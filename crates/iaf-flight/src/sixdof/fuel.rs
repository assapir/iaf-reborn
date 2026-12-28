//! The F-16's fuel tanks, their feed and the fuel quantity indicator (modern-iaf/docs/cockpit.md §5.7; T.O.
//! GR1F-16CJ-1, the HAF F-16C/D flight manual, pages 1-59 to 1-77). Every 6-DoF jet carries them (a jet's internal
//! fuel past the F-16's fuselage tanks is its wing tanks); only the F-16s' cockpits show them.
//!
//! The tanks form two systems, the aft (left) and the forward (right), each a chain from the engine out: the
//! reservoir, the fuselage tanks (A-1; F-1 and F-2), the internal wing tank (with its conformal tank on the Sufa) and
//! the external wing tank. Fuel moves down each chain toward its reservoir, so a chain empties from its far end: the
//! external tank first, the reservoir last (page 1-61). The centreline tank (ours: a tank on a centre station, the
//! 300 US gal tank of Modern IAF's F-16s or, in the 1998 game under 6-DoF, a tank on station E) feeds both systems
//! and empties before the wing tanks, as EXT FUEL TRANS at NORM (inferred; its WING FIRST position is not modelled).
//! Masses are in pounds, as the manual's.

/// The tank levels of a system, from the engine out.
pub const RSVR: usize = 0;
pub const FUSELAGE: usize = 1;
pub const WING: usize = 2;
/// The conformal tanks (the F-15E's; empty on the F-16s, whose conformal tanks are part of their wing level).
pub const CFT: usize = 3;
pub const EXT: usize = 4;
/// The systems.
pub const AFT: usize = 0;
pub const FWD: usize = 1;

/// A reservoir, lb (figure 1-22, the F-16D with JP-5/8: 480 ± 30).
pub const RSVR_LB: f64 = 480.0;
/// The aft and forward fuselage fuel with their reservoirs, lb: FUEL QTY SEL at NORM's AL and FR pointers when full
/// (figure 1-22, the F-16D with JP-5/8: 2,810 and 1,890; the Barak and the Sufa are two-seaters).
pub const FUSELAGE_LB: [f64; 2] = [2_810.0, 1_890.0];
/// ENG FEED at AFT or FWD moves fuel from one system to the other besides the engine's, lb/h (inferred from the
/// manual's timing on page 3-136, "Landing With A Blown Nose Gear Tire": at 3,000 lb remaining and 4,000 lb/h, FWD
/// empties the forward system in about 9 minutes on the D, leaving about 2,400 lb in the aft system; these tanks do
/// that, 9.0 minutes and 2,400 lb, at 4,300 lb/h).
pub const TRANSFER_PPH: f64 = 4_300.0;
/// The automatic forward fuel transfer of the F-16D (page 1-61): on with the forward fuselage fuel under 1,500 lb and
/// the aft heavier by more than 900 lb, off at 750 lb.
const AUTO_FWD_BELOW: f64 = 1_500.0;
const AUTO_FWD_ON: f64 = 900.0;
const AUTO_FWD_OFF: f64 = 750.0;
/// The FWD and AFT FUEL LOW caution lights of the F-16D: the reservoir under 250 and 400 lb (page 1-74).
const LOW_LB: [f64; 2] = [400.0, 250.0];

/// The tanks: [level][system], capacity and fuel, lb; the centreline tank's beside them. On the F-15E
/// ([`TankSet::F15e`]) the systems are the left and right engines' ([`L`], [`R`]) and the levels its feed tanks,
/// tank 1 (half in each column), the internal wing tanks, the conformal tanks and the external wing tanks.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Tanks {
    pub cap: [[f64; 2]; 5],
    pub lb: [[f64; 2]; 5],
    pub ctr_cap: f64,
    pub ctr: f64,
    /// The automatic forward transfer running.
    auto_fwd: bool,
    /// The external tanks depressurised (the F-16's AIR REFUEL at OPEN, page 1-79): none of their fuel feeds.
    pub ext_hold: bool,
}

impl Tanks {
    /// A jet of `internal_lb` internal fuel, full, no external tanks.
    pub fn new(internal_lb: f64) -> Tanks {
        let k = (internal_lb / (FUSELAGE_LB[0] + FUSELAGE_LB[1])).min(1.0);
        let wing = ((internal_lb - k * (FUSELAGE_LB[0] + FUSELAGE_LB[1])) / 2.0).max(0.0);
        let cap = [
            [RSVR_LB * k; 2],
            [(FUSELAGE_LB[0] - RSVR_LB) * k, (FUSELAGE_LB[1] - RSVR_LB) * k],
            [wing; 2],
            [0.0; 2],
            [0.0; 2],
        ];
        Tanks { cap, lb: cap, ctr_cap: 0.0, ctr: 0.0, auto_fwd: false, ext_hold: false }
    }

    pub fn total(&self) -> f64 {
        self.lb.iter().flatten().sum::<f64>() + self.ctr
    }

    pub fn capacity(&self) -> f64 {
        self.cap.iter().flatten().sum::<f64>() + self.ctr_cap
    }

    /// The internal tanks' capacity, lb.
    pub fn internal(&self) -> f64 {
        self.capacity() - self.cap[EXT][0] - self.cap[EXT][1] - self.ctr_cap
    }

    /// The external tanks: `ext_lb` of capacity, `ctr_lb` of it the centreline tank's and the rest half on each wing;
    /// then `total_lb` aboard ([`Tanks::fill`]).
    pub fn set(&mut self, ext_lb: f64, ctr_lb: f64, total_lb: f64) {
        let ext = ext_lb.max(0.0);
        self.ctr_cap = ctr_lb.clamp(0.0, ext);
        self.cap[EXT] = [(ext - self.ctr_cap) / 2.0; 2];
        self.fill(total_lb);
    }

    /// External tanks jettisoned with their fuel: `ext_lb` of capacity stays, `ctr_lb` of it the centreline tank's.
    pub fn jettison(&mut self, ext_lb: f64, ctr_lb: f64) {
        let ctr_cap = ctr_lb.clamp(0.0, self.ctr_cap);
        let old: f64 = self.cap[EXT].iter().sum();
        let wing = (ext_lb - ctr_cap).clamp(0.0, old);
        let kept = if old > 0.0 { wing / old } else { 0.0 };
        self.cap[EXT] = [wing / 2.0; 2];
        self.lb[EXT] = self.lb[EXT].map(|lb| lb * kept);
        self.ctr_cap = ctr_cap;
        self.ctr = self.ctr.min(ctr_cap);
    }

    /// `total_lb` aboard, the tanks filled from the engine out: the reservoirs first, the external tanks last, the
    /// centreline tank after the wing tanks.
    pub fn fill(&mut self, total_lb: f64) {
        let mut left = total_lb.max(0.0);
        for (lb, cap) in self.lb.iter_mut().zip(self.cap) {
            let both = cap[0] + cap[1];
            let take = left.min(both);
            left -= take;
            *lb = if both > 0.0 { [take * cap[0] / both, take * cap[1] / both] } else { [0.0; 2] };
        }
        self.ctr = left.min(self.ctr_cap);
    }

    /// Up to `lb` taken from `sys`, the centreline tank first, then the system's far end; what it lacked.
    fn draw(&mut self, sys: usize, mut lb: f64) -> f64 {
        let take = if self.ext_hold { 0.0 } else { lb.min(self.ctr) };
        self.ctr -= take;
        lb -= take;
        let far = if self.ext_hold { WING } else { EXT };
        for level in (RSVR..=far).rev() {
            let take = lb.min(self.lb[level][sys]);
            self.lb[level][sys] -= take;
            lb -= take;
        }
        lb
    }

    /// Up to `lb` moved from system `from` into the other one's reservoir and fuselage tanks.
    fn transfer(&mut self, from: usize, lb: f64) {
        let to = 1 - from;
        let room: f64 = (RSVR..=FUSELAGE).map(|l| self.cap[l][to] - self.lb[l][to]).sum();
        let moved = lb.min(room) - self.draw(from, lb.min(room));
        let mut left = moved;
        for level in RSVR..=FUSELAGE {
            let put = left.min(self.cap[level][to] - self.lb[level][to]);
            self.lb[level][to] += put;
            left -= put;
        }
    }

    /// The fuselage fuel with its reservoir of `sys` (the NORM pointers), lb.
    pub fn fuselage(&self, sys: usize) -> f64 {
        self.lb[RSVR][sys] + self.lb[FUSELAGE][sys]
    }

    /// The engine's `lb` taken over a step of `dt_h` hours, ENG FEED at `feed` (0 OFF, 1 NORM, 2 AFT, 3 FWD; figure
    /// 1-23), FUEL QTY SEL at NORM or not (`norm`). OFF and NORM: the fuel flow proportioner takes half from each
    /// reservoir (page 1-61; OFF stops the electric pumps only, the proportioner still feeds the engine), a system that
    /// runs dry leaving the rest to the other (inferred), and with the selector at NORM the automatic forward
    /// transfer keeps the aft system no more than 900 lb heavier. AFT or FWD: the engine fed from that system, which
    /// also pumps [`TRANSFER_PPH`] into the other (figure 1-23). False when nothing could be fed.
    pub fn feed(&mut self, lb: f64, dt_h: f64, feed: u8, norm: bool) -> bool {
        let short = match feed {
            2 | 3 => {
                let sys = if feed == 2 { AFT } else { FWD };
                let rest = self.draw(sys, lb);
                let short = self.draw(1 - sys, rest);
                self.transfer(sys, TRANSFER_PPH * dt_h);
                short
            }
            _ => {
                let a = self.draw(AFT, lb / 2.0);
                let f = self.draw(FWD, lb / 2.0);
                let short = self.draw(FWD, a);
                let short = short + self.draw(AFT, f);
                let heavy = self.fuselage(AFT) - self.fuselage(FWD);
                self.auto_fwd = norm
                    && self.fuselage(FWD) < AUTO_FWD_BELOW
                    && if self.auto_fwd { heavy > AUTO_FWD_OFF } else { heavy > AUTO_FWD_ON };
                if self.auto_fwd {
                    self.transfer(AFT, (TRANSFER_PPH * dt_h).min(heavy - AUTO_FWD_OFF));
                }
                short
            }
        };
        short < lb || lb <= 0.0
    }

    /// The fuel quantity indicator at FUEL QTY SEL position `sel` (0 TEST, 1 NORM, 2 RSVR, 3 INT WING, 4 EXT WING, 5
    /// EXT CTR; figure 1-24): [the FR pointer, the AL pointer, the totalizer], lb. TEST drives the pointers to 2,000 lb
    /// and the totalizer to 6,000; EXT CTR shows the centreline tank on FR, AL at 0.
    pub fn gauge(&self, sel: u8) -> [f64; 3] {
        let pair = |p: [f64; 2]| [p[FWD], p[AFT], self.total()];
        match sel {
            0 => [2000.0, 2000.0, 6000.0],
            1 => pair([self.fuselage(AFT), self.fuselage(FWD)]),
            2 => pair(self.lb[RSVR]),
            3 => pair(self.lb[WING]),
            4 => pair(self.lb[EXT]),
            _ => [self.ctr, 0.0, self.total()],
        }
    }

    /// The [AFT, FWD] FUEL LOW caution lights: the reservoir low (page 1-74), or FUEL QTY SEL at TEST (figure 1-24).
    pub fn low(&self, sel: u8) -> [bool; 2] {
        [AFT, FWD].map(|s| sel == 0 || self.lb[RSVR][s] < LOW_LB[s])
    }
}

/// A jet's tank set and its feed rules: the F-16's two systems ([`Tanks::feed`]) or the F-15's ([`Tanks::feed_f15`]).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum TankSet {
    #[default]
    F16,
    F15e,
    /// The F-15C's: the F-15E's feed rules over its own tanks ([`Tanks::f15c`]).
    F15c,
}

/// The F-15E's columns: the left and right engines' feed systems.
pub const L: usize = 0;
pub const R: usize = 1;

/// The F-15E's usable fuel by tank, lb of JP-4 at 6.5 lb/US gal (TO 1F-15E-1 figure 1-6): the left and right feed
/// tanks (tanks 3 and 2), tank 1, an internal wing tank, a conformal tank (CFT).
const F15_FEED: [f64; 2] = [1_250.0, 1_500.0];
const F15_TANK1: f64 = 3_900.0;
const F15_WING: f64 = 3_200.0;
const F15_CFT: f64 = 4_750.0;
/// An external tank (610 US gal), lb (figure 1-6).
pub const F15_EXT_TANK_LB: f64 = 3_950.0;
/// The internal and conformal tanks together, lb (figure 1-6's rows; its rounded sum is 22,600). A jet's own
/// `fuel_lb` is shared out in these proportions.
const F15_INTERNAL: f64 = F15_FEED[0] + F15_FEED[1] + F15_TANK1 + 2.0 * F15_WING + 2.0 * F15_CFT;
/// The F-15C's tank 1 and an internal wing tank, lb of JP-4 (TO 1F-15A-1 figure 1-4: 4,250 in tank 1 and 13,450 in
/// all, its wing row rounded to 3,200; the feed tanks are the F-15E's).
const F15C_TANK1: f64 = 4_250.0;
const F15C_WING: f64 = 3_225.0;
/// The FUEL LOW sensors in the left and right feed tanks, lb (TO 1F-15E-1 p. 1-15).
const F15_LOW_LB: [f64; 2] = [540.0, 960.0];
/// Tank 1's float switch, lb: the external tanks refuel above it (p. 1-16).
const F15_FLOAT_LB: f64 = 1_560.0;
/// Tank 1 transfers alone until it has given this much, lb: the "CG kick" (p. 1-10).
const F15_CG_KICK_LB: f64 = 200.0;
/// The internal transfer pumps' rate into the feed tanks, all together, and the gravity transfer's without them, lb/h
/// (inferred: the TO gives no rate; the pumps keep the feed tanks full, gravity transfers "at a reduced rate").
const F15_PUMP_PPH: f64 = 60_000.0;
const F15_GRAVITY_PPH: f64 = 8_000.0;
/// The external tanks' and the CFTs' transfer rate into the internal tanks, each group, lb/h (inferred: below the two
/// engines' full afterburner flow, as "internal and all external tanks can deplete simultaneously whenever engine
/// fuel consumption exceeds transfer capability", p. 1-11).
const F15_EXT_PPH: f64 = 30_000.0;
/// The external group not selected on EXT TRANS starts when the internal tanks lack this much and stops when they are
/// full again: the cyclic transfer (p. 1-12).
const F15_CYCLE_LB: f64 = 3_000.0;
/// The selected group's rate fell short when the internal tanks lack more than this, lb: the other group joins
/// (inferred size; p. 1-12: "all the external tanks ... will transfer simultaneously until the internal tanks are full").
const F15_SHORT_LB: f64 = 500.0;
/// The dump rates, lb/min: right internal wing tank, left internal wing tank, tank 1 (p. 1-16; 910 together).
const F15_DUMP_PPM: [f64; 3] = [390.0, 260.0, 260.0];
/// A fuel control switch's positions, bottom to top: STOP REFUEL (no filling), NORM, STOP TRANS (no transfer).
pub const STOP_REFUEL: u8 = 0;
pub const NORM: u8 = 1;
pub const STOP_TRANS: u8 = 2;
/// The fuel control switches' order in [`F15Fuel::ctl`]: CONF TANK, WING, CTR.
pub const SW_CFT: usize = 0;
pub const SW_WING: usize = 1;
pub const SW_CTR: usize = 2;
/// The fuel quantity selector's positions ([`Tanks::gauge_f15`]).
pub const F15_QTY_SEL: [&str; 7] = ["BIT", "FEED", "INT WING", "TANK 1", "EXT WING", "EXT CTR", "CONF TANK"];

/// The F-15E's fuel control panel and fuel quantity indicator (TO 1F-15E-1 pp. 1-11 to 1-17).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct F15Fuel {
    /// The fuel control switches CONF TANK, WING, CTR ([`STOP_REFUEL`], [`NORM`], [`STOP_TRANS`]; TO pp. 1-11, 1-12).
    pub ctl: [u8; 3],
    /// The external transfer switch at CONF TANK; false: WING/CTR.
    pub ext_cft: bool,
    /// The CFT emergency transfer switch: 0 NORM, 1 L, 2 R.
    pub cft_emerg: u8,
    /// The dump switch at DUMP (electrically held: it drops back to NORM with the BINGO caution or without power).
    pub dump: bool,
    /// The quantity selector ([`F15_QTY_SEL`]'s index).
    pub qty_sel: u8,
    /// The bingo index, lb of internal fuel.
    pub bingo_lb: f64,
    /// The slipway switch at ORIDE (OPEN's effects, the boom locked without the tanker's disconnect and READY off;
    /// TO p. 1-16).
    pub ar_oride: bool,
    /// The emergency air refuelling switch at OPEN: the slipway door blown open for good (p. 1-17).
    pub emer_ar: bool,
    /// A transfer pump failed (the TRANSFER PUMP failure): the left internal wing tank's (inferred: the TO's caution
    /// does not tell which).
    pub pump_failed: bool,
    /// Tank 1's transfer pump failed.
    pub tank1_failed: bool,
    /// The external group not selected is in its cyclic transfer.
    cycle: bool,
}

impl Default for F15Fuel {
    fn default() -> F15Fuel {
        F15Fuel {
            ctl: [NORM; 3],
            ext_cft: false,
            cft_emerg: 0,
            dump: false,
            qty_sel: 1,
            bingo_lb: 1_500.0,
            ar_oride: false,
            emer_ar: false,
            pump_failed: false,
            tank1_failed: false,
            cycle: false,
        }
    }
}

/// What the F-15E's fuel transfer depends on, each step.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct F15Feed {
    /// The main AC power (a generator on line) with an engine master switch on: the transfer pumps run (p. 1-10).
    pub main_power: bool,
    /// The emergency generator runs (the CFT emergency transfer's power).
    pub emer_power: bool,
    /// The landing gear handle UP: the external tanks pressurised (p. 1-13).
    pub gear_up: bool,
    /// The slipway switch at OPEN or ORIDE (or the emergency air refuelling switch at OPEN).
    pub slipway_open: bool,
    pub on_ground: bool,
}

/// A switch's position `pos` out of `n` from `now`: -1 the next, round to the first; out of range clamped.
pub fn next_pos(now: i8, pos: i8, n: i8) -> i8 {
    if pos < 0 { (now + 1) % n } else { pos.min(n - 1) }
}

impl F15Fuel {
    /// A switch set (`SixDof::set_switch`): "fuel_cft", "fuel_wing", "fuel_ctr" 0 STOP REFUEL, 1 NORM, 2 STOP TRANS;
    /// "ar_oride" 1 the slipway switch at ORIDE; "ext_trans" 0
    /// WING/CTR, 1 CONF TANK; "cft_emerg" 0 NORM, 1 L, 2 R; "fuel_dump" 0 NORM, 1 DUMP; "fuel_qty15" the selector;
    /// "bingo" the index in hundreds of lb; "emer_ar" 1 OPEN (it stays open); "xfer_pump_fail" 1 the TRANSFER PUMP
    /// failure (a dev hook's and a lesson's). False for another name.
    pub fn set(&mut self, name: &str, pos: i8) -> bool {
        let b = |now: bool| next_pos(i8::from(now), pos, 2) == 1;
        match name {
            "fuel_cft" | "fuel_wing" | "fuel_ctr" => {
                let i = ["fuel_cft", "fuel_wing", "fuel_ctr"].iter().position(|n| *n == name).unwrap_or(0);
                self.ctl[i] = next_pos(self.ctl[i] as i8, pos, 3) as u8;
            }
            "ext_trans" => self.ext_cft = b(self.ext_cft),
            "cft_emerg" => self.cft_emerg = next_pos(self.cft_emerg as i8, pos, 3) as u8,
            "fuel_dump" => self.dump = b(self.dump),
            "fuel_qty15" => self.qty_sel = next_pos(self.qty_sel as i8, pos, F15_QTY_SEL.len() as i8) as u8,
            "bingo" => self.bingo_lb = 100.0 * pos.max(0) as f64,
            "ar_oride" => self.ar_oride = b(self.ar_oride),
            "emer_ar" => self.emer_ar |= b(self.emer_ar),
            "xfer_pump_fail" => self.pump_failed = b(self.pump_failed),
            _ => return false,
        }
        true
    }

    /// A switch's position ([`F15Fuel::set`]'s values); None for another name.
    pub fn get(&self, name: &str) -> Option<i8> {
        Some(match name {
            "fuel_cft" => self.ctl[SW_CFT] as i8,
            "fuel_wing" => self.ctl[SW_WING] as i8,
            "fuel_ctr" => self.ctl[SW_CTR] as i8,
            "ext_trans" => i8::from(self.ext_cft),
            "cft_emerg" => self.cft_emerg as i8,
            "fuel_dump" => i8::from(self.dump),
            "fuel_qty15" => self.qty_sel as i8,
            "bingo" => (self.bingo_lb / 100.0).round().min(127.0) as i8,
            "ar_oride" => i8::from(self.ar_oride),
            "emer_ar" => i8::from(self.emer_ar),
            "xfer_pump_fail" => i8::from(self.pump_failed),
            _ => return None,
        })
    }
}

impl Tanks {
    /// The F-15E's tanks holding `total_lb` full, internal and conformal, in figure 1-6's proportions; no external
    /// tanks.
    pub fn f15e(total_lb: f64) -> Tanks {
        Tanks::f15(total_lb / F15_INTERNAL, F15_TANK1, F15_WING, F15_CFT)
    }

    /// The F-15C's tanks: `total_lb` full, `cft_lb` of it in the conformal tanks (0: not fitted), the internal tanks in
    /// figure 1-4's proportions; no external tanks.
    pub fn f15c(total_lb: f64, cft_lb: f64) -> Tanks {
        let k = (total_lb - cft_lb) / (F15_FEED[0] + F15_FEED[1] + F15C_TANK1 + 2.0 * F15C_WING);
        Tanks::f15(k, F15C_TANK1, F15C_WING, cft_lb / 2.0 / k)
    }

    /// An F-15's tanks, full: the feed tanks, tank 1, a wing tank and a conformal tank, each × `k`, lb.
    fn f15(k: f64, tank1: f64, wing: f64, cft: f64) -> Tanks {
        let cap = [[F15_FEED[L] * k, F15_FEED[R] * k], [tank1 * k / 2.0; 2], [wing * k; 2], [cft * k; 2], [0.0; 2]];
        Tanks { cap, lb: cap, ..Tanks::default() }
    }

    /// The F-15E's internal fuel: the feed tanks, tank 1 and the internal wing tanks (the indicator's pointer), lb.
    pub fn f15_internal(&self) -> f64 {
        (RSVR..=WING).map(|l| self.lb[l][L] + self.lb[l][R]).sum()
    }

    /// The moment of the fuel difference between the sides, lb·m, positive with the right heavy: the internal wing tanks
    /// 89.7 in out and the conformal ones 67.3 in (TO 1F-15E-1 fig. 6-1A). The external tanks empty and fill together;
    /// one alone is in the stores' own moment (`stores.rs` `tank_moment`).
    pub fn f15_moment(&self) -> f64 {
        [(WING, 2.278), (CFT, 1.709)].iter().map(|&(l, arm)| (self.lb[l][R] - self.lb[l][L]) * arm).sum()
    }

    /// The room left in the internal tanks (the feed tanks, tank 1, the wings), lb.
    fn f15_room(&self) -> f64 {
        (RSVR..=WING).map(|l| self.cap[l][L] - self.lb[l][L] + self.cap[l][R] - self.lb[l][R]).sum()
    }

    /// Up to `lb` put into the internal tanks, the feed tanks first, then tank 1, then the wings; what did not fit.
    fn f15_put(&mut self, mut lb: f64) -> f64 {
        for level in RSVR..=WING {
            // The two sides by their room, so that they fill together and the wings stay level.
            let room = [L, R].map(|s| (self.cap[level][s] - self.lb[level][s]).max(0.0));
            let put = lb.min(room[L] + room[R]).max(0.0);
            if put > 0.0 {
                for s in [L, R] {
                    self.lb[level][s] += put * room[s] / (room[L] + room[R]);
                }
                lb -= put;
            }
        }
        lb
    }

    /// Up to `lb` taken from `level`'s sides in `sides` (half from each, the rest from the other); what was taken.
    fn f15_take(&mut self, level: usize, sides: [bool; 2], lb: f64) -> f64 {
        let n = sides.iter().filter(|&&s| s).count() as f64;
        if n == 0.0 {
            return 0.0;
        }
        let mut short = 0.0;
        for s in [L, R].into_iter().filter(|&s| sides[s]) {
            let take = (lb / n).min(self.lb[level][s]);
            self.lb[level][s] -= take;
            short += lb / n - take;
        }
        for s in [L, R].into_iter().filter(|&s| sides[s]) {
            let take = short.min(self.lb[level][s]);
            self.lb[level][s] -= take;
            short -= take;
        }
        lb - short
    }

    /// The engines' `lb` (half each) over a step of `dt_h` hours, with the F-15E's transfer (TO 1F-15E-1 pp. 1-10 to
    /// 1-16): each engine from its feed tank, a dry one's share from the other (the interconnect, inferred for every
    /// case); the dump; tank 1 and the internal wing tanks into the feed tanks (tank 1's 200 lb first, then both so
    /// that they empty together); the external tanks into the internal ones: the group selected on EXT TRANS first,
    /// the other when its rate falls short or, once the selected group is empty, in the cyclic transfer. False when
    /// nothing was fed.
    pub fn feed_f15(&mut self, lb: f64, dt_h: f64, sw: &mut F15Fuel, i: &F15Feed) -> bool {
        let fed = self.f15_take(RSVR, [true; 2], lb);
        let low = self.f15_low().contains(&true);
        // The dump: from the wings and tank 1, held with power until the BINGO caution (p. 1-16).
        if sw.dump && (!(i.main_power || i.emer_power) || self.f15_bingo(sw)) {
            sw.dump = false;
        }
        if sw.dump {
            let m = dt_h * 60.0;
            self.lb[WING][R] = (self.lb[WING][R] - F15_DUMP_PPM[0] * m).max(0.0);
            self.lb[WING][L] = (self.lb[WING][L] - F15_DUMP_PPM[1] * m).max(0.0);
            self.f15_take(FUSELAGE, [true; 2], F15_DUMP_PPM[2] * m);
        }
        // Tank 1 and the wings into the feed tanks; the tank 1 pump stops with the slipway open or with its
        // failure, the left wing's with its own: gravity then.
        let t1_full = self.cap[FUSELAGE][L] + self.cap[FUSELAGE][R];
        let kick = self.lb[FUSELAGE][L] + self.lb[FUSELAGE][R] > t1_full - F15_CG_KICK_LB;
        for s in [L, R] {
            let room = self.cap[RSVR][s] - self.lb[RSVR][s];
            let rate = |pump: bool| if pump { F15_PUMP_PPH } else { F15_GRAVITY_PPH } * dt_h / 4.0;
            let r1 = rate(i.main_power && !i.slipway_open && !sw.tank1_failed);
            let rw = rate(i.main_power && !(sw.pump_failed && s == L));
            let (t1, w) = (self.lb[FUSELAGE][s], self.lb[WING][s]);
            let share = if kick || t1 + w <= 0.0 { 1.0 } else { t1 / (t1 + w) };
            let from1 = (room * share).min(t1).min(r1);
            let fromw = (room * (1.0 - share)).min(w).min(rw);
            self.lb[FUSELAGE][s] -= from1;
            self.lb[WING][s] -= fromw;
            self.lb[RSVR][s] += from1 + fromw;
        }
        // The external tanks: the wing and centreline tanks by bleed air with the gear handle UP and the slipway
        // closed (FUEL LOW overrides the slipway and their STOP TRANS); the CFTs by their pumps with power and the slipway
        // closed (FUEL LOW overrides their STOP TRANS only), or one by the emergency transfer switch on the emergency
        // generator. On the ground the CFTs keep the internal tanks full whatever EXT TRANS says (p. 1-12).
        let a_ok = i.gear_up && (!i.slipway_open || low);
        let wing = a_ok && (sw.ctl[SW_WING] != STOP_TRANS || low);
        let ctr = a_ok && (sw.ctl[SW_CTR] != STOP_TRANS || low);
        let cft = if i.main_power {
            [!i.slipway_open && (sw.ctl[SW_CFT] != STOP_TRANS || low); 2]
        } else {
            [i.emer_power && sw.cft_emerg == 1, i.emer_power && sw.cft_emerg == 2]
        };
        let a_has = (wing && self.lb[EXT][L] + self.lb[EXT][R] > 0.0) || (ctr && self.ctr > 0.0);
        let b_has = (cft[L] && self.lb[CFT][L] > 0.0) || (cft[R] && self.lb[CFT][R] > 0.0);
        let b_first = i.on_ground || sw.ext_cft;
        let max = F15_EXT_PPH * dt_h;
        let group = |t: &mut Tanks, b: bool| {
            let want = t.f15_room().min(max);
            let got = if b {
                t.f15_take(CFT, cft, want)
            } else {
                // The wing tanks before the centreline tank (p. 1-11).
                let w = if wing { t.f15_take(EXT, [true; 2], want) } else { 0.0 };
                let c = if ctr { (want - w).min(t.ctr) } else { 0.0 };
                t.ctr -= c;
                w + c
            };
            t.f15_put(got);
        };
        let (first_has, other_has) = if b_first { (b_has, a_has) } else { (a_has, b_has) };
        if first_has {
            group(self, b_first);
        }
        let room = self.f15_room();
        sw.cycle = room > F15_CYCLE_LB || (sw.cycle && room > 1.0);
        if other_has && if first_has { room > F15_SHORT_LB } else { sw.cycle } {
            group(self, !b_first);
        }
        fed > 0.0 || lb <= 0.0
    }

    /// `lb` of air refuelling (pp. 1-16, 1-17): the internal tanks and the CFTs fill at once; tank 1's float switch
    /// holds the external tanks back until it is above [`F15_FLOAT_LB`], but not at ORIDE; a tank at STOP REFUEL
    /// stays as it is. The tanks that fill share the flow by their room (inferred); the rest does not fit.
    pub fn refuel_f15(&mut self, lb: f64, sw: &F15Fuel) {
        let mut left = lb.max(0.0);
        // A few passes: one that lifts the float switch, or fills a group, leaves its rest to the next.
        for _ in 0..8 {
            let open = |i: usize| sw.ctl[i] != STOP_REFUEL;
            let ext = sw.ar_oride || self.lb[FUSELAGE][L] + self.lb[FUSELAGE][R] > F15_FLOAT_LB;
            let side = |t: &Self, l: usize, s: usize, on: bool| if on { t.cap[l][s] - t.lb[l][s] } else { 0.0 };
            let (cft, wing) = (open(SW_CFT), ext && open(SW_WING));
            let room = [
                self.f15_room(),
                side(self, CFT, L, cft),
                side(self, CFT, R, cft),
                side(self, EXT, L, wing),
                side(self, EXT, R, wing),
                if ext && open(SW_CTR) { self.ctr_cap - self.ctr } else { 0.0 },
            ]
            .map(|r| r.max(0.0));
            let all: f64 = room.iter().sum();
            if left <= 0.0 || all <= 0.0 {
                break;
            }
            let share = (left / all).min(1.0);
            let _ = self.f15_put(room[0] * share);
            for (r, (l, s)) in room[1..5].iter().zip([(CFT, L), (CFT, R), (EXT, L), (EXT, R)]) {
                self.lb[l][s] += r * share;
            }
            self.ctr += room[5] * share;
            left -= all * share;
        }
    }

    /// The F-15E's fuel quantity indicator at selector position `sel` ([`F15_QTY_SEL`]): [the pointer (internal fuel),
    /// TOTAL LBS, LEFT, RIGHT], lb. BIT drives them to 6,000, 6,000, 600 and 600; TANK 1 and EXT CTR show on LEFT,
    /// RIGHT at zero (figure 1-6, p. 1-15).
    pub fn gauge_f15(&self, sel: u8) -> [f64; 4] {
        let (int, tot) = (self.f15_internal(), self.total());
        let lr = |p: [f64; 2]| [int, tot, p[L], p[R]];
        match sel {
            0 => [6_000.0, 6_000.0, 600.0, 600.0],
            1 => lr(self.lb[RSVR]),
            2 => lr(self.lb[WING]),
            3 => [int, tot, self.lb[FUSELAGE][L] + self.lb[FUSELAGE][R], 0.0],
            4 => lr(self.lb[EXT]),
            5 => [int, tot, self.ctr, 0.0],
            _ => lr(self.lb[CFT]),
        }
    }

    /// The F-15E's FUEL LOW sensors, [left, right] feed tank (p. 1-15).
    pub fn f15_low(&self) -> [bool; 2] {
        [L, R].map(|s| self.lb[RSVR][s] < F15_LOW_LB[s])
    }

    /// The BINGO caution: the internal fuel under the bingo index, or the BIT with the index above 6,000 lb (p. 1-15).
    pub fn f15_bingo(&self, sw: &F15Fuel) -> bool {
        self.f15_internal() < sw.bingo_lb || (sw.qty_sel == 0 && sw.bingo_lb > 6_000.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn stop_refuel_keeps_a_tank_empty_and_stop_trans_fills_it() {
        let mut t = Tanks::f15e(22_665.0);
        t.lb[CFT] = [0.0; 2];
        let mut sw = F15Fuel::default();
        sw.set("fuel_cft", STOP_REFUEL as i8);
        t.refuel_f15(2_000.0, &sw);
        assert_eq!(t.lb[CFT], [0.0; 2]);
        sw.set("fuel_cft", STOP_TRANS as i8);
        t.refuel_f15(2_000.0, &sw);
        assert!(t.lb[CFT][L] > 300.0, "filled with the internal tanks");
    }

    #[test]
    fn a_jettisoned_tank_takes_its_own_fuel() {
        let mut t = Tanks::new(5_800.0);
        t.set(3_000.0, 1_000.0, 8_300.0); // the wings full, the centreline half
        t.jettison(2_000.0, 0.0); // the centreline
        assert_eq!((t.total(), t.ctr_cap, t.capacity()), (7_800.0, 0.0, 7_800.0));
        t.set(3_000.0, 1_000.0, 8_300.0);
        t.jettison(1_000.0, 1_000.0); // the wings
        assert_eq!((t.total(), t.ctr, t.capacity()), (6_300.0, 500.0, 6_800.0));
    }

    #[test]
    fn the_barak_and_the_sufa_fill_the_manuals_tanks() {
        let b = Tanks::new(5_800.0);
        assert_eq!(b.gauge(1), [1_890.0, 2_810.0, 5_800.0]);
        assert_eq!(b.gauge(3), [550.0, 550.0, 5_800.0]);
        assert_eq!(b.gauge(2), [480.0, 480.0, 5_800.0]);
        let s = Tanks::new(8_850.0);
        assert_eq!(s.gauge(3), [2_075.0, 2_075.0, 8_850.0]);
    }

    #[test]
    fn a_chain_empties_from_its_far_end() {
        let mut t = Tanks::new(5_800.0);
        t.set(4_840.0, 0.0, 10_640.0);
        assert_eq!(t.gauge(4), [2_420.0, 2_420.0, 10_640.0]);
        t.feed(2_000.0, 0.0, 1, true);
        assert_eq!(t.gauge(4), [1_420.0, 1_420.0, 8_640.0]);
        assert_eq!(t.gauge(1), [1_890.0, 2_810.0, 8_640.0]);
        // The jettison: the external tanks gone, the internal ones full.
        t.set(0.0, 0.0, 5_800.0);
        assert_eq!(t.gauge(4), [0.0, 0.0, 5_800.0]);
    }

    #[test]
    fn the_centreline_tank_empties_first_and_shows_at_ext_ctr() {
        // Two 370 gal tanks (2,470 lb each) and the 300 gal centreline tank (2,002 lb): EXT CTR shows the centreline
        // tank's fuel on FR; the engine takes it before the wing tanks', from both systems.
        let mut t = Tanks::new(5_800.0);
        t.set(2.0 * 2_470.0 + 2_002.0, 2_002.0, 12_742.0);
        assert_eq!(
            (t.gauge(5), t.gauge(4), t.internal()),
            ([2_002.0, 0.0, 12_742.0], [2_470.0, 2_470.0, 12_742.0], 5_800.0)
        );
        t.feed(1_500.0, 0.0, 1, true);
        assert_eq!((t.gauge(5), t.gauge(4)), ([502.0, 0.0, 11_242.0], [2_470.0, 2_470.0, 11_242.0]));
        t.feed(1_000.0, 0.0, 1, true);
        assert_eq!((t.gauge(5)[0], t.gauge(4)), (0.0, [1_972.0, 2_470.0, 10_242.0]));
    }

    #[test]
    fn air_refuel_open_holds_the_external_fuel() {
        // AIR REFUEL at OPEN (ext_hold): the external tanks are depressurised; the engine takes internal fuel only.
        let mut t = Tanks::new(5_800.0);
        t.set(2.0 * 2_470.0 + 2_002.0, 2_002.0, 12_742.0);
        t.ext_hold = true;
        t.feed(1_000.0, 0.0, 1, true);
        assert_eq!((t.gauge(5)[0], t.gauge(4)[0], t.gauge(4)[1]), (2_002.0, 2_470.0, 2_470.0));
        assert_eq!(t.total(), 11_742.0);
        t.ext_hold = false;
        t.feed(1_000.0, 0.0, 1, true);
        assert_eq!(t.gauge(5)[0], 1_002.0, "CLOSE: the centreline tank feeds again");
    }

    #[test]
    fn aft_and_fwd_move_the_fuel_between_the_systems() {
        let mut t = Tanks::new(5_800.0);
        t.fill(3_000.0);
        let (aft, fwd) = (t.fuselage(AFT), t.fuselage(FWD));
        // FWD for six minutes at 4,000 lb/h: the forward system feeds the engine and the aft tanks.
        for _ in 0..360 {
            t.feed(4_000.0 / 3_600.0, 1.0 / 3_600.0, 3, true);
        }
        assert!(t.fuselage(FWD) < fwd - 400.0 - 200.0 && t.fuselage(AFT) > aft, "{:?}", t.gauge(1));
        assert!((t.total() - 2_600.0).abs() < 1.0);
        // AFT the other way.
        let mut u = Tanks::new(5_800.0);
        u.fill(3_000.0);
        u.feed(10.0, 0.01, 2, true);
        assert!(u.fuselage(AFT) < aft - 10.0 && u.fuselage(FWD) > fwd);
    }

    #[test]
    fn norm_keeps_the_aft_system_no_more_than_900_lb_heavier() {
        let mut t = Tanks::new(5_800.0);
        for _ in 0..3_600 {
            t.feed(1.0, 1.0 / 3_600.0, 1, true);
        }
        let heavy = t.fuselage(AFT) - t.fuselage(FWD);
        assert!(heavy <= AUTO_FWD_ON + 1.0, "{heavy}");
        // Out of NORM no transfer: the systems drain alike.
        let mut u = Tanks::new(5_800.0);
        for _ in 0..3_600 {
            u.feed(1.0, 1.0 / 3_600.0, 1, false);
        }
        assert!((u.fuselage(AFT) - u.fuselage(FWD) - 920.0).abs() < 1.0);
    }

    #[test]
    fn the_low_lights_and_the_test() {
        let mut t = Tanks::new(5_800.0);
        assert_eq!(t.low(1), [false, false]);
        assert_eq!(t.low(0), [true, true]);
        assert_eq!(t.gauge(0), [2_000.0, 2_000.0, 6_000.0]);
        t.fill(700.0);
        assert_eq!(t.low(1), [true, false]);
        assert!(!t.feed(800.0, 0.0, 1, true) || t.total() == 0.0);
        assert!(!t.feed(1.0, 0.0, 1, true));
    }

    #[test]
    fn the_f15e_tanks_and_their_order() {
        // Figure 1-6's shares of the Ra'am's 22,665 lb; external wing tanks on.
        let mut t = Tanks::f15e(22_665.0);
        assert!((t.f15_internal() - 13_050.0 * 22_665.0 / 22_550.0).abs() < 1.0);
        let ext = 2.0 * F15_EXT_TANK_LB;
        t.set(ext, 0.0, 22_665.0 + ext);
        let (mut sw, i) = (F15Fuel::default(), F15Feed { main_power: true, gear_up: true, ..F15Feed::default() });
        // WING/CTR selected: the wing tanks keep the internal tanks full, the CFTs wait.
        for _ in 0..1_200 {
            t.feed_f15(5.0, 1.0 / 3_600.0, &mut sw, &i);
        }
        assert!(t.lb[EXT][L] < F15_EXT_TANK_LB - 2_900.0 && t.lb[CFT][L] == t.cap[CFT][L], "{:?}", t.lb);
        assert!(t.f15_room() < 20.0);
        // CONF TANK: the CFTs now.
        sw.ext_cft = true;
        let wing = t.lb[EXT][L];
        for _ in 0..60 {
            t.feed_f15(10.0, 1.0 / 3_600.0, &mut sw, &i);
        }
        assert!(t.lb[EXT][L] == wing && t.lb[CFT][L] < t.cap[CFT][L]);
        // Gear handle down: no external wing transfer; STOP TRANS on the CFTs: none either.
        let gear = F15Feed { gear_up: false, ..i };
        sw.ext_cft = false;
        sw.ctl[SW_CFT] = STOP_TRANS;
        let before = t.total() - t.f15_internal();
        for _ in 0..100 {
            t.feed_f15(10.0, 1.0 / 3_600.0, &mut sw, &gear);
        }
        assert!((t.total() - t.f15_internal() - before).abs() < 1e-6);
    }

    #[test]
    fn the_f15e_cg_kick_dump_bingo_and_low() {
        let mut t = Tanks::f15e(22_665.0);
        let (mut sw, i) = (F15Fuel::default(), F15Feed { main_power: true, gear_up: true, ..F15Feed::default() });
        sw.ctl = [STOP_TRANS; 3];
        let t1 = t.lb[FUSELAGE][L] + t.lb[FUSELAGE][R];
        t.feed_f15(150.0, 0.1, &mut sw, &i);
        assert!((t1 - t.lb[FUSELAGE][L] - t.lb[FUSELAGE][R] - 150.0).abs() < 1e-6, "tank 1 alone first");
        assert_eq!(t.lb[WING][L], t.cap[WING][L]);
        // The dump: 910 lb/min until the BINGO caution drops the switch.
        sw.bingo_lb = t.f15_internal() - 1_000.0;
        sw.dump = true;
        let int = t.f15_internal();
        for _ in 0..60 {
            t.feed_f15(0.0, 1.0 / 3_600.0, &mut sw, &i);
        }
        assert!((int - t.f15_internal() - 910.0).abs() < 1.0, "{}", int - t.f15_internal());
        assert!(t.lb[WING][L] > t.lb[WING][R], "left wing heavy");
        for _ in 0..60 {
            t.feed_f15(0.0, 1.0 / 3_600.0, &mut sw, &i);
        }
        assert!(!sw.dump && t.f15_bingo(&sw));
        // BIT with the index above 6,000 lb lights BINGO; FUEL LOW by the feed tanks' sensors.
        let mut u = Tanks::f15e(22_665.0);
        let mut b = F15Fuel { bingo_lb: 6_500.0, qty_sel: 0, ..F15Fuel::default() };
        assert!(u.f15_bingo(&b) && u.gauge_f15(0) == [6_000.0, 6_000.0, 600.0, 600.0]);
        b.qty_sel = 1;
        assert!(!u.f15_bingo(&b));
        u.fill(1_200.0);
        assert_eq!(u.f15_low(), [false, true]);
    }

    #[test]
    fn the_float_switch_holds_the_external_tanks_back() {
        let empty = || {
            let mut t = Tanks::f15e(22_665.0);
            t.set(2.0 * F15_EXT_TANK_LB, F15_EXT_TANK_LB, 0.0);
            t
        };
        let mut sw = F15Fuel::default();
        let mut t = empty();
        t.refuel_f15(1_500.0, &sw);
        assert_eq!((t.lb[EXT], t.ctr), ([0.0; 2], 0.0));
        assert!((t.total() - 1_500.0).abs() < 1e-6);
        // A second's flow at a time: the external tanks start with tank 1 above 1,560 lb.
        while t.lb[EXT][L] == 0.0 {
            assert!(t.total() < 12_000.0, "the external tanks fill");
            t.refuel_f15(50.0, &sw);
        }
        assert!(t.lb[FUSELAGE][L] + t.lb[FUSELAGE][R] > F15_FLOAT_LB && t.ctr > 0.0);
        // ORIDE leaves the float switch out.
        sw.ar_oride = true;
        let mut t = empty();
        t.refuel_f15(1_500.0, &sw);
        assert!(t.lb[EXT][L] > 0.0 && t.ctr > 0.0);
        t.refuel_f15(60_000.0, &sw);
        assert!((t.total() - t.capacity()).abs() < 1e-6, "all full");
    }

    #[test]
    fn a_normal_flight_keeps_the_f15s_sides_level() {
        for (mut t, ext) in [(Tanks::f15e(22_665.0), 2.0 * F15_EXT_TANK_LB), (Tanks::f15e(22_665.0), 0.0)] {
            t.set(ext, 0.0, 22_665.0 + ext);
            let (mut sw, i) = (F15Fuel::default(), F15Feed { main_power: true, gear_up: true, ..F15Feed::default() });
            let mut worst = 0.0f64;
            // Burnt to 6,000 lb, half refuelled, burnt again.
            for part in 0..3 {
                if part == 1 {
                    for _ in 0..200 {
                        t.refuel_f15(40.0, &sw);
                        worst = worst.max(t.f15_moment().abs());
                    }
                    continue;
                }
                while t.total() > 6_000.0 {
                    sw.ext_cft = t.lb[EXT][L] <= 0.0;
                    t.feed_f15(3.0, 1.0 / 3_600.0, &mut sw, &i);
                    worst = worst.max(t.f15_moment().abs());
                }
            }
            assert!(worst < 60.0, "{worst} lb·m, external {ext}: {:?}", t.lb);
        }
    }

    #[test]
    fn the_f15e_refuels_at_norm_only() {
        let mut t = Tanks::f15e(22_665.0);
        t.set(2.0 * F15_EXT_TANK_LB, F15_EXT_TANK_LB, 5_000.0);
        let sw = F15Fuel { ctl: [STOP_REFUEL, NORM, STOP_REFUEL], ..F15Fuel::default() };
        t.refuel_f15(40_000.0, &sw);
        let int: f64 = t.cap[RSVR..=WING].iter().flatten().sum();
        assert!((t.f15_internal() - int).abs() < 1e-6);
        assert_eq!((t.lb[CFT], t.ctr), ([0.0; 2], 0.0));
        assert_eq!(t.lb[EXT], [F15_EXT_TANK_LB / 2.0; 2]);
    }
}
