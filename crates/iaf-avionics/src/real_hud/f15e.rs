//! The F-15E HUD (TO 1F-15E-1 pp. 1-68 to 1-81, figs. 1-22 and 1-23; docs/real-hud.md "F-15E (F-15I Ra'am)"), drawn
//! for the F-15I Ra'am: its aircraft definition's `hud` is "f15e" (the F-15I's own HUD software is open; the F-15E's
//! is used, labelled). Digital windows in place of the F-15A/C's tapes: the boxed calibrated airspeed (window 1) and
//! barometric altitude (13), AoA (2), the weapon count (5), Mach (6), current and allowable g (7) on the left, the
//! steering, range, time and mode windows (17 to 20) on the right; the heading scale on top, the radar altimeter
//! thermometer at the right edge, the bank scale at the bottom (NAV), the flight-path pitch ladder with bent rungs.
//!
//! Places: fig. 1-23 sheet 1 puts every window on a drawn HUD frame. Ours keeps that arrangement as fractions of the
//! cockpit's HUD field from its centre, the rows spread to the game's HUD font (9 px) where the figure's are closer
//! (inferred: the figure is not to scale, and the font is larger against the glass than the real HUD's).

use super::*;
use crate::delivery::Submode;

/// Window places as fractions of the field's half width (x) and half height (y) from its centre, measured on fig.
/// 1-23 sheet 1 and fig. 1-22 (inferred from a schematic drawing; see the module comment).
/// The left column's right edge (windows 1, 2, 5 to 7) and the right column's left edge (13, 14, 17 to 20).
const LEFT_X: f64 = -0.37;
const RIGHT_X: f64 = 0.36;
/// The boxed windows 1 and 13 (their centre row).
const BOX_Y: f64 = -0.38;
/// Windows 5 to 7 and 17 to 20: the first row's baseline.
const LOW_Y: f64 = 0.33;
/// The A-A range scale: its x and its top / bottom.
const RANGE_X: f64 = 0.27;
const RANGE_TOP: f64 = -0.47;
const RANGE_BOTTOM: f64 = 0.33;
/// The radar altimeter thermometer (fig. 1-22): its x, the 1,500 ft top and the zero. The zero is raised from the
/// figure's 0.87 by the least that keeps it on the 3D cockpit's glass, whose lower edge rises toward the sides.
const RALT_X: f64 = 0.92;
const RALT_TOP: f64 = -0.72;
const RALT_ZERO: f64 = 0.79;
/// The bank scale's centre (y) and radius (x fraction).
const BANK_Y: f64 = 0.24;
const BANK_R: f64 = 0.35;
/// The bank pointer's length (inside the scale), and the HUD font's width a character.
const BANK_POINTER: f64 = 6.0;
const CHAR: f64 = 5.0;
/// Windows 8 and 9's rows above and below the velocity vector (inferred), and the margin that keeps them on the field.
const TF_WARN_DY: f64 = 2.0;
const TF_CAUTION_DY: f64 = 3.0;
const TF_WINDOW_INSET: f64 = 30.0;
/// The top of the HUD camera's box, which stands in front of the foot of the combiner in our F-15I cockpit, as a
/// fraction of the field's half height under its centre (measured on a render from the pilot's eye,
/// modern-iaf/tests/_f15i_hud_windows_shot.gd). Every symbol held inside the field stays above it.
const CAMERA_TOP: f64 = 0.80;
/// Rows 9 px apart (the HUD font), its capitals 7 px over the baseline.
const ROW: f64 = 9.0;
const CAPS: f64 = 7.0;
/// The heading scale: 30° (window 12A: "the displayed 30° scale") over this many px either side, 2° ticks, labels
/// every 10° (inferred: widened from the figure's third of the frame so that the two-digit labels stay apart).
const HDG_HALF: f64 = 45.0;
const HDG_WINDOW: f64 = 30.0;
/// The heading scale's line under the field's top, and the command heading's digits under that line: its lowest ink.
const HDG_Y: f64 = 10.0;
const HDG_CMD_DY: f64 = 13.0;
/// The gap the TF box keeps under them.
const HDG_CLEAR: f64 = 2.0;
/// Break X (p. 1-71): dive steeper than 3°, the pull-out on a 4.0 g pull attained in 2 s (ours: one second at the
/// present sink stands for the onset), shown when the recovery ends below 200 ft of radar altitude.
const BREAK_DIVE_DEG: f64 = 3.0;
const BREAK_PULL_G: f64 = 4.0;
const BREAK_ONSET_S: f64 = 1.0;
const BREAK_FLOOR_FT: f64 = 200.0;

fn ladder_style(i: &Input) -> LadderStyle {
    LadderStyle {
        gap: i.deg(1.2),
        len: i.deg(2.4),
        horizon_gap: i.deg(1.2),
        horizon_len: i.deg(5.0),
        tip: i.deg(0.35),
        inner_tips: false,
        bend: true,
        both_labels: true,
        signed: false,
        bottom_band: 0.0,
        top_band: 16.0,
        zenith: Zenith::F15E,
        horizon_tabs: true,
    }
}

/// The test button's raster pattern (TO p. 1-69: an internally generated 18 x 28 test pattern; its content is not
/// given, so a frame with a grid, inferred).
fn test_pattern(p: &mut Vec<Prim>, f: Field) {
    let (w, h) = (f.right - f.left, f.bottom - f.top);
    for k in 0..=7 {
        let x = f.left + w * f64::from(k) / 7.0;
        p.push(line((x, f.top), (x, f.bottom)));
    }
    for k in 0..=6 {
        let y = f.top + h * f64::from(k) / 6.0;
        p.push(line((f.left, y), (f.right, y)));
    }
}

/// The air data computer failed: the pitch ladder and the heading scale (TO p. 3-26), about the waterline (inferred).
fn no_air_data(fr: &mut Frame, f: Field, i: &Input) {
    heading(&mut fr.outer, f, &Input { steerpoint: None, ..i.clone() });
    waterline(&mut fr.field, i.boresight, i.mr(14.0));
    ladder(&mut fr.field, i, i.fpm.unwrap_or(i.boresight), f, ladder_style(i));
}

/// HUD back-up mode (TO pp. 1-81, 1-82): the CC failed, the MPDP drawing. The gear-up format whatever the gear, with
/// the INS's attitude, heading, ground speed, vertical velocity and velocity vector, the radar altitude, the g, the
/// gun cross, the MRM reference circle and the steering to the steerpoint or on the ILS; no angle of attack, airspeed
/// or barometric altitude. The items' places are the normal format's (inferred). The INS failed too: its items go; the
/// air data computer too: the vertical velocity (both inferred).
fn backup(fr: &mut Frame, f: Field, i: &Input) {
    let fit =
        Fit { c: (0.5 * (f.left + f.right), f.centre_y()), hw: 0.5 * (f.right - f.left), hh: 0.5 * (f.bottom - f.top) };
    let (rx, ly) = fit.at(RIGHT_X, LOW_Y);
    let (lx, by) = fit.at(LEFT_X, BOX_Y);
    let mode = i.weapons.hud_mode;
    let ils = i.ils.filter(|_| mode == 0);
    let o = &mut fr.outer;
    let agl = i.agl_ft.map_or("R OFF".into(), |a| format!("R {}", (a / 10.0).round() as i64 * 10));
    o.push(text((rx, by + 3.0), agl, Align::Left));
    o.push(text((lx, ly), format!("{:.1}G", i.g), Align::Right));
    if i.panel.ins_out {
        gun_cross(&mut fr.field, i);
        return;
    }
    heading(o, f, &Input { steerpoint: None, ..i.clone() });
    if !i.panel.adc_out {
        let vv = format!("VV {}", (i.vs_fpm / 100.0).round() as i64 * 100);
        o.push(text((rx, by + 5.0 + ROW + 1.0), vv, Align::Left));
    }
    o.push(text((lx, by + 3.0), format!("G {}", i.ground_kt.round() as i64), Align::Right));
    if let Some(s) = i.steerpoint {
        o.push(text((rx, ly), format!("{} {}", if ils.is_some() { "ILSN" } else { "NAV" }, s.number), Align::Left));
        o.push(text((rx, ly + ROW), format!("N{:.1}", s.dist_m / NM), Align::Left));
    }
    bank_scale(o, &fit, i.roll_deg, None);
    let p = &mut fr.field;
    let (bx, y) = i.boresight;
    let steer = i.steerpoint.map(|s| 2.0 * rel_deg(s.bearing_deg, i.heading_deg).clamp(-20.0, 20.0));
    if let Some(x) = ils.map(|b| b.0).or(steer.filter(|_| mode == 0)) {
        p.push(line((bx + x, y - 12.0), (bx + x, y + 12.0)));
    }
    if let Some((_, d)) = ils {
        p.push(line((bx - 12.0, y + d), (bx + 12.0, y + d)));
    }
    waterline(p, i.boresight, i.mr(14.0));
    gun_cross(p, i);
    if mode == 2
        && let Some((c, r)) = super::mrm_circle(i)
    {
        p.push(Prim::Circle { c, r });
    }
    if let Some(v) = i.fpm {
        marker(p, v, i.mr(6.0), i.mr(8.0), i.mr(5.0));
    }
    ladder(p, i, i.fpm.unwrap_or(i.boresight), f, ladder_style(i));
}

fn gun_cross(p: &mut Vec<Prim>, i: &Input) {
    let (gx, gy) = i.gun_cross;
    let l = i.mr(8.0);
    p.push(line((gx - l, gy), (gx + l, gy)));
    p.push(line((gx, gy - l), (gx, gy + l)));
}

/// The field's centre and half sizes.
struct Fit {
    c: P,
    hw: f64,
    hh: f64,
}

impl Fit {
    fn at(&self, fx: f64, fy: f64) -> P {
        (self.c.0 + fx * self.hw, self.c.1 + fy * self.hh)
    }
}

pub(super) fn frame(f: Field, i: &Input, gs_captured: bool, lost: bool) -> Frame {
    // The velocity vector caged (the laser fire button in NAV / INST, p. 1-69), and while snap-look or look-into-turn
    // shifts the FLIR picture: centred laterally, with the pitch ladder and steering on it, and a ghost vector at the
    // true velocity, held 1.5° inside the field's edge.
    let caged = (i.panel.vv_caged && i.weapons.hud_mode == 0) || i.panel.flir_shift;
    let ghost = i.fpm.filter(|_| caged);
    let held;
    let i = match i.fpm {
        Some(p) if caged => {
            held = Input { fpm: Some((i.boresight.0, p.1)), ..i.clone() };
            &held
        }
        _ => i,
    };
    let mut fr = Frame::default();
    if i.panel.test {
        test_pattern(&mut fr.field, f);
        return fr;
    }
    if i.panel.backup {
        backup(&mut fr, f, i);
        return fr;
    }
    if i.panel.adc_out {
        no_air_data(&mut fr, f, i);
        return fr;
    }
    let w = &i.weapons;
    let mode = w.hud_mode;
    let aa = matches!(mode, 1..=3);
    let ag = matches!(mode, 4..=8);
    let ils = i.ils.filter(|_| mode == 0 && i.gear_down);
    let gps = w.gps.filter(|_| matches!(mode, 5 | 6));
    // The AUTO or LADD delivery's state (a bomb that does not guide itself).
    let computed = |d: &DeliveryCue| matches!(d.submode, Submode::Ccrp | Submode::Ladd);
    let auto = w.delivery.filter(|d| matches!(mode, 5 | 6) && gps.is_none() && computed(d));
    let fit =
        Fit { c: (0.5 * (f.left + f.right), f.centre_y()), hw: 0.5 * (f.right - f.left), hh: 0.5 * (f.bottom - f.top) };
    // The LANTIRN navigation pod's terrain following while its TFR works (`Panel::tf`, the F-16's cues: the pod's).
    // Under TF FAIL only windows 8/9 stay: the box, the carets and the obstacle windows go with the TFR.
    let tf_any = i.panel.tf.as_ref();
    let tf = tf_any.filter(|t| !t.failed());
    let o = &mut fr.outer;
    // The part of the field a held symbol is held in: all of it above the HUD camera.
    let held_in = Field { bottom: fit.at(0.0, CAMERA_TOP).1, ..f };

    // REJ drops the heading scale, the command heading, the pitch ladder and the bank scale, with the TF radar off
    // (TO p. 1-68); in A-A the velocity vector too (p. 1-69).
    let rej = i.panel.rej && tf_any.is_none();
    if !rej {
        heading(o, f, i);
    }
    // Left: window 1 (boxed CAS), 2 (AoA); 5 (rounds / missiles), 6 (Mach, gear up), 7 (g, gear up).
    let (lx, by) = fit.at(LEFT_X, BOX_Y);
    // Outside the TF speed band the airspeed flashes (inferred: as the F-16's scale, research/pods.md §3.3).
    let shown = if tf.is_some_and(|t| t.speed_out) && !f16::flash_on(i.time_s) {
        String::new()
    } else {
        format!("{}", i.kcas.max(0.0).round() as i64)
    };
    boxed(o, lx - 30.0, by, lx, &shown, Align::Right);
    // C, calibrated (fig. 1-22).
    o.push(text((lx - 32.0, by + 3.0), "C", Align::Right));
    o.push(text((lx, by + 5.0 + ROW + 1.0), format!("α {:.1}", i.aoa_deg), Align::Right));
    // Under it: window 2A, the true or ground speed the UFC's DATA 1 selects; the command ground speed while DATA 2
    // selects CG (TO p. 1-63); 3, the left turn obstacle; 4, IN CMD.
    let mut under = Vec::new();
    match i.speed_src {
        1 => under.push(format!("T {}", (i.tas_ms * 3600.0 / 1852.0).round() as i64)),
        2 => under.push(format!("G {}", i.ground_kt.round() as i64)),
        _ => {}
    }
    if let Some(cg) = i.cg_kt {
        under.push(format!("CG {}", cg.round() as i64));
    }
    if tf.is_some_and(|t| t.obst_left) {
        under.push("OBST".into());
    }
    if i.panel.in_cmd {
        under.push("IN CMD".into());
    }
    for (k, t) in under.into_iter().enumerate() {
        o.push(text((lx, by + 5.0 + (k + 2) as f64 * ROW + 1.0), t, Align::Right));
    }
    let (_, ly) = fit.at(0.0, LOW_Y);
    let mut rows = Vec::new();
    match mode {
        1 => rows.push(format!("S{}{}", w.srm, letter(&w.name))),
        2 => rows.push(format!("M{}{}", w.mrm, letter(&w.name))),
        3 | 4 => rows.push(format!("{}", w.selected)),
        _ => {}
    }
    if !i.gear_down {
        rows.push(format!("{:.3}", i.mach));
        // Current g / maximum allowable g (window 7): the OWS's allowable g (iaf_flight::ows, hud.gd `g_limit`), the
        // jet's own limit without the OWS.
        rows.push(format!("{:.1}  {:.1}G", i.g, i.g_limit));
        // The target Mach (window 7), "displayed only in the visual ident (VI) mode" (TO "HUD Window 7"): its speed
        // over the own speed of sound (the own altitude's; inferred), a row under the g (its legend inferred).
        if let Some(v) = i.vi_speed_ms.filter(|_| i.mach > 0.01 && i.tas_ms > 1.0) {
            rows.push(format!("{:.2} TGT", v * i.mach / i.tas_ms));
        }
    }
    let rec_row = rows.len().max(3);
    for (k, t) in rows.into_iter().enumerate() {
        o.push(text((lx, ly + k as f64 * ROW), t, Align::Right));
    }
    // The HUD's recording cue: the clock time at the lower left (TO p. 1-133), under windows 5 to 7.
    if let Some(t) = i.panel.rec_s {
        let t = t.rem_euclid(86_400.0) as i64;
        let clock = format!("{:02}:{:02}:{:02}", t / 3600, t / 60 % 60, t % 60);
        o.push(text((lx, ly + rec_row as f64 * ROW), clock, Align::Right));
    }

    // Right: window 13 (boxed baro altitude, to 10 ft), 14 (vertical velocity: NAV, gear down), 14A (radar altitude,
    // outside A-A, unless the UFC's DATA 1 turns it off); 17 to 20.
    let (rx, _) = fit.at(RIGHT_X, 0.0);
    boxed(o, rx + 4.0, by, rx + 38.0, &format!("{}", (i.alt_ft / 10.0).round() as i64 * 10), Align::Right);
    // Its source letter left of the box (fig. 1-22): B, barometric (R, radar: a UFC selection; the radar altitude is
    // window 14A).
    o.push(text((rx + 2.0, by + 3.0), "B", Align::Right));
    let mut ry = by + 5.0 + ROW + 1.0;
    if mode == 0 && i.gear_down {
        o.push(text((rx, ry), format!("VV {}", (i.vs_fpm / 100.0).round() as i64 * 100), Align::Left));
        ry += ROW;
    }
    // Window 14 outside NAV with the gear down: SNIFF or FLOOD while the radar is in it (TO "HUD Window 14").
    if let Some(c) = i.radar_cue.as_ref().filter(|_| !(mode == 0 && i.gear_down)) {
        o.push(text((rx, ry), c.clone(), Align::Left));
        ry += ROW;
    }
    if let Some(agl) = i.agl_ft.filter(|_| !aa && !i.ralt_off) {
        o.push(text((rx, ry), format!("R {}", (agl / 10.0).round() as i64 * 10), Align::Left));
    }
    // Over window 17: 15, the right turn obstacle; 16, the INS alignment's titling (fig. 1-23 sheet 1; TO p. 1-126,
    // note 12: GC NO TAXI, GC 15.9, GC OK, NAV DEGD …).
    if tf.is_some_and(|t| t.obst_right) {
        o.push(text((rx, ly - 2.0 * ROW), "OBST", Align::Left));
    }
    if !i.panel.ins_title.is_empty() {
        o.push(text((rx, ly - ROW), i.panel.ins_title.clone(), Align::Left));
    }
    let mut right = Vec::new();
    // 17: the steering mode and destination (NAV, also the A-G default: note 14).
    if let Some(s) = i.steerpoint.filter(|_| !aa) {
        right.push(format!("{} {}", if ils.is_some() { "ILSN" } else { "NAV" }, s.number));
    }
    // 18: range with its source letter.
    match (aa, i.target, i.steerpoint) {
        (true, Some(t), _) => right.push(format!("R{:.1}", t.range_m / NM)),
        // G, the A-G designated range (p. 1-80).
        (false, Some(t), _) if ag && t.range_m > 0.0 => right.push(format!("G{:.1}", t.range_m / NM)),
        (false, _, Some(s)) => right.push(format!("N{:.1}", s.dist_m / NM)),
        _ => {}
    }
    // 19: in A-A the MRM's time to go (`mrm_window`); else the time to go (NAV h:mm:ss), to release (the delayed
    // CDIP), to impact (a released GPS bomb).
    if aa {
        right.push(mrm_window(i, lost));
    } else if let Some(t) = w.tti {
        right.push(format!("{} TIMPCT", mmss(t)));
    } else if let Some(d) = w.delay.filter(|_| matches!(mode, 5 | 6) && gps.is_none()) {
        right.push(format!("{} TREL", mmss(d.ttg)));
    } else if let Some(t) = auto.and_then(|d| d.ttr).filter(|t| *t >= 0.0) {
        right.push(format!("{} TREL", mmss(t)));
    } else if let Some(t) = i.steerpoint.filter(|_| mode == 0).and_then(|s| s.eta_s) {
        let t = t.clamp(0.0, 359_999.0).round() as i64;
        right.push(format!("{:02}:{:02}:{:02}", t / 3600, t / 60 % 60, t % 60));
    }
    // A GPS bomb's range cue (`IN RNG` / `TMR m:ss`, ours: the F-16's, under the staple there): a row of its own under
    // window 19, clear of the other windows (inferred). Where window 20 says GUIDED (Modern IAF), its mode PRE / VIS
    // stands before it.
    if let Some(g) = gps {
        let mode = if g.pre { "PRE" } else { "VIS" };
        let cue = gps_cue(&g.lar);
        right.extend(if w.guided { Some(cue.map_or(mode.to_string(), |c| format!("{mode} {c}"))) } else { cue });
    }
    // 20: the target's aspect (A-A), the A-G delivery mode and the height-above-target sensor.
    if aa && let Some(a) = i.target.and_then(|t| t.aspect) {
        right.push(aspect(a));
    } else if ag {
        let m = match mode {
            4 => "GUN",
            5 | 6 if w.guided => "GUIDED",
            5 | 6 => gps.map_or_else(
                || w.delivery.map_or("CDIP", |d| d.submode.f15e_name()),
                |g| if g.pre { "PRE" } else { "VIS" },
            ),
            7 => "GUIDED",
            _ => "",
        };
        if !m.is_empty() {
            let hat = match w.hat.as_str() {
                "" if i.agl_ft.is_some() => "RALT",
                "" => "BARO",
                s => s,
            };
            right.push(format!("{m:<7}{hat}"));
        }
    }
    // 21: TRNG while the PACS is in a training mode, in every master mode (TO "HUD Window 21"), under window 20.
    let trng_row = right.len().max(4);
    for (k, t) in right.into_iter().enumerate() {
        o.push(text((rx, ly + k as f64 * ROW), t, Align::Left));
    }
    if i.panel.trng {
        o.push(text((rx, ly + trng_row as f64 * ROW), "TRNG", Align::Left));
    }
    // The radar altimeter thermometer (NAV and A-G, a valid radar altitude up to its 1,500 ft top: ours, above it the
    // full bar would say nothing).
    if !aa && let Some(agl) = i.agl_ft.filter(|a| *a <= 1500.0) {
        thermometer(o, &fit, agl);
    }
    // The A-A range scale (windows 10, 11, 12) on the target with a launch zone; the GPS bomb's LAR in its place.
    let (sx, top) = fit.at(RANGE_X, RANGE_TOP);
    let (_, bottom) = fit.at(RANGE_X, RANGE_BOTTOM);
    let (sy, half) = (0.5 * (top + bottom), 0.5 * (bottom - top));
    if aa && let (Some(t), Some(z)) = (i.target, i.dlz) {
        let top_nm = dlz_scale(o, sx, sy, half, t, z);
        o.push(text((sx + 3.0, sy + 3.0), format!("{}", (top_nm / 2.0) as i64), Align::Left));
    }
    // The bank scale in NAV, and in terrain following with NAV or A/G (p. 1-70).
    if (mode == 0 || (ag && tf.is_some())) && !i.gear_down && !rej {
        bank_scale(o, &fit, i.roll_deg, tf.map(|t| t.bank_limit_deg));
    }

    // The field.
    let p = &mut fr.field;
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
        let x = bx + 2.0 * err;
        p.push(line((x, by - 12.0), (x, by + 12.0)));
    }
    // The aircraft waterline symbol: NAV and the A-A missile modes (fig. 1-23 sheet 6).
    if matches!(mode, 0..=2) {
        waterline(p, i.boresight, i.mr(14.0));
    }
    // The gun cross with Master Arm on (p. 1-71).
    if mode > 0 {
        gun_cross(p, i);
    }
    if i.panel.ins_out && !rej {
        ladder(p, i, i.boresight, f, ladder_style(i));
    }
    if let Some(fpm) = i.fpm {
        if !rej {
            ladder(p, i, fpm, f, ladder_style(i));
        }
        // The caged vector flashes (p. 1-69).
        if !caged || f16::flash_on(i.time_s) {
            marker(p, fpm, i.mr(6.0), i.mr(8.0), i.mr(5.0));
        }
        if let Some(t) = tf {
            // The pitch command (p. 1-102): the box in manual TF, a bar in automatic TF, held whole (inferred: the TO
            // gives no rule at the field's edge): above the HUD camera, inside the sides, and under the heading scale,
            // which wins over a velocity vector that high.
            let h = i.mr(f16::TF_BOX_MR);
            let half_w = if t.auto { 2.0 * h } else { h };
            let at = (fpm.0.clamp(f.left + half_w, f.right - half_w), fpm.1);
            let above = |y: f64| (at.1 - y) / i.deg(1.0);
            let lowest = above(held_in.bottom - h);
            let highest = above(f.top + HDG_Y + HDG_CMD_DY + HDG_CLEAR + h);
            let t = TfCue { above_deg: t.above_deg.max(lowest).min(highest), ..t.clone() };
            if t.auto {
                let (c, h) = f16::tf_box(&mut Vec::new(), i, f, at, &t);
                p.push(line((c.0 - 2.0 * h, c.1), (c.0 + 2.0 * h, c.1)));
            } else {
                f16::tf_box(p, i, f, at, &t);
            }
        }
    }
    if let Some(at) = ghost {
        let (at, _) = within(held_in, i.deg(1.5)).clamp_from(i.boresight, at);
        super::dashed_marker(p, at, i.mr(6.0), i.mr(8.0), i.mr(5.0));
    }
    // Windows 8 (the TF warnings: the fly-up) above and 9 (its cautions) below the velocity vector, which they follow
    // (p. 1-72), held inside the field above the HUD camera.
    if let Some(t) = tf_any {
        let (x, y) = held_in.inset(TF_WINDOW_INSET).clamp_from(i.boresight, i.fpm.unwrap_or(i.boresight)).0;
        // Held on the field vertically too (inferred: the TO gives no rule): on its top or bottom edge, and on the other
        // side of the velocity vector once that edge would put them on its symbol.
        let above = (y - TF_WARN_DY * ROW).max(f.top + CAPS);
        let cautions = [t.limit.then_some("LIMIT"), t.no_ter.then_some("NO TER")];
        let cautions = cautions.into_iter().flatten().collect::<Vec<_>>().join(" ");
        // Low on the HUD they also stay over the bank scale, where that scale shows (inferred), the warning a row over
        // the cautions.
        let banked = (mode == 0 || ag) && !i.gear_down;
        let lowest = |s: &str| {
            let scale = if banked { over_bank_scale(&fit, x, s) } else { f64::MAX };
            held_in.bottom.min(scale)
        };
        let low = lowest(&cautions);
        let below = (y + TF_CAUTION_DY * ROW).min(low);
        let caution = if below - CAPS > y + i.mr(6.0) { below } else { (y - i.mr(11.0) - 1.0).min(low) };
        let above = match t.fly_up {
            Some(s) => above.min(if cautions.is_empty() { lowest(s) } else { lowest(s).min(caution - ROW) }),
            None => above,
        };
        let warn = if above < y - i.mr(11.0) { above } else { y + i.mr(6.0) + CAPS + 1.0 };
        if let Some(s) = t.fly_up
            && f16::flash_on(i.time_s)
        {
            p.push(text((x, warn), s, Align::Centre));
        }
        if !cautions.is_empty() {
            p.push(text((x, caution), cautions, Align::Centre));
        }
    }
    // The target designator box: the radar's target (A-A), the designated ground point (A-G; a GPS bomb draws its own).
    if (aa || (ag && gps.is_none()))
        && let Some(t) = i.target
        && let Some(at) = t.at.filter(|a| f.contains(*a))
    {
        let h = i.mr(15.0);
        p.extend(box_poly(at.0 - h, at.1 - h, at.0 + h, at.1 + h));
    }
    match mode {
        1 | 2 => {
            let (c, r) = super::mrm_circle(i).unwrap_or_default();
            p.push(Prim::Circle { c, r });
            if mode == 2
                && let Some(s) = w.steering
            {
                let (q, _) = within(held_in, i.mr(3.0)).clamp_from(c, s);
                p.push(Prim::Dot { c: q, r: i.mr(3.0) });
            }
            if mode == 1
                && let Some(s) = w.seeker
            {
                p.push(Prim::Circle { c: s, r: i.mr(6.0) });
            }
            if w.shoot {
                p.push(text((c.0, c.1 + r + 10.0), "SHOOT", Align::Centre));
            }
        }
        3 => {
            if let Some(c) = w.lcos {
                f15::lcos(p, i, c);
            }
        }
        5 | 6 if gps.is_some() => gps_cues(p, o, i, (f, held_in), (sx, sy, half), i.mr(4.0), false),
        4..=6 => {
            // The reticle's place (p. 1-71): the impact point (CDIP, the gun), the velocity vector (AUTO, LADD), or the
            // pilot's depression under the gun cross (DIRECT, MANUAL), held on the field (inferred).
            let dv = w.delivery.filter(|_| mode != 4);
            let at = match dv.map(|d| d.submode) {
                Some(Submode::Ccrp | Submode::Ladd) => i.fpm,
                Some(Submode::Direct | Submode::Man) => dv.and_then(|d| d.man_mr).map(|mr| {
                    let c = add(i.gun_cross, (0.0, i.mr(mr)));
                    within(held_in, i.mr(25.0)).clamp_from(i.gun_cross, c).0
                }),
                _ => w.pipper,
            };
            // AUTO (inferred: the F-16's CCRP cues): the TD box on the target and the azimuth steering line.
            if let Some(t) = auto.and_then(|d| d.td) {
                let (q, outside) = f.clamp_from(i.boresight, t);
                if !outside && i.target.is_none() {
                    let h = i.mr(15.0);
                    p.extend(box_poly(q.0 - h, q.1 - h, q.0 + h, q.1 + h));
                }
                f16::steering_line(p, i, f, t);
            }
            // LADD (inferred: the F-16's): the pull-up's cues and the climb's bar.
            if let Some(d) = auto.filter(|d| d.submode == Submode::Ladd) {
                f16::loft_cues(p, i, f, d);
            }
            if let Some(c) = at {
                reticle(p, i, c);
                if w.ag_ranged
                    && let Some(t) = i.target
                {
                    range_bar(p, i, c, t.range_m / FT);
                }
            }
            if let Some(t) = w.delay.and_then(|d| d.target) {
                diamond(p, t, i.mr(5.0));
            }
        }
        // An EO guided weapon: the reticle on the weapon's boresight (p. 1-71).
        7 => reticle(p, i, i.boresight),
        _ => {}
    }
    if ag && break_x(i) {
        p.push(line((f.left + 10.0, f.top + 20.0), (f.right - 10.0, f.bottom - 10.0)));
        p.push(line((f.left + 10.0, f.bottom - 10.0), (f.right - 10.0, f.top + 20.0)));
    }
    fr
}

/// The lowest baseline at which the legend `s`, centred on `x`, is over the bank scale's pointer at any bank.
fn over_bank_scale(fit: &Fit, x: f64, s: &str) -> f64 {
    let (cx, cy) = fit.at(0.0, BANK_Y);
    let r = BANK_R * fit.hw - BANK_POINTER;
    let dx = (x - cx).abs() + 0.5 * CHAR * s.len() as f64;
    // The scale ends at 60° of bank: no lower than half its radius.
    cy + (r * r - dx * dx).max(0.25 * r * r).sqrt() - 1.0
}

/// The field `d` in from all four edges: where a symbol's centre stays for the whole of it to show.
fn within(f: Field, d: f64) -> Field {
    Field { top: f.top + d, bottom: f.bottom - d, ..f.inset(d) }
}

/// Window 19 in the A/A modes (TO 1F-15E-1 "HUD Window 19"; fig. 1-23 sheet 4 `35 SEC` and `LOST`, in all four
/// A/A master modes): `LOST` for 15 s once an MRM in flight can no longer reach its target (`lost`), else the time to
/// go of the MRM in flight flashing, else in MRM the selected MRM's predicted time of flight, steady, while the radar's
/// target is between Rmax and Rmin. Empty otherwise: the row stays, so window 20 keeps its place.
fn mrm_window(i: &Input, lost: bool) -> String {
    let w = &i.weapons;
    let sec = |t: f64| format!("{:>2} SEC", t.clamp(0.0, 99.0).ceil() as i64);
    if lost {
        return "LOST".into();
    }
    if let Some(t) = w.mrm_tgo {
        return if f16::flash_on(i.time_s) { sec(t) } else { String::new() };
    }
    match (w.mrm_tof, i.target, i.dlz) {
        (Some(t), Some(tg), Some(z)) if w.hud_mode == 2 && (z.min..=z.max).contains(&tg.range_m) => sec(t),
        _ => String::new(),
    }
}

/// Text in a box `x0`..`x1` centred on `y`, aligned to the box's inner edge.
fn boxed(p: &mut Vec<Prim>, x0: f64, y: f64, x1: f64, t: &str, align: Align) {
    p.extend(box_poly(x0, y - 5.0, x1, y + 5.0));
    let x = if align == Align::Right { x1 - 2.0 } else { x0 + 2.0 };
    p.push(text((x, y + 3.0), t, align));
}

/// The missile count's type letter (window 5): A for the AIM-120A, F / M for the AIM-7F / M, J / P / L / M for the
/// AIM-9s; P for the Python 5 (inferred: the F-15E's manual lists no Python; the user approved the letter, 22 Dec 2026);
/// none for the AIM-9X.
fn letter(name: &str) -> &'static str {
    match name {
        "AMRAAM" => "A",
        "AIM-7F" => "F",
        "AIM-7M" => "M",
        "AIM-9L" => "L",
        "AIM-9M" => "M",
        "PYTH-5" => "P",
        _ => "",
    }
}

/// The target aspect (window 20): tens of degrees from its tail and the side toward us ("17L"), T at the tail, H on
/// the nose.
fn aspect(a: f64) -> String {
    let tens = (a.abs().to_degrees() / 10.0).round() as i64;
    match tens {
        0 => "T".into(),
        18 => "H".into(),
        _ => format!("{tens:02}{}", if a > 0.0 { "L" } else { "R" }),
    }
}

/// Minutes and seconds ("1:15").
fn mmss(t: f64) -> String {
    let t = t.clamp(0.0, 5999.0).ceil() as i64;
    format!("{}:{:02}", t / 60, t % 60)
}

/// The heading scale (p. 1-70): it moves against a fixed caret, two-digit labels in tens of degrees, 2° ticks; the
/// command heading marker (the steerpoint's bearing) on it, held at its end with the bearing's digits (window 12A)
/// when outside.
fn heading(p: &mut Vec<Prim>, f: Field, i: &Input) {
    let y = f.top + HDG_Y;
    let k = 2.0 * HDG_HALF / HDG_WINDOW;
    p.push(line((-HDG_HALF, y), (HDG_HALF, y)));
    let hdg = i.heading_deg;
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
    if let Some(s) = i.steerpoint {
        let d = rel_deg(s.bearing_deg, hdg);
        let x = (d * k).clamp(-HDG_HALF, HDG_HALF);
        for dx in [-1.0, 1.0] {
            p.push(line((x + dx, y + 1.0), (x + dx, y + 5.0)));
        }
        if (d * k).abs() > HDG_HALF {
            let b = (s.bearing_deg.round() as i64).rem_euclid(360);
            p.push(text((x, y + HDG_CMD_DY), format!("{b:03}"), Align::Centre));
        }
    }
}

/// The radar altimeter thermometer (fig. 1-22): 0 to 500 ft with 100 ft ticks over the lower part, 500 to 1,500 ft
/// with 250 ft ticks compressed above, labels 5, 10, 15 (hundreds of feet) left of the ticks; the bar filled up from
/// the zero foot to the radar altitude.
fn thermometer(p: &mut Vec<Prim>, fit: &Fit, agl: f64) {
    let (x, top) = fit.at(RALT_X, RALT_TOP);
    let (_, zero) = fit.at(RALT_X, RALT_ZERO);
    // 500 ft at 64 % of the way up (the figure: 290 of its 452 units).
    let mid = zero - 0.64 * (zero - top);
    let y = |ft: f64| {
        if ft <= 500.0 {
            zero - (zero - mid) * ft / 500.0
        } else {
            mid - (mid - top) * (ft.min(1500.0) - 500.0) / 1000.0
        }
    };
    p.push(line((x, zero), (x, top)));
    p.push(line((x - 4.0, zero), (x + 2.0, zero)));
    for ft in [100.0, 200.0, 300.0, 400.0, 500.0, 750.0, 1000.0, 1250.0, 1500.0] {
        let t = y(ft);
        p.push(line((x - 3.0, t), (x, t)));
        if (ft as i64) % 500 == 0 {
            p.push(text((x - 5.0, t + 3.0), format!("{}", ft as i64 / 100), Align::Right));
        }
    }
    let v = y(agl.max(0.0));
    for dx in [0.8, 1.6, 2.4] {
        p.push(line((x + dx, zero), (x + dx, v)));
    }
}

/// The bank angle scale (p. 1-70) at the bottom: ticks at 0, 10, 20, 30, 45 and 60° either side, 0° and 45° double
/// width, 30° and 60° double length; the pointer at the bank (inferred: the F-16's lower roll scale's sense).
fn bank_scale(p: &mut Vec<Prim>, fit: &Fit, roll: f64, limit: Option<f64>) {
    let (cx, cy) = fit.at(0.0, BANK_Y);
    let r = BANK_R * fit.hw;
    let at = |deg: f64, rr: f64| {
        let a = deg.to_radians();
        (cx - rr * a.sin(), cy + rr * a.cos())
    };
    for d in [0.0, 10.0, 20.0, 30.0, 45.0, 60.0] {
        let sides: &[f64] = if d == 0.0 { &[1.0] } else { &[-1.0, 1.0] };
        for s in sides {
            let deg = s * d;
            let len = if d == 30.0 || d == 60.0 { 6.0 } else { 3.0 };
            p.push(line(at(deg, r), at(deg, r + len)));
            if d == 0.0 || d == 45.0 {
                p.push(line(at(deg + 1.2, r), at(deg + 1.2, r + len)));
            }
        }
    }
    let b = roll.clamp(-60.0, 60.0);
    p.push(line(at(b, r - BANK_POINTER), at(b, r)));
    // The terrain following bank limit carets, outside the ticks, pointing in (p. 1-70).
    for s in limit.into_iter().flat_map(|l| [-l, l]) {
        p.push(line(at(s - 3.0, r + 11.0), at(s, r + 7.0)));
        p.push(line(at(s, r + 7.0), at(s + 3.0, r + 11.0)));
    }
}

/// The A-G reticle (p. 1-71): a 50 mil circle and a 2 mil pipper.
fn reticle(p: &mut Vec<Prim>, i: &Input, c: P) {
    p.push(Prim::Circle { c, r: i.mr(25.0) });
    p.push(Prim::Dot { c, r: i.mr(1.0).max(0.8) });
}

/// The reticle range bar (p. 1-71): the slant range round the inside of the 50 mil circle, clockwise from 12 o'clock,
/// a revolution 12,000 ft, to 23,000 ft; the index a tick at its end, the second revolution inside the first.
fn range_bar(p: &mut Vec<Prim>, i: &Input, c: P, range_ft: f64) {
    let turns = range_ft.clamp(0.0, 23_000.0) / 12_000.0;
    let (r, frac) = if turns > 1.0 { (i.mr(19.0), turns - 1.0) } else { (i.mr(22.0), turns) };
    p.push(Prim::Arc { c, r, from: 0.0, sweep: std::f64::consts::TAU * frac });
    let a = std::f64::consts::TAU * frac;
    let at = |rr: f64| (c.0 + rr * a.sin(), c.1 - rr * a.cos());
    p.push(line(at(r - i.mr(3.0)), at(r + i.mr(3.0))));
}

/// Break X (p. 1-71): diving more than 3° with a radar altitude, and the pull-out (a 4 g pull; `BREAK_ONSET_S`) ends
/// below 200 ft.
fn break_x(i: &Input) -> bool {
    let Some(agl) = i.agl_ft else { return false };
    if i.tas_ms <= 0.0 || i.gear_down {
        return false;
    }
    let sink = -i.vs_fpm * FT / 60.0;
    let dive = (sink / i.tas_ms).clamp(-1.0, 1.0).asin();
    if dive.to_degrees() <= BREAK_DIVE_DEG {
        return false;
    }
    let radius = i.tas_ms * i.tas_ms / (9.80665 * (BREAK_PULL_G - 1.0));
    let loss_ft = (sink * BREAK_ONSET_S + radius * (1.0 - dive.cos())) / FT;
    agl - loss_ft < BREAK_FLOOR_FT
}

#[cfg(test)]
mod tests {
    use super::super::tests::{FIELD, input, texts};
    use super::*;
    use crate::missile::Dlz;

    fn nav() -> Input {
        input(Jet::F15E)
    }

    #[test]
    fn nav_windows_as_fig_1_23() {
        let fr = frame(FIELD, &nav(), false, false);
        let t = texts(&fr.outer);
        for want in ["C", "352", "B", "10450", "α 0.0", "0.850", "2.3  8.1G", "NAV 3", "N12.0", "00:05:23", "33", "34"]
        {
            assert!(t.contains(&want), "{want} in {t:?}");
        }
        // Gear down: no Mach / g, the vertical velocity.
        let i = Input { gear_down: true, vs_fpm: -720.0, ..nav() };
        let t = texts(&frame(FIELD, &i, false, false).outer).into_iter().map(String::from).collect::<Vec<_>>();
        assert!(t.contains(&"VV -700".to_string()) && !t.iter().any(|s| s.ends_with('G')), "{t:?}");
    }

    #[test]
    fn cg_under_the_aoa() {
        assert!(!texts(&frame(FIELD, &nav(), false, false).outer).iter().any(|t| t.starts_with("CG")));
        let fr = frame(FIELD, &Input { cg_kt: Some(412.4), ..nav() }, false, false);
        assert!(texts(&fr.outer).contains(&"CG 412"), "{:?}", texts(&fr.outer));
    }

    /// The APG-70's cues: window 14's SNIFF out of NAV with the gear down, window 7's target Mach in VI.
    #[test]
    fn sniff_and_vi_windows() {
        let i = Input { radar_cue: Some("SNIFF".into()), vi_speed_ms: Some(0.4 * nav().tas_ms), ..nav() };
        let fr = frame(FIELD, &i, false, false);
        let t = texts(&fr.outer);
        assert!(t.contains(&"SNIFF") && t.contains(&"0.34 TGT"), "{t:?}");
        let i = Input { gear_down: true, ..i };
        let fr = frame(FIELD, &i, false, false);
        let t = texts(&fr.outer);
        assert!(!t.contains(&"SNIFF") && !t.iter().any(|s| s.ends_with("TGT")), "{t:?}");
    }

    /// A GPS bomb's range cue is a row of the right column under window 19, clear of the LAR staple and range text;
    /// with a bomb in flight both the time to impact and the cue.
    #[test]
    fn gps_range_cue_in_window_19() {
        use crate::gps::Lar;
        let mut i = nav();
        i.weapons.hud_mode = 5;
        let lar = Lar { range: 8000.0, rmin: 2000.0, rmax: 12_000.0, in_range: true, tmr: None };
        i.weapons.gps = Some(GpsCue { pre: true, at: Some((20.0, 40.0)), lar });
        i.weapons.guided = true;
        let fr = frame(FIELD, &i, false, false);
        let at = |s: &str| {
            fr.outer.iter().find_map(|p| match p {
                Prim::Text { at, text, align, .. } if text.starts_with(s) => Some((*at, *align)),
                _ => None,
            })
        };
        let (cue, range) = (at("PRE IN RNG").expect("PRE IN RNG"), at("N12.0").expect("N12.0"));
        assert_eq!((cue.0.0, cue.1), (range.0.0, Align::Left), "{cue:?} {range:?}");
        assert!(cue.0.1 > range.0.1, "under window 18");
        i.weapons.tti = Some(188.0);
        let t = texts(&frame(FIELD, &i, false, false).outer).into_iter().map(String::from).collect::<Vec<_>>();
        assert!(t.contains(&"PRE IN RNG".to_string()) && t.iter().any(|s| s.ends_with("TIMPCT")), "{t:?}");
    }

    /// The fly-up's legend stays on the field and off the velocity vector's symbol with the vector at the field's top.
    #[test]
    fn tf_warning_stays_in_the_field_with_the_vector_high() {
        let mut i = nav();
        i.time_s = 0.0;
        for y in [-70.0, -66.0, -60.0, -50.0, -40.0, 0.0] {
            i.fpm = Some((0.0, y));
            i.panel.tf = Some(TfCue { fly_up: Some("FLY UP"), ..TfCue::default() });
            let fr = frame(FIELD, &i, false, false);
            let at = fr
                .field
                .iter()
                .find_map(|p| match p {
                    Prim::Text { at, text, .. } if text == "FLY UP" => Some(*at),
                    _ => None,
                })
                .expect("the warning");
            assert!(at.1 - CAPS >= FIELD.top, "{y}: {at:?}");
            assert!(at.1 < y - i.mr(11.0) || at.1 - CAPS > y + i.mr(6.0), "{y}: {at:?} on the symbol");
        }
    }

    /// TF FAIL: its legend alone; the TF box, carets and obstacle windows are gone with the TFR.
    #[test]
    fn tf_fail_shows_its_legend_alone() {
        let mut i = nav();
        i.time_s = 0.0;
        i.panel.tf = None;
        let off = frame(FIELD, &i, false, false);
        i.panel.tf = Some(TfCue { fly_up: Some("TF FAIL"), ..TfCue::default() });
        let fr = frame(FIELD, &i, false, false);
        assert!(texts(&fr.field).contains(&"TF FAIL"), "{:?}", texts(&fr.field));
        assert_eq!(fr.field.len(), off.field.len() + 1);
        assert_eq!(fr.outer.len(), off.outer.len());
    }

    /// The HUD control panel: REJ takes the heading scale, ladder and bank scale with the TF radar off; the test
    /// button the raster pattern alone; back-up the attitude and radar altitude, gear down too.
    #[test]
    fn hud_control_panel() {
        let mut i = nav();
        i.panel.tf = None;
        let norm = frame(FIELD, &i, false, false);
        i.panel.rej = true;
        let rej = frame(FIELD, &i, false, false);
        assert!(rej.outer.len() < norm.outer.len() && rej.field.len() < norm.field.len());
        i.panel.tf = Some(TfCue::default());
        assert!(frame(FIELD, &i, false, false).outer.len() > rej.outer.len(), "the TF radar keeps them");
        i.panel.test = true;
        assert!(texts(&frame(FIELD, &i, false, false).field).is_empty());
        (i.panel.test, i.panel.backup, i.gear_down, i.agl_ft) = (false, true, true, Some(1234.0));
        let b = frame(FIELD, &i, false, false);
        assert!(texts(&b.outer).contains(&"R 1230"), "{:?}", texts(&b.outer));
        for s in ["VV 0", "G 420"] {
            assert!(texts(&b.outer).iter().any(|t| t.starts_with(&s[..2])), "{s}: {:?}", texts(&b.outer));
        }
        assert!(b.outer.len() < norm.outer.len() && !b.field.is_empty());
        assert!(!texts(&b.outer).iter().any(|t| t.starts_with('α')), "no angle of attack");
        (i.panel.adc_out, i.panel.ins_out) = (true, false);
        let b = frame(FIELD, &i, false, false);
        assert!(!texts(&b.outer).iter().any(|t| t.starts_with("VV")), "no air data computer either");
        (i.panel.adc_out, i.panel.ins_out) = (false, true);
        let b = frame(FIELD, &i, false, false);
        assert_eq!(texts(&b.outer).len(), 2, "the radar altitude and the g: {:?}", texts(&b.outer));
        assert!(texts(&b.field).is_empty(), "no ladder");
        i.panel.ins_out = false;
        // The air data computer failed: the ladder and the heading scale; the INS failed: no velocity vector.
        (i.panel.backup, i.panel.rej, i.panel.adc_out) = (false, false, true);
        let a = frame(FIELD, &i, false, false);
        assert!(texts(&a.outer).iter().all(|t| t.len() == 2) && !a.field.is_empty(), "{:?}", texts(&a.outer));
        (i.panel.adc_out, i.panel.ins_out) = (false, true);
        i.fpm = None;
        assert!(!texts(&frame(FIELD, &i, false, false).field).is_empty(), "the ladder on the AHRS's attitude");
    }

    /// Window 21: TRNG under window 20's row in NAV too.
    #[test]
    fn trng_in_window_21() {
        let mut i = nav();
        let plain = frame(FIELD, &i, false, false);
        i.panel.trng = true;
        let fr = frame(FIELD, &i, false, false);
        assert!(texts(&fr.outer).contains(&"TRNG") && fr.outer.len() == plain.outer.len() + 1);
    }

    /// LIMIT / NO TER stay on the field and off the velocity vector's symbol at high angles of attack.
    #[test]
    fn tf_cautions_stay_in_the_field_at_high_aoa() {
        let mut i = nav();
        for y in [0.0, 20.0, 44.0, 50.0, 60.0, 68.0, 70.0, 90.0] {
            i.fpm = Some((0.0, y));
            i.panel.tf = Some(TfCue { limit: true, no_ter: true, ..TfCue::default() });
            let fr = frame(FIELD, &i, false, false);
            let at = fr
                .field
                .iter()
                .find_map(|p| match p {
                    Prim::Text { at, text, .. } if text == "LIMIT NO TER" => Some(*at),
                    _ => None,
                })
                .expect("the cautions");
            let vv = y.min(camera_top());
            assert!(at.1 <= camera_top() && at.1 - CAPS >= FIELD.top, "{y}: {at:?}");
            assert!(at.1 - CAPS > vv + i.mr(6.0) || at.1 <= vv - i.mr(11.0), "{y}: {at:?} on the symbol");
        }
    }

    fn camera_top() -> f64 {
        let hh = 0.5 * (FIELD.bottom - FIELD.top);
        FIELD.centre_y() + CAMERA_TOP * hh
    }

    /// The TF box / bar whole, above the HUD camera and inside the sides, however steep the dive commanded and wherever
    /// the velocity vector is.
    #[test]
    fn tf_box_stays_whole_above_the_hud_camera() {
        let mut i = nav();
        for (x, y) in [(0.0, 0.0), (0.0, 60.0), (0.0, 90.0), (-200.0, 20.0), (200.0, 90.0)] {
            i.fpm = Some((x, y));
            i.panel.tf = None;
            let plain = frame(FIELD, &i, false, false).field;
            for (above_deg, auto) in [-90.0, -10.0, -2.0, 0.0].into_iter().flat_map(|d| [(d, false), (d, true)]) {
                i.panel.tf = Some(TfCue { above_deg, auto, ..TfCue::default() });
                let with = frame(FIELD, &i, false, false).field;
                let sides: Vec<_> = with.iter().filter(|p| !plain.contains(p)).collect();
                assert_eq!(sides.len(), if auto { 1 } else { 4 }, "({x}, {y}) {above_deg}");
                for p in sides {
                    let Prim::Line { a, b } = p else { panic!("{p:?}") };
                    for q in [a, b] {
                        assert!(q.1 <= camera_top() + 1e-9, "({x}, {y}) {above_deg}: {p:?} on the camera");
                        assert!(q.0 >= FIELD.left - 1e-9 && q.0 <= FIELD.right + 1e-9, "({x}, {y}): {p:?} cut");
                    }
                }
            }
        }
    }

    /// The fly-up's legend and LIMIT / NO TER never on the bank scale or each other, wherever the velocity vector is.
    #[test]
    fn tf_legends_stay_off_the_bank_scale() {
        // The F-15I's field (its cockpit's [HUD] borders).
        let field = Field { left: -171.0, top: -127.0, right: 171.0, bottom: 127.0 };
        let fit = Fit { c: (0.0, 0.0), hw: 171.0, hh: 127.0 };
        let mut i = nav();
        i.time_s = 0.0;
        // Both legends and each alone, in NAV and A/G.
        let sets = [(true, true), (true, false), (false, true)];
        for ((up, caution), mode) in sets.into_iter().flat_map(|c| [(c, 0), (c, 5)]) {
            i.weapons.hud_mode = mode;
            for (roll, limit) in [(-60.0, 0.0), (-30.0, 30.0), (0.0, 0.0), (15.0, 60.0), (60.0, 45.0)] {
                let mut scale = Vec::new();
                bank_scale(&mut scale, &fit, roll, Some(limit));
                for x in [-100.0, -40.0, 0.0, 25.0, 100.0] {
                    for y in [0.0, 60.0, 75.0, 90.0, 106.0, 200.0] {
                        i.fpm = Some((x, y));
                        let fly_up = up.then_some("OBSTACLE");
                        i.panel.tf = Some(TfCue { limit: caution, no_ter: caution, fly_up, ..TfCue::default() });
                        let legends: Vec<_> = frame(field, &i, false, false)
                            .field
                            .into_iter()
                            .filter_map(|p| match p {
                                Prim::Text { at, text, .. } if text == "OBSTACLE" || text == "LIMIT NO TER" => {
                                    Some((at, 0.5 * CHAR * text.len() as f64))
                                }
                                _ => None,
                            })
                            .collect();
                        assert_eq!(legends.len(), usize::from(up) + usize::from(caution), "({x}, {y})");
                        if let [a, b] = legends[..] {
                            assert!((a.0.1 - b.0.1).abs() >= CAPS, "({x}, {y}): {legends:?}");
                        }
                        for (at, half) in legends {
                            for p in &scale {
                                let Prim::Line { a, b } = p else { panic!("{p:?}") };
                                for q in [*a, *b, (0.5 * (a.0 + b.0), 0.5 * (a.1 + b.1))] {
                                    let on = (q.0 - at.0).abs() < half && q.1 > at.1 - CAPS && q.1 < at.1;
                                    assert!(!on, "bank {roll}, vector ({x}, {y}): {at:?} on {q:?}");
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// The ghost vector, the MRM steering dot and the GPS bomb's box whole above the HUD camera, however far out.
    #[test]
    fn held_symbols_stay_above_the_hud_camera() {
        for (x, y) in [(0.0, 500.0), (0.0, -500.0), (500.0, 40.0), (-500.0, 500.0)] {
            let mut i = nav();
            i.panel.vv_caged = true;
            i.fpm = Some((x, y));
            let arcs: Vec<_> = frame(FIELD, &i, false, false)
                .field
                .into_iter()
                .filter_map(|p| if let Prim::Arc { c, r, .. } = p { Some((c, r)) } else { None })
                .collect();
            assert!(!arcs.is_empty(), "the ghost");
            for (c, r) in arcs {
                assert!(c.1 + r <= camera_top() && c.1 - r >= FIELD.top, "({x}, {y}): {c:?}");
                assert!(c.0 - r >= FIELD.left && c.0 + r <= FIELD.right, "({x}, {y}): {c:?}");
            }
            let mut i = nav();
            i.weapons.hud_mode = 2;
            i.weapons.steering = Some((x, y));
            let dot = frame(FIELD, &i, false, false)
                .field
                .into_iter()
                .find_map(|p| if let Prim::Dot { c, r } = p { Some((c, r)) } else { None })
                .expect("the steering dot");
            assert!(dot.0.1 + dot.1 <= camera_top() + 1e-9, "({x}, {y}): {dot:?}");
            let mut i = nav();
            i.weapons.hud_mode = 5;
            let lar = crate::gps::Lar { range: 8000.0, rmin: 2000.0, rmax: 12_000.0, in_range: true, tmr: None };
            i.weapons.gps = Some(GpsCue { pre: true, at: Some((x, y)), lar });
            let side = 2.0 * i.mr(4.0);
            let edges: Vec<_> = frame(FIELD, &i, false, false)
                .field
                .into_iter()
                .filter_map(|p| match p {
                    Prim::Line { a, b } if a.1 == b.1 && ((b.0 - a.0).abs() - side).abs() < 1e-9 => Some(a.1),
                    _ => None,
                })
                .collect();
            assert!(edges.len() >= 2, "({x}, {y}): the box {edges:?}");
            assert!(edges.iter().all(|&e| e <= camera_top() + 1e-9), "({x}, {y}): {edges:?}");
        }
    }

    /// The TF box under the heading scale, however high the climb commanded and wherever the velocity vector is.
    #[test]
    fn tf_box_never_reaches_the_heading_scale() {
        let mut i = nav();
        i.steerpoint.as_mut().unwrap().bearing_deg = i.heading_deg + 120.0;
        let mut scale = Vec::new();
        heading(&mut scale, FIELD, &i);
        let lowest = scale
            .iter()
            .map(|p| match p {
                Prim::Line { a, b } => a.1.max(b.1),
                Prim::Text { at, .. } => at.1,
                _ => panic!("a new kind of symbol on the heading scale"),
            })
            .fold(f64::MIN, f64::max);
        for y in [-60.0, -30.0, 0.0, 40.0] {
            i.fpm = Some((0.0, y));
            i.panel.tf = None;
            let plain = frame(FIELD, &i, false, false).field;
            for (above_deg, auto) in
                [-2.0, 0.0, 2.0, 5.0, 10.0, 30.0, 90.0].into_iter().flat_map(|d| [(d, false), (d, true)])
            {
                i.panel.tf = Some(TfCue { above_deg, auto, ..TfCue::default() });
                let with = frame(FIELD, &i, false, false).field;
                let sides: Vec<_> = with.iter().filter(|p| !plain.contains(p)).collect();
                assert_eq!(sides.len(), if auto { 1 } else { 4 }, "the box's sides or the bar at {y} {above_deg}");
                for p in sides {
                    let Prim::Line { a, b } = p else { panic!("{p:?}") };
                    assert!(a.1.min(b.1) > lowest, "vector {y}, climb {above_deg}: {p:?} against {lowest}");
                }
            }
        }
    }

    /// The navigation pod's terrain following: the TF box (four lines more), LIMIT, NO TER and the fly-up's legend in
    /// the field; the bank scale in A/G too; the airspeed flashing outside the TF speed band.
    #[test]
    fn terrain_following_cues() {
        let mut i = nav();
        i.weapons.hud_mode = 5;
        let plain = frame(FIELD, &i, false, false);
        i.panel.tf = Some(TfCue {
            above_deg: 2.0,
            auto: false,
            limit: true,
            fly_up: Some("FLY UP"),
            no_ter: true,
            speed_out: true,
            bank_limit_deg: 30.0,
            obst_left: true,
            obst_right: true,
        });
        i.time_s = 0.0;
        let fr = frame(FIELD, &i, false, false);
        let t = texts(&fr.field);
        for want in ["LIMIT NO TER", "FLY UP"] {
            assert!(t.contains(&want), "{want} in {t:?}");
        }
        assert_eq!(fr.field.len(), plain.field.len() + 4 + 2, "the TF box's four sides, windows 8 and 9");
        assert!(fr.outer.len() > plain.outer.len(), "the bank scale in A/G with TF");
        assert_eq!(texts(&fr.outer).iter().filter(|s| **s == "OBST").count(), 2, "windows 3 and 15");
        assert!(texts(&fr.outer).contains(&"352"), "the airspeed's lit half");
        i.time_s = 0.3;
        assert!(!texts(&frame(FIELD, &i, false, false).outer).contains(&"352"), "its dark half");
    }

    #[test]
    fn windows_2a_and_4() {
        let mut i = nav();
        i.speed_src = 2;
        i.ground_kt = 431.0;
        i.panel.in_cmd = true;
        let fr = frame(FIELD, &i, false, false);
        let t = texts(&fr.outer);
        for want in ["G 431", "IN CMD"] {
            assert!(t.contains(&want), "{want} in {t:?}");
        }
    }

    /// The caged vector sits on the boresight's azimuth with the ghost at the true velocity.
    #[test]
    fn caged_velocity_vector_and_its_ghost() {
        let mut i = nav();
        i.fpm = Some((i.boresight.0 + 20.0, i.boresight.1 + 5.0));
        i.time_s = 0.0;
        let free = frame(FIELD, &i, false, false);
        i.panel.vv_caged = true;
        let caged = frame(FIELD, &i, false, false);
        let circles = |fr: &Frame| {
            fr.field
                .iter()
                .filter_map(|p| if let Prim::Circle { c, .. } = p { Some(c.0) } else { None })
                .collect::<Vec<_>>()
        };
        assert_eq!(circles(&free), vec![i.boresight.0 + 20.0]);
        assert_eq!(circles(&caged), vec![i.boresight.0]);
        assert!(caged.field.iter().any(|p| matches!(p, Prim::Arc { .. })), "the ghost");
    }

    #[test]
    fn airspeed_left_altitude_right_and_inside_the_field() {
        let fr = frame(FIELD, &nav(), false, false);
        let x_of = |s: &str| {
            fr.outer.iter().find_map(|p| match p {
                Prim::Text { at, text, .. } if text == s => Some(at.0),
                _ => None,
            })
        };
        assert!(x_of("352").unwrap() < 0.0 && x_of("10450").unwrap() > 0.0);
        for p in &fr.outer {
            if let Prim::Line { a, b } = p {
                for q in [a, b] {
                    assert!(q.0 >= FIELD.left && q.0 <= FIELD.right, "{p:?} outside the field");
                }
            }
        }
    }

    #[test]
    fn missile_counts_aspect_and_range() {
        let mut i = nav();
        i.weapons.hud_mode = 2;
        i.weapons.mrm = 4;
        i.weapons.name = "AMRAAM".into();
        i.target =
            Some(Target { range_m: 15.0 * NM, closure: 300.0, at: Some((5.0, 5.0)), aspect: Some(-0.3), ident: None });
        i.dlz = Some(Dlz { max: 20.0 * NM, min: 2.0 * NM });
        let fr = frame(FIELD, &i, false, false);
        let t = texts(&fr.outer);
        for want in ["M4A", "R15.0", "02R", "40", "20"] {
            assert!(t.contains(&want), "{want} in {t:?}");
        }
        assert_eq!(aspect(0.01), "T");
        assert_eq!(aspect(std::f64::consts::PI), "H");
        assert_eq!(aspect(2.97), "17L");
        i.weapons.hud_mode = 1;
        i.weapons.srm = 2;
        i.weapons.name = "PYTH-5".into();
        assert!(texts(&frame(FIELD, &i, false, false).outer).contains(&"S2P"), "the Python 5's P (inferred)");
    }

    /// Window 19 in A-A (fig. 1-23 sheet 4): the prelaunch time of flight steady between Rmax and Rmin, the MRM in
    /// flight's time to go flashing, LOST for 15 s; the row kept so window 20 stays put.
    #[test]
    fn mrm_time_to_go_in_window_19() {
        let mut i = nav();
        i.weapons.hud_mode = 2;
        i.target = Some(Target { range_m: 15.0 * NM, closure: 300.0, at: None, aspect: Some(0.01), ident: None });
        i.dlz = Some(Dlz { max: 20.0 * NM, min: 2.0 * NM });
        let rows = |i: &Input| -> Vec<String> {
            texts(&frame(FIELD, i, false, false).outer).iter().map(|s| s.to_string()).collect()
        };
        let shown: Vec<String> = rows(&i);
        let aspect_at = shown.iter().position(|s| s == "T").unwrap();
        assert_eq!(shown[aspect_at - 1], "", "no prediction: the row is kept empty");
        i.weapons.mrm_tof = Some(34.2);
        assert!(rows(&i).contains(&"35 SEC".to_string()), "prelaunch, steady");
        i.target = i.target.map(|t| Target { range_m: 25.0 * NM, ..t });
        assert!(!rows(&i).iter().any(|s| s.ends_with("SEC")), "beyond Rmax: none");
        i.weapons.hud_mode = 1;
        i.weapons.mrm_tgo = Some(8.4);
        assert!(rows(&i).contains(&" 9 SEC".to_string()), "post-launch in SRM too, the lit half");
        i.time_s = 0.3;
        let dark: Vec<String> = rows(&i);
        assert!(!dark.iter().any(|s| s.ends_with("SEC")) && dark.contains(&"T".to_string()), "the dark half");
        assert!(texts(&frame(FIELD, &i, false, true).outer).contains(&"LOST"));
        i.weapons.hud_mode = 0;
        assert!(!rows(&i).iter().any(|s| s.ends_with("SEC")), "NAV: the nav time");
        // LOST shows 15 s from the moment an MRM is lost, also after the missile has gone.
        let mut hud = RealHud::default();
        i.weapons.hud_mode = 2;
        i.weapons.mrm_tgo = None;
        let lost = |hud: &mut RealHud, i: &Input| texts(&hud.frame(FIELD, i).outer).contains(&"LOST");
        i.time_s = 10.0;
        i.weapons.mrm_lost = true;
        assert!(lost(&mut hud, &i));
        i.time_s = 20.0;
        i.weapons.mrm_lost = false;
        assert!(lost(&mut hud, &i), "the missile gone, LOST stays");
        i.time_s = 25.1;
        assert!(!lost(&mut hud, &i), "15 s on");
    }

    #[test]
    fn ag_reticle_mode_and_break_x() {
        let v = 450.0 * 0.514444;
        let mut i = Input { agl_ft: Some(1300.0), tas_ms: v, vs_fpm: -v * 0.5 / FT * 60.0, ..nav() };
        i.weapons.hud_mode = 5;
        i.weapons.pipper = Some((0.0, 30.0));
        let fr = frame(FIELD, &i, false, false);
        assert!(texts(&fr.outer).contains(&"CDIP   RALT"), "{:?}", texts(&fr.outer));
        assert!(fr.field.iter().any(|p| matches!(p, Prim::Circle { c, .. } if *c == (0.0, 30.0))));
        let long = |fr: &Frame| {
            fr.field.iter().filter(|p| matches!(p, Prim::Line { a, b } if (b.0 - a.0).abs() > 100.0)).count()
        };
        assert_eq!(long(&fr), 2, "a 30° dive at 450 kt from 1,300 ft: break X");
        i.agl_ft = Some(8000.0);
        assert_eq!(long(&frame(FIELD, &i, false, false)), 0);
        i.weapons.hud_mode = 0;
        i.agl_ft = Some(1300.0);
        assert_eq!(long(&frame(FIELD, &i, false, false)), 0, "A-G only");
    }

    #[test]
    fn ag_delivery_modes_in_window_20() {
        let mut i = Input { agl_ft: Some(8000.0), gun_cross: (0.0, -20.0), ..nav() };
        i.weapons.hud_mode = 5;
        i.weapons.pipper = Some((0.0, 30.0));
        i.fpm = Some((10.0, 5.0));
        let cue = |submode| DeliveryCue { submode, man_mr: Some(40.0), ttr: Some(9.0), ..DeliveryCue::default() };
        let circle = |fr: &Frame, at: P| fr.field.iter().any(|p| matches!(p, Prim::Circle { c, .. } if *c == at));
        for (m, label, at) in [
            (Submode::Ccip, "CDIP   RALT", (0.0, 30.0)),
            (Submode::Ccrp, "AUTO   RALT", (10.0, 5.0)),
            (Submode::Ladd, "LADD   RALT", (10.0, 5.0)),
            (Submode::Direct, "DIRECT RALT", (0.0, -20.0 + i.mr(40.0))),
            (Submode::Man, "MANUAL RALT", (0.0, -20.0 + i.mr(40.0))),
        ] {
            i.weapons.delivery = Some(cue(m));
            let fr = frame(FIELD, &i, false, false);
            assert!(texts(&fr.outer).contains(&label), "{label}: {:?}", texts(&fr.outer));
            assert!(circle(&fr, at), "{label}: the reticle at {at:?}");
            assert_eq!(texts(&fr.outer).contains(&"0:09 TREL"), matches!(m, Submode::Ccrp | Submode::Ladd), "{label}");
        }
        // LADD 4 s before the pull-up: the cue's bars above and below the velocity vector.
        i.weapons.delivery = Some(DeliveryCue { pull_up: Some(4.0), ..cue(Submode::Ladd) });
        let bars = |fr: &Frame| {
            fr.field.iter().filter(|p| matches!(p, Prim::Line { a, b } if a.1 == b.1 && (a.0 + b.0) == 20.0)).count()
        };
        let with = bars(&frame(FIELD, &i, false, false));
        i.weapons.delivery = Some(DeliveryCue { pull_up: Some(4.0), ..cue(Submode::Ccrp) });
        assert_eq!(with, bars(&frame(FIELD, &i, false, false)) + 2, "the pull-up cues");
        i.weapons.delivery = Some(cue(Submode::Man));
        i.weapons.hat = "LAS".into();
        assert!(texts(&frame(FIELD, &i, false, false).outer).contains(&"MANUAL LAS"));
        i.weapons.guided = true;
        i.weapons.delivery = None;
        assert!(texts(&frame(FIELD, &i, false, false).outer).contains(&"GUIDED LAS"));
    }

    #[test]
    fn released_gps_bomb_time_to_impact() {
        let mut i = nav();
        i.weapons.tti = Some(74.2);
        assert!(texts(&frame(FIELD, &i, false, false).outer).contains(&"1:15 TIMPCT"));
    }
}
