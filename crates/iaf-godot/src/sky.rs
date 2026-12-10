//! `IafSky`: Modern IAF's sun, moon and stars over the camera's place (`iaf_avionics::sky`), behind
//! `shared/terrain/time_of_day.gd`. Directions are ENU in the world's grid (X east, Y grid north, Z up).

use godot::prelude::*;
use iaf_avionics::sky::{self, Place};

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
}
