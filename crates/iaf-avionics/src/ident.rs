//! The navigation stations' Morse identification, as the headset hears it (modern-iaf/docs/sound.md): a localizer's on
//! 1020 Hz, a TACAN's on 1350 Hz sent once for every three of a localizer's. The bases' real letters are not public: a
//! TACAN's here are the last two of the base's ICAO indicator, a localizer's have an I before them (inferred).

/// The tones, Hz, and the time between two sendings, s.
const ILS: (f64, f64) = (1020.0, 10.0);
const TACAN: (f64, f64) = (1350.0, 30.0);
/// A dot, s (about seven words a minute); a dash is three, the gap between letters three.
const DOT_S: f64 = 0.16;
/// The tone's rise and fall, s: no click at its ends.
const RAMP_S: f64 = 0.005;
/// Samples a second.
pub const RATE: u32 = 8000;

/// The ident of the base `name` (the TACAN list's or iaf.ibx's name); None for another place.
fn letters(name: &str) -> Option<&'static str> {
    let n = name.to_uppercase();
    [("RAMON", "RM"), ("NEVATIM", "NV"), ("HATZERIM", "HB"), ("DAVID", "RD"), ("NOF", "EK")]
        .into_iter()
        .find(|(k, _)| n.contains(k))
        .map(|(_, l)| l)
}

fn morse(c: char) -> &'static str {
    match c {
        'B' => "-...",
        'D' => "-..",
        'E' => ".",
        'H' => "....",
        'I' => "..",
        'K' => "-.-",
        'M' => "--",
        'N' => "-.",
        'R' => ".-.",
        _ => "...-", // V
    }
}

/// The station's ident and the pause after it, one loop of 16-bit samples at [`RATE`]; empty without a station.
pub fn samples(name: &str, ils: bool) -> Vec<i16> {
    let Some(l) = letters(name) else { return Vec::new() };
    let (hz, every) = if ils { ILS } else { TACAN };
    let rate = f64::from(RATE);
    let mut out = vec![0i16; (every * rate) as usize];
    let mut t = 0.0;
    for c in if ils { "I" } else { "" }.chars().chain(l.chars()) {
        for m in morse(c).chars() {
            let len = if m == '-' { 3.0 * DOT_S } else { DOT_S };
            let from = (t * rate) as usize;
            for (i, s) in out[from..from + (len * rate) as usize].iter_mut().enumerate() {
                let at = i as f64 / rate;
                let edge = (at.min(len - at) / RAMP_S).clamp(0.0, 1.0);
                *s = (0.5 * 32767.0 * edge * (std::f64::consts::TAU * hz * at).sin()) as i16;
            }
            t += len + DOT_S;
        }
        t += 2.0 * DOT_S;
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The marks of a loop, in dots.
    fn marks(s: &[i16]) -> Vec<u32> {
        let quiet = (0.05 * f64::from(RATE)) as usize;
        let mut v = Vec::new();
        let (mut from, mut last) = (None, 0);
        for (i, _) in s.iter().enumerate().filter(|(_, x)| x.abs() > 1000) {
            if from.is_none_or(|_| i - last > quiet) {
                if let Some(f) = from {
                    v.push(last - f);
                }
                from = Some(i);
            }
            last = i;
        }
        v.extend(from.map(|f| last - f));
        v.iter().map(|n| (*n as f64 / f64::from(RATE) / DOT_S).round() as u32).collect()
    }

    #[test]
    fn the_idents_are_the_bases_letters_in_morse() {
        // I R M: .. .-. --; the TACAN without the I, every 30 s.
        let ils = samples("Ramon", true);
        assert_eq!((ils.len(), marks(&ils)), (80_000, vec![1, 1, 1, 3, 1, 3, 3]));
        let tcn = samples("RAMON", false);
        assert_eq!((tcn.len(), marks(&tcn)), (240_000, vec![1, 3, 1, 3, 3]));
        for s in crate::ufc::STATIONS {
            assert!(!samples(s.name, false).is_empty(), "{}", s.name);
        }
        assert!(samples("Beirut", true).is_empty());
    }
}
