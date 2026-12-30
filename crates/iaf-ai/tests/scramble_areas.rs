//! Scramble's places (docs/ai.md §23, `free_combat::AREAS`) against the map: every enemy ground unit outside Israel's
//! borders, off the sea and the lakes, clear of towns; the convoy on a road of its own. The borders are the cockpit map's
//! (OpenStreetMap, modern-iaf/data/planes/_shared/cockpit/tsd_map.json, in the repo); the towns, buildings and roads the
//! built theatre's (skipped with a message without it).

use std::path::PathBuf;

use iaf_ai::free_combat::{AREAS, Area, Setup, Spawn, area, late_start, plan};
use iaf_avionics::frame::utm36n;
use iaf_avionics::{roads, scenery};
use iaf_flight::Vec3;

type Rings = Vec<Vec<[f64; 2]>>;

const KM: f64 = 1000.0;
/// The theatre's west and north edge (iaf-tools sim_terrain::BOX), where its nodes count from.
const X0: f64 = 507_904.0;
const Y1: f64 = 3_766_272.0;
const EVERY: Setup = Setup { cap_pairs: 2, late_pairs: 2, sam_net: true, shorad: true, drones: true, convoy: true };
/// The theatre's bases (iaf.ibx's lineup points: Ramon, Ramat David, Tel Nof, Hatzerim, Nevatim).
const BASES: [Vec3; 5] = [
    Vec3::new(660_563.2, 3_406_637.2, 632.8),
    Vec3::new(705_360.1, 3_616_494.4, 54.4),
    Vec3::new(673_421.9, 3_522_970.7, 60.0),
    Vec3::new(659_816.8, 3_455_823.8, 222.8),
    Vec3::new(693_191.3, 3_454_814.7, 401.2),
];

fn repo(rel: &str) -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..").join(rel)
}

fn flat(a: Vec3, b: Vec3) -> f64 {
    (a.x - b.x).hypot(a.y - b.y)
}

/// The cockpit map's layers `names`, their rings near the theatre in world metres.
fn rings(names: &[&str]) -> Rings {
    let text = std::fs::read_to_string(repo("modern-iaf/data/planes/_shared/cockpit/tsd_map.json")).unwrap();
    let map: serde_json::Value = serde_json::from_str(&text).unwrap();
    let mut out = vec![];
    for l in map["layers"].as_array().unwrap().iter().filter(|l| names.contains(&l["name"].as_str().unwrap())) {
        for r in l["rings"].as_array().unwrap() {
            let geo: Vec<[f64; 2]> =
                r.as_array().unwrap().iter().map(|p| [p[0].as_f64().unwrap(), p[1].as_f64().unwrap()]).collect();
            let near = |k: usize, lo: f64, hi: f64| geo.iter().any(|p| p[k] > lo) && geo.iter().any(|p| p[k] < hi);
            if near(0, 32.0, 38.0) && near(1, 28.0, 35.0) {
                // (The mainland's ring runs far beyond the zone: its far points only have to stay far.)
                out.push(geo.iter().map(|p| utm36n(p[0].clamp(20.0, 46.0), p[1].clamp(10.0, 45.0))).collect());
            }
        }
    }
    assert!(!out.is_empty(), "{names:?}");
    out
}

/// `p` inside an odd number of `rings`.
fn inside(rings: &Rings, p: Vec3) -> bool {
    let mut odd = false;
    for r in rings {
        for (a, b) in r.iter().zip(r.iter().cycle().skip(1)) {
            if (a[1] > p.y) != (b[1] > p.y) && p.x < a[0] + (b[0] - a[0]) * (p.y - a[1]) / (b[1] - a[1]) {
                odd = !odd;
            }
        }
    }
    odd
}

/// The distance from `p` to the nearest border of `rings`.
fn to_border(rings: &Rings, p: Vec3) -> f64 {
    let mut best = f64::MAX;
    for r in rings {
        for (a, b) in r.iter().zip(r.iter().cycle().skip(1)) {
            let (dx, dy) = (b[0] - a[0], b[1] - a[1]);
            let t = (((p.x - a[0]) * dx + (p.y - a[1]) * dy) / (dx * dx + dy * dy).max(1e-9)).clamp(0.0, 1.0);
            best = best.min((a[0] + dx * t - p.x).hypot(a[1] + dy * t - p.y));
        }
    }
    best
}

/// The places each base's Scramble can draw.
fn drawn(home: Vec3) -> Vec<&'static Area> {
    AREAS.iter().filter(|a| (0..200).any(|s| area(s, home) == *a)).collect()
}

/// Every site, radar and command post a fight at `a` from `home` can have (the short-range sites both with the convoy and
/// without).
fn ground_units(home: Vec3, a: &Area) -> Vec<Vec3> {
    let alone = Setup { convoy: false, ..EVERY };
    [EVERY, alone]
        .iter()
        .flat_map(|s| plan(s, home, a))
        .flat_map(|s| match s {
            Spawn::Site { pos, .. } => vec![pos],
            Spawn::Net { radar, post, .. } => vec![radar, post],
            _ => vec![],
        })
        .collect()
}

#[test]
fn the_enemy_stands_outside_israel_on_dry_land() {
    let ours = rings(&["israel", "area_c", "pa"]);
    let israel = rings(&["israel"]);
    let (land, lakes) = (rings(&["land"]), rings(&["lakes"]));
    // The polygons themselves: the five bases are in Israel, the sea is no land.
    assert!(BASES.iter().all(|b| inside(&israel, *b) && inside(&land, *b)));
    assert!(!inside(&land, Vec3::new(556_000.0, 3_732_000.0, 0.0)));
    let mut nearest = f64::MAX;
    for home in BASES {
        for a in drawn(home) {
            let mut at = ground_units(home, a);
            at.extend(a.convoy);
            at.push(a.at);
            for p in at {
                for r in &ours {
                    assert!(!inside(&vec![r.clone()], p), "{} from {home:?}: {p:?} in Israel", a.name);
                }
                let d = to_border(&ours, p);
                nearest = nearest.min(d);
                assert!(d > 15.0 * KM, "{} from {home:?}: {p:?} {:.0} km from the border", a.name, d / KM);
                assert!(inside(&land, p) && !inside(&lakes, p), "{} from {home:?}: {p:?} in water", a.name);
            }
            // The late pairs and the drones come in from outside Israel too.
            for s in plan(&EVERY, home, a) {
                let from = match s {
                    Spawn::Late { n, station } => late_start(n, a, station, a.at).0[0],
                    Spawn::Drones { route, .. } => route[0],
                    _ => continue,
                };
                assert!(!inside(&israel, from), "{} from {home:?}: from {from:?}", a.name);
            }
        }
    }
    println!("the nearest unit {:.0} km from the border", nearest / KM);
}

#[test]
fn no_town_under_the_sites_and_the_convoy_on_its_road() {
    let theatre = repo("assets/converted/terrain/israel");
    let Ok(text) = std::fs::read_to_string(theatre.join("places.json")) else {
        println!("skipped: no built theatre (iaf-sim terrain, scenery)");
        return;
    };
    let places: Vec<serde_json::Value> = serde_json::from_str(&text).unwrap();
    let towns: Vec<(Vec3, bool, &str)> = places
        .iter()
        .map(|p| {
            let at = Vec3::new(p["x"].as_f64().unwrap(), p["y"].as_f64().unwrap(), 0.0);
            (at, p["kind"] == "village", p["en"].as_str().unwrap_or(""))
        })
        .collect();
    for home in BASES {
        for a in drawn(home) {
            for p in ground_units(home, a) {
                for (t, village, name) in &towns {
                    let least = if *village { 1.0 } else { 5.0 };
                    assert!(
                        flat(*t, p) > least * KM,
                        "{} from {home:?}: {p:?} {:.1} km from {name}",
                        a.name,
                        flat(*t, p) / KM
                    );
                }
                // The buildings within 400 m (a node of level 1 is 2,048 m).
                let node = |v: f64| (v / 2048.0).floor() as i64;
                let mut n = 0;
                for i in node(p.x - 400.0 - X0)..=node(p.x + 400.0 - X0) {
                    for j in node(Y1 - p.y - 400.0)..=node(Y1 - p.y + 400.0) {
                        let cell = theatre.join(format!("scenery/L1/s_{i}_{j}.bin"));
                        for b in scenery::Cell::read_buildings(&cell).unwrap_or_default() {
                            let c = b.centroid();
                            n += usize::from(flat(Vec3::new(c[0] as f64, c[1] as f64, 0.0), p) < 400.0);
                        }
                    }
                }
                assert!(n <= 15, "{} from {home:?}: {n} buildings at {p:?}", a.name);
            }
        }
    }
    for a in &AREAS {
        let [from, to] = a.convoy;
        // The road blocks (level-3 nodes, 8,192 m) round the drive.
        let node = |v: f64| (v / 8192.0).floor() as i64;
        let mut parts = vec![];
        for i in node(from.x.min(to.x) - 3e3 - X0)..=node(from.x.max(to.x) + 3e3 - X0) {
            for j in node(Y1 - from.y.max(to.y) - 3e3)..=node(Y1 - from.y.min(to.y) + 3e3) {
                parts.extend(roads::Roads::load(&theatre.join(format!("roads/L3/r_{i}_{j}.bin"))));
            }
        }
        let r = roads::Roads::merge(&parts.iter().collect::<Vec<_>>());
        for p in a.convoy {
            let n = r.nearest([p.x, p.y], roads::CLASS_TERTIARY).unwrap();
            assert!(n.dist < 5.0, "{}: {:.0} m off the road", a.name, n.dist);
        }
        let way = r.route([from.x, from.y], [to.x, to.y], roads::CLASS_TERTIARY).expect(a.name);
        let l: f64 = way.windows(2).map(|w| (w[1][0] - w[0][0]).hypot(w[1][1] - w[0][1])).sum();
        println!("{}: the convoy drives {:.1} km", a.name, l / KM);
        assert!((5.0 * KM..10.0 * KM).contains(&l), "{}: {l:.0} m of road", a.name);
        let off = |t: Vec3| way.iter().map(|w| flat(t, Vec3::new(w[0], w[1], 0.0))).fold(f64::MAX, f64::min);
        assert!(towns.iter().all(|t| off(t.0) > if t.1 { 500.0 } else { 1.5 * KM }), "{}: a town on the way", a.name);
    }
}
