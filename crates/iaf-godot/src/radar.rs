//! `IafRadar`: the player's radar (`iaf_avionics::radar`, docs/radar.md) for `shared/weapons/radar.gd`.
//!
//! `set_input` hands over the own jet, the units and the terrain before a call that can scan; `state()` and
//! `events()` read the result back.

use crate::world::{Keys, get, num, rcs, terrain, vec3, vector3};
use godot::prelude::*;
use iaf_avionics::radar::{Contact, Event, Fcr, GroundFrame, Input, Mode, Own, Radar, Runway, Tms, Unit};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct IafRadar {
    radar: Option<Radar>,
    own: Own,
    units: Vec<Unit>,
    terrain: Option<Callable>,
}

impl IafRadar {
    /// Runs `f` on the radar with the last input; a no-op before `setup`.
    fn with<R: Default>(&mut self, f: impl FnOnce(&mut Radar, &Input) -> R) -> R {
        let terrain = terrain(self.terrain.clone());
        // The bare height field for the A-G picture where the terrain is the mission's ground (no roofs or trees): the
        // picture paints on its own thread with it.
        fn field(p: iaf_avionics::vec3::Vec3) -> Option<f64> {
            crate::heights::FIELD.read().unwrap().height(p)
        }
        let mg = self.terrain.as_ref().and_then(Callable::method_name).is_some_and(|m| m == "mission_ground");
        let bare = if mg { Some(field as fn(_) -> _) } else { None };
        let input = Input { own: self.own, units: &self.units, terrain: &terrain, bare };
        self.radar.as_mut().map(|r| f(r, &input)).unwrap_or_default()
    }
}

fn contact(r: &Radar, c: &Contact) -> VarDictionary {
    vdict! {
        "key" => c.key.as_str(),
        "pos" => vector3(c.pos),
        "heading" => c.heading,
        "locked" => r.is_locked(c),
        "selected" => r.is_selected(c),
        "hostile" => c.hostile,
        "prio" => c.priority(),
        "aspect" => c.aspect,
        "az" => c.az,
        "el" => c.el,
        "dist" => c.dist,
        "speed" => c.speed_kt,
        "type" => c.type_code,
        "alt" => c.pos.z,
        "mach" => c.mach,
        "raid" => i64::from(c.raid),
        "closure" => c.closure_kt,
        "age" => r.now() - c.seen,
        "scope" => { let (x, y) = r.scope_xy(c); Vector2::new(x as f32, y as f32) },
    }
}

fn record(r: &Radar, c: Option<&Contact>) -> VarDictionary {
    c.map(|c| contact(r, c)).unwrap_or_default()
}

fn frame(f: Option<GroundFrame>) -> VarDictionary {
    f.map_or_else(VarDictionary::new, |f| {
        vdict! {
            "centre" => vector3(f.centre),
            "yaw" => f.yaw,
            "k" => f.k,
            "sym" => Vector2::new(f.sym.0 as f32, f.sym.1 as f32),
        }
    })
}

/// The A/G PVU page: {on, mn (the MN is the source), settled, src [GS, N/S, E/W kt], radar [the same], updates}.
fn pvu(a: &iaf_avionics::radar::Apg70, r: &Radar) -> VarDictionary {
    let col = |c: [f64; 3]| c.iter().map(|&v| v as f32).collect::<PackedFloat32Array>();
    let (settled, src, rad) = r.pvu_view().unwrap_or_default();
    vdict! {
        "on" => a.pvu.on,
        "mn" => a.pvu.source == iaf_avionics::pvu::Source::Mn,
        "started" => a.pvu.started,
        "settled" => settled,
        "src" => &col(src),
        "radar" => &col(rad),
        "updates" => i64::from(a.pvu.updates),
    }
}

/// The real FCR's A-G state ({} outside A-G): name (OSB 1), fov (OSB 3's legend), zoom, frame (the display's
/// {centre, yaw, k (m per MFD px), sym (MFD px of the centre)}), cursor (MFD px), ground (the cursor's world point),
/// frozen, snowplow, tgt, agr (the slant range m, -1 none), pic {serial, frame, window (x, y, w, h)}.
fn ag(r: &Radar, x: &iaf_avionics::radar::Real) -> VarDictionary {
    let Some(name) = r.ag_mode() else { return VarDictionary::new() };
    let (wx, wy, ww, wh) = iaf_avionics::radar::PIC_WINDOW;
    let px = |p: Option<(f64, f64)>| p.map_or(Variant::nil(), |(a, b)| Vector2::new(a as f32, b as f32).to_variant());
    vdict! {
        "name" => name,
        "fov" => iaf_avionics::radar::AG_FOV[x.fov].0,
        "zoom" => r.zoom(),
        "frame" => &frame(r.ground_frame()),
        "cursor" => &px(r.ground_cursor_px()),
        "ground" => &x.ground.map_or(Variant::nil(), |g| vector3(g).to_variant()),
        "frozen" => x.frozen.is_some(),
        "snowplow" => x.snowplow,
        "tgt" => x.tgt,
        "agr" => x.agr.unwrap_or(-1.0),
        "pic" => &vdict! {
            "serial" => x.picture.serial as i64,
            "frame" => &frame(x.picture.frame),
            "window" => Rect2::new(Vector2::new(wx as f32, wy as f32), Vector2::new(ww as f32, wh as f32)),
        },
    }
}

fn unit(u: &VarDictionary) -> Unit {
    Unit {
        key: get::<GString>(u, "key").unwrap_or_default().to_string(),
        pos: vec3(get(u, "pos").unwrap_or_default()),
        vel: vec3(get(u, "vel").unwrap_or_default()),
        class: get(u, "klass").unwrap_or(-1),
        state: get(u, "state").unwrap_or(1),
        coll_radius: get(u, "coll_radius").unwrap_or_default(),
        heading: get(u, "heading").unwrap_or_default(),
        type_code: get(u, "type").unwrap_or(-1),
        hostile: get(u, "hostile").unwrap_or(true),
        rcs: rcs(u, "rcs"),
        jam: num(u, "jam").unwrap_or(0.0),
    }
}

#[godot_api]
impl IafRadar {
    /// Create (`FUN_004ace60`) for cockpit index `cockpit` (`FUN_00447e70`); `lrs_nm` > 0: the LRS / STT detection
    /// range (Weapon data Real); `sam_tracks` > 0: ours, the real F-16 FCR (the aircraft definition's `radar.fcr`);
    /// `ours`: Modern IAF's power rules.
    #[func]
    fn setup(&mut self, cockpit: i64, lrs_nm: f64, sam_tracks: i64, ours: bool) {
        let fcr = usize::try_from(sam_tracks).ok().filter(|&n| n > 0).map(|sam_tracks| Fcr { sam_tracks });
        let lrs = (lrs_nm > 0.0).then_some(lrs_nm);
        self.radar = Some(Radar::new(usize::try_from(cockpit).unwrap_or(1), lrs, fcr, ours));
    }

    /// The own jet {pos, fwd, yaw, up, vel, wow, steer (the steerpoint, absent: none)}, the units [{key, pos, vel,
    /// klass, state, coll_radius, heading, type, hostile, rcs (an airframe-style `rcs`; absent: the tables' ranges)}]
    /// and the terrain (Callable(Vector3) -> float or null) for the next calls.
    #[func]
    fn set_input(&mut self, own: VarDictionary, units: VarArray, terrain: Callable) {
        self.own = Own {
            pos: vec3(get(&own, "pos").unwrap_or_default()),
            fwd: vec3(get(&own, "fwd").unwrap_or_default()),
            yaw: get(&own, "yaw").unwrap_or_default(),
            up: vec3(get(&own, "up").unwrap_or_default()),
            vel: vec3(get(&own, "vel").unwrap_or_default()),
            wow: get(&own, "wow").unwrap_or_default(),
            steer: get::<Vector3>(&own, "steer").map(vec3),
        };
        self.units = units.iter_shared().filter_map(|v| v.try_to::<VarDictionary>().ok()).map(|u| unit(&u)).collect();
        self.terrain = Some(terrain);
    }

    /// `set_input` with the weapons' unit records (`units`) as they are: [{key, pos, vel, hostile, ent}], the rest read
    /// from each entity (klass, state, coll_radius, heading, type_code, rcs, jam).
    #[func]
    fn set_input_units(&mut self, own: VarDictionary, units: VarArray, terrain: Callable) {
        self.set_input(own, VarArray::new(), terrain);
        let k = Keys::new([
            "key",
            "pos",
            "vel",
            "hostile",
            "ent",
            "klass",
            "state",
            "coll_radius",
            "heading",
            "type_code",
            "rcs",
            "jam",
        ]);
        self.units = units
            .iter_shared()
            .filter_map(|v| v.try_to::<VarDictionary>().ok())
            .map(|u| {
                let e: VarDictionary = k.get(&u, 4).try_to().unwrap_or_default();
                Unit {
                    key: k.get(&u, 0).try_to::<GString>().unwrap_or_default().to_string(),
                    pos: vec3(k.get(&u, 1).try_to().unwrap_or_default()),
                    vel: vec3(k.get(&u, 2).try_to().unwrap_or_default()),
                    // Ints and floats either way, as GDScript's int() / float() took them.
                    class: k.num(&e, 5).map_or(-1, |x| x as i64),
                    state: k.num(&e, 6).map_or(1, |x| x as i64),
                    coll_radius: k.num(&e, 7).unwrap_or_default(),
                    heading: k.num(&e, 8).unwrap_or_default(),
                    type_code: k.num(&e, 9).map_or(-1, |x| x as i64),
                    hostile: k.get(&u, 3).try_to().unwrap_or(true),
                    rcs: if k.get(&e, 10).is_nil() { None } else { rcs(&e, "rcs") },
                    jam: k.num(&e, 11).unwrap_or(0.0),
                }
            })
            .collect();
    }

    /// `set_input` with the units of `store` (`IafEntities`, refreshed for this update) read in Rust.
    #[func]
    fn set_input_store(&mut self, own: VarDictionary, store: Gd<crate::entities::IafEntities>, terrain: Callable) {
        self.set_input(own, VarArray::new(), terrain);
        self.units = store.bind().radar_units();
    }

    /// The units of the last input, as text (IAF_ENT_CHECK compares two inputs).
    #[func]
    fn units_text(&self) -> GString {
        GString::from(format!("{:?}", self.units).as_str())
    }

    /// The weapons' unit list (player_weapons.gd `_units`): every entity of `entities` with a model other than the
    /// player, shown and not exploded (state 5), as {key, pos (world: its position at the altitude it stands, with its
    /// lift), vel, afterburner (an AI jet's FM afterburner stage > 0), ent, hostile (not on the side of `player`, the
    /// player's entity ({} none: sides 2 / 3)), half_span (the entity's, else `half_span_of(ent, node)`)}.
    #[func]
    fn units(entities: VarDictionary, player: VarDictionary, half_span_of: Callable) -> VarArray {
        let k = Keys::new([
            "player",
            "node",
            "visible",
            "state",
            "pilot",
            "world",
            "alt",
            "lift",
            "side",
            "half_span",
            "key",
            "vel",
            "afterburner",
            "ent",
            "hostile",
            "pos",
        ]);
        let num = |v: Variant| v.try_to::<f64>().ok().or_else(|| v.try_to::<i64>().ok().map(|i| i as f64));
        let side = |e: &VarDictionary| k.get(e, 8).try_to::<i64>().unwrap_or(0);
        let own_side = (!player.is_empty()).then(|| side(&player));
        let mut out = VarArray::new();
        for (_, v) in entities.iter_shared() {
            let Ok(e) = v.try_to::<VarDictionary>() else { continue };
            let node = k.get(&e, 1);
            // A freed node is null too (booleanize), as GDScript's `== null` took it.
            if k.get(&e, 0).try_to().unwrap_or(false)
                || !node.booleanize()
                || !k.get(&e, 2).try_to().unwrap_or(false)
                || k.num(&e, 3) == Some(5.0)
            {
                continue;
            }
            let pilot = k.get(&e, 4);
            let ab = !pilot.is_nil() && {
                let st = pilot.call("state", &[]).try_to::<VarDictionary>().unwrap_or_default();
                st.get("afterburner").and_then(|v| v.try_to::<i64>().ok()).unwrap_or(0) > 0
            };
            let w: Vector3 = k.get(&e, 5).try_to().unwrap_or_default();
            let alt = num(k.get(&e, 6)).unwrap_or(f64::from(w.z)) + num(k.get(&e, 7)).unwrap_or(0.0);
            let hostile = match own_side {
                Some(s) => side(&e) != s,
                None => matches!(side(&e), 2 | 3),
            };
            let half = match num(k.get(&e, 9)) {
                Some(h) => h,
                None => num(half_span_of.call(&[e.to_variant(), node])).unwrap_or(0.0),
            };
            let mut u = VarDictionary::new();
            u.set(&k.0[10], &k.get(&e, 10));
            u.set(&k.0[15], &Vector3::new(w.x, w.y, alt as f32).to_variant());
            u.set(&k.0[11], &k.get(&e, 11));
            u.set(&k.0[12], &ab.to_variant());
            u.set(&k.0[13], &v);
            u.set(&k.0[14], &hostile.to_variant());
            u.set(&k.0[9], &half.to_variant());
            out.push(&u.to_variant());
        }
        out
    }

    /// The terrain line of sight from `a` to `b` (world points; terrain: Callable(Vector3) -> float or null), the
    /// radar's (`iaf_avionics::radar::line_of_sight`): the ground units' sensors and fire use it too.
    #[func]
    fn line_of_sight(a: Vector3, b: Vector3, terrain: Callable) -> bool {
        iaf_avionics::radar::line_of_sight(vec3(a), vec3(b), &crate::world::terrain(Some(terrain)))
    }

    #[func]
    fn update(&mut self, now: f64) {
        self.with(|r, i| r.update(now, i));
    }

    #[func]
    fn scan(&mut self, now: f64) {
        self.with(|r, i| r.scan(now, i));
    }

    #[func]
    fn cycle_mode(&mut self, now: f64) {
        self.with(|r, i| r.cycle_mode(now, i));
    }

    /// The DGFT / MSL OVRD switch's radar mode (`radar::Mode` as its number; Radar::override_mode).
    #[func]
    fn set_mode(&mut self, mode: i64, now: f64) {
        if let Some(&m) = Mode::ALL.get(usize::try_from(mode).unwrap_or(0)) {
            self.with(|r, i| r.override_mode(m, now, i));
        }
    }

    /// The MFD RESET MENU's MSMD RESET: the canned modes, a searching radar to `mode` (`radar::Mode` as its number;
    /// Radar::canned).
    #[func]
    fn canned(&mut self, mode: i64, now: f64) {
        if let Some(&m) = Mode::ALL.get(usize::try_from(mode).unwrap_or(usize::MAX)) {
            self.with(|r, i| r.canned(m, now, i));
        }
    }

    #[func]
    fn toggle_aa_ag(&mut self, now: f64) {
        self.with(|r, i| r.toggle_aa_ag(now, i));
    }

    #[func]
    fn step_range(&mut self, step: i64, now: f64) {
        let step = if step < 0 { -1 } else { 1 };
        self.with(|r, i| r.step_range(step, now, i));
    }

    #[func]
    fn deselect(&mut self, now: f64) {
        self.with(|r, i| r.deselect(now, i));
    }

    #[func]
    fn designate(&mut self, point: Vector3, now: f64) {
        self.with(|r, i| r.designate(vec3(point), now, i));
    }

    #[func]
    fn standby(&mut self) {
        self.with(|r, _| r.standby());
    }

    #[func]
    fn boresight(&mut self, down: bool) {
        self.with(|r, _| r.boresight(down));
    }

    #[func]
    fn next_target(&mut self, forward: bool) {
        self.with(|r, _| r.next_target(forward));
    }

    #[func]
    fn lock_key(&mut self, key: GString) -> bool {
        self.with(|r, _| r.lock_key(&key.to_string()))
    }

    #[func]
    fn select_key(&mut self, key: GString) -> bool {
        self.with(|r, _| r.select_key(&key.to_string()))
    }

    #[func]
    fn lock_stt(&mut self) {
        self.with(|r, _| r.lock_stt());
    }

    #[func]
    fn toggle_exp(&mut self) {
        self.with(|r, _| r.toggle_exp());
    }

    /// Ours, the real FCR: the TMS (0 up, 1 down, 2 right, 3 left, 4 forward: the F-15I's HDR / RAM / SS).
    #[func]
    fn tms(&mut self, dir: i64, now: f64) {
        let dir = match dir {
            0 => Tms::Up,
            1 => Tms::Down,
            2 => Tms::Right,
            4 => Tms::Forward,
            _ => Tms::Left,
        };
        self.with(|r, i| r.tms(dir, now, i));
    }

    /// Ours, the real FCR: OSB 2's submode / pattern.
    #[func]
    fn cycle_submode(&mut self, now: f64) {
        self.with(|r, i| r.cycle_submode(now, i));
    }

    /// Ours, the real FCR: OSB 18 (azimuth) or OSB 17 (`bars`).
    #[func]
    fn step_scan(&mut self, bars: bool) {
        self.with(|r, _| r.step_scan(bars));
    }

    /// Ours, the real FCR: the antenna elevation thumbwheel (−1..1, 0 stops).
    #[func]
    fn set_elevation_rate(&mut self, rate: f64) {
        self.with(|r, _| r.set_slews(Some(rate), None));
    }

    /// Ours, the real FCR: the cursor's slew (x right, y up, −1..1).
    #[func]
    fn set_cursor_slew(&mut self, x: f64, y: f64) {
        self.with(|r, _| r.set_slews(None, Some((x, y))));
    }

    /// Ours, the real FCR: the cursor at a place on the scope (0..1 across, up).
    #[func]
    fn set_cursor(&mut self, x: f64, y: f64) {
        self.with(|r, _| r.set_cursor(x, y));
    }

    /// Ours, the real FCR: a press on the CNTL page's OSB.
    #[func]
    fn cntl_press(&mut self, osb: i64) {
        self.with(|r, _| r.cntl_press(osb as u8));
    }

    /// The F-15I's A/A radar format's mode legend (`radar::f15_mode`).
    #[func]
    fn f15_mode(mode: i64, vsr: bool, acm: i64) -> GString {
        iaf_avionics::radar::f15_mode(i32::try_from(mode).unwrap_or(0), vsr, acm).into()
    }

    /// The designated point moved by the cursor keys (`radar::cursor_step`).
    #[func]
    fn cursor_step(p: Vector3, own: Vector3, x: f64, y: f64, dt: f64) -> Vector3 {
        crate::world::vector3(iaf_avionics::radar::cursor_step(
            crate::world::vec3(p),
            crate::world::vec3(own),
            x,
            y,
            dt,
        ))
    }

    /// The F-15I's A/G radar format's mode legend (`radar::f15_ag_mode`).
    #[func]
    fn f15_ag_mode(name: GString, fov: GString) -> GString {
        iaf_avionics::radar::f15_ag_mode(&name.to_string(), &fov.to_string()).into()
    }

    /// The CNTL page's options: [osb, legend, values…] each, in the `cntl` state's order.
    #[func]
    fn cntl_table() -> VarArray {
        iaf_avionics::radar::CNTL
            .iter()
            .map(|(osb, name, vals)| {
                let mut a = varray![*osb as i64, *name];
                for v in vals.iter() {
                    a.push(&v.to_variant());
                }
                a.to_variant()
            })
            .collect()
    }

    /// Ours, the real FCR: OSB 4 OVRD.
    #[func]
    fn toggle_ovrd(&mut self) {
        self.with(|r, _| r.toggle_ovrd());
    }

    /// Ours, the F-15I's APG-70: a press on one of its A/A radar format's legends (`Radar::apg70_press`: prf, rgh,
    /// bcn, e1, e2, e3, chan, gmtr, flood, vi).
    #[func]
    fn apg70_press(&mut self, what: GString) {
        self.with(|r, _| r.apg70_press(&what.to_string()));
    }

    /// Ours, the F-15I's wall NCTR ENABLE switch (`Radar::nctr_enable`).
    #[func]
    fn nctr_enable(&mut self, on: bool) {
        self.with(|r, _| r.nctr_enable(on));
    }

    /// Ours, the F-15I's COOLIE switch inboard: NCTR on or off; false when it is not enabled.
    #[func]
    fn nctr_set(&mut self, on: bool) -> bool {
        self.with(|r, _| r.nctr_set(on))
    }

    /// Ours, the INS's velocity error (m/s east, north) for the A/G PVU page.
    #[func]
    fn pvu_ins(&mut self, err: Vector2) {
        self.with(|r, _| r.pvu_ins([f64::from(err.x), f64::from(err.y)]));
    }

    /// Ours, the F-15I's APG-70: the own flight's channel (0 A1, its slot's as briefed).
    #[func]
    fn set_channel(&mut self, chan: i64) {
        self.with(|r, _| r.set_channel(chan.clamp(0, 255) as u8));
    }

    /// Ours, the F-15I's APG-70: the own flight's other radars, [[world position, channel], …].
    #[func]
    fn set_interferers(&mut self, list: VarArray) {
        let list = list
            .iter_shared()
            .filter_map(|v| {
                let a = v.try_to::<VarArray>().ok()?;
                let p = a.get(0)?.try_to::<Vector3>().ok()?;
                let c = a.get(1)?.try_to::<i64>().ok()?;
                Some((vec3(p), c.clamp(0, 255) as u8))
            })
            .collect();
        self.with(|r, _| r.set_interferers(list));
    }

    /// Ours, the real FCR's A-G: a press on the GM format's OSB 7 FZ, 8 SP, 9 CZ or 10 STP / TGT.
    #[func]
    fn ag_press(&mut self, osb: i64, now: f64) {
        self.with(|r, i| r.ag_press(osb as u8, now, i));
    }

    /// Ours, the real FCR's A-G: the ground cursor on a world point (a mouse move over the display).
    #[func]
    fn set_ground_cursor(&mut self, w: Vector3) {
        self.with(|r, _| r.set_ground_cursor(vec3(w)));
    }

    /// Ours, the real FCR's AGR: a visual delivery's aim point (Vector3), null: none.
    #[func]
    fn set_agr(&mut self, at: Variant) {
        let at = at.try_to::<Vector3>().ok().map(vec3);
        self.with(|r, _| r.set_agr(at));
    }

    /// Ours, the real FCR's GM picture: the towns bright, from the scenery's cells under `dir` (city_lights.rs
    /// `want_glow`: made once on the lights thread; none until then).
    #[func]
    fn set_towns(&mut self, dir: GString) {
        crate::city_lights::want_glow(&dir.to_string());
        self.with(|r, _| r.set_towns(Some(crate::city_lights::town)));
    }

    /// Ours, the real FCR's GM picture: the runways [[x0, y0, x1, y1, width], …] it shows dark.
    #[func]
    fn set_runways(&mut self, list: VarArray) {
        let runways = list
            .iter_shared()
            .filter_map(|v| v.try_to::<PackedFloat64Array>().ok())
            .filter(|a| a.len() >= 5)
            .map(|a| Runway { a: (a[0], a[1]), b: (a[2], a[3]), half_width: a[4] / 2.0 })
            .collect();
        self.with(|r, _| r.set_runways(runways));
    }

    /// Ours, the real FCR's GM picture of the last frame: LA8 bytes over the window of `state().real.ag.window`.
    #[func]
    fn picture(&self) -> PackedByteArray {
        let Some(p) = self.radar.as_ref().and_then(|r| r.real()).map(|x| &x.picture) else {
            return PackedByteArray::new();
        };
        PackedByteArray::from(p.la8.as_slice())
    }

    #[func]
    fn set_damaged(&mut self, on: bool) {
        self.with(|r, _| r.set_damaged(on));
    }

    /// Everything the cockpit and the weapons read: mode, last_aa, aa, off, damaged, bore_held, sel_key, sel_locked,
    /// contacts, strobes (ours: the jam strobes' azimuths off the nose, rad), stt ({} none), locked ({} none: the HUD
    /// / gun / seeker target), has_lock, antenna, heading_shift, designated, desig, exp, modes {mode: {max, nm, idx}},
    /// range_index, range_m, scope_width.
    #[func]
    fn state(&self) -> VarDictionary {
        let Some(r) = &self.radar else { return VarDictionary::new() };
        let contacts: VarArray = r.contacts().iter().map(|c| contact(r, c).to_variant()).collect();
        let strobes: PackedFloat64Array = r.strobes().iter().copied().collect();
        let mut modes = VarDictionary::new();
        for (m, range) in r.ranges().iter() {
            modes.set(m as i64, &vdict! { "max" => range.max, "nm" => range.nm, "idx" => range.index });
        }
        let selection = r.selection();
        let (az, el) = r.antenna();
        let real = r.real().map_or_else(VarDictionary::new, |x| {
            let (half, bars) = x.scan(r.mode() == iaf_avionics::radar::Mode::Tws);
            let v = r.volume();
            let alt = r.cursor_alt(self.own.pos.z);
            vdict! {
                "half" => half,
                "bars" => bars,
                "elevation" => x.elevation,
                "cursor" => r.cursor_xy().map_or(Vector2::ZERO, |(cx, cy)| Vector2::new(cx as f32, cy as f32)),
                "cursor_alt" => alt.map_or(Vector2::new(f32::NAN, f32::NAN), |(h, l)| {
                    Vector2::new(h as f32, l as f32)
                }),
                "vsr" => x.vsr,
                "sam" => &x.sam.iter().map(|k| k.to_variant()).collect::<VarArray>(),
                "acm" => x.acm as i64,
                "ovrd" => x.ovrd,
                "apg70" => &x.apg70.as_ref().map_or_else(VarDictionary::new, |a| {
                    use iaf_avionics::radar::{GMTR, PRF};
                    let search = r.radiating() && matches!(r.mode(), Mode::Lrs | Mode::Tws);
                    vdict! {
                        "prf" => PRF[a.prf].0,
                        "rgh" => a.prf == 3,
                        "prf_name" => PRF[a.last_prf].0,
                        // FLOOD and BCN as working: on, radiating, in an A-A search mode.
                        "bcn" => a.bcn && search,
                        "ep" => a.ep as i64,
                        "chan" => a.channel(),
                        "gmtr" => GMTR[a.gmtr].0,
                        "flood" => a.flood && search,
                        "flood_m" => a.flood_m.unwrap_or(-1.0),
                        "flood_key" => &GString::from(a.flood_key.as_deref().unwrap_or("")),
                        "vi" => a.vi,
                        "hdr" => a.hdr,
                        "ram" => a.ram,
                        "sniff" => r.sniffing(),
                        "nctr_enable" => a.nctr_enable,
                        "nctr" => a.nctr_on,
                        "nctr_work" => a.nctr_on && r.mode() == Mode::Stt && a.nctr_id.is_none(),
                        "nctr_id" => &GString::from(a.nctr_id.as_ref().map_or("", |(_, t)| iaf_avionics::radar::nctr_name(*t))),
                        "pvu" => &pvu(a, r),
                    }
                }),
                "volume" => v.map_or(Vector4::ZERO, |v| {
                    Vector4::new((v.az - v.half) as f32, (v.az + v.half) as f32, v.lo as f32, v.hi as f32)
                }),
                "vsr_max" => iaf_avionics::radar::VSR_MAX_KT,
                "exp" => r.exp_centre().is_some(),
                "cntl" => &x.cntl.iter().map(|&v| v as i64).collect::<PackedInt64Array>(),
                "ag" => &ag(r, x),
                "history" => &r
                    .history_xy()
                    .iter()
                    .enumerate()
                    .flat_map(|(age, f)| f.iter().map(move |&(hx, hy)| Vector3::new(hx as f32, hy as f32, age as f32 + 1.0)))
                    .collect::<PackedVector3Array>(),
            }
        });
        vdict! {
            "mode" => r.mode() as i64,
            "last_aa" => r.last_aa() as i64,
            "aa" => r.air_to_air(),
            "off" => !r.mode().radiating(),
            "emit" => r.radiating(),
            "real" => &real,
            "damaged" => r.damaged(),
            "bore_held" => r.bore_held(),
            "sel_key" => selection.map_or("", |s| s.key.as_str()),
            "sel_locked" => selection.is_some_and(|s| s.locked),
            "contacts" => &contacts,
            "strobes" => &strobes,
            "stt" => &record(r, r.stt()),
            "locked" => &record(r, r.locked()),
            "has_lock" => r.has_lock(),
            "antenna" => Vector2::new(az as f32, el as f32),
            "heading_shift" => r.heading_shift(),
            "spi" => &r.target_point().map_or(Variant::nil(), |p| vector3(p).to_variant()),
            "designated" => r.designated().is_some(),
            "desig" => vector3(r.designated().unwrap_or_default()),
            "exp" => r.expanded(),
            "modes" => &modes,
            "range_index" => r.range_index(),
            "range_m" => r.range_m(),
            "scope_width" => r.scope_width(),
        }
    }

    /// The events since the last call, in order: ["lock", key, on] (the target's RWR), ["illum"] (`FUN_00458130`,
    /// the semi-active missiles lose their guidance) or ["detected", key] (the scan recorded the unit).
    #[func]
    fn events(&mut self) -> VarArray {
        let Some(r) = &mut self.radar else { return VarArray::new() };
        r.take_events()
            .into_iter()
            .map(|e| match e {
                Event::Lock { key, on } => varray!["lock", key, on],
                Event::IlluminationLost => varray!["illum"],
                Event::Detected { key } => varray!["detected", key],
            })
            .map(|a| a.to_variant())
            .collect()
    }
}
