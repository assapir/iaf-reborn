//! The F-15s' own emergencies (`iaf_flight::sixdof::emergencies`, modern-iaf/docs/flight-model.md §9.29) flown on the
//! 6-DoF: each one's sign, what it does left alone, and the TO's steps that end it. The other jets fly as they did.

use iaf_flight::aircraft::MILITARY;
use iaf_flight::sixdof::Body;
use iaf_flight::sixdof::failures::Failure;
use iaf_flight::sixdof::flight::SixDof;
use iaf_flight::sixdof::jets;
use iaf_flight::sixdof::twin::{LEFT, RIGHT};
use iaf_flight::{Controls, Envelope, Params, Start, Vec3};

/// A jet flown with its place, speed and attitude held: only its systems move.
struct Held {
    f: SixDof,
    b: Body,
}

impl Held {
    fn new(jet: &str, kt: f64, ft: f64) -> Held {
        let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
        let params = Params::from_section(ini.section("X").unwrap());
        let st = Start {
            position: Vec3::new(0.0, 0.0, ft * 0.3048),
            pitch: 0.0,
            roll: 0.0,
            heading: 0.0,
            velocity: Vec3::new(0.0, kt * 0.514444, 0.0),
            airborne: true,
            engine_on: true,
        };
        let mut f = SixDof::start(params, Envelope::parse(b""), jets::by_type(jet).unwrap(), st);
        f.unlimited_fuel = true;
        f.set_controls(Controls { throttle: MILITARY, ..Controls::default() });
        let b = *f.body();
        let mut h = Held { f, b };
        h.run(10.0);
        h
    }

    fn run(&mut self, s: f64) {
        for _ in 0..(s * 60.0) as usize {
            self.f.step(1.0 / 60.0);
            self.f.set_body(self.b);
        }
    }

    fn set(&mut self, name: &str, pos: i8) {
        assert!(self.f.set_switch(name, pos), "{name}");
    }

    fn throttle(&mut self, t: f32) {
        let c = self.f.controls();
        self.f.set_controls(Controls { throttle: t, ..c });
    }

    fn caution(&self, c: &str) -> bool {
        self.f.cautions15().contains(&c)
    }

    /// Engine `i`'s (RPM, running).
    fn engine(&self, i: usize) -> (f64, bool) {
        let e = &self.f.engines()[1 - i];
        (e.rpm, e.running)
    }

    fn now(&self, f: Failure) -> bool {
        self.f.failures.now(f)
    }
}

const F15S: [&str; 2] = ["F-15I", "F-15C"];

#[test]
fn an_amad_fire_ends_with_the_extinguisher_or_with_its_generator() {
    for jet in F15S {
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::AmadFire(0));
        h.set("discharge", 1);
        h.run(5.0);
        assert!(h.f.failures.em.amad_fire(), "no push-light in: the bottle stays full");
        h.set("discharge", 0);
        h.set("amad_push", 1);
        h.set("discharge", 1);
        h.run(4.0);
        assert!(!h.now(Failure::AmadFire(0)));
        h.run(60.0);
        assert!(!h.now(Failure::AmadFire(0)), "out for good");
        // Fed by the left generator: back after the bottle, out with its switch at OFF.
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::AmadFire(1));
        h.set("amad_push", 1);
        h.set("discharge", 1);
        h.run(4.0);
        assert!(!h.f.failures.em.amad_fire());
        h.run(12.0);
        assert!(h.f.failures.em.amad_fire(), "the generator feeds it");
        h.set("gen_l", 0);
        h.run(30.0);
        assert!(!h.f.failures.em.amad_fire());
        // The one bottle spent on it leaves none for an engine fire.
        h.set("amad_push", 0);
        h.set("discharge", 0);
        h.f.failures.start(Failure::EngineFire);
        h.set("fire_push_r", 1);
        h.set("discharge", 1);
        h.run(1.0);
        assert!(h.f.failures.fire(), "{jet}: the bottle is empty");
        // Left alone it takes the gearbox, then the engine.
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::AmadFire(0));
        h.run(95.0);
        assert!(h.caution("L GEN") && h.caution("HYD") && h.engine(LEFT).1);
        h.run(150.0);
        assert!(!h.engine(LEFT).1 && h.engine(RIGHT).1);
    }
}

#[test]
fn the_engine_fire_goes_out_by_its_push_light_and_the_extinguisher() {
    let mut h = Held::new("F-15I", 350.0, 10_000.0);
    h.f.failures.start(Failure::EngineFire);
    h.set("fire_push_l", 1);
    h.set("discharge", 1);
    h.run(1.0);
    assert!(h.f.failures.fire(), "the left bay, and the one bottle with it");
    let mut h = Held::new("F-15I", 350.0, 10_000.0);
    h.f.failures.start(Failure::EngineFire);
    h.set("fire_push_r", 1);
    h.set("discharge", 1);
    h.run(1.0);
    assert!(!h.f.failures.fire());
}

#[test]
fn a_burn_through_goes_out_at_idle_and_destroys_the_engine_in_afterburner() {
    for (i, side) in [(0, RIGHT), (1, LEFT)] {
        let f = Failure::BurnThrough(i);
        let mut h = Held::new("F-15I", 350.0, 10_000.0);
        h.f.failures.start(f);
        h.throttle(0.0);
        h.run(29.0);
        assert!(h.f.failures.em.burn_through()[side] && !h.f.failures.em.burn_through()[1 - side]);
        h.run(2.0);
        assert!(!h.now(f), "within 30 s at IDLE");
        h.throttle(1.0);
        h.run(1.0);
        assert!(h.now(f), "the afterburner lights it again");
        h.run(60.0);
        assert!(!h.engine(side).1 && h.engine(1 - side).1);
    }
}

#[test]
fn the_oil_runs_out_and_the_engine_with_it() {
    for jet in F15S {
        for (i, side, caution) in [(0, RIGHT, "R OIL PRESS"), (1, LEFT, "L OIL PRESS")] {
            let mut h = Held::new(jet, 350.0, 10_000.0);
            h.f.failures.start(Failure::Oil(i));
            h.run(5.0);
            assert!(!h.caution(caution), "still falling");
            h.run(30.0);
            assert!(h.caution(caution) && h.f.oil_psi(side, 45.0) < 8.0 && h.f.oil_psi(1 - side, 45.0) == 45.0);
            h.run(150.0);
            assert!(!h.engine(side).1 && h.engine(1 - side).1, "{jet}: seized");
            assert!(h.f.failures.em.dead(side));
        }
    }
}

#[test]
fn an_overheated_engine_cools_below_its_rpm() {
    for jet in F15S {
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::Overtemp(1));
        h.run(1.0);
        let c = h.f.forced_ftit_c(LEFT).unwrap();
        assert!(c > 1107.0 && h.f.forced_ftit_c(RIGHT).is_none(), "{c}");
        h.throttle(0.0);
        h.run(15.0);
        assert!(h.f.forced_ftit_c(LEFT).is_none() && !h.now(Failure::Overtemp(1)));
        h.throttle(MILITARY);
        h.run(100.0);
        assert!(!h.engine(LEFT).1 && h.engine(RIGHT).1);
    }
}

#[test]
fn a_stall_clears_with_the_throttle_chopped_and_stagnates_without() {
    for jet in F15S {
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::Stall(0));
        h.run(1.0);
        assert!(h.f.failures.em.no_thrust(RIGHT) && !h.f.failures.em.no_thrust(LEFT));
        h.throttle(0.0);
        h.run(3.0);
        assert!(!h.now(Failure::Stall(0)));
        h.throttle(MILITARY);
        h.run(10.0);
        assert!(h.engine(RIGHT).0 > 95.0, "back to full power");
        // Left alone: stagnated, the RPM under 60 % with its generator, the throttle without effect.
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::Stall(0));
        h.run(25.0);
        assert!(h.engine(RIGHT).0 < 57.0 && h.engine(RIGHT).1 && h.caution("R GEN"), "{:?}", h.engine(RIGHT));
        assert_eq!(h.f.failures.em.bangs(), 2);
        h.throttle(0.0);
        h.run(5.0);
        assert!(h.now(Failure::Stall(0)), "the throttle no longer helps");
        // OFF, then the restart.
        h.set("throttle_r", 0);
        h.run(2.0);
        assert!(!h.now(Failure::Stall(0)));
        h.set("throttle_mid_r", -1);
        h.run(40.0);
        assert!(h.engine(RIGHT).1 && h.engine(RIGHT).0 >= 60.0, "{jet}: relit {:?}", h.engine(RIGHT));
        // Never shut down: destroyed.
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::Stagnation(1));
        h.run(100.0);
        assert!(!h.engine(LEFT).1 && h.engine(RIGHT).1);
    }
}

#[test]
fn a_bleed_air_leak_ends_with_the_opposite_source() {
    for (i, caution, opposite) in [(0, "R BLEED AIR", 1), (1, "L BLEED AIR", 2)] {
        let mut h = Held::new("F-15I", 350.0, 10_000.0);
        h.f.failures.start(Failure::BleedLeak(i));
        h.run(1.0);
        assert!(h.caution(caution) && h.caution("ENGINE"));
        h.set("air_source", opposite);
        h.run(1.0);
        assert!(!h.caution(caution) && h.f.ecs().unwrap().air_on, "the other engine's air");
        // Left alone it spreads: both, until the source is OFF.
        h.set("air_source", 0);
        h.run(185.0);
        assert!(h.caution("R BLEED AIR") && h.caution("L BLEED AIR"));
        h.set("air_source", 3);
        h.run(1.0);
        assert!(!h.caution("R BLEED AIR") && !h.caution("L BLEED AIR"));
        assert!(!h.caution("ECS"), "ram air at 350 kt");
    }
}

#[test]
fn lost_cooling_needs_ram_air_at_the_right_speed() {
    for jet in F15S {
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::Cooling);
        h.run(1.0);
        assert!(h.caution("ECS"));
        h.set("temp_mode", 2);
        h.run(1.0);
        assert!(!h.caution("ECS") && !h.now(Failure::Cooling));
        h.set("temp_mode", 0);
        h.run(310.0);
        assert!(h.f.failures.em.radar_hot());
        let mut h = Held::new(jet, 550.0, 10_000.0);
        h.f.failures.start(Failure::Cooling);
        h.set("temp_mode", 2);
        h.run(1.0);
        assert!(h.caution("ECS"), "too fast for the ram air");
    }
}

#[test]
fn failed_boost_pumps_take_the_afterburner_and_then_the_engines() {
    for jet in F15S {
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::BoostPump(1));
        h.throttle(1.0);
        h.run(10.0);
        assert!(h.caution("L BST PUMP") && !h.caution("R BST PUMP") && h.caution("EMER BST ON"));
        assert!(!h.caution("BST SYS MAL"));
        assert!(h.f.engines().iter().all(|e| e.running && e.power <= 51.0), "no afterburner");
        // All three: low power flames them out, the right first; high power for three minutes keeps both.
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::BoostPump(2));
        h.run(185.0);
        assert!(h.caution("BST SYS MAL") && !h.caution("EMER BST ON") && h.engine(RIGHT).1 && h.engine(LEFT).1);
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::BoostPump(2));
        h.throttle(0.2);
        h.run(12.0);
        assert!(!h.engine(RIGHT).1 && h.engine(LEFT).1);
        h.run(8.0);
        assert!(!h.engine(LEFT).1);
        let mut h = Held::new(jet, 350.0, 20_000.0);
        h.f.failures.start(Failure::BoostPump(2));
        h.run(12.0);
        assert!(!h.engine(RIGHT).1, "above 15,000 ft in the first 30 s");
    }
}

#[test]
fn tank_1_feeds_by_gravity() {
    let left = |fail: bool| {
        let mut h = Held::new("F-15I", 350.0, 10_000.0);
        h.f.unlimited_fuel = false;
        if fail {
            h.f.failures.start(Failure::Tank1Pump);
        }
        h.throttle(1.0);
        h.run(240.0);
        (h.caution("XFER PUMP"), h.f.fuel_low())
    };
    assert!(!left(false).0 && left(true).0);
}

#[test]
fn a_leg_jams_up_and_the_emergency_handle_brings_it_down() {
    for (n, leg) in [(0, 0), (1, 1), (2, 2)] {
        let f = Failure::GearLeg(n);
        let mut h = Held::new("F-15I", 190.0, 3_000.0);
        h.f.failures.start(f);
        h.run(1.0);
        assert_eq!(h.f.failures.em.leg_up(), Some(leg));
        let c = h.f.controls();
        h.f.set_controls(Controls { gear_down: true, ..c });
        h.run(10.0);
        assert!(h.now(f), "the handle alone leaves it");
        h.set("alt_gear", 1);
        h.run(6.0);
        assert!(!h.now(f) && h.f.failures.em.leg_up().is_none());
    }
    let mut h = Held::new("F-15C", 300.0, 3_000.0);
    h.f.failures.start(Failure::GearLeg(1));
    h.set("alt_gear", 1);
    h.run(20.0);
    assert!(h.now(Failure::GearLeg(1)), "too fast");
}

#[test]
fn the_anti_skid_falls_back_to_the_pulser_and_the_accumulators_run_out() {
    for jet in F15S {
        let mut h = Held::new(jet, 200.0, 3_000.0);
        h.f.failures.start(Failure::AntiSkid);
        h.run(0.1);
        let b = h.f.f15().unwrap().brakes;
        assert!(!h.caution("ANTI-SKID"), "{jet}: its light waits for the gear");
        h.f.set_controls(Controls { gear_down: true, ..h.f.controls() });
        h.run(0.1);
        assert!(h.caution("ANTI-SKID") && b.braking(0.5) < 0.5 && b.braking(0.5) > 0.3);
        h.f.failures.start(Failure::Utility);
        h.run(6.0);
        assert!(h.caution("UTL A") && h.caution("UTL B") && !h.caution("JFS LOW"));
    }
    let p = jets::by_type("F-15I").unwrap().emergencies.unwrap().brakes;
    let mut b = iaf_flight::sixdof::gear::F15Brakes::default();
    b.set("emer_brake", 1, true);
    let mut presses = 0;
    while !b.spent {
        b.accumulator(&p, 1.0, false, 0.1);
        b.accumulator(&p, 0.0, false, 0.1);
        presses += 1;
    }
    assert_eq!((presses, b.braking(0.5)), (p.applications as i32 + 1, 0.0));
    let mut b = iaf_flight::sixdof::gear::F15Brakes::default();
    b.set("emer_brake", 1, true);
    (0..600).for_each(|_| b.accumulator(&p, 1.0, false, 0.1));
    assert!(!b.spent, "a minute's steady application");
}

#[test]
fn split_flaps_roll_the_jet_toward_the_side_left_up() {
    for jet in F15S {
        let roll = |split: bool| {
            let mut h = Held::new(jet, 180.0, 3_000.0);
            if split {
                h.f.failures.start(Failure::SplitFlap);
                h.run(6.0);
            }
            let c = h.f.controls();
            h.f.set_controls(Controls { flaps: 1.0, gear_down: true, ..c });
            h.run(6.0);
            let travel = h.f.flap_travel();
            (0..30).for_each(|_| h.f.step(1.0 / 60.0));
            (travel, h.f.body().omega.x)
        };
        let ((whole, p0), (half, p)) = (roll(false), roll(true));
        assert!((whole - 1.0).abs() < 1e-6 && (half - 0.5).abs() < 1e-6, "{whole} {half}");
        assert!(p < p0 - 0.005 && p > p0 - 0.35, "{jet}: slightly to the left, {p} of {p0} rad/s");
    }
}

/// The F-16s and the F-35I have none of it: started all the same, every emergency leaves them flying bit for bit as
/// they do without.
#[test]
fn the_other_jets_fly_as_they_did() {
    for jet in ["F-16", "F-16I", "F-35I"] {
        let fly = |start: bool| {
            let mut h = Held::new(jet, 350.0, 10_000.0);
            if start {
                for f in Failure::ALL
                    .into_iter()
                    .filter(|f| f.emergency() && !matches!(f, Failure::Utility | Failure::SplitFlap))
                    // Every jet's own (`engine_stall`).
                    .filter(|f| !matches!(f, Failure::Stall(_) | Failure::Stagnation(_)))
                {
                    h.f.failures.start(f);
                }
            }
            let c = Controls {
                throttle: 1.0,
                stick_x: 0.3,
                stick_y: 0.4,
                gear_down: true,
                flaps: 1.0,
                ..Default::default()
            };
            h.f.set_controls(c);
            (0..600).for_each(|_| h.f.step(1.0 / 60.0));
            (*h.f.body(), h.f.fuel_flow, h.f.state().rpm)
        };
        assert_eq!(fly(true), fly(false), "{jet}");
        assert!(jets::by_type(jet).unwrap().emergencies.is_none());
    }
}

/// A landing with one leg jammed up: the wing (or the nose) held up to the last, the jet stops on two legs and what it
/// rests on, the wing down on the missing leg's side.
#[test]
fn a_landing_on_two_legs_ends_stopped_and_whole() {
    for (jet, speed) in [("F-15I", 88.0), ("F-15C", 74.0)] {
        for leg in 0..3 {
            let mut f = Held::new(jet, 165.0, 200.0).f;
            f.failures.start(Failure::GearLeg(leg));
            f.step(1.0 / 60.0);
            let (mut t, mut down, mut was) = (0.0, false, 0.0);
            while t < 150.0 && f.state().crashed.is_none() && !(down && f.state().speed < 0.5) {
                let s = f.state();
                down |= s.on_ground;
                let sink = if s.position.z > 12.0 { -3.0 } else { -1.0 };
                let pitch = (0.17 + (sink - s.velocity[2]) * 0.05).clamp(0.05, 0.22);
                let rate = if t > 0.0 { (s.pitch - was) * 60.0 } else { 0.0 };
                was = s.pitch;
                f.set_controls(Controls {
                    throttle: if down { 0.0 } else { (0.4 + (speed - s.speed) * 0.06).clamp(0.0, MILITARY) },
                    stick_x: (-s.roll * 3.0).clamp(-1.0, 1.0),
                    stick_y: if down { 0.0 } else { ((pitch - s.pitch) * 2.0 - rate * 2.0).clamp(-0.6, 0.6) },
                    rudder: (-s.heading.sin() * 4.0).clamp(-1.0, 1.0),
                    gear_down: true,
                    brakes: down,
                    flaps: 1.0,
                });
                f.step(1.0 / 60.0);
                t += 1.0 / 60.0;
            }
            let s = f.state();
            assert!(
                f.state().crashed.is_none() && down && s.speed < 0.5,
                "{jet} leg {leg}: {:?} {t:.0} s {s:?}",
                f.state().crashed
            );
            let bank = s.roll.to_degrees();
            match leg {
                0 => assert!(s.pitch.to_degrees() < -3.0, "{jet}: on its nose, {}", s.pitch.to_degrees()),
                1 => assert!(bank < -4.0, "{jet}: on the left wing, {bank}"),
                _ => assert!(bank > 4.0, "{jet}: on the right wing, {bank}"),
            }
        }
    }
}

/// A cold jet on the ground, its JFS switch ON.
struct Cold(SixDof);

impl Cold {
    fn new(jet: &str, f: Option<Failure>) -> Cold {
        let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
        let params = Params::from_section(ini.section("X").unwrap());
        let st = Start {
            position: Vec3::ZERO,
            pitch: 0.0,
            roll: 0.0,
            heading: 0.0,
            velocity: Vec3::ZERO,
            airborne: false,
            engine_on: false,
        };
        let mut c = Cold(SixDof::start(params, Envelope::parse(b""), jets::by_type(jet).unwrap(), st));
        c.0.set_ground_height(0.0);
        if let Some(f) = f {
            c.0.failures.start(f);
        }
        c.0.set_switch("jfs_switch", 1);
        c.run(0.5);
        c
    }

    fn run(&mut self, s: f64) {
        (0..(s * 60.0) as usize).for_each(|_| self.0.step(1.0 / 60.0));
    }

    fn step(&mut self, step: &str) {
        assert_eq!(self.0.start_step(step), Ok(()), "{step}");
    }

    /// The right engine turned to its light-off and the throttle to IDLE.
    fn light(&mut self) {
        self.step("starter_r");
        self.run(20.0);
        self.step("engine_r");
    }

    fn right(&self) -> (f64, bool) {
        let e = &self.0.engines()[1];
        (e.rpm, e.running)
    }

    fn now(&self, n: u8) -> bool {
        self.0.failures.now(Failure::Start(n))
    }
}

#[test]
fn the_jfs_starts_on_its_two_accumulators() {
    for jet in F15S {
        let mut c = Cold::new(jet, None);
        let low = |c: &Cold| c.0.f15().unwrap().brakes.used >= 5.0;
        c.step("starter_r");
        assert!(low(&c), "{jet}: one used");
        c.0.set_switch("jfs_switch", 0);
        c.run(1.0);
        c.0.set_switch("jfs_switch", 1);
        c.step("starter_r");
        c.0.set_switch("jfs_switch", 0);
        c.run(1.0);
        c.0.set_switch("jfs_switch", 1);
        assert_eq!(c.0.start_step("starter_r"), Err("jfs_accumulator"), "{jet}: both empty");
        c.run(185.0);
        c.step("starter_r");
        c.run(20.0);
        c.step("engine_r");
        c.run(40.0);
        assert!(c.right().1 && !low(&c), "{jet}: the hand pump gave one, the engine charges them");
    }
}

#[test]
fn a_jfs_that_does_not_start_or_engage_works_after_the_steps() {
    for jet in F15S {
        let mut c = Cold::new(jet, Some(Failure::Start(0)));
        c.step("starter_r");
        c.run(12.0);
        assert!(!c.0.twin_sys.jfs_run && c.right().0 == 0.0 && c.now(0), "{jet}");
        c.0.set_switch("jfs_switch", 0);
        c.run(31.0);
        c.0.set_switch("jfs_switch", 1);
        c.step("starter_r");
        c.run(12.0);
        assert!(c.0.twin_sys.jfs_run && c.right().0 > 10.0 && !c.now(0), "{jet}: the second start");
        let mut c = Cold::new(jet, Some(Failure::Start(1)));
        c.light();
        assert!(c.0.failures.em.start.ready_out() && c.now(1), "{jet}: the start goes on without the light");
        c.run(40.0);
        assert!(c.right().1);
        let mut c = Cold::new(jet, Some(Failure::Start(2)));
        c.step("starter_r");
        c.run(12.0);
        assert!(c.0.twin_sys.jfs_run && c.right().0 == 0.0 && c.now(2), "{jet}: it runs and turns nothing");
        c.step("starter_r");
        c.run(5.0);
        assert!(c.right().0 == 0.0);
        c.0.set_switch("eng_master_r", 0);
        c.run(1.0);
        c.0.set_switch("eng_master_r", 1);
        c.step("starter_r");
        c.run(12.0);
        assert!(c.right().0 > 10.0 && !c.now(2), "{jet}: the master cycled");
    }
}

#[test]
fn no_light_a_hung_and_a_hot_start_end_with_the_throttle_at_off() {
    for jet in F15S {
        let mut c = Cold::new(jet, Some(Failure::Start(3)));
        c.light();
        c.run(25.0);
        assert!(c.right().0 < 19.0 && c.now(3), "{jet}: no light-off");
        c.step("cutoff_r");
        c.run(4.0);
        c.step("engine_r");
        c.run(25.0);
        assert!(!c.right().1, "{jet}: too soon");
        c.step("cutoff_r");
        c.run(11.0);
        assert!(!c.now(3) && c.right().0 > 17.0, "{jet}: the JFS turns it");
        c.step("engine_r");
        c.run(30.0);
        assert!(c.right().1, "{jet}: lit");

        let mut c = Cold::new(jet, Some(Failure::Start(4)));
        c.light();
        c.run(60.0);
        assert!((c.right().0 - 40.0).abs() < 0.1 && !c.right().1 && c.now(4), "{jet}: hung");
        c.step("cutoff_r");
        c.0.set_switch("eng_master_r", 0);
        c.run(1.0);
        assert!(!c.now(4), "{jet}");

        let mut c = Cold::new(jet, Some(Failure::Start(5)));
        c.light();
        c.run(10.0);
        let rising = c.0.forced_ftit_c(RIGHT).unwrap();
        assert!(rising > 200.0 && rising < 680.0, "{jet}: {rising}");
        c.step("cutoff_r");
        c.run(45.0);
        assert!(!c.now(5), "{jet}: cooled");
        c.step("engine_r");
        c.run(30.0);
        assert!(c.right().1 && c.0.forced_ftit_c(RIGHT).is_none(), "{jet}: the second start");
        let mut c = Cold::new(jet, Some(Failure::Start(5)));
        c.light();
        c.run(65.0);
        assert!(!c.right().1 && c.now(5), "{jet}: left hot it is destroyed");
        c.0.start_engine();
        c.run(100.0);
        assert!(!c.right().1, "{jet}: the start engine command does not bring it back");
        // The start engine command starts healthy engines.
        let mut c = Cold::new(jet, Some(Failure::Start(3)));
        c.0.start_engine();
        c.run(100.0);
        assert!(c.0.engines().iter().all(|e| e.running), "{jet}");
    }
}

#[test]
fn the_central_computer_comes_back_by_its_reset() {
    for jet in F15S {
        let mut h = Held::new(jet, 350.0, 10_000.0);
        assert!(!h.f.cc_failed());
        h.f.failures.start(Failure::CentralComputer);
        h.run(5.0);
        h.set("cc_reset", 1);
        assert!(h.f.cc_failed(), "{jet}: its fault is still there");
        h.run(30.0);
        assert!(h.f.cc_failed());
        h.set("cc_reset", -1);
        assert!(!h.f.cc_failed() && !h.now(Failure::CentralComputer), "{jet}");
        h.set("gnd_pwr_cc", 2);
        assert!(h.f.cc_failed(), "{jet}: its power off");
    }
}

#[test]
fn the_air_data_and_the_ins_take_their_instruments() {
    for jet in F15S {
        let mut h = Held::new(jet, 350.0, 10_000.0);
        assert!(h.f.air_shown().is_none() && !h.f.gear_tone());
        h.f.failures.start(Failure::AirData(0));
        h.run(1.0);
        let was = h.f.air_shown().unwrap();
        assert!(was.adc && (was.main_alt_ft - 10_000.0).abs() < 50.0 && h.f.gear_warning() && h.f.gear_tone(), "{jet}");
        h.b.pos.z = -20_000.0 * 0.3048;
        h.run(1.0);
        let now = h.f.air_shown().unwrap();
        assert!(now.main_alt_ft == was.main_alt_ft && now.main_cas_kt == was.main_cas_kt, "{jet}: they stand still");
        assert!(now.cas_kt < was.cas_kt - 10.0, "{jet}: the standby airspeed is right");
        // Blocked probes: the airspeed grows with the height.
        let mut h = Held::new(jet, 350.0, 10_000.0);
        h.f.failures.start(Failure::AirData(1));
        h.run(1.0);
        let was = h.f.air_shown().unwrap().cas_kt;
        h.b.pos.z = -12_000.0 * 0.3048;
        h.run(1.0);
        let now = h.f.air_shown().unwrap();
        assert!(now.cas_kt > was + 20.0 && !now.adc && h.caution("LAT STK LMT"), "{jet}: {} from {was}", now.cas_kt);
        let mut h = Held::new(jet, 350.0, 10_000.0);
        assert!(h.f.f15_ap(1, 0.0));
        h.run(1.0);
        h.f.failures.start(Failure::Attitude);
        h.run(1.0);
        assert!(h.caution("ATTITUDE") && !h.f.f15_ap_on(), "{jet}: attitude hold lets go");
    }
}

/// The Mach that `kt` true makes at 30,000 ft.
const KT_PER_MACH_30: f64 = 589.3;

#[test]
fn an_inlet_off_its_schedule_costs_thrust_and_stalls_under_mil() {
    for jet in F15S {
        // Subsonic: the light, no harm; the ramp switch puts the light out and ends it.
        let mut h = Held::new(jet, 0.8 * KT_PER_MACH_30, 30_000.0);
        let thrust = h.f.state().thrust_n;
        h.f.failures.start(Failure::Inlet(1));
        h.run(1.0);
        assert!(h.caution("L INLET") && h.caution("ENGINE") && !h.caution("R INLET"), "{jet}");
        assert!((h.f.state().thrust_n - thrust).abs() < 0.01 * thrust, "{jet}: subsonic");
        h.set("ramp_l", 1);
        h.run(1.0);
        assert!(!h.caution("L INLET") && !h.now(Failure::Inlet(1)), "{jet}");
        // Supersonic: the thrust falls, that side alone; the switch does not end it before Mach 1.0.
        let mut h = Held::new(jet, 1.5 * KT_PER_MACH_30, 30_000.0);
        let thrust = h.f.state().thrust_n;
        h.f.failures.start(Failure::Inlet(1));
        h.set("ramp_l", 1);
        h.run(1.0);
        assert!((0.9..0.97).contains(&(h.f.state().thrust_n / thrust)), "{jet}");
        assert!(h.now(Failure::Inlet(1)), "{jet}: still above Mach 1.0");
        assert_eq!(h.f.failures.em.bangs(), 0);
        // The throttle under MIL stalls that engine alone; MIL never does.
        h.throttle(0.4);
        h.run(4.0);
        assert!(h.f.failures.em.bangs() > 0, "{jet}");
        // Below Mach 1.0, the throttle at IDLE for 1.5 s: the engine is back.
        h.b.vel.x *= 0.5;
        h.throttle(0.0);
        h.run(3.0);
        let bangs = h.f.failures.em.bangs();
        h.throttle(MILITARY);
        h.run(12.0);
        assert!(h.f.failures.em.bangs() == bangs && !h.now(Failure::Inlet(1)), "{jet}");
        assert!(h.engine(LEFT).0 > 85.0 && h.engine(LEFT).1, "{jet}: {:?}", h.engine(LEFT));
        // A healthy jet with the switch at EMERG has the same limits; at AUTO none.
        let mut h = Held::new(jet, 1.5 * KT_PER_MACH_30, 30_000.0);
        h.throttle(0.4);
        h.run(4.0);
        assert_eq!(h.f.failures.em.bangs(), 0, "{jet}: healthy");
        h.set("ramp_r", 1);
        h.run(4.0);
        assert!(h.f.failures.em.bangs() > 0 && !h.caution("R INLET"), "{jet}");
    }
}

#[test]
fn smoke_fills_the_cockpit_until_the_vent_or_the_canopy_clears_it() {
    for jet in F15S {
        for source in [0, 1] {
            let mut h = Held::new(jet, 350.0, 10_000.0);
            h.f.failures.start(Failure::Smoke(source));
            h.run(30.0);
            assert!(h.f.ecs().unwrap().smoke > 0.9 && h.now(Failure::Smoke(source)), "{jet} {source}");
            // Breathed through the mask it takes the crew; 100 % oxygen keeps them.
            h.run(60.0);
            let choked = h.f.ecs().unwrap().hypoxia;
            assert!(choked > 0.1, "{jet} {source}: {choked}");
            h.set("oxy_100", 1);
            h.run(60.0);
            assert!(h.f.ecs().unwrap().hypoxia < choked, "{jet} {source}");
            h.set("emer_vent", 1);
            h.run(20.0);
            assert!(h.f.ecs().unwrap().smoke == 0.0 && !h.now(Failure::Smoke(source)), "{jet} {source}: vented");
        }
        let mut h = Held::new(jet, 300.0, 10_000.0);
        h.f.failures.start(Failure::Smoke(1));
        h.run(30.0);
        h.set("canopy_jett", 1);
        h.run(1.0);
        assert!(h.f.ecs().unwrap().smoke == 0.0 && !h.now(Failure::Smoke(1)), "{jet}: the canopy gone");
    }
}

/// The F-16s' and the F-35I's smoke: AIR SOURCE at RAM, or CABIN PRESS at DUMP, clears it; the F-16s' regulator at 100
/// % keeps the crew, as the canopy gone does, and their electrical smoke ends with the SNSR PWR switches.
#[test]
fn every_other_jets_smoke_ends_by_its_own_controls() {
    for (jet, switch, vent) in [("F-16", "air_source", 3), ("F-16I", "air_source", 3), ("F-35I", "cabin_press", 0)] {
        for source in [0, 1] {
            let mut h = Held::new(jet, 350.0, 10_000.0);
            h.f.failures.start(Failure::Smoke(source));
            h.run(90.0);
            let choked = h.f.ecs().unwrap().hypoxia;
            assert!(h.f.ecs().unwrap().smoke > 0.9 && h.now(Failure::Smoke(source)), "{jet} {source}");
            assert_eq!(choked > 0.1, jet != "F-35I", "{jet} {source}: {choked}");
            if jet != "F-35I" {
                h.set("oxy_100", 1);
                h.run(60.0);
                assert!(h.f.ecs().unwrap().hypoxia < choked, "{jet} {source}");
            }
            h.set(switch, vent);
            h.run(20.0);
            assert!(h.f.ecs().unwrap().smoke == 0.0 && !h.now(Failure::Smoke(source)), "{jet} {source}: vented");
            // The vent closed: the source goes on, but the F-35I's electrical one has burnt out.
            h.set(switch, 1);
            h.run(20.0);
            assert_eq!(h.now(Failure::Smoke(source)), (jet, source) != ("F-35I", 1), "{jet} {source}: closed again");
        }
        if jet == "F-35I" {
            continue;
        }
        let mut h = Held::new(jet, 300.0, 10_000.0);
        h.f.failures.start(Failure::Smoke(1));
        h.run(30.0);
        for n in ["fcr", "rdr_alt", "l_hdpt", "r_hdpt"] {
            assert!(h.now(Failure::Smoke(1)));
            h.f.start_switch(n, -1).unwrap();
        }
        h.run(100.0);
        assert!(h.f.ecs().unwrap().smoke == 0.0 && !h.now(Failure::Smoke(1)), "{jet}: its power off");
        let mut h = Held::new(jet, 300.0, 10_000.0);
        h.f.failures.start(Failure::Smoke(1));
        h.run(30.0);
        h.set("canopy_jett", 1);
        h.run(1.0);
        assert!(h.f.ecs().unwrap().smoke == 0.0, "{jet}: the canopy gone");
    }
}

/// Out of control (the jet held flat, its nose 60° and more over its path) each engine stalls by its manual's throttle:
/// the F110's over IDLE, the F100's and the F135's over MIL or on a push forward, the F-15s' in afterburner alone. A
/// stagnated single engine goes OFF and starts again.
#[test]
fn a_departure_stalls_the_engine_by_its_throttle() {
    // The jet falling at 120 kt with its nose level, at `ft`.
    let fall = |jet: &str, ft: f64, throttle: f32| {
        let mut h = Held::new(jet, 350.0, ft);
        h.throttle(throttle);
        h.b.vel = Vec3::new(20.0, 0.0, 60.0);
        h.f.set_body(h.b);
        h
    };
    let bangs = |mut h: Held, s: f64| {
        h.run(s);
        h.f.failures.em.bangs() > 0
    };
    for (jet, mil, push) in [
        ("F-16", true, true),
        ("F-16I", false, true),
        ("F-35I", false, true),
        ("F-15I", false, false),
        ("F-15C", false, false),
    ] {
        assert!(bangs(fall(jet, 35_000.0, 1.0), 5.0), "{jet}: afterburner");
        assert_eq!(bangs(fall(jet, 35_000.0, MILITARY), 5.0), mil, "{jet}: MIL");
        assert!(!bangs(fall(jet, 35_000.0, 0.0), 30.0), "{jet}: IDLE");
        let mut h = fall(jet, 15_000.0, 0.0);
        h.run(5.0);
        h.throttle(MILITARY);
        assert_eq!(bangs(h, 5.0), push, "{jet}: IDLE to MIL");
        // Level flight in afterburner: never.
        let mut h = Held::new(jet, 350.0, 35_000.0);
        h.throttle(1.0);
        assert!(!bangs(h, 20.0), "{jet}: level");
    }
    for jet in ["F-16", "F-16I", "F-35I"] {
        let mut h = fall(jet, 35_000.0, 1.0);
        h.run(4.0);
        assert!(h.f.failures.em.no_thrust(RIGHT) && h.f.forced_ftit_c(RIGHT).is_some(), "{jet}: stalled");
        h.throttle(0.0);
        h.run(4.0);
        assert!(!h.f.failures.em.no_thrust(RIGHT) && h.f.state().rpm > 55.0, "{jet}: cleared at IDLE");
        // Left in afterburner: stagnated, and only OFF and an air start bring it back.
        let mut h = fall(jet, 25_500.0, 1.0);
        h.run(20.0);
        h.b.vel = Vec3::new(180.0, 0.0, 0.0);
        h.throttle(0.0);
        h.run(5.0);
        assert!(h.f.failures.em.no_thrust(RIGHT) && h.f.state().rpm < 60.0 && h.f.state().thrust_n == 0.0, "{jet}");
        h.f.start_step("cutoff").ok(); // it answers "shutdown"
        h.run(3.0);
        assert!(!h.f.failures.em.no_thrust(RIGHT), "{jet}: OFF");
        h.f.start_step("engine").unwrap();
        h.run(60.0);
        assert!(h.f.state().rpm >= 60.0 && !h.f.failures.em.no_thrust(RIGHT), "{jet}: relit {}", h.f.state().rpm);
    }
}

/// Hard flying under control stalls no engine: full rolls, and a full pull held in afterburner until the jet is slow.
#[test]
fn hard_flying_stalls_no_engine() {
    for jet in ["F-16", "F-16I", "F-35I", "F-15I", "F-15C"] {
        for (what, stick_x, stick_y) in [("rolls", 1.0, 0.0), ("pull", 0.0, 1.0)] {
            let mut f = free(jet, 400.0, 30_000.0);
            f.unlimited_fuel = true;
            let mut alpha = 0.0f32;
            for _ in 0..20 * 60 {
                f.set_controls(Controls { stick_x, stick_y, throttle: 1.0, ..f.controls() });
                f.step(1.0 / 60.0);
                alpha = alpha.max(f.state().alpha.to_degrees());
            }
            assert_eq!(f.failures.em.bangs(), 0, "{jet}: {what}, {alpha} deg of angle of attack");
        }
    }
}

/// A jet left to fly by itself from `kt`, `ft`.
fn free(jet: &str, kt: f64, ft: f64) -> SixDof {
    let mut h = Held::new(jet, kt, ft);
    h.f.set_body(h.b);
    h.f
}

#[test]
fn the_controls_go_with_the_airspeed_with_both_engines_out() {
    for jet in F15S {
        // How far the ailerons go in 0.5 s of full stick to the right.
        let moved = |kt: f64, stop: bool| {
            let mut h = Held::new(jet, kt, 10_000.0);
            if stop {
                h.f.failures.start(Failure::Stagnation(0));
                h.f.failures.start(Failure::Stagnation(1));
                h.throttle(1.0);
                h.run(150.0); // both destroyed, the engines down to the windmill's
                assert!(!h.engine(LEFT).1 && !h.engine(RIGHT).1, "{jet}");
            }
            let was = h.f.surfaces().da;
            let c = h.f.controls();
            h.f.set_controls(Controls { stick_x: 1.0, ..c });
            h.run(0.5);
            (h.f.surfaces().da - was).abs()
        };
        let (fast, whole, slow) = (moved(420.0, true), moved(420.0, false), moved(120.0, true));
        assert!(fast > 1.0, "{jet}: 350 KCAS keeps the pumps up, {fast} of {whole}");
        assert!(slow < 0.1 && moved(120.0, false) > 1.0, "{jet}: too slow, nothing moves, {slow}");
        // Flown: full aft stick at speed still pulls the nose up, at the same speed with the engines running too.
        let pulled = |stop: bool| {
            let mut h = Held::new(jet, 380.0, 10_000.0);
            if stop {
                h.f.failures.start(Failure::Stagnation(0));
                h.f.failures.start(Failure::Stagnation(1));
                h.throttle(1.0);
                h.run(150.0);
            }
            let mut f = h.f;
            f.set_body(h.b);
            let c = f.controls();
            f.set_controls(Controls { stick_y: 1.0, ..c });
            (0..120).fold(0.0_f64, |g, _| {
                f.step(1.0 / 60.0);
                g.max(f64::from(f.state().g))
            })
        };
        let (out, run) = (pulled(true), pulled(false));
        assert!(out > 3.0, "{jet}: the engines out, {out} g of {run}");
    }
}

#[test]
fn an_unsafe_leg_shows_until_g_brings_its_light() {
    let mut h = Held::new("F-15I", 200.0, 2_000.0);
    let c = h.f.controls();
    h.f.set_controls(Controls { gear_down: true, ..c });
    h.f.failures.start(Failure::GearUnsafe(2));
    h.run(20.0);
    assert!(h.f.state().gear <= 0.0 && h.f.failures.em.unsafe_leg == Some(2) && h.f.failures.em.leg_up().is_none());
    assert!(h.f.gear_tone(), "the handle's down for 10 s without three green");
    let mut f = free("F-15I", 300.0, 5_000.0);
    f.failures.start(Failure::GearUnsafe(1));
    let c = f.controls();
    f.set_controls(Controls { gear_down: true, stick_y: 0.6, ..c });
    for _ in 0..180 {
        f.step(1.0 / 60.0);
    }
    assert_eq!(f.failures.em.unsafe_leg, None, "g loading brings the locked indication");
}

#[test]
fn an_afterburner_blows_out_and_the_control_or_the_throttle_lights_it_again() {
    for jet in ["F-15I", "F-15C", "F-16", "F-16I", "F-35I"] {
        let ab = |h: &Held| {
            if jet.starts_with("F-15") { h.f.engines()[1].power } else { h.f.state().thrust_n as f64 / 1_000.0 }
        };
        for (n, back) in [(0, true), (1, false)] {
            let mut h = Held::new(jet, 350.0, 10_000.0);
            h.f.failures.start(Failure::AbBlowout(n));
            h.run(2.0);
            assert!(!h.now(Failure::AbBlowout(n)), "{jet}: no afterburner yet to blow out");
            h.throttle(1.0);
            h.run(6.0);
            assert!(h.now(Failure::AbBlowout(n)) && h.f.state().rpm > 0.0, "{jet}");
            let out = ab(&h);
            h.run(14.0);
            assert_eq!(h.now(Failure::AbBlowout(n)), !back, "{jet}: three recycles in 12 s");
            h.throttle(MILITARY);
            h.run(0.5);
            h.throttle(1.0);
            h.run(8.0);
            assert!(!h.now(Failure::AbBlowout(n)) && ab(&h) > out + 10.0, "{jet}: MIL, then the afterburner again");
        }
    }
}

#[test]
fn the_pitch_trim_flies_the_jet_and_t_o_trim_centres_it() {
    let climb = |trim: f32| {
        let mut f = free("F-15I", 400.0, 15_000.0);
        f.trim_pitch(trim, 1.0);
        for _ in 0..180 {
            f.step(1.0 / 60.0);
        }
        f.state().pitch
    };
    assert!(climb(1.0) > climb(0.0) + 0.02 && climb(-1.0) < climb(0.0) - 0.02);
    let mut h = Held::new("F-15I", 350.0, 10_000.0);
    h.f.trim_pitch(-1.0, 1.0);
    h.set("to_trim", 1);
    h.run(3.0);
    assert!(h.f.pitch_trim().abs() < 1e-3 && h.f.ratios15().unwrap().4, "the T/O TRIM light");
}

#[test]
fn a_fire_or_a_cooling_failure_comes_at_the_start_and_ends_by_its_steps() {
    use iaf_flight::sixdof::failures::{When, from_course};
    for jet in F15S {
        let started = |id: &str, seed: u64| {
            let mut c = Cold::new(jet, None);
            c.step("main_power");
            let (f, when) = from_course(id, "engine_start", 5.0, seed).unwrap();
            assert_eq!(when, When::EngineStart(5.0));
            c.0.failures.plan(f, when);
            c.run(30.0);
            assert!(!c.0.failures.on(f), "{jet} {id}: not before the engine runs");
            c.light();
            c.run(40.0);
            assert!(c.0.failures.on(f), "{jet} {id}");
            (c, f)
        };
        // The engine's: IDLE is no step of it; its light pushed, the throttle OFF, the extinguisher (TO 1F-15E-1 p. 3-4).
        let (mut c, f) = started("engine_fire_start", 0);
        c.run(20.0);
        assert!(c.0.failures.now(f), "{jet}: untouched it burns on");
        c.0.set_switch("fire_push_r", 1);
        let _ = c.0.start_step("cutoff_r"); // the push-light has cut the fuel already
        c.0.set_switch("discharge", 1);
        c.run(1.0);
        assert!(!c.0.failures.now(f) && !c.right().1, "{jet}");
        // The AMAD's: its light pushed, the extinguisher, which shuts the JFS down (p. 3-2A).
        let (mut c, f) = started("amad_fire_start", 0);
        c.step("starter_l");
        c.run(2.0);
        assert!(c.0.twin_sys.jfs_run);
        c.0.set_switch("amad_push", 1);
        c.0.set_switch("discharge", 1);
        c.run(4.0);
        assert!(!c.0.failures.now(f) && !c.0.twin_sys.jfs_run, "{jet}");
        // The cooling's: with one engine the avionics shut down by themselves until it gives 73 % (p. 3-4).
        let (mut c, f) = started("cooling_start", 0);
        c.run(1.0);
        assert!(c.0.failures.em.avionics_off && c.0.power() < 2 && c.0.failures.now(f), "{jet}");
        let s = c.0.controls();
        c.0.set_controls(Controls { throttle: MILITARY, brakes: true, ..s });
        c.run(15.0);
        let (off, power, rpm) = (c.0.failures.em.avionics_off, c.0.power(), c.right());
        assert!(!off && power == 2, "{jet}: {off} {power} {rpm:?}");
        assert!(!c.0.failures.em.uncooled(), "{jet}: one engine at that RPM cools them");
        // The ground crew has restored it two minutes later: both engines up, the radar lasts.
        c.run(120.0);
        c.0.set_controls(Controls { throttle: 0.0, brakes: true, ..s });
        c.run(10.0);
        let ten_minutes = |c: &mut Cold| {
            c.step("starter_l");
            c.run(20.0);
            c.step("engine_l");
            c.run(600.0);
            assert!(c.0.engines().iter().all(|e| e.running), "{jet}");
            assert!(!c.0.failures.em.radar_hot() && !c.0.failures.now(f), "{jet}");
        };
        ten_minutes(&mut c);
        // With both engines running it does not come back by itself; one shut down lets the ground crew at it.
        let mut c = Cold::new(jet, None);
        c.step("main_power");
        c.0.set_controls(Controls { throttle: 0.0, brakes: true, ..s });
        c.0.start_engine();
        c.run(150.0);
        assert!(c.0.engines().iter().all(|e| e.running), "{jet}");
        c.0.failures.start(f);
        c.run(130.0);
        assert!(c.0.failures.em.uncooled(), "{jet}");
        c.0.start_step("cutoff_l").ok(); // it answers "shutdown"
        c.run(130.0);
        assert!(!c.0.failures.now(f), "{jet}");
        c.0.set_switch("jfs_switch", 1);
        c.run(5.0);
        ten_minutes(&mut c);
    }
}

#[test]
fn the_rudder_rolls_the_jet_the_other_way_at_negative_g() {
    for jet in F15S {
        // The roll and the greatest pitch rate of a full right pedal held 2 s after the stick has set the load factor,
        // then the roll rate 1.5 s after the controls are let go.
        let flown = |stick_y: f32| {
            let mut f = free(jet, 400.0, 15_000.0);
            let c = f.controls();
            f.set_controls(Controls { stick_y, ..c });
            (0..45).for_each(|_| f.step(1.0 / 60.0));
            f.set_controls(Controls { stick_y, rudder: 1.0, ..c });
            let (mut roll, mut q) = (0.0, 0.0_f64);
            for _ in 0..120 {
                f.step(1.0 / 60.0);
                let o = f.body().omega;
                roll += o.x.to_degrees() / 60.0;
                q = q.max(o.y.to_degrees().abs());
            }
            f.set_controls(Controls { stick_y: 0.0, rudder: 0.0, ..c });
            (0..90).for_each(|_| f.step(1.0 / 60.0));
            (roll, q, f.body().omega.x.to_degrees())
        };
        let (up, _, _) = flown(0.35);
        assert!(up > 20.0, "{jet}: at positive g it rolls with the pedal, {up}");
        let (down, q, after) = flown(-0.6);
        assert!(down < -30.0, "{jet}: at negative g the other way, {down}");
        assert!(q > 6.0, "{jet}: the nose swings, {q}");
        assert!(after.abs() < 15.0, "{jet}: let go it recovers, {after}");
    }
}

#[test]
fn the_seat_is_locked_on_a_cold_jet_and_the_standby_attitude_cages() {
    for jet in F15S {
        let mut c = Cold::new(jet, None);
        assert_eq!(c.0.switch("seat_arm"), 0, "{jet}: cold and safe");
        c.0.set_switch("seat_arm", -1);
        assert_eq!(c.0.switch("seat_arm"), 1);
        let mut c = Cold::new(jet, None);
        c.0.start_engine();
        assert_eq!(c.0.switch("seat_arm"), 1, "{jet}: the start engine command skips the checklist");
        let mut h = Held::new(jet, 350.0, 10_000.0);
        assert_eq!(h.f.switch("seat_arm"), 1, "{jet}: in the air");
        h.set("sby_cage", 1);
        h.run(0.1);
        assert!(h.f.f15().unwrap().standby.shown().2, "{jet}: OFF");
    }
}

#[test]
fn the_paddle_switch_puts_the_steering_on_the_accumulator() {
    // The heading a hard pedal gives in 4 s at 12 m/s, circuit A of the utility system failed or not.
    let turned = |fail: bool, emer: i8, paddle: bool| {
        let mut c = Cold::new("F-15I", None);
        c.0.start_engine();
        c.run(90.0);
        if fail {
            c.0.failures.start(Failure::HydB);
        }
        c.0.set_switch("emer_brake", emer);
        c.0.set_switch("parking_brake", 0);
        c.0.ap_panel.paddle = paddle;
        let mut b = *c.0.body();
        b.vel.x = 12.0;
        c.0.set_body(b);
        c.0.set_controls(Controls { rudder: 1.0, brakes: false, ..c.0.controls() });
        c.run(4.0);
        c.0.heading_deg().rem_euclid(360.0)
    };
    let normal = turned(false, 0, false);
    assert!(normal > 10.0, "{normal}");
    let off = turned(false, 0, true);
    assert!(off < 0.3 * normal || off > 350.0, "the paddle alone: no steering, {off}");
    let sluggish = turned(true, 1, false);
    let full = turned(true, 1, true);
    assert!(sluggish < 0.8 * full && full > 0.8 * normal, "{sluggish} {full} {normal}");
}
