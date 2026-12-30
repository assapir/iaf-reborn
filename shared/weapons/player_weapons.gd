# The player's weapons (docs/weapons.md): the weapon system of the player controller (ctl+0xf0) with
# its stores (ctl+0xfc), the master modes and HUD modes, the weapon keys, the gun (trigger, 0.2 s shot
# timer, rounds, muzzle flash, sounds), the IR seeker and missiles, the stores drawn on the pylons and
# the stores weight / drag the flight model carries. Owned by the flight scene (terrain_view.gd, the
# `host`), which calls update() every frame and command() / release() for the key commands.
# Generic for every aircraft: stations from the descriptor, loadout from the mission / bdb.
extends Node

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")

const PlayerAircraft := preload("res://shared/aircraft/player_aircraft.gd")
const WeaponDb := preload("res://shared/weapons/weapon_db.gd")
const Stores := preload("res://shared/weapons/stores.gd")
const GunRounds := preload("res://shared/weapons/gun_rounds.gd")
const IrSeeker := preload("res://shared/weapons/ir_seeker.gd")
const Missile := preload("res://shared/weapons/missile.gd")
const Guided := preload("res://shared/weapons/guided.gd")
const Radar := preload("res://shared/weapons/radar.gd")
## Ours: the real F-16 FCR's events (radar.gd EV_*).
const RADAR_TMS := Radar.EV_TMS
const RADAR_SUBMODE := Radar.EV_SUBMODE
const RADAR_AZIMUTH := Radar.EV_AZIMUTH
const RADAR_BARS := Radar.EV_BARS
const RADAR_ELEVATION := Radar.EV_ELEVATION
const RADAR_OVRD := Radar.EV_OVRD
const RADAR_CURSOR := Radar.EV_CURSOR
const RADAR_CNTL := Radar.EV_CNTL
const RADAR_AG_OSB := Radar.EV_AG_OSB
const RADAR_GROUND := Radar.EV_GROUND
const RADAR_APG70 := Radar.EV_APG70
const Rwr := preload("res://shared/weapons/rwr.gd")
const Ews := preload("res://shared/weapons/ews.gd")
const WorldMap := preload("res://shared/util/world_map.gd")
const EoSensor := preload("res://shared/weapons/eo_sensor.gd")
const HarmSensor := preload("res://shared/weapons/harm_sensor.gd")
const DamageEffects := preload("res://shared/mission/damage_effects.gd")
const Bombs := preload("res://shared/weapons/bombs.gd")
const Views := preload("res://shared/terrain/views.gd")
const Hud := preload("res://shared/cockpit/hud.gd")
const Terrain := preload("res://shared/terrain/terrain.gd")
const FlightSounds := preload("res://shared/audio/flight_sounds.gd")
const Gltf := preload("res://shared/util/gltf.gd")
const MissileFx := preload("res://shared/mission/missile_fx.gd")
const Img := preload("res://shared/util/img.gd")

## The gun's shot timer period (DAT_0082f4e8 = 0.2 s, sim time).
const GUN_PERIOD := 0.2
## Ours: a gun round with no model (tracer()): how long its tracer shows after it leaves the muzzle (s; inferred:
## about a kilometre at the M61's 1,030 m/s; the user, 15 Nov: "flare of bullets stay for too long and are too big"),
## the last TRACER_FADE s of it fading out.
const TRACER_S := 1.0
const TRACER_FADE := 0.25
## The tracer's streak (Modern IAF, ours; modern-iaf/docs/weapons.md §2): a line along the round's way, as long as the
## way it flew over the frame (a camera's exposure smears a tracer so), at least `px` pixels wide at 1080 lines (more at
## a higher resolution: the same angle) or its burning glow's width (`glow_m`) up close; seen end on, a round point that
## wide. Light covering what is behind it (premultiplied), so the orange shows over the daylit sky: an orange-hot
## core in a red edge, fading
## along the streak from the round back.
const TRACER_SHADER := """
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shared/terrain/clouds_behind.gdshaderinc"
uniform float px = 2.4;
uniform float glow_m = 0.12;
uniform float gain = 2.2;
instance uniform float fade = 1.0;
varying float v_x;
varying float v_l;
varying float v_len;
varying float v_half;
varying float v_dist;
void vertex() {
	// The round is the node's origin; its +Z axis (scaled to the streak's length) points back along its way.
	vec4 vh = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	vec4 vt = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + MODEL_MATRIX[2].xyz, 1.0);
	float nz = -0.3;
	// Behind the camera: nothing to draw (the quad is pushed past the far plane below).
	bool behind = vh.z > nz && vt.z > nz;
	if (vh.z > nz && !behind) { vh = mix(vt, vh, (nz - vt.z) / (vh.z - vt.z)); }
	if (vt.z > nz && !behind) { vt = mix(vh, vt, (nz - vh.z) / (vt.z - vh.z)); }
	vec4 ch = PROJECTION_MATRIX * vh;
	vec4 ct = PROJECTION_MATRIX * vt;
	vec2 half_vp = 0.5 * VIEWPORT_SIZE;
	vec2 sh = ch.xy / ch.w * half_vp;
	vec2 st = ct.xy / ct.w * half_vp;
	float len = length(st - sh);
	vec2 a = len > 1e-3 ? (st - sh) / len : vec2(1.0, 0.0);
	vec2 n = vec2(-a.y, a.x);
	float wpx = max(px * VIEWPORT_SIZE.y / 1080.0, glow_m * PROJECTION_MATRIX[1][1] * half_vp.y / -vh.z);
	float hw = 0.5 * wpx;
	// The quad's corners: UV.y 0 at the round, 1 at the tail, each end pushed out by half a width (the round caps).
	bool tail = UV.y > 0.5;
	float along = tail ? len + hw : -hw;
	vec2 sp = sh + a * along + n * (UV.x * 2.0 - 1.0) * hw;
	vec4 c = tail ? ct : ch;
	POSITION = behind ? vec4(0.0, 0.0, 2.0, 1.0) : vec4(sp / half_vp * c.w, c.z, c.w);
	v_x = UV.x * 2.0 - 1.0;
	v_l = along;
	v_len = len;
	v_half = hw;
	v_dist = -(tail ? vt.z : vh.z);
}
void fragment() {
	// The distance from the streak's centre line (round caps at both ends), in half widths.
	float dl = max(max(-v_l, v_l - v_len), 0.0) / v_half;
	float r = length(vec2(v_x, dl));
	float core = exp(-r * r * 4.0);
	float edge = exp(-r * r * 1.4) * (1.0 - smoothstep(0.85, 1.0, r));
	// The round end brightest, the tail fading out.
	float t = clamp(v_l / max(v_len, 1.0), 0.0, 1.0);
	float along = (1.0 - t) * (1.0 - t * 0.5);
	vec3 col = vec3(1.0, 0.5, 0.2) * core + vec3(0.9, 0.16, 0.03) * edge;
	// Light over the sky behind it, and covering it where the core is dense (premultiplied): the orange survives
	// against a bright sky instead of adding up to white.
	float k = along * fade * clouds_through(SCREEN_UV, VIEWPORT_SIZE, v_dist);
	ALBEDO = col * k * gain;
	ALPHA = clamp(max(core, edge) * k, 0.0, 1.0);
}
"""
## Modern IAF's muzzle flash with Detailed effects: a ragged tongue of burning gas facing the camera about the gun's
## line, round where the gun points at it, white-hot at the muzzle and torn into orange at the edges, new in every
## picture. The node's origin is the flash's rear, its −Z the gun's line, its scale the flash's size; lengths in m.
const FLASH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shared/terrain/clouds_behind.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
instance uniform float seed = 0.0;
const float START = 0.42;  // the muzzle, ahead of the origin
const float LEN = 0.95;
const float HALF = 0.34;  // half the picture's width
varying vec2 v_p;  // m along the flash and across it, on the screen
varying float v_l;
varying float v_dist;
void vertex() {
	float k = length(MODEL_MATRIX[2].xyz);
	vec3 fwd = mat3(VIEW_MATRIX) * (-MODEL_MATRIX[2].xyz / k);
	vec4 at = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	at.xyz += fwd * START * k;
	vec3 to_eye = normalize(-at.xyz);
	vec3 flat_way = fwd - to_eye * dot(fwd, to_eye);
	float l = length(flat_way);
	vec3 a = l > 1e-3 ? flat_way / l : vec3(0.0, 1.0, 0.0);
	vec3 n = cross(to_eye, a);
	v_l = LEN * l;
	v_p = vec2(mix(-HALF, v_l + HALF, UV.x), (UV.y * 2.0 - 1.0) * HALF);
	vec3 v = at.xyz + (a * v_p.x + n * v_p.y) * k;
	v_dist = -v.z;
	// Drawn a little nearer along its line of sight: a gun port's skin does not cut the flame.
	POSITION = PROJECTION_MATRIX * vec4(v * (1.0 - min(0.4 * k / length(v), 0.5)), 1.0);
}
void fragment() {
	vec2 o = vec2(seed * 7.13, seed * 3.71);
	float n1 = texture(noise, v_p * vec2(0.45, 0.8) + o).r;
	float n2 = texture(noise, v_p * vec2(1.3, 2.1) + o.yx).r;
	float n = n1 * 0.6 + n2 * 0.4 - 0.5;
	// How far from the flame's line, which swells ahead of the muzzle and thins to a torn tip.
	float t = clamp(v_p.x / max(v_l, 1e-3), 0.0, 1.0);
	float wide = mix(0.2, 0.06 + 0.34 * sqrt(t) * (1.0 - t), smoothstep(0.1, 0.35, v_l));
	float past = max(max(-v_p.x, v_p.x - v_l), 0.0);
	float r = length(vec2(v_p.y, past)) / wide;
	float body = 1.0 - smoothstep(0.25, 1.0, r + n * 2.4 + 0.5 * t * t);
	float core = 1.0 - smoothstep(0.1, 0.75, r + n * 1.2 + 0.9 * t);
	// The glow of the gas round it.
	float glow = exp(-dot(v_p - vec2(0.25 * v_l, 0.0), v_p - vec2(0.25 * v_l, 0.0)) * 38.0);
	vec2 rim = abs(vec2((v_p.x - 0.5 * v_l) / (0.5 * v_l + HALF), v_p.y / HALF));
	glow *= 1.0 - smoothstep(0.6, 1.0, max(rim.x, rim.y));
	vec3 col = vec3(1.0, 0.34, 0.06) * body * 1.3 + vec3(1.0, 0.85, 0.55) * core * 1.6
		+ vec3(1.0, 0.36, 0.1) * glow * 0.28;
	float through = clouds_through(SCREEN_UV, VIEWPORT_SIZE, v_dist);
	ALBEDO = col * through;
	ALPHA = clamp(max(body * 0.55, core), 0.0, 1.0) * through;
}
"""
## Stores are drawn within 9000 m of the camera (0x638a08).
const STORES_DRAW_DIST := 9000.0
## Weapon bays (ours, the F-35I): a bay station's release waits for its doors to open (0.47 s: iaf-flight
## model_pose.rs BAY_MAX / RATE_BAY); they stay open this long after.
const BAY_HOLD := 2.0
## Weapon data Real (ours, modern-iaf/docs/weapons.md §5.1): they close 0.5 s after the release, so the doors open,
## release and close in about 1.4 s, inside the "under two seconds" reported for the F-35 (inferred from a press
## report); the open doors and bays add BAY_DRAG to the drag index, in proportion to their opening (inferred: an
## open cavity's drag of 0.02 of its opening's dynamic-pressure force, two bays of 3.9 × 0.9 m, on the 6-DoF's
## 300 ft² drag reference).
const BAY_HOLD_REAL := 0.5
const BAY_DRAG := 50.0
## Player's systems damage flags (docs/damage.md §5): 13 gun, 20 / 21 weapon systems.
const DMG_GUN := 13
const DMG_WEAPONS := [20, 21]
## Light 9 of the panel = the gear handle (FUN_0045b3c0(9)).

var host: Node
var db: RefCounted
var stores: RefCounted
var gun: RefCounted
var seeker: RefCounted
## The radar (ctl+0x84, docs/radar.md).
var radar: RefCounted
## The RWR (ctl+0x5b0, docs/rwr.md).
var rwr: RefCounted
## The EO sensor (FLIR pod / TV weapon camera, docs/mfd.md "FLIR (6), TV (5)") and the HARM page's list.
var eo: RefCounted
var harm: RefCounted
## ctl+0x93c: a store named "...FLIR..." on stations 0..8 (FUN_004586b0 at the flight start).
var flir_pod := false
## An ECM fitted (FUN_004581d0: a station named "ECM", or the F-16 / Lavi, types 100 / 140, built in; Modern IAF: a
## definition's `jammer`).
var ecm_fitted := false
## The EO camera this frame: (az, el), line of sight (world), the EO centre point (FUN_00450480).
var eo_ae := Vector2.ZERO
var eo_dir := Vector3(0, 1, 0)
var eo_centre := Vector3.ZERO
## eo_centre lies on the ground or a unit (the camera's ray hit within 100 km); false: a point far along the ray.
var eo_on_ground := false
## The page that TV page 5 (ctl+0x930), FLIR page 6 (+0x934) and HARM page 10 (+0x92c) replaced, by page.
var _replaced := {5: 0, 6: 0, 10: 0}
## Physics "fix_lock_threat" (ours): a radar lock makes the player the AI target's threat (brain+0x7c).
var lock_threat_fix := false
## Homing weapons in flight, any launcher (missile.gd with metas id, owner, node, sound).
var missiles: Array = []
## Guided weapons in flight (640 TV missiles, 650 laser bombs; guided.gd).
var guided: Array = []
## The TV camera's weapon (mcp+0xc, docs/weapons.md §12): the last TV weapon launched since the camera started
## (cleared by each EO start); while it flies the camera rides it. eo_on_unit = the camera started on a unit
## (mcp+0x10, FUN_0045dde0: only the Maverick, on the radar's target).
var tv_weapon: RefCounted
var eo_on_unit := false
## The EO camera's eye (world) while it rides a launched weapon, else null (the jet).
var eo_eye = null
## The full-screen weapon MFD (key Z, ctl+0x938, docs/mfd.md §3 "Full-screen weapon MFD").
var full_screen := false
var _tv_was_flying := false
var now := 0.0
## The time (`now`) of the last chaff and flare release (the F-15I's CHAFF / FLARE lights flash while dispensing).
var dispensed_at := [-1e9, -1e9]
## The sim time of the mission units' states: the last update's (the runtime and the AI step after the weapons).
var _units_at := 0.0
## [[the runtime's unit serial, entity count], the list] while `update` runs, else null (`_units`).
var _units_memo = null
## The mission's units kept in Rust (the runtime's IafEntities, mission_runtime.gd `store`): `_units` refreshes it,
## the radar and the RWR read it.
var _store = null
## IAF_ENT_CHECK=1 (tests): each list from the store is checked against the one read from the records directly.
var _ent_check := OS.get_environment("IAF_ENT_CHECK") == "1"
## `_unit_map`'s list and map.
var _unit_map_of = null
var _unit_map_by := {}
## The CPU time of its updates (µs; the air-defence bench reads it, modern-iaf/docs/campaign-plan.md §16.6).
var cost_us := 0

## ctl+0x78 master mode, +0x80 the previous one, +0x7c the M key cycle, +0x5c the HUD mode (iaf_avionics::master
## through IafModes).
var master: int:
	get:
		return _modes.master()
var master_prev: int:
	get:
		return _modes.master_prev()
var m_cycle: int:
	get:
		return _modes.m_cycle()
var hud_mode: int:
	get:
		return _modes.hud()
	set(v):
		_modes.set_hud(v)
var _modes = ClassDB.instantiate("IafModes")
## ctl+0x970: Safety off (the cheat; firing with the gear handle down).
var safety_off := false
## Ours: the jet has the F-15E's armament safety switch (Modern IAF's definition's armt_override; cockpit3d_controls.gd
## "armt_oride"): at OVERRIDE (safety_off)
## the gear handle's interlock is bypassed for every store, not the gun only (TO 1F-15E-1 p. 1-144).
var armt_switch := false
## Ours: the master arm; safe, no gun or store fires (gun_trigger, fire_selected). The original has none, so it stays
## armed; Modern IAF starts safe (Settings.starts_safe) and the Master arm key (command 202) toggles it. One switch
## with master_sim: IafModes.arm (-1 SIMULATE, 0 OFF, 1 ARM); true sets ARM, false moves ARM to OFF.
var master_arm: bool:
	get:
		return _modes.arm() == 1
	set(v):
		_modes.set_armed(v)
## Ours, Modern IAF's F-16s: MASTER ARM at SIMULATE (the 3D cockpit's switch down): nothing is released or fired, the
## HUD shows SIM (modern-iaf/docs/weapons.md §3). True sets SIMULATE, false moves SIMULATE to OFF.
var master_sim: bool:
	get:
		return _modes.arm() == -1
	set(v):
		_modes.set_simulate(v)
## Ours, Modern IAF's F-16s: the throttle's DGFT / MSL OVRD switch (IafModes keeps it: 0 centred, 1 DGFT, 2 MSL OVRD)
## and what it changed: {station, radar} before it was thrown.
var override: int:
	get:
		return _modes.override_at()
var _override_from := {}
## Ours, the modern MFDs (Settings.modern_mfds): the LASER ARM switch (the 3D cockpit's, key Shift + L); the laser fires
## only armed. The original has none: armed. The TGP slaved to the SPI (the radar's designated point, else the
## steerpoint) until a track or a slew; the HSD cursor's slew rate (MFD px/s) while the HSD is the SOI.
var laser_arm := true
## The jet flies the F-16's modern MFDs (Settings.modern_mfds with the F-16's real MFDs in its cockpit; set by setup).
var modern_f16 := false
## Ours: Modern IAF's F-35I (its panoramic display, pcd.gd): the WPN-S keeps the SMS profiles as the F-16's.
var modern_f35 := false
## Ours, the modern F-16s' threat display, MAW, CMDS, AIFF and data link, Modern IAF's F-35I's with its combat ID
## (ews.gd; null on any other jet).
var ews: RefCounted = null
var tgp_slaved := false
## Ours, Modern IAF's F-16s: the navigation pod on 5L (nav_pod.gd; modern-iaf/docs/weapons.md §7.4), null without one.
var nav: RefCounted = null
## Ours, the modern F-16s' pod procedure (modern-iaf/docs/weapons.md §7.2): when the pod got its power (with the
## avionics, NAN none; IafEo.pod_state times its cool-down), STBY (the TGP's OSB 1), the player's laser key (L: on
## until pressed again; the laser fires only through IafEo.lasing), the line of sight through the jet (the masking
## cue) and the released laser bomb whose time to impact starts the automatic laser.
var pod_power_at := NAN
var tgp_stby := false
## Ours, the modern F-16s' Litening: the TGP's picture mode (IafEo.video_next: 0 WHOT, 1 BHOT, 2 TV; OSB 6, TMS left).
var tgp_video := 0
var laser_fire := false
var tgp_masked := false
var _laser_bomb: RefCounted = null
var _pod_seen := false
var hsd_rate := Vector2.ZERO
## The weapon whose SMS profile was last recalled (IafRipple recall_profile).
var _prof_name := ""
var _dt := 0.0
var _last_t := 0.0
## FUN_0044fe30's break X: ctl+0x818, the DLZ min it compares the lock's range with (kept between updates), and the
## next update time of its 1 s timer (ctl+0x820).
var _break_min := 0.0
var _break_next := -1.0
## W+0xac release in progress (Space held), W+0xb0 gun firing (also the muzzle flash).
var releasing := false
var firing := false
var _gun_next := INF
## The combat logbook (modern-iaf/docs/storage.md §5): the gun's rounds of the burst so far (one `fire` event at its
## end, flush_burst) and the rounds one shot takes off the counter.
var _burst := 0
var _gun_k := 1
var _gun_sound: Node
var _seek_sound: Node
var _lock_sound: Node
## Ours, the F-15I's intercom panel WPN knob (IafUfc.comms_state wpn, terrain_view.gd): the missiles' tones' level.
var tone_volume := 1.0:
	set(v):
		if v != tone_volume:
			tone_volume = v
			for p in [_seek_sound, _lock_sound]:
				Rwr.scaled(p, v)
## The jet's bdb type code and the stores / gun attach points (descriptor, glTF metres).
var jet_type := 100
var descriptor := {}
var easy_aiming := false

## Visuals.
var _round_nodes: Array = []
## The tracers' material and quad (tracer()), made once.
static var _tracer_mat: ShaderMaterial
static var _flash_mat: ShaderMaterial
static var _tracer_quad: QuadMesh
## The round model's Present-record scale (gunsh: ×2), as every mission model.
var _round_scale := 1.0
var _flash: Node3D
var _store_nodes := {}  # station -> [Node3D per slot]
var _bc_store_nodes := {}  # the same on the cockpit-view model (host.own_bc)
var _bay_until := -1.0
var _releases := 0
var _bay_retry := false  # a missile release waiting for the bay doors
var _bay_pushed := 0.0  # the doors' opening the flight model's drag last got (Weapon data Real)
var _pod_nodes: Array = []  # rocket boxes
## The rocket box model and its scale ([Weapons] RocketBoxScale, default 4.0).
const ROCKET_BOX := "weapons/lau61/lau61_m.gltf"
## Ours (Models: Detailed): beyond this distance (m) a detailed store draws as its original model (_instance); past
## the F11 weapon view's 700 m fly-by, so the swap never shows there.
const STORE_LOD_M := 800.0
## Ours: the four stores under a rack (_rack): their offsets across (x) and along (y) from its middle, m (inferred from
## the BRU-61/A photos: 1.80 m bombs in tandem along its 3.63 m, under its 0.41 m wide body's edges).
const RACK_PAIR := Vector2(0.17, 0.93)
const ROCKET_BOX_SCALE := 4.0
## The Present scale of the store models (bdb weapons: 2.0), the scale the stores on the jet get.
const STORE_PRESENT_SCALE := 2.0
## The AA gun LCOS pipper (FUN_0045f3b0 -> FUN_0045f410; iaf_avionics::gun::Lcos).
var lcos = ClassDB.instantiate("IafLcos")


## Sets up the stores of the player's jet: `entity` = its mission entity ({} in free flight),
## `object` = its bdb object, `bdb` = the object database.
func setup(host_node: Node, entity: Dictionary, object: Dictionary, bdb: Dictionary, desc: Dictionary) -> void:
	host = host_node
	descriptor = Stores.with_cft(desc, Settings.arm_cft)
	jet_type = int(object.get("0x5b4", 100))
	# Bomb release Real (docs/weapons.md §9.10): the quantity starts at RP 1 (one pair per press in PAIRS); the
	# original's FUN_004585f0 default 2 stays with the switch off.
	if Settings.bomb_release == "real":
		_ripple.set_qty(1)
	db = WeaponDb.create(bdb, Settings.real_weapons())
	stores = Stores.new()
	stores.player = true
	stores.weight_fix = bool(Settings.better.get("fix_stores_weight", false))
	stores.unlimited = Settings.unlimited_ammo
	master_arm = not Settings.starts_safe()
	var load: Array = _given_load if not _given_load.is_empty() else _arm(Stores.loadout(entity, object), entity)
	stores.setup(load, db, descriptor, _pilon_of, jet_type)
	# The sequence is Bomb release Real's; Original keeps its own station order.
	var order := str(Settings.airframe(jet_type).get("weapons", {}).get("release_order", ""))
	stores.set_order(order if Settings.bomb_release == "real" else "")
	armt_switch = bool(Settings.airframe(jet_type).get("armt_override", false))
	# The selection starts on a loaded station: the first loaded pylon, else the gun. On an empty station '[' never
	# cycles (an empty type counts as "not AA" in NAV, master.rs ag_key_cycles), so 315's bombs were unreachable.
	# UNCERTAIN: the original's initial selection (its store setup FUN_0053b580 is not fully read).
	if stores.station(stores.cur).is_empty():
		for i in range(0, 10):
			if not stores.station(i).is_empty() and int(stores.station(i).get("count", 0)) > 0:
				stores.cur = i
				break
	easy_aiming = Settings.easy_aiming
	gun = GunRounds.new()
	var gm: Dictionary = db.motion_for(Stores.GUN, 0).duplicate()
	var gw: Dictionary = stores.station(9).get("w", {})
	gm.merge(gw.get("motion", {}), true)
	gun.configure(gm, Stores.GUN, db.real)
	gun.units = _units
	gun.ground = host.mission_ground
	gun.detonate = _gun_detonate
	seeker = IrSeeker.new()
	seeker.tone = _tone
	# Ours, Modern IAF's jets: cage / uncage, SPOT / SCAN (modern-iaf/docs/weapons.md §8.1).
	seeker.set_head(Settings.modern_radar())
	radar = Radar.new()
	radar.units = _units
	radar.refresh = func():
		if host.runtime != null:
			_refresh_store(host.runtime)
	radar.ground = host.mission_ground
	radar.own = own
	radar.on_lock = _radar_lock
	radar.illumination_lost = _illumination_lost
	radar.detected = func(key: String):
		var ent = host.runtime.entities.get(key) if host.get("runtime") != null else null
		if ent != null:
			ent["known"] = true  # state +0x44: the TSD shows the unit (docs/front-end.md §8.1)
	radar.setup(
		jet_type, preload("res://shared/weapons/real_weapons.gd").radar_nm(jet_type) if Settings.real_weapons() else 0.0
	)
	rwr = Rwr.new()
	rwr.unit = _rwr_unit
	rwr.own = own
	rwr.now = func(): return now
	rwr.compact = Settings.real_data()
	rwr.betty = FlightSounds.has_betty(jet_type)
	if host.get("sounds") != null:
		rwr.play = host.sounds.play
		rwr.stop = host.sounds.stop
	eo = EoSensor.new()
	eo.pan_k = db.debug_param(8, 0.09)
	eo.short_way = Settings.modern_mfds()
	eo.unit_pos = func(key: String):
		var u: Dictionary = _rwr_unit(key)
		return u.get("pos")
	harm = HarmSensor.new()
	for i in Stores.PYLONS:
		# The 1998 game's FLIR pod; Modern IAF's targeting pod (the Litening, its SMS name TGP).
		if "FLIR" in stores.name_of(i) or stores.name_of(i) == "TGP":
			flir_pod = true
		if "ECM" in stores.name_of(i):
			ecm_fitted = true
	ecm_fitted = ecm_fitted or jet_type in [100, 140]
	# Ours (Modern IAF): a jet whose definition has a jammer (the Adir's, docs/ai.md §15.6).
	var own_jam: Dictionary = Settings.airframe(jet_type).get("jammer", {})
	ecm_fitted = ecm_fitted or (Settings.modern_ew() and not own_jam.is_empty() and not own_jam.get("pod", false))
	flir_pod = flir_pod or bool(Settings.airframe(jet_type).get("flir", false))  # ours: a built-in one (the F-35I's EOTS)
	f15e_delivery = (
		Settings.modern_mfds()
		and str(Settings.airframe(jet_type).get("delivery", "")) == "f15e"
		and host.get("cockpit") != null
	)
	# Ours: one bomb a press on the F-15I and the Baz, which have no PAIRS / SGL control (their PACS pages are not
	# public; inferred).
	var single: bool = Settings.airframe(jet_type).get("weapons", {}).get("single_release", false)
	release_pairs = release_pairs and not f15e_delivery and not single
	var pit = host.get("cockpit")  # the F-16's real MFDs (Settings.real_mfd: its definition's mfd) in this cockpit
	modern_f16 = (
		Settings.modern_mfds() and pit != null and Settings.real_mfd(Settings.cockpit_folder(pit.cockpit_dir)) != ""
	)
	modern_f35 = Settings.modern_mfds() and pit != null and pit.pcd != null
	laser_arm = not modern_f16  # its LASER ARM starts OFF
	# Ours, Modern IAF: the navigation pod on the modern F-16s' 5L, or built into the jet (its definition's `nav_pod`,
	# the Ra'am's AN/AAQ-13; nav_pod.gd).
	var nav_def := str(Settings.airframe(jet_type).get("nav_pod", "")) if Settings.modern_mfds() else ""
	if modern_f16 or nav_def != "":
		var names := []
		for i in Stores.PYLONS:
			names.append(stores.name_of(i))
		nav = preload("res://shared/weapons/nav_pod.gd").new(self, names, nav_def)
		if nav.kind == 0:
			nav = null
	# Ours, Modern IAF's other jets: their EW set from their definition's "ews" (the F-35I's TWD, MAW, data link and
	# combat ID; the Ra'am's AIFF and data link; ews.gd).
	var ews_def: Dictionary = Settings.airframe(jet_type).get("ews", {})
	if modern_f16 or (Settings.modern_radar() and not ews_def.is_empty()):
		ews = Ews.new(self, ews_def)
		if pit != null:
			pit.on_cmds = ews.ded_edit
	_push_stores()
	# The tanks' fuel (FUN_005a8980 before the start fills the fuel to FuelWeight + tanks).
	if host.flight != null and _given_load.is_empty():  # a jet taken over in flight keeps its fuel
		host.flight.set_fuel_capacity(stores.tank_fuel, stores.tank_fuel_centre)  # the centreline's: the EXT CTR gauge
	_build_visuals()


## The stores left on the jet, [[weapon id, count] × 14] (the jet handed to the AI by the FlyTSD's Fly).
func loadout() -> Array:
	var out := []
	for i in Stores.FRAMES.size():
		var st: Dictionary = stores.station(i)
		out.append([int(st.w.id), int(ceil(float(st.count)))] if not st.is_empty() else [0, 0])
	return out


## The player takes over another jet in flight (the FlyTSD's Fly): its stores left (`load`, [[weapon id, count] ×
## 12]), its radar, RWR and sensors, the models on the new jet. Weapons already in the air fly on.
func rearm(entity: Dictionary, object: Dictionary, bdb: Dictionary, desc: Dictionary, load: Array) -> void:
	for n in _round_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_round_nodes.clear()
	_store_nodes = {}
	_bc_store_nodes = {}
	_pod_nodes = []
	_given_load = load
	_reset_for_new_jet()
	setup(host, entity, object, bdb, desc)
	_given_load = []


## The controller's state as a jet's own controller starts (FUN_004a8e70(3) makes the new unit's controller, ctl =
## unit+0x34, the player's: its master / HUD mode, safety, jettison and release state are its own, not the old jet's).
func _reset_for_new_jet() -> void:
	var sim := master_sim  # the MASTER ARM switch keeps SIMULATE; setup() sets ARM / OFF
	_modes = ClassDB.instantiate("IafModes")
	master_sim = sim
	safety_off = false
	_override_from = {}
	releasing = false
	if firing:
		gun_stop()  # the burst and its sound end with the old jet
	firing = false
	flir_pod = false  # setup() sets them from the new jet's stores and definition
	ecm_fitted = false
	tanks_jettisoned = false
	bombs_jettisoned = false
	_racks_gone = {}
	ripple_left = 0
	_ripple_next = INF
	ag.frozen = false
	tgp_slaved = false
	tgp_stby = false
	laser_fire = false
	pod_power_at = NAN
	ews = null
	nav = null


## A load that replaces the spawn load in setup() (rearm()).
var _given_load: Array = []


## The Arming screen's pylon loads of the player's flight replace pylons 0..8 (FUN_004f00f0 ->
## FUN_004f0140 writes them to the flight's aircraft; docs/front-end.md §15): the mission's own jet (`entity` set) or
## the jet picked on the Jet list (which the Arming screen shows, mission_weapons.gd); free flight keeps the default.
func _arm(load: Array, entity: Dictionary) -> Array:
	var n = host.get("player_flight_number") if host != null else null
	return _armed(load, entity, -1 if n == null else int(n))


## `load` with the Arming screen's choices for flight number `n` (-1: none), when it has them.
static func _armed(load: Array, entity: Dictionary, n: int) -> Array:
	if (entity.is_empty() and Settings.jet_id < 0) or not Settings.arm_loadouts.has(n):
		return load
	var arm: Array = Settings.arm_loadouts[n]
	for i in Stores.PYLONS:  # Modern IAF's arm holds every station index (loadout::sim_load), the 1998 game's nine
		if i < arm.size() and i < load.size():
			load[i] = [int(arm[i][0]), int(arm[i][1])] + Array(arm[i]).slice(2)  # Modern IAF: the rack's kg, drag
	return load


## The full paths of the store models setup() loads for the jet `object` (its pylons' stores and the gun's rounds,
## as attach_stores and _build_visuals open them), for flight number `n`: parsed ahead on the mission screens
## (terrain_preload.gd prefetch_flight).
static func store_models(entity: Dictionary, object: Dictionary, bdb: Dictionary, n: int) -> Array:
	var objects: Dictionary = Settings.load_json(Settings.converted("objects/objects.json"))
	var paths: Dictionary = objects.get(
		String(bdb.get("_file", "default6_1.bdb")).to_lower(), objects.get("default6_1.bdb", {})
	)
	var models := {}
	for w in bdb.get("weapons", {}).get("items", []):
		models[int(w.get("0x1e", -1))] = String(paths.get(str(int(w.get("0x730", 0))), ""))
	var out := []
	for l in _armed(Stores.loadout(entity, object), entity, n):
		var p: String = models.get(int(l[0]), "")
		if p != "" and int(l[1]) != 0:
			var full := Gltf.detailed(p)
			full = full if full != "" else Gltf.objects_path(p)
			if not full in out:
				out.append(full)
	return out


## The flight model carries the stores (S+0x424, S+0x42c, S+0x428) and their lateral moment (Better physics).
func _push_stores() -> void:
	if host != null and host.flight != null:
		# Weapon data Real: the open bay doors' drag, half on each side (BAY_DRAG; ours).
		_bay_pushed = host.aircraft.bay_fraction() if db.real and host.aircraft != null else 0.0
		var bay := 0.5e-4 * BAY_DRAG * _bay_pushed
		host.flight.set_stores(stores.fm_mass, stores.fm_di_left + bay, stores.fm_di_right + bay)
		host.flight.set_stores_moment(stores.roll_moment, stores.tank_moment)


# --- world <-> scene --------------------------------------------------------------------------------


func to_scene(w: Vector3) -> Vector3:
	return host.world_to_scene(w)


func to_world(p: Vector3) -> Vector3:
	return host.scene_to_world(p)


## A scripted path's velocity (world) in place of the flight model's, null none: a test flies the frozen jet through
## dives and pulls the 6-DoF's airborne start cannot take (it starts level; modern-iaf/tests/test_sim_bombs.gd).
var scripted_vel = null


## The own jet in the world frame: {pos, vel, fwd, up, right, yaw, wow, steer (the steerpoint; absent: none)}.
func own() -> Dictionary:
	var b: Basis = host.rig.global_basis
	var vel := Vector3.ZERO
	var wow := false
	if host.flight != null:
		var st: Dictionary = host.flight_state()
		vel = Terrain.dir_to_world(st.velocity)
		wow = bool(st.get("on_ground", false))
	if scripted_vel != null:
		vel = scripted_vel
	var fwd := Terrain.dir_to_world(-b.z)
	var o := {
		"pos": to_world(host.rig.position),
		"vel": vel,
		"fwd": fwd,
		"up": Terrain.dir_to_world(b.y),
		"right": Terrain.dir_to_world(b.x),
		"yaw": atan2(fwd.x, fwd.y),
		"wow": wow
	}
	# Ours: the current steerpoint (the real FCR's A-G cursor starts there, CZ returns it; radar.rs Own.steer).
	var c = host.get("cockpit")
	if c != null and c.current_waypoint >= 0 and c.current_waypoint < c.waypoints.size():
		var sp: Vector2 = c.nav_waypoints()[c.current_waypoint].world  # where the F-15I's INS puts it
		o.steer = Vector3(sp.x, sp.y, 0.0)
	o.merge(seeker_view())
	return o


## The IR seeker's view of the cockpit camera (docs/weapons.md §5.1 / §5.4), {} outside the cockpit views:
## `sight` the camera ray through the HUD centre (cx, cy) {fwd, up, right}, `view_fwd` the camera axis,
## `helmet` in the free-look / padlock views.
func seeker_view() -> Dictionary:
	var cam: Camera3D = host.get("camera")
	var c: Control = host.get("cockpit")
	if cam == null or c == null or not cam.current or host.get("views") == null or not host.views.cockpit_like():
		return {}
	var cb := cam.global_basis.orthonormalized()
	var f := Terrain.dir_to_world(Hud.ray_normal(cam, c.hud_centre_screen())).normalized()
	var r := Terrain.dir_to_world(cb.x)
	r = (r - f * r.dot(f)).normalized()
	return {
		"sight": {"fwd": f, "right": r, "up": r.cross(f)},
		"view_fwd": Terrain.dir_to_world(-cb.z),
		"helmet": host.views.snap == null and host.views.type in [Views.FREE_LOOK, Views.PADLOCK]
	}


## A body point of the jet (descriptor glTF metres) in the world: in the model as drawn, which the 6-DoF has ahead of
## the rig (terrain_view.gd _fit_model_to_flight).
func body_to_world(p: Vector3) -> Vector3:
	var at: Vector3 = host.aircraft.position if host.aircraft != null else Vector3.ZERO
	return to_world(host.rig.transform * (at + p))


## The mission's units the weapons see: every placed unit with a model other than the player, not
## exploded (UNCERTAIN: the original's spatial query also holds objects without a model, e.g.
## sensors). {key, pos (world), vel, afterburner, ent, hostile, half_span (gun_rounds.gd half_span_of)};
## `afterburner` = an AI jet's FM afterburner stage > 0 (the seeker's `FUN_00594c00` on the unit's FM, +0x28), false
## for units without a flight model.
## Within `update` the list is made once and kept while no unit changes state, shows, hides, comes or goes
## (`_units_memo`; the runtime counts those changes in `unit_serial`); its records are shared: callers read them. Units
## move only between updates (the runtime and the AI step after the weapons).
func _units() -> Array:
	var out := []
	var rt = host.runtime
	if rt == null:
		return out
	var memo_key := [rt.unit_serial, rt.entities.size()]
	if _units_memo != null and _units_memo[0] == memo_key:
		return _units_memo[1]
	_refresh_store(rt)
	out = _store.units()
	if _ent_check:
		_check_units(out, IafRadar.units(rt.entities, rt.player_entity(), GunRounds.half_span_of))
		_check_emitters(rt)
	if _units_memo != null:
		_units_memo = [memo_key, out]
	return out


## The runtime's store (IafEntities) brought up to this update, without making the list's records (`_units`): what
## Rust reads from it (the radar, the missiles' targets) needs no list.
func _refresh_store(rt: Node) -> void:
	# Kept in Rust (IafEntities): rt._world_of, rt._enemy_of_player and GunRounds.half_span_of per unit.
	if not is_same(_store, rt.store):
		_store = rt.store
		radar.store = _store
		rwr.store = _store
	_store.refresh(rt.unit_serial, rt.entities, rt.player_entity(), GunRounds.half_span_of)


## IAF_ENT_CHECK: prints ENTCHECK MISMATCH where the store's list differs from the records'.
func _check_units(got: Array, want: Array) -> void:
	if got.size() != want.size():
		print("ENTCHECK MISMATCH units: %s != %s" % [got.map(func(u): return u.key), want.map(func(u): return u.key)])
		return
	for i in got.size():
		for f in ["key", "pos", "vel", "afterburner", "hostile", "half_span"]:
			if got[i].get(f) != want[i].get(f):
				print("ENTCHECK MISMATCH %s.%s: %s != %s" % [want[i].key, f, got[i].get(f), want[i].get(f)])
		if not is_same(got[i].ent, want[i].ent):
			print("ENTCHECK MISMATCH %s.ent" % want[i].key)
		if got[i].klass != int(want[i].ent.get("klass", -1)):
			print("ENTCHECK MISMATCH %s.klass" % want[i].key)


## IAF_ENT_CHECK: the store's RWR emitters (and I-mode's aircraft) against the records'.
func _check_emitters(rt: Node) -> void:
	for key in rt.entities:
		var got: Dictionary = _store.emitter_of(key)
		if not got.has("player") and got != _rwr_unit(key):
			print("ENTCHECK MISMATCH emitter %s: %s != %s" % [key, got, _rwr_unit(key)])
	var air := []
	for e in rt.entities.values():
		if not e.player and int(e.get("klass", -1)) in [1, 2, 3, 0x1c] and int(e.state) != 5:
			air.append([e.get("node"), float(e.get("size", 0.0)), int(e.side)])
	var got_air: Array = _store.aircraft().map(func(a): return [a.node, a.radius, a.side])
	if got_air != air:
		print("ENTCHECK MISMATCH aircraft: %d != %d" % [got_air.size(), air.size()])


func _me() -> Dictionary:
	return host.runtime.player_entity() if host.runtime != null else {}


# --- master and HUD modes (FUN_0044ec80, FUN_00449810, FUN_0044a220) ---------------------------------


## FUN_0044ec80: the master mode and HUD mode of the selected store; `aa_key` = reached by ']'.
func _master_from_type(aa_key: bool) -> void:
	var mh: Array = ClassDB.class_call_static("IafModes", "for_store", stores.current_type(), aa_key, flir_pod)
	if mh.is_empty():
		return  # type 660 / nothing: the mode stays
	_modes.set_master(mh[0])
	_set_hud_mode(mh[1])


func _set_hud_mode(h: int) -> void:
	if hud_mode == 1 and h != 1:
		seeker.exit()
	var entering_ir := h == 1 and hud_mode != 1
	hud_mode = h
	if Settings.ag_freeze_ends() and not h in [5, 6]:
		ag.frozen = false  # ours (Modern IAF): the frozen pipper ends with its mode (the original keeps it, FUN_00456100)
	if entering_ir:
		seeker.set_weapon(stores.station(stores.cur).get("w", {}))
		# FUN_00461b00: the seek tone starts only when the selected station is empty (FUN_0053bcd0); the
		# next update (FUN_00461bf0, no rounds) stops it, so the seeker must know it is playing.
		if not _station_has_rounds():
			seeker.start_empty_chirp()


## FUN_00449810: the MFD page of the master mode (NAV 0; bombs / AG gun stores; AA gun radar; the
## IR missiles leave the pages; radar missiles radar; HARM 10; laser bombs with the FLIR pod 6, TV weapons 5)
## and the EO sensor: 5 with the pod starts the FLIR, 6 the TV camera; the other modes leave them
## (FUN_0044e6e0: the pages they replaced come back; modes 1..4, NAV keeps the EO mode). Leaving HUD mode 8 (the
## HARM) puts page 10 back to what it replaced (ctl+0x92c; a replaced TV / FLIR page: what that one replaced).
func _mfd_page() -> void:
	# Ours: a GPS bomb (type 650 by its record) needs no pod: the stores page, as a falling bomb (500).
	var gps: bool = stores.station(stores.cur).get("w", {}).has("gps")
	var page: int = _modes.mfd_page(500 if gps else stores.current_type(), flir_pod)
	var harm_on: bool = master == 4 and stores.current_type() == 590
	if harm.active:  # HUD mode 8 before this change (also when staying: page 10 is placed again below)
		var r: int = _replaced[10]
		_put_back(10, _replaced[r] if r in [5, 6] else r)
	if harm_on != harm.active:
		harm.active = harm_on  # FUN_0045c2f0 off
		if harm_on:
			_harm_capture()  # FUN_0045c2b0: the sensor comes on with a scan
	if master in [1, 2, 3, 4]:
		_eo_leave()
	# Ours, the modern MFDs: a master mode brings back its own three formats per MFD (mfd.gd _follow_real), so the game
	# places no page.
	if page >= 0 and host.cockpit != null and not modern_f16:
		if host.cockpit.place_mfd_page(page) != null and page in [5, 6, 10]:
			_replaced[page] = host.cockpit.replaced_page
	if master == 5 and flir_pod and not gps:
		_eo_start(EoSensor.FLIR)
	elif master == 6:
		# Case 6: a FLIR page still shown goes back to what it replaced (the stores page for the TV page).
		_put_back(6, 1 if _replaced[6] == 5 else _replaced[6])
		_eo_start(EoSensor.TV)


## FUN_0044a000: the first MFD showing `page` shows `to` instead (none shows it: nothing).
func _put_back(page: int, to: int) -> void:
	if host.cockpit == null:
		return
	for m in host.cockpit.mfds:
		if m.page == page:
			m.page = to
			return


## FUN_0044e6e0: with an EO mode and the previous master mode 5 / 6, page 5 (and page 6 when leaving 5 for
## another mode) go back to what they replaced; EO mode 0.
func _eo_leave() -> void:
	if eo.mode == EoSensor.NONE or not master_prev in [5, 6]:
		return
	_put_back(5, _replaced[5])
	if master_prev == 5:
		_put_back(6, _replaced[6])
	eo.stop()


## The EO start of master modes 5 / 6 and event 0x5a(6) (FUN_00449810, FUN_00450280): FLIR on the pod (class
## 0x1a limits), TV on the selected store; aimed at the radar's target (FLIR; TV only the Maverick 635), else
## (FLIR) at the EO centre point with the laser on, else free.
func _eo_start(mode: int) -> void:
	var aim = null
	var lk: Dictionary = radar.locked()
	if not radar.damaged and not lk.is_empty() and (mode == EoSensor.FLIR or stores.current_type() == 635):
		aim = String(lk.key)
	elif mode == EoSensor.FLIR and eo.laser:
		aim = eo_centre
	eo.start(mode, mode == EoSensor.FLIR, aim, now)
	eo_on_unit = aim is String
	tv_weapon = null


## Event 0x5a(6) (key I) / 0x5b(6) (MENU "FLIR"): only with the pod, page 6 not shown and page 5 not shown;
## then page 6 (on `mfd`, or placed like 0x5a) and the FLIR. Not a toggle. ctl+0x934 keeps the page it replaced;
## 0x5a placed on the Left (1 MFD, or Left not radar) keeps 6 instead (the exe stores the new page there).
func flir_on(mfd = null) -> bool:
	var c = host.cockpit
	# Ours, the modern MFDs: the TGP shows beside the WPN (page 5), as on the real jet; only one TGP.
	var busy := [6] if modern_f16 else [5, 6]
	# Ours: the F-35I's panoramic display keeps its own formats (pcd.gd), its nodes' pages 5 / 6 refuse nothing.
	if not flir_pod or c == null or (c.pcd == null and c.mfds.any(func(m): return m.page in busy)):
		return false
	if mfd != null:
		_replaced[6] = mfd.page
		mfd.page = 6
	else:
		var m = c.show_mfd_page(6)
		_replaced[6] = 6 if m != null and m == c.mfds[0] else c.replaced_page
	_eo_start(EoSensor.FLIR)
	return true


## The laser key (the F-15I's laser fire button, TO 1F-15E-1 p. 1-69): with its HUD in command in NAV and no laser
## firing it cages / uncages the velocity vector; else event 0x6a, as the displays' LSR buttons always are.
func laser_button() -> void:
	var c = host.cockpit
	if c != null and c.f15e():
		var caged: int = ClassDB.class_call_static(
			"IafRealHud", "cage_key", c.vv_caged, hud_mode, bool(c.mpd.state(0).hud_cmd), eo.laser
		)
		if caged >= 0:
			c.vv_caged = caged == 1
			return
	mfd_event(0x6a)


## The MFD and key events of the EO / HARM / stores pages (FUN_005219e0 → the controller): 0x14 / 0x15 EO zoom,
## 0x20 WIDE / SPOT, 0x6a laser, 0x37 HARM select; ours −1 the GPS bomb's PRE / VIS.
func mfd_event(ev: int, arg = null) -> void:
	match ev:
		0x14, 0x15:
			eo.zoom_step(ev == 0x14)
		0x20:
			eo.wide_spot()
		0x6a:
			if modern_f16:
				laser_fire = flir_pod and laser_arm and not laser_fire  # it fires through IafEo.lasing (_update_pod)
			else:
				eo.laser_key(flir_pod and (laser_arm or eo.laser))  # ours: lasing needs LASER ARM (always on in 1998)
		-20:
			seeker_key(1)  # ours, Modern IAF's jets: the F-16 SMS's SPOT / SCAN (OSB 2 of the AAM page; f16_mfd.gd)
		-4:
			tgp_stby = not tgp_stby  # ours, the modern MFDs: the TGP's OSB 1, STBY / A-G
		-7:
			# Ours, the modern MFDs: the TGP's OSB 6, WHOT / BHOT / TV.
			tgp_video = ClassDB.class_call_static("IafEo", "video_next", tgp_video, false)
		-5:
			tgp_tms(1)  # ours, the modern MFDs: the TGP's CZ, the cursor's slews zeroed: back on the SPI
		-6:
			# Ours, the modern MFDs: the RESET MENU's MSMD RESET, the sensors' canned modes (IafF16Mfd.msmd_canned).
			var k: PackedInt32Array = ClassDB.class_call_static(
				"IafF16Mfd", "msmd_canned", master, stores.current_type(), override == 1
			)
			if not radar.real.is_empty():
				radar.canned(k[0], now)
			if k[1] == 1:
				tgp_stby = false
		-1:
			gps_mode_key()  # ours: the F-16 SMS / WPN format's PRE / VIS OSB (key K; cockpit/f16_mfd.gd)
		-2:
			sel_jett = db.real and not sel_jett  # ours: the F-16 SMS's S-J OSB (Weapon data Real, selective_jettison)
		-3:
			# Ours, the modern MFDs: the SMS's PROF1 / PROF2 (IafRipple toggle_profile).
			release_pairs = _ripple.toggle_profile(stores.current_name(), release_pairs)
		-40:
			if nav != null:
				nav.osb(String(arg))  # ours: the FLIR and TFR formats' OSBs (cockpit/f16_mfd.gd NAV_EVENT)
		-30:
			set_ag_submode(String(arg))  # ours: the SMS A-G submode menu's pick (cockpit/f16_mfd.gd)
		-31, -32:
			delivery_key(-30 - ev)  # ours: the SMS's fuze (OSB 18) and arming delay (OSB 17)
		-50:
			bay_doors_manual = not bay_doors_manual  # ours, the F-35I's SMS DOORS (pcd.gd, command 301)
		-51:
			gps_step_key()  # ours, the F-35I's WPN-S STEP: the next PRE target (key Shift+K)
		0x37:
			if String(arg) != harm.selected:  # FUN_005358b0: the selected entry sends nothing
				harm.select(String(arg))
				_harm_capture()


## Event 0x8a(x, y): the EO slew / lock (docs/mfd.md); a TV camera locks only while its launched weapon flies.
## Ours: with the real F-16 FCR and no EO picture running, the same keys slew the radar's acquisition cursor (the
## cursor control moves the sensor of interest; inferred until the SOI is built, avionics-plan.md G8).
func eo_pan(x: int, y: int) -> void:
	# Ours, Modern IAF: the cursor keys move the sensor whose display is commanded (cockpit.gd soi_format; the F-15E's
	# TDC works the commanded format, TO 1F-15E-1 fig. 1-14; the F-35I the same, inferred): the HSD's cursor, the FCR's,
	# the pod; with the HUD, or a format without a cursor of its own (the F-15I's TSD), the 1998 rule below.
	var soi: String = host.cockpit.soi_format() if Settings.modern_mfds() and host.cockpit != null else ""
	hsd_rate = Vector2(x, -y) * HSD_SLEW if soi == "HSD" else Vector2.ZERO
	# Ours: a cursor still slewing stops with every key event; the one the keys move now starts again below. The display
	# command can have moved on with the key held, and the release then reaches another sensor.
	if not radar.real.is_empty():
		radar.set_cursor_slew(0.0, 0.0)
	var o := own()
	if soi in ["FCR", "HSD"] and eo.mode != EoSensor.NONE and eo.track == eo.FREE and eo.rate != Vector2.ZERO:
		eo.pan(0, 0, now, _eo_base(o), _eo_from(o), eo_centre, tv_flying())
	var moves_point: bool = (
		(soi == "TSD" or (soi == "" and master in AG_MASTERS))
		and bool(Settings.airframe(jet_type).get("cursor_designates", false))
	)
	desig_rate = Vector2.ZERO
	# Ours: with no sensor's display commanded (the HUD, the F-15I's TSD) and the navigation FLIR's picture on the HUD,
	# the cursor is snap-look (held; nav_pod.gd).
	if nav != null:
		var look: bool = not moves_point and not soi in ["FCR", "HSD", "TGP", "WPN"] and nav.picture_on()
		nav.snap = Vector2(signf(x), signf(y)) if look else Vector2.ZERO
		if nav.snap != Vector2.ZERO:
			return
	# Ours, the F-15I's (definition `cursor_designates`): with the TSD commanded, or the HUD in an air-to-ground master
	# mode, the cursor keys move the designated ground point (the HUD's and the TSD's mark).
	if moves_point:
		desig_rate = Vector2(x, y)
		return
	if soi == "HSD":
		return
	if soi == "FCR" and not radar.real.is_empty():
		radar.set_cursor_slew(x * 0.01, y * 0.01)
		return
	# A slew takes the pod off the SPI (CZ slaved it): with the pod the SOI, and on a jet with a built-in pod (its
	# definition's `flir`) whenever the pod's picture is on, as its cursor keys then move it.
	var built_in: bool = eo.mode == EoSensor.FLIR and bool(Settings.airframe(jet_type).get("flir", false))
	if (soi in ["TGP", "WPN"] or built_in) and (x != 0 or y != 0):
		tgp_slaved = false
	if not radar.real.is_empty() and eo.mode == EoSensor.NONE and not soi in ["TGP", "WPN"]:
		radar.set_cursor_slew(x * 0.01, y * 0.01)
		return
	eo.pan(x, y, now, _eo_base(o), _eo_from(o), eo_centre, tv_flying())


## The HSD cursor's slew (MFD px/s per key unit of ±100; inferred).
const HSD_SLEW := 0.4
const AG_MASTERS := [1, 2, 5, 6]  # IafModes' bombs, A/G gun, laser bomb, TV
## The F-15I's cursor keys on the designated point (IafRadar.cursor_step), ± 100 across and away.
var desig_rate := Vector2.ZERO


## Ours, the modern MFDs: TMS with the TGP the SOI (the DCS F-16 manual, a simulator manual; inferred for the Sufa's
## Litening): `dir` 0 up a POINT track on the unit under the cross, else an AREA track on the ground there; 2 right an
## AREA track; 1 down back to the SPI (slaved); 3 left nothing.
func tgp_tms(dir: int) -> void:
	if dir == 3 and modern_f16 and eo.mode == EoSensor.FLIR and host.get("cockpit").soi_format() == "TGP":
		# TMS left with the TGP the SOI: the FLIR's polarity (modern-iaf/docs/research/pods.md §3.5).
		tgp_video = ClassDB.class_call_static("IafEo", "video_next", tgp_video, true)
		return
	if eo.mode != EoSensor.FLIR or pod_state() != 3:  # no track while NOT TIMED OUT or in STBY
		return
	match dir:
		0, 2:
			var key := _unit_at(eo_centre) if dir == 0 else ""
			eo.start(EoSensor.FLIR, true, key if key != "" else eo_centre, now)
			eo_on_unit = key != ""
			tgp_slaved = false
		1:
			tgp_slaved = true
			var p = spi()
			if p != null:  # no SPI: the pod holds where it looks
				eo.start(EoSensor.FLIR, true, p, now)
			eo_on_unit = false


## The unit whose drawn model holds `p` (within 2 m of its box; the EO pick's bounds), "" none.
func _unit_at(p: Vector3) -> String:
	for u in _units():
		var n = u.ent.node
		if n is Node3D and n.has_meta("eo_box"):
			var b: AABB = (
				(host.global_transform.affine_inverse() * (n as Node3D).global_transform)
				* (n.get_meta("eo_box") as AABB)
			)
			if b.grow(2.0).has_point(to_scene(p)):
				return String(u.key)
	return ""


## The SPI (the sensor's point of interest, world): the radar's designated ground point, else the current steerpoint on
## the ground, else the EO camera's point on the ground; null: none (no route and no camera on the ground).
func spi() -> Variant:
	if radar.designated:
		return radar.desig
	var c = host.cockpit
	if c == null or c.waypoints.is_empty():
		return eo_centre if eo.camera and eo_on_ground else null
	var w: Vector2 = c.waypoints[clampi(c.current_waypoint, 0, c.waypoints.size() - 1)].world
	var g = host.mission_ground(Vector3(w.x, w.y, 0.0))
	return Vector3(w.x, w.y, float(g) if g != null else 0.0)


## Per update: the slaved pod follows the SPI; the HSD cursor slews; the SMS profile of a newly selected weapon.
func _modern_update() -> void:
	if ews != null:
		ews.update()
	if tgp_slaved and eo.mode == EoSensor.FLIR:
		var p = spi()
		if p != null and (p.distance_to(eo.point) > 1.0 or eo.target != ""):
			eo.start(EoSensor.FLIR, true, p, now)
	if flir_pod:
		_update_pod()
	if nav != null:
		nav.update()
	var c = host.cockpit
	if hsd_rate != Vector2.ZERO and c != null and c.soi_format() == "HSD":
		c.mfds[c.soi].real.hsd_slew(hsd_rate.x * _dt, hsd_rate.y * _dt)
	var name: String = stores.current_name()
	if name != _prof_name:
		_prof_name = name
		var pairs = _ripple.recall_profile(name)
		if pairs != null:
			release_pairs = pairs


## The designated point (else the current steerpoint, which the first move designates) moved by the cursor keys.
func _slew_designation() -> void:
	var from = spi()
	if from == null:
		return
	var p: Vector3 = ClassDB.class_call_static(
		"IafRadar", "cursor_step", from, own().pos, desig_rate.x, desig_rate.y, _dt
	)
	var g = host.mission_ground(Vector3(p.x, p.y, 0.0))
	radar.designate(p.x, p.y, float(g) if g != null else 0.0, now)


## The modern F-16s' pod per update (modern-iaf/docs/weapons.md §7.2): its power with the avionics (powered on the
## ground it cools; a jet whose avionics are up from the start, or that gets them in the air, has it timed out), the
## masking cue, a POINT track whose unit is gone falls back to an AREA track on its last point, and the laser
## (IafEo.lasing: the pod working, LASER ARM, not masked, the laser key or the automatic laser within LASER ST TIME of
## the released laser bomb's impact).
func _update_pod() -> void:
	var up := _up("mmc") and _up("r_hdpt")  # the targeting pod on 5R: RIGHT HDPT's power (start.rs SYSTEMS)
	var o := own()
	if not up:
		pod_power_at = NAN
	elif is_nan(pod_power_at):
		pod_power_at = now if _pod_seen and o.wow else -1.0e6
	_pod_seen = true
	var d: Vector3 = (eo_centre - o.pos).normalized()
	tgp_masked = (
		eo.mode == EoSensor.FLIR
		and ClassDB.class_call_static("IafEo", "masked", Vector3(d.dot(o.right), d.dot(o.fwd), d.dot(o.up)))
	)
	if eo.mode == EoSensor.FLIR and eo.target != "" and eo.unit_pos.is_valid() and eo.unit_pos.call(eo.target) == null:
		eo.start(EoSensor.FLIR, true, eo.point, now)  # the tracked unit gone: an AREA track where it was
		eo_on_unit = false
	if _laser_bomb != null and _laser_bomb.ended:
		_laser_bomb = null
	if pod_state() != 3:
		laser_fire = false  # the pod off, cooling or in STBY: the laser key's latch ends (pressed again once working)
	eo.laser = ClassDB.class_call_static("IafEo", "lasing", pod_state(), laser_arm, tgp_masked, laser_fire, laser_ttg())


## The pod's state (IafEo.pod_state): 0 off, 1 NOT TIMED OUT, 2 STBY, 3 working; the 1998 game's pod always works.
func pod_state() -> int:
	if not modern_f16:
		return 3
	var on: float = -1.0 if is_nan(pod_power_at) else now - pod_power_at
	return ClassDB.class_call_static("IafEo", "pod_state", on, tgp_stby)


## The released laser bomb's time to impact (s), -1 none.
func laser_ttg() -> float:
	if _laser_bomb == null or _laser_bomb.ended:
		return -1.0
	return ClassDB.class_call_static(
		"IafEo", "time_to_impact", _laser_bomb.position(now), _laser_bomb.velocity(now), _laser_bomb.aim
	)


## The launched TV weapon still flies (mcp+0xc's +0x48 == 1).
## Z (event 0x1f, FUN_0044a240 case 0x1f): on → off; off → on only with an EO picture (a TV status, or the FLIR).
func full_screen_key() -> void:
	full_screen = not full_screen and eo.full_screen_ok(tv_status())


## Per frame (FUN_00448b20 @449334): the EO mode or the TV status gone ends it; the flying TV weapon destroyed (event
## 0x4d with the camera's carrier) ends it with a fly-by of the impact (host full_screen_impact).
func _update_full_screen() -> void:
	var flying := tv_flying()
	if full_screen and _tv_was_flying and not flying:
		full_screen = false
		if host.has_method("full_screen_impact"):
			host.full_screen_impact(tv_weapon.position(now) if tv_weapon != null else own().pos)
	_tv_was_flying = flying
	if full_screen and not eo.full_screen_ok(tv_status()):
		full_screen = false


func tv_flying() -> bool:
	return tv_weapon != null and not tv_weapon.ended


## The camera's eye: the flying TV weapon, else the jet (FUN_004604c0).
func _eo_from(o: Dictionary) -> Vector3:
	return tv_weapon.position(now) if tv_flying() else o.pos


## The camera's base (heading, pitch): the flying TV weapon's velocity, else the jet's nose.
func _eo_base(o: Dictionary) -> Vector2:
	if tv_flying():
		var v: Vector3 = tv_weapon.velocity(now)
		if v.length() > 0.0:
			return Vector2(atan2(v.x, v.y), asin(clampf(v.z / v.length(), -1.0, 1.0)))
	return _base(o)


## The jet's (heading, pitch) for the EO camera's base (roll 0).
static func _base(o: Dictionary) -> Vector2:
	var f: Vector3 = o.fwd
	return Vector2(atan2(f.x, f.y), asin(clampf(f.z, -1.0, 1.0)))


## The EO camera this frame and its centre point (FUN_00450480): with the cockpit drawn (views 1, 0x12, 0x16,
## the snaps) the first terrain point, unit or building under the line of sight (the original's centre-pixel depth
## pick; ours: the terrain ray-marched, the shown units' model bounds and the scenery ray-tested; nothing → 1e8 m
## along it), else 1e7 m along it.
func _eo_update() -> void:
	if not eo.camera:
		return
	var o := own()
	var b := _eo_base(o)
	var eye := _eo_from(o)
	eo_eye = eye if tv_flying() else null
	eo_ae = eo.angles(now, b, eye)
	eo_dir = eo.los(eo_ae, b)
	var views = host.get("views")
	# Ours, Modern IAF: the pod keeps its point in every view (a release waits for it).
	if views != null and not views.cockpit_drawn() and not full_screen and not Settings.modern_mfds():
		eo_centre = eye + eo_dir * 1.0e7
		eo_on_ground = false
		return
	var hit = ground_hit(eye, eo_dir)
	var far: float = (hit - eye).length() if hit != null else 100000.0
	var centres := PackedVector3Array()
	var halves := PackedVector3Array()
	for u in _units():
		# What is drawn: the shown model's bounds (not the damage cube: an airfield's 0x564 spans 400 km).
		var n = u.ent.node
		if not n is Node3D or not n.is_visible_in_tree():
			continue
		if not n.has_meta("eo_box"):  # ponytail: cached per node; a model swapped under it keeps the old bounds
			n.set_meta("eo_box", Gltf.model_aabb(n))
		var lb: AABB = n.get_meta("eo_box")
		if lb.size != Vector3.ZERO:
			var sb: AABB = (host.global_transform.affine_inverse() * n.global_transform) * lb  # the scene frame
			var c0 := to_world(sb.position)
			var c1 := to_world(sb.end)
			centres.append((c0 + c1) * 0.5)
			halves.append((c0 - c1).abs() * 0.5)
	var d: float = ClassDB.class_call_static("IafEo", "unit_pick", eye, eo_dir, centres, halves, far)
	# The scenery's walls, roofs and crowns (docs/scenery.md §4): the ray march above can step past a thin building.
	var sd: float = IafScenery.ray(eye, eo_dir, far if d < 0.0 else d)
	if sd >= 0.0:
		d = sd
	if d >= 0.0:
		hit = eye + eo_dir * d
	eo_centre = hit if hit != null else eye + eo_dir * 1.0e8
	eo_on_ground = hit != null


## The first terrain point along a ray (world), or null within 100 km: steps of 2 % of the distance (at
## least 25 m), then 8 halvings.
func ground_hit(from: Vector3, dir: Vector3) -> Variant:
	var a := 0.0
	var s := 25.0
	while a < 100000.0:
		var b := a + s
		var p := from + dir * b
		var g = host.mission_ground(p)
		if g != null and p.z <= float(g):
			for i in 8:
				var m := (a + b) * 0.5
				var q := from + dir * m
				var gm = host.mission_ground(q)
				if gm != null and q.z <= float(gm):
					b = m
				else:
					a = m
			return from + dir * b
		a = b
		s = maxf(25.0, b * 0.02)
	return null


## The HARM sensor's scan (FUN_0045b960: with the RWR's 2 s refresh, FUN_0044a1a0, and when it comes on) and the
## page's capture after a selection.
func _harm_capture() -> void:
	var o := own()
	var list := []
	var cb = host.ai.combat if host.get("ai") != null else null
	for u in _units():
		var e: Dictionary = u.ent
		if int(e.state) >= 4 or not e.get("radiating", true):
			continue  # the scan skips units in state 4 / 5; Modern IAF's sites while their radar is off (ai.md §15)
		# search: a hostile site without a brain never locks (docs/ai.md §14); the RWR source lists it (harm.rs).
		list.append(
			{
				"key": u.key,
				"type": int(e.get("type_code", -1)),
				"klass": int(e.get("klass", -1)),
				"name": String(e.get("name", "")),
				"pos": u.pos,
				"ecm": bool(e.get("ecm", false)),
				"search": u.hostile and cb != null and cb.brain_of(e) == null
			}
		)
	var c = host.get("cockpit")
	harm.source = Settings.harm_targets
	harm.capture(list, rwr.slots, o.pos, _base(o), c != null and bool(c.indicators[6]), host.mission_ground)


## Ctrl+Return (controller case 0x33): in HUD mode 8 with more than one entry, the next HARM target.
func harm_next() -> void:
	if hud_mode == 8 and harm.list.size() > 1:
		harm.step(true)


## The TV status (FUN_00460940): 0 NO SOURCE unless the TV weapon (the flying one, else the selected store) is a
## 635 / 640 / 650; 1 RDY before launch and for a launched Maverick, else the guided weapon's 2 TRA / 3 TER; 0 when
## the selected store has no rounds left and (nothing flies or a Maverick flies).
func tv_status() -> int:
	var flying := tv_flying()
	var ft: int = int(tv_weapon.weapon.type) if flying else -1
	var gs: int = tv_weapon.status() if flying and ft != 635 else 0
	return ClassDB.class_call_static(
		"IafRelease",
		"tv_status",
		ft,
		gs,
		stores.current_type(),
		stores.total(stores.current_type(), stores.current_name())
	)


## The TV page's "%3d" (FUN_004d6ac0 of the TV weapon's time left: < 0 → 0, > 300 → 60); 0 before a launch
## (UNCERTAIN: the original reads the store's motion then).
func tv_time() -> int:
	if tv_weapon == null:
		return 0
	return int(ClassDB.class_call_static("IafRelease", "shown_time", tv_weapon.time_left(now)))


## ']' (event 0x3e): next AA store unless an AA missile is already selected in NAV.
func select_aa() -> void:
	if _modes.aa_key_cycles(stores.current_type()):
		_next(1)
	_master_from_type(true)
	_mfd_page()


## '[' (event 0x3c): next AG store unless a non-AA store is already selected in NAV.
func select_ag() -> void:
	if not _modes.mode_keys_free():
		return  # the DGFT / MSL OVRD switch holds the A-A mode (IafModes.mode_keys_free)
	if _modes.ag_key_cycles(stores.current_type()):
		_next(2)
	_master_from_type(false)
	_mfd_page()


## Ours, the F-16's ICP A-A (`aa`) or A-G button: that master mode, or from it back to NAV (IafModes.icp_button);
## nothing while the DGFT / MSL OVRD switch is thrown.
func icp_master(aa: bool) -> void:
	if releasing or not _modes.mode_keys_free():
		return
	if _modes.icp_button(aa):
		_set_hud_mode(0)
		_mfd_page()
	elif aa:
		select_aa()
	else:
		select_ag()


## Ours, the DGFT / MSL OVRD switch thrown toward `to` (1 DGFT, 2 MSL OVRD; again: centred): DGFT selects the SRM
## (else an A-A missile) and the radar's ACM, MSL OVRD a radar missile and CRM; centred, the station and radar mode
## before come back (IafModes.override_throw, modern-iaf/docs/ufc.md). Returns the new position.
func override_key(to: int) -> int:
	if releasing or firing:
		return override
	var st := []
	for i in 10:
		st.append([stores.type_of(i), stores.displayed(i)])
	if override == 0:
		_override_from = {"station": stores.cur, "radar": int(radar.mode)}
	var r: Dictionary = _modes.override_throw(to, st)
	if override == 0:
		if stores.select_station(int(_override_from.get("station", stores.cur))):
			_master_from_type(Stores.category(stores.current_type()) == 1)
		if not radar.real.is_empty():
			radar.set_mode(int(_override_from.get("radar", radar.mode)), now)
	else:
		# No A-A missile loaded: DGFT still gives the gun (its EEGS), MSL OVRD leaves the store (inferred).
		if int(r.station) >= 0 and stores.select_station(int(r.station)):
			_master_from_type(true)
		elif override == 1 and hud_mode != 3:
			select_aa()
		if not radar.real.is_empty() and int(r.radar) >= 0:
			radar.set_mode(int(r.radar), now)
	_mfd_page()
	host.sounds.play("SFX_BUTTON")
	return override


## Ours, the F-15I's weapon mode select switch (TO 1F-15E-1 fig. 1-14; docs/f15i.md §4.3): `to` 0 MRM, 1 SRM, 2 GUN
## selects that station and the A/A master mode (IafModes.weapon_mode_station: MRM a radar missile, else any A/A
## missile; SRM an IR missile, else any; GUN the gun); nothing to select: no change. Returns the store selected ("GUN"
## the gun), "" none.
func weapon_mode(to: int) -> String:
	if releasing or firing:
		return ""
	var st := []
	for i in 10:
		st.append([stores.type_of(i), stores.displayed(i)])
	var i: int = ClassDB.class_call_static("IafModes", "weapon_mode_station", to, st)
	if i < 0 or not stores.select_station(i):
		return ""
	_master_from_type(true)
	_mfd_page()
	host.sounds.play("SFX_BUTTON")
	return "GUN" if to == 2 else stores.name_of(stores.cur)


## FUN_00454210 / FUN_00454240: not while releasing or firing.
func _next(kind: int) -> void:
	if releasing or firing:
		return
	stores.cycle(kind, true)


## M (event 0x63): NAV -> AA -> AG -> NAV; blocked while releasing. Then every MFD gets the cycle position's page
## (LAB_0044b9fb, IafModes.m_key_pages); a HARM page placed there keeps the page it replaced (ctl+0x92c).
func master_key() -> void:
	if releasing or not _modes.mode_keys_free():
		return
	match _modes.master_key():
		"aa":
			select_aa()
		"ag":
			select_ag()
		"nav":
			_set_hud_mode(0)
			_mfd_page()
	var c = host.cockpit
	if c != null:
		var rwr_panel := int(c.layout.get("PANELRWR", {}).get("Active", 0)) == 1
		var pages: PackedInt32Array = ClassDB.class_call_static(
			"IafModes", "m_key_pages", m_cycle, c.mfds.size(), rwr_panel, stores.current_type() == 590
		)
		for i in mini(pages.size(), c.mfds.size()):
			if pages[i] == 10:
				_replaced[10] = c.mfds[i].page
			c.mfds[i].page = pages[i]
	# R (FUN_004ad8f0) as the cycle position wants the radar A-A / A-G (IafModes.m_key_radar).
	var n: int = c.mfds.size() if c != null else 0
	for k in ClassDB.class_call_static("IafModes", "m_key_radar", m_cycle, n, radar.aa, radar.mode):
		radar.toggle_aa_ag(now)
	host.sounds.play("SFX_BUTTON")  # FUN_00450a60(0x23) + FUN_0044fb10: SFX_BUTTON, the player's jet only


## N (event 0x62, p = 0): the master mode p (NAV).
func nav_key(p: int) -> void:
	if not _modes.mode_keys_free():
		return
	_modes.nav_key(p)
	if p == 0:
		_set_hud_mode(0)
	_mfd_page()


## MFD stores page station button (event 0x4c): select that station.
func select_station(i: int) -> void:
	if stores.select_station(i):
		_master_from_type(Stores.category(stores.current_type()) == 1)
		_mfd_page()
		host.sounds.play("SFX_BUTTON")


# --- release (Space) --------------------------------------------------------------------------------


func _flag(i: int) -> bool:
	var f: Array = host.player_damage.flags
	return i < f.size() and bool(f[i])


## Ours: system `name` up (Modern IAF's per-system power, cockpit.gd up); always without a cockpit.
func _up(name: String) -> bool:
	return host.cockpit == null or host.cockpit.up(name)


func _weapons_down() -> bool:
	return DMG_WEAPONS.any(func(i): return _flag(i))


## Ours, Modern IAF's data rule (modern-iaf/docs/weapons.md §7.1): the selected store's first need that nothing on the
## jet gives (IafStores.unmet: its record's `needs` against every carried store's `gives`, and the laser of a built-in
## pod, the aircraft definition's `flir`), "" none. The 1998 game's records name no needs.
func unmet_need() -> String:
	var needs: PackedStringArray = stores.station(stores.cur).get("w", {}).get("needs", PackedStringArray())
	for n in Settings.airframe(jet_type).get("weapons", {}).get("waived_needs", []):
		var at := needs.find(n)
		if at >= 0:
			needs.remove_at(at)
	if needs.is_empty():
		return ""
	var gives := PackedStringArray()
	for i in Stores.PYLONS:
		var st: Dictionary = stores.station(i)
		if int(st.get("count", 0)) > 0:
			gives.append_array(st.w.get("gives", PackedStringArray()))
	if bool(Settings.airframe(jet_type).get("flir", false)):
		gives.append("laser")
	if Settings.arm_cft:
		gives.append("cft")  # on the jet's station 0, no pylon
	var left: PackedStringArray = ClassDB.class_call_static("IafStores", "unmet", needs, gives)
	return left[0] if not left.is_empty() else ""


## The SMS's word for an unmet need `n` in RDY's place (ours, weapons.md §7.1; the dash-34 legends are not public):
## NO LASER for a missing laser, the blocking store's own name for a need `!x` (TANK: a tank aboard holds the
## AIM-7M; inferred), "" none.
static func need_legend(n: String) -> String:
	if n == "":
		return ""
	return n.substr(1).to_upper() if n.begins_with("!") else "NO " + n.to_upper()


## Space (event 0x40): HUD mode 1..8; the gear handle down only with Safety off and the gun; not
## with weapon systems damage (flag 20).
func fire_selected() -> void:
	if not master_arm and not (_may_fire() and stores.current_type() in AA_TYPES + [Stores.GUN]):
		return
	if sel_jett:
		if master_arm:
			selective_jettison()  # Weapon data Real: the S-J page up, WPN REL jettisons the selected store
		return
	if not ClassDB.class_call_static(
		"IafRelease",
		"space_allowed",
		hud_mode,
		host.gear_down,
		safety_off,
		stores.current_type() == Stores.GUN or armt_switch,
		_flag(20)
	):
		return
	# FUN_00454270
	if _weapons_down() or releasing or stores.total(stores.current_type(), stores.current_name()) == 0:
		return
	if _training_mode():
		return
	# Ours, Modern IAF: the F-16's ST STA switch off, no store releases; the gun fires (cockpit.md §5.2, inferred).
	if stores.current_type() != Stores.GUN and not _up("st_sta"):
		return
	# Ours, Modern IAF's data rule: a store whose need nothing on the jet meets (a laser bomb with no pod) is held.
	if unmet_need() != "":
		return
	# The F-15s' central computer failed: no AIM-120 (TO 1F-15E-1 p. 3-28A; the F-15C's inferred).
	if stores.current_type() == 600 and host.cockpit != null and host.cockpit.cc_failed:
		return
	releasing = true
	match stores.current_type():
		Stores.GUN:
			gun_trigger()
		570, 580, 590, 600, 610:
			_release_missile()
			releasing = false  # FUN_004545e0: W+0xac cleared after a non-bomb release
		635, 640:
			_release_tv()
			releasing = false
		500, 510, 560, 650:
			_bomb_space()


## MASTER ARM at ARM, or at SIMULATE in a training round against an aggressor (shared/ai/aggressor.gd: its shots
## simulated, docs/ai.md §26): at SIMULATE only the air-to-air missiles and the gun fire (fire_selected).
func _may_fire() -> bool:
	return master_arm or (master_sim and host.get_node_or_null("Aggressor") != null)


## Space up (event 0x41, FUN_00456100): bomb types stop the ripple timer and unfreeze the HUD.
func release_selected() -> void:
	releasing = false
	_await_solution = false
	if stores.current_type() == Stores.GUN:
		gun_stop()
	if stores.current_type() in BOMB_TYPES:
		_ripple_next = INF
		ripple_left = 0
		if hud_mode in [5, 6]:
			ag.frozen = false  # FUN_0045d150(1)


# --- jettison (Shift+C, event 0x48) ----------------------------------------------------------------

## W+0xb8 tanks jettisoned, W+0xbc bombs jettisoned.
var tanks_jettisoned := false
var bombs_jettisoned := false


## Event 0x48: nothing with the gear handle down; the first press drops the tanks (FUN_00458760), the
## next ones the bombs (FUN_00458d10). Weapon data Real: the F-16's emergency jettison (emergency_jettison).
func jettison() -> void:
	if db.real:
		emergency_jettison()
		return
	if host.gear_down:
		return
	if not tanks_jettisoned:
		_jettison_tanks()
	elif not bombs_jettisoned:
		_jettison_bombs()


## Shift+R "Cheat: Reload Weapons" (FUN_00450780 case 4): only with the gear handle up, the radar in STBY, the speed
## brakes out and HUD mode 4 (AG gun); false = refused, no message. Then FUN_00456ce0 puts every station back to its
## initial count, unless the tanks or the bombs were jettisoned (W+0xb8 / W+0xbc); the message shows either way.
func cheat_reload() -> bool:
	if host.gear_down or radar.mode != radar.STBY or not host.brakes or hud_mode != 4:
		return false
	if not (tanks_jettisoned or bombs_jettisoned):
		stores.reload()
		_push_stores()
	return true


## FUN_0045ee10, the release permission of bombs and jettisons: load factor ≥ 0 and |roll| ≤ 90°. Weapon data Real
## (ours, docs/real-weapons.md §1.11) adds the release limits of store `type` (0: none, the jettisons): a bomb at most
## 600 KCAS, an AGM-65 at most Mach 1.2 and 30° of bank, neither in a dive past 60° (release.rs real_release_allowed).
func release_allowed(type := 0) -> bool:
	var st: Dictionary = host.flight_state() if host.flight != null else {}
	if st.is_empty():
		return true
	if db.real and type in [500, 510, 635, 650]:
		var h: float = float(st.alt_ft) / 3.2808
		var climb: float = float(st.vs_fpm) / 196.85
		return ClassDB.class_call_static(
			"IafRelease", "real_release_allowed", type, float(st.g), float(st.roll), float(st.speed), h, climb
		)
	return ClassDB.class_call_static("IafRelease", "release_allowed", float(st.g), float(st.roll))


## The A-A missiles' types: the jettisons keep them (T.O. 1F-16A-1).
const AA_TYPES := [570, 580, 600, 610]
## Weapon data Real: the stations whose racks went with a jettison (their rack models hidden), and the bay stations a
## jettison waits to drop until the doors are open.
var _racks_gone := {}
var _bay_jett := []
## Weapon data Real: the F-16 SMS's selective jettison page is up (S-J, OSB 11): WPN REL jettisons, it does not fire.
var sel_jett := false
## The F-15I's late jettisons: [their time, jettison.rs's rows], 65 ms after the CFT stations.
var _late_jett := []
const LATE_S := 0.065
## The F-16's GND JETT ENABLE switch at ENABLE (cockpit3d.gd _systems): the jettisons work on the ground too.
var gnd_jett := false
## The F-35I's JETTISON knob (cockpit3d_controls.gd "jett_sel"): JETT_ALL, JETT_EXT or JETT_SEL; ALL on every other jet.
var jett_select := 0
const JETT_ALL := 0
const JETT_EXT := 1
const JETT_SEL := 2


## Weapon data Real (ours, docs/real-weapons.md §1.11): the F-16's EMER STORES JETTISON, "a one-step operation which
## clears all expendable stores and racks except air-to-air missiles", released unarmed and unguided (T.O.
## 1F-16A-1). One press; on the ground only with GND JETT ENABLE (gnd_jett; T.O. GR1F-16CJ-1 p. 1-107). No release
## permission: the button works in any attitude. The F-35I the same way, its bay stores once the doors are
## open (inferred: no public F-35 jettison procedure).
##
## The F-35I's JETTISON knob (jett_select, its 3D cockpit's `JETT_SEL`) picks what goes: ALL every station, EXT the
## external ones (the bays' stay), SEL the selected store's stations (selective_jettison).
func emergency_jettison() -> void:
	if _wow() and not gnd_jett:
		return
	match jett_select:
		JETT_EXT:
			_jettison_stations(Stores.PYLONS.filter(func(i): return not _internal(i)), true)
		JETT_SEL:
			selective_jettison()
		_:
			_jettison_stations(Stores.PYLONS, true)


## The flight model has the jet on the ground (weight on wheels).
func _wow() -> bool:
	return host.flight != null and bool(host.flight_state().get("on_ground", false))


## Weapon data Real: the F-16's selective jettison (T.O. 1F-16A-1: SEL JETT, the stations, WPN REL): every station of
## the selected store goes, unarmed, with its rack (the manual's RACK selection); never the A-A missiles. The stations
## are the selected store's (ours: no station-by-station choice on the page).
func selective_jettison() -> void:
	if _wow() and not gnd_jett:
		return
	var t: int = stores.current_type()
	var nm: String = stores.current_name()
	var sel := []
	for i in Stores.PYLONS:
		if int(stores.type_of(i)) == t and stores.name_of(i) == nm:
			sel.append(i)
	_jettison_stations(sel)


## The F-15I's armament control system in its training mode (the ARMT format's TRNG; jettison.rs): releases and the
## gun are simulated, nothing leaves the jet (inferred: the TO names the HUD's TRNG cue alone). The jettisons work.
func _training_mode() -> bool:
	return host.cockpit != null and host.cockpit.mpd != null and host.cockpit.mpd.trng()


## The F-15I's pylons 0..8 for its selective jettison (jettison.rs): STORE 1, AAM 2, POD 4, RACK 8.
func jett_facts() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in 9:
		var f := 0
		if stores.stations.has(i):
			f = 1 if stores.displayed(i) > 0 else 0
			f |= 2 if int(stores.type_of(i)) in AA_TYPES else 0
			f |= 4 if _is_pod(i) else 0
			f |= 8 if float(stores.station(i).get("rack_kg", 0.0)) > 0.0 else 0
		out.append(f)
	return out


## The F-15I's JETT button, the SELECT JETT knob's centre: what jettison.rs picks by the knob leaves, the CFT stations
## first and their wing station LATE_S later (TO 1F-15E-1 fig. 1-57).
func jett_button() -> void:
	var late := []
	for d in host.cockpit.mpd.jett(jett_facts(), host.gear_down, safety_off):
		if d[2]:
			late.append(d)
		else:
			_drop_stations([d[0]], d[1] > 0)
	if not late.is_empty():
		_late_jett = [now + LATE_S, late]


## Stations `list` (pylons, Stores.PYLONS) jettisoned the Real way: each store but the A-A missiles and the pods falls
## unarmed (no burst) and unguided, a tank's fuel goes (as FUN_00458760), the station's rack goes too. Bay stations
## wait for their doors (_bay_wait; update() goes on with them once open).
func _jettison_stations(list: Array, emergency := false) -> void:
	_drop_stations(list.filter(func(i): return _jettisonable(i, emergency)), true)


## `list`'s stores leave; with `rack`, their racks too.
func _drop_stations(list: Array, rack: bool) -> void:
	var bays := list.filter(func(i): return _internal(i))
	if not bays.is_empty() and _bay_wait(bays[0]):
		_bay_jett = bays
		list = list.filter(func(i): return not _internal(i))
	var was: bool = stores.unlimited
	stores.set_unlimited(false)
	var tank := false
	ewws_jammer_sync.call_deferred()
	for i in list:
		var t: int = stores.type_of(i)
		var is_tank: bool = "LB" in stores.name_of(i)
		while stores.displayed(i) > 0:
			if _hangs(i, true):
				break
			_drop_store(i, _jettison_aim(t), true)
			if is_tank:
				stores.jettisoned(i)
				tank = true
			else:
				stores.fired(i)
		if rack and stores.hung != i:
			stores.jettison_rack(i)
			_racks_gone[i] = true
	if tank:
		_tank_fuel_gone()
	stores.set_unlimited(was)
	_push_stores()
	_update_store_nodes()


## Station i holds a pod: the 1998 game's by name, Modern IAF's by their record.
func _is_pod(i: int) -> bool:
	var n: String = stores.name_of(i)
	return "FLIR" in n or "ECM" in n or bool(stores.station(i).get("w", {}).get("pod", false))


## Station i holds what a Real jettison drops: a store but an A-A missile (in an `emergency` jettison, save one whose
## record's `jettison` says the button ejects it: the F-15's AIM-7, TO 1F-15E-1 "all AIM-7 missiles"), or a rack.
func _jettisonable(i: int, emergency := false) -> bool:
	# The pods stay too (the F-16's targeting, navigation and ECM pods hang on stations the jettison does not release;
	# inferred), so the laser and the ECM keep their pod: the 1998 game's by name, Modern IAF's by their record.
	var w: Dictionary = stores.station(i).get("w", {})
	if (stores.type_of(i) in AA_TYPES and not (emergency and bool(w.get("jettison", false)))) or _is_pod(i):
		return false
	return stores.displayed(i) > 0 or float(stores.station(i).get("rack_kg", 0.0)) > 0.0


## FUN_00458760 (with the release permission): every pylon whose store name contains "LB" releases
## one store (count −1 even with Unlimited ammo, drag updated, no weight update), falling as a
## ballistic object to the ground 500 m ahead (_fireEndVec); then, when the fuel is at or above
## FuelWeight, the fuel and its maximum become FuelWeight (motion 0x18): the tanks' fuel is gone.
func _jettison_tanks() -> void:
	if not release_allowed():
		return
	var was: bool = stores.unlimited
	stores.set_unlimited(false)
	for i in Stores.PYLONS:
		if stores.stations.has(i) and "LB" in stores.name_of(i) and stores.displayed(i) > 0:
			_drop_store(i, _jettison_aim(int(stores.type_of(i))))
			stores.jettisoned(i)
	_tank_fuel_gone()
	stores.set_unlimited(was)
	tanks_jettisoned = true
	_push_stores()
	_update_store_nodes()


## FUN_00458760: when the fuel is at or above FuelWeight, the fuel and its maximum become FuelWeight (motion 0x18).
## Ours, the 6-DoF: the gone tanks' own capacity and fuel leave; a tank still aboard (a selective jettison) keeps its
## own. Called with Unlimited ammo still off, so the counts are the stations'.
func _tank_fuel_gone() -> void:
	if host.flight == null:
		return
	var keep := 0.0
	var centre := 0.0
	for i in Stores.PYLONS:
		if stores.stations.has(i) and "LB" in stores.name_of(i) and stores.displayed(i) > 0:
			var kg := float(stores.station(i).w.weight_lb) * 0.4536
			keep += kg
			if i in [4, 12, 13]:  # stores.rs centre stations
				centre += kg
	if host.flight.jettison_tanks(keep, centre):
		return
	var st: Dictionary = host.flight.state()
	if float(st.fuel_lbs) >= float(st.internal_fuel_kg) * 2.2046:
		host.flight.set_fuel(float(st.internal_fuel_kg))


## FUN_00458d10 (with the release permission; Unlimited ammo off meanwhile): every round of the
## stations 0..8 holding a bomb type other than rockets (500, 510, 650) falls to the ground 500 m
## ahead (_fireEndVec), with the usual drag / weight updates; then W+0xbc.
func _jettison_bombs() -> void:
	if not release_allowed():
		return
	var was: bool = stores.unlimited
	stores.set_unlimited(false)
	for i in Stores.PYLONS:
		var t: int = stores.type_of(i)
		if not t in [500, 510, 650]:
			continue
		while stores.displayed(i) > 0:
			if _hangs(i, true):
				break
			var n := [bombs.size(), guided.size(), gps_bombs.size()]
			_drop_store(i, _jettison_aim(t))
			# Jettisoned, not released: its burst is no hit in the combat logbook.
			for bm in bombs.slice(n[0]) + gps_bombs.slice(n[2]):
				bm.jettisoned = true
			for g in guided.slice(n[1]):
				g.set_meta("jettisoned", true)
			stores.fired(i)
	stores.set_unlimited(was)
	bombs_jettisoned = true
	_push_stores()
	_update_store_nodes()


## Ours: station i's store hangs (the flight's failure `hung_store`, failures.rs; training.md §15) and stays on the jet;
## a `jettison` may free it.
func _hangs(i: int, jettison := false) -> bool:
	if host.flight == null or not host.flight.has_method("set_hung_store"):
		return false
	var was: int = stores.hung
	var stays: bool = stores.hold(i, int(host.flight.failures().get("hang_store", 0)), jettison)
	if stays and was < 0:
		# The recording's `hung`, with the bombs of its name that can still leave (training.rs no_bomb_left).
		var left: int = stores.total(stores.type_of(i), stores.name_of(i)) - 1
		_combat_event({"event": "hung", "weapon": stores.name_of(i), "left": left})
	host.flight.set_hung_store(stores.hung >= 0)
	return stays


## FUN_004d7260: the store's _fireEndVec (0, 500, 0) in body axes from the jet, on the terrain.
func _jettison_aim(type: int) -> Vector3:
	var m: Dictionary = db.motion_for(type, 0)
	var fe := Vector3(m.get("_fireEndVecX", 0.0), m.get("_fireEndVecY", 500.0), m.get("_fireEndVecZ", 0.0))
	var o := own()
	var a: Vector3 = o.pos + o.right * fe.x + o.fwd * fe.y + o.up * fe.z
	a.z = Bombs._h(host.mission_ground, a)
	return a


# --- the gun ----------------------------------------------------------------------------------------


## Tab (event 0x42): the gear handle down needs Safety off.
func gun_key() -> void:
	if host.gear_down and not safety_off:
		return
	gun_trigger()


## FUN_004579f0: the first round at once, then the 0.2 s timer and the gun sound loop.
func gun_trigger() -> bool:
	if not _may_fire() or _weapons_down() or _flag(DMG_GUN) or firing or _training_mode():
		return false
	firing = true
	if stores.station(9).is_empty():
		return false
	if not _gun_shot():
		return false  # quirk: firing stays set without a timer until the release
	_gun_next = now + GUN_PERIOD
	if _gun_sound == null:
		var code := (
			"SFX_AIRCRAFT_FIRED_WEAPON" if stores.name_of(9) in ["20 MM", "25 MM"] else "SFX_ENTITY_FIRED_WEAPON"
		)
		_gun_sound = host.sounds.play(code, "OST_GUNBULLET")
		_place_sound(_gun_sound, body_to_world(_gun_offset()))
	return true


## FUN_00457b40.
func gun_stop() -> void:
	_gun_next = INF
	if _gun_sound != null:
		host.sounds.stop(_gun_sound)
		_gun_sound = null
	firing = false
	flush_burst()


## The burst's rounds into the recording as one `fire` (the combat logbook), at the gun's stop and before a score.
func flush_burst() -> void:
	if _burst > 0:
		_combat_event({"event": "fire", "weapon": stores.name_of(9), "n": _burst, "gun": true})
	_burst = 0


## A combat logbook event into the flight's recording (terrain_view.gd blackbox_event; docs/blackbox.schema.json).
func _combat_event(e: Dictionary) -> void:
	if host.has_method("blackbox_event"):
		host.blackbox_event(e)


## The player released one `w` (the combat logbook's weapons fired).
func _log_fire(w: Dictionary) -> void:
	_combat_event({"event": "fire", "weapon": String(w.get("name", "")), "n": 1})


## The player's air-to-air missile `w` launched from `o` at `target` ({} none): a `shot` into the recording with the
## target's range and the missile's reach then (its DLZ, [max, min] m), a training lesson's `shots_in_reach`
## (modern-iaf/docs/training.md §16.11). Live and simulated shots alike.
func _log_shot(w: Dictionary, o: Dictionary, target: Dictionary) -> void:
	if not int(w.get("type", 0)) in AA_TYPES:
		return
	var e := {"event": "shot", "weapon": String(w.get("name", "")), "type": int(w.type)}
	if not target.is_empty():
		var z: Array = Missile.dlz(_motion(w), {"pos": o.pos, "fwd": o.fwd, "vel": o.vel}, target)
		e["range_m"] = roundf(o.pos.distance_to(target.pos))
		if z.size() >= 2:
			e["max_m"] = roundf(float(z[0]))
			e["min_m"] = roundf(float(z[1]))
	_combat_event(e)


## The player's `w` burst on `hit` (the units its blast damaged): a hit when any is an enemy (the combat logbook).
func _log_hit(w: Dictionary, hit: Array, n := 1, gun := false) -> void:
	if not host.has_method("enemy_of_player"):
		return
	if hit.any(func(e): return host.enemy_of_player(e)):
		var ev := {"event": "impact", "weapon": String(w.get("name", "")), "n": n}
		if gun:
			ev["gun"] = true
		_combat_event(ev)


## FUN_00456d40: one round (out of rounds: the gun stops, silently).
func _gun_shot() -> bool:
	if stores.displayed(9) == 0:
		gun_stop()
		return false
	if not gun.next_free():
		return false
	var o := own()
	var d: Vector3 = shot_line(o)
	# Weapon data Real: the round flies the shot line and falls by its own ballistics (no AG lead in the aim).
	var a: Vector3 = gun.aim_point(o.pos, o.vel, d, hud_mode == 4 and not db.real)
	var me := _me()
	gun.fire(
		now,
		o.pos,
		body_to_world(_gun_offset()),
		o.vel,
		a,
		String(radar.locked().get("key", "")),
		String(me.get("key", "")),
		easy_aiming
	)
	var agg = host.get_node_or_null("Aggressor")
	if agg != null:
		agg.round_fired(me)
	var before: int = stores.displayed(9)
	stores.consume(9)
	_gun_k = maxi(before - stores.displayed(9), 1)
	_burst += _gun_k
	return true


## The player's shot line for `o` (own()): the original's nose 1° up (FUN_00456ff0), or the cockpit's [HUD]
## GunElevationDeg (Modern IAF's jets: the rounds leave along the HUD's gun cross, docs/real-hud.md "A-A gun").
func shot_line(o: Dictionary) -> Vector3:
	var pit = host.get("cockpit")
	var deg = pit.layout.get("HUD", {}).get("GunElevationDeg") if pit != null else null
	return GunRounds.shot_dir(o.fwd, o.up) if deg == null else GunRounds.shot_dir_at(o.fwd, o.up, float(deg))


func _gun_offset() -> Vector3:
	var g = descriptor.get("stations", {}).get("StationGun", descriptor.get("gun"))
	var k: float = host.aircraft.scale.x if host.aircraft != null else 1.0  # the model's Present scale
	return Vector3(g[0], g[1], g[2]) * k if g is Array else Vector3.ZERO


## FUN_004d6130 for a round: a sphere hit blasts the round's candidate list, a ground / end-of-flight
## detonation every unit around; the impact effect (small fireball, SFX_WEAPON_EXPLODED/OST_GUNBULLET)
## only on a hit (at the unit) or on the ground.
func _gun_detonate(_r: Dictionary, pos: Vector3, cands, hit: Dictionary) -> void:
	var w: Dictionary = stores.station(9).get("w", {"power": 100.0, "radius": 50.0})
	var me := _me()
	var agg = host.get_node_or_null("Aggressor")
	if agg != null and (agg.gun_hit(me, hit) or master_sim):
		return  # a training round's simulated hit, or any round at SIMULATE (aggressor.gd): no damage
	if host.runtime != null and not me.is_empty():
		_log_hit(w, host.runtime.area_damage(pos, float(w.power), float(w.radius), me, "gun", cands), _gun_k, true)
	if not hit.is_empty():
		gun_hit_effect(hit.pos if hit.has("pos") else pos)


## A gun round's impact at world point `at` (also the ground units' AAA rounds): a splash on water, else the
## small fireball and SFX_WEAPON_EXPLODED/OST_GUNBULLET.
func gun_hit_effect(at: Vector3) -> void:
	var sp := to_scene(at)
	var water: bool = (host.terrain.surface_at(sp) & host.terrain.SURFACE_WATER) != 0
	var g = host.scene_ground(sp)
	if water and (g == null or sp.y < g + 10.5):
		# FUN_0059df20, class 0x17 on water: 0x60000 splash + ring, scale 1 (docs/damage.md §6.1).
		host.effects.explosion(sp, DamageEffects.F_SPLASH | DamageEffects.F_RING, 1.0, 95.0, g if g != null else sp.y)
		_place_sound(host.sounds.play("SFX_SPLASH"), at)
		return
	host.effects.explosion(sp, DamageEffects.F_SMALL_FIRE, 1.5, 1.2, g if g != null else sp.y)
	if Settings.original_art():
		_place_sound(host.sounds.play("SFX_WEAPON_EXPLODED", "OST_GUNBULLET"), at)
	else:
		host.sounds.heard("SFX_WEAPON_EXPLODED", "BURST_SHELL", host.to_global(sp))


# --- homing weapons (class 0x18: 570, 580, 590, 600, 610, 635; docs/weapons.md §5, §11) ---------------

## The OST of each weapon type (the sound table's sub code 1).
const WEAPON_OST := {
	570: "OST_HEATMISSILE",
	580: "OST_LIMITEDHEATMISSILE",
	590: "OST_HARM",
	600: "OST_RADARMISSILE",
	610: "OST_SEMIRADARMISSILE",
	620: "OST_HEATSAM",
	630: "OST_RADARSAM",
	635: "OST_MAVRICK",
	640: "OST_TVMISSILE",
	650: "OST_LASERBOMB"
}
## The cued point of a lock-on-after-launch missile: this far along the cued line (the original's _fireEndVec distance).
const LOAL_CUE_M := 10000.0
## W+0x274: the semi-active (610) missiles launched at a target and still flying; the radar losing its track
## (FUN_00458130) turns their guidance off.
var semi_active: Array = []
## Ours, the F-15I's FLOOD (TO 1F-15E-1 HUD window 19, "Flood Launch"): the AIM-7s launched on the flood beam's
## nearest aircraft; each guides while the beam still holds that aircraft (_flood_illumination).
var flood_guided: Array = []
var _missile_id := 0


## FUN_004545e0 -> FUN_00454b70 (570 / 580 / 590 / 600 / 610): HUD mode 1, 2 or 8; the target and q of
## FUN_00457f70 from that HUD mode's object (1 the IR seeker, 2 the MRM sight on the radar's target, 8 the HARM
## sight on the HARM page's selection). A 610 with a target makes the radar lock it (FUN_004ad880(2), STT) and
## joins the semi-active list.
func _release_missile() -> void:
	if not hud_mode in [1, 2, 8]:
		return
	var i: int = stores.fire_station()
	if i < 0 or stores.displayed(i) <= 0:
		return
	if _bay_wait(i):
		_bay_retry = true
		return
	var st: Dictionary = stores.station(i)
	var w: Dictionary = st.w
	var o := own()
	var tq := _launch_target(o)
	var target: Dictionary = tq[0]
	var q: float = tq[1]
	# Release point: the store's slot (the last drawn) or the pylon, through the attitude.
	var slots: Array = st.slots
	var n := int(st.count)
	var at: Vector3 = slots[n - 1] if n >= 1 and n <= slots.size() else st.attach
	# Ours (the Sufa's AIM-9X / Python 5, docs/weapons.md §13.1): without a lock the missile flies toward the cued line,
	# the helmet's in the free-look / padlock views, else the nose, and locks on after launch (_loal).
	var cue = null
	if target.is_empty() and w.get("loal", false):
		var axis: Vector3 = o.view_fwd if o.get("helmet", false) else o.fwd
		cue = body_to_world(at) + axis.normalized() * LOAL_CUE_M
	_log_shot(w, o, target)
	var mis := launch_homing(w, body_to_world(at), o, String(target.get("key", "")), q, _me(), cue)
	if int(w.type) == 610 and not target.is_empty():
		if radar.locked().is_empty() and String(target.get("key", "")) == _flood_key():
			flood_guided.append(mis)  # a flood launch: no lock, the beam illuminates
		else:
			radar.lock_stt()
			semi_active.append(mis)
	if not mis.has_meta("sim"):
		if Settings.original_art():
			_place_sound(
				host.sounds.play("SFX_AIRCRAFT_FIRED_WEAPON", WEAPON_OST.get(int(w.type), "OST_RADARMISSILE")), mis.p0
			)
		else:
			launch_sound(mis, i)
		_log_fire(w)
		_vtrs_release(w, mis)
	stores.fired(i)
	_push_stores()
	_update_store_nodes()


## FUN_004545e0 -> FUN_00454b70 cases 0x27b / 0x280 (the TV weapons, player): the launch data of FUN_0045db70 —
## the camera not started on a unit: the EO centre point (FUN_00450480), no unit, q 1; started on one (the
## Maverick): the radar's target (radar on, a lock or a TWS selection) and the EO centre as the point (UNCERTAIN:
## the original leaves the point uninitialised). The Maverick 635 flies the homing motion at the unit or the
## point; the TV missile 640 the guided motion at the point. The camera then rides it; the weapon's model goes on
## EoSensor.SELF_LAYER, out of the camera's picture.
func _release_tv() -> void:
	var i: int = stores.fire_station()
	if i < 0 or stores.displayed(i) <= 0:
		return
	if db.real and not release_allowed(int(stores.type_of(i))):
		return  # Weapon data Real: outside the AGM-65's launch limits (ours)
	var st: Dictionary = stores.station(i)
	var w: Dictionary = st.w
	var o := own()
	var unit := ""
	if eo_on_unit and not radar.damaged:
		unit = String(radar.locked().get("key", ""))
	var slots: Array = st.slots
	var n := int(st.count)
	var at: Vector3 = slots[n - 1] if n >= 1 and n <= slots.size() else st.attach
	var pos := body_to_world(at)
	if int(w.type) == 635:
		tv_weapon = launch_homing(w, pos, o, unit, 1.0, _me(), eo_centre)
	else:
		tv_weapon = launch_guided(w, pos, o.vel, eo_centre, _me())
	var node = tv_weapon.get_meta("node") if tv_weapon.has_meta("node") else null
	if node != null:
		for g: VisualInstance3D in node.find_children("*", "VisualInstance3D", true, false):
			g.layers = 1 << (EoSensor.SELF_LAYER - 1)
	_place_sound(host.sounds.play("SFX_AIRCRAFT_FIRED_WEAPON", WEAPON_OST.get(int(w.type), "OST_TVMISSILE")), pos)
	_log_fire(w)
	_vtrs_release(w, null)
	stores.fired(i)
	_push_stores()
	_update_store_nodes()


## Modern IAF: the launch of `mis` from station `i` (-1: none, a site or a team) heard as what it is (sound_rules.rs
## launch, modern-iaf/docs/sound.md §1.15), its flight loop from the motor's light-off. The own jet's launch stays with
## the jet (heard inside through its structure), any other's is heard from where it left.
func launch_sound(mis: RefCounted, i := -1) -> void:
	if Settings.original_art() or mis.has_meta("sim"):
		return
	var owner: Dictionary = mis.get_meta("owner", {})
	var mine := is_same(owner, _me())
	var def: Dictionary = Settings.airframe(jet_type if mine else int(owner.get("type_code", -1)))
	var ejected: bool = (
		int(mis.weapon.type) in [600, 610]
		and i in Stores.PYLONS
		and Stores.LETTERS[i] in String(def.get("ejector_stations", ""))
	)
	var l: Array = IafFlightSounds.launch(String(mis.weapon.name), owner.get("shoulder", false), ejected)
	if mine:
		host.sounds.play("SFX_AIRCRAFT_FIRED_WEAPON", l[0])
	else:
		host.sounds.heard("SFX_ENTITY_FIRED_WEAPON", l[0], host.to_global(to_scene(mis.p0)))
	var loop = mis.get_meta("sound")
	if loop != null and l[1] > 0.0:
		loop.stop()  # (a pause set before a 3-D player's first physics frame is lost)
		await get_tree().create_timer(l[1], false).timeout
		if is_instance_valid(loop) and not host.sounds.silenced:
			loop.play()


## The burst of weapon `w` at world point `p`: the original's row `ost`; Modern IAF's by its explosive (sound_rules.rs
## burst), a rocket's its own.
func _burst_sound(ost: String, w: Dictionary, p: Vector3) -> void:
	if Settings.original_art():
		_place_sound(host.sounds.play("SFX_WEAPON_EXPLODED", ost), p)
		return
	var sub: String = ost if ost == "OST_ROCKET" else IafFlightSounds.burst(float(w.power))
	host.sounds.heard("SFX_WEAPON_EXPLODED", sub, host.to_global(to_scene(p)))


## A unit hit at world point `p`: its debris (Modern IAF: with its burst, as late and faint).
func _hit_sound(p: Vector3) -> void:
	if Settings.original_art():
		_place_sound(host.sounds.play("SFX_WEAPON_HIT_TARGET"), p)
	else:
		host.sounds.heard("SFX_WEAPON_HIT_TARGET", "None", host.to_global(to_scene(p)))


## One guided weapon (640 / 650) leaves its launcher (FUN_004d5d10 -> FUN_00563f90) toward the aim point; its
## model, no trail (FUN_004da090 draws them for 560..635 only). Not player-specific.
func launch_guided(w: Dictionary, pos: Vector3, vel: Vector3, point: Vector3, owner: Dictionary) -> RefCounted:
	var g := Guided.new()
	g.launch(w, _motion(w).merged({"modern": Settings.modern_mfds()}), now, pos, vel, point, db.debug_param)
	g.set_meta("owner", owner)
	var node := _instance(String(w.get("model_path", "")), w.get("detailed", true))
	if node != null:
		host.add_child(node)
		node.scale = Vector3.ONE * float(w.get("scale", 1.0))
	g.set_meta("node", node)
	g.set_meta("sound", host.sounds.play("SFX_OBJECT_SPECIFIC", WEAPON_OST.get(int(w.type), "OST_TVMISSILE")))
	guided.append(g)
	if is_same(owner, _me()):
		last_launched = g
	return g


## The guided weapons' flight; the TV missile steers to the EO centre point while the cockpit is drawn (each TV
## update: weapon vfunc +0x2c, a non-Maverick in TRA / TER, views 1 / 0x12 / 0x16). Bursts as a falling store.
func _update_guided() -> void:
	var views = host.get("views")
	if tv_flying() and tv_weapon in guided and (views == null or views.cockpit_drawn()):
		tv_weapon.set_aim(eo_centre)
	for g in guided.duplicate():
		var gone := false
		while not gone and g.next_update <= now:
			gone = g.update(g.next_update, host.mission_ground)
		var p: Vector3 = g.last_pos if gone else g.position(now)
		var node: Node3D = g.get_meta("node") if g.has_meta("node") else null
		if node != null:
			node.position = to_scene(p)
			_orient(node, g.velocity(now))
		_place_sound(g.get_meta("sound"), p)
		if gone:
			guided.erase(g)
			if _fuze_armed(g.get_meta("arm", {}), now):
				var mine: bool = g.get_meta("owner", {}).get("player", false) and not g.get_meta("jettisoned", false)
				_bomb_detonate({"w": g.weapon, "node": node, "sound": g.get_meta("sound"), "mine": mine}, p)
			else:  # ours: a laser bomb that hit before its fuze armed (modern-iaf/docs/weapons.md §9)
				duds += 1
				if node != null:
					node.queue_free()
				host.sounds.stop(g.get_meta("sound"))


## FUN_00457f70 with the HUD mode's object: [target unit {} none, q]. Without Easy aiming the object's target
## counts only inside its launch circle (vfunc +0x30) and q = vfunc +0x38 × 0.8 (v1.1); with Easy aiming any
## target and q = 1. A target with a controller whose ECM is on, against the radar seeker (vfunc +0x18 = 2):
## q − rand. At least 0.1.
func _launch_target(o: Dictionary) -> Array:
	var units := _units()
	var sight_q := 1.0
	var target := {}
	match hud_mode:
		1:
			target = seeker.current(units) if easy_aiming else seeker.target_in_circle(o, units)
		2, 8:
			var s := _sight(o, units)
			if (
				not s.target.is_empty()
				and (
					easy_aiming
					or ClassDB.class_call_static(
						"IafMrmSight", "target_in_circle", IrSeeker.screen_offset(o, s.target.pos), s.locked
					)
				)
			):
				target = s.target
				sight_q = float(s.q)
	# Ours, the F-15I's FLOOD: an AIM-7 without a lock goes for the flood beam's nearest aircraft (TO 1F-15E-1 HUD
	# window 19, "Flood Launch"; inferred: the -34's procedure is not public).
	if target.is_empty() and hud_mode == 2 and stores.current_type() == 610 and _flood_key() != "":
		target = _unit_of(_flood_key())
	if target.is_empty():
		return [target, 1.0]
	var ecm = float(randi() & 0x7fff) / 32767.0 if hud_mode == 2 and bool(target.get("ecm", false)) else null
	return [
		target, ClassDB.class_call_static("IafRelease", "launch_q", hud_mode, seeker.lock, sight_q, easy_aiming, ecm)
	]


## The MRM circle's base size (FUN_00463210); IafMrmSight (iaf_avionics::sight) draws the rest of the sight.
const MRM_R0 := 5.0


## The MRM (mode 2) / HARM (mode 8) sight this frame: {target (vfunc +0x28: the radar's A-A lock or TWS
## selection / the HARM page's selected emitter), locked (vfunc +0x2c), dlz [max, min], dist, r (the circle
## size), pred (the predicted point, world), q (vfunc +0x38)}. `units` the weapons' list (`_units`); null: the target
## found by its key alone (`_unit_of`, every frame's sight without the list made).
func _sight(o: Dictionary, units = null) -> Dictionary:
	var find := func(key: String) -> Dictionary: return _unit(units, key) if units != null else _unit_of(key)
	var target := {}
	var locked := false
	if hud_mode == 8:
		locked = harm.selected != ""
		target = find.call(harm.selected)
	elif hud_mode == 1:
		# The IR object (vtable 0x601700): vfunc +0x28 the seeker's target, +0x2c (FUN_00463330) the radar's lock.
		locked = radar.has_lock()
		target = find.call(String(seeker.target_key))
	else:
		locked = radar.has_lock()
		var lk: Dictionary = radar.locked()
		if radar.aa and not lk.is_empty():
			target = find.call(String(lk.key))
	var out := {"target": target, "locked": locked, "dlz": [], "dist": 0.0, "r": MRM_R0, "pred": null, "q": 1.0}
	if target.is_empty() or not locked:
		return out
	var d: float = (target.pos - o.pos).length()
	out.dist = d
	out.dlz = selected_dlz(o, target)
	out.r = ClassDB.class_call_static("IafMrmSight", "circle", true, out.dlz, d)
	out.pred = ClassDB.class_call_static("IafMrmSight", "predicted", target.pos, target.get("vel", Vector3.ZERO), d)
	var hud_only: bool = host.get("views") != null and host.views.type == Views.HUD_ONLY
	out.q = (
		ClassDB.class_call_static("IafMrmSight", "in_circle", IrSeeker.screen_offset(o, out.pred), out.r, hud_only)[1]
	)
	return out


## The shown unit `key` as `_units` gives it, {} none: from the list when it is made for this update, else the
## store's record of that unit alone.
func _unit_of(key: String) -> Dictionary:
	var rt = host.runtime
	if key == "" or rt == null:
		return {}
	if _units_memo != null and _units_memo[0] == [rt.unit_serial, rt.entities.size()]:
		return _unit(_units_memo[1], key)
	_refresh_store(rt)
	return _store.unit(key)


static func _unit(units: Array, key: String) -> Dictionary:
	if key == "":
		return {}
	for u in units:
		if u.key == key:
			return u
	return {}


## The DLZ (weapon vfunc +0x24 -> its motion's +0x74) of the selected store from the jet at a target ({} none):
## [max, min] metres; [] for a store without one (gun, decoys, pods).
func selected_dlz(o: Dictionary, target: Dictionary) -> Array:
	var w: Dictionary = stores.station(stores.cur).get("w", {})
	var t := int(w.get("type", 0))
	if t in [640, 650]:
		var g = host.mission_ground(o.pos)
		return Guided.dlz(_motion(w), o.pos.z - (float(g) if g != null else 0.1), o.vel, db.debug_param)
	if not t in [570, 580, 590, 600, 610, 635]:
		return []
	return Missile.dlz(_motion(w), {"pos": o.pos, "fwd": o.fwd, "vel": o.vel}, target)


## The weapons.ibx record of a weapon with its Real overrides.
func _motion(w: Dictionary) -> Dictionary:
	var m: Dictionary = db.motion_for(int(w.type), int(w.generation)).duplicate()
	m.merge(w.get("motion", {}), true)
	return m


## One homing weapon leaves its launcher (FUN_004d5d10 -> FUN_004d80c0): the chase motion from `pos` at the
## launcher's velocity / attitude `from` {vel, fwd, up, right}, at the unit `target` ("" = the _fireEndVec point
## in the launcher's body axes) with q. `owner` = the launcher's mission entity (the blast's attacker). The
## weapon's model and flight loop; a target with a controller (the player) hears the launch on its RWR
## (FUN_004d8130 -> FUN_0044e160). Not player-specific: AI launchers use it too.
func launch_homing(
	w: Dictionary, pos: Vector3, from: Dictionary, target: String, q: float, owner: Dictionary, at = null
) -> RefCounted:
	var m := _motion(w)
	var fe := Vector3(m.get("_fireEndVecX", 0.0), m.get("_fireEndVecY", 10000.0), m.get("_fireEndVecZ", 0.0))
	var point: Vector3 = at if at != null else pos + from.right * fe.x + from.fwd * fe.y + from.up * fe.z
	var mis := Missile.new()
	mis.launch(w, m, now, pos, from.vel, from.fwd, target, point, q, db.debug_param, from.up)
	_missile_id += 1
	mis.set_meta("id", _missile_id)
	mis.set_meta("owner", owner)
	# The launch distance: the RWR's missile list is sorted by it (FUN_004598a0), the decoy rule's scan order.
	var tu: Dictionary = _rwr_unit(target)
	mis.set_meta("dist", pos.distance_to(own().pos if target == String(_me().get("key", "")) else tu.get("pos", pos)))
	missiles.append(mis)
	if is_same(owner, _me()):
		last_launched = mis
	# Ours: a shot between a training round's two jets is simulated (shared/ai/aggressor.gd, docs/ai.md §26): it flies
	# unseen and unheard, gives no launch warning and hurts nothing; its burst is judged in place of the damage.
	var agg = host.get_node_or_null("Aggressor")
	var sim: int = agg.sim_side(owner, target, int(w.get("type", 0))) if agg != null else -1
	if sim >= 0:
		mis.set_meta("sim", sim)  # (no "node" and no "sound" meta: none drawn, none heard)
		agg.launched(mis, sim)
		return mis
	_missile_visual(mis)
	if target != "" and target == String(_me().get("key", "")):
		rwr.launch(String(owner.get("key", "")), _rwr_missile(mis))
		if host.has_method("blackbox_event"):
			host.blackbox_event(
				{
					"event": "launch",
					"key": String(owner.get("key", "")),
					"weapon": String(w.get("name", "")),
					"type": int(w.get("type", 0))
				}
			)
	return mis


## The RWR's record of a missile launched at the jet; "weapon" its kind (rwr.rs ir_guided), "launcher" its launcher's
## unit class (ews.rs launch_class).
func _rwr_missile(mis: RefCounted) -> Dictionary:
	return {
		"id": mis.get_meta("id"),
		"pos": mis.position(now),
		"decoy": String(mis.target_key).begins_with("decoy:"),
		"m": mis,
		"weapon": int(mis.weapon.get("type", 0)),
		"launcher": int(mis.get_meta("owner", {}).get("klass", -1))
	}


func _missile_visual(mis: RefCounted) -> void:
	var node := _instance(String(mis.weapon.get("model_path", "")), mis.weapon.get("detailed", true))
	if node != null:
		host.add_child(node)
		node.position = to_scene(mis.p0)
	mis.set_meta("node", node)
	# Flight loop (UNCERTAIN: code 0x8337e4, probably SFX_OBJECT_SPECIFIC / the weapon's OST).
	var s = host.sounds.play("SFX_OBJECT_SPECIFIC", WEAPON_OST.get(int(mis.weapon.type), "OST_HEATMISSILE"))
	mis.set_meta("sound", s)


## A homing weapon's target ({pos, vel, t: its sim time, a mission unit's the units' time}, {} gone): a mission unit,
## the player's jet, or a decoy ("decoy:<n>", its position; after its end it stays where it ended, UNCERTAIN).
func target_state(key: String, units: Dictionary) -> Dictionary:
	if key.begins_with("decoy:"):
		var dc: Dictionary = _decoy_by_id.get(int(key.substr(6)), {})
		if dc.is_empty():
			return {}
		var t: float = minf(now, float(dc.end))
		return {"pos": decoy_at(dc, t), "vel": Vector3.ZERO, "t": now}
	if key != "" and key == String(_me().get("key", "")):
		var o := own()
		return {"pos": o.pos, "vel": o.vel, "t": now}
	return units.get(key, {})


func _update_missiles() -> void:
	if missiles.is_empty():
		return
	var me := _me()
	var lock_key := String(radar.locked().get("key", "")) if radar.has_lock() else ""
	var list := missiles.duplicate()
	var ew: bool = Settings.modern_ew()
	for mis in list:
		var type := int(mis.weapon.get("type", 0))
		if mis.weapon.get("loal", false) and not mis.has_target:
			_loal(mis, _unit_map())
		# The player's active radar missile: the data link holds while the radar tracks its target (real-weapons.md
		# §2.2). An AI launcher's link always holds (inferred).
		if type == 600 and is_same(mis.get_meta("owner", {}), me):
			mis.set_link(lock_key != "" and lock_key == String(mis.target_key))
		if ew and type in DECOY_KINDS[Stores.CHAFF] and not mis.ended:
			_seeker_jam(mis)
	# Every missile's updates due, and its model, sound and trail head placed, in Rust (IafMissile.step_all): its
	# target a unit of the runtime's store (as `_units` gives it), the player's jet or a decoy (target_state).
	if host.runtime != null:
		_refresh_store(host.runtime)
	var r: Array = Missile.step_all(
		list,
		now,
		_store if host.runtime != null else null,
		func(key: String): return target_state(key, {}),
		_units_at,
		host.mission_ground,
		host
	)
	var ended: PackedByteArray = r[2]
	var age: PackedFloat64Array = r[3]
	var motor: PackedFloat64Array = r[4]
	var head: PackedVector3Array = r[5]
	var trails = host.trails
	for i in list.size():
		var mis = list[i]
		if ended[i] != 0:
			_missile_detonate(mis)
			continue
		# _trail's rule: drawn while the motor burns, or always without the Detailed effects.
		if trails == null:
			continue
		var burning := MissileFx.burning(String(mis.weapon.get("name", "")), age[i], motor[i])
		if not burning and trails.gpu != null:
			continue
		var diameter := float(mis.weapon.get("motion", {}).get("_diameterM", 0.0))
		if is_nan(head[i].x):
			# No model, or its first frame (the model's half length not yet kept).
			_trail(mis, mis.get_meta("node") if mis.has_meta("node") else null, burning, diameter)
		else:
			trails.emit(mis, head[i], trails.MISSILE, diameter)


## The weapons' units by key (`_units`), made once while the list is the same.
func _unit_map() -> Dictionary:
	var list := _units()
	if not is_same(list, _unit_map_of):
		_unit_map_of = list
		_unit_map_by = {}
		for u in list:
			_unit_map_by[u.key] = u
	return _unit_map_by


## Ours, Modern IAF (Settings.modern_ew; docs/real-weapons.md §2.6): a radar missile's seeker against its target's
## jammer. Once its seeker is on and outside the seeker's burn-through, one roll on its chance (ecm.rs
## seeker_jam_chance); taken, its guidance goes off for good (as the 1998 jammer's, FUN_004582f0).
func _seeker_jam(mis: RefCounted) -> void:
	if mis.has_meta("jam_rolled") or mis.guidance_off:
		return
	var key := String(mis.target_key)
	var ent: Dictionary = host.runtime.entities.get(key, {}) if host.runtime != null else {}
	# A target that cannot jam (a threat, a jet with its jammer off) needs nothing more this frame.
	if not ent.get("player", false) and float(ent.get("jam", 0.0)) <= 0.0:
		return
	var mine := key != "" and key == String(_me().get("key", ""))
	var jam: float = jam_share() if mine else float(ent.get("jam", 0.0))
	if jam <= 0.0:
		return
	var t := target_state(key, _unit_map())
	if t.is_empty():
		return
	var rcs = Settings.airframe(jet_type if mine else int(ent.get("type_code", -1))).get("rcs")
	var tgt := {"pos": t.pos, "vel": t.get("vel", Vector3.ZERO), "jam": jam}
	if rcs is Dictionary:
		tgt["rcs"] = rcs
	if mine:
		tgt.merge({"bays": bay_open(), "stores": stores.external()})
	var p: float = mis.jam_chance(now, tgt)
	if p <= 0.0:
		return
	mis.set_meta("jam_rolled", true)
	if randf() < p:
		mis.guidance_off = true


## Lock-on after launch (ours, docs/weapons.md §13.1): a missile flying at its cued point takes the unit nearest the
## line to that point that its seeker can lock (sight.rs `Seeker::loal`), then chases it.
func _loal(mis: RefCounted, units: Dictionary) -> void:
	var p: Vector3 = mis.position(now)
	var key: String = ClassDB.class_call_static("IafSeeker", "loal", mis.weapon, p, mis.aim_point - p, units.values())
	if key != "":
		mis.retarget(key)


## FUN_004d6130 for a homing weapon: every unit around (the blast decides), explosion and sound
## (UNCERTAIN look: a fireball of the weapon explosion), the flight loop stops; a missile at the player
## leaves its RWR (FUN_004d8160 -> FUN_0044e1d0).
func _missile_detonate(mis: RefCounted) -> void:
	missiles.erase(mis)
	semi_active.erase(mis)
	flood_guided.erase(mis)
	if mis.has_meta("sim"):
		var agg = host.get_node_or_null("Aggressor")
		if agg != null:
			agg.missile_end(mis)
		return
	var p: Vector3 = mis.last_pos
	var owner: Dictionary = mis.get_meta("owner", {})
	var hit := []
	# The release flag (combat.gd _release): 0, a script's miss for show, hurts nothing; 2, its kill shot, then
	# explodes the target (FUN_004d6130).
	var flag: int = mis.get_meta("flag", 1)
	# A physical missile that ended before its fuze armed does not burst (docs/real-weapons.md §2.5); a script's kill
	# shot still kills.
	if mis.dud and flag != 2:
		_missile_remove(mis, owner)
		return
	if host.runtime != null and not owner.is_empty() and flag != 0:
		hit = host.runtime.area_damage(p, float(mis.weapon.power), float(mis.weapon.radius), owner, "missile")
		if owner.get("player", false):
			_log_hit(mis.weapon, hit)
	if flag == 2 and host.runtime != null:
		host.runtime.scripted_kill(host.runtime.entities.get(String(mis.target_key), {}), owner)
	var sp := to_scene(p)
	var g = host.scene_ground(sp)
	var water: bool = (host.terrain.surface_at(sp) & host.terrain.SURFACE_WATER) != 0
	if water and (g == null or sp.y < g + 10.5):
		# FUN_0059df20, class 0x18 low on water: 0x60000 splash + ring, scale 3.
		host.effects.explosion(sp, DamageEffects.F_SPLASH | DamageEffects.F_RING, 3.0, 95.0, g if g != null else sp.y)
	else:
		host.effects.explosion(sp, DamageEffects.F_FIREBALL | DamageEffects.F_PUFF, 1.0, 5.0, g if g != null else sp.y)
	_burst_sound(WEAPON_OST.get(int(mis.weapon.type), "OST_HEATMISSILE"), mis.weapon, p)
	if not hit.is_empty():
		_hit_sound(p)
	_missile_remove(mis, owner)


## The missile's model, its sound and its RWR entry go.
func _missile_remove(mis: RefCounted, owner: Dictionary) -> void:
	var node: Node3D = mis.get_meta("node") if mis.has_meta("node") else null
	if node != null:
		node.queue_free()
	if mis.get_meta("sound") != null:
		host.sounds.stop(mis.get_meta("sound"))
	if rwr.missiles.any(func(e): return e.missile.id == mis.get_meta("id")):
		rwr.missile_end(String(owner.get("key", "")), _rwr_missile(mis))


## FUN_00458130 (the radar drops or changes its track: Q, R, S, Return, a click lock, Backspace, STT lost, a mode
## leaving STT): every semi-active missile still flying loses its guidance (motion +0x148 = 1); the list empties.
func _illumination_lost() -> void:
	for mis in semi_active:
		mis.guidance_off = true
	semi_active.clear()


## The F-15I's FLOOD beam's nearest aircraft (radar.rs Apg70 flood_key), "" none (FLOOD off, nothing in the beam).
func _flood_key() -> String:
	return String(radar.real.get("apg70", {}).get("flood_key", "")) if not radar.real.is_empty() else ""


## Every frame: an AIM-7 launched in FLOOD loses its guidance once the beam no longer holds its target (FLOOD off, the
## target out of the beam or past a nearer aircraft; inferred, as the STT launch's FUN_00458130).
func _flood_illumination() -> void:
	if flood_guided.is_empty():
		return
	var key := _flood_key()
	for mis in flood_guided.duplicate():
		if String(mis.target_key) != key:
			mis.guidance_off = true
			flood_guided.erase(mis)


## FUN_0053bcd0: the selected station has rounds left (not the weapon's total over every station).
func _station_has_rounds() -> bool:
	return float(stores.station(stores.cur).get("count", 0.0)) > 0.0


func _tone(kind: String) -> void:
	for pair in [["seek", "_seek_sound", "SFX_IR_SEEK"], ["lock", "_lock_sound", "SFX_IR_LOCK"]]:
		var cur = get(pair[1])
		if kind == pair[0]:
			if cur == null:
				set(pair[1], host.sounds.play(pair[2]))
				if tone_volume != 1.0:
					Rwr.scaled(get(pair[1]), tone_volume)
		elif cur != null:
			host.sounds.stop(cur)
			set(pair[1], null)
	_log_seeker()


## The flight recorder's "seeker" event (ours, docs/blackbox.schema.json): the tone and the seeker's target when either
## changes, with the target's distance, angle off the nose and afterburner, so a recording shows why there was
## no lock tone.
var _seeker_logged := ""


func _log_seeker() -> void:
	var tone: String = seeker._tone if hud_mode == 1 else ""
	var key: String = seeker.target_key if tone != "" else ""
	if "%s|%s" % [tone, key] == _seeker_logged or not host.has_method("blackbox_event"):
		return
	_seeker_logged = "%s|%s" % [tone, key]
	var e := {"event": "seeker", "tone": tone if tone != "" else "off", "weapon": stores.current_name()}
	var u: Dictionary = seeker.current(_units()) if key != "" else {}
	if not u.is_empty():
		var o := own()
		e["key"] = key
		e["off_nose_deg"] = snappedf(rad_to_deg(o.fwd.angle_to(u.pos - o.pos)), 0.1)
		e["afterburner"] = u.afterburner
		e["slaved"] = seeker.slaved()
	host.blackbox_event(e)


# --- bombs and rockets (docs/weapons.md §9) ----------------------------------------------------------

## The bomb types ("bomb types" of FUN_00457bc0): 500 bomb, 510 cluster, 560 rockets, 650 laser bomb.
const BOMB_TYPES := [500, 510, 560, 650]
const OST := {500: "OST_BOMB", 510: "OST_CLUSTERBOMB", 560: "OST_ROCKET", 650: "OST_LASERBOMB", 660: "OST_SHELL"}
## After the last bomb the symbols blink for 1.0 s (_DAT_0082f620).
const BLINK_TIME := 1.0
## The player's bombs: along-track correction clamped to ±_debugParam016 (single player).
const BOMB_CLAMP_PARAM := 16

## W+0xd4 quantity (1..14), W+0xd8 interval (10..200, the spacing in m and the period in ms),
## W+0xdc the period (s) (iaf_avionics::release::Ripple), W+0xd0 bombs left in this ripple, W+0x288 the ripple
## timer (next tick).
var ripple_qty: int:
	get:
		return _ripple.qty()
	set(v):
		_ripple.set_qty(v)
var ripple_int: int:
	get:
		return _ripple.interval()
var ripple_period: float:
	get:
		return _ripple.period()
var _ripple = ClassDB.instantiate("IafRipple")
var ripple_left := 0
var _ripple_next := INF
## W+0xf4..: the ripple line frozen at the first bomb.
var _ripple_line: Array = []
## Extras "Bomb release" Real (ours, docs/weapons.md §9.10): PAIRS (true) or SGL, toggled by stores page OSB 7.
var release_pairs := true
## The F-4E and the Kurnass 2000 release through the AWRU (one pair per press; the quantity counts stores).
const AWRU_TYPES := [120, 200]
## The mode-5 HUD object (FUN_0045d0a0 / update FUN_0045d1d0): +0xc impact, +0x18 target, +0x2c off the
## HUD (cockpit views), +0x30 time-to-go, +0x3c frozen (Space held), +0x40 blinking (until), and
## the world point the pipper is drawn at.
var ag := {
	"impact": Vector3.ZERO,
	"target": Vector3.ZERO,
	"off": false,
	"ttg": -1.0,
	"frozen": false,
	"blink_until": -INF,
	"pipper": null,
	"gps": {}
}
## The host's HUD test (cockpit views only): world point -> {off: bool, origin, dir (scene ray through
## the point clipped to the HUD edge toward the flight path marker)}; unset = always on the HUD
## (the original's other views).
var hud_clip: Callable
## Physics "fix_bomb_burst" (ours): bombs burst where they meet the terrain.
var bomb_burst_fix := false
## Falling stores: {b (bombs.gd state), w, node, sound, t0}.
var bombs: Array = []
## Rockets (560): the fixed-weapon motion of the gun rounds with weapons.ibx 560; {r, w, node}.
var rockets: RefCounted
var _rocket_nodes := {}  # pool index -> {node, w}


## Events 0x4a / 0x4b (stores MFD OSBs 0xe / 0xf quantity ±1, 0x13 / 0x14 interval ±10) ->
## FUN_004562a0 -> FUN_004562f0: quantity 1..14, interval 10..200, period max(0.1, interval / 1000).
## Ours: ev −1 (stores page OSB 7 with Bomb release Real) toggles PAIRS / SGL.
func ripple_event(ev: int, up: bool) -> void:
	if ev == -1:
		release_pairs = not release_pairs
	else:
		_ripple.step(ev == 0x4a, up)
	if modern_f16 or modern_f35:
		_ripple.keep_profile(stores.current_name(), release_pairs)  # the active SMS profile keeps them


## Extras "Bomb release" Real for the selected store: bombs, cluster and laser bombs (rockets keep the original).
func _real_release() -> bool:
	return Settings.bomb_release == "real" and stores.current_type() in [500, 510, 650]


## The release pulses of one press: the ripple quantity, or Real's pulses (iaf_avionics::release::Ripple::pulses).
func _pulses() -> int:
	return _ripple.pulses(release_pairs, jet_type in AWRU_TYPES) if _real_release() else ripple_qty


## FUN_00454270, bomb types (player): HUD mode 5 or 6; without a running ripple: W+0xd0 = quantity,
## the HUD freezes (FUN_0045d130: one update, then +0x3c), the timer starts now (the first bomb on
## the next tick), then one per period while Space is held.
func _bomb_space() -> void:
	if not hud_mode in [5, 6]:
		return
	if _ripple_next != INF:
		return
	# Ours, Modern IAF's F-16 submodes (modern-iaf/docs/weapons.md §9): CCRP / DTOS / LADD wait, WPN REL held, for the
	# solution (update); DTOS's press first designates the point under its TD box.
	var sub := ag_submode()
	if ClassDB.class_call_static("IafDelivery", "automatic", sub):
		if sub == "DTOS" and dtos_point == null:
			dtos_designate()
		_await_solution = true
		return
	ripple_left = _pulses()
	_update_ag()
	ag.frozen = true
	_ripple_next = now


## The ripple timer callback (FUN_0045a680 -> FUN_004545e0, player bombs).
func _ripple_tick() -> void:
	var t: int = stores.current_type()
	if stores.total(t, stores.current_name()) == 0 or _weapons_down() or not _up("st_sta"):
		_ripple_end()
		return
	# Real: one pulse = a symmetric pair at the same instant (PAIRS) or one store (SGL), docs/weapons.md §9.10.
	var pulse: PackedInt32Array = stores.real_pulse(release_pairs) if _real_release() else [stores.fire_station()]
	var i: int = pulse[0] if not pulse.is_empty() else -1
	if i < 0 or stores.displayed(i) <= 0:
		releasing = false
		return
	if t == 560 and not _rockets().next_free():
		return  # the station's pool object is still flying: wait for the next tick
	# FUN_00454b70: the aim = the HUD target (off the HUD) or the impact, spread on the ripple line.
	# Ours, Modern IAF's F-16 submodes: MAN at the bombs' own fall, CCRP / DTOS / LADD at their target.
	var sub := ag_submode()
	var p: Vector3 = ag.target if ag.off and sub == "CCIP" else ag.impact
	if ClassDB.class_call_static("IafDelivery", "automatic", sub) and ag.get("delivery", {}).get("target") != null:
		p = ag.delivery.target
	var n := _pulses()
	if ripple_left == n or _ripple_line.size() != n:
		_ripple_line = ClassDB.class_call_static(
			"IafBomb", "ripple_line", p, n, float(ripple_int), own().yaw, host.mission_ground
		)
	var aim: Vector3 = _ripple_line[clampi(n - ripple_left, 0, n - 1)]
	var gps: bool = stores.station(i).w.has("gps")
	if t == 650 and not gps:
		aim = _laser_aim(p, aim)
	# FUN_0045ee10 and the delayed release (the first bomb waits for time-to-go ≤ 0.9 s; a GPS bomb goes at once).
	if not release_allowed(t) or _bay_wait(i):
		return
	var waits: bool = ClassDB.class_call_static(
		"IafRelease", "first_bomb_waits", ag.off, ripple_left == n, float(ag.ttg)
	)
	if not gps and sub == "CCIP" and waits:
		return
	ripple_left -= 1
	if ripple_left <= 0:
		_ripple_end()
	# A pair leaves together: both counts drop before the one push, so the flight model sees no lopsided moment.
	# Each GPS bomb of a pair gets its own coordinates (PRE: its own target, else its station's).
	for k in pulse:
		if t != 560 and _hangs(k):
			continue
		_drop_store(k, gps_aim(aim, k)[0] if gps else aim)
		if delivery_on() and not f15e_delivery:
			_arm_fuze(t)
		_log_fire(stores.station(k).w)
		_vtrs_release(stores.station(k).w, null)
		stores.fired(k)
		_released[k] = int(_released.get(k, 0)) + 1
		if t == 650 and not gps:
			_laser_bomb = last_launched  # its impact times the automatic laser (modern F-16s, _update_pod)
	_push_stores()
	_update_store_nodes()


## FUN_00454b70 case 0x28a: with the laser on (ctl+0x960, `FUN_00450430`) the designation (`FUN_00450410` →
## `FUN_0045db70`: the EO centre point, or the unit the camera started on, its position now) replaces the ripple aim
## when it lies within 60° of the line to the bomb's point P (cos 60°, 0x82f4e0 from 0x600ee8) and at most 2 m
## above the terrain (0x600f08); else the ripple aim (`FUN_00457c20`). Recomputed per store.
func _laser_aim(p: Vector3, ripple: Vector3) -> Vector3:
	# Ours, the modern F-16s' pod procedure (modern-iaf/docs/weapons.md §7.2): the bomb takes the spot when the laser
	# fires or the automatic laser is set (LASER ARM, the pod working, not masked) and the DED's TGP CODE is the bomb's.
	if modern_f16:
		var set_up: bool = ClassDB.class_call_static("IafEo", "lasing", pod_state(), laser_arm, tgp_masked, true, -1.0)
		if not ClassDB.class_call_static("IafEo", "bomb_sees_spot", eo.laser, set_up, laser_code()):
			return ripple
	elif not eo.laser:
		return ripple
	var d: Vector3 = eo_centre
	if eo_on_unit and eo.target != "" and eo.unit_pos.is_valid():
		var u = eo.unit_pos.call(eo.target)
		if u != null:
			d = u
	return ClassDB.class_call_static("IafRelease", "laser_aim", own().pos, p, ripple, d, _spot_ground(d))


## The height a designation at `d` is held to (the original: at most 2 m above the terrain). Ours, Modern IAF: a spot
## on anything the pod's line meets (a parked jet's back, a roof) counts.
func _spot_ground(d: Vector3) -> float:
	if Settings.modern_mfds() and eo_on_ground:
		return d.z
	var g = host.mission_ground(d)
	return float(g) if g != null else 0.1


## The DED's TGP CODE (the UFC's laser_code; 1688, the default, without one).
func laser_code() -> int:
	var u = host.cockpit.get("ufc") if host.cockpit != null else null
	return int(u.state().get("laser_code", 1688)) if u != null else 1688


## A GPS bomb's aim (ours, docs/weapons.md §13.2): [point, designated], the coordinates handed to the bomb of
## `station` (-1: the next to fire). PRE: its pre-planned target (`_pre_point`). VIS: the targeting pod's point with
## the laser on, else the radar's designated point (the TD box). Without one: `ripple` (the bombs' CCIP aim).
func gps_aim(ripple: Vector3, station := -1) -> Array:
	var i: int = station if station >= 0 else gps_station()
	var vis := gps_vis(i)
	var pre = null if vis else _pre_point(i)
	var pod = null
	var g := 0.0
	if eo.laser:
		pod = eo_centre
		if eo_on_unit and eo.target != "" and eo.unit_pos.is_valid():
			var u = eo.unit_pos.call(eo.target)
			if u != null:
				pod = u
		g = _spot_ground(pod)
	# The radar's target point: the designated point (the TD box); ours, the real FCR's ground track too (radar.rs
	# target_point).
	var td = radar.spi
	return ClassDB.class_call_static("IafRelease", "gps_aim", vis, pre, ripple, pod, g, td)


## Ours (docs/weapons.md §13.2): the GPS bombs' mode per weapon name, true VIS (none: PRE, the default), and the PRE
## step key's index (0: each bomb's own target; back to 0 when a release ends).
var gps_modes := {}
var pre_index := 0

## Ours, Modern IAF's F-16 release submodes and fuzing (modern-iaf/docs/weapons.md §9, iaf_avionics::delivery): per
## weapon and SMS profile ("name/profile") {sub, fuze, ad (s)}; a profile never set starts as the other one's copy.
var _delivery_set := {}
## DTOS: the designated ground point (null: the TD box rides the flight path marker).
var dtos_point = null
## WPN REL held in CCRP / DTOS / LADD: the release waits for the solution (update).
var _await_solution := false
## The bombs that hit before their fuze armed (no burst), for the tests and the log.
var duds := 0
const DELIVERY_TYPES := [500, 510, 650]

## Ours, the F-15I's delivery modes (its definition's `delivery` "f15e", docs/f15i.md §4.5): one mode for the jet
## (cockpit.ag_dlvry, set by the auto acquisition switch aft and the UFC's A/G DLVRY submenu), no fuze settings.
var f15e_delivery := false


## The release submodes apply: a bomb, not a GPS one, selected on a modern F-16 or the F-15I (the 1998 jets: CCIP).
func delivery_on() -> bool:
	var w: Dictionary = stores.station(stores.cur).get("w", {})
	return (modern_f16 or f15e_delivery) and int(w.get("type", 0)) in DELIVERY_TYPES and not w.has("gps")


## The selected weapon's release settings {sub, fuze, ad}: its active SMS profile's.
func delivery_set() -> Dictionary:
	if f15e_delivery:
		var ad: float = ClassDB.class_call_static("IafDelivery", "arm_delay")
		return {"sub": String(host.cockpit.ag_dlvry), "fuze": "NSTL", "ad": ad}
	var name: String = stores.current_name()
	var p: int = _ripple.profile(name)
	var key := "%s/%d" % [name, p]
	if not _delivery_set.has(key):
		var other = _delivery_set.get("%s/%d" % [name, 1 - p])
		var start := {"sub": "CCIP", "fuze": "NSTL", "ad": ClassDB.class_call_static("IafDelivery", "arm_delay")}
		_delivery_set[key] = other.duplicate() if other != null else start
	return _delivery_set[key]


## The A-G submode in use: the selected bomb's on a modern F-16, else CCIP.
func ag_submode() -> String:
	return String(delivery_set().sub) if delivery_on() else "CCIP"


## The SMS menu's pick or the missile step key: DTOS starts undesignated with the HUD the SOI (MLU p. 173).
func set_ag_submode(sub: String) -> void:
	if not delivery_on():
		return
	if f15e_delivery:
		host.cockpit.ag_dlvry = sub
	else:
		delivery_set().sub = sub
	dtos_point = null
	_await_solution = false
	if sub == "DTOS" and host.cockpit != null and host.cockpit.get("soi") != null:
		host.cockpit.soi = -1
	_update_ag()


## Our keys (modern-iaf/data/keys.json command 290): p1 0 the missile step's next submode, 1 the next fuze option, 2 the
## next arming delay. Returns the subtitle ("CCRP", "NOSE", "AD 6.00SEC"); "" without a bomb on a modern F-16.
func delivery_key(p1: int) -> String:
	if not delivery_on():
		return ""
	var d := delivery_set()
	if f15e_delivery:  # the auto acquisition switch aft: the mode alone
		if p1 != 0:
			return ""
		var next: String = ClassDB.class_call_static("IafDelivery", "step_f15e", String(d.sub))
		set_ag_submode(next)
		return ClassDB.class_call_static("IafDelivery", "f15e_name", next)
	match p1:
		0:
			set_ag_submode(String(ClassDB.class_call_static("IafDelivery", "step", String(d.sub))))
			return String(d.sub)
		1:
			d.fuze = String(ClassDB.class_call_static("IafDelivery", "next_fuze", String(d.fuze)))
			return String(d.fuze)
		2:
			d.ad = float(ClassDB.class_call_static("IafDelivery", "next_arm_delay", float(d.ad)))
			return "AD %.2fSEC" % float(d.ad)
	return ""


## The F-15I's mode picked on the UFC: a release held in the old mode ends.
func release_mode_changed() -> void:
	dtos_point = null
	_await_solution = false


## DTOS: designate the ground point under the TD box, on the flight path marker (MLU p. 173): WPN REL or TMS up.
func dtos_designate() -> void:
	var o := own()
	var g = _ray_ground(to_scene(o.pos), Terrain.dir_to_scene(o.vel))
	if g != null:
		dtos_point = g


## TMS in DTOS (A-G, the HUD the SOI): up designates, down rejects (the TD box back on the marker, MLU p. 173). False
## when not in DTOS: the TMS goes on to the radar.
func dtos_tms(dir: int) -> bool:
	if ag_submode() != "DTOS" or not hud_mode in [5, 6] or not dir in [0, 1]:
		return false
	if dir == 0:
		dtos_designate()
	else:
		dtos_point = null
	return true


## The release computer this frame (IafDelivery.solve) with the settings for the SMS and the HUD. The target: CCRP and
## LADD the targeting pod's tracked point, else the SPI (the radar's designated point, else the steerpoint); DTOS its
## designated point.
func _delivery_state(o: Dictionary, w: Dictionary) -> Dictionary:
	var d := delivery_set()
	var sub := String(d.sub)
	var target = null
	if sub == "DTOS":
		target = dtos_point
	elif sub in ["CCRP", "LADD"]:
		var pod: bool = flir_pod and eo.mode == EoSensor.FLIR and pod_state() == 3 and not tgp_slaved
		target = eo_centre if pod else spi()
	var g = host.mission_ground(o.pos)
	var shot := {
		"submode": sub,
		"p": o.pos,
		"v": o.vel,
		"beta": Bombs.real_beta(w, true),
		"wind": Bombs.wind,
		"target": target,
		"ground": float(g) if g != null else 0.0,
		"arm_delay": float(d.ad)
	}
	var s: Dictionary = ClassDB.class_call_static("IafDelivery", "solve", shot)
	s.merge({"submode": sub, "fuze": d.fuze, "ad": d.ad, "target": target, "designated": target != null}, true)
	return s


## The store just released (type `type`) arms its arming delay later; one that hits sooner is a dud (_fuze_armed).
func _arm_fuze(type: int) -> void:
	var arm := {"t": now, "ad": float(delivery_set().ad)}
	if type == 650 and last_launched != null:
		last_launched.set_meta("arm", arm)
	elif type != 650 and not bombs.is_empty():
		bombs[-1].arm = arm


## A store's fuze has armed by `at` (IafDelivery.armed); one without an arming record (the 1998 jets) always.
func _fuze_armed(arm: Dictionary, at: float) -> bool:
	return arm.is_empty() or ClassDB.class_call_static("IafDelivery", "armed", float(arm.t), at, float(arm.ad))


## Ours, the F-35I's WPN-S: each bomb of the selected GPS store, in the release order: {station, bomb, target (its
## PRE point or null), gone (released)}; [] with no GPS bomb selected (pre_targets, next_bomb).
func gps_bomb_rows() -> Array:
	var name: String = stores.current_name()
	if stores.cur < 0 or stores.cur >= 9 or not stores.station(stores.cur).get("w", {}).has("gps"):
		return []
	var targets := pre_targets()
	var out := []
	for i in targets:
		if String(stores.station(i).get("w", {}).get("name", "")) != name:
			continue
		var gone := next_bomb(i) if int(stores.station(i).get("count", 0)) > 0 else int(stores.station(i).initial)
		for k in targets[i].size():
			var t = targets[i][k]
			out.append({"station": i, "bomb": k, "target": t, "gone": k < gone, "label": pre_label(t)})
	return out


## Ours (A61, docs/weapons.md §13.2): the PRE target's line of the stores pages for the bomb that leaves next:
## {station (0-based), bomb, pp (the step key's pick, 1-based) of pp_n, label (pre_label; "" none), next: the next
## other bomb to leave {station, bomb, label}, {} none}; {} with no GPS bomb in PRE selected.
func gps_pre_info(rows: Variant = null) -> Dictionary:
	var i := gps_station()
	if i < 0 or not stores.station(i).get("w", {}).has("gps") or gps_vis(i):
		return {}
	var l := _pre_list(i)
	var n: int = l[1].size() + (1 if l[0] == null else 0)
	var k := next_bomb(i)
	var next := {}
	for r in rows if rows is Array else gps_bomb_rows():
		# A hung bomb stays: its rack's last.
		var hangs: bool = r.station == stores.hung and r.bomb == int(stores.station(r.station).initial) - 1
		if not r.gone and not hangs and not (r.station == i and r.bomb == k):
			next = {"station": r.station, "bomb": r.bomb, "label": r.label}
			break
	return {
		"station": i,
		"bomb": k,
		"pp": (pre_index % maxi(n, 1)) + 1,
		"pp_n": n,
		"label": pre_label(_pre_point(i)),
		"next": next
	}


## A PRE point's name on the stores pages: its pick's on the briefing (Settings.gps_targets' label: "TGT 2", "STPT 1",
## "PT"), else the steerpoint it is on ("STPT n"), else "PT"; "" for none.
func pre_label(p: Variant) -> String:
	if not p is Vector3:
		return ""
	var xy := Vector2(p.x, p.y)
	var n = host.get("player_flight_number")
	for t in Settings.gps_targets.get(int(n) if n != null else 0, {}).values():
		if Vector2(t[0], t[1]).distance_to(xy) < 1.0 and t.size() > 2:
			return String(t[2])
	var route := _route()
	for w in route.size():
		if Vector2(route[w].world.x, route[w].world.y).distance_to(xy) < 1.0:
			return "STPT %d" % (w + 1)
	return "PT"


## The station whose bomb goes next (the selected store's), -1 none.
func gps_station() -> int:
	var i: int = stores.next_station()
	return i if i >= 0 else stores.cur


func gps_vis(station: int) -> bool:
	var w: Dictionary = stores.station(station).get("w", {}) if station >= 0 else {}
	return bool(gps_modes.get(String(w.get("name", "")), false))


## The pre-planned targets on the ground: {station: [each bomb's world point or null, in the release order]} for every
## station with a GPS bomb (IafGpsBomb.rack_targets). A bomb takes the one set for it on the briefing TSD
## (Settings.gps_targets, {flight: {Vector2i(station, bomb): [x, y, label]}}), else its station's ({station: [x, y,
## label]}), else the route's target waypoint (IafGpsBomb.default_target).
func pre_targets() -> Dictionary:
	var n = host.get("player_flight_number")
	var chosen: Dictionary = Settings.gps_targets.get(int(n) if n != null else 0, {})
	var route: Array = _route()
	var actions := PackedInt64Array()
	for wp in route:
		actions.append(int(wp.get("action", 0)))
	var d: int = ClassDB.class_call_static("IafGpsBomb", "default_target", actions)
	# Ours: on a site the mission sends the flight against, a bomb without a pick takes its own part (range.gd
	# aim_points), in turn over the stations.
	var range_node: Node = host.get_tree().get_first_node_in_group("aim_points") if host.is_inside_tree() else null
	var aims: Array = range_node.aim_points() if range_node != null else []
	var n_aim := 0
	var out := {}
	for i in Stores.PYLONS:
		var st: Dictionary = stores.station(i)
		if not st.get("w", {}).has("gps"):
			continue
		var xy = chosen.get(i)
		var sta = _on_ground(Vector2(xy[0], xy[1])) if xy != null else (_on_ground(route[d].world) if d >= 0 else null)
		var own := []
		for k in int(st.initial):
			var b = chosen.get(Vector2i(i, k))
			var aim = aims[n_aim % aims.size()] if xy == null and not aims.is_empty() else null
			own.append(_on_ground(Vector2(b[0], b[1])) if b != null else aim)
			n_aim += 1
		out[i] = ClassDB.class_call_static("IafGpsBomb", "rack_targets", sta, own, int(st.initial))
	return out


## The bomb of `station` that leaves next, 0 the first: the stores' order (`_drop_store`: the last slot first).
## Stores released per station (next_bomb with unlimited stores).
var _released := {}


func next_bomb(station: int) -> int:
	var st: Dictionary = stores.station(station)
	var initial := maxi(1, int(st.get("initial", 1)))
	if stores.unlimited:  # the count never drops: the rack's bombs in turn, by the ones released
		return int(_released.get(station, 0)) % initial
	return clampi(initial - int(st.get("count", 1)), 0, initial - 1)


func _route() -> Array:
	var r = host.get("route")
	return r if r != null else []


func _on_ground(xy: Vector2) -> Vector3:
	var g = host.mission_ground(Vector3(xy.x, xy.y, 0.0))
	return Vector3(xy.x, xy.y, float(g) if g != null else 0.0)


## The PRE target of `station`'s next bomb: its own, or the step key's pick among the stored targets and the steerpoints
## (IafGpsBomb.pre_targets / pre_pick); null none.
func _pre_point(station: int) -> Variant:
	var l := _pre_list(station)
	return ClassDB.class_call_static("IafGpsBomb", "pre_pick", l[0], l[1], pre_index)


## [own target or null, the list the step key cycles through].
func _pre_list(station: int) -> Array:
	var targets := pre_targets()
	var steer := PackedVector3Array()
	for wp in _route():
		steer.append(_on_ground(wp.world))
	var bombs: Array = targets.get(station, [])
	var k := next_bomb(station)
	var own = bombs[k] if k < bombs.size() else null
	var others := PackedVector3Array()
	for l in targets.values():
		for p in l:
			if p != null:
				others.append(p)
	var list = ClassDB.class_call_static("IafGpsBomb", "pre_targets", own, others, steer)
	return [own, list]


## Our key K (docs/controls.md "Own keys"): the selected GPS bomb's mode PRE ↔ VIS. False: no GPS bomb selected.
func gps_mode_key() -> bool:
	var i := gps_station()
	if i < 0 or not stores.station(i).get("w", {}).has("gps"):
		return false
	gps_modes[String(stores.station(i).w.name)] = not gps_vis(i)
	_update_ag()
	return true


## Our key Shift+K: the next PRE target (the stored targets, then the steerpoints). Returns its text for the
## subtitle ("PRE 2/5"), "" without a GPS bomb in PRE.
func gps_step_key() -> String:
	var i := gps_station()
	if i < 0 or not stores.station(i).get("w", {}).has("gps") or gps_vis(i):
		return ""
	var l := _pre_list(i)
	var n: int = l[1].size() + (1 if l[0] == null else 0)
	if n == 0:
		return "PRE: no target"
	pre_index = (pre_index + 1) % n
	_update_ag()
	return "PRE %d/%d" % [pre_index + 1, n]


## The ripple ends (timer killed, FUN_0045d150(0): the symbols blink for 1 s); W+0xac cleared.
func _ripple_end() -> void:
	_ripple_next = INF
	pre_index = 0
	releasing = false
	if Settings.ag_freeze_ends():
		ag.frozen = false  # ours (Modern IAF): the pipper tracks again after the last bomb
	ag.blink_until = now + BLINK_TIME


## One store leaves station i toward `aim` (the release of FUN_004545e0): from its slot (the last
## drawn) or the pylon through the attitude, at the jet's velocity; rockets (560) fly the
## fixed-weapon motion, laser bombs (650) the guided one (§12), everything else the ballistic one. Sounds: the release
## (SFX_AIRCRAFT_FIRED_WEAPON) and the fall loop (SFX_OBJECT_SPECIFIC).
## `safe` (Weapon data Real's jettison): the store falls unguided and does not burst.
func _drop_store(i: int, aim: Vector3, safe := false) -> void:
	var st: Dictionary = stores.station(i)
	var w: Dictionary = st.w
	var type := int(w.type)
	var o := own()
	var slots: Array = st.slots
	var n := int(st.count)
	var at: Vector3 = slots[n - 1] if n >= 1 and n <= slots.size() else st.attach
	var p0 := body_to_world(at)
	var ost: String = OST.get(type, "OST_BOMB")
	_place_sound(host.sounds.play("SFX_AIRCRAFT_FIRED_WEAPON", ost), p0)
	if safe:
		drop_bomb(w, p0, o.vel, aim, _me())
		bombs[-1].safe = true
		return
	release_store(w, p0, o.vel, aim, _me())


## One store of a bomb-type station (500 / 510 / 560 / 650) leaves `p0` at `vel` toward `aim`; `owner` = the releasing
## unit (the player or an AI jet): laser bombs fly the guided motion (§12), rockets the fixed-weapon one, the rest the
## ballistic one.
func release_store(w: Dictionary, p0: Vector3, vel: Vector3, aim: Vector3, owner: Dictionary) -> void:
	var type := int(w.type)
	if is_same(owner, _me()) and type != 560:  # a bomb, not a rocket
		ag_released += 1
	if w.has("gps"):
		_launch_gps(w, p0, vel, aim, owner)
		return
	if type == 650:
		launch_guided(w, p0, vel, aim, owner)  # the laser bomb always flies the guided motion (§12)
		return
	if type == 560:
		# ponytail: the AI jets' rockets share the player's pool (enough rounds in the air for the missions' few).
		var k: int = _rockets().fire(now, p0, p0, vel, aim, "", String(owner.get("key", "")), false)
		var node := _instance(String(w.model_path), w.get("detailed", true))
		if node != null:
			host.add_child(node)
			node.scale = Vector3.ONE * float(w.get("scale", 1.0))
		_rocket_nodes[k] = {"node": node, "w": w, "owner": owner}
		return
	# v1.1 logic with any data: v1.0's weapons.ibx has 1.0 here (v1.1 changed it to 15, docs/v1.1.md), so a v1.0
	# install gets the v1.1 value (drop_bomb).
	drop_bomb(w, p0, vel, aim, owner)


## One ballistic store from `p0` at `vel` toward `aim` (Bombs.launch), its model and fall loop; `owner` = the
## releasing unit (the blast's attacker). Not player-specific: AI jets drop through it too.
func drop_bomb(w: Dictionary, p0: Vector3, vel: Vector3, aim: Vector3, owner: Dictionary) -> void:
	var clamp_acc: float = db.debug_param(BOMB_CLAMP_PARAM, 15.0)
	if is_equal_approx(clamp_acc, 1.0):
		clamp_acc = 15.0
	# Weapon data Real: the player's store falls by its drag, unsteered (docs/real-weapons.md §1.10). The AI's keep the
	# steered fall: they have no release computer to fly to a CCIP point (ours).
	var beta := Bombs.real_beta(w, db.real) if is_same(owner, _me()) else 0.0
	var b := Bombs.launch(now, p0, vel, aim, clamp_acc, beta)
	var node := _instance(String(w.model_path), w.get("detailed", true))
	if node != null:
		host.add_child(node)
	var snd = host.sounds.play("SFX_OBJECT_SPECIFIC", OST.get(int(w.type), "OST_BOMB"))
	bombs.append({"b": b, "w": w, "node": node, "sound": snd, "t0": now, "owner": owner})
	_place_bomb(bombs[-1])


## GPS bombs in flight (ours, gps.rs): {g (IafGpsBomb), w, node, sound, owner, t0 (launch time, the F11 view)}.
var gps_bombs: Array = []
## Ours: the player's air-to-ground stores released so far (release_store; the F-15I WSO's "bombs away", wso.gd).
var ag_released := 0


## One GPS bomb (the Sufa's JDAMs and GBU-39, docs/weapons.md §13.2) leaves `p0` at `vel` for `aim`, fixed now.
func _launch_gps(w: Dictionary, p0: Vector3, vel: Vector3, aim: Vector3, owner: Dictionary) -> void:
	var g = ClassDB.instantiate("IafGpsBomb")
	var kit: Dictionary = w.gps
	if db.real:  # the published CEP as a random miss (docs/real-weapons.md §1.6)
		kit = kit.merged({"u1": 1.0 - randf(), "u2": randf()})
	g.launch(kit.merged({"modern": Settings.modern_mfds()}), now, p0, vel, aim)
	var node := _instance(String(w.model_path), w.get("detailed", true))
	if node != null:
		host.add_child(node)
	var snd = host.sounds.play("SFX_OBJECT_SPECIFIC", OST.get(int(w.type), "OST_BOMB"))
	var bm := {"g": g, "w": w, "node": node, "sound": snd, "owner": owner, "t0": now}
	gps_bombs.append(bm)
	_place_gps(bm)


## The time to impact (s) of the player's last released GPS bomb still in flight, or null (ours, the HUD's `TTI`,
## docs/weapons.md §13.3). The last released: the bomb the pilot just let go, the countdown he expects.
## Ours: the helmet's cues of a high off-boresight IR missile selected in mode 1 (AIM-9X, Python 5; docs/weapons.md
## §13.1, docs/real-hud.md "DASH helmet"): {cone (°), tracking (the seeker has a target), loal (a player's missile
## launched without a lock still searches), pos (the seeker's target, world; null without one)}; {} otherwise.
func hobs_cue() -> Dictionary:
	var fs: int = stores.next_station()
	# The station that fires next, else the selected one (its last round gone).
	var w: Dictionary = stores.station(fs if fs >= 0 else stores.cur).get("w", {})
	if hud_mode != 1 or not w.get("loal", false):
		return {}
	var me := _me()
	var searching := missiles.any(
		func(m): return is_same(m.get_meta("owner", {}), me) and m.weapon.get("loal", false) and not m.has_target
	)
	var tgt: Dictionary = seeker.current(_units()) if seeker.target_key != "" else {}
	# Kept by the search, but outside the seeker's view: the seeker does not look at it. The modern head (weapons.md
	# §8.1) holds only a target it looks at.
	if not tgt.is_empty() and seeker.head.is_empty() and not seeker.in_view(own(), tgt):
		tgt = {}
	return {"cone": float(w.get("cone_deg", 90.0)), "pos": tgt.get("pos"), "loal": searching}


func gps_tti() -> Variant:
	var me := _me()
	for k in range(gps_bombs.size() - 1, -1, -1):
		if is_same(gps_bombs[k].owner, me):
			return gps_bombs[k].g.time_to_impact()
	return null


func _place_gps(bm: Dictionary) -> void:
	var p: Vector3 = bm.g.position()
	if bm.node != null:
		bm.node.position = to_scene(p)
		_orient(bm.node, bm.g.velocity())
		bm.node.scale = Vector3.ONE * float(bm.w.get("scale", 1.0))
	_place_sound(bm.sound, p)


func _rockets() -> RefCounted:
	if rockets == null:
		rockets = GunRounds.new()
		var m: Dictionary = {"_spiralAccel": 0.0}
		m.merge(db.motion_for(560, 0), true)
		rockets.configure(m, 560)
		rockets.units = _units
		rockets.ground = host.mission_ground
		rockets.detonate = _rocket_detonate
	return rockets


## The mode-5 HUD object update (FUN_0045d1d0). Not frozen: the impact I (FUN_0045e7f0) and, when its
## pipper is off the HUD (cockpit views), the target T = the ground under the pipper clipped to the
## HUD edge, time-to-go = horizontal |I − T| / ground speed. Frozen (Space): off the HUD I and the
## time-to-go follow the jet and the pipper shows the frozen T; on the HUD the frozen I.
func _update_ag() -> void:
	var o := own()
	var st: Dictionary = stores.station(stores.cur)
	var w: Dictionary = st.get("w", {})
	var extra := 0.0
	if int(w.get("type", 0)) == 560:
		extra = float(db.motion_for(560, 0).get("_limitVel", 1000.0))
	var gs := Vector2(o.vel.x, o.vel.y).length()
	# Weapon data Real: CCIP from the store's own fall (rockets keep the original's).
	var beta := Bombs.real_beta(w, db.real) if int(w.get("type", 0)) in [500, 510] and not w.has("gps") else 0.0
	var views = host.get("views")
	var cockpit: bool = views == null or views.cockpit_like()
	if not ag.frozen:
		ag.impact = (
			Bombs
			. predict_impact(o.pos, o.vel, o.fwd, float(w.get("drag", 0.0)), extra, host.mission_ground, cockpit, beta)
			. point
		)
		var c: Dictionary = hud_clip.call(ag.impact) if hud_clip.is_valid() else {}
		ag.off = bool(c.get("off", false))
		ag.pipper = ag.impact
		if ag.off:
			var t = _ray_ground(host.to_local(c.origin), c.dir)  # the camera's ray: global
			if t != null:
				ag.target = t
			ag.ttg = _hdist(ag.impact, ag.target) / maxf(gs, 1.0)
	elif ag.off:
		ag.impact = (
			Bombs
			. predict_impact(o.pos, o.vel, o.fwd, float(w.get("drag", 0.0)), extra, host.mission_ground, cockpit, beta)
			. point
		)
		ag.ttg = _hdist(ag.impact, ag.target) / maxf(gs, 1.0)
		ag.pipper = ag.target
	else:
		ag.ttg = -1.0
		ag.pipper = ag.impact
	# Ours: a GPS bomb's aim and the launch acceptability region (docs/weapons.md §13.3).
	ag.gps = {}
	if w.has("gps"):
		var a: Array = gps_aim(ag.target if ag.off else ag.impact)
		var lar: Dictionary = ClassDB.class_call_static("IafGpsBomb", "lar", w.gps, o.pos, o.vel, a[0])
		ag.gps = {
			"aim": a[0],
			"designated": a[1],
			"pre": not gps_vis(gps_station()),
			"in_range": lar.in_range,
			"dist": lar.range,
			"lar": lar
		}
	# Ours, Modern IAF's F-16 release submodes and fuzing (modern-iaf/docs/weapons.md §9): the release computer.
	ag.delivery = _delivery_state(o, w) if delivery_on() else {}


static func _hdist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.y - b.y).length()


## The terrain point on a scene ray (the renderer's screen-point query FUN_00401fc0), world frame.
func _ray_ground(origin: Vector3, dir: Vector3) -> Variant:
	var o := to_world(origin)
	var d := Terrain.dir_to_world(dir).normalized()
	if d.z >= -1e-4:
		return null
	var step := 50.0
	var prev := o
	for k in 1200:
		var q := o + d * step * float(k + 1)
		if q.z <= Bombs._h(host.mission_ground, q):
			var lo := prev
			var hi := q
			for j in 12:
				var m := (lo + hi) * 0.5
				if m.z <= Bombs._h(host.mission_ground, m):
					hi = m
				else:
					lo = m
			return hi
		prev = q
	return null


func _update_bombs() -> void:
	for bm in gps_bombs.duplicate():
		var gone: bool = bm.g.advance(now, host.mission_ground)
		_place_gps(bm)
		if gone:
			gps_bombs.erase(bm)
			_bomb_detonate(bm, bm.g.position())
	for bm in bombs.duplicate():
		var hit: Dictionary = ClassDB.class_call_static(
			"IafBomb", "check", bm.b, now, host.mission_ground, bomb_burst_fix, 0.0
		)
		_place_bomb(bm)
		if not hit.is_empty():
			bombs.erase(bm)
			var armed := _fuze_armed(bm.get("arm", {}), float(hit.t))
			duds += 0 if armed or bm.get("safe", false) else 1
			if not bm.get("safe", false) and armed:
				_bomb_detonate(bm, hit.pos)
			else:  # an unarmed jettisoned store, or a dud (its fuze not armed yet): no burst
				if bm.node != null:
					bm.node.queue_free()
				if bm.sound != null:
					host.sounds.stop(bm.sound)
	if rockets != null:
		rockets.update(now)
		for k in _rocket_nodes:
			var e: Dictionary = _rocket_nodes[k]
			var r: Dictionary = rockets.pool[k]
			if e.node != null and r.flying:
				e.node.position = to_scene(rockets.position(r, now))
				_orient(e.node, r.u)
				_trail(["rocket", k], e.node, now - float(r.t0) < MissileFx.ROCKET_BURN)


func _place_bomb(bm: Dictionary) -> void:
	var pv: PackedVector3Array = ClassDB.class_call_static("IafBomb", "state", bm.b, now)  # [position, velocity]
	var p: Vector3 = pv[0]
	if bm.node != null:
		bm.node.position = to_scene(p)
		_orient(bm.node, pv[1])
		bm.node.scale = Vector3.ONE * float(bm.w.get("scale", 1.0))
	_place_sound(bm.sound, p)


## The trail of a flying missile / rocket (types 560, 570..635, FUN_004da090): its head is
## MissileFlareDistance (1.0) + half the model length behind the model's centre, along its axis. With Detailed effects
## (trails.gd `gpu`) the trail stops at the motor's burnout (`burning` false): the weapon coasts without smoke.
## `diameter` (m, the physical missile's record): the size of its motor's flame.
func _trail(key, node: Node3D, burning := true, diameter := 0.0) -> void:
	if host.trails == null or node == null or (not burning and host.trails.gpu != null):
		return
	if not node.has_meta("half_length"):
		node.set_meta("half_length", 0.5 * Gltf.model_aabb(node).size.z * node.scale.z)
	var back := node.global_basis.z.normalized()  # looking_at: the nose is −Z
	host.trails.emit(
		key,
		host.to_local(node.global_position) + back * (MISSILE_FLARE_DISTANCE + float(node.get_meta("half_length"))),
		host.trails.MISSILE,
		diameter
	)


## [SFX] MissileFlareDistance (default 1.0, 0x6389fc): how far behind the tail the trail starts.
const MISSILE_FLARE_DISTANCE := 1.0


## A store's attitude from its velocity (world vector).
static func _orient(node: Node3D, v: Vector3) -> void:
	var dv := Terrain.dir_to_scene(v)
	if dv.length() > 1.0:
		var s := node.scale
		node.basis = (
			Basis.looking_at(dv.normalized(), Vector3.UP if absf(dv.normalized().y) < 0.99 else Vector3.RIGHT).scaled(s)
		)


## FUN_004d6130 for a falling store: one area blast (bdb power / radius) over every unit, the
## explosion of the ballistic class (FUN_0059df20, class 0x16 / 0x19): on water a splash; 510 the
## cluster (0x2000, radius 100, 3 s: 48 small fires in 3 rings, every second one smoking); else
## 0x4008 (flash, smoke streamers, column); low bursts are drawn at the ground. Sound
## SFX_WEAPON_EXPLODED of the store's OST.
func _bomb_detonate(bm: Dictionary, p: Vector3) -> void:
	var w: Dictionary = bm.w
	var me: Dictionary = bm.get("owner", _me())
	var hit := []
	if host.runtime != null and not me.is_empty() and float(w.power) > 0.0:
		hit = host.runtime.area_damage(
			p, float(w.power), float(w.radius), me, "bomb", null, float(w.get("penetration_m", 0.0))
		)
		# The combat logbook's hits: the player's own release (a guided bomb's blast keeps the player as its source).
		if bm.get("mine", me.get("player", false)) and not bm.get("jettisoned", false):
			_log_hit(w, hit)
	var type := int(w.type)
	_explosion_effect(p, type, float(w.power))
	_burst_sound(OST.get(type, "OST_BOMB"), w, p)
	if not hit.is_empty():
		_hit_sound(p)
	if bm.node != null:
		bm.node.queue_free()
	if bm.sound != null:
		host.sounds.stop(bm.sound)


## The weapon explosion of FUN_0059df20 by type; `p` world. Modern IAF (not original_art()): a bomb's hit on land
## is its own (damage_effects.gd bomb_hit; an air burst keeps the flash and streamers), its explosive `power` / 50 kg
## (the records' damage scale).
func _explosion_effect(p: Vector3, type: int, power := 0.0) -> void:
	var sp := to_scene(p)
	var g = host.scene_ground(sp)
	var gy: float = g if g != null else sp.y
	var low := sp.y < gy + 10.5
	if low and sp.y < gy:
		sp.y = gy
	var water: bool = (host.terrain.surface_at(sp) & host.terrain.SURFACE_WATER) != 0
	if water and low:
		# FUN_0059df20: 0x60000 splash + ring, scale 1 for class 0x17 (the rockets), 3 for the bombs and missiles.
		host.effects.explosion(sp, DamageEffects.F_SPLASH | DamageEffects.F_RING, 1.0 if type == 560 else 3.0, 95.0, gy)
		return
	match type:
		510:
			host.effects.explosion(sp, DamageEffects.F_CLUSTER, 4.0, 3.0, gy, 100.0)
		560:
			var f := DamageEffects.F_FIREBALL | (DamageEffects.F_KICK | DamageEffects.F_SMOKE_TRAILS if low else 0)
			host.effects.explosion(sp, f, 4.0, 95.0, gy)
		_:
			if low and not Settings.original_art() and power > 0.0:
				host.effects.bomb_hit(sp, power / 50.0, gy)
				if host.get("wrecks") != null:
					host.wrecks.crater(sp, power / 50.0)
				return
			host.effects.explosion(sp, DamageEffects.F_FLASH | DamageEffects.F_SMOKE_TRAILS, 4.0, 95.0, gy)


## A rocket's end (FUN_004d6130): hit sphere 0, so at the terrain or at its aim; the blast over every
## unit around, the fixed-weapon explosion (0x10, low 0x98), SFX_WEAPON_EXPLODED / OST_ROCKET.
func _rocket_detonate(r: Dictionary, pos: Vector3, _cands, _hit: Dictionary) -> void:
	var k := -1
	for j in rockets.pool.size():
		if is_same(rockets.pool[j], r):
			k = j
	var e: Dictionary = _rocket_nodes.get(k, {})
	_rocket_nodes.erase(k)
	var w: Dictionary = e.get("w", {"power": 0.0, "radius": 0.0, "type": 560})
	var me: Dictionary = e.get("owner", _me())  # the releasing unit (the player or an AI jet)
	if host.runtime != null and not me.is_empty() and float(w.power) > 0.0:
		var hit: Array = host.runtime.area_damage(pos, float(w.power), float(w.radius), me, "rocket")
		if me.get("player", false):
			_log_hit(w, hit)
	rocket_effect(pos)
	if e.get("node") != null:
		e.node.queue_free()


## A rocket's burst at world point `pos` (also the ground units' rockets).
func rocket_effect(pos: Vector3) -> void:
	_explosion_effect(pos, 560)
	_place_sound(host.sounds.play("SFX_WEAPON_EXPLODED", "OST_ROCKET"), pos)


# --- radar (docs/radar.md) ---------------------------------------------------------------------------

## Ours, the F-15I's APG-70 channels (docs/f15i.md §4.3): each jet of the player's flight on its slot's channel as
## briefed (Kidon 1-1 A1); the player's set once, then the PB20 legend's; the other jets' radars handed to the radar.
var _chan_set := false


func _feed_channels() -> void:
	var ai = host.get("ai")
	var members: Array = ai.flight_members() if ai != null else []
	var me: Dictionary = host.runtime.player_entity() if host.runtime != null else {}
	var list := []
	for m in members:
		if is_same(m[1], me):
			if not _chan_set:
				radar.set_channel(int(m[0]) - 1)
				_chan_set = true
		else:
			var u := _unit(_units(), String(m[1].get("key", "")))
			if not u.is_empty():
				list.append([u.pos, int(m[0]) - 1])
	if not _chan_set:  # flying alone: A1
		radar.set_channel(0)
		_chan_set = true
	radar.set_interferers(list)


## The A/G PVU page (F-15I): it reads the INS's velocity error, and closes when no display shows the A/G radar.
func _feed_pvu() -> void:
	var cp = host.cockpit
	if cp.ufc != null:
		radar.pvu_ins(cp.ufc.f15_ins_vel_err())
	var pvu: Dictionary = radar.real.apg70.get("pvu", {})
	if bool(pvu.get("on", false)) and cp.mpd != null:
		if not range(3).any(func(u: int) -> bool: return cp.mpd.state(u).format == "AG_RDR"):
			radar.apg70_press("pvu")


## The INS updates the A/G PVU page has accepted (IafRadar apg70.pvu.updates; 0 without one).
func _pvu_updates() -> int:
	return int(radar.real.get("apg70", {}).get("pvu", {}).get("updates", 0))


## Radar key events (FUN_0044a240): 0x21 / 0x22 range, 0x24 Q modes, 0x2b R A-A / A-G, 0x2c S standby,
## 0x2d / 0x2e boresight down / up, 0x26 / 0x27 next / previous target, 0x31 deselect, 0x2a lock (key),
## 0x32 select (key, FUN_004add20: a TWS press). Ours, the real F-16 FCR (docs/radar.md §9): RADAR_TMS (arg the
## direction), RADAR_SUBMODE (OSB 2), RADAR_AZIMUTH / RADAR_BARS (OSBs 18 / 17), RADAR_ELEVATION (arg −1..1),
## RADAR_OVRD (OSB 4), RADAR_CURSOR (arg the scope place, a mouse move), RADAR_CNTL (arg the CNTL page's OSB); 0x30
## is also the real FCR's EXP.
func radar_event(ev: int, arg = null) -> void:
	match ev:
		RADAR_TMS:
			var accepted := _pvu_updates()
			radar.tms(int(arg), now)
			# The F-15I's PVU accept goes into the INS (ins.rs `InsNav::pvu`).
			if _pvu_updates() > accepted and host.cockpit.ufc != null:
				host.cockpit.ufc.f15_pvu()
		RADAR_SUBMODE:
			radar.cycle_submode(now)
		RADAR_AZIMUTH, RADAR_BARS:
			radar.step_scan(ev == RADAR_BARS)
		RADAR_ELEVATION:
			radar.set_elevation_rate(float(arg))
		RADAR_OVRD:
			radar.toggle_ovrd()
		RADAR_CURSOR:
			radar.set_cursor(arg.x, arg.y)
		RADAR_CNTL:
			radar.cntl_press(int(arg))
		RADAR_AG_OSB:
			radar.ag_press(int(arg), now)
		RADAR_GROUND:
			radar.set_ground_cursor(arg)
		RADAR_APG70:
			radar.apg70_press(String(arg))
		0x21:
			radar.step_range(1, now)
		0x22:
			radar.step_range(-1, now)
		0x24:
			radar.cycle_mode(now)
		0x2b:
			radar.toggle_aa_ag(now)
		0x2c:
			radar.standby()
		0x2d:
			radar.boresight(true)
		0x2e:
			radar.boresight(false)
		0x26, 0x27:
			radar.next_target(ev == 0x26, now)
			# FUN_0044a240 @44a923: with the TV camera running, a Maverick selected and the radar on a target, the
			# camera restarts on the new target (FUN_00450280).
			if (
				eo.mode == EoSensor.TV
				and stores.current_type() == 635
				and not radar.damaged
				and not radar.locked().is_empty()
			):
				_eo_start(EoSensor.TV)
		0x31:
			radar.deselect(now)
		0x2a:
			radar.lock_key(String(arg))
		0x32:
			radar.select_key(String(arg))
		0x2f:
			var g = host.mission_ground(Vector3(arg.x, arg.y, 0.0))
			radar.designate(arg.x, arg.y, float(g) if g != null else 0.0, now)
		0x30:
			radar.toggle_exp()


## The radar's on-lock / on-unlock (FUN_004b0510 / FUN_004b04d0, combat.gd `on_lock`; docs/rwr.md §2).
func _radar_lock(key: String, on: bool) -> void:
	var ent: Dictionary = host.runtime.entities.get(key, {}) if host.runtime != null else {}
	if not ent.is_empty() and host.get("ai") != null and host.ai.combat != null:
		host.ai.combat.on_lock(host.runtime.player_entity(), ent, on)


## The jammer is on (ctl+0x1b8, the ECM light 6).
func ecm_on() -> bool:
	return host.cockpit != null and bool(host.cockpit.indicators[6])


## Ours, Modern IAF (Settings.modern_ew; docs/ai.md §15.6): the jammer's burn-through share on the enemy's radars while
## it is on, from the jet's definition (`jammer.burn_through`: the Sufa's SPS-3000); 0 off or without one.
func jam_share() -> float:
	if not Settings.modern_ew() or not ecm_on():
		return 0.0
	var jam: Dictionary = Settings.airframe(jet_type).get("jammer", {})
	if bool(jam.get("pod", false)) and not _ecm_pod():
		return 0.0
	if bool(jam.get("ewws", false)) and not ewws_active():
		return 0.0
	return float(jam.get("burn_through", 0.0))


## The jet has a jammer now: its own or its pod's.
func jammer_aboard() -> bool:
	return ecm_fitted and (not bool(Settings.airframe(jet_type).get("jammer", {}).get("pod", false)) or _ecm_pod())


## A jammer pod hangs on the jet now: the F-15C Baz's jammer is its pod (`jammer.pod` in its definition).
func _ecm_pod() -> bool:
	return Stores.PYLONS.any(func(i: int) -> bool: return "ECM" in stores.name_of(i) and stores.displayed(i) > 0)


## Ours, the F-15I: the jammer is the EWWS's (`jammer.ewws` in its definition) and works only while the EWWS is enabled
## and activated (ews.rs `Ewws`; inferred, the TO gives the switches and no effect).
func ewws_active() -> bool:
	return ews != null and bool(ews.ewws_state().on)


## The jammer's lamp goes out when the EWWS (its owner on the F-15I) is no longer active, or its pod is gone.
func ewws_jammer_sync() -> void:
	var jam: Dictionary = Settings.airframe(jet_type).get("jammer", {})
	var gone: bool = bool(jam.get("pod", false)) and not _ecm_pod()
	if ecm_on() and (gone or bool(jam.get("ewws", false)) and not ewws_active()):
		host.cockpit.indicators[6] = false


## The J key would switch the jammer on, and the EWWS (its owner on the F-15I) is not active.
func ewws_blocks_jammer() -> bool:
	return (
		ecm_fitted
		and not ecm_on()
		and bool(Settings.airframe(jet_type).get("jammer", {}).get("ewws", false))
		and not ewws_active()
	)


## Ours, the F-15I's COOLIE switch inboard (TO 1F-15E-1 fig. 1-17 sheet 1): the NCTR and the EWWS on or off (ews.rs
## `Ewws::coolie`), each only while its wall switch is enabled; the note says what happened.
func ewws_nctr_activate() -> String:
	var ap: Dictionary = radar.real.get("apg70", {})
	var waiting: bool = bool(ap.get("nctr_enable", false)) and not bool(ap.get("nctr", false))
	var on: bool = ews != null and ews.coolie(waiting)
	var n: bool = radar.nctr_set(on)
	var e: bool = ews != null and bool(ews.ewws_state().enable)
	ewws_jammer_sync()
	if not n and not e:
		return "NCTR / EWWS not enabled"
	return (
		"%s%s"
		% [
			"NCTR %s" % ("ON" if radar.real.apg70.nctr else "OFF") if n else "",
			(" " if n and e else "") + ("EWWS %s" % ("ON" if ewws_active() else "OFF") if e else "")
		]
	)


## An emitter for the RWR: {pos, klass, type, state} of a mission unit, {} when gone.
func _rwr_unit(key: String) -> Dictionary:
	var rt = host.runtime if host != null else null
	if rt == null or not rt.entities.has(key):
		return {}
	var ent: Dictionary = rt.entities[key]
	return {
		"pos": rt._world_of(ent),
		"klass": int(ent.get("klass", -1)),
		"type": int(ent.get("type_code", 0)),
		"state": int(ent.get("state", 1))
	}


## Real RWR (docs/rwr.md §7): the hostile units, each with its name and its radar's range (the AI sensor's, combat.gd
## sensor_nm); rwr.rs keeps the search radars in range and in sight. Modern IAF's sites (air_defence.gd) only while
## their radar radiates.
func _rwr_search() -> void:
	var cb = host.ai.combat if host.get("ai") != null else null
	if cb == null:
		return
	var sites := []
	for u in _units():
		if u.hostile and u.ent.get("radiating", true):
			var reach: float = cb.sensor_nm(int(u.ent.get("type_code", 0)), float(u.ent.get("radar_km", 0.0))) * cb.NM
			sites.append({"key": u.key, "name": String(u.ent.get("name", "")), "reach": reach})
	rwr.search(sites, host.mission_ground)


## Ours, the F-15I's VTRS (IafMpd vtrs_release; TO 1F-15E-1 p. 1-135): a release starts STBY's recording (an A/A
## missile's time of flight plus 5 s, an A/G release plus 10 s) and AUTO's (an A/A missile's).
func _vtrs_release(w: Dictionary, mis) -> void:
	var c = host.get("cockpit")
	if c != null and c.mpd != null:
		c.mpd.vtrs_release(int(w.get("type", 0)) in AA_TYPES, float(mis.time_left(now)) if mis != null else 0.0)


## Ours, the F-15I's BCN mode (docs/f15i.md §4.3): the tanker's beacon replies, its world position; none outside BCN.
func _beacons() -> Array:
	var tk = host.get("tanker")
	if tk == null or not radar.real.get("apg70", {}).get("bcn", false) or not radar.emit:
		return []
	var u := _unit(_units(), String(tk.ent.get("key", "")))
	return [u.pos] if not u.is_empty() else []


## The cockpit's radar snapshot (FUN_00445f10 → state+0x640.., +0xa00..): mode, range index (1..6),
## scope width, heading shift, antenna carets, the contacts and the lock.
func radar_snapshot() -> Dictionary:
	var lk: Dictionary = radar.locked()
	var o := own()
	var closure := 0.0
	if not lk.is_empty():
		var d: Vector3 = (lk.pos - o.pos).normalized()
		# The record keeps no unit once its unit left the list (destroyed / hidden this frame): no closure then.
		closure = (o.vel - (lk.unit.vel as Vector3)).dot(d) if lk.has("unit") else 0.0
	return {
		"mode": radar.mode,
		"aa": radar.aa,
		"last_aa": radar.last_aa,
		"idx": radar.range_index(),
		"width": radar.scope_width(),
		"shift": radar.heading_shift,
		"antenna": radar.antenna,
		"contacts": radar.contacts,
		"strobes": radar.strobes(),
		# Ours, the F-15I's BCN: the tanker's beacon (world positions).
		"beacons": _beacons(),
		"lock": lk,
		"closure": closure,
		"has_lock": not lk.is_empty(),
		"exp": radar.exp,
		"designated": radar.designated,
		"desig": radar.desig,
		"spi": radar.spi,
		"pic": radar.pic,
		"dlz": s348,
		"emit": radar.emit,
		"real": radar.real,
		# Ours, the F-15I's VTRS AUTO: the locked target's range (m; -1 none).
		"lock_m": o.pos.distance_to(lk.pos) if not lk.is_empty() else -1.0
	}


# --- chaff and flares (events 0x44 / 0x45, docs/weapons.md §10) ------------------------------------

## A decoy ends when it reaches its aim point A, at most 4.0 s after its release (FUN_004d7690: the
## motion's time left (+0x78 - now) capped at 4.0, _DAT_00605120); its pool object is busy until then.
const DECOY_LIFE := 4.0
## A flare's flight (decoy_at, Modern IAF): its drag's slowing (1/s: its speed e^(−kt), a quarter left after 1.2 s) and
## the speed it falls at under gravity FLARE_G, m/s: the pair tuned to release footage (the flares fall back from the
## jet within a second and drop away in arcs), not derived from one drag.
const FLARE_DRAG := 1.2
const FLARE_FALL_VT := 35.0
const FLARE_G := 9.81
## Decoys in the air: {type, r (round record of the decoy motion), end}.
var decoys: Array = []
## Every decoy released, by id (a missile chasing one keeps its key "decoy:<id>"; the record stays after the decoy
## ends: the pool object sits where it ended).
var _decoy_by_id := {}
var _decoy_id := 0
## Their look (decoy_fx.gd).
var decoy_fx: Node3D
## Per type: the fixed-weapon motion (gun_rounds.gd configured with weapons.ibx 540 / 550) and the
## ring pool of `_maxNumInAir` (15) end times.
var _decoy_motion := {}
var _decoy_pool := {}
var _decoy_next := {}


## Insert / Delete (events 0x44 chaff / 0x45 flare, FUN_0044a240): refused with the gear handle down
## (no Safety override) or weapon systems damage (flag 20); then one decoy (FUN_004545e0(0x21c / 0x226,
## 0, 0)). No repeat, no program, no busy timer: only the pool limits the rate.
func dispense(type: int) -> bool:
	if host.gear_down or _flag(20):
		return false
	var i := 10 if type == Stores.CHAFF else 11
	if not stores.stations.has(i) or stores.displayed(i) == 0:
		return false  # no message, no sound
	var st: Dictionary = host.flight.state() if host.flight != null else {}
	if not release_decoy(
		type,
		body_to_world(stores.station(i).attach),
		own(),
		String(_me().get("key", "")),
		int(st.get("afterburner", 0)) > 0,
		float(st.get("g", 1.0))
	):
		return false
	stores.consume(i)
	dispensed_at[i - 10] = now
	return true


## One decoy (FUN_004545e0 → FUN_00454b70, the player's or an AI jet's: one ring pool per jet, `_maxNumInAir` 15) from
## `p0` with the jet's pose `o` {pos, vel, fwd, up, right}; `key` the releasing jet, `ab` its afterburner lit, `g`
## its load factor (the decoy rule). False when the pool object is still alive.
func release_decoy(type: int, p0: Vector3, o: Dictionary, key: String, ab: bool, g_load: float) -> bool:
	var pool_key := "%s:%d" % [key, type]
	if not _decoy_motion.has(type):
		var w: Dictionary = stores.station(10 if type == Stores.CHAFF else 11).get("w", {})
		var m: Dictionary = db.motion_for(type, 0).duplicate()
		m.merge(w.get("motion", {}), true)
		var gr := GunRounds.new()
		gr.configure(m, type)
		gr.ground = host.mission_ground
		_decoy_motion[type] = gr
	if not _decoy_pool.has(pool_key):
		_decoy_pool[pool_key] = []
		for k in maxi(int(db.motion_for(type, 0).get("_maxNumInAir", 15)), 1):
			_decoy_pool[pool_key].append(-INF)
		_decoy_next[pool_key] = 0
	var g: RefCounted = _decoy_motion[type]
	var k: int = _decoy_next[pool_key]
	if now < float(_decoy_pool[pool_key][k]):
		return false  # that pool object is still alive (w+0x48)
	_decoy_next[pool_key] = (k + 1) % _decoy_pool[pool_key].size()
	# Aim point: the _fireEndVec in body axes (0, -200, -10: 200 m aft, 10 m below; composition UNCERTAIN).
	var m2: Dictionary = db.motion_for(type, 0)
	var fe := Vector3(m2.get("_fireEndVecX", 0.0), m2.get("_fireEndVecY", -200.0), m2.get("_fireEndVecZ", -10.0))
	var a: Vector3 = p0 + o.right * fe.x + o.fwd * fe.y + o.up * fe.z
	# The fixed-weapon flight (FUN_005605c0 -> FUN_0047a1e2, as a gun round): |V| + velocityJump along
	# the line to A, decelerating at 50 m/s², then at A; A is cut at the terrain (FUN_004d7690: no candidates). No hit
	# sphere (_spiralAccel 0): no damage.
	var r: Dictionary = g.flight(now, p0, (o.vel as Vector3).length() + g.velocity_jump, a)
	var end: float = minf(r.t_end, now + DECOY_LIFE)
	_decoy_pool[pool_key][k] = end
	_decoy_id += 1
	var dc := {"type": type, "r": r, "end": end, "id": _decoy_id}
	decoys.append(dc)
	_decoy_by_id[_decoy_id] = dc
	var ost := "OST_CHAFF" if type == Stores.CHAFF else "OST_FLARE"
	if type == Stores.CHAFF and not Settings.original_art():
		ost = "CHAFF"
	_place_sound(host.sounds.play("SFX_AIRCRAFT_FIRED_WEAPON", ost), p0)
	_decoy_effect(type, _decoy_id, key, ab, g_load, o)
	return true


## The decoy rule (FUN_00454b70, chaff @455775 / flare @455968): over the missiles launched at the releasing jet (its
## RWR missile list, by launch distance; every aircraft has one), not already chasing a decoy and of the decoy's kind
## (chaff: 600 / 610 / 630; flares: 570 / 580 / 620), roll rand against p (chaff 0.1, above 4 g 0.3; flares 0.33,
## above 4 g 0.5, none with the afterburner lit); a success retargets the missile at the decoy (FUN_004d83c0 →
## FUN_005622e0), the first failure ends the scan (quirk). The bearing gates compare radians with degrees × 57.3: never
## taken. The player's list empties with RWR damage (flag 14).
const DECOY_KINDS := {540: [600, 610, 630], 550: [570, 580, 620]}


## Ours, Modern IAF (Settings.modern_ew; docs/real-weapons.md §2.3): each missile of either kind rolls on its own
## seeker's chance (ecm.rs decoy_chance: the kind, its record's rejection, the beam, the time to go, the afterburner,
## the g), no first-failure stop; `o` the releasing jet's pose.
func _decoy_effect(type: int, dc_id: int, key: String, ab: bool, g_load: float, o: Dictionary) -> void:
	if key == String(_me().get("key", "")) and _flag(14):
		return
	var list := missiles.filter(func(m): return String(m.target_key) == key)
	if Settings.modern_ew():
		for mis in list:
			var t := int(mis.weapon.get("type", 0))
			if mis.ended or not (t in DECOY_KINDS[Stores.FLARE] or t in DECOY_KINDS[Stores.CHAFF]):
				continue
			var ir: bool = t in DECOY_KINDS[Stores.FLARE]
			var tgt := {"pos": o.pos, "vel": o.vel, "ab": ab, "g": g_load}
			if randf() < mis.decoy_chance(type == Stores.FLARE, ir, now, tgt):
				mis.retarget("decoy:%d" % dc_id)
		return
	list.sort_custom(func(a, b): return float(a.get_meta("dist", 0.0)) < float(b.get_meta("dist", 0.0)))
	for mis in list:
		if not int(mis.weapon.get("type", 0)) in DECOY_KINDS[type]:
			continue
		var p := (
			(0.3 if g_load > 4.0 else 0.1) if type == Stores.CHAFF else (0.0 if ab else (0.5 if g_load > 4.0 else 0.33))
		)
		if (type == Stores.FLARE and ab) or randf() > p:
			break
		mis.retarget("decoy:%d" % dc_id)


## ECM Jammer on/off (J, GEV 0x46 in FUN_0044a240, light 6; docs/weapons.md §10): refused with ECM damage (flag 1). Off
## → on (FUN_004582f0, with an ECM fitted): once, each radar missile (600 / 610) flying at the player and not chasing a
## decoy loses its guidance with rand < 0.6 (0x600f68); later launches are not jammed. On → off: the light only.
func ecm_key() -> void:
	if _flag(1):
		return
	var c = host.cockpit
	if c.indicators[6]:
		c.indicators[6] = false
		return
	if not jammer_aboard():
		return
	if ewws_blocks_jammer():
		host._cockpit_note("EWWS not active")
		return
	var me := String(_me().get("key", ""))
	# (Modern IAF, Settings.modern_ew: the jammer acts on the radars' burn-through instead, docs/ai.md §15.6.)
	for mis in missiles if not Settings.modern_ew() else []:
		if (
			String(mis.target_key) == me
			and int(mis.weapon.get("type", 0)) in [600, 610]
			and not mis.ended
			and randf() < 0.6
		):
			mis.guidance_off = true
	c.indicators[6] = true


func _update_decoys() -> void:
	if decoy_fx == null:
		decoy_fx = preload("res://shared/weapons/decoy_fx.gd").new()
		decoy_fx.effects = host.get("effects")
		decoy_fx.trails = host.get("trails")
		host.add_child(decoy_fx)
	decoy_fx.update(now, decoys, func(dc, t): return to_scene(decoy_at(dc, t)))
	decoys = decoys.filter(func(dc): return now < dc.end)


## A decoy's world position now.
func decoy_position(dc: Dictionary) -> Vector3:
	return decoy_at(dc, now)


## A decoy's world position at sim time `t`: its motion's straight line (FUN_005605c0). Ours, Modern IAF (not
## original_art): a flare flies as a light, draggy pellet does, slowing from the jet's speed (its velocity e^(−kt),
## k = FLARE_DRAG) and falling under gravity against its drag (its fall speed tending to FLARE_FALL_VT), never below the
## ground: its smoke arcs down behind the jet.
func decoy_at(dc: Dictionary, t: float) -> Vector3:
	if dc.type != Stores.FLARE or Settings.original_art():
		return _decoy_motion[dc.type].position(dc.r, t)
	var a := maxf(t - float(dc.r.t0), 0.0)
	var p: Vector3 = dc.r.p0 + dc.r.u * float(dc.r.s) * (1.0 - exp(-FLARE_DRAG * a)) / FLARE_DRAG
	p.z -= FLARE_FALL_VT * (a - FLARE_FALL_VT / FLARE_G * (1.0 - exp(-FLARE_G * a / FLARE_FALL_VT)))
	var g = host.mission_ground(p) if host != null else null
	return Vector3(p.x, p.y, maxf(p.z, float(g))) if g != null else p


# --- every frame ------------------------------------------------------------------------------------


## Advances the weapons to sim time `t`.
func update(t: float) -> void:
	var t0 := Time.get_ticks_usec()
	_units_memo = [null, []]
	_update(t)
	_units_memo = null
	cost_us += Time.get_ticks_usec() - t0


func _update(t: float) -> void:
	_units_at = now
	now = t
	if _bay_retry:
		_bay_retry = false
		_release_missile()
	if not _bay_jett.is_empty() and not _bay_wait(_bay_jett[0]):  # the doors held open until they are
		var bays := _bay_jett
		_bay_jett = []
		_jettison_stations(bays)
	if not _late_jett.is_empty() and now >= _late_jett[0]:
		for d in _late_jett[1]:
			_drop_stations([d[0]], d[1] > 0)
		_late_jett = []
	if stores.releases != _releases:
		_releases = stores.releases
		if _internal(stores.last_fired):
			_bay_until = now + (BAY_HOLD_REAL if db.real else BAY_HOLD)
	if db.real and host != null and host.aircraft != null and host.aircraft.bay_fraction() != _bay_pushed:
		_push_stores()
	while firing and _gun_next <= now:
		_gun_shot()  # catch-up shots share the timestamp
		_gun_next += GUN_PERIOD
	gun.update(now)
	if hud_mode in [5, 6]:
		_update_ag()
		# Ours: the computed release goes when the solution comes, WPN REL held (modern-iaf/docs/weapons.md §9).
		if _await_solution and releasing and bool(ag.get("delivery", {}).get("release", false)):
			_await_solution = false
			ripple_left = _pulses()
			_ripple_next = now
	while _ripple_next <= now:
		_ripple_next += ripple_period
		_ripple_tick()
	_update_bombs()
	_update_missiles()
	_flood_illumination()
	_update_guided()
	_update_decoys()
	# Radar damage (15; generator failures 19 / 21 set it too): FUN_004adb20 switches it off for good. Ours, Modern
	# IAF: the F-16's FCR switch off (cockpit.up) holds it off the same way, back at OFF once powered (cockpit.md §5.2).
	# An F-15's avionics left without cooling lose it too (IafFlight.failures `radar_hot`).
	var hot: bool = host.cockpit != null and bool(host.cockpit.state.get("failures", {}).get("radar_hot", false))
	var dead: bool = _flag(15) or hot or not _up("fcr")
	if dead != radar.damaged:
		radar.set_damaged(dead)
	# Ours, the real FCR's AGR: a visual A-G delivery (the CCIP pipper, the A-G gun's) ranges along its aim line.
	var agr = null
	if not radar.real.is_empty() and hud_mode in [5, 6] and ag.pipper != null and ag.get("gps", {}).is_empty():
		agr = ag.target if ag.off else ag.impact  # the pipper's point (delayed: the one under the HUD-edge pipper)
	elif not radar.real.is_empty() and hud_mode == 4:
		var o := own()
		agr = gun.aim_point(o.pos, o.vel, shot_line(o), true)
	radar.set_agr(agr)
	if not radar.real.get("apg70", {}).is_empty():
		_feed_channels()
		_feed_pvu()
	radar.update(now)
	rwr.damaged = _flag(14)
	var refreshed: bool = now >= rwr._next_refresh
	rwr.update(now)
	if refreshed and Settings.rwr_search:
		_rwr_search()
	if harm.active and refreshed:
		_harm_capture()
	_dt = clampf(t - _last_t, 0.0, 0.25)
	_last_t = t
	if modern_f16:
		_modern_update()
	else:
		if ews != null:
			ews.update()  # ours, Modern IAF's other jets: their EW set alone (ews.gd)
		if nav != null:
			nav.update()  # ours, the Ra'am's built-in navigation pod (nav_pod.gd)
	if desig_rate != Vector2.ZERO:
		_slew_designation()
	_eo_update()
	_update_full_screen()
	# FUN_00461680: an A-A radar lock slaves the IR seeker (any lock clears the seeker's own target).
	seeker.radar_key = String(radar.locked().get("key", ""))
	seeker.radar_aa = radar.aa
	if hud_mode == 1:
		# FUN_00462460 (vfunc +0x48, the first call of FUN_00461290): every update reads the generation of the store
		# that fires next (FUN_0053b680), so ']' between IR missiles (Python 4 -> Python 3) changes the cone and R.
		var fs: int = stores.fire_station()
		if fs >= 0:
			seeker.set_weapon(stores.station(fs).get("w", {}))
		var st: Dictionary = stores.station(stores.cur)
		seeker.update(now, own(), _units(), int(st.get("w", {}).get("type", 0)), _station_has_rounds())
		_log_seeker()
	# The AA gun LCOS (mode 3): the lock's range, else (ours, the F-15I's FLOOD) the flood beam's, else 450 m; out of
	# mode 3 its rate filters restart.
	if hud_mode == 3 and host.flight != null:
		var lk: Dictionary = radar.locked()
		var flood := float(radar.real.get("apg70", {}).get("flood_m", -1.0))
		lcos.step(now, host.flight_state(), lk.dist if not lk.is_empty() else (flood if flood >= 0.0 else null))
	else:
		lcos.reset()
	_update_cockpit_dlz()
	_update_visuals()
	_publish()


## The cockpit's DLZ and weapon time (FUN_00456520, every frame while the radar has a lock / TWS selection or
## the HARM sensor a target; otherwise both keep their last values): S+0x348.. = the selected store's DLZ
## [max, min] at the radar's target (without one: the DLZ with no target), S+0x380 = the time left of the last
## launched weapon (not decoys / gun / pods: FUN_0053bec0, its motion's vfunc +0x80 clamped by FUN_004d6ac0:
## below 0 → 0, above 300 → 60).
var s348: Array = []
var s380 := 0.0
## Ours, Modern IAF: the selected MRM's predicted time of flight at the radar's target (s; null none), the F-15E HUD's
## window 19 before the launch (modern-iaf/docs/weapons.md §10).
var mrm_tof = null
var harm_in_range := false
## The SRM circle's statics (0x82f6a8 max, 0x82f6b0 min, 0x82f6f0 dist): the mode-1 shoot cue's DLZ.
var _srm_dlz := [0.0, 0.0, 0.0]
## The last launched weapon (a homing missile; FUN_0053bec0 → station +0x24).
var last_launched: RefCounted


func _update_cockpit_dlz() -> void:
	mrm_tof = null
	if not (radar.has_lock() or (harm.active and harm.selected != "")):
		return
	var o := own()
	var target := {}
	var lk: Dictionary = radar.locked()
	if not lk.is_empty():
		var u := _unit(_units(), String(lk.key))
		target = u if not u.is_empty() else {"pos": lk.pos, "vel": Vector3.ZERO}
	s348 = selected_dlz(o, target)
	if Settings.modern_radar() and hud_mode == 2 and not lk.is_empty() and stores.current_type() in [600, 610]:
		var w: Dictionary = stores.station(stores.cur).get("w", {})
		var t := Missile.tof(_motion(w), {"pos": o.pos, "fwd": o.fwd, "vel": o.vel}, target)
		mrm_tof = t if t >= 0.0 else null
	s380 = 0.0
	if last_launched != null:
		s380 = ClassDB.class_call_static("IafRelease", "shown_time", last_launched.time_left(now))


## state+0x4c (FUN_00429390 ← FUN_0044e770): the locked target's bearing from the own heading (rad, wrapped
## ±π; the caret on the missile circle); null without a lock.
func _lock_bearing(o: Dictionary) -> Variant:
	var lk: Dictionary = radar.locked()
	if lk.is_empty():
		return null
	return ClassDB.class_call_static("IafRelease", "lock_bearing", o.pos, float(o.yaw), lk.pos)


## FUN_0044fe30's return value -> FUN_00445990 -> S+0x1024, the HUD break X: the pull-up dive (FlightSounds.pull_up)
## or the radar lock's target inside the minimum range.
func _break_x_cue(o: Dictionary) -> bool:
	var f = host.flight
	var t = host.get("terrain")
	if f != null and t != null:
		var st: Dictionary = host.flight_state()
		var g = t.height_at(host.rig.position)
		if (
			not st.is_empty()
			and g != null
			and FlightSounds.pull_up(
				(st.position.y - float(g)) * FlightSounds.FT_PER_M,
				host.gear_down,
				float(st.get("pitch", 0.0)),
				hud_mode
			)
		):
			return true
	return _break_x(o)


## The second rule of FUN_0044fe30: a radar lock with its target, HUD mode not 3 / 4 (the guns). Once a second
## (ctl+0x820, period 1 s) the DLZ min of the store about to fire, when it is a 570–610 missile (FUN_00457bf0), is
## kept in ctl+0x818 (weapon vfunc +0x24, out[2]); every frame: the target closer than that -> the X.
func _break_x(o: Dictionary) -> bool:
	var lk: Dictionary = radar.locked()
	if not radar.has_lock() or lk.is_empty() or hud_mode in [3, 4]:
		return false
	var u := _unit(_units(), String(lk.key))
	var target: Dictionary = u if not u.is_empty() else {"pos": lk.pos, "vel": Vector3.ZERO}
	if now >= _break_next:
		_break_next = now + 1.0
		if stores.current_type() in [570, 580, 590, 600, 610]:
			var z := selected_dlz(o, target)
			if z.size() > 1:
				_break_min = float(z[1])
	return (target.pos - o.pos).length() < _break_min


## The cockpit snapshot (FUN_00456520 -> FUN_00445bb0) for the HUD and the stores MFD page.
func _publish() -> void:
	var c: Control = host.cockpit
	if c == null:
		return
	var bomb_rows := gps_bomb_rows()
	var list := []
	for i in Stores.FRAMES.size():
		list.append({"type": stores.type_of(i), "count": stores.displayed(i), "name": stores.name_of(i)})
	var t: int = stores.current_type()
	var mal := _weapons_down() or (_flag(DMG_GUN) and t == Stores.GUN)
	var counts: Array = stores.missile_counts()
	var srm: int = counts[0]
	var mrm: int = counts[1]
	var o := own()
	var cues := msl_cues()
	# The MRM / HARM HUD objects (FUN_00460ee0 / FUN_00460ac0): the circle, the predicted point (with a radar
	# lock), the shoot cue (state+0x1010: inside the circle, rounds left, the radar in A-A, min ≤ dist ≤ max) and
	# the HARM's "In Range" (dist < the DLZ max) and its target point (state+0xe6c, the HUD diamond).
	var circle := 5.0
	var mrm_pt = null
	var shoot := false
	var harm_pt = null
	if hud_mode in [1, 2, 8]:
		var sg := _sight(o)
		var have: bool = stores.total(t, stores.current_name()) > 0
		if hud_mode == 1:
			# FUN_00461290: the circle FUN_00462c10 (the DLZ at the seeker's target with a radar lock) and the cue from
			# its statics (kept without a lock and a target).
			circle = float(sg.r)
			if not sg.dlz.is_empty():
				_srm_dlz = [float(sg.dlz[0]), float(sg.dlz[1]), float(sg.dist)]
			shoot = ClassDB.class_call_static(
				"IafRelease", "srm_shoot_cue", seeker.lock, _station_has_rounds(), _srm_dlz[0], _srm_dlz[1], _srm_dlz[2]
			)
		elif hud_mode == 2:
			circle = float(sg.r)
			if sg.pred != null and radar.has_lock():
				mrm_pt = sg.pred
				var hud_only: bool = host.get("views") != null and host.views.type == Views.HUD_ONLY
				var inside: bool = (
					ClassDB
					. class_call_static("IafMrmSight", "in_circle", IrSeeker.screen_offset(o, sg.pred), sg.r, hud_only)[0]
				)
				# Ours: with the Real HUD, inside the circle it draws (its ASEC), not the original's (real-hud.md).
				var real = host.cockpit.hud.real_mrm_inside() if host.get("cockpit") != null else null
				if real != null:
					inside = real
				shoot = ClassDB.class_call_static(
					"IafRelease", "shoot_cue", inside, have, radar.aa, sg.dlz, float(sg.dist)
				)
		elif not sg.target.is_empty():
			harm_pt = sg.target.pos
			harm_in_range = ClassDB.class_call_static("IafRelease", "harm_in_range", have, sg.dlz, float(sg.dist))
		if sg.target.is_empty():
			harm_in_range = false
	if hud_mode != 8:
		harm_in_range = false
	var pip = null
	if hud_mode == 3:
		pip = lcos.offset() * rad_to_deg(1.0) * 12.0  # px from the gun cross
	elif hud_mode == 4:
		var d: Vector3 = shot_line(o)
		pip = gun.aim_point(o.pos, o.vel, d, true)  # world point, projected by the HUD
	c.radar = radar_snapshot()
	c.eo = {
		"mode": eo.mode,
		"camera": eo.camera,
		"fov": eo.FOV_DEG / eo.zoom,
		"flir": eo.flir_page(eo_ae, (eo_centre - o.pos).length()),
		"tv": eo.tv_page(eo_ae, tv_status()),
		"tv_time": tv_time(),
		"flir_pod": flir_pod,
		"lasing": eo.laser,  # the laser firing: the F-15E HUD's reticle range bar
		# Ours, the modern MFDs: the TGP's track legend (IafF16Mfd.tgp_track) and LASER ARM.
		"track_mode":
		ClassDB.class_call_static(
			"IafF16Mfd", "tgp_track", 0 if eo.track == 1 else (2 if eo.target != "" else 1), tgp_slaved
		),
		"laser_arm": laser_arm,
		"video": tgp_video,  # ours, the modern F-16s' TGP: the picture mode (pod_video.gdshader)
		# Ours, the modern F-16s' pod procedure (weapons.md §7.2): its state (pod_state), the masking cue, the DED's TGP
		# CODE, the released laser bomb's time to impact (-1 none) and the pod's aim point for the HUD's TD box once
		# the pod tracks or was slewed off the SPI (null while slaved: the SPI's own cue shows; or not working).
		"pod": pod_state(),
		"masked": tgp_masked,
		"code": laser_code() if modern_f16 else 0,
		"ttg": laser_ttg(),
		"tgp_at":
		(
			eo_centre
			if (
				(modern_f16 or (host.cockpit != null and host.cockpit.mpd != null and hud_mode >= 4 and eo_on_ground))
				and flir_pod
				and eo.mode == EoSensor.FLIR
				and pod_state() == 3
				and not tgp_slaved
			)
			else null
		)
	}
	c.harm = harm.page(_base(o), stores.total(stores.current_type(), stores.current_name()), harm_in_range)
	c.rwr = rwr.display()
	c.ews = ews.state if ews != null else {}
	c.sam_sites = _sam_sites()
	c.indicators[Rwr.LAMP_AI] = rwr.lamps[Rwr.LAMP_AI]
	c.indicators[Rwr.LAMP_SAM] = rwr.lamps[Rwr.LAMP_SAM]
	c.nav = nav.state() if nav != null else {}
	c.weapons = {
		"override": override,
		"sim": master_sim,
		"hud_mode": hud_mode,
		# Ours: the master arm (Modern IAF's, weapons.md §3) for the SMS; true where the game has none.
		"armed": master_arm,
		"master": master,
		"stations": list,
		"selected": stores.cur,
		"hung": stores.hung,
		"name": stores.current_name(),
		"type": t,
		"total": stores.total(t, stores.current_name()),
		"ready": not mal,
		# Ours (Modern IAF, cockpit.md §5.2): the stores' power (the F-16's ST STA) for the SMS's RDY.
		"stores_power": _up("st_sta"),
		# Ours (Modern IAF's data rule): the selected store's unmet need ("laser": the SMS's NO LASER), "" none.
		"need": unmet_need(),
		"jammer": jammer_aboard(),
		"need_legend": need_legend(unmet_need()),
		"srm": srm,
		"mrm": mrm,
		"gun": stores.displayed(9),
		"chaff": stores.displayed(10),
		"flares": stores.displayed(11),
		"quantity": ripple_qty,
		"interval": ripple_int,
		"release": "" if Settings.bomb_release != "real" else ("PAIR" if release_pairs else "SGL"),
		"sel_jett": sel_jett,
		# The F-15I's stations for the ARMT format's jettison pages (jettison.rs).
		"jett_facts": jett_facts() if host.cockpit != null and host.cockpit.mpd != null else PackedInt32Array(),
		"profile": _ripple.profile(stores.current_name()),
		"seeker": seeker.symbol,
		"lock": seeker.lock,
		"have_missiles": stores.total(t, stores.current_name()) > 0,
		"circle": circle,
		"mrm_point": mrm_pt,
		"shoot": shoot,
		"harm_point": harm_pt,
		"tv_point": eo_centre if hud_mode == 7 and tv_status() != 0 else null,
		"sec": s380,
		"bearing": _lock_bearing(o),
		# S+0x3a4 (FUN_00456520): the radar's lock / TWS selection, the HARM sensor's target, the mode-1 seeker's.
		"target":
		ClassDB.class_call_static(
			"IafRelease",
			"has_target",
			not radar.locked().is_empty(),
			harm.active and harm.selected != "",
			hud_mode,
			seeker.target_key != ""
		),
		"pipper": pip,
		"pipper_world": hud_mode == 4,
		"firing": firing,
		"break_x": _break_x_cue(o),
		# The mode-5 object's cockpit state (FUN_00445db0: +0x620 off, +0x624 point, +0x638 time-to-go
		"ag":
		{
			# capped at 1000, +0x62c frozen, +0x630 blinking; ours also the target +0x18 for the Real HUD).
			"pipper": ag.pipper if hud_mode in [5, 6] else null,
			"off": ag.off,
			"frozen": ag.frozen,
			"target": ag.target,
			"ttg": ClassDB.class_call_static("IafRelease", "ttg_shown", float(ag.ttg)),
			"blink": now < float(ag.blink_until),
			"gps": ag.get("gps", {}) if hud_mode in [5, 6] else {},
			# Ours, Modern IAF's F-16 release submodes (_delivery_state) for the HUD.
			"delivery": ag.get("delivery", {}) if hud_mode in [5, 6] else {}
		},
		# Ours: the selected bomb's release settings {sub, fuze, ad} for the SMS ({} none).
		"delivery_set": delivery_set() if delivery_on() else {},
		"gps_tti": gps_tti(),
		"hobs": hobs_cue(),
		# Ours, Modern IAF's jets (modern-iaf/docs/weapons.md §8): the seeker head {uncaged, scan, tracking} ({} none) and
		# the post-launch cues (msl_cues).
		"srm_head": seeker.head,
		"msl_time": cues.moi,
		# The F-15E HUD's window 19 (modern-iaf/docs/weapons.md §10).
		"mrm_tof": mrm_tof,
		"mrm_tgo": cues.mrm,
		"mrm_lost": cues.lost,
		"msl_targets": cues.targets,
		# Ours, the F-35I's SMS: the bay stations (0-based pylons), the doors' opening and command, DOORS held; the
		# selected GPS bomb's per-bomb targets (gps_bombs).
		"internal": Stores.PYLONS.filter(func(i): return _internal(i)),
		"bay": bay_fraction(),
		"bay_cmd": bay_open(),
		"bay_manual": bay_doors_manual,
		"gps_bombs": bomb_rows,
		# Ours, Modern IAF (A61): the SMS's PRE line; none in the 1998 game, which has no such page.
		"gps_pre": gps_pre_info(bomb_rows) if Settings.modern_mfds() else {},
	}


## Ours, Modern IAF's jets: the SRM seeker head's keys (modern-iaf/docs/weapons.md §8.1): `what` 0 the uncage button (in
## the SRM mode), 1 SPOT / SCAN. The subtitle to show ("" none).
func seeker_key(what: int) -> String:
	if seeker.head.is_empty():
		return ""
	if what == 1:
		seeker.toggle_scan()
		return "Seeker SCAN" if seeker.head.scan else "Seeker SPOT"
	if hud_mode != 1:
		return ""
	seeker.uncage()
	return "Seeker uncaged" if seeker.head.uncaged else "Seeker caged"


## Ours, Modern IAF's jets: the post-launch cues (modern-iaf/docs/weapons.md §8.2) of the player's air-to-air missiles
## flying at a target, from the shared model (Missile.times): `moi` the one with the longest time left (the DCS F-16C
## guide's missile of interest) as {active (the time counts to its seeker going active, the AIM-120 only), s}, null
## none; `targets` {target key: {active (its radar seeker is on), final (8 s or less to impact)}} for the FCR's marks;
## the F-15E HUD's window 19 (§10): `mrm` the longest time to impact of the MRMs (AIM-120, AIM-7) in flight (null none),
## `lost` an MRM in flight can no longer reach its target.
func msl_cues() -> Dictionary:
	var out := {"moi": null, "targets": {}, "mrm": null, "lost": false}
	if not Settings.modern_radar() or missiles.is_empty():
		return out
	var me := _me()
	for mis in missiles:
		var w: Dictionary = mis.weapon
		if not mis.has_target or not int(w.get("type", 0)) in AA_TYPES or not is_same(mis.get_meta("owner", {}), me):
			continue
		var t := target_state(mis.target_key, _unit_map())
		if t.is_empty():
			continue
		var reach: float = (
			ClassDB.class_call_static("IafSeeker", "active_range", int(w.get("generation", 0)))
			if int(w.type) == 600
			else 0.0
		)
		var tm: Dictionary = mis.times(now, t.pos, t.get("vel", Vector3.ZERO), reach)
		var to_active = tm.get("active")
		var to_impact = tm.get("impact")
		out.targets[String(mis.target_key)] = {
			"active": reach > 0.0 and to_active == null, "final": to_impact != null and float(to_impact) <= MSL_FINAL_S
		}
		var s = to_active if to_active != null else to_impact
		if s != null and (out.moi == null or float(s) > float(out.moi.s)):
			out.moi = {"active": to_active != null, "s": float(s)}
		# The F-15E HUD's window 19: the MRMs alone, their time to impact (the prelaunch time of flight's, so the count
		# does not jump at the trigger). A flood launch counts down in real time from its first count (TO 1F-15E-1 "HUD
		# Window 19"); an MRM that can no longer reach its target is lost.
		if not int(w.type) in [600, 610]:
			continue
		if to_impact == null:
			out.lost = true
			continue
		if mis in flood_guided and not mis.has_meta("tgo_end"):
			mis.set_meta("tgo_end", now + float(to_impact))
		var tgo: float = (
			maxf(float(mis.get_meta("tgo_end")) - now, 0.0) if mis.has_meta("tgo_end") else float(to_impact)
		)
		if out.mrm == null or tgo > float(out.mrm):
			out.mrm = tgo
	return out


## The FCR's X over a missile's target for its last seconds (the DCS F-16C guide: 8 s).
const MSL_FINAL_S := 8.0

## `_sam_sites`' candidates (the units of class 8) and the runtime's [unit_serial, count] they were found at.
var _sams: Array = []
var _sam_of := Vector2i(-1, -1)


## The TSD's SAM sites (FUN_00446270, every frame from the TSD table FUN_004d2900): the class-8 units alive
## (state ∉ {4, 5}), controlled and known to the player (docs/front-end.md §8.1), 16 at most: {pos, r (the table's
## ring radius by type, 0 for the others)}.
func _sam_sites() -> Array:
	var out := []
	var rt = host.runtime
	if rt == null:
		return out
	# The sites among the units, found again only when the units change (as IafEntities reads them: the runtime's
	# unit_serial or the count; campaign-plan.md §16.6).
	var of := Vector2i(rt.unit_serial, rt.entities.size())
	if of != _sam_of:
		_sam_of = of
		_sams = rt.entities.values().filter(func(e): return int(e.get("klass", -1)) == 8)
	for e in _sams:
		if int(e.state) in [4, 5] or int(e.control) == 0 or not e.get("known", false):
			continue
		var w: Vector3 = rt._world_of(e)
		out.append({"pos": Vector2(w.x, w.y), "r": float(WorldMap.SAM_RING.get(int(e.get("type_code", -1)), 0.0))})
		if out.size() == 16:
			break
	return out


# --- visuals ----------------------------------------------------------------------------------------


## A store's model (`path` a weapon record's model_path, `allow_detailed` its `detailed`). With Models: Detailed a
## detailed store (Gltf.STORES) is drawn to STORE_LOD_M, its original model beyond.
static func _instance(path: String, allow_detailed := true) -> Node3D:
	if path == "":
		return null
	var model = Gltf.object(path, allow_detailed)
	if model == null:
		return null
	var n: Node3D = Gltf.instance(model)
	var orig = (
		Gltf.object(path, false) if allow_detailed and Gltf.detailed(path) != "" and Gltf.has_original(path) else null
	)
	if orig != null:
		for g: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
			g.visibility_range_end = STORE_LOD_M
		var far: Node3D = Gltf.instance(orig)
		for g: GeometryInstance3D in far.find_children("*", "GeometryInstance3D", true, false):
			g.visibility_range_begin = STORE_LOD_M
		n.add_child(far)
	# The store's `pilon` attach helper (id 0x35) is a flat marker mesh: helpers are never drawn (FUN_0041c270).
	for h in n.find_children("*", "Node3D", true, false):
		if String(h.name).to_lower() == "pilon":
			h.visible = false
	return n


## The pylon store models of `stores` on the jet `model` ({station: [Node3D per slot]}) and the rocket boxes (560:
## one "Rocket box" per pylon, FUN_0053c1f0: object 0x753d, weapons\\Lau61\\Lau61_m, [Weapons] RocketBoxScale 4.0
## instead of the stores' Present scale 2, at the attach point; it stays when empty, UNCERTAIN). The player's jet and
## the AI jets (combat.gd) alike.
static func attach_stores(stores: RefCounted, model: Node3D) -> Dictionary:
	var nodes := {}
	var pods := []
	for i in stores.stations:
		var st: Dictionary = stores.stations[i]
		if st.drawn:
			var h := hang(st, model)
			nodes[i] = h.nodes
			if h.rack != null:
				pods.append(h.rack)
			var pylon := station_pylon(model, i)
			if pylon != null:
				pylon.visible = true
		if i in Stores.PYLONS and stores.type_of(i) == 560:
			var b := _instance(ROCKET_BOX)
			if b != null:
				mount(model).add_child(b)
				b.position = st.attach
				b.scale = Vector3.ONE * ROCKET_BOX_SCALE / STORE_PRESENT_SCALE  # the stores ride on the jet's scale
				pods.append(b)
	return {"nodes": nodes, "pods": pods}


## The node the store models of jet `model` hang under: its stores mount (AircraftModel.stores_mount: they sit on
## their oleos with the airframe), else the model itself.
static func mount(model: Node3D) -> Node3D:
	var m = model.get("stores_mount")
	return m if m is Node3D else model


## Ours: the model's own pylon for station `i`, shown while the station is loaded (the flight and turntable.gd), or
## null: the node the descriptor's `pylons` names for the station (the F-16's right chin pylon, Modern IAF's sim.rs),
## else Pylon<letter> (the F-35I's).
static func station_pylon(model: Node3D, i: int) -> Node3D:
	if not i in Stores.PYLONS:
		return null
	var desc = model.get("desc")
	var frame: String = Stores.FRAMES[i]
	var name := "Pylon" + Stores.LETTERS[i]
	if desc is Dictionary:
		name = str(desc.get("pylons", {}).get(frame, name))
	return model.find_child(name, true, false) as Node3D


## A station's store models on the jet `model`, one per slot of `st` (stores.gd's station: index, w, slots, and with
## a rack of ours rolls, rack, rack_at; each model's meta `store_of` the station), and its rack (meta `station`):
## {nodes, rack (null none)}. The flight (attach_stores) and the Hangar's
## and the Loadout screen's jet (turntable.gd) alike.
static func hang(st: Dictionary, model: Node3D) -> Dictionary:
	var list := []
	var rolls: Array = st.get("rolls", [])
	for k in st.slots.size():
		var n := _instance(String(st.w.model_path), st.w.get("detailed", true))
		if n == null:
			break
		mount(model).add_child(n)
		n.position = st.slots[k]
		n.set_meta("store_of", int(st.index))
		if k < rolls.size():
			n.rotation.z = rolls[k]
		list.append(n)
	var rack: Node3D = _own_rack(st) if st.has("rack") else _rack(st, list)
	if rack != null:
		mount(model).add_child(rack)
	# The drawing parallel to the pylon (its pitch, nose down on the F-16's wing pylons) and turned to its rail (its
	# roll): the releases keep the slots.
	var desc = model.get("desc")
	var pp: Array = Stores.pylon_pitch(desc, int(st.index)) if desc is Dictionary else [Vector3.ZERO, 0.0, 0.0]
	if pp[2] != 0.0:
		for n: Node3D in list:
			n.basis = Basis(Vector3.FORWARD, pp[2]) * n.basis
	if pp[1] != 0.0:
		var turn := Basis(Vector3.RIGHT, pp[1])
		for n: Node3D in list + ([rack] if rack != null else []):
			n.position = pp[0] + turn * (n.position - pp[0])
			n.basis = turn * n.basis
	return {"nodes": list, "rack": rack}


## Ours, Modern IAF: the rack of stores.gd rack_layout at its place (the TER-9/A, the BRU-57/A), or null. It stays
## when the stores go.
static func _own_rack(st: Dictionary) -> Node3D:
	var model = Gltf.model(String(st.rack))
	if model == null:
		return null
	var rack := Gltf.instance(model)
	rack.position = st.rack_at
	rack.set_meta("station", int(st.index))
	for g: GeometryInstance3D in rack.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = STORE_LOD_M  # as the detailed stores
	return rack


## Ours, Models: Detailed: the rack over a station of four detailed stores (Gltf.RACKS: the GBU-39s' BRU-61/A), or
## null. It sits at its real size centred on the four slots, its bottom on the stores' tops; the four stores are drawn
## under it as on the real rack (RACK_PAIR: two side by side, fore and aft), not at the game's slots
## (BOMB_STATION_LENGTH apart, longer than the rack): the drawing only, the releases keep the slots. It stays when the
## stores go.
static func _rack(st: Dictionary, nodes: Array) -> Node3D:
	var f := String(st.w.model_path).get_file()
	if nodes.size() < 4 or not Gltf.RACKS.has(f) or Gltf.detailed(f) == "":
		return null
	var model = Gltf.model(Gltf.STORES_DIR + Gltf.RACKS[f] + ".glb")
	if model == null:
		return null
	var store := AABB()
	for mi: MeshInstance3D in nodes[0].find_children("*", "MeshInstance3D", true, false):
		if mi.visibility_range_begin == 0.0:  # the detailed store, not its far original
			store = mi.transform * mi.get_aabb()
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for s: Vector3 in st.slots:
		lo = lo.min(s)
		hi = hi.max(s)
	var rack := Gltf.instance(model)
	var box := Gltf.model_aabb(rack)
	var mid := (lo + hi) * 0.5
	rack.position = mid + Vector3(0, store.end.y - box.position.y - 0.02, 0)
	for k in nodes.size():
		var s: Vector3 = st.slots[k]
		var n: Node3D = nodes[k]
		# The side from the slot; Modern IAF's slots all share one x (no original pilon helper): the MER order's then.
		var side := signf(s.x - mid.x) if not is_equal_approx(s.x, mid.x) or k >= 4 else (1.0 if k < 2 else -1.0)
		n.position = mid + Vector3(side * RACK_PAIR.x, 0, signf(s.z - mid.z) * RACK_PAIR.y)
	rack.set_meta("station", int(st.index))
	for g: GeometryInstance3D in rack.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = STORE_LOD_M  # as the detailed stores: none on the originals beyond
	return rack


## The store model's `pilon` helper (glTF, the sum of its and its parents' translations), or null.
static func _pilon_of(path: String) -> Variant:
	if not Gltf.has_original(path):
		# Modern IAF draws only our detailed stores: they are fitted onto the original's frame (tools/stores/build.gd),
		# where the AIM-9's pilon is the origin (inferred the same for the rest).
		# ponytail: the origin for every store; store each original's pilon with our model if one sits elsewhere.
		return Vector3.ZERO if Gltf.detailed(path) != "" else null
	var d := Settings.load_json(Gltf.objects_path(path))
	var nodes: Array = d.get("nodes", [])
	var parent := {}
	for i in nodes.size():
		for c in nodes[i].get("children", []):
			parent[int(c)] = i
	for i in nodes.size():
		if String(nodes[i].get("name", "")).to_lower() == "pilon":
			var p := Vector3.ZERO
			var k := i
			while true:
				var n: Dictionary = nodes[k]
				if n.has("matrix"):
					p += Vector3(n.matrix[12], n.matrix[13], n.matrix[14])
				elif n.has("translation"):
					p += Vector3(n.translation[0], n.translation[1], n.translation[2])
				if not parent.has(k):
					break
				k = parent[k]
			return p
	return null


func _build_visuals() -> void:
	var gunsh := String(stores.station(9).get("w", {}).get("model_path", ""))
	_round_scale = float(stores.station(9).get("w", {}).get("scale", 1.0))
	for i in gun.pool.size():
		var n := _instance(gunsh) if gunsh != "" else tracer()
		if n == null:
			break
		n.visible = false
		host.add_child(n)
		_round_nodes.append(n)
	_flash = muzzle_flash()
	if _flash != null and host.aircraft != null:
		host.aircraft.add_child(_flash)
		_flash.position = _gun_offset() / host.aircraft.scale.x  # local to the (scaled) model
		_flash.visible = false
	if host.aircraft != null:
		var att := attach_stores(stores, host.aircraft)
		if host.aircraft.has_method("show_conformal_tanks"):
			host.aircraft.show_conformal_tanks(Settings.arm_cft)
		_store_nodes = att.nodes
		_pod_nodes = att.pods
	# The cockpit views draw the stores too, on the `_bc` model (FUN_004da090 → FUN_0053e430 after the slot-4 draw).
	if host.get("own_bc") != null:
		var bc := attach_stores(stores, host.own_bc)
		_bc_store_nodes = bc.nodes
		_pod_nodes += bc.pods
	_update_store_nodes()


## Ours, the F-35I's SMS DOORS (its click, command 301): the bay doors held open until it is pressed again.
var bay_doors_manual := false


## The weapon bays' doors are commanded open: DOORS, or a release from a bay station in the last BAY_HOLD s
## (IafRelease.bay_doors).
func bay_open() -> bool:
	return ClassDB.class_call_static("IafRelease", "bay_doors", bay_doors_manual, now, _bay_until)


## The bay doors' opening (0 shut, 1 open), for the SMS.
func bay_fraction() -> float:
	return host.aircraft.bay_fraction() if host != null and host.aircraft != null else 0.0


## Ours: a release from bay station i opens the doors (and keeps them open); true while they are not fully open
## (IafRelease.bay_release_waits).
func _bay_wait(i: int) -> bool:
	if not _internal(i):
		return false
	_bay_until = maxf(_bay_until, now + (BAY_HOLD_REAL if db.real else BAY_HOLD))
	return host.aircraft != null and ClassDB.class_call_static("IafRelease", "bay_release_waits", true, bay_fraction())


## Station i is in a weapon bay (descriptor `internal_stations`, letters A..J; ours).
func _internal(i: int) -> bool:
	return i in Stores.PYLONS and Stores.LETTERS[i] in String(descriptor.get("internal_stations", ""))


## Stations 0..8 draw `count` stores at slot[0..count−1] (FUN_0053e430) with EXTERNAL STORES on
## and within 9000 m of the camera. Ours: a bay station's stores only while its doors are half open.
func _update_store_nodes() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var near := (
		cam == null or host.rig == null or cam.global_position.distance_to(host.rig.global_position) < STORES_DRAW_DIST
	)
	var bay_shown: bool = host.aircraft != null and host.aircraft.bay_fraction() > 0.5
	for nodes in [_store_nodes, _bc_store_nodes]:
		for i in nodes:
			var n := int(stores.station(i).get("count", 0))
			for k in nodes[i].size():
				nodes[i][k].visible = Settings.external_stores and near and k < n and (bay_shown or not _internal(i))
	for b in _pod_nodes:
		var k: int = b.get_meta("station", -1)
		b.visible = Settings.external_stores and near and (bay_shown or not _internal(k)) and not _racks_gone.has(k)


## FUN_00411d90: two crossed quads along the gun line, gunFire.tga, 0.85–1.15 long × 0.6 wide
## (s = 1 m: the original's scale UNCERTAIN), redrawn with a new length every frame while firing. The art is the
## resource layout's (Settings.own_dir): the install's in the original, our own in Modern IAF (iaf-sim own).
## Modern IAF's with Detailed effects is FLASH_SHADER.
static func muzzle_flash() -> Node3D:
	if not Settings.original_art() and Settings.particle_effects:
		var root := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = QuadMesh.new()
		mi.material_override = _flash_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2.0  # the shader places the picture ahead of the node
		root.add_child(mi)
		return root
	var root := _crossed_quads(_effect_art("gunfire.tga"), Vector2(0.6, 1.0))
	if root.get_child(0).material_override.albedo_texture == null and not Settings.original_art():
		root.get_child(0).material_override.albedo_texture = Img.soft_dot()
	if not Settings.original_art():  # our gunfire.tga's shape is in its alpha, the 1998 one's in black
		root.get_child(0).material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return root


static func _flash_material() -> ShaderMaterial:
	if _flash_mat == null:
		_flash_mat = ShaderMaterial.new()
		_flash_mat.shader = ShaderWarmup.shader(FLASH_SHADER)
		_flash_mat.set_shader_parameter("noise", DamageEffects.GpuFx.noise_texture())
	return _flash_mat


## The flash `f` of a gun firing: a new length (FLASH_SHADER: a new shape too) every frame.
static func flicker(f: Node3D) -> void:
	var l := 0.85 + 0.01 * (randi() % 31)
	for mi: MeshInstance3D in f.get_children():
		if mi.material_override is ShaderMaterial:
			mi.scale = Vector3.ONE * l
			mi.set_instance_shader_parameter("seed", randf())
			continue
		mi.scale = Vector3(1, l, 1)
		mi.position = Vector3(0, 0, -l / 2.0)


## Ours: a gun round with no model (Modern IAF's gun records name none: the player's and the AI's) draws as a tracer, a
## streak (TRACER_SHADER) placed each frame by place_tracer.
static func tracer() -> Node3D:
	if _tracer_mat == null:
		_tracer_mat = ShaderMaterial.new()
		_tracer_mat.shader = ShaderWarmup.shader(TRACER_SHADER)
		_tracer_quad = QuadMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_quad
	mi.material_override = _tracer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 100.0  # the shader draws the streak back along the round's way
	var root := Node3D.new()
	root.add_child(mi)
	root.set_meta("tracer", true)
	return root


## The tracer `n` of round `r` at sim time `now`, its node already placed on the round: shown for TRACER_S, its streak
## as long as the way the round flew over the frame (`dt` s; at most the way flown since the muzzle).
static func place_tracer(n: Node3D, r: Dictionary, now: float, dt: float) -> void:
	var age := now - float(r.t0)
	n.visible = n.visible and age < TRACER_S
	var mi: MeshInstance3D = n.get_child(0)
	mi.scale = Vector3(1.0, 1.0, maxf(minf(float(r.s) * clampf(dt, 1.0 / 120.0, 1.0 / 45.0), age * float(r.s)), 0.05))
	mi.set_instance_shader_parameter("fade", clampf((TRACER_S - age) / TRACER_FADE, 0.0, 1.0))


## An effect image of the resource layout's 3dobjects folder as a texture; null when missing.
static func _effect_art(file: String) -> Texture2D:
	return Img.load_texture(Settings.own_dir().path_join("resource/3dobjects").path_join(file))


## Two quads `size` (width, length) crossed along −z (the length points forward: horizontal, then turned 90° about z),
## one unshaded material with `tex`, added (the original's flash).
static func _crossed_quads(tex: Texture2D, size: Vector2) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = tex
	for k in 2:
		var q := QuadMesh.new()
		q.size = size
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = mat
		# The quad's height runs along −z (forward): horizontal (k 1) or turned 90° about z (k 0).
		mi.basis = Basis(Vector3.RIGHT, -PI / 2)
		if k == 0:
			mi.basis = Basis(Vector3.BACK, PI / 2) * mi.basis
		root.add_child(mi)
	return root


func _update_visuals() -> void:
	for k in _round_nodes.size():
		var r: Dictionary = gun.pool[k]
		var n: Node3D = _round_nodes[k]
		n.visible = r.flying
		if n.visible:
			n.position = to_scene(gun.position(r, now))
			var u: Vector3 = r.u
			var du := Terrain.dir_to_scene(u)
			n.basis = Basis.looking_at(du, Vector3.UP if absf(du.y) < 0.99 else Vector3.RIGHT).scaled(
				Vector3.ONE * _round_scale
			)
			if n.has_meta("tracer"):
				place_tracer(n, r, now, get_process_delta_time())
	if _flash != null:
		_flash.visible = firing
		if firing:
			flicker(_flash)
	if _gun_sound != null:
		_place_sound(_gun_sound, body_to_world(_gun_offset()))
	_update_store_nodes()


## A 3-D sound at a world point (the sound nodes are not parented to the jet).
func _place_sound(p, w: Vector3) -> void:
	if p is Node3D and is_instance_valid(p):
		p.top_level = true
		p.add_to_group(host.TOP_LEVEL)
		p.global_position = host.to_global(to_scene(w))
