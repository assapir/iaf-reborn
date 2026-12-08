//! `IafLod`: the terrain's quadtree walk (iaf_avionics::lod) for `shared/terrain/terrain.gd` `_reselect` / `_evict`.

use godot::prelude::*;
use iaf_avionics::lod::{Config, Key, Lod, Look, Node, Params};

use crate::world::{get, num};

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct IafLod {
    lod: Lod,
}

fn key(k: Vector4i) -> Key {
    (k.x, k.y, k.z, k.w)
}

fn key_v(k: Key) -> Vector4i {
    Vector4i::new(k.0, k.1, k.2, k.3)
}

fn node_v(n: Node) -> Vector3i {
    Vector3i::new(n.0, n.1, n.2)
}

#[godot_api]
impl IafLod {
    /// The tree: {span0, theatre ([east, south] limits in terrain units), root_level, height_level, extra (a tree
    /// beside the theatre), m_per_unit, x_shift, y_shift}; the colour nodes as (x, y, level) triples.
    #[func]
    fn create(cfg: VarDictionary, colour: PackedInt32Array) -> Gd<Self> {
        let f = |k: &str| num(&cfg, k).unwrap_or_default();
        let t = get::<PackedFloat64Array>(&cfg, "theatre").unwrap_or_default();
        let mut lod = Lod::new(Config {
            span0: f("span0"),
            theatre: [t.get(0).unwrap_or_default(), t.get(1).unwrap_or_default()],
            root_level: f("root_level") as i32,
            height_level: f("height_level") as i32,
            extra: get(&cfg, "extra").unwrap_or(false),
            m_per_unit: f("m_per_unit"),
            x_shift: f("x_shift"),
            y_shift: f("y_shift"),
        });
        for n in colour.as_slice().as_chunks::<3>().0 {
            lod.add_colour_node((n[0], n[1], n[2]));
        }
        Gd::from_object(IafLod { lod })
    }

    /// A texture loaded (`now` its use, ms).
    #[func]
    fn loaded(&mut self, k: Vector4i, now: i64) {
        self.lod.loaded(key(k), now);
    }

    /// One choice: `p` {eye (terrain units, height above the ground), origin, looks ([from, dir, cos, zoom, height]
    /// each), view_range, near_range, detail, under (the focus in terrain units), extra_heights (PackedVector2Array,
    /// terrain units), now (ms)} -> {selected {Vector3i: true}, wanted {Vector4i: distance}, near {Vector4i: loaded},
    /// blocked, blocked_near}.
    #[func]
    fn select(&mut self, p: VarDictionary) -> VarDictionary {
        let f = |k: &str| num(&p, k).unwrap_or_default();
        let v3 = |v: Vector3| [v.x, v.y, v.z];
        let looks = get::<VarArray>(&p, "looks")
            .unwrap_or_default()
            .iter_shared()
            .filter_map(|l| l.try_to::<VarArray>().ok())
            .map(|l| {
                let n = |i: usize| {
                    l.get(i)
                        .and_then(|v| v.try_to::<f64>().ok().or_else(|| v.try_to::<i64>().ok().map(|x| x as f64)))
                        .unwrap_or_default()
                };
                let v = |i: usize| l.get(i).and_then(|v| v.try_to::<Vector3>().ok()).unwrap_or_default();
                Look { from: v3(v(0)), dir: v3(v(1)), cos: n(2), zoom: n(3), height: n(4) }
            })
            .collect();
        let v2 = |v: Vector2| [v.x, v.y];
        let params = Params {
            eye: v3(get(&p, "eye").unwrap_or_default()),
            origin: v2(get(&p, "origin").unwrap_or_default()),
            looks,
            view_range: f("view_range"),
            near_range: f("near_range"),
            detail: f("detail"),
            under: v2(get(&p, "under").unwrap_or_default()),
            extra_heights: get::<PackedVector2Array>(&p, "extra_heights")
                .unwrap_or_default()
                .as_slice()
                .iter()
                .map(|&v| v2(v))
                .collect(),
            now: f("now") as i64,
        };
        let c = self.lod.select(&params);
        let mut selected = VarDictionary::new();
        for n in c.selected {
            selected.set(node_v(n), true);
        }
        let mut wanted = VarDictionary::new();
        for (k, d) in c.wanted {
            wanted.set(key_v(k), d);
        }
        let mut near = VarDictionary::new();
        for (k, have) in c.near {
            near.set(key_v(k), have);
        }
        vdict! {
            "selected" => &selected, "wanted" => &wanted, "near" => &near, "blocked" => c.blocked,
            "blocked_near" => c.blocked_near,
        }
    }

    /// The loaded textures to drop at `now` (unused for EVICT_MS, not under a drawn node; `drawn`: the last choice's
    /// nodes are drawn).
    #[func]
    fn evict(&mut self, now: i64, drawn: bool) -> Array<Vector4i> {
        self.lod.evict(now, drawn).into_iter().map(key_v).collect()
    }
}
