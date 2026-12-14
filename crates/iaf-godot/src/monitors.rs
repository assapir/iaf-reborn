//! `IafMonitors`: Modern IAF's other monitors (`iaf_avionics::monitors`, modern-iaf/docs/cockpit.md §9) for
//! `modern-iaf/flight/monitor_window.gd`, the Settings' rows (`modern-iaf/menu/front_end.gd`) and `shared/settings.gd`.
//! GDScript reads the monitors from `DisplayServer` and makes the windows; these calls decide.

use godot::prelude::*;
use iaf_avionics::monitors::{self, Rect, Side};

/// The views {monitor: choice} as pairs.
fn pairs(views: &VarDictionary) -> Vec<(i64, String)> {
    views
        .iter_shared()
        .filter_map(|(k, v)| Some((k.try_to::<i64>().ok()?, v.try_to::<GString>().ok()?.to_string())))
        .collect()
}

fn refs(p: &[(i64, String)]) -> Vec<(i64, &str)> {
    p.iter().map(|(m, s)| (*m, s.as_str())).collect()
}

/// Rectangles from [x, y, w, h, ...].
fn rects(r: &PackedInt64Array) -> Vec<Rect> {
    r.as_slice().as_chunks::<4>().0.iter().map(|&[x, y, w, h]| Rect { x, y, w, h }).collect()
}

fn ints(v: &[i64]) -> PackedInt64Array {
    v.iter().copied().collect()
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafMonitors {}

#[godot_api]
impl IafMonitors {
    /// The choices besides Off (`MODES`), in the layout's order.
    #[func]
    fn modes() -> PackedStringArray {
        monitors::MODES.iter().map(|m| GString::from(*m)).collect()
    }

    /// The plan (`plan`) for `views` {monitor: choice} with the game on `main` of `count` monitors, `rects` their
    /// rectangles [x, y, w, h, ...] (empty: no side-by-side check): {rows, span, apart, gone (monitors), open
    /// [[monitor, choice]]}.
    #[func]
    fn plan(views: VarDictionary, main: i64, count: i64, rects: PackedInt64Array) -> VarDictionary {
        let p = monitors::plan(&refs(&pairs(&views)), main, count, &self::rects(&rects));
        let open: VarArray = p.open.iter().map(|(m, s)| varray![*m, *s].to_variant()).collect();
        vdict! {
            "rows" => &ints(&p.rows), "open" => &open, "span" => &ints(&p.span), "apart" => &ints(&p.apart),
            "gone" => &ints(&p.gone),
        }
    }

    /// The monitors' choices to keep from a settings file (`migrate`): `views` its own, or the earlier "Second screen"
    /// `old` on `old_monitor` (below 0: the first other than `primary`). {monitor: choice}.
    #[func]
    fn migrate(views: VarDictionary, old: GString, old_monitor: i64, primary: i64) -> VarDictionary {
        let mut out = VarDictionary::new();
        for (m, s) in monitors::migrate(&refs(&pairs(&views)), &old.to_string(), old_monitor, primary) {
            out.set(m, s);
        }
        out
    }

    /// The game's window spread over `rects` [x, y, w, h, ...] (`spread_rect`); an empty Rect2i without.
    #[func]
    fn spread_rect(rects: PackedInt64Array) -> Rect2i {
        monitors::spread_rect(&self::rects(&rects)).map_or(Rect2i::default(), |r| {
            Rect2i::new(Vector2i::new(r.x as i32, r.y as i32), Vector2i::new(r.w as i32, r.h as i32))
        })
    }

    /// Monitor `monitor`'s outside view (`outside`): the main view's projection `proj` [x.x, y.y, z.x, z.y], the
    /// cosine of its pitch from the head's level, the flight's outside views `sides` [monitor, centre x, aspect, ...]
    /// and the game's window's centre x. [yaw, height, centre offset] at unit depth; [] when `monitor` is not among
    /// `sides`.
    #[func]
    fn outside(
        proj: PackedFloat64Array,
        cos_pitch: f64,
        sides: PackedFloat64Array,
        main_x: f64,
        monitor: i64,
    ) -> PackedFloat64Array {
        let p = proj.as_slice();
        if p.len() < 4 {
            return PackedFloat64Array::new();
        }
        let s: Vec<Side> = sides
            .as_slice()
            .as_chunks::<3>()
            .0
            .iter()
            .map(|&[m, centre_x, aspect]| Side { monitor: m as i64, centre_x, aspect })
            .collect();
        monitors::outside([p[0], p[1], p[2], p[3]], cos_pitch, &s, main_x, monitor)
            .map_or_else(PackedFloat64Array::new, |v| [v.yaw, v.height, v.offset_y].into_iter().collect())
    }
}
