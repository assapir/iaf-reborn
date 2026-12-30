//! A route's climb on Modern IAF's 6-DoF (docs/ai.md): each of the player's jets, light and heavy, an AI lead at
//! military power (formation) or not, from 5,000 m to a waypoint at 10,500 m. Skips without `assets/converted/own`.

use std::path::PathBuf;

use iaf_flight::autopilot::{Autopilot, Config, Host, Waypoint};
use iaf_flight::fm::Fm;
use iaf_flight::{DataSet, Start, Vec3};

const DT: f64 = 1.0 / 60.0;

#[test]
fn a_heavy_jet_climbs_without_running_out_of_speed() {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    if !dir.join("iaf.ibx").is_file() {
        return println!("skipped: no assets/converted/own (iaf-sim fm)");
    }
    let mut slow = Vec::new();
    for ty in ["F-16I", "F-16", "F-35I", "F-15I", "F-15C"] {
        for (load, stores, fuel, di) in [("light", 500.0, 0.5, 10.0), ("heavy", 4000.0, 1.0, 100.0)] {
            for formation in [false, true] {
                let (prm, env) = iaf_flight::load_with(&dir, ty, DataSet::Original).unwrap();
                let st = Start {
                    position: Vec3::new(0.0, 0.0, 5000.0),
                    pitch: 0.0,
                    roll: 0.0,
                    heading: 0.0,
                    velocity: Vec3::NORTH * 230.0,
                    airborne: true,
                    engine_on: true,
                };
                let mut fm = Fm::start(ty, prm, env, st);
                fm.set_ground_height(0.0);
                fm.set_fuel_aboard(fm.fuel_capacity_kg() * fuel);
                fm.set_stores(stores, di * 0.5e-4, di * 0.5e-4);
                let mut ap = Autopilot::new(Config::load(&dir));
                ap.route = vec![Waypoint { x: 0.0, y: 400_000.0, z: 10_500.0, t: 400_000.0 / 250.0, action: 0 }];
                ap.formation = formation;
                ap.set_mode(&mut fm, 7);
                let (mut t, mut up, mut min, mut top) = (0.0, None, f32::MAX, 0.0f64);
                while t < 900.0 {
                    ap.step(&mut fm, &|_, _| 0.0);
                    fm.step(DT);
                    t += DT;
                    let s = fm.state();
                    let v = s.velocity;
                    min = min.min((v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).sqrt());
                    top = top.max(s.position[2]);
                    if up.is_none() && s.position[2] >= 10_250.0 {
                        up = Some(t);
                    }
                }
                let fuel_left = fm.state().fuel_kg;
                println!(
                    "{ty} {load} formation {formation}: at 10,250 m after {up:.0?} s, slowest {min:.0} m/s, top {top:.0} m, {fuel_left:.0} kg left"
                );
                if up.is_none() || min < 150.0 {
                    slow.push(format!("{ty} {load} {formation}: {up:?} {min:.0}"));
                }
            }
        }
    }
    assert!(slow.is_empty(), "{slow:?}");
}

/// An AI jet ahead of its time on a waypoint loses it at its economical cruise, no slower (the Adir heavy at
/// 10,500 m: about 230 m/s).
#[test]
fn a_jet_ahead_of_its_time_keeps_its_economical_speed() {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    if !dir.join("iaf.ibx").is_file() {
        return println!("skipped: no assets/converted/own (iaf-sim fm)");
    }
    for ty in ["F-16I", "F-16", "F-35I", "F-15I", "F-15C"] {
        let (prm, env) = iaf_flight::load_with(&dir, ty, DataSet::Original).unwrap();
        let st = Start {
            position: Vec3::new(0.0, 0.0, 10_500.0),
            pitch: 0.0,
            roll: 0.0,
            heading: 0.0,
            velocity: Vec3::NORTH * 260.0,
            airborne: true,
            engine_on: true,
        };
        let mut fm = Fm::start(ty, prm, env, st);
        fm.set_ground_height(0.0);
        fm.set_fuel_aboard(fm.fuel_capacity_kg() * 0.8);
        fm.set_stores(2000.0, 0.0, 0.0);
        let mut ap = Autopilot::new(Config::load(&dir));
        // 100 km in 1,000 s: 100 m/s.
        ap.route = vec![Waypoint { x: 0.0, y: 100_000.0, z: 10_500.0, t: 1000.0, action: 0 }];
        ap.set_mode(&mut fm, 7);
        let (mut t, mut econ) = (0.0, 0.0);
        while t < 300.0 {
            ap.step(&mut fm, &|_, _| 0.0);
            fm.step(DT);
            t += DT;
            econ = fm.ap_view().econ_speed.unwrap_or(econ);
        }
        let speed = fm.ap_view().vel.length();
        println!("{ty}: economical {econ:.0} m/s, flown {speed:.0} m/s after {t:.0} s");
        assert!(speed > econ as f64 - 10.0, "{ty}: {speed:.0} under its economical {econ:.0} m/s");
        if ty == "F-35I" {
            assert!((210.0..250.0).contains(&econ), "{ty}: {econ:.0} m/s");
        }
    }
}
