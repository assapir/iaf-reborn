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
    /// Set to Main view but not beside the game's monitor: no spread, the row's notice.
    pub apart: Vec<i64>,
    /// Unplugged with a choice: the row's notice, no window.
    pub gone: Vec<i64>,
}

/// The plan for `views` (monitor, choice; Off and unknown choices left out) with the game on monitor `main` of `count`
/// connected. `rects` the monitors' rectangles in the system's order: with them, Main view only beside the game's
/// monitor (`apart` otherwise); without (not `count` of them), every Main view monitor spreads.
pub fn plan(views: &[(i64, &str)], main: i64, count: i64, rects: &[Rect]) -> Plan {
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
    if rects.len() as i64 == count && (0..count).contains(&main) {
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

/// An outside view's monitor: its number, its centre's x on the desktop and its aspect (width / height).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Side {
    pub monitor: i64,
    pub centre_x: f64,
    pub aspect: f64,
}

/// The outside views' yaws (rad, + to the right) by monitor: `sides` [monitor, centre x, width] (the width in the
/// view plane at unit depth), `main_x` the game's window's centre x, `left` and `right` the main view's edges at unit
/// depth (left < 0). The monitors right of the game's join at the main view's right edge in the order of their x,
/// each turned by its own half-width past the one before; the others likewise at its left.
pub fn yaws(sides: &[(i64, f64, f64)], main_x: f64, left: f64, right: f64) -> Vec<(i64, f64)> {
    let mut r: Vec<_> = sides.iter().filter(|s| s.1 >= main_x).collect();
    let mut l: Vec<_> = sides.iter().filter(|s| s.1 < main_x).collect();
    r.sort_by(|a, b| a.1.total_cmp(&b.1));
    l.sort_by(|a, b| b.1.total_cmp(&a.1));
    let mut out = Vec::with_capacity(sides.len());
    let mut edge = right.atan();
    for s in r {
        let half = (s.2 / 2.0).atan();
        out.push((s.0, edge + half));
        edge += 2.0 * half;
    }
    edge = left.atan();
    for s in l {
        let half = (s.2 / 2.0).atan();
        out.push((s.0, edge - half));
        edge -= 2.0 * half;
    }
    out
}

/// An outside view's camera: its yaw about the head's vertical (rad, + right) and its frustum at unit depth, the
/// height and the vertical offset of its centre.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct View {
    pub yaw: f64,
    pub height: f64,
    pub offset_y: f64,
}

/// Monitor `monitor`'s outside view beside the main view, whose projection is `proj` (its matrix' x.x, y.y, z.x,
/// z.y: Godot's set_frustum gives x.x = 2n / (r - l), z.x = (r + l) / (r - l), likewise y) and whose axis is pitched
/// from the head's level by an angle of cosine `cos_pitch`; `sides` the flight's outside views, `main_x` the game's
/// window's centre x. The view keeps the main view's height and vertical offset. Its edges meet the main view's at
/// the head's level, where an edge at x (unit depth) of the pitched view lies atan(x · cos(pitch)) aside, so the
/// widths and edges go to `yaws` times cos(pitch). None when `monitor` is not among `sides`.
pub fn outside(proj: [f64; 4], cos_pitch: f64, sides: &[Side], main_x: f64, monitor: i64) -> Option<View> {
    let [xx, yy, zx, zy] = proj;
    let (top, bottom) = ((1.0 + zy) / yy, (-1.0 + zy) / yy);
    let height = top - bottom;
    let widths: Vec<_> = sides.iter().map(|s| (s.monitor, s.centre_x, height * s.aspect * cos_pitch)).collect();
    let (left, right) = ((-1.0 + zx) / xx * cos_pitch, (1.0 + zx) / xx * cos_pitch);
    let yaw = yaws(&widths, main_x, left, right).into_iter().find(|(m, _)| *m == monitor)?.1;
    Some(View { yaw, height, offset_y: (top + bottom) / 2.0 })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn row(n: i64) -> Vec<Rect> {
        (0..n).map(|i| Rect { x: 1920 * i, y: 0, w: 1920, h: 1080 }).collect()
    }

    #[test]
    fn a_row_per_other_monitor_and_a_window_per_choice() {
        let p = plan(&[], 0, 3, &[]);
        assert_eq!(p.rows, [1, 2]);
        assert!(p.open.is_empty() && p.gone.is_empty());
        let p = plan(&[(0, "map"), (1, "mfds"), (2, "outside"), (5, "map"), (3, "bad"), (-1, "map")], 0, 3, &[]);
        assert_eq!(p.open, [(1, "mfds"), (2, "outside")]);
        assert_eq!(p.rows, [1, 2, 5]);
        assert_eq!(p.gone, [5]);
        assert!(plan(&[], 0, 1, &[]).rows.is_empty());
        assert!(plan(&[], 0, 0, &[]).rows.is_empty());
    }

    #[test]
    fn main_view_only_beside_the_games_monitor() {
        // 0 | 1 | 2 | 3 in a row, the game on 1: 0 and 2 join it, 3 through 2; with 2 on MFDs, 3 is apart.
        let p = plan(&[(0, "span"), (2, "span"), (3, "span")], 1, 4, &row(4));
        assert_eq!((p.span, p.apart), (vec![0, 2, 3], vec![]));
        let p = plan(&[(2, "mfds"), (3, "span")], 1, 4, &row(4));
        assert_eq!((p.span, p.apart, p.open), (vec![], vec![3], vec![(2, "mfds")]));
        // A monitor above the game's (no height in common beside it) is apart.
        let above = [Rect { x: 0, y: 0, w: 1920, h: 1080 }, Rect { x: 0, y: -1080, w: 1920, h: 1080 }];
        assert_eq!(plan(&[(1, "span")], 0, 2, &above).apart, [1]);
        // Without the rectangles every Main view monitor spreads.
        assert_eq!(plan(&[(1, "span"), (2, "map")], 0, 3, &[]).span, [1]);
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
        // The main view 16:9, tan of its half-height 0.5, its centre 0.1 below the axis; pitched down 12°.
        let (t, b, aspect) = (0.4f64, -0.6f64, 16.0 / 9.0);
        let (r, l) = (aspect * (t - b) / 2.0, -aspect * (t - b) / 2.0);
        let proj = [2.0 / (r - l), 2.0 / (t - b), (r + l) / (r - l), (t + b) / (t - b)];
        let c = 12f64.to_radians().cos();
        let s = [Side { monitor: 2, centre_x: 3000.0, aspect }];
        let v = outside(proj, c, &s, 960.0, 2).unwrap();
        assert!((v.height - 1.0).abs() < 1e-12 && (v.offset_y + 0.1).abs() < 1e-12);
        // At the head's level the main view's right edge and the side view's left edge lie the same way.
        let main_edge = (r * c).atan();
        let side_edge = v.yaw - (aspect * v.height / 2.0 * c).atan();
        assert!((main_edge - side_edge).abs() < 1e-12);
        assert!(outside(proj, c, &s, 960.0, 5).is_none());
    }
}
