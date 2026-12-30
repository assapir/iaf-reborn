//! The enemy sites' missiles from the launcher to the jet (docs/ai.md §15.1): the site decides (`site.rs`), its missile
//! flies the physical model (`missile.rs`) as `shared/ai/combat.gd` launches it, at a jet that flies straight or
//! defends. `cargo test -p iaf-ai --test sam_launch -- --ignored --nocapture` prints the whole table.

use iaf_ai::Skill;
use iaf_ai::damage;
use iaf_ai::site::{Kind, Site, Target};
use iaf_avionics::ecm::{Shot, WINDOW_S, decoy_chance};
use iaf_avionics::missile::{Aim, Chase, ChaseMotion, Kinematics, Launcher, Missile, PERIOD, Tuning};
use iaf_flight::{Vec3, airframe};

const G: f64 = 9.80665;
/// A fighter's strength and blast size (the mission data's).
const STRENGTH: f64 = 300.0;
const SIZE: f64 = 5.0;

/// The motion a site's record gives its missile (air_defence.gd `_site_record`).
fn motion(kind: Kind) -> ChaseMotion {
    ChaseMotion {
        accel: 0.0,
        beta: 0.0,
        spiral: 0.0,
        t_co: 0.5,
        burn: 68.9,
        chase: Chase::Proportional,
        high_angle_turn: false,
        release_time: 0.0,
        release_accel: 0.0,
        real: true,
        off_boresight: false,
        phys: Some(kind.spec().missile.unwrap().phys),
    }
}

#[derive(Clone, Copy, PartialEq, Debug)]
enum Pilot {
    Straight,
    /// Beams the site 1 s after a launch warning, breaks at 6.5 g in the last 6 s, chaff every 0.5 s of them.
    Defends,
}

#[derive(Clone, Copy, Debug)]
struct Case {
    kind: Kind,
    km: f64,
    alt: f64,
    pilot: Pilot,
    seed: u64,
    skill: Skill,
}

#[derive(Debug, Default)]
struct Report {
    /// Each missile: launched at, ended at, its burst's distance from the jet, its end height, its top speed and height.
    shots: Vec<[f64; 6]>,
    locked: Option<f64>,
    killed: Option<f64>,
    /// The jet's distance from the site at the first launch and at the end.
    first_km: f64,
    end_km: f64,
    decoyed: u32,
}

fn rand(s: &mut u64) -> f64 {
    *s = s.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
    (*s >> 33) as f64 / (1u64 << 31) as f64
}

fn fly(c: Case, secs: f64) -> Report {
    let ground = |_: Vec3| Some(0.0);
    let spec = c.kind.spec();
    let m = spec.missile.unwrap();
    let mut site = Site::new(c.kind, Vec3::ZERO, 0.0, &[]);
    site.skill = c.skill;
    let alive = vec![true; spec.parts.len()];
    let mut seed = c.seed;
    let speed = 250.0;
    let slant = (c.km * 1e3).powi(2) - c.alt * c.alt;
    let mut pos = Vec3::new(0.0, slant.max(0.0).sqrt(), c.alt);
    let mut track = std::f64::consts::PI;
    let (mut t, mut warned, mut next) = (0.0, None::<f64>, 0.0);
    let mut flying: Vec<(Missile, usize, bool)> = vec![];
    let mut r = Report::default();
    let mut at = Vec3::ZERO;
    let mut decoy_at = 0.0;
    while t < secs {
        let vel = Vec3::new(track.sin(), track.cos(), 0.0) * speed;
        let jet = Kinematics { pos, vel };
        if t >= next - 1e-9 {
            next += 0.5;
            let from = site.part_pos(spec.parts.iter().position(|p| p.rounds > 0).unwrap(), &ground);
            let own = Launcher { pos: from, vel: Vec3::ZERO, fwd: (pos - from).try_normalize().unwrap(), up: Vec3::UP };
            let z = motion(c.kind).dlz(&own, Some(&jet));
            let target = Target {
                id: "x".into(),
                pos,
                vel,
                nose: vel.try_normalize().unwrap(),
                rcs: airframe::get("f16").unwrap().rcs.unwrap(),
                bays_open: false,
                stores: 4,
                cued: false,
                dlz: (z.max, z.min),
                in_air: flying.iter().filter(|f| !f.2).count() as u32,
                jam: 0.0,
                ab: false,
                aim: None,
            };
            let out = site.tick(t, &alive, &[target], &ground);
            if !out.tracks.is_empty() && r.locked.is_none() {
                r.locked = Some(t);
            }
            for (part, _) in out.launches {
                let p = site.part_pos(part, &ground);
                let nose = nose(c.kind, p, pos);
                let right = nose.cross(Vec3::UP).try_normalize().unwrap_or(Vec3::new(1.0, 0.0, 0.0));
                let up = right.cross(nose);
                let from = p + nose * 4.0 + up;
                let l = Launcher { pos: from, vel: Vec3::ZERO, fwd: nose, up };
                let mut mi =
                    Missile::launch(motion(c.kind), Tuning::default(), t, from, &l, Aim::Unit("x".into()), 1.0);
                mi.set_fuze(m.blast());
                if r.shots.is_empty() {
                    r.first_km = pos.length() / 1e3;
                }
                flying.push((mi, r.shots.len(), false));
                r.shots.push([t, f64::NAN, f64::NAN, f64::NAN, 0.0, 0.0]);
                warned.get_or_insert(t);
            }
        }
        // The jet's answer.
        let near = (flying.iter().filter(|f| !f.2))
            .map(|(mi, _, _)| Shot {
                missile_pos: mi.position(t),
                missile_vel: mi.velocity(t),
                target_pos: pos,
                target_vel: vel,
            })
            .filter_map(|s| Some((s.time_to_go()?, s)))
            .min_by(|a, b| a.0.total_cmp(&b.0));
        if c.pilot == Pilot::Defends && warned.is_some_and(|w| t >= w + 1.0) {
            let b = (at.x - pos.x).atan2(at.y - pos.y);
            let wrap = |a: f64| (a + std::f64::consts::PI).rem_euclid(std::f64::consts::TAU) - std::f64::consts::PI;
            let beam = [b + std::f64::consts::FRAC_PI_2, b - std::f64::consts::FRAC_PI_2];
            let to = if wrap(beam[0] - track).abs() < wrap(beam[1] - track).abs() { beam[0] } else { beam[1] };
            let end = near.is_some_and(|n| n.0 < WINDOW_S);
            // The last seconds: across the missile's path at the limit, else held on the beam.
            let rate = (if end { 6.5f64 } else { 4.0 }).powi(2);
            let max = G * (rate - 1.0).sqrt() / speed * PERIOD;
            track += if end { max } else { wrap(to - track).clamp(-max, max) };
        }
        if c.pilot == Pilot::Defends && t >= decoy_at {
            decoy_at = t + 0.5;
            for f in flying.iter_mut().filter(|f| !f.2) {
                let s = Shot {
                    missile_pos: f.0.position(t),
                    missile_vel: f.0.velocity(t),
                    target_pos: pos,
                    target_vel: vel,
                };
                if s.time_to_go().is_some_and(|g| g <= WINDOW_S)
                    && rand(&mut seed) < decoy_chance(false, false, m.reject, &s, false, 6.5)
                {
                    f.2 = true; // it chases the chaff
                    f.0.guidance_off = true;
                    r.decoyed += 1;
                }
            }
        }
        flying.retain_mut(|(mi, i, off)| {
            if t + 1e-9 < mi.next_update() {
                return true;
            }
            let ended = mi.update(t, jet, t, &ground);
            let s = &mut r.shots[*i];
            s[4] = s[4].max(mi.velocity(t).length());
            s[5] = s[5].max(mi.position(t).z);
            if ended {
                let q = mi.last_pos();
                (s[1], s[2], s[3]) = (t, q.distance(pos), q.z);
                let f = |v: Vec3| [v.x as f32, v.y as f32, v.z as f32];
                let hurt = damage::blast(f(pos), SIZE, f(q), m.power, m.blast());
                if !*off && !mi.dud() && hurt >= STRENGTH {
                    r.killed.get_or_insert(t);
                }
            }
            !ended
        });
        at = Vec3::ZERO;
        r.end_km = pos.length() / 1e3;
        if r.killed.is_some() {
            break;
        }
        pos += vel * PERIOD;
        t += PERIOD;
    }
    r
}

/// The launch attitude (combat.gd `_release`): straight up.
fn nose(_kind: Kind, _from: Vec3, _to: Vec3) -> Vec3 {
    Vec3::UP
}

#[test]
#[ignore = "prints the table"]
fn table() {
    let grid: &[(Kind, &[f64], &[f64])] = &[
        (Kind::S300, &[5.0, 10.0, 20.0, 40.0, 60.0, 90.0, 120.0, 180.0], &[100.0, 3000.0, 7600.0, 12000.0]),
        (Kind::Tor, &[2.0, 4.0, 8.0, 12.0], &[60.0, 1000.0, 5000.0]),
    ];
    for &(kind, kms, alts) in grid {
        for &km in kms {
            for &alt in alts.iter().filter(|a| **a < km * 1e3) {
                for pilot in [Pilot::Straight, Pilot::Defends] {
                    let n = if pilot == Pilot::Straight { 1 } else { 20 };
                    let runs: Vec<Report> = (0..n)
                        .map(|seed| fly(Case { kind, km, alt, pilot, seed: seed * 7919 + 1, skill: Skill::LOW }, 400.0))
                        .collect();
                    let r = &runs[0];
                    let kills = runs.iter().filter(|r| r.killed.is_some()).count();
                    let s = r.shots.first().copied().unwrap_or([f64::NAN; 6]);
                    println!(
                        "{kind:?} {km:>4} km {alt:>5} m {pilot:?}: kills {kills}/{n}, shots {} in {:.0} s, lock {:?}, \
                         first at {:.1} s {:.0} km: lived {:.1} s, burst {:.0} m off at z {:.0}, top {:.0} m/s {:.0} m",
                        r.shots.len(),
                        r.shots.last().map_or(0.0, |l| l[0] - s[0]),
                        r.locked,
                        s[0],
                        r.first_km,
                        s[1] - s[0],
                        s[2],
                        s[3],
                        s[4],
                        s[5]
                    );
                }
            }
        }
    }
}

fn straight(kind: Kind, km: f64, alt: f64) -> Report {
    fly(Case { kind, km, alt, pilot: Pilot::Straight, seed: 1, skill: Skill::LOW }, 400.0)
}

/// Launched straight up, the missile turns over within a few hundred metres and reaches a jet at any height and range
/// of its envelope, the first salvo doing it.
#[test]
fn a_vertical_launch_reaches_the_jet() {
    for (kind, km, alt, up) in [
        (Kind::S300, 60.0, 7600.0, 0.0),
        (Kind::S300, 180.0, 7600.0, 0.0),
        (Kind::S300, 180.0, 3000.0, 0.0),
        (Kind::S300, 10.0, 100.0, 400.0),
        (Kind::Tor, 12.0, 60.0, 700.0),
        (Kind::Tor, 4.0, 60.0, 600.0),
    ] {
        let r = straight(kind, km, alt);
        assert!(r.killed.is_some(), "{kind:?} {km} km, {alt} m up: {r:?}");
        assert!(r.shots.len() <= 2, "{kind:?} {km} km: one salvo: {r:?}");
        assert!(up == 0.0 || r.shots[0][5] < up, "{kind:?} {km} km: turns over below {up} m: {r:?}");
    }
}

/// The 48N6E2 peaks at its published 1,900 m/s (docs/real-weapons.md §2.7) on its longest, highest shot, and below it
/// on every other.
#[test]
fn the_s300s_missile_peaks_at_its_published_speed() {
    let top = |km: f64, alt: f64| straight(Kind::S300, km, alt).shots.iter().map(|s| s[4]).fold(0.0, f64::max);
    let most = top(200.0, 12_000.0);
    assert!((most / 1900.0 - 1.0).abs() < 0.02, "{most:.0} m/s");
    for (km, alt) in [(20.0, 7600.0), (60.0, 7600.0), (120.0, 12_000.0), (180.0, 3000.0), (180.0, 7600.0)] {
        assert!(top(km, alt) <= most, "{km} km, {alt} m up: {:.0} m/s", top(km, alt));
    }
}

/// Missiles lost on the way do not empty the battery: the crew looks when the salvo was due, not when it is gone.
#[test]
fn a_battery_that_loses_its_missiles_keeps_its_rounds() {
    let ground = |_: Vec3| Some(0.0);
    let mut site = Site::new(Kind::S300, Vec3::ZERO, 0.0, &[]);
    let alive = [true; 6];
    let mut ends: Vec<f64> = vec![];
    let mut fired = vec![];
    for k in 0..400 {
        let t = f64::from(k) * 0.5;
        let vel = Vec3::new(0.0, -250.0, 0.0);
        let target = Target {
            id: "x".into(),
            pos: Vec3::new(0.0, 170e3, 7600.0) + vel * t,
            vel,
            nose: Vec3::new(0.0, -1.0, 0.0),
            rcs: airframe::get("f16").unwrap().rcs.unwrap(),
            bays_open: false,
            stores: 4,
            cued: false,
            dlz: (200e3, 3e3),
            in_air: ends.iter().filter(|e| **e > t).count() as u32,
            jam: 0.0,
            ab: false,
            aim: None,
        };
        for _ in site.tick(t, &alive, &[target], &ground).launches {
            fired.push(t);
            ends.push(t + 1.0); // gone a second after its launch
        }
    }
    let first = fired[0];
    let within = |s: f64| fired.iter().filter(|t| **t <= first + s).count();
    assert_eq!(within(60.0), 2, "one salvo in the first minute: {fired:?}");
    assert!(within(200.0) >= 4, "and the next once it was due: {fired:?}");
}
