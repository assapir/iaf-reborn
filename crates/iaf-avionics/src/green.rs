//! Modern IAF's winter green (modern-iaf/docs/terrain.md §19.6): the rain-fed ground's green by month and by the
//! year's rainfall, from `modern-iaf/data/green.json`. The terrain shader only draws it over the imagery's dry ground.

use crate::frame::utm36n;
use serde_json::Value;
use std::sync::OnceLock;

const DATA: &str = include_str!("../../../modern-iaf/data/green.json");

/// A map's table: its share of the full green by month, the rainfall (mm a year) where the green starts and where it
/// is full, and its rain gauges (UTM 36N east, north; mm a year).
struct Map {
    months: [f64; 12],
    dry_mm: f64,
    full_mm: f64,
    gauges: Vec<[f64; 3]>,
}

fn maps() -> &'static Vec<(String, Map)> {
    static M: OnceLock<Vec<(String, Map)>> = OnceLock::new();
    M.get_or_init(|| {
        let v: Value = serde_json::from_str(DATA).expect("modern-iaf/data/green.json");
        let obj = v.as_object().expect("modern-iaf/data/green.json: an object");
        obj.iter()
            .filter(|(k, _)| !k.starts_with('_'))
            .map(|(k, m)| {
                let f =
                    |v: &Value| v.as_f64().expect("modern-iaf/data/green.json: months, dry_mm and full_mm are numbers");
                let mut months = [0.0; 12];
                for (i, x) in m["months"].as_array().into_iter().flatten().take(12).enumerate() {
                    months[i] = f(x);
                }
                let gauges = m["gauges"]
                    .as_array()
                    .into_iter()
                    .flatten()
                    .map(|g| {
                        let num = |i: usize| g[i].as_f64().expect("modern-iaf/data/green.json: a gauge's number");
                        let [e, n] = utm36n(num(1), num(2));
                        [e, n, num(3)]
                    })
                    .collect();
                (k.clone(), Map { months, dry_mm: f(&m["dry_mm"]), full_mm: f(&m["full_mm"]), gauges })
            })
            .collect()
    })
}

fn map(name: &str) -> Option<&'static Map> {
    maps().iter().find(|(k, _)| k == name).map(|(_, m)| m)
}

/// The share (0–1) of the full winter green on map `map` (its terrain folder's name) in `month` (1 to 12) of a flight
/// with a date (`year` > 0); 0 without a date or on a map without a table (the 1998 game's, the Epic Fury map).
pub fn month(map_name: &str, year: i64, month: i64) -> f64 {
    match map(map_name) {
        Some(m) if year > 0 && (1..=12).contains(&month) => m.months[(month - 1) as usize],
        _ => 0.0,
    }
}

/// The year's rainfall (mm) at UTM 36N `east` / `north` (m): the gauges' values weighted by the inverse cube of the
/// distance, so the dry east and the Sinai keep their own gauges' values (0 on a map without a table).
pub fn rain(map_name: &str, east: f64, north: f64) -> f64 {
    let Some(m) = map(map_name) else { return 0.0 };
    let (mut sw, mut s) = (0.0, 0.0);
    for g in &m.gauges {
        let d2 = (g[0] - east).powi(2) + (g[1] - north).powi(2);
        if d2 < 1.0 {
            return g[2];
        }
        let w = d2.powf(-1.5);
        sw += w;
        s += g[2] * w;
    }
    if sw > 0.0 { s / sw } else { 0.0 }
}

/// How green (0–1) the ground at `east` / `north` gets at the winter's peak: none below the map's `dry_mm`, full from
/// its `full_mm`, smooth between.
pub fn weight(map_name: &str, east: f64, north: f64) -> f64 {
    let Some(m) = map(map_name) else { return 0.0 };
    let t = ((rain(map_name, east, north) - m.dry_mm) / (m.full_mm - m.dry_mm).max(1.0)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// `weight` over a box of `w` × `h` cells of `cell` m whose north-west corner is at `west` / `north`, row by row from
/// the north, each cell's centre as a byte (0–255): the terrain shader's `terrain_green_tex`.
pub fn grid(map_name: &str, west: f64, north: f64, cell: f64, w: usize, h: usize) -> Vec<u8> {
    let mut out = Vec::with_capacity(w * h);
    for j in 0..h {
        for i in 0..w {
            let e = west + (i as f64 + 0.5) * cell;
            let n = north - (j as f64 + 0.5) * cell;
            out.push((weight(map_name, e, n) * 255.0).round() as u8);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rain_fed_north_and_desert_south() {
        // A flight with a date only; summer none; another map none.
        assert!(month("israel", 2027, 2) > 0.9);
        assert_eq!(month("israel", 2027, 8), 0.0);
        assert_eq!(month("israel", 0, 2), 0.0);
        assert_eq!(month("iran", 2027, 2), 0.0);
        assert_eq!(weight("original", 700_000.0, 3_600_000.0), 0.0);
        // At a gauge its own value; the Galilee full, the Negev and the Jordanian desert none.
        let [e, n] = utm36n(35.2163, 31.7683);
        assert!((rain("israel", e, n) - gauge("Jerusalem")).abs() < 1e-6);
        let at = |lon, lat| {
            let [e, n] = utm36n(lon, lat);
            weight("israel", e, n)
        };
        assert!(at(35.49, 32.97) > 0.95, "Safed");
        assert!(at(35.75, 33.0) > 0.95, "the Golan");
        assert_eq!(at(34.8, 30.6), 0.0, "Mitzpe Ramon");
        assert_eq!(at(35.0, 29.6), 0.0, "Eilat");
        assert_eq!(at(36.8, 31.8), 0.0, "Azraq");
        assert!(at(35.44, 31.86) < 0.15, "Jericho");
        let w = at(34.79, 31.25);
        assert!(w > 0.0 && w < 0.5, "Beersheba {w}");
        // The grid: row by row from the north, cell centres; the Galilee full, the desert to the south-east none.
        let [e, n] = utm36n(35.49, 32.97);
        let g = grid("israel", e - 500.0, n + 500.0, 1000.0, 120, 120);
        assert_eq!(g.len(), 120 * 120);
        assert_eq!(g[0], 255);
        assert_eq!(g[119 * 120 + 119], (weight("israel", e + 119_000.0, n - 119_000.0) * 255.0).round() as u8);
        assert!(g[119 * 120 + 119] < 40, "{}", g[119 * 120 + 119]);
        // The map's dry south-east corner (Wadi Rum, Saudi Arabia's edge).
        assert!(at(36.6, 29.5) < 0.02);
    }

    fn gauge(name: &str) -> f64 {
        let v: Value = serde_json::from_str(DATA).unwrap();
        v["israel"]["gauges"].as_array().unwrap().iter().find(|g| g[0] == name).unwrap()[3].as_f64().unwrap()
    }
}
