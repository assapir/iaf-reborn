//! `IafSky`: Modern IAF's sun, moon and stars over the camera's place (`iaf_avionics::sky`), behind
//! `shared/terrain/time_of_day.gd`. Directions are ENU in the world's grid (X east, Y grid north, Z up).

use godot::prelude::*;
use iaf_avionics::sky::{self, Place};
use iaf_avionics::{green, snow};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafSky;

fn v3(v: [f64; 3]) -> Vector3 {
    Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32)
}

#[godot_api]
impl IafSky {
    /// The sun's grid azimuth (x, °) and elevation (y, °) at `lat` / `lon` (°; `north` the grid's turn there) on day
    /// of the year `day`, `t` s after midnight on a clock `utc_offset` hours ahead of UTC (`sky::sun`).
    #[func]
    fn sun(lat: f64, lon: f64, north: f64, day: f64, utc_offset: f64, t: f64) -> Vector2 {
        let [az, el] = sky::sun(&Place { lat, lon, north }, day, utc_offset, t);
        Vector2::new(az as f32, el as f32)
    }

    /// The local sidereal time (°) at `lon`, `n` days since J2000.0 (`sky::sidereal`).
    #[func]
    fn sidereal(n: f64, lon: f64) -> f64 {
        sky::sidereal(n, lon)
    }

    /// The unit vector toward right ascension `ra` and declination `dec` (rad) for the local sidereal time `lst` (°)
    /// at `lat` (`sky::equatorial`).
    #[func]
    fn equatorial(lat: f64, north: f64, ra: f64, dec: f64, lst: f64) -> Vector3 {
        v3(sky::equatorial(&Place { lat, lon: 0.0, north }, ra, dec, lst))
    }

    /// The moon `n` days since J2000.0 (`sky::moon`): {dir, sun (unit vectors), phase (rad), lit (0..1)}.
    #[func]
    fn moon(lat: f64, lon: f64, north: f64, n: f64) -> VarDictionary {
        let m = sky::moon(&Place { lat, lon, north }, n);
        vdict! {"dir" => v3(m.dir), "sun" => v3(m.sun), "phase" => m.phase, "lit" => m.lit}
    }

    /// The snow line (m) of map `map` (its terrain folder's name) in `month` of a flight dated in `year` (0: no
    /// date), 100,000 for none (`snow::line`).
    #[func]
    fn snow_line(map: GString, year: i64, month: i64) -> f64 {
        snow::line(&map.to_string(), year, month)
    }

    /// The line's rise (m) at UTM northing `northing` (m) on map `map` (`snow::rise`).
    #[func]
    fn snow_rise(map: GString, northing: f64) -> f64 {
        snow::rise(&map.to_string(), northing)
    }

    /// The share (0–1) of the full winter green on map `map` in `month` of a flight dated in `year` (0: no date)
    /// (`green::month`).
    #[func]
    fn green_month(map: GString, year: i64, month: i64) -> f64 {
        green::month(&map.to_string(), year, month)
    }

    /// How green the ground gets at the winter's peak (0–255, by the year's rainfall) on map `map` over `w` × `h`
    /// cells of `cell` m from the north-west corner `west` / `north` (UTM), row by row from the north (`green::grid`).
    #[func]
    fn green_grid(map: GString, west: f64, north: f64, cell: f64, w: i64, h: i64) -> PackedByteArray {
        PackedByteArray::from(green::grid(&map.to_string(), west, north, cell, w.max(0) as usize, h.max(0) as usize))
    }
}
