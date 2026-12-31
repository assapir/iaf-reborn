//! Modern IAF's other monitors (modern-iaf/docs/cockpit.md §9): which monitor shows what, and the outside views'
//! angles. Each monitor other than the game's has a choice: the jet's displays (`mfds`), the moving map (`map`), the
//! world outside beside the main view (`outside`, one camera per monitor, as DCS World's viewports), or a part of the
//! main view itself (`span`, the game's window spread over it, as DCS's one wide viewport or Falcon BMS's spanned
//! view). The Godot side reads the monitors (`DisplayServer`) and makes the windows; this module decides.

/// The choices besides Off, in the order a monitor's box in the Settings' layout steps through them.
pub const MODES: [&str; 4] = ["mfds", "map", "outside", "span"];

/// A monitor's rectangle on the desktop (px).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Rect {
    pub x: i64,
    pub y: i64,
    pub w: i64,
    pub h: i64,
}

impl Rect {
    pub fn end_x(self) -> i64 {
        self.x + self.w
    }

    pub fn end_y(self) -> i64 {
        self.y + self.h
    }

    fn centre(self) -> (f64, f64) {
        (self.x as f64 + self.w as f64 / 2.0, self.y as f64 + self.h as f64 / 2.0)
    }

    fn merge(self, o: Rect) -> Rect {
        let (x, y) = (self.x.min(o.x), self.y.min(o.y));
        Rect { x, y, w: self.end_x().max(o.end_x()) - x, h: self.end_y().max(o.end_y()) - y }
    }

    /// Beside `o`, edge to edge, with some height in common.
    fn beside(self, o: Rect) -> bool {
        (self.x == o.end_x() || self.end_x() == o.x) && self.end_y().min(o.end_y()) > self.y.max(o.y)
    }
}

/// The choice named `s`, or None for Off and anything unknown.
pub fn mode(s: &str) -> Option<&'static str> {
    MODES.iter().copied().find(|m| *m == s)
}

/// The monitors' rows and windows (`plan`).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Plan {
    /// Every monitor connected but the game's, then each unplugged one with a choice: a Settings row each.
    pub rows: Vec<i64>,
    /// The windows a flight opens: [monitor, choice] for the displays, the map and the outside views.
    pub open: Vec<(i64, &'static str)>,
    /// The monitors the game's window spreads over: set to Main view and beside the game's monitor, directly or
    /// through another such one.
    pub span: Vec<i64>,
    /// Set to Main view but not beside the game's monitor, or on a system that shows a window on one display only: no
    /// spread, the row's notice.
    pub apart: Vec<i64>,
    /// Unplugged with a choice: the row's notice, no window.
    pub gone: Vec<i64>,
}

/// The plan for `views` (monitor, choice; Off and unknown choices left out) with the game on monitor `main` of `count`
/// connected. `rects` the monitors' rectangles in the system's order: with them, Main view only beside the game's
/// monitor (`apart` otherwise); without (not `count` of them), every Main view monitor spreads. `one_display`: the
/// system shows a window on one display only (macOS with separate Spaces), so none spreads (`apart`).
pub fn plan(views: &[(i64, &str)], main: i64, count: i64, rects: &[Rect], one_display: bool) -> Plan {
    let mut p = Plan::default();
    if count > 1 {
        p.rows.extend((0..count).filter(|i| *i != main));
    }
    let mut v: Vec<(i64, &'static str)> = views.iter().filter_map(|(m, s)| Some((*m, mode(s)?))).collect();
    v.retain(|(m, _)| *m >= 0);
    v.sort_unstable();
    v.dedup_by_key(|(m, _)| *m);
    for (m, s) in v {
        if m >= count {
            p.gone.push(m);
            p.rows.push(m);
        } else if m != main && s == "span" {
            p.span.push(m);
        } else if m != main {
            p.open.push((m, s));
        }
    }
    if one_display {
        p.apart = std::mem::take(&mut p.span);
    } else if rects.len() as i64 == count && (0..count).contains(&main) {
        let mut at = rects[main as usize];
        let mut wait = std::mem::take(&mut p.span);
        while let Some(i) = wait.iter().position(|m| rects[*m as usize].beside(at)) {
            let m = wait.remove(i);
            at = at.merge(rects[m as usize]);
            p.span.push(m);
        }
        p.span.sort_unstable();
        p.apart = wait;
    }
    p
}

/// The monitors' choices to keep from a settings file: `views` its own (the valid ones), or with none the earlier
/// single "Second screen" (`old`: "mfds" or "map", else off) on its "Monitor" (`old_monitor`; below 0 the first
/// monitor other than the primary one, `primary`).
pub fn migrate(views: &[(i64, &str)], old: &str, old_monitor: i64, primary: i64) -> Vec<(i64, &'static str)> {
    let mut out: Vec<(i64, &'static str)> =
        views.iter().filter_map(|(m, s)| Some((*m, mode(s)?))).filter(|(m, _)| *m >= 0).collect();
    out.sort_unstable();
    out.dedup_by_key(|(m, _)| *m);
    if let (true, Some(s @ ("mfds" | "map"))) = (out.is_empty(), mode(old)) {
        out.push((
            if old_monitor >= 0 {
                old_monitor
            } else if primary == 0 {
                1
            } else {
                0
            },
            s,
        ));
    }
    out
}

/// The game's window spread over `rects` (the game's monitor and its Main view ones): from the leftmost one's left
/// edge to the rightmost's right edge, at the height they all show; None without rects.
pub fn spread_rect(rects: &[Rect]) -> Option<Rect> {
    let first = *rects.first()?;
    let at = rects.iter().fold(first, |a, r| a.merge(*r));
    let top = rects.iter().map(|r| r.y).max()?;
    let bottom = rects.iter().map(|r| r.end_y()).min()?;
    Some(Rect { x: at.x, y: top, w: at.w, h: (bottom - top).max(1) })
}

/// The outside views' yaws (rad, + to the right) by monitor: `sides` [monitor, centre x, width] (the width in the
/// view plane at unit depth) from the nearest to the farthest, `main_x` the main view's centre x, `left` and `right`
/// its edges at unit depth (left < 0). The monitors right of it join at its right edge in their order, each turned by
/// its own half-width past the one before; the others likewise at its left.
pub fn yaws(sides: &[(i64, f64, f64)], main_x: f64, left: f64, right: f64) -> Vec<(i64, f64)> {
    let (mut l, mut r) = (left.atan(), right.atan());
    let turn = |&(m, x, w): &(i64, f64, f64)| {
        let half = (w / 2.0).atan();
        let (edge, half) = if x >= main_x { (&mut r, half) } else { (&mut l, -half) };
        *edge += 2.0 * half;
        (m, *edge - half)
    };
    sides.iter().map(turn).collect()
}

/// The steepest pitch the outside views keep the horizon level at (rad): the 3D cockpit's look-down with the head
/// straight (cockpit.gd VIEW_3D_LOOK_DOWN_DEG).
pub const LEVEL_MAX: f64 = 12.0 * std::f64::consts::PI / 180.0;
/// Past LEVEL_MAX the turn's axis reaches the main camera's own vertical over this much more pitch (rad).
const LEVEL_EASE: f64 = 2.0 * LEVEL_MAX;

/// An outside view's camera: the main view's, turned by `yaw` (rad, + right) about an axis that stands `level` (rad,
/// the main view's pitch from it, + up) from the main camera's own vertical, then by `tilt` (rad, + up) about its own
/// side axis; and its frustum at unit depth, the height and the vertical offset of its centre.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct View {
    pub yaw: f64,
    pub tilt: f64,
    pub level: f64,
    pub height: f64,
    pub offset_y: f64,
}

/// Monitor `monitor`'s outside view beside the main view, whose projection is `proj` (its matrix' x.x, y.y, z.x,
/// z.y: Godot's set_frustum gives x.x = 2n / (r - l), z.x = (r + l) / (r - l), likewise y) and whose axis is pitched
/// from the head's level by an angle of sine `sin_pitch`; `sides` the flight's outside views' monitors, `main` the
/// main view's rectangle on the desktop. The view keeps the main view's height and vertical offset. None when
/// `monitor` is not among `sides`.
///
/// The views turn together with the main one as a set of screens round the head. Up to LEVEL_MAX they turn about the
/// head's own vertical, so the horizon stays level across them; past it that axis pitches with the head and eases to
/// the main camera's vertical: about the head's, a view down at the seat (or up) would only roll, and every monitor
/// would show the same thing. The edges meet at the axis' level, where an edge at x (unit depth) of the pitched view
/// lies atan(x · cos(level)) aside, so the widths and edges go to `yaws` times cos(level); about the camera's own
/// vertical, views of one shape meet along the whole edge.
///
/// A monitor with some height in common with `main` is beside it. The nearest one above, and the nearest below, whose
/// centre is within `main`'s width carries the view on up or down (`tilt`) from that edge. Any other goes to the left
/// or the right past those beside, so no two views look the same way.
pub fn outside(proj: [f64; 4], sin_pitch: f64, main: Rect, sides: &[(i64, Rect)], monitor: i64) -> Option<View> {
    let [xx, yy, zx, zy] = proj;
    let (top, bottom) = ((1.0 + zy) / yy, (-1.0 + zy) / yy);
    let height = top - bottom;
    let pitch = sin_pitch.clamp(-1.0, 1.0).asin();
    let past = ((pitch.abs() - LEVEL_MAX) / LEVEL_EASE).clamp(0.0, 1.0);
    let level = pitch.clamp(-LEVEL_MAX, LEVEL_MAX) * (1.0 - past);
    let view = View { yaw: 0.0, tilt: 0.0, level, height, offset_y: (top + bottom) / 2.0 };
    let main_c = main.centre();
    let apart = |r: Rect| (r.centre().0 - main_c.0).abs();
    let (mut beside, mut rest): (Vec<_>, Vec<_>) =
        sides.iter().copied().partition(|(_, r)| r.end_y().min(main.end_y()) > r.y.max(main.y));
    rest.sort_by(|a, b| (a.1.centre().1 - main_c.1).abs().total_cmp(&(b.1.centre().1 - main_c.1).abs()));
    for above in [true, false] {
        let stacked = |(_, r): &(i64, Rect)| (r.centre().1 < main_c.1) == above && 2.0 * apart(*r) < main.w as f64;
        if let Some(i) = rest.iter().position(stacked)
            && rest.remove(i).0 == monitor
        {
            let turn = top.atan() - bottom.atan();
            return Some(View { tilt: if above { turn } else { -turn }, ..view });
        }
    }
    beside.sort_by(|a, b| apart(a.1).total_cmp(&apart(b.1)));
    rest.sort_by(|a, b| apart(a.1).total_cmp(&apart(b.1)));
    let k = level.cos();
    let widths: Vec<_> = beside
        .iter()
        .chain(&rest)
        .map(|(m, r)| (*m, r.centre().0, height * k * r.w as f64 / r.h.max(1) as f64))
        .collect();
    let (left, right) = ((-1.0 + zx) / xx * k, (1.0 + zx) / xx * k);
    let yaw = yaws(&widths, main_c.0, left, right).into_iter().find(|(m, _)| *m == monitor)?.1;
    Some(View { yaw, ..view })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn row(n: i64) -> Vec<Rect> {
        (0..n).map(|i| Rect { x: 1920 * i, y: 0, w: 1920, h: 1080 }).collect()
    }

    #[test]
    fn a_row_per_other_monitor_and_a_window_per_choice() {
        let p = plan(&[], 0, 3, &[], false);
        assert_eq!(p.rows, [1, 2]);
        assert!(p.open.is_empty() && p.gone.is_empty());
        let p = plan(&[(0, "map"), (1, "mfds"), (2, "outside"), (5, "map"), (3, "bad"), (-1, "map")], 0, 3, &[], false);
        assert_eq!(p.open, [(1, "mfds"), (2, "outside")]);
        assert_eq!(p.rows, [1, 2, 5]);
        assert_eq!(p.gone, [5]);
        assert!(plan(&[], 0, 1, &[], false).rows.is_empty());
        assert!(plan(&[], 0, 0, &[], false).rows.is_empty());
    }

    #[test]
    fn main_view_only_beside_the_games_monitor() {
        // 0 | 1 | 2 | 3 in a row, the game on 1: 0 and 2 join it, 3 through 2; with 2 on MFDs, 3 is apart.
        let p = plan(&[(0, "span"), (2, "span"), (3, "span")], 1, 4, &row(4), false);
        assert_eq!((p.span, p.apart), (vec![0, 2, 3], vec![]));
        let p = plan(&[(2, "mfds"), (3, "span")], 1, 4, &row(4), false);
        assert_eq!((p.span, p.apart, p.open), (vec![], vec![3], vec![(2, "mfds")]));
        // A monitor above the game's (no height in common beside it) is apart.
        let above = [Rect { x: 0, y: 0, w: 1920, h: 1080 }, Rect { x: 0, y: -1080, w: 1920, h: 1080 }];
        assert_eq!(plan(&[(1, "span")], 0, 2, &above, false).apart, [1]);
        // A system that shows a window on one display only: none spreads, on any of three monitors.
        for main in 0..3 {
            let views = [(0, "span"), (1, "span"), (2, "span")];
            assert_eq!(plan(&views, main, 3, &row(3), false).span.len(), 2);
            let p = plan(&views, main, 3, &row(3), true);
            assert_eq!((p.span.len(), p.apart.len()), (0, 2));
        }
        // Without the rectangles every Main view monitor spreads.
        assert_eq!(plan(&[(1, "span"), (2, "map")], 0, 3, &[], false).span, [1]);
    }

    #[test]
    fn the_earlier_second_screen_carries_over() {
        assert_eq!(migrate(&[], "mfds", 2, 0), [(2, "mfds")]);
        assert_eq!(migrate(&[], "map", -1, 0), [(1, "map")]);
        assert_eq!(migrate(&[], "map", -1, 1), [(0, "map")]);
        assert!(migrate(&[], "off", 2, 0).is_empty());
        assert!(migrate(&[], "outside", 2, 0).is_empty());
        assert_eq!(migrate(&[(3, "outside"), (4, "bad")], "mfds", 2, 0), [(3, "outside")]);
    }

    #[test]
    fn the_spread_covers_the_height_all_show() {
        let r = [row(2)[1], Rect { x: 3840, y: 0, w: 1920, h: 1080 }, Rect { x: 5760, y: 100, w: 1920, h: 1080 }];
        assert_eq!(spread_rect(&r), Some(Rect { x: 1920, y: 100, w: 5760, h: 980 }));
        assert_eq!(spread_rect(&[]), None);
    }

    type V3 = [f64; 3];

    fn rot_x(a: f64, [x, y, z]: V3) -> V3 {
        let (s, c) = a.sin_cos();
        [x, y * c - z * s, y * s + z * c]
    }

    /// Turned right by `a` about y (x right, y up, z back).
    fn right(a: f64, [x, y, z]: V3) -> V3 {
        let (s, c) = a.sin_cos();
        [x * c - z * s, y, x * s + z * c]
    }

    /// The angle between two directions (rad).
    fn angle(a: V3, b: V3) -> f64 {
        let dot = |a: V3, b: V3| a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
        (dot(a, b) / (dot(a, a) * dot(b, b)).sqrt()).clamp(-1.0, 1.0).acos()
    }

    /// A picture `w` × `h` (px), `wide` rad across, its centre `down` (unit depth) below the axis: its half-width and
    /// its bottom and top at unit depth, and its projection.
    fn picture(w: i64, h: i64, wide: f64, down: f64) -> (f64, f64, f64, [f64; 4]) {
        let r = (wide / 2.0).tan();
        let half = r * h as f64 / w as f64;
        (r, -half - down, half - down, [1.0 / r, 1.0 / half, 0.0, -down / half])
    }

    /// The ray (x, y) of view `v` in the main camera's frame, as monitor_window.gd turns it.
    fn ray(v: &View, x: f64, y: f64) -> V3 {
        rot_x(-v.level, right(v.yaw, rot_x(v.level, rot_x(v.tilt, [x, y, -1.0]))))
    }

    /// Three monitors as macOS lists them: two wide ones and a smaller denser one, at places on both sides of 0.
    fn mac_arrangements() -> [[Rect; 3]; 4] {
        let r = |x, y, w, h| Rect { x, y, w, h };
        [
            // The small one in the middle, at the right end, under the first one, under the join of the two.
            [r(-3840, 0, 3840, 2160), r(0, 400, 3024, 1964), r(3024, 0, 3840, 2160)],
            [r(-3840, 0, 3840, 2160), r(3840, 196, 3024, 1964), r(0, 0, 3840, 2160)],
            [r(0, -2160, 3840, 2160), r(408, 0, 3024, 1964), r(3840, -2160, 3840, 2160)],
            [r(-3840, -2160, 3840, 2160), r(-1512, 0, 3024, 1964), r(0, -2160, 3840, 2160)],
        ]
    }

    #[test]
    fn no_two_monitors_show_the_same_at_any_head_position() {
        for rects in mac_arrangements() {
            for main in 0..3 {
                let m = rects[main];
                let sides: Vec<_> = (0..3).filter(|i| *i != main).map(|i| (i as i64, rects[i])).collect();
                for wide in [20.0f64, 85.0, 100.0] {
                    let (r, b, t, proj) = picture(m.w, m.h, wide.to_radians(), 0.05);
                    // The camera's pitch from the head's level: the head −60° to +85°, less the 12° look-down.
                    for pitch in (-90..=90).step_by(3) {
                        let sin = f64::from(pitch).to_radians().sin();
                        let v: Vec<_> =
                            sides.iter().map(|(i, s)| (outside(proj, sin, m, &sides, *i).unwrap(), *s)).collect();
                        let ahead: Vec<V3> =
                            std::iter::once([0.0, 0.0, -1.0]).chain(v.iter().map(|(v, _)| ray(v, 0.0, 0.0))).collect();
                        let least = (2.0 * r.atan()).min(t.atan() - b.atan()) * 0.9;
                        for (i, j) in [(0, 1), (0, 2), (1, 2)] {
                            let a = angle(ahead[i], ahead[j]);
                            assert!(a > least, "main {main} {rects:?} pitch {pitch} wide {wide}: {a} < {least}");
                        }
                        // Little of a side picture lies in the main one.
                        for (v, s) in &v {
                            let half = v.height * s.w as f64 / s.h as f64 / 2.0;
                            let seen = (0..400)
                                .filter(|n| {
                                    let at = |k: i32| (f64::from(k) + 0.5) / 20.0;
                                    let y = b + (t - b) * at(n / 20);
                                    let [x, y, z] = ray(v, half * (2.0 * at(n % 20) - 1.0), y);
                                    z < 0.0 && (x / z).abs() < r && y / -z > b && y / -z < t
                                })
                                .count();
                            assert!(seen < 40, "main {main} {rects:?} pitch {pitch} wide {wide}: {seen} of 400");
                        }
                    }
                }
            }
        }
    }

    #[test]
    fn the_views_turn_with_the_head() {
        let (r, b, t, proj) = picture(1920, 1080, 85f64.to_radians(), 0.05);
        let (main, side) = (row(2)[0], [(1, row(2)[1])]);
        let at = |deg: f64| outside(proj, deg.to_radians().sin(), main, &side, 1).unwrap();
        // Up to the head's rest look-down the axis is the head's vertical: the view's own pitch from it.
        for deg in [-12.0f64, -7.0, 0.0, 5.0] {
            assert!((at(deg).level - deg.to_radians()).abs() < 1e-12);
        }
        // Looking well down or up, the edges meet from corner to corner.
        for deg in [-72.0, -45.0, -36.0, 36.0, 73.0] {
            for y in [b, 0.0, t] {
                assert!(angle(ray(&at(deg), -r, y), [r, y, -1.0]) < 1e-6, "pitch {deg}");
            }
        }
        // Between them no jump.
        for deg in 0..90 {
            let (a, b) = (at(-f64::from(deg)), at(-f64::from(deg + 1)));
            assert!((a.yaw - b.yaw).abs() < 0.02 && (a.level - b.level).abs() < 0.02);
        }
    }

    #[test]
    fn a_monitor_above_or_below_joins_at_the_top_or_bottom() {
        let main = Rect { x: 0, y: 0, w: 1920, h: 1080 };
        let sides = [
            (1, Rect { y: -1080, ..main }),
            (2, Rect { x: 200, y: 1080, w: 1512, h: 982 }),
            (3, Rect { x: 1920, ..main }),
        ];
        let (_, b, t, proj) = picture(1920, 1080, 1.4, 0.1);
        let v = |m| outside(proj, -0.7, main, &sides, m).unwrap();
        assert!(angle(ray(&v(1), 0.0, b), [0.0, t, -1.0]) < 1e-6);
        assert!(angle(ray(&v(2), 0.0, t), [0.0, b, -1.0]) < 1e-6);
        // The one below does not push the one beside it away.
        assert_eq!(v(3), outside(proj, -0.7, main, &sides[2..], 3).unwrap());
    }

    #[test]
    fn the_outside_views_join_edge_to_edge() {
        let w: f64 = 0.9 * 16.0 / 9.0;
        let half = (w / 2.0).atan();
        let y = yaws(&[(1, 2880.0, w), (2, -960.0, w), (3, 4800.0, w)], 960.0, -0.8, 0.8);
        let at = |m: i64| y.iter().find(|s| s.0 == m).unwrap().1;
        assert!((at(1) - (0.8f64.atan() + half)).abs() < 1e-12);
        assert!((at(2) + 0.8f64.atan() + half).abs() < 1e-12);
        assert!((at(3) - (0.8f64.atan() + 3.0 * half)).abs() < 1e-12);
    }

    #[test]
    fn a_pitched_view_joins_at_the_heads_level() {
        let (r, .., proj) = picture(1920, 1080, 85f64.to_radians(), 0.05);
        for pitch in [-12f64, -5.0, 0.0, 8.0] {
            let v = outside(proj, pitch.to_radians().sin(), row(2)[0], &[(1, row(2)[1])], 1).unwrap();
            // At the head's level the main view's right edge and the side view's left edge lie the same way.
            let y = -pitch.to_radians().tan();
            assert!(angle(ray(&v, -r, y), [r, y, -1.0]) < 1e-6, "pitch {pitch}");
        }
        assert!(outside(proj, 0.0, row(2)[0], &[(1, row(2)[1])], 5).is_none());
    }
}
