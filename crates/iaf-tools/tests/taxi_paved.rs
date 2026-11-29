//! The AI's taxi on the 6-DoF keeps to the pavement (modern-iaf/docs/training.md §16.8, docs/ai.md §8.7; the Sufa,
//! the Barak and the Adir): from each parking spot of Ramat David, Nevatim and Ramon to the lineup, and from a landing
//! back to the spot, every frame on the ground within the training missions' margin of the base's pavement
//! (`sim_bases::Base::paved`, the check a lesson fails on), with no crash or tail strike. Skips with a message when
//! `assets/converted/own` is not built.

use std::path::{Path, PathBuf};

use iaf_flight::airbase::Airbase;
use iaf_flight::autopilot::{self, Autopilot, Config, MODE_GO_HOME, MODE_TAKE_OFF, Waypoint};
use iaf_flight::fm::Fm;
use iaf_flight::{DataSet, Start, Vec3};
use iaf_tools::sim_bases::{self, PAVEMENT_MARGIN_M};

const DT: f64 = 1.0 / 60.0;
/// The hangars' occupancy is one for the process (`autopilot::reset_hangars`): the jets take turns.
static HANGARS: std::sync::Mutex<()> = std::sync::Mutex::new(());
/// The bases' sections in iaf.ibx and their ICAO codes in modern-iaf/data/airbases.
const BASES: [(&str, &str); 3] = [("David", "LLRD"), ("Nevatim", "LLNV"), ("Ramon", "LLRM")];

fn own() -> Option<PathBuf> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../assets/converted/own");
    (dir.join("resource/md/bd.ibx").is_file() && dir.join("iaf.ibx").is_file()).then_some(dir)
}

/// The worst distance off the pavement on the ground, m, and where (`what`), over a run of jet `fm` / `ap`.
struct Run<'a> {
    base: &'a sim_bases::Base,
    worst: f64,
    at: String,
    /// The highest pitch on the wheels, deg (a tail strike past 15°), and a crash.
    pitch: f32,
    crashed: bool,
}

impl Run<'_> {
    fn check(&mut self, fm: &Fm, ap: &Autopilot, t: f64) {
        let st = fm.state();
        self.crashed |= st.crashed.is_some();
        if !st.on_ground {
            return;
        }
        self.pitch = self.pitch.max(st.pitch.to_degrees());
        let d = self.base.paved_dist([st.position.x, st.position.y]);
        if d > self.worst {
            self.worst = d;
            self.at =
                format!("t {t:.0} s {} ({:.0}, {:.0}) {:.1} m/s", ap.stage(), st.position.x, st.position.y, st.speed);
        }
    }
}

fn jet(dir: &Path, ty: &str, at: Vec3, hdg_deg: f64, airborne: bool, speed: f64, bases: &[Airbase]) -> (Fm, Autopilot) {
    let (p, e) = iaf_flight::load_with(dir, ty, DataSet::Original).unwrap();
    let h = hdg_deg.to_radians();
    let st = Start {
        position: at,
        pitch: 0.0,
        roll: 0.0,
        heading: h as f32,
        velocity: Vec3::new(h.sin() * speed, h.cos() * speed, 0.0),
        airborne,
        engine_on: true,
    };
    let fm = Fm::start(ty, p, e, st);
    assert!(matches!(fm, Fm::SixDof(_)), "{ty} flies the 6-DoF");
    let mut ap = Autopilot::new(Config::load(dir));
    ap.bases = bases.to_vec();
    (fm, ap)
}

fn step(fm: &mut Fm, ap: &mut Autopilot, z: f32) {
    fm.set_ground_height(z);
    ap.step(fm, &|_, _| z);
    fm.step(DT);
}

fn taxi_on_pavement(ty: &str) {
    let Some(dir) = own() else { return println!("skipped: no assets/converted/own (iaf-sim fm, airbases)") };
    let _turn = HANGARS.lock().unwrap_or_else(|e| e.into_inner());
    let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../modern-iaf/data/airbases");
    let all = sim_bases::load(&data).unwrap();
    let bases = Airbase::load_all(&std::fs::read(dir.join("iaf.ibx")).unwrap());
    let mut bad = vec![];
    for (section, icao) in BASES {
        let base = all.iter().find(|b| b.icao == icao).unwrap();
        let bi = bases.iter().position(|b| b.name == section).unwrap();
        let rb = &bases[bi];
        let z = rb.lineup[2];
        let (s, c) = (rb.runway_deg as f64).to_radians().sin_cos();
        let l = Vec3::new(rb.lineup[0] as f64, rb.lineup[1] as f64, z as f64);
        for h in 0..rb.hangars.len() {
            autopilot::reset_hangars();
            let p = rb.hangars[h];
            // Out: from the spot to the lineup (TakeoffCL's taxi, stage 0).
            let (mut fm, mut ap) = jet(
                &dir,
                ty,
                Vec3::new(p.x as f64, p.y as f64, z as f64),
                p.hdg.to_degrees() as f64,
                false,
                0.0,
                &bases,
            );
            ap.home_hangar = Some((bi, h));
            ap.route =
                vec![Waypoint { x: l[0] + 15_000.0 * s, y: l[1] + 15_000.0 * c, z: l[2] + 1500.0, t: 0.0, action: 2 }];
            ap.release_takeoff(0.0);
            ap.set_mode(&mut fm, MODE_TAKE_OFF);
            let mut run = Run { base, worst: f64::MIN, at: String::new(), pitch: f32::MIN, crashed: false };
            let mut t = 0.0;
            while t < 900.0 && ap.stage().starts_with("take-off stage 0") || t < 5.0 {
                step(&mut fm, &mut ap, z);
                run.check(&fm, &ap, t);
                t += DT;
            }
            println!("{section} spot {h} out: {:.1} m off at worst ({}), lined up after {t:.0} s", run.worst, run.at);
            if run.worst > PAVEMENT_MARGIN_M || t >= 900.0 || run.crashed || run.pitch > 15.0 {
                bad.push(format!(
                    "{section} spot {h} out: {:.1} m off ({}), pitch {:.0}°",
                    run.worst, run.at, run.pitch
                ));
            }
            // In: 15 km out on the runway's line at 1,500 m (the ground runs' landing waypoint), home to the spot
            // (GoHomeCL's circuit, landing, roll and taxi, ParkInHangar).
            autopilot::reset_hangars();
            let f = Vec3::new(l[0] - 15_000.0 * s, l[1] - 15_000.0 * c, l[2] + 1500.0);
            let (mut fm, mut ap) = jet(&dir, ty, f, rb.runway_deg as f64, true, 150.0, &bases);
            ap.home_hangar = Some((bi, h));
            ap.route = vec![Waypoint { x: f[0], y: f[1], z: f[2], t: 0.0, action: 7 }];
            ap.set_mode(&mut fm, MODE_GO_HOME);
            let mut run = Run { base, worst: f64::MIN, at: String::new(), pitch: f32::MIN, crashed: false };
            let mut t = 0.0;
            while t < 1500.0 && !(ap.landed && !fm.engine_on()) {
                step(&mut fm, &mut ap, z);
                run.check(&fm, &ap, t);
                t += DT;
            }
            let off = fm.state().position.distance(Vec3::new(p.x as f64, p.y as f64, z as f64));
            println!(
                "{section} spot {h} in: {:.1} m off at worst ({}), parked {} {off:.0} m from it",
                run.worst, run.at, ap.landed
            );
            if run.worst > PAVEMENT_MARGIN_M || !ap.landed || off > 3.0 || run.crashed {
                bad.push(format!("{section} spot {h} in: {:.1} m off ({}), parked {}", run.worst, run.at, ap.landed));
            }
        }
    }
    assert!(bad.is_empty(), "{ty} off the pavement:\n{}", bad.join("\n"));
}

#[test]
fn sufa_taxis_on_the_pavement() {
    taxi_on_pavement("F-16I");
}

/// The Barak (the player's, on the 6-DoF: a test pilot flies it in the formation lessons).
#[test]
fn barak_taxis_on_the_pavement() {
    taxi_on_pavement("F-16");
}

#[test]
fn adir_taxis_on_the_pavement() {
    taxi_on_pavement("F-35I");
}
