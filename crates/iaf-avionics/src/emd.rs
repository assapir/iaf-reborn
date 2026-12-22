//! The F-15I's engine monitor display (EMD; TO 1F-15E-1 p. 1-13, figure 1-3): each engine's readouts, left then right,
//! as the display shows them. RPM 0-110 % in 1 % steps, TEMP (FTIT) 200-1,400 °C in 10 °C steps, FF 0-99,900 pph in
//! 100 pph steps, NOZ POS 0-100 % in 10 % steps (a pointer on a 0 / 50 / 100 arc), OIL 0-100 psi in 5 psi steps; a value
//! out of its range is blank. Without a main generator on line or external power (a start on the JFS, or the
//! emergency generator alone) only RPM and TEMP show (docs/f15i.md §4.1 "The engine monitor display").

/// One engine's values from the flight model.
#[derive(Clone, Copy, Debug, Default)]
pub struct Engine {
    pub rpm: f32,
    pub ftit_c: f32,
    pub fuel_flow_pph: f32,
    pub nozzle_pct: f32,
    pub oil_psi: f32,
}

/// One engine's readouts: RPM, TEMP, FF and OIL as text ("" blank), the nozzle's position 0-1 (None blank).
#[derive(Clone, Debug, PartialEq)]
pub struct Readout {
    pub text: [String; 4],
    pub nozzle: Option<f32>,
}

/// `v` in `lo..=hi` rounded to `step`, else None.
fn stepped(v: f32, lo: f32, hi: f32, step: f32) -> Option<f32> {
    let r = (v / step).round() * step + 0.0; // + 0.0: a -0.0 (a value just under 0) shows as "0"
    (lo..=hi).contains(&r).then_some(r)
}

fn text(v: Option<f32>) -> String {
    v.map_or_else(String::new, |v| format!("{v:.0}"))
}

/// The readouts of engine `e`; `full`: a main generator on line or external power on (else RPM and TEMP only).
pub fn readout(e: &Engine, full: bool) -> Readout {
    let f = |v: Option<f32>| if full { v } else { None };
    Readout {
        text: [
            text(stepped(e.rpm, 0.0, 110.0, 1.0)),
            text(stepped(e.ftit_c, 200.0, 1400.0, 10.0)),
            text(f(stepped(e.fuel_flow_pph, 0.0, 99_900.0, 100.0))),
            text(f(stepped(e.oil_psi, 0.0, 100.0, 5.0))),
        ],
        nozzle: f(stepped(e.nozzle_pct, 0.0, 100.0, 10.0)).map(|n| n / 100.0),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn steps_blanks_and_power() {
        let e = Engine { rpm: 92.6, ftit_c: 934.0, fuel_flow_pph: 9_871.0, nozzle_pct: 44.0, oil_psi: 96.0 };
        let r = readout(&e, true);
        assert_eq!(r.text, ["93", "930", "9900", "95"].map(String::from));
        assert_eq!(r.nozzle, Some(0.4));
        // On the JFS alone: RPM and TEMP only.
        let r = readout(&e, false);
        assert_eq!(r.text, ["93", "930", "", ""].map(String::from));
        assert_eq!(r.nozzle, None);
        // A cold engine's FTIT is under the range: blank; an over-range RPM too.
        let cold = Engine { rpm: 0.0, ftit_c: 25.0, ..e };
        assert_eq!(readout(&cold, true).text[..2], ["0".to_string(), String::new()]);
        assert_eq!(readout(&Engine { rpm: 111.0, ..e }, true).text[0], "");
        assert_eq!(readout(&Engine { rpm: -0.3, ..e }, true).text[0], "0");
    }
}
