//! `IafHeights`: the terrain height field (iaf_avionics::heights) `terrain.gd` feeds with its full-detail height nodes,
//! read by every `world::terrain` lookup of `mission_ground` without a call back into GDScript.

use std::sync::{LazyLock, RwLock};

use godot::prelude::*;
use iaf_avionics::heights::{HeightField, Meta};

use crate::world::{num, vec3};

/// One field for the process: the terrain is the same data whichever instance streams it.
pub static FIELD: LazyLock<RwLock<HeightField>> = LazyLock::new(Default::default);

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct IafHeights {}

#[godot_api]
impl IafHeights {
    /// Tree `tree`'s (0 the theatre, 1… the trees beside it: terrain.gd `extra`) {node_pixels, span, sea_level_raw,
    /// height_scale, m_per_unit, x_shift, y_shift, bounds (world x0, y0, x1, y1; optional)} (terrain.gd).
    #[func]
    fn set_meta_at(tree: i64, m: VarDictionary) {
        let f = |k: &str| num(&m, k).unwrap_or(0.0);
        let b: Vec<f64> =
            m.get("bounds").and_then(|v| v.try_to::<PackedFloat64Array>().ok()).map(|a| a.to_vec()).unwrap_or_default();
        let mut field = FIELD.write().unwrap();
        let t = tree.max(0) as usize;
        field.set_meta_at(
            t,
            Meta {
                node_pixels: f("node_pixels") as usize,
                span: f("span"),
                sea_level_raw: f("sea_level_raw"),
                height_scale: f("height_scale"),
                m_per_unit: f("m_per_unit"),
                x_shift: f("x_shift"),
                y_shift: f("y_shift"),
            },
        );
        field.set_bounds_at(t, b.try_into().unwrap_or([0.0; 4]));
    }

    /// A height node's RG8 image bytes in tree `tree`, loaded by a terrain instance.
    #[func]
    fn add_at(tree: i64, i: i64, j: i64, width: i64, rg8: PackedByteArray) {
        FIELD.write().unwrap().add_at(tree.max(0) as usize, i, j, width as usize, rg8.as_slice());
    }

    #[func]
    fn remove_at(tree: i64, i: i64, j: i64) {
        FIELD.write().unwrap().remove_at(tree.max(0) as usize, i, j);
    }

    /// The height at a world point (X east, Y north), null where no node is loaded.
    #[func]
    fn height(w: Vector3) -> Variant {
        FIELD.read().unwrap().height(vec3(w)).map_or(Variant::nil(), |h| h.to_variant())
    }
}
