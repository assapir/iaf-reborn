//! `IafMapClip`: the moving map cut to a display's window (`iaf_avionics::map_clip`) for `shared/cockpit/mfd.gd`'s TSD,
//! `f16_mfd.gd`'s HSD and `pcd_formats.gd`'s TSD (its rings only). The cockpit holds one (`cockpit.map_clip`), filled
//! once from map.json; a draw with the same transform and window as the last one gets the last result back.

use godot::prelude::*;
use iaf_avionics::map_clip::{MapClip, Win, Xform};

fn xform(t: Transform2D) -> Xform {
    [t.a.x, t.a.y, t.b.x, t.b.y, t.origin.x, t.origin.y]
}

fn win(r: Rect2) -> Win {
    [r.position.x, r.position.y, r.size.x, r.size.y]
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafMapClip {
    map: MapClip,
    fill_key: Option<(Xform, Win, f32)>,
    fill: VarDictionary,
    rings_key: Option<(Xform, Win)>,
    rings: Array<PackedVector2Array>,
}

#[godot_api]
impl IafMapClip {
    /// Adds a polygon (world metres) and its colour.
    #[func]
    fn push(&mut self, points: PackedVector2Array, color: Color) {
        self.map.push(points.as_slice().iter().map(|p| [p.x, p.y]).collect(), [color.r, color.g, color.b, color.a]);
        self.fill_key = None;
        self.rings_key = None;
    }

    #[func]
    fn is_empty(&self) -> bool {
        self.map.is_empty()
    }

    /// The fill inside `win` moved by `xf`, its colours darkened by `dim`: {points, indices, colors} for
    /// `RenderingServer.canvas_item_add_triangle_array`.
    #[func]
    fn fill(&mut self, xf: Transform2D, win: Rect2, dim: f32) -> VarDictionary {
        let key = (xform(xf), self::win(win), dim);
        if self.fill_key != Some(key) {
            let f = self.map.fill(&key.0, &key.1, dim);
            let points: PackedVector2Array = f.points.iter().map(|p| Vector2::new(p[0], p[1])).collect();
            let indices: PackedInt32Array = f.indices.iter().map(|&i| i as i32).collect();
            let colors: PackedColorArray = f.colors.iter().map(|c| Color::from_rgba(c[0], c[1], c[2], c[3])).collect();
            self.fill = vdict! { "points" => &points, "indices" => &indices, "colors" => &colors };
            self.fill_key = Some(key);
        }
        self.fill.clone()
    }

    /// The rings (closed) whose bounds overlap `win`, moved by `xf`, for `Geometry2D.intersect_polyline_with_polygon`.
    #[func]
    fn rings(&mut self, xf: Transform2D, win: Rect2) -> Array<PackedVector2Array> {
        let key = (xform(xf), self::win(win));
        if self.rings_key != Some(key) {
            self.rings = self
                .map
                .rings(&key.0, &key.1)
                .iter()
                .map(|r| r.iter().map(|p| Vector2::new(p[0], p[1])).collect::<PackedVector2Array>())
                .collect();
            self.rings_key = Some(key);
        }
        self.rings.clone()
    }
}
