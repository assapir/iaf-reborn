//! Modern IAF's sun, moon and stars over a place (modern-iaf/docs/terrain.md §17): NOAA's general solar position
//! equations, the Astronomical Almanac's low-precision moon and the USNO's sidereal time. Directions are ENU in the
//! world's grid: east, grid north, up (a true azimuth turned by the place's meridian convergence, `frame::convergence`).

use std::f64::consts::{PI, TAU};

/// Where the sky is seen from: latitude and longitude (°) and the grid's turn from true north there (°, clockwise).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Place {
    pub lat: f64,
    pub lon: f64,
    pub north: f64,
}

impl Place {
    /// A true-north ENU vector in the grid: its azimuth less the convergence.
    fn grid(&self, v: [f64; 3]) -> [f64; 3] {
        let (s, c) = self.north.to_radians().sin_cos();
        [v[0] * c - v[1] * s, v[1] * c + v[0] * s, v[2]]
    }
}

/// The sun's grid azimuth (°, clockwise from grid north, 0..360) and elevation (°) on day of the year `day` (1 = 1
/// January), `t` s after local midnight on a clock `utc_offset` hours ahead of UTC (NOAA's general solar position
/// equations).
pub fn sun(p: &Place, day: f64, utc_offset: f64, t: f64) -> [f64; 2] {
    let h = t.rem_euclid(86_400.0) / 3600.0;
    let g = TAU / 365.0 * (day - 1.0 + (h - 12.0) / 24.0);
    let decl = 0.006918 - 0.399912 * g.cos() + 0.070257 * g.sin() - 0.006758 * (2.0 * g).cos()
        + 0.000907 * (2.0 * g).sin()
        - 0.002697 * (3.0 * g).cos()
        + 0.00148 * (3.0 * g).sin();
    let eqt = 229.18
        * (0.000075 + 0.001868 * g.cos()
            - 0.032077 * g.sin()
            - 0.014615 * (2.0 * g).cos()
            - 0.040849 * (2.0 * g).sin());
    let ha = ((h * 60.0 + eqt + 4.0 * p.lon - 60.0 * utc_offset) / 4.0 - 180.0).to_radians();
    let lat = p.lat.to_radians();
    let el = (lat.sin() * decl.sin() + lat.cos() * decl.cos() * ha.cos()).clamp(-1.0, 1.0).asin();
    let az = ha.sin().atan2(ha.cos() * lat.sin() - decl.tan() * lat.cos()) + PI;
    [(az.to_degrees() - p.north).rem_euclid(360.0), el.to_degrees()]
}

/// The local sidereal time (°) at longitude `lon`, `n` days since J2000.0 (the USNO's GMST formula).
pub fn sidereal(n: f64, lon: f64) -> f64 {
    (280.46061837 + 360.98564736629 * n + lon).rem_euclid(360.0)
}

/// The unit vector (ENU, grid) toward right ascension `ra` and declination `dec` (rad) for the local sidereal time
/// `lst` (°).
pub fn equatorial(p: &Place, ra: f64, dec: f64, lst: f64) -> [f64; 3] {
    let h = lst.to_radians() - ra;
    let l = p.lat.to_radians();
    p.grid([
        -dec.cos() * h.sin(),
        dec.sin() * l.cos() - dec.cos() * h.cos() * l.sin(),
        dec.sin() * l.sin() + dec.cos() * h.cos() * l.cos(),
    ])
}

/// The unit vector (ENU, grid) toward ecliptic longitude `lam` and latitude `bet` (°), obliquity `eps` (°).
fn ecliptic(p: &Place, lam: f64, bet: f64, eps: f64, lst: f64) -> [f64; 3] {
    let (l, b, e) = (lam.to_radians(), bet.to_radians(), eps.to_radians());
    let x = b.cos() * l.cos();
    let y = b.cos() * l.sin() * e.cos() - b.sin() * e.sin();
    let z = b.cos() * l.sin() * e.sin() + b.sin() * e.cos();
    equatorial(p, y.atan2(x), z.asin(), lst)
}

/// The moon as seen from the ground.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Moon {
    /// The unit vector toward it (ENU, grid; the parallax counted).
    pub dir: [f64; 3],
    /// The unit vector toward the sun (the Almanac's low-precision sun).
    pub sun: [f64; 3],
    /// The phase angle (rad): 0 full, π new.
    pub phase: f64,
    /// The lit share of its disc, 0..1.
    pub lit: f64,
}

/// The moon `n` days since J2000.0 by the Astronomical Almanac's low-precision formulas (about 0.3°).
pub fn moon(p: &Place, n: f64) -> Moon {
    let c = n / 36525.0;
    let s = |a: f64, b: f64| (a + b * c).to_radians().sin();
    let k = |a: f64, b: f64| (a + b * c).to_radians().cos();
    let lam = 218.32 + 481267.881 * c + 6.29 * s(135.0, 477198.87) - 1.27 * s(259.3, -413335.36)
        + 0.66 * s(235.7, 890534.22)
        + 0.21 * s(269.9, 954397.74)
        - 0.19 * s(357.5, 35999.05)
        - 0.11 * s(186.5, 966404.03);
    let bet =
        5.13 * s(93.3, 483202.02) + 0.28 * s(228.2, 960400.89) - 0.28 * s(318.3, 6003.15) - 0.17 * s(217.6, -407332.21);
    let par = 0.9508
        + 0.0518 * k(135.0, 477198.87)
        + 0.0095 * k(259.3, -413335.36)
        + 0.0078 * k(235.7, 890534.22)
        + 0.0028 * k(269.9, 954397.74);
    let g = (357.528 + 0.9856003 * n).to_radians();
    let sun_lam = 280.460 + 0.9856474 * n + 1.915 * g.sin() + 0.020 * (2.0 * g).sin();
    let eps = 23.439 - 0.0000004 * n;
    let lst = sidereal(n, p.lon);
    let geo = ecliptic(p, lam, bet, eps, lst);
    let sun = ecliptic(p, sun_lam, 0.0, eps, lst);
    // From the ground, not the Earth's centre: the moon is 1 / sin(parallax) Earth radii away.
    let r = 1.0 / par.to_radians().sin();
    let v = [geo[0] * r, geo[1] * r, geo[2] * r - 1.0];
    let l = (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).sqrt();
    let dot = (geo[0] * sun[0] + geo[1] * sun[1] + geo[2] * sun[2]).clamp(-1.0, 1.0);
    let phase = PI - dot.acos();
    Moon { dir: [v[0] / l, v[1] / l, v[2] / l], sun, phase, lit: (1.0 + phase.cos()) / 2.0 }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::frame::{convergence, utm36n};

    fn place(lat: f64, lon: f64) -> Place {
        let [e, n] = utm36n(lon, lat);
        Place { lat, lon, north: convergence(e, n) }
    }

    /// The minute (local clock) the sun's centre crosses the horizon going up or down on `day`.
    fn crossing(p: &Place, day: f64, utc: f64, rising: bool) -> f64 {
        let mut m = if rising { 180.0 } else { 900.0 };
        while (sun(p, day, utc, m * 60.0)[1] > 0.0) != rising {
            m += 0.25;
        }
        m
    }

    /// Sunrise and sunset by position: on 21 June 2025 (day 172) timeanddate.com gives Tehran's sunrise 04:48 and
    /// sunset 19:23 on Iran's clock (UTC+3:30), for the sun's upper limb at −0.833° (refraction); this rule counts
    /// the centre at 0°, about 4 min later in the morning and earlier in the evening (inferred: the sun climbs about
    /// 0.2° a minute there). On one clock at the equinox Tehran's sunrise is 66 min before Israel's middle's.
    #[test]
    fn sunrise_follows_the_place() {
        let tehran = place(35.69, 51.39);
        let rise = crossing(&tehran, 172.0, 3.5, true);
        let set = crossing(&tehran, 172.0, 3.5, false);
        assert!(
            (rise - (4.0 * 60.0 + 48.0 + 4.0)).abs() < 4.0,
            "Tehran sunrise {}:{:02}",
            rise as i64 / 60,
            rise as i64 % 60
        );
        assert!(
            (set - (19.0 * 60.0 + 23.0 - 4.0)).abs() < 4.0,
            "Tehran sunset {}:{:02}",
            set as i64 / 60,
            set as i64 % 60
        );
        let israel = place(31.5, 34.9);
        // At the equinox (day 79), where the latitudes' day lengths agree, by the 16.5° of longitude alone.
        let ri = crossing(&israel, 79.0, 2.0, true);
        let rt = crossing(&tehran, 79.0, 2.0, true);
        assert!((ri - rt - 66.0).abs() < 3.0, "Israel {ri} − Tehran {rt}");
    }

    /// Azimuths are grid ones: at local noon the sun stands due true south, so 180° less the convergence on the grid.
    #[test]
    fn noon_sun_is_true_south() {
        let tehran = place(35.69, 51.39);
        let mut best = (0.0, -90.0);
        for m in 600..840 {
            let [az, el] = sun(&tehran, 79.0, 3.5, f64::from(m) * 60.0);
            if el > best.1 {
                best = (az, el);
            }
        }
        assert!((best.0 - (180.0 - tehran.north)).abs() < 1.0, "noon azimuth {} north {}", best.0, tehran.north);
        let v = equatorial(&tehran, 0.0, PI / 2.0, 0.0); // the celestial pole: true north, up by the latitude
        let az = v[0].atan2(v[1]).to_degrees();
        assert!((az + tehran.north).abs() < 1e-6 && (v[2].asin().to_degrees() - 35.69).abs() < 1e-6);
    }

    /// The moon is a unit vector, lit by its phase.
    #[test]
    fn moon_is_a_direction() {
        let m = moon(&place(31.5, 34.9), 9500.0);
        let l = (m.dir[0].powi(2) + m.dir[1].powi(2) + m.dir[2].powi(2)).sqrt();
        assert!((l - 1.0).abs() < 1e-9 && (0.0..=1.0).contains(&m.lit) && (0.0..=PI).contains(&m.phase));
    }
}
