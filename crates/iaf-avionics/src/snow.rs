//! Modern IAF's snow on the high ground (modern-iaf/docs/terrain.md §19.3): each map's snow line by month and its rise
//! toward the south, from `modern-iaf/data/snow.json`. The terrain shader only draws it.

use serde_json::Value;
use std::sync::OnceLock;

const DATA: &str = include_str!("../../../modern-iaf/data/snow.json");

/// No snow: a line above every mountain (the shader's `terrain_snow_line`).
pub const NO_SNOW: f64 = 100_000.0;

fn data() -> &'static Value {
    static D: OnceLock<Value> = OnceLock::new();
    D.get_or_init(|| serde_json::from_str(DATA).expect("modern-iaf/data/snow.json"))
}

fn num(map: &str, key: &str) -> f64 {
    data()[map][key].as_f64().unwrap_or(0.0)
}

/// The snow line (m) of map `map` (its terrain folder's name: "israel", "iran") in `month` (1 to 12) of a flight with
/// a date (`year` > 0); NO_SNOW without a date, in a month without snow or on a map without a table (the 1998 game's).
pub fn line(map: &str, year: i64, month: i64) -> f64 {
    if year <= 0 || !(1..=12).contains(&month) {
        return NO_SNOW;
    }
    match data()[map]["months"][(month - 1) as usize].as_f64() {
        Some(m) if m > 0.0 => m,
        _ => NO_SNOW,
    }
}

/// How much higher (m) the line lies at UTM northing `northing` (m) than at the map's reference (its `north`): `rise`
/// metres per metre south of it, none north of it.
pub fn rise(map: &str, northing: f64) -> f64 {
    num(map, "rise") * (num(map, "north") - northing).max(0.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn levant_and_zagros() {
        // The Hermon's January line: the ski area's foot (1,600 m); none in summer or without a date.
        assert_eq!(line("israel", 2027, 1), 1600.0);
        assert_eq!(line("israel", 2027, 8), NO_SNOW);
        assert_eq!(line("israel", 0, 1), NO_SNOW);
        assert_eq!(line("iran", 2027, 3), 2400.0);
        assert_eq!(line("original", 2027, 1), NO_SNOW);
        // Rises south of the Hermon (≈ 250 m a degree), not north of it; the Zagros has no rise.
        assert_eq!(rise("israel", 3_800_000.0), 0.0);
        assert!((rise("israel", 3_701_000.0 - 111_000.0) - 249.75).abs() < 1e-6);
        assert_eq!(rise("iran", 3_400_000.0), 0.0);
    }
}
