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
    /// height_scale, m_per_unit, x_shift, y_shift, bounds (world x0, y0, x1, y1; optional), theatre (its size in
    /// terrain units; optional), extras (the trees beside it; optional)} (terrain.gd).
    #[func]
    fn set_meta_at(tree: i64, m: VarDictionary) {
        let f = |k: &str| num(&m, k).unwrap_or(0.0);
        let arr = |k: &str| {
            m.get(k).and_then(|v| v.try_to::<PackedFloat64Array>().ok()).map(|a| a.to_vec()).unwrap_or_default()
        };
        let b = arr("bounds");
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
                theatre: arr("theatre").try_into().unwrap_or([0.0; 2]),
                extras: f("extras") as usize,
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

    /// `add_at` by the terrain instance `holder` (its instance id): `at_scene` asks for the nodes of one instance.
    #[func]
    fn add_held(tree: i64, i: i64, j: i64, width: i64, rg8: PackedByteArray, holder: i64) {
        FIELD.write().unwrap().add_held(tree.max(0) as usize, i, j, width as usize, rg8.as_slice(), holder);
    }

    #[func]
    fn remove_held(tree: i64, i: i64, j: i64, holder: i64) {
        FIELD.write().unwrap().remove_held(tree.max(0) as usize, i, j, holder);
    }

    /// terrain.gd `height_at`: the height under the scene point `p` with the terrain's world `origin`, from the nodes
    /// the terrain instances `holders` hold (the theatre's, then each tree's beside it); null where none is loaded.
    /// `tree` > 0: a tree beside the theatre asks for its own nodes only (holders[0] its id).
    #[func]
    fn at_scene(p: Vector3, origin: Vector2, holders: PackedInt64Array, tree: i64) -> Variant {
        let f = FIELD.read().unwrap();
        let h = if tree > 0 {
            f.height_scene_tree(tree as usize, p.x, p.z, origin.x, origin.y, holders.get(0).unwrap_or_default())
        } else {
            f.height_scene(p.x, p.z, origin.x, origin.y, holders.as_slice())
        };
        h.map_or(Variant::nil(), |h| h.to_variant())
    }

    /// terrain_view.gd `scene_ground`: `at_scene` plus the scenery's roofs and trees standing there; null where no node
    /// is loaded.
    #[func]
    fn ground_scene(p: Vector3, origin: Vector2, holders: PackedInt64Array) -> Variant {
        scene_ground(p.x, p.y, p.z, origin, holders.as_slice()).map_or(Variant::nil(), |h| h.to_variant())
    }

    /// The height at a world point (X east, Y north), null where no node is loaded.
    #[func]
    fn height(w: Vector3) -> Variant {
        FIELD.read().unwrap().height(vec3(w)).map_or(Variant::nil(), |h| h.to_variant())
    }
}

/// terrain_view.gd `scene_ground` in GDScript's float math: the terrain under the scene point (`x`, `y`, `z`) with the
/// world `origin`, plus `IafScenery.top` at its world point (`scene_to_world`, rounded to a Vector3's f32).
/// `holders`: the terrain instances whose nodes answer (`IafHeights.at_scene`).
pub fn scene_ground(x: f32, y: f32, z: f32, origin: Vector2, holders: &[i64]) -> Option<f64> {
    let h = FIELD.read().unwrap().height_scene(x, z, origin.x, origin.y, holders)?;
    let w = Vector3::new((f64::from(origin.x) + f64::from(x)) as f32, (f64::from(origin.y) - f64::from(z)) as f32, y);
    Some(h + crate::scenery::top(w))
}
