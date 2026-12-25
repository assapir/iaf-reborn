//! `IafCockpit3d`: the 3D cockpit's rules each frame (`iaf_avionics::cockpit3d`) for `shared/cockpit/cockpit3d.gd`:
//! one `step` a frame gives the parts that moved and their transforms, the lamps lit and the textures' scrolls; the
//! script applies them to the nodes and materials. `pfl_faults` is the pilot fault list's rows for
//! `cockpit3d_display.gd`.

use godot::prelude::*;
use iaf_avionics::cockpit3d::{self as c3, Cockpit3d, Frame, Map, Rec, Scroll, Xf};

fn f32s(v: &Variant) -> [f32; 3] {
    let a = v.try_to::<VarArray>().unwrap_or_default();
    let n = |i: usize| a.get(i).map_or(0.0, |x| num(&x)) as f32;
    [n(0), n(1), n(2)]
}

fn num(v: &Variant) -> f64 {
    v.try_to::<f64>()
        .ok()
        .or_else(|| v.try_to::<i64>().ok().map(|i| i as f64))
        .or_else(|| v.try_to::<bool>().ok().map(|b| if b { 1.0 } else { 0.0 }))
        .unwrap_or(f64::NAN)
}

fn field(d: &VarDictionary, k: &str, or: f64) -> f64 {
    d.get(k).map_or(or, |v| num(&v))
}

fn recs(list: &VarArray) -> Vec<Rec> {
    list.iter_shared()
        .filter_map(|r| r.try_to::<VarDictionary>().ok())
        .map(|r| {
            let table = r.get("table").and_then(|t| t.try_to::<VarArray>().ok());
            let map = match table {
                Some(t) => Map::Table(
                    t.iter_shared()
                        .map(|p| {
                            let p = p.try_to::<VarArray>().unwrap_or_default();
                            (p.get(0).map_or(0.0, |x| num(&x)), p.get(1).map_or(0.0, |x| num(&x)))
                        })
                        .collect(),
                ),
                None => Map::Linear {
                    factor: field(&r, "factor", 0.0),
                    offset: field(&r, "offset", 0.0),
                    min: field(&r, "min", f64::NEG_INFINITY),
                    max: field(&r, "max", f64::INFINITY),
                },
            };
            Rec {
                prop: r.get("prop").map(|p| p.to_string()).unwrap_or_default(),
                translate: r.get("type").is_some_and(|t| t.to_string() == "translate"),
                axis: r.get("axis").map_or([0.0; 3], |a| f32s(&a)),
                centre: r.get("centre").map_or([0.0; 3], |a| f32s(&a)),
                map,
            }
        })
        .collect()
}

fn xf_of(t: Transform3D) -> Xf {
    let r = t.basis.rows;
    let o = t.origin;
    [r[0].x, r[0].y, r[0].z, r[1].x, r[1].y, r[1].z, r[2].x, r[2].y, r[2].z, o.x, o.y, o.z]
}

fn transform(x: &Xf) -> Transform3D {
    let v = |i: usize| Vector3::new(x[i], x[i + 1], x[i + 2]);
    Transform3D::new(Basis::from_rows(v(0), v(3), v(6)), v(9))
}

fn flags(a: &VarArray) -> Vec<bool> {
    a.iter_shared().map(|v| v.booleanize()).collect()
}

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct IafCockpit3d {
    c: Cockpit3d,
    /// The switch names as dictionary keys.
    keys: Vec<Variant>,
}

impl IafCockpit3d {
    fn switches(&mut self, d: &VarDictionary) -> Vec<f64> {
        if self.keys.len() != self.c.switch_names().len() {
            self.keys = self.c.switch_names().iter().map(|n| GString::from(n.as_str()).to_variant()).collect();
        }
        self.keys.iter().map(|k| d.get(k).map_or(f64::NAN, |v| num(&v))).collect()
    }
}

#[godot_api]
impl IafCockpit3d {
    /// A cockpit whose switches are the properties `switch_props` (cockpit3d.gd SWITCH_PROPS, the model's controls).
    #[func]
    fn create(switch_props: PackedStringArray) -> Gd<Self> {
        let c = Cockpit3d::new(switch_props.as_slice().iter().map(|s| s.to_string()));
        Gd::from_object(Self { c, keys: vec![] })
    }

    /// The inputs' names, in the order `step` takes them.
    #[func]
    fn input_names() -> PackedStringArray {
        c3::INPUTS.iter().map(|s| GString::from(*s)).collect()
    }

    /// An animated part: its rest transform and records (<model>.json `animations`, outermost first). Its index.
    #[func]
    fn add_anim(&mut self, rest: Transform3D, records: VarArray) -> i64 {
        self.c.add_anim(xf_of(rest), recs(&records)) as i64
    }

    /// A scrolled texture's records (<model>.json `textures`).
    #[func]
    fn add_scroll(&mut self, records: VarArray) {
        let list = records
            .iter_shared()
            .filter_map(|r| r.try_to::<VarDictionary>().ok())
            .map(|r| {
                let axis = r.get("axis").and_then(|a| a.try_to::<VarArray>().ok()).unwrap_or_default();
                let n = |i: usize| axis.get(i).map_or(0.0, |x| num(&x));
                Scroll {
                    prop: r.get("prop").map(|p| p.to_string()).unwrap_or_default(),
                    axis: [n(0), n(1)],
                    factor: field(&r, "factor", 0.0),
                    offset: field(&r, "offset", 0.0),
                }
            })
            .collect();
        self.c.add_scroll(list);
    }

    /// The lamp keys `step` reports, in order.
    #[func]
    fn set_lamps(&mut self, keys: PackedStringArray) {
        self.c.set_lamps(&keys.as_slice().iter().map(|k| k.to_string()).collect::<Vec<_>>());
    }

    /// The frame: `inputs` (input_names' order), the cockpit's `switches`, the fault list's `flags` (cockpit.gd
    /// pfl_flags); `forget` drops the F-ACK'd faults no longer reported. [the indices of the parts that moved
    /// (PackedInt32Array), their transforms (Array), each lamp key lit (PackedByteArray), the scrolls' UV offsets
    /// (PackedVector3Array)].
    #[func]
    fn step(&mut self, inputs: PackedFloat64Array, switches: VarDictionary, flags: VarArray, forget: bool) -> VarArray {
        if inputs.len() != c3::INPUTS.len() {
            godot_error!("IafCockpit3d.step: {} inputs, not {}", inputs.len(), c3::INPUTS.len());
            return VarArray::new();
        }
        let sw = self.switches(&switches);
        let flags = self::flags(&flags);
        let f = Frame { inputs: inputs.as_slice(), switches: &sw, flags: &flags };
        let moved = self.c.animate(&f);
        let idx: PackedInt32Array = moved.iter().map(|m| m.0 as i32).collect();
        let xfs: Array<Transform3D> = moved.iter().map(|m| transform(&m.1)).collect();
        let lit: PackedByteArray = self.c.lamps(&f, forget).into_iter().map(u8::from).collect();
        let scrolls: PackedVector3Array = self.c.scrolls(&f).iter().map(|o| Vector3::new(o[0], o[1], 0.0)).collect();
        varray![&idx, &xfs, &lit, &scrolls]
    }

    /// FlightGear's property `p` for these inputs and switches (tests).
    #[func]
    fn prop(&mut self, p: GString, inputs: PackedFloat64Array, switches: VarDictionary) -> f64 {
        let get = |n: &str| switches.get(n).map_or(f64::NAN, |v| num(&v));
        self.c.prop(&p.to_string(), inputs.as_slice(), &get)
    }

    /// Animation record `record`'s angle (deg; a translate's distance, m) for these inputs and switches.
    #[func]
    fn angle(&mut self, record: VarDictionary, inputs: PackedFloat64Array, switches: VarDictionary) -> f64 {
        let get = |n: &str| switches.get(n).map_or(f64::NAN, |v| num(&v));
        match recs(&varray![&record]).first() {
            Some(r) => self.c.angle(r, inputs.as_slice(), &get),
            None => 0.0,
        }
    }

    /// Lamp `key` lit by these inputs, the power aside (tests).
    #[func]
    fn lamp_on(&mut self, key: GString, inputs: PackedFloat64Array, switches: VarDictionary, flags: VarArray) -> bool {
        let sw = self.switches(&switches);
        let flags = self::flags(&flags);
        self.c.lamp_on(&key.to_string(), &Frame { inputs: inputs.as_slice(), switches: &sw, flags: &flags })
    }

    /// Each of `keys` lit by these inputs, the power aside, 1 or 0 (the F-15I's voice warnings, one call a frame).
    #[func]
    fn lamps_on(
        &mut self,
        keys: PackedStringArray,
        inputs: PackedFloat64Array,
        switches: VarDictionary,
        flags: VarArray,
    ) -> PackedByteArray {
        let sw = self.switches(&switches);
        let flags = self::flags(&flags);
        let f = Frame { inputs: inputs.as_slice(), switches: &sw, flags: &flags };
        let on: Vec<u8> = keys.as_slice().iter().map(|k| u8::from(self.c.lamp_on(&k.to_string(), &f))).collect();
        PackedByteArray::from(on.as_slice())
    }

    /// The caution lamps lit: key -> acknowledged (tests).
    #[func]
    fn cautions(&self) -> VarDictionary {
        let mut d = VarDictionary::new();
        for (k, acked) in self.c.cautions() {
            d.set(k, acked);
        }
        d
    }

    /// The F-15I's WARNING CAUTION, INST PNL and STORM FLOOD knobs (0..1): the light of the lamps (x), MASTER CAUTION (y)
    /// and LOCK / SHOOT (z).
    #[func]
    fn warn_lights(&mut self, knob: f64, inst: f64, flood: f64, power: bool) -> Vector3 {
        let [a, b, c] = self.c.warn_lights(knob, inst, flood, power);
        Vector3::new(a as f32, b as f32, c as f32)
    }

    /// The jet's own cautions on this frame (the F-15I's `IafFlight.f15_cautions`): each new one lights MASTER CAUTION
    /// until it is pushed.
    #[func]
    fn set_jet_cautions(&mut self, names: PackedStringArray) {
        self.c.set_jet_cautions(&names.as_slice().iter().map(|n| n.to_string()).collect::<Vec<_>>());
    }

    /// MASTER CAUTION puts the HYD light out too (airframe.json `hyd_light_resets`).
    #[func]
    fn set_hyd_light_resets(&mut self, on: bool) {
        self.c.hyd_light_resets = on;
    }

    /// MASTER CAUTION (or, `elec`, the ELEC panel's CAUTION RESET) pushed.
    #[func]
    fn acknowledge(&mut self, elec: bool) {
        self.c.acknowledge(elec);
    }

    /// F-ACK: the fault rows `rows` (pfl_faults' fourth field) acknowledged.
    #[func]
    fn ack_faults(&mut self, rows: PackedInt32Array) {
        self.c.ack_faults(&rows.as_slice().iter().map(|&r| r.max(0) as usize).collect::<Vec<_>>());
    }

    /// The pilot fault list's rows active in `flags`: [the flags that raise it, its class, its line, its row].
    #[func]
    fn pfl_faults(flags: VarArray) -> VarArray {
        c3::pfl_faults(&self::flags(&flags))
            .into_iter()
            .map(|r| {
                let (ids, class, text) = c3::FAULTS[r];
                let ids: PackedInt32Array = ids.iter().map(|&i| i as i32).collect();
                varray![&ids, class as i64, &GString::from(text), r as i64].to_variant()
            })
            .collect()
    }
}
