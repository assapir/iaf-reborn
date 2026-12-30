//! The F-15A/C HUD (TO 1F-15A-1 figs. 1-14 / 1-15, NADC-75267-40; docs/real-hud.md "F-15A/C"): moving tapes read
//! against fixed carets (no digital boxes), the airspeed increasing downward, the heading scale on top, the "-W-"
//! aircraft symbol, the three-line NAV window; LCOS gunsight (no funnel), TD box / ASE circle / range scale in A-A.

use super::*;

/// Airspeed: a 160 kt window, 10 kt ticks, labels every 50 kt; altitude: a 1,500 ft window, 100 ft ticks, labels
/// every 500 ft; heading: a 30° window, 2° ticks, labels every 10° in tens.
const TAPE_HALF: f64 = 36.0;
const KT_WINDOW: f64 = 160.0;
const FT_WINDOW: f64 = 1500.0;
const HDG_WINDOW: f64 = 30.0;
const ROW: f64 = 9.0;
/// The scales and data blocks this far in from the field's sides (`Field::inset`).
const INSET: f64 = 10.0;
/// A character's widest mean width (measured on the drawn digits).
const CHAR_W: f64 = 5.4;
/// The A-A range scale inboard of the altitude scale.
const RANGE_HALF: f64 = 26.0;
const RANGE_IN: f64 = 12.0;
/// On a glass with its own fit ([`Fit`]): the scales' drop with the gear down (10 px on the display's own field), the
/// heading scale this far over the other scales' top and its ends this far inside them, the text rows' pitch (three
/// between the glass's cross bars, the fourth under the lower one) and right end from the field's side, and the range
/// scale's place inboard of the altitude scale.
const FIT_GEAR_DROP: f64 = 2.5;
const FIT_HEADING_UP: f64 = 4.0;
const FIT_HEADING_IN: f64 = 4.0;
const FIT_ROW: f64 = 9.75;
const FIT_ROW_END: f64 = 1.0;
const FIT_RANGE_IN: f64 = 10.0;
/// The HUD's camera before the glass's lower right corner: the symbols held on the field's edge stay this far off its
/// foot where they are this far right of the centre.
const FIT_CAMERA: P = (37.0, 21.0);
/// The ladder there, as shares of the scales' distance from the centre, measured on TO 1F-15A-1 fig. 1-14: a rung from
/// 0.08 to 0.50, the horizon from 0.20 to 0.75 (fig. 1-15: 0.79). No rung this near the glass's narrow top, where its
/// number would be cut.
const FIT_RUNG: (f64, f64) = (0.08, 0.50);
const FIT_HORIZON: (f64, f64) = (0.20, 0.75);
const FIT_RUNG_TOP: f64 = 9.0;
/// The AoA scale there (fig. 1-15): the lower 0.62 of the airspeed scale, its numbers outboard of its line. The line
/// stands at 0.60 of the scales' distance from the centre (the figure: 0.75), as far out as the numbers' width allows.
const FIT_AOA: (f64, f64) = (0.60, 0.62);
/// The NAV bank steering bar's px per degree: on the display's own field, and in proportion on the fitted scales.
const STEER_PX: f64 = 2.0;
const FIT_STEER_PX: f64 = 1.3;

/// ILS: the GSUP / GSDN cue within 0.6° of the glide slope (TO 1F-15A-1 p. 1-70), the capture at its centre (ours:
/// within 1 px, 1/12°; inferred). The game's ILS bars move 12 px per degree (`Input::ils`).
const GS_CUE_PX: f64 = 0.6 * 12.0;
const GS_CAPTURE_PX: f64 = 1.0;

/// The ILS glide-slope capture latch: set at the glide slope's centre, kept while the jet stays within 0.6° of it and
/// the ILS display is on (NAV, gear down; inferred: the manual gives no release).
pub(super) fn gs_capture(i: &Input, was: bool) -> bool {
    match i.ils.filter(|_| i.weapons.hud_mode == 0 && i.gear_down) {
        Some((_, y)) => y.abs() <= if was { GS_CUE_PX } else { GS_CAPTURE_PX },
        None => false,
    }
}

fn ladder_style(i: &Input, sc: Field) -> LadderStyle {
    let style = LadderStyle {
        gap: i.deg(1.2),
        len: i.deg(2.4),
        horizon_gap: i.deg(1.2),
        horizon_len: i.deg(4.0),
        tip: i.deg(0.35),
        inner_tips: false,
        bend: false,
        both_labels: true,
        signed: false,
        bottom_band: 0.0,
        top_band: 0.0,
        zenith: Zenith::F15,
        horizon_tabs: false,
    };
    if i.fit.is_none() {
        return style;
    }
    LadderStyle {
        gap: FIT_RUNG.0 * sc.right,
        len: (FIT_RUNG.1 - FIT_RUNG.0) * sc.right,
        horizon_gap: FIT_HORIZON.0 * sc.right,
        horizon_len: (FIT_HORIZON.1 - FIT_HORIZON.0) * sc.right,
        top_band: FIT_RUNG_TOP,
        ..style
    }
}

/// The central computer failed: the pitch ladder, the aircraft symbol and the gun reticle (TO 1F-15A-1 p. 3-28). The
/// air data computer failed: the ladder and the heading scale (p. 3-26), about the aircraft symbol (inferred).
fn degraded(f: Field, i: &Input) -> Frame {
    let mut fr = Frame::default();
    let sc = f.inset(i.fit.map_or(INSET, |g| g.inset));
    if !i.panel.backup {
        let (y, half) = i.fit.map_or((f.top + 10.0, 0.5 * (f.right - f.left) - 8.0), |g| {
            (g.y - g.half - FIT_HEADING_UP, sc.right - FIT_HEADING_IN)
        });
        heading(&mut fr.outer, y, half, i.heading_deg);
    } else if matches!(i.weapons.hud_mode, 3 | 4) {
        lcos(&mut fr.field, i, i.gun_cross);
    }
    waterline(&mut fr.field, i.boresight, i.mr(14.0));
    ladder(&mut fr.field, i, i.boresight, f, ladder_style(i, sc));
    fr
}

pub(super) fn frame(f: Field, i: &Input, gs_captured: bool) -> Frame {
    if i.panel.backup || i.panel.adc_out {
        return degraded(f, i);
    }
    let mut fr = Frame::default();
    let w = &i.weapons;
    let mode = w.hud_mode;
    // ILS (NAV, gear down; the game's ILS is always on, the real one is a steering-mode position).
    let ils = i.ils.filter(|_| mode == 0 && i.gear_down);
    let aa = matches!(mode, 1..=3);
    // A GPS bomb's coordinates: its cues replace the target square (docs/weapons.md §13.3).
    let gps = w.gps.filter(|_| matches!(mode, 5 | 6));
    let o = &mut fr.outer;
    let sc = f.inset(i.fit.map_or(INSET, |g| g.inset));
    let (mid, half, drop) = i.fit.map_or((f.centre_y(), TAPE_HALF, 10.0), |g| (g.y, g.half, FIT_GEAR_DROP));
    let tape_y = mid + if i.gear_down { drop } else { 0.0 };
    let range_half = RANGE_HALF * half / TAPE_HALF;
    // Airspeed (left, increasing downward), altitude (right, increasing upward), heading (top).
    let k_kt = 2.0 * half / KT_WINDOW;
    let x = sc.left;
    o.push(line((x, tape_y - half), (x, tape_y + half)));
    for (t, dy) in ticks(i.kcas, 10.0, k_kt, half, false) {
        if t < 0.0 {
            continue;
        }
        o.push(line((x, tape_y + dy), (x + 3.0, tape_y + dy)));
        if (t as i64) % 50 == 0 {
            o.push(text((x - 2.0, tape_y + dy + 3.0), format!("{}", t as i64), Align::Right));
        }
    }
    o.push(line((x, tape_y), (x + 5.0, tape_y - 3.0)));
    o.push(line((x, tape_y), (x + 5.0, tape_y + 3.0)));
    let k_ft = 2.0 * half / FT_WINDOW;
    let ax = sc.right;
    o.push(line((ax, tape_y - half), (ax, tape_y + half)));
    for (t, dy) in ticks(i.alt_ft, 100.0, k_ft, half, true) {
        o.push(line((ax, tape_y + dy), (ax - 3.0, tape_y + dy)));
        if (t as i64).rem_euclid(500) == 0 {
            o.push(text((ax + 2.0, tape_y + dy + 3.0), format!("{}", t as i64), Align::Left));
        }
    }
    o.push(line((ax, tape_y), (ax - 5.0, tape_y - 3.0)));
    o.push(line((ax, tape_y), (ax - 5.0, tape_y + 3.0)));
    let (hy, h_half) = i.fit.map_or((f.top + 10.0, 0.5 * (f.right - f.left) - 8.0), |g| {
        (g.y - g.half - FIT_HEADING_UP, sc.right - FIT_HEADING_IN)
    });
    // Where a symbol held on the field's edge stays in sight, for one at `x`.
    let held = |x: f64| match i.fit {
        Some(_) => Field { top: hy, bottom: f.bottom - if x > FIT_CAMERA.0 { FIT_CAMERA.1 } else { 0.0 }, ..f },
        None => f,
    };
    heading(o, hy, h_half, i.heading_deg);
    // Lower left: G (and Mach in A-A); lower right: the NAV window.
    let (lx, ly, row) = i.fit.map_or((sc.left, tape_y + half + 12.0, ROW), |g| (sc.left, g.rows, FIT_ROW));
    if !i.no_g {
        o.push(text((lx, ly), format!("{:.1}G", i.g), Align::Right));
    }
    if aa {
        o.push(text((lx, ly + row), format!("{:.2}", i.mach), Align::Right));
    }
    if let Some(g) = gps {
        o.push(text((lx, ly + row), if g.pre { "PRE" } else { "VIS" }, Align::Right));
    }
    let mut nav: Vec<(f64, String)> = Vec::new();
    if let Some(s) = i.steerpoint {
        let steer = i.steer.as_deref().unwrap_or(if ils.is_some() { "ILS-N" } else { "NAV" });
        // The TACAN has no destination number.
        let gap = if i.fit.is_some() { " " } else { "   " };
        let number = if s.number > 0 { format!("{}{gap}", s.number) } else { String::new() };
        // On a fitted glass as fig. 1-15 writes it, `3 ILSN`.
        let steer = if i.fit.is_some() { steer.replace('-', "") } else { steer.to_string() };
        nav.push((0.0, format!("{number}{steer}")));
        nav.push((1.0, format!("N {:.1}", s.dist_m / NM)));
        if let Some(t) = s.eta_s.filter(|_| w.tti.is_none()) {
            nav.push((2.0, format!("{} MIN", ((t / 60.0).round() as i64).min(99))));
        }
    }
    // A released GPS bomb's time to impact in the time's row (ours, inferred; docs/real-hud.md "GPS bombs").
    if let Some(t) = w.tti {
        nav.push((2.0, tti_text(t)));
    }
    // GSUP / GSDN under the window within 0.6° of the glide slope until it is captured (the bar's y is + below it,
    // the jet above the glide slope).
    if let Some((_, y)) = ils.filter(|(_, y)| !gs_captured && y.abs() <= GS_CUE_PX) {
        nav.push((3.0, if y > 0.0 { "GSDN" } else { "GSUP" }.to_string()));
    }
    // On a fitted glass the rows end at its right side (fig. 1-15), so that only a long one reaches inward.
    let end = f.right - FIT_ROW_END;
    let (rx, side) = if i.fit.is_some() { (end, Align::Right) } else { (sc.right, Align::Left) };
    o.extend(nav.into_iter().map(|(k, t)| text((rx, ly + k * row), t, side)));
    // The range cue: under the range scale, on a fitted glass in the fourth row, clear of the horizon in level flight.
    let range_x = sc.right - if i.fit.is_some() { FIT_RANGE_IN } else { RANGE_IN };
    let cue = i.fit.map(|_| (end, ly + 3.0 * row));
    if aa && let (Some(t), Some(z)) = (i.target, i.dlz) {
        dlz_scale(o, range_x, tape_y, range_half, t, z);
        if t.range_m <= z.max && t.range_m >= z.min {
            let (at, align) = match cue {
                Some(at) => (at, Align::Right),
                None => ((range_x, tape_y + range_half + 10.0), Align::Centre),
            };
            o.push(text(at, "IN RNG", align));
        }
        // The breakaway X across the HUD inside minimum range.
        if matches!(mode, 1 | 2) && t.range_m < z.min {
            o.push(line((f.left + 10.0, f.top + 20.0), (f.right - 10.0, f.bottom - 10.0)));
            o.push(line((f.left + 10.0, f.bottom - 10.0), (f.right - 10.0, f.top + 20.0)));
        }
    }
    if i.gear_down {
        if i.fit.is_some() {
            let h = half * FIT_AOA.1;
            aoa_scale(o, sc.left * FIT_AOA.0, (tape_y + half - h, h), i.aoa_deg, true);
        } else {
            aoa_scale(o, sc.left + 12.0, (tape_y, half), i.aoa_deg, false);
        }
    }

    // The field.
    let p = &mut fr.field;
    // NAV: the bank steering bar, a vertical line displaced toward the steerpoint (ours: 2 px per degree of bearing
    // error, held at ±20°). ILS: the integrated flight director (fig. 1-15), the bank steering bar to the localizer
    // and, once the glide slope is captured, the pitch steering bar across it (ours: the game's ILS deviation bars'
    // offsets from the aircraft symbol, 12 px per degree; inferred).
    let (bx, by) = i.boresight;
    if let Some((x, y)) = ils {
        p.push(line((bx + x, by - 12.0), (bx + x, by + 12.0)));
        if gs_captured {
            p.push(line((bx - 12.0, by + y), (bx + 12.0, by + y)));
        }
    } else if mode == 0
        && let Some(s) = i.steerpoint
    {
        let err = rel_deg(s.bearing_deg, i.heading_deg).clamp(-20.0, 20.0);
        let x = i.boresight.0 + if i.fit.is_some() { FIT_STEER_PX } else { STEER_PX } * err;
        p.push(line((x, i.boresight.1 - 12.0), (x, i.boresight.1 + 12.0)));
    }
    if mode != 3 {
        waterline(p, i.boresight, i.mr(14.0));
    }
    if mode > 0 {
        let (gx, gy) = i.gun_cross;
        let l = i.mr(8.0);
        p.push(line((gx - l, gy), (gx + l, gy)));
        p.push(line((gx, gy - l), (gx, gy + l)));
    }
    if i.panel.ins_out {
        ladder(p, i, i.boresight, f, ladder_style(i, sc));
    }
    if let Some(fpm) = i.fpm {
        ladder(p, i, fpm, f, ladder_style(i, sc));
        marker(p, fpm, i.mr(6.0), i.mr(8.0), i.mr(5.0));
        if matches!(mode, 5 | 6)
            && gps.is_none()
            && let Some(c) = w.pipper
        {
            // No CCIP on the F-15A/C: the bomb fall line to the target square.
            p.push(line(fpm, c));
            let h = i.mr(4.0);
            p.extend(box_poly(c.0 - h, c.1 - h, c.0 + h, c.1 + h));
        }
    }
    if let Some(t) = i.target
        && let Some(at) = t.at.filter(|a| f.contains(*a))
    {
        let h = i.mr(15.0);
        p.extend(box_poly(at.0 - h, at.1 - h, at.0 + h, at.1 + h));
    }
    match mode {
        2 => {
            let (c, r) = super::mrm_circle(i).unwrap_or_default();
            p.push(Prim::Circle { c, r });
            if let Some(s) = w.steering {
                let (q, _) = held(s.0).clamp_from(c, s);
                p.push(Prim::Dot { c: q, r: i.mr(3.0) });
            }
        }
        1 => {
            p.push(Prim::Circle { c: (0.0, 0.0), r: i.mr(60.0) });
            if let Some(s) = w.seeker {
                p.push(Prim::Circle { c: s, r: i.mr(6.0) });
            }
        }
        3 => {
            if let Some(c) = w.lcos {
                lcos(p, i, c);
            }
        }
        4 => {
            if let Some(c) = w.pipper {
                lcos(p, i, c);
            }
        }
        5 | 6 if gps.is_some() => {
            let half = i.mr(4.0);
            let edge = held(gps.and_then(|g| g.at).map_or(0.0, |at| at.0 + half));
            gps_cues(p, o, i, (f, edge), (range_x, tape_y, range_half), half, i.fit.is_none().then_some(range_x + 4.0));
            if let (Some(at), Some(c)) = (cue, gps.and_then(|g| super::gps_cue(&g.lar))) {
                o.push(text(at, c, Align::Right));
            }
        }
        _ => {}
    }
    if i.fit.is_some() {
        // A rung's number that would lie on the AoA scale's numbers or a text row is left out; the one at the rung's
        // other end stays (ours, inferred: the figures show no such case). The heading scale is crossed (fig. 1-14).
        let rows: Vec<_> = fr.outer.iter().filter_map(text_box).filter(|b| b.1.1 > hy).collect();
        fr.field.retain(|q| {
            text_box(q).is_none_or(|(a, b)| !rows.iter().any(|(c, d)| a.0 < d.0 && c.0 < b.0 && a.1 < d.1 && c.1 < b.1))
        });
    }
    fr
}

/// A text's box, its top left and bottom right corners (HUD px), from [`CHAR_W`].
fn text_box(p: &Prim) -> Option<(P, P)> {
    let Prim::Text { at, text, align, .. } = p else { return None };
    let w = text.chars().count() as f64 * CHAR_W;
    let x = match align {
        Align::Left => at.0,
        Align::Right => at.0 - w,
        Align::Centre => at.0 - 0.5 * w,
    };
    Some(((x, at.1 - 6.1), (x + w, at.1 + 0.4)))
}

/// The AoA scale (gear down): left, inboard of the airspeed scale, 0-45 units with ticks every 5 and labels every 10,
/// the caret on its right at the current AoA (ours: degrees for units). The labels stand `outboard` of the line (fig.
/// 1-15), else inboard past the caret, clear of the airspeed scale.
fn aoa_scale(p: &mut Vec<Prim>, x: f64, (y0, half): (f64, f64), aoa: f64, outboard: bool) {
    let k = 2.0 * half / 45.0;
    let y = |u: f64| y0 + half - u * k;
    p.push(line((x, y(0.0)), (x, y(45.0))));
    for u in (0..=45).step_by(5) {
        let u = u as f64;
        p.push(line((x, y(u)), (x - 2.0, y(u))));
        if (u as i64) % 10 == 0 {
            let (lx, align) = if outboard { (x - 2.0, Align::Right) } else { (x + 6.0, Align::Left) };
            p.push(text((lx, y(u) + 3.0), format!("{}", u as i64), align));
        }
    }
    let c = y(aoa.clamp(0.0, 45.0));
    p.push(line((x + 1.0, c), (x + 4.0, c - 2.0)));
    p.push(line((x + 1.0, c), (x + 4.0, c + 2.0)));
}

/// The heading scale, its line at `y` and `half` px either side: a 30° window, 2° ticks, two-digit labels every 10°,
/// the caret below the line pointing up at the centre.
fn heading(p: &mut Vec<Prim>, y: f64, half: f64, hdg: f64) {
    let k = 2.0 * half / HDG_WINDOW;
    p.push(line((-half, y), (half, y)));
    let first = ((hdg - HDG_WINDOW / 2.0) / 2.0).ceil() as i64;
    let last = ((hdg + HDG_WINDOW / 2.0) / 2.0).floor() as i64;
    for n in first..=last {
        let t = n * 2;
        let x = (t as f64 - hdg) * k;
        let major = t.rem_euclid(10) == 0;
        p.push(line((x, y), (x, y - if major { 4.0 } else { 2.0 })));
        if major {
            p.push(text((x, y - 6.0), format!("{:02}", t.rem_euclid(360) / 10), Align::Centre));
        }
    }
    p.push(line((0.0, y + 1.0), (-2.5, y + 5.0)));
    p.push(line((0.0, y + 1.0), (2.5, y + 5.0)));
}

/// The LCOS reticle: a 50 mr outer ring with 12 ticks, a dashed 25 mr inner circle, the pipper; with a lock the range
/// arc on the outer ring, 1,000 ft per tick from 12 o'clock.
pub(super) fn lcos(p: &mut Vec<Prim>, i: &Input, c: P) {
    let (ro, ri) = (i.mr(25.0), i.mr(12.5));
    p.push(Prim::Circle { c, r: ro });
    for k in 0..12 {
        let a = k as f64 * std::f64::consts::TAU / 12.0;
        let (s, co) = a.sin_cos();
        p.push(line((c.0 + ro * s, c.1 - ro * co), (c.0 + (ro + 2.0) * s, c.1 - (ro + 2.0) * co)));
    }
    for k in 0..4 {
        let from = k as f64 * std::f64::consts::FRAC_PI_2 + 0.2;
        p.push(Prim::Arc { c, r: ri, from, sweep: std::f64::consts::FRAC_PI_2 - 0.4 });
    }
    p.push(Prim::Dot { c, r: i.mr(1.0).max(0.8) });
    if let Some(t) = i.target {
        let sweep = ((t.range_m / FT) / 12_000.0).clamp(0.0, 1.0) * std::f64::consts::TAU;
        p.push(Prim::Arc { c, r: ro - 1.5, from: 0.0, sweep });
    }
}

#[cfg(test)]
mod tests {
    use super::super::tests::{FIELD, input, texts};
    use super::*;
    use crate::missile::Dlz;

    #[test]
    fn zenith_and_nadir_as_the_flight_manual() {
        let at = |pitch: f64| {
            let mut i = input(Jet::F15);
            i.fpm = Some((0.0, 0.0));
            i.horizon = (0.0, pitch * i.px_per_deg);
            frame(FIELD, &i, false)
        };
        let up = at(90.0);
        assert!(texts(&up.field).contains(&"90"), "the zenith ⊖ is labelled 90");
        assert!(up.field.iter().any(|p| matches!(p, Prim::Circle { c, .. } if c.0.abs() < 1.0 && c.1.abs() < 1.0)));
        let down = at(-90.0);
        let diag = |p: &&Prim| matches!(p, Prim::Line { a, b } if (a.0 + b.0).abs() < 1e-6 && (a.1 + b.1).abs() < 1e-6 && (a.0 - b.0).abs() > 1.0 && (a.1 - b.1).abs() > 1.0);
        assert_eq!(down.field.iter().filter(diag).count(), 2, "the nadir ⊗");
        assert!(!texts(&down.field).contains(&"90"));
    }

    #[test]
    fn the_computers_failures_leave_the_ladder() {
        let shown = |backup: bool, adc_out: bool| {
            let mut i = input(Jet::F15);
            (i.panel.backup, i.panel.adc_out) = (backup, adc_out);
            let fr = frame(FIELD, &i, false);
            let has = |s: &str| texts(&fr.outer).contains(&s);
            (texts(&fr.field).contains(&"5"), has("34"), has("350"))
        };
        // (the ladder, the heading, the airspeed)
        assert_eq!(shown(false, false), (true, true, true));
        assert_eq!(shown(false, true), (true, true, false), "the air data computer");
        assert_eq!(shown(true, false), (true, false, false), "the central computer");
    }

    #[test]
    fn nav_as_the_flight_manual() {
        let fr = frame(FIELD, &input(Jet::F15), false);
        let t = texts(&fr.outer);
        for want in ["350", "300", "10000", "10500", "2.3G", "3   NAV", "N 12.0", "5 MIN", "33", "34"] {
            assert!(t.contains(&want), "{want} in {t:?}");
        }
        // Airspeed increasing downward: 400 below the index.
        let y_of = |s: &str| {
            fr.outer.iter().find_map(|p| match p {
                Prim::Text { at, text, .. } if text == s => Some(at.1),
                _ => None,
            })
        };
        assert!(y_of("400").unwrap() > y_of("300").unwrap());
    }

    #[test]
    fn the_steering_knob_names_the_source_and_vi_hides_the_g() {
        let mut i = Input { steer: Some("TCN".into()), no_g: true, ..input(Jet::F15) };
        if let Some(s) = i.steerpoint.as_mut() {
            s.number = 0;
        }
        let fr = frame(FIELD, &i, false);
        let t = texts(&fr.outer);
        assert!(t.contains(&"TCN") && !t.iter().any(|x| x.ends_with('G')), "{t:?}");
    }

    /// The Baz's glass from the seat (tools/f15c/cockpit3d.py hud) in HUD px, the camera's box before its lower right
    /// corner (its lens on top), the ground edges of its lower pane that cross it (top and bottom), and its layout
    /// (modern-iaf/data/planes/f15c/cockpit/cockpit.json).
    const GLASS: [P; 4] = [(28.5, -78.4), (86.1, -48.5), (71.1, 66.8), (0.0, 66.8)];
    const CAMERA: P = (37.5, 48.8);
    const BARS: [P; 2] = [(9.2, 11.2), (39.4, 41.2)];
    const BAZ: Field = Field { left: -73.0, right: 73.0, top: -78.0, bottom: 67.0 };
    const BAZ_FIT: Fit = Fit { inset: 27.0, y: -24.0, half: 27.0, rows: 18.4 };

    fn on_glass(p: P) -> bool {
        let x = p.0.abs();
        let side = GLASS.windows(2).all(|w| {
            let (a, b) = (w[0], w[1]);
            (b.0 - a.0) * (p.1 - a.1) - (b.1 - a.1) * (x - a.0) >= 0.0
        });
        side && p.1 >= GLASS[0].1 && !(p.0 > CAMERA.0 && p.1 > CAMERA.1)
    }

    #[test]
    fn the_bazs_glass_holds_every_mode_at_its_widest() {
        for (mode, gear, y) in [
            (0, false, 0.0),
            (0, true, 5.0),
            (0, true, -5.0),
            (1, false, 0.0),
            (2, false, 0.0),
            (3, false, 0.0),
            (4, false, 0.0),
            (5, false, 0.0),
        ] {
            for (alt, hdg) in (0..40).map(|k| (49_500.0 + 25.0 * k as f64, 330.0 + 0.5 * k as f64)) {
                let mut i = Input {
                    fit: Some(BAZ_FIT),
                    alt_ft: alt,
                    kcas: 800.0 + hdg - 330.0,
                    heading_deg: hdg,
                    gear_down: gear,
                    ils: gear.then_some((10.0, y)),
                    mach: 1.95,
                    g: -9.0,
                    ..input(Jet::F15)
                };
                if let Some(s) = i.steerpoint.as_mut() {
                    (s.number, s.dist_m, s.eta_s) = (30, 999.9 * NM, Some(5999.0));
                }
                i.weapons.hud_mode = mode;
                i.weapons.tti = (mode == 5).then_some(119.0);
                i.target = Some(Target { range_m: 9000.0, closure: -771.7, at: None, aspect: None, ident: None });
                i.dlz = Some(Dlz { max: 30_000.0, min: 5000.0 });
                if mode == 5 {
                    use crate::gps::Lar;
                    let lar = Lar { range: 20_000.0, rmin: 2000.0, rmax: 12_000.0, in_range: false, tmr: Some(5999.0) };
                    i.weapons.gps = Some(GpsCue { pre: true, at: Some((20.0, 40.0)), lar });
                }
                // Climbs and dives: a rung's number passes every row.
                i.horizon.1 += 6.0 * (hdg - 340.0);
                let fr = frame(BAZ, &i, false);
                let boxes: Vec<_> = fr.outer.iter().filter_map(text_box).collect();
                for (a, b) in fr.field.iter().filter_map(text_box) {
                    assert!(a.0.abs().max(b.0.abs()) < BAZ.right - BAZ_FIT.inset - 5.0, "mode {mode}: {a:?} {b:?}");
                    for (c, d) in boxes.iter().filter(|b| b.1.1 > BAZ_FIT.y - BAZ_FIT.half) {
                        let over = a.0 < d.0 && c.0 < b.0 && a.1 < d.1 && c.1 < b.1;
                        assert!(!over, "mode {mode}: a rung's number {a:?} on {c:?}");
                    }
                }
                for (k, (a, b)) in boxes.iter().enumerate() {
                    assert!(BARS.iter().all(|r| b.1 <= r.0 || a.1 >= r.1), "mode {mode}: {a:?} {b:?} on a cross bar");
                    for (c, d) in &boxes[k + 1..] {
                        let over = a.0 < d.0 && c.0 < b.0 && a.1 < d.1 && c.1 < b.1;
                        assert!(!over, "mode {mode}, gear {gear}: {a:?} {b:?} on {c:?} {d:?}");
                    }
                }
                for p in &fr.outer {
                    if let (Prim::Text { text, .. }, Some((a, _))) = (p, text_box(p)) {
                        assert!(!(text.starts_with("TMR") || text == "IN RNG") || a.0 > 20.0, "{text} off the centre");
                    }
                    let pts = match p {
                        Prim::Line { a, b } => vec![*a, *b],
                        _ => text_box(p).map_or(vec![], |(a, b)| vec![a, b, (a.0, b.1), (b.0, a.1)]),
                    };
                    assert!(pts.iter().all(|q| on_glass(*q)), "mode {mode}, gear {gear}: {p:?}");
                }
            }
        }
    }

    #[test]
    fn a_gps_bombs_box_is_held_only_over_the_camera() {
        use crate::gps::Lar;
        let mut i = Input { fit: Some(BAZ_FIT), ..input(Jet::F15) };
        i.weapons.hud_mode = 5;
        let lar = Lar { range: 20_000.0, rmin: 2000.0, rmax: 12_000.0, in_range: false, tmr: None };
        for (at, crossed) in [((0.0, 60.0), false), ((50.0, 60.0), true)] {
            i.weapons.gps = Some(GpsCue { pre: true, at: Some(at), lar });
            let fr = frame(BAZ, &i, false);
            let slanted = |p: &&Prim| matches!(p, Prim::Line { a, b } if a.1 > 30.0 && (a.0 - b.0).abs() > 1.0 && (a.1 - b.1).abs() > 1.0);
            assert_eq!(fr.field.iter().any(|p| slanted(&p)), crossed, "{at:?}");
        }
    }

    #[test]
    fn gear_down_aoa_and_breakaway() {
        let mut i = Input { gear_down: true, aoa_deg: 21.0, ..input(Jet::F15) };
        let t = texts(&frame(FIELD, &i, false).outer).into_iter().map(String::from).collect::<Vec<_>>();
        assert!(t.contains(&"20".to_string()) && t.contains(&"40".to_string()), "the AoA scale: {t:?}");
        i.gear_down = false;
        i.weapons.hud_mode = 2;
        i.target = Some(Target { range_m: 500.0, closure: 0.0, at: None, aspect: None, ident: None });
        i.dlz = Some(Dlz { max: 20_000.0, min: 1_000.0 });
        let fr = frame(FIELD, &i, false);
        let long = fr
            .outer
            .iter()
            .filter(|p| matches!(p, Prim::Line { a, b } if (b.0 - a.0).abs() > 100.0 && (b.1 - a.1).abs() > 100.0))
            .count();
        assert_eq!(long, 2, "the breakaway X inside Rmin");
    }

    #[test]
    fn ils_flight_director_as_fig_1_15() {
        let vert = |ps: &[Prim], x: f64| {
            ps.iter().any(|p| matches!(p, Prim::Line { a, b } if a.0 == x && b.0 == x && (b.1 - a.1) == 24.0))
        };
        let horiz = |ps: &[Prim], y: f64| {
            ps.iter().any(|p| matches!(p, Prim::Line { a, b } if a.1 == y && b.1 == y && (b.0 - a.0) == 24.0))
        };
        let mut hud = RealHud::default();
        let mut i = Input { gear_down: true, ils: Some((-6.0, -5.0)), ..input(Jet::F15) };
        // Below the glide slope, within 0.6°: GSUP, the bank bar on the localizer, no pitch bar yet.
        let fr = hud.frame(FIELD, &i);
        let t = texts(&fr.outer);
        assert!(t.contains(&"3   ILS-N") && t.contains(&"GSUP"), "{t:?}");
        assert!(vert(&fr.field, -6.0) && !horiz(&fr.field, -5.0));
        // At the centre: captured, the pitch bar joins and stays when the jet drifts above.
        i.ils = Some((-6.0, 0.0));
        hud.frame(FIELD, &i);
        i.ils = Some((-6.0, 4.0));
        let fr = hud.frame(FIELD, &i);
        assert!(horiz(&fr.field, 4.0) && !texts(&fr.outer).contains(&"GSDN"));
        // Gear up: NAV, the capture released, the steerpoint's bank bar back (10° right of 333° held at +20°: 40 px).
        i.gear_down = false;
        let fr = hud.frame(FIELD, &i);
        assert!(texts(&fr.outer).contains(&"3   NAV") && vert(&fr.field, 40.0) && !horiz(&fr.field, 4.0));
        i.gear_down = true;
        i.ils = Some((-6.0, 6.0));
        assert!(texts(&hud.frame(FIELD, &i).outer).contains(&"GSDN"), "above the glide slope, not captured");
        // Captured, then more than 0.6° off: released.
        i.ils = Some((-6.0, 0.0));
        hud.frame(FIELD, &i);
        i.ils = Some((-6.0, 9.0));
        assert!(!horiz(&hud.frame(FIELD, &i).field, 9.0));
        i.ils = Some((-6.0, 6.0));
        assert!(texts(&hud.frame(FIELD, &i).outer).contains(&"GSDN"), "a new capture needs the centre");
    }
}
