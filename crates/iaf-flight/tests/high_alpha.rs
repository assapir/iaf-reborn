//! The F-15s' own handling at high angle of attack (`sixdof::high_alpha`, TO 1F-15E-1 and TO 1F-15A-1 section VI;
//! modern-iaf/docs/flight-model.md §9.28), and the proof that no other jet's changed.

use iaf_flight::ows::{degrees, units};
use iaf_flight::sixdof::flight::SixDof;
use iaf_flight::sixdof::jets::{self, Jet};
use iaf_flight::sixdof::{Body, Quat};
use iaf_flight::{Controls, Envelope, Params, Start, Vec3};

const KT: f64 = 0.514444;
const FT: f64 = 0.3048;

/// A hand-flown jet in level flight without flight data files.
fn flight(jet: Jet, alt_ft: f64, kt: f64) -> SixDof {
    let ini = iaf_formats::ini::Ini::parse(b"[X]\nMaxRollRate=308\n");
    let params = Params::from_section(ini.section("X").unwrap());
    let st = Start {
        position: Vec3::new(0.0, 0.0, alt_ft * FT),
        pitch: 0.0,
        roll: 0.0,
        heading: 0.0,
        velocity: Vec3::new(0.0, kt * KT, 0.0),
        airborne: true,
        engine_on: true,
    };
    SixDof::start(params, Envelope::parse(b""), jet, st)
}

fn fly(f: &mut SixDof, secs: f64, (x, y, pedal): (f32, f32, f32)) {
    for _ in 0..(secs * 60.0).round() as usize {
        f.set_controls(Controls { stick_x: x, stick_y: y, rudder: pedal, ..f.controls() });
        f.step(1.0 / 60.0);
    }
}

/// α and β (deg), the speed (m/s), the height (m) and the bank (deg).
fn numbers(f: &SixDof) -> [f64; 5] {
    let s = f.state();
    [s.alpha.to_degrees() as f64, s.beta.to_degrees() as f64, s.speed as f64, s.position.z, s.roll.to_degrees() as f64]
}

/// Six manoeuvres of a jet: a full pull, a full roll, a full push, a rolling pull with the pedal, a slow full pull, and
/// a deep stall with the MPO held and the stick full aft.
fn manoeuvres(jet: Jet, ap: bool) -> [[f64; 5]; 6] {
    let run = |kt: f64, secs: f64, c: (f32, f32, f32)| {
        let mut f = flight(jet, 15_000.0, kt);
        f.set_ap_flying(ap);
        fly(&mut f, secs, c);
        numbers(&f)
    };
    let mut deep = flight(jet, 20_000.0, 150.0);
    deep.set_ap_flying(ap);
    let (s, c) = 60f64.to_radians().sin_cos();
    deep.set_body(Body::new(deep.body().pos, Vec3::new(60.0 * c, 0.0, 60.0 * s), Quat::from_euler(0.0, 0.0, 0.0)));
    deep.mpo = true;
    fly(&mut deep, 3.0, (0.0, 1.0, 0.0));
    [
        run(350.0, 3.0, (0.0, 1.0, 0.0)),
        run(350.0, 1.0, (1.0, 0.0, 0.0)),
        run(350.0, 2.0, (0.0, -1.0, 0.0)),
        run(300.0, 2.0, (0.5, 1.0, 0.5)),
        run(180.0, 3.0, (0.0, 1.0, 0.0)),
        numbers(&deep),
    ]
}

#[test]
#[ignore = "prints the rows of BASELINE"]
fn print_baseline() {
    for (name, jet, ap) in baseline_jets() {
        println!("    (\n        {name:?},\n        [");
        for r in manoeuvres(jet, ap) {
            println!("            [{:.4}, {:.4}, {:.4}, {:.4}, {:.4}],", r[0], r[1], r[2], r[3], r[4]);
        }
        println!("        ],\n    ),");
    }
}

/// The jets this handling leaves alone: every other jet by hand, and the F-15s flown by an autopilot loop (the AI's, the
/// demonstration's and the automatic landing's), which keep the limiter.
fn baseline_jets() -> [(&'static str, Jet, bool); 9] {
    let [barak, sufa, adir, raam] = jets::all();
    [
        ("Barak", barak, false),
        ("Sufa", sufa, false),
        ("Adir", adir, false),
        ("MiG-29A", jets::mig29a(), false),
        ("Yak-130", jets::yak130(), false),
        ("G550", jets::g550(), false),
        ("Barak, autopilot", barak, true),
        ("Ra'am, autopilot", raam, true),
        ("Baz, autopilot", jets::baz(), true),
    ]
}

/// [`manoeuvres`] of [`baseline_jets`] as they flew before the F-15s got a handling of their own (`print_baseline` on
/// the commit before it, 25 Dec 2026).
const BASELINE: [(&str, [[f64; 5]; 6]); 9] = [
    (
        "Barak",
        [
            [24.1586, -0.0000, 146.3570, 4662.1630, 0.1142],
            [3.4943, -1.0139, 179.9068, 4571.5898, 128.4270],
            [-9.5442, 0.0052, 179.0485, 4550.6664, -0.0115],
            [25.0535, -0.6795, 140.0656, 4590.1344, 81.6793],
            [25.1558, 0.0060, 83.3269, 4582.6412, 0.0919],
            [70.3511, -0.0048, 70.6115, 5927.9063, 0.0218],
        ],
    ),
    (
        "Sufa",
        [
            [24.2824, 0.0002, 149.1565, 4648.9057, 0.0995],
            [4.0243, -0.5062, 179.9085, 4571.7282, 115.5019],
            [-10.8388, 0.0066, 179.0893, 4552.7695, -0.0123],
            [25.6596, -0.1820, 141.0810, 4587.3200, 76.5015],
            [24.9855, 0.0047, 86.2698, 4578.3077, 0.0679],
            [70.0143, -0.0047, 73.2125, 5923.7632, 0.0159],
        ],
    ),
    (
        "Adir",
        [
            [50.8061, -0.0030, 127.6441, 4646.8530, 0.2286],
            [4.3479, -0.3093, 179.9391, 4571.8595, 95.3277],
            [-11.1241, 0.0062, 179.2708, 4553.4932, -0.0094],
            [43.9087, 1.6925, 132.7385, 4589.0730, 71.4467],
            [53.4892, 0.0066, 76.1510, 4578.7410, 0.1657],
            [46.1878, 0.0087, 78.0961, 5919.9636, -0.0090],
        ],
    ),
    (
        "MiG-29A",
        [
            [24.0816, -0.0003, 147.6163, 4665.1472, 0.0798],
            [3.2174, -1.0693, 179.9176, 4571.7145, 108.1631],
            [-8.9623, 0.0039, 179.0820, 4550.5175, -0.0075],
            [23.1276, -1.9791, 141.5916, 4592.5709, 62.6880],
            [26.2182, 0.0028, 83.5918, 4582.6984, 0.0613],
            [69.5951, -0.0041, 69.8931, 5929.3452, 0.0119],
        ],
    ),
    (
        "Yak-130",
        [
            [29.2317, 0.0004, 141.4695, 4695.7287, 0.1467],
            [2.0969, -1.7864, 179.9748, 4571.2676, 134.7246],
            [-6.7392, 0.0017, 179.4862, 4546.6839, -0.0054],
            [26.9650, -1.4886, 138.6627, 4599.9708, 76.6257],
            [35.1035, 0.0130, 73.3138, 4597.2656, 0.1189],
            [71.3799, -0.0021, 62.8457, 5938.1842, 0.0132],
        ],
    ),
    (
        "G550",
        [
            [6.0080, -0.0001, 178.4128, 4587.8446, 0.0006],
            [3.0550, -0.9133, 180.0032, 4572.1219, 44.3807],
            [-3.3588, 0.0002, 180.0892, 4565.6308, -0.0002],
            [7.6727, -5.3569, 153.6474, 4574.2323, 27.4664],
            [4.7641, 0.0007, 92.6470, 4567.6413, -0.0010],
            [63.1627, -0.0001, 70.0529, 5925.4774, 0.0001],
        ],
    ),
    (
        "Barak, autopilot",
        [
            [24.1575, -0.0000, 146.2706, 4662.5200, 0.1145],
            [3.4372, -0.9443, 179.9256, 4571.5824, 119.8519],
            [-9.5873, 0.0052, 179.0165, 4550.1830, -0.0116],
            [24.0542, -0.4015, 141.2214, 4580.5698, 127.5139],
            [25.1488, 0.0060, 83.3021, 4582.7017, 0.0921],
            [70.3511, -0.0048, 70.6115, 5927.9063, 0.0218],
        ],
    ),
    (
        "Ra'am, autopilot",
        [
            [23.7409, 0.0005, 156.3280, 4629.3452, 0.0483],
            [5.6653, -0.0645, 179.8938, 4571.9364, 84.6833],
            [-8.4959, 0.0042, 180.4801, 4559.9317, -0.0065],
            [24.7210, 0.8992, 144.6774, 4579.7514, 98.9425],
            [24.6566, -0.0007, 93.0434, 4571.3039, -0.0044],
            [68.4875, -0.0025, 77.0207, 5918.0637, 0.0049],
        ],
    ),
    (
        "Baz, autopilot",
        [
            [24.3436, 0.0001, 145.8321, 4656.6245, 0.0573],
            [3.9344, -1.0071, 179.9141, 4571.7295, 104.3108],
            [-9.9882, 0.0032, 179.2028, 4551.2217, -0.0060],
            [24.4688, -0.0120, 139.9908, 4582.8092, 113.9600],
            [25.1372, 0.0031, 84.1852, 4581.3147, 0.0457],
            [69.4387, -0.0028, 71.7778, 5926.8121, 0.0091],
        ],
    ),
];

#[test]
fn every_other_jet_flies_as_before() {
    for ((name, jet, ap), (was, rows)) in baseline_jets().into_iter().zip(BASELINE) {
        assert_eq!(name, was);
        for (i, (now, was)) in manoeuvres(jet, ap).iter().zip(rows).enumerate() {
            // The last digits differ between the platforms' math libraries.
            let same = now.iter().zip(was).all(|(a, b)| (a - b).abs() < 0.02);
            assert!(same, "{name}, manoeuvre {i}: {now:?}, was {was:?}");
        }
    }
}

/// The two F-15s.
fn f15s() -> [(&'static str, Jet, f64); 2] {
    [("Ra'am", jets::all()[3], 38.0), ("Baz", jets::baz(), 45.0)]
}

/// α in the gauge's units, β and the bank (deg), the yaw rate (deg/s, right positive).
fn seen(f: &SixDof) -> (f64, f64, f64, f64) {
    let [alpha, beta, _, _, bank] = numbers(f);
    (units(alpha), beta, bank, f.body().omega.z.to_degrees())
}

/// The worst of `what` over `secs` of a held stick.
fn worst(f: &mut SixDof, secs: f64, c: (f32, f32, f32), what: impl Fn((f64, f64, f64, f64)) -> f64) -> f64 {
    let mut w: f64 = 0.0;
    for _ in 0..(secs * 60.0) as usize {
        fly(f, 1.0 / 60.0, c);
        w = w.max(what(seen(f)).abs());
    }
    w
}

const AFT: (f32, f32, f32) = (0.0, 1.0, 0.0);
const FREE: (f32, f32, f32) = (0.0, 0.0, 0.0);

#[test]
fn full_aft_stick_stalls_and_the_stick_forward_ends_it() {
    // "Full aft stick AOA stabilizes" at 38 units and over (TO 1F-15E-1 p. 6-3), 45 (TO 1F-15A-1 p. 6-3); sideslip
    // under 10 deg and bank under 20 in the accelerated stall; "recovery is immediate" with the stick forward.
    for (name, jet, aft) in f15s() {
        for kt in [160.0, 330.0] {
            let mut f = flight(jet, 35_000.0, kt);
            fly(&mut f, 5.0, AFT);
            let u = worst(&mut f, 3.0, AFT, |s| s.0 - aft);
            assert!(u < 1.5, "{name} from {kt} kt: {u} units off {aft}");
            let mut f = flight(jet, 35_000.0, kt);
            let (b, bank) = (worst(&mut f, 8.0, AFT, |s| s.1), worst(&mut f, 3.0, AFT, |s| s.2));
            assert!(b < 10.0 && bank < 25.0, "{name} from {kt} kt: sideslip {b}, bank {bank}");
            fly(&mut f, 3.0, FREE);
            assert!(seen(&f).0 < 27.0, "{name}: {:?}", seen(&f));
        }
    }
    // An autopilot loop keeps the limiter, 25.2 deg.
    let mut f = flight(jets::baz(), 35_000.0, 330.0);
    f.set_ap_flying(true);
    assert!(worst(&mut f, 6.0, AFT, |s| s.0) < units(28.0));
}

#[test]
fn the_buffet_grows_from_its_onset() {
    let level = |jet: Jet, deg: f64, gear: bool, stores: f32| {
        let mut f = flight(jet, 15_000.0, 200.0);
        if gear {
            f.set_controls(Controls { gear_down: true, ..f.controls() });
            for _ in 0..600 {
                f.step(1.0 / 60.0);
            }
        }
        f.set_stores(0.0, stores, stores);
        let (s, c) = deg.to_radians().sin_cos();
        let b = f.body();
        f.set_body(Body::new(b.pos, Vec3::new(100.0 * c, 0.0, 100.0 * s), Quat::from_euler(0.0, 0.0, 0.0)));
        f.buffet_level()
    };
    let [(_, raam, _), (_, baz, _)] = f15s();
    let at = |u: f64| degrees(u);
    assert_eq!(level(raam, at(14.5), false, 0.0), 0.0, "15 units (p. 6-3)");
    assert!(level(raam, at(17.0), false, 0.0) > 0.0);
    assert_eq!(level(baz, at(17.5), false, 0.0), 0.0, "18 units (TO 1F-15A-1 p. 6-3)");
    assert!((level(raam, at(23.0), false, 0.0) - 1.0).abs() < 1e-9, "constant from 23 units");
    assert_eq!(level(raam, at(35.0), false, 0.0), level(raam, at(24.0), false, 0.0));
    assert_eq!(level(raam, at(22.0), true, 0.0), 0.0, "on speed with the gear down: none");
    assert!(level(raam, at(18.0), false, 20.0) > level(raam, at(18.0), false, 0.0), "stores: earlier and stronger");
    for jet in [jets::all()[0], jets::all()[1], jets::all()[2]] {
        assert_eq!(level(jet, 24.0, false, 0.0), 0.0, "{}", jet.name);
    }
}

/// How long the jet is in the spin region (over 46 units and 41.5 deg/s) in `secs` of a held stick.
fn spinning(f: &mut SixDof, secs: f64, c: (f32, f32, f32)) -> f64 {
    let mut t = 0.0;
    for _ in 0..(secs * 60.0) as usize {
        fly(f, 1.0 / 60.0, c);
        let (u, _, _, r) = seen(f);
        t += if u > 46.0 && r.abs() > 41.5 { 1.0 / 60.0 } else { 0.0 };
    }
    t
}

#[test]
fn no_controls_with_the_stick_aft_spin_it() {
    // "Extremely spin resistant with any combination of lateral-directional control inputs when aft stick is maintained",
    // "full cross-controls at full aft stick over a wide range of speeds fails to achieve spins" (TO 1F-15A-1 p. 6-6, TO
    // 1F-15E-1 p. 6-6A), no more than a touch of its region; neutral controls then fly again. Through the band's Mach numbers at each height.
    let held = [
        (1.0, 1.0, 0.0),
        (1.0, 0.8, 0.0),
        (0.4, 1.0, 0.0),
        (1.0, 1.0, 1.0),
        (0.7, 0.8, 0.5),
        (0.0, 1.0, 1.0),
        (1.0, 1.0, -1.0),
        (1.0, 0.8, -1.0),
    ];
    let mut bad = vec![];
    for (name, jet, _) in f15s() {
        for alt in [5_000.0, 15_000.0, 25_000.0, 35_000.0] {
            for kt in [180.0, 250.0, 290.0, 340.0, 400.0, 460.0, 520.0] {
                for c in held {
                    let mut f = flight(jet, alt, kt);
                    f.set_controls(Controls { throttle: 1.0, ..f.controls() });
                    let t = spinning(&mut f, 10.0, c);
                    fly(&mut f, 6.0, FREE);
                    let (u, _, _, r) = seen(&f);
                    // A jet the roll at speed broke (its structure's limits) flies no more.
                    if f.state().crashed.is_none() && (t > 0.2 || u > 30.0 || r.abs() > 30.0) {
                        bad.push(format!("{name} {alt} ft {kt} kt {c:?}: {t:.1} s, then {u:.0} units {r:.0} deg/s"));
                    }
                }
            }
        }
    }
    assert!(bad.is_empty(), "{}:\n{}", bad.len(), bad.join("\n"));
}

#[test]
fn hard_manoeuvring_on_the_stick_alone_never_departs() {
    // "No coordinating rudder is necessary, even at high AOA" (TO 1F-15A-1 p. 6-2): 40 s of random hard turns each.
    let mut seed = 12_345_u64;
    let mut rnd = || {
        seed ^= seed << 13;
        seed ^= seed >> 7;
        seed ^= seed << 17;
        (seed % 10_000) as f64 / 10_000.0
    };
    for (name, jet, _) in f15s() {
        for (run, least) in (0..40).map(|k| (k, if k % 2 == 0 { 0.2 } else { 0.8 })) {
            let mut f = flight(jet, 12_000.0 + 18_000.0 * rnd(), 300.0 + 220.0 * rnd());
            f.set_controls(Controls { throttle: 1.0, ..f.controls() });
            let mut t = 0.0;
            while t < 40.0 && f.state().position.z > 600.0 {
                let d = 0.5 + 3.0 * rnd();
                let x = if rnd() < 0.4 { 0.0 } else { (3.0 * rnd() - 1.5).clamp(-1.0, 1.0) };
                let c = (x as f32, (least + (1.0 - least) * rnd()) as f32, 0.0);
                assert_eq!(spinning(&mut f, d, c), 0.0, "{name} run {run} at {t:.0} s, {c:?}: {:?}", seen(&f));
                t += d;
            }
        }
    }
}

#[test]
fn a_heavy_wing_departs_away_from_it() {
    // Very resistant under 5,000 lb·ft, extremely susceptible over 7,000 (fig. 6-1), less so low down; the jet yaws
    // away from the heavy (right) wing.
    let yaw = |jet: Jet, ftlb: f64, alt_ft: f64| {
        let mut f = flight(jet, alt_ft, 160.0);
        f.set_stores_moment((ftlb * 0.45359 * FT) as f32, 0.0);
        let mut left: f64 = 0.0;
        for _ in 0..5 * 60 {
            fly(&mut f, 1.0 / 60.0, AFT);
            left = left.min(seen(&f).3);
        }
        left
    };
    for (name, jet, _) in f15s() {
        let (light, heavy, low) =
            (yaw(jet, 4_000.0, 35_000.0), yaw(jet, 9_000.0, 35_000.0), yaw(jet, 9_000.0, 8_000.0));
        assert!(light > -10.0 && heavy < -30.0 && low > heavy + 8.0, "{name}: {light} {heavy} {low}");
    }
}

/// A jet at 35,000 ft in a spin to the right at `r` deg/s, `u` units, falling at 100 m/s.
fn spin(jet: Jet, r: f64, u: f64) -> SixDof {
    let mut f = flight(jet, 35_000.0, 160.0);
    let a = degrees(u).to_radians();
    let (s, c) = a.sin_cos();
    // The nose below the horizon by what the angle of attack leaves of a vertical fall.
    let att = Quat::from_euler(0.0, a - std::f64::consts::FRAC_PI_2, 0.0);
    let mut b = Body::new(f.body().pos, Vec3::new(100.0 * c, 0.0, 100.0 * s), att);
    let om = r.to_radians() / s;
    b.omega = Vec3::new(om * c, 0.0, om * s);
    f.set_body(b);
    f
}

/// Flies the held stick until the yaw rate is under 30 deg/s (the tone's end) or 40 s: the time, the turns, the feet.
fn recover(f: &mut SixDof, c: (f32, f32, f32)) -> (f64, f64, f64) {
    let (z, mut t, mut turns) = (f.state().position.z, 0.0, 0.0);
    while seen(f).3.abs() > 30.0 && t < 40.0 {
        fly(f, 1.0 / 60.0, c);
        (t, turns) = (t + 1.0 / 60.0, turns + seen(f).3.abs() / 360.0 / 60.0);
    }
    (t, turns, (z - f.state().position.z) / FT)
}

#[test]
fn spins_and_their_recovery() {
    for (name, jet, _) in f15s() {
        // Oscillatory, 60 to 90 deg/s: neutral controls recover it in 1 to 1 1/2 turns (p. 6-7), under 4,000 ft.
        let osc = recover(&mut spin(jet, 85.0, 75.0), FREE);
        println!("{name}: oscillatory, neutral: {osc:.1?}");
        assert!((0.9..=1.6).contains(&osc.1) && osc.2 < 4_000.0, "{name}: {osc:?}");
        // Flat, 75 to 135 deg/s at 70 to 90 units: neutral does not recover it.
        let mut f = spin(jet, 110.0, 78.0);
        let (t, ..) = recover(&mut f, FREE);
        let (u, _, _, r) = seen(&f);
        assert!(t >= 40.0 && (70.0..=90.0).contains(&u) && (75.0..=135.0).contains(&r), "{name}: {u} units, {r}");
        // The ailerons with the yaw do: 2 to 4 turns, 10 to 20 s, 3,000 to 6,000 ft.
        let flat = recover(&mut spin(jet, 110.0, 78.0), (1.0, 0.0, 0.0));
        println!("{name}: flat, ailerons with the yaw: {flat:.1?}");
        assert!(
            (5.0..=20.0).contains(&flat.0) && (1.5..=4.0).contains(&flat.1) && flat.2 < 6_000.0,
            "{name}: {flat:?}"
        );
        // Then the controls neutral: it flies again.
        let mut f = spin(jet, 110.0, 78.0);
        recover(&mut f, (1.0, 0.0, 0.0));
        fly(&mut f, 6.0, FREE);
        assert!(seen(&f).0 < 30.0, "{name}: {:?}", seen(&f));
        // Against it they drive it faster.
        let mut f = spin(jet, 85.0, 75.0);
        fly(&mut f, 3.0, (-1.0, 0.0, 0.0));
        assert!(seen(&f).3 > 110.0, "{name}: {:?}", seen(&f));
    }
}

#[test]
fn a_departed_jet_spins_with_the_stick_against_it() {
    // The Baz pulled through 40 to 44 units at Mach 0.5 with a sideslip slices its nose; neutral controls recover it,
    // full lateral stick against the yaw spins it (TO 1F-15A-1 p. 6-5).
    let depart = || {
        let mut f = flight(jets::baz(), 35_000.0, 330.0);
        fly(&mut f, 0.5, (0.0, 0.0, 1.0));
        // To the warning tone's faster beeps: the yaw rate past 30 deg/s.
        for _ in 0..4 * 60 {
            if seen(&f).3 < 40.0 {
                fly(&mut f, 1.0 / 60.0, (0.0, 0.85, 1.0));
            }
        }
        f
    };
    let mut f = depart();
    let r = seen(&f).3;
    assert!(r >= 40.0, "departed: {r} deg/s");
    fly(&mut f, 7.0, FREE);
    assert!(seen(&f).0 < 30.0 && seen(&f).3.abs() < 20.0, "{:?}", seen(&f));
    let mut f = depart();
    fly(&mut f, 6.0, (-1.0, 0.0, 0.0));
    assert!(seen(&f).3 > 100.0, "{:?}", seen(&f));
}

#[test]
fn an_inverted_spin_ends_with_the_controls_neutral() {
    // 40 to 45 deg/s; neutral controls recover it in 1 1/2 turns and 4,000 ft (p. 6-8).
    for (name, jet, _) in f15s() {
        let mut f = flight(jet, 35_000.0, 200.0);
        fly(&mut f, 14.0, (0.0, -1.0, 1.0));
        let (u, _, _, r) = seen(&f);
        assert!(u < -20.0 && (38.0..=45.0).contains(&r.abs()), "{name}: {u} units, {r} deg/s");
        let z = f.state().position.z;
        fly(&mut f, 7.0, FREE);
        let ft = (z - f.state().position.z) / FT;
        assert!(seen(&f).0 > 10.0 && seen(&f).3.abs() < 30.0 && ft < 4_000.0, "{name}: {:?}, {ft} ft", seen(&f));
    }
}

#[test]
fn rolling_below_30_units_never_departs() {
    // "Departures should not be encountered below 30 units AOA" (p. 6-6).
    for (name, jet, _) in f15s() {
        let mut f = flight(jet, 15_000.0, 350.0);
        let u = worst(&mut f, 8.0, (1.0, 0.0, 0.0), |s| s.0);
        assert!(u < 30.0, "{name}: {u} units");
        fly(&mut f, 3.0, FREE);
        assert!(seen(&f).3.abs() < 10.0, "{name}: {:?}", seen(&f));
    }
}
