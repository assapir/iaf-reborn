# The pilot guides' pictures (docs/guides, docs/front-end.md §14 "Pilot guide"), run by setup's Pilot guides step
# (crates/iaf-setup/src/guides.rs: a few shots per process, with the game's own executable, so a release bundle makes
# them too; the game started with `-- --guide-shots` runs this script in place of the menu, menu/startup.gd): entry
# GUIDE_SHOT of GUIDE_JSON (docs/guides/<jet>.shots.json), or each of the list GUIDE_SHOTS (name,name,…) in turn,
# saved as GUIDE_OUT/<name>.png. Each shot starts from the default settings and a fresh flight
# scene (its mission reloaded). The frame is GUIDE_SIZE (WxH, default 3840×2160, so the crops stay sharp) whatever
# the window's size. By hand (or `iaf-setup guides <jet> --only <name>`):
#   GUIDE_JSON=$PWD/docs/guides/f16.shots.json GUIDE_SHOTS=hud_nav,hud_original GUIDE_OUT=/tmp/shots \
#     IAF_DEFAULT_SETTINGS=1 \
#       tools/godot_window.sh -- --log-file /tmp/g.log --path iaf-reborn --resolution 3840x2160 -- --guide-shots
#   (-s res://setup/guide_shots.gd works too, with the editor's Godot only)
# An entry: name, caption, mission, jet (Jet list id, -1 the mission's), mc (mission 666's Mission Creator record:
# {field: number | [per formation]}, e.g. {"count": [1, 0, 1], "type": [7, 0, 11], "weapons": 1}), settings ({Settings
# property: value}, "better" the Physics switches), start ("mission": the mission's own start; "airborne": frozen 3000 m
# up at 250 m/s with `loadout` (9 [weapon id, count] pairs) on the pylons, the heading turned `turn_deg`° right;
# "final": frozen on final approach, `final_m` before the start point at `final_alt` m on a 3° glide path, the nose
# `final_aoa`° above it, gear down; "tsd": the briefing TSD (front end) of the mission with the GPS targets panel, the
# player flight's (`tsd_type`: the flight of that type's) Arming table `loadout`, the map zoomed in `tsd_zoom` steps
# (default 2) on the route's middle point,
# `gps` {station 1-9: "unit" (the enemy ground unit nearest the centre) | [dx, dy] (the map point that many client px
# from the centre)} assigned as by clicks, `gps_armed` the station whose row is armed; "arm": the Arming screen of the
# mission's flight of type `arm_type` (default 110), `loadout`'s weapon ids on its stations, the list's tab `arm_tab`),
# place ({"unit_prefix": "mig23" | "ground_unit": true, "ahead_m": N} puts that unit N m ahead (`bearing_deg` right of
# the nose, `elevation_deg` above it; an air unit flying away at `vel_ms`, negative toward the jet, and facing that
# way), in the air at the jet's height / on the ground), actions (in order; the frozen starts advance a scripted sim
# time, the others real time: "lock" radar lock on the placed unit (the radar brought into A-A first), "on_impact"
# the placed unit onto the bomb's predicted impact, "station:N" the A-A store / gun on station N, "ag:N" the A-G store
# on station N, "flir" / "tv" the camera on the placed unit (FLIR with the laser), "emitter" the placed unit's radar
# locks the jet, "fire" Space held, "look:Y,P" the head turned Y° right / P° up (free look), "key:X" a game key,
# "designate" the radar's designated point on the placed unit, "pre" every GPS station's pre-planned (PRE) target on the
# placed unit (as set on the briefing TSD), "wait:S", "pcd:F1,F2,F3,F4" the F-35I portals' formats, "mfd:L,R" the MFDs'
# pages, left and right (mfd.gd: 2 radar, 1 stores, 3 TSD, 4 damage, 5 TV, 6 FLIR; the F-16's real formats show FCR,
# SMS, HSD, TEST, WPN, TGP), "goggles" the night-vision goggles on), hour (the mission's start hour, e.g. 1 for 01:00),
# panel (0 the forward view … 1 the whole panel), "dive" (an airborne start in a `dive_deg` dive `dive_agl` m above the
# ground), camera ([right, up, back] m in the jet's axes: the external camera pinned there, looking at the jet), view
# ("cockpit" / "hud", the HUD-only view / "external"), crop ("full", "hud", "dash", "mfd_left", "mfd_right", "mfds" both
# MFDs; "hud" takes `crop_w`, the box's width as a fraction of the frame, default 0.38: smaller zooms in; and `crop_dy`,
# the box moved down by that fraction of the frame's height, negative moves it up,
# default 0: a gunsight's reticle that sits high; "compass": a 16:10 box around the panel's compass / HSI dial,
# shared/cockpit/compass.gd, with the same crop_w / crop_dy; "panel": the same box around `crop_at`, [x, y] panel px of
# the 1920-px strip; "box": `crop_box` [x0, y0, x1, y1], fractions of the frame). Callouts ("annotations": [{n, anchor,
# label_at | off}]) are drawn on the picture: a numbered yellow marker at `label_at` (a fraction of the crop) or at the
# anchor + `off` (× the crop's shorter side; [0, 0] puts the marker on the anchor, no arrow) with an arrow to the
# anchor. The anchor is the Real HUD's own output (hud.gd real_hud(), resolved every frame): "sym": "text:REGEX" (the
# first HUD text it matches: the box the HUD draws it in, hud.gd prim_text_box; "nth": 2 the second match), "circle:N"
# (the N-th largest circle, at its edge `edge`° clockwise from 12 o'clock, default 270) or a named point of the HUD's
# input ("fpm", "gun_cross", "boresight", "horizon", "ils": where the ILS lines cross, "target", "steerpoint", "seeker",
# "pipper", "lcos", "steering", "delay_at": the delayed CCIP's target, "gps_at": a GPS bomb's aim), moved by "d": [x, y]
# HUD pixels; or "px": [x, y], a fraction of the crop (the MFD pages, the original HUD).
# The guide lists the legend as a numbered list right under the picture (the PDF maker,
# crates/iaf-tools/src/guide_pdf.rs, checks the counts match). An
# anchor that resolves to nothing or outside the crop fails the shot (GUIDE_DEBUG=1 outlines each anchor in red). Each
# shot prints a GUIDE_INFO line with the HUD's texts and the radar lock / DLZ (for the guide's examples).
extends "res://shared/util/scene_script.gd"

const EoSensor := preload("res://shared/weapons/eo_sensor.gd")

var tv: Node
var w: Node
var t := 1.0
var target := {}
var frozen_start := false

var _extra: Array[Node] = []  # the shot's own nodes under the root (the AoA hold, the callouts), freed after it


func run() -> void:
	var names := OS.get_environment("GUIDE_SHOTS").split(",", false)
	if names.is_empty():
		names.append(OS.get_environment("GUIDE_SHOT"))
	# The frame GUIDE_SIZE (default 3840×2160) whatever window the desktop gives: the window shows it scaled.
	var size := OS.get_environment("GUIDE_SIZE").split("x")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(int(size[0]), int(size[1])) if size.size() == 2 else Vector2i(3840, 2160)
	var entries := {}
	for s in JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("GUIDE_JSON"))):
		entries[s.name] = s
	for name in names:
		var e: Dictionary = entries.get(name, {})
		if e.is_empty() or DisplayServer.get_name() == "headless":
			check(false, "shot %s: needs a window and an entry" % name)
			continue
		# Each shot from the defaults: its settings set, then put back; the flight scene reloads with the mission.
		var keep := {"jet_id": settings().jet_id, "show_info": settings().show_info}
		for k in e.get("settings", {}):
			var v = settings().get(k)
			keep[k] = v.duplicate(true) if v is Dictionary or v is Array else v
		await _shot(name, e)
		for n in _extra:
			n.free()
		_extra.clear()
		for k in keep:
			settings().set(k, keep[k])
		t = 1.0
		target = {}
		frozen_start = false


func _shot(name: String, e: Dictionary) -> void:
	for k in e.get("settings", {}):
		settings().set(k, e.settings[k])
	settings().jet_id = int(e.get("jet", -1))
	settings().show_info = false
	if e.has("mc"):
		_mission_creator(e.mc)
	if e.get("start") == "tsd":
		await _tsd(name, e)
		return
	if e.get("start") == "arm":
		await _arm(name, e)
		return
	tv = await start_mission(int(e.mission))
	if e.has("hour"):
		# "hour": the mission starts at that hour (terrain_view's --hour), the cockpit's night and the sky redone.
		tv.runtime.misc["0x460"] = float(e.hour) * 3600.0
		tv._tod_cockpit_set = false
		tv._tod_t = -INF
	await frames(3)
	var start: String = e.get("start", "mission")
	var hp := []
	for pair in e.get("loadout", []):
		hp.append_array(pair)
	if start == "airborne":
		frozen_start = true
		w = airborne_case(tv, hp if not hp.is_empty() else [0, 0])
		# The flight model at the raised rig (airborne_case restarts it where the jet stood: the HUD read the
		# runway's altitude and R 0), 250 m/s level.
		# "turn_deg": the heading turned that many degrees right (negative: left) of the mission's.
		var st: Dictionary = tv.flight.state()
		var turn := float(e.get("turn_deg", 0.0))
		tv.rig.rotate(Vector3.UP, deg_to_rad(-turn))
		tv.flight.start(
			settings().assets_dir().path_join("install"),
			tv.player.fm_section,
			tv.rig.position,
			Vector3(0.0, 0.0, st.heading + turn),
			Vector3(st.forward).rotated(Vector3.UP, deg_to_rad(-turn)) * 250.0,
			airborne_flags(settings().real_data())
		)
		tv.forget_flight_state()
	elif start == "dive":
		frozen_start = true
		w = airborne_case(tv, hp if not hp.is_empty() else [0, 0])
		w.hud_clip = tv.cockpit.hud.ccip_clip  # the delayed CCIP's HUD test, as terrain_view wires it
		_dive(float(e.get("dive_deg", 30.0)), float(e.get("dive_agl", 1200.0)), float(e.get("speed", 230.0)))
	elif start == "final":
		frozen_start = true
		w = _final(float(e.get("final_m", 4000.0)), float(e.get("final_alt", 200.0)), float(e.get("final_aoa", 0.0)))
	else:
		w = tv.weapons
	_put(e.get("place", {}))
	w.update(t)
	for a in e.get("actions", []):
		await _action(String(a))
	tv.cockpit.panel_target = float(e.get("panel", 0.0))
	tv.cockpit.panel_shift = tv.cockpit.panel_target
	if e.get("view", "cockpit") in ["cockpit", "hud"]:
		tv.views.set_cockpit(tv.views.COCKPIT if e.get("view", "cockpit") == "cockpit" else tv.views.HUD_ONLY)
		for a in e.get("actions", []):
			if String(a).begins_with("look:"):  # set_cockpit brought the head back ahead
				await _action(String(a))
	if e.has("camera"):
		# "camera": [right, up, back] m in the jet's axes: the chase camera pinned there, looking at the jet.
		tv.views.set_orbit(tv.rig, tv.CHASE_OFFS, 1.0, tv.views.CHASE, true)
		var c: Array = e.camera
		var pin := CamPin.new()
		pin.place = func():
			var b: Basis = tv.rig.global_basis.orthonormalized()
			var at: Vector3 = tv.rig.global_position
			var eye: Vector3 = at + b.x * float(c[0]) + b.y * float(c[1]) + b.z * float(c[2])
			tv.chase.global_transform = Transform3D(Basis.looking_at(at - eye, b.y), eye)
		pin.process_priority = 100000  # after the flight scene's own camera update
		tv.add_child(pin)
	if String(e.get("crop", "")).begins_with("mfd"):
		for m in tv.cockpit.mfds:
			m.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST  # the MFD's pixel art scaled crisp, not smoothed
	# The ground and imagery streamed in around the camera, then a few settled frames.
	var t0 := Time.get_ticks_msec()
	await frames(20)
	while tv.terrain.missing_after_frame() and Time.get_ticks_msec() - t0 < 60000:
		await _tick()
	for i in 40:
		await _tick()
	var rect := _crop(
		String(e.get("crop", "full")),
		root.get_viewport().get_texture().get_size(),
		float(e.get("crop_w", 0.38)),
		float(e.get("crop_dy", 0.0)),
		e.get("crop_at", [0, 0]),
		e.get("crop_box", [])
	)
	_info(name)
	await _capture(name, e, rect)


## The callouts drawn over the frame, then the crop `rect` saved.
func _capture(name: String, e: Dictionary, rect: Rect2i) -> void:
	var anns: Array = e.get("annotations", [])
	if not anns.is_empty():
		var layer := CanvasLayer.new()
		layer.layer = 128
		var ov := Control.new()
		ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ov.draw.connect(_draw_annotations.bind(ov, anns, rect))
		layer.add_child(ov)
		root.add_child(layer)
		_extra.append(layer)
		for i in 3:
			ov.queue_redraw()
			await _tick()
		for err in _ann_errors:
			check(false, "shot %s: %s" % [name, err])
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img = img.get_region(rect)
	var out := OS.get_environment("GUIDE_OUT")
	DirAccess.make_dir_recursive_absolute(out)
	img.save_png(out.path_join("%s.png" % name))
	# The PDF's copy (crates/iaf-tools/src/guide_pdf.rs): JPEG for the scenes; the MFDs stay PNG (crisp pixel art).
	if not String(e.get("crop", "")).begins_with("mfd"):
		img.save_jpg(out.path_join("%s.jpg" % name), 0.9)
	check(true, "shot %s %dx%d" % [name, img.get_width(), img.get_height()])


## "start": "tsd": the briefing TSD with the GPS targets panel (docs/front-end.md §8.2), as tests/godot/_gps_shot.gd.
func _tsd(name: String, e: Dictionary) -> void:
	settings().mission_id = int(e.mission)
	unload_current_scene()  # the previous shot's flight scene and its HUD layers
	await frames(2)
	var fe = _front_end()
	root.add_child(fe)
	_extra.append(fe)
	await frames(3)
	fe._reset_tsd_checks()  # also clears the GPS targets
	fe.screen = "tsd"
	fe._enter_screen()
	await frames(5)
	fe.tsd_checks["briefing"] = false
	fe.tsd.open_briefing(false)
	var tsd = fe.tsd
	# "tsd_type": the flight whose leader is of that type (e.g. 110 the F-15s), else the mission's default flight.
	for f in tsd.flights:
		if int(tsd.units[tsd.flights[f].leader].type) == int(e.get("tsd_type", -1)):
			tsd.select_flight(f)
	var n: int = tsd.default_flight()
	settings().arm_loadouts[n] = e.get("loadout", [])
	for i in int(e.get("tsd_zoom", 2)):
		tsd.zoom_by(tsd.ZOOM_STEP)
	var route: Array = tsd.flights[n].points
	var centre: Vector2 = route[route.size() / 2]
	tsd.centre_on(centre)
	await frames(2)
	var gps: Dictionary = e.get("gps", {})
	for k in gps:
		var at: Vector2 = tsd._to_client(centre)
		if gps[k] is Array:
			at += Vector2(gps[k][0], gps[k][1])
		else:  # "unit": the enemy ground unit nearest the centre
			var best := -1
			for u in tsd.units.size():
				var un: Dictionary = tsd.units[u]
				if int(un.klass) != 1 and int(un.side) == 2 and tsd._unit_visible(un):
					if best < 0 or un.pos.distance_to(centre) < tsd.units[best].pos.distance_to(centre):
						best = u
			if best >= 0:
				at = tsd._to_client(tsd.units[best].pos)
		tsd.gps._assign(int(k) - 1, at)
	tsd.gps.armed = int(e.get("gps_armed", 0)) - 1
	for i in 30:
		await process_frame
	var size := root.get_viewport().get_texture().get_size()
	await _capture(name, e, _crop(String(e.get("crop", "full")), size, 0.38, 0.0, [0, 0], e.get("crop_box", [])))
	print("GUIDE_INFO %s gps_targets=%s" % [name, settings().gps_targets])
	settings().arm_loadouts = {}
	settings().gps_targets = {}


## "start": "arm": the Arming screen (front end) of the mission's flight of the player's jet type, as
## tests/godot/_arm_shot.gd: `loadout`'s weapon ids put on stations 1-9 (each at the station's most), the list's tab
## `arm_tab` (0 AA, 1 AG).
func _arm(name: String, e: Dictionary) -> void:
	settings().mission_id = int(e.mission)
	unload_current_scene()
	await frames(2)
	var fe = _front_end()
	root.add_child(fe)
	_extra.append(fe)
	await frames(3)
	fe._reset_tsd_checks()
	fe.tsd_return = "jet"
	fe.screen = "tsd"
	fe._enter_screen()
	await settle(fe)
	fe._on_button(fe._key_for_label("Alpha"))
	await settle(fe)
	fe._on_button(fe._key_for_label("Arm"))
	await settle(fe)
	check(fe.screen == "arm", "shot %s: the Arming screen is open" % name)
	var arm = fe.arm
	for n in arm.data.flights:
		if int(arm.data.flights[n].type) == int(e.get("arm_type", 110)):
			arm.set_flight(n)
			break
	var pairs: Array = e.get("loadout", [])
	for i in mini(9, pairs.size()):
		arm.data.put(arm.flight, i, arm.data.weapon(int(pairs[i][0])))
	arm.set_tab(int(e.get("arm_tab", 0)))
	arm._check_tab()
	arm.queue_redraw()
	for i in 30:
		await process_frame
	var size := root.get_viewport().get_texture().get_size()
	await _capture(name, e, _crop(String(e.get("crop", "full")), size, 0.38, 0.0, [0, 0], e.get("crop_box", [])))


## A front end in place of the previous shot's flight scene.
func _front_end() -> Node:
	return load("res://menu/front_end.tscn").instantiate()


## A Mission Creator mission (mission 666) from a blank record with the entry's fields set: a number, or an array
## overlaid from formation 0 (Alpha, Bravo, Charlie, Delta…); the MiG-23 / MiG-29 fly only in these.
func _mission_creator(fields: Dictionary) -> void:
	var m: Dictionary = ClassDB.class_call_static("IafMcr", "blank")
	for k in fields:
		if fields[k] is Array:
			for i in fields[k].size():
				m[k][i] = int(fields[k][i])
		else:
			m[k] = int(fields[k])
	settings().mc = m
	settings().mc_files = load("res://menu/mission_creator.gd").build(m)


## One frame; the frozen starts keep the weapons ticking on their scripted time.
func _tick() -> void:
	if frozen_start:
		t += 1.0 / 60.0
		w.update(t)
	await process_frame


## Frozen on final approach to the ILS runway of the base nearest the mission's start (its lineup point and runway
## heading, radio.gd's bases: the game's ILS, iaf_flight::airbase::ils): `dist` m short of the lineup point, `alt` m
## above it, on a 3° glide path at 75 m/s (≈145 kt), the nose `aoa`° above it, gear down.
func _final(dist: float, alt: float, aoa: float) -> Node:
	tv.frozen = true
	tv.fm_stopped = true
	tv.gear_down = true
	tv.gear_legs = [2, 2, 2]
	var at: Vector3 = tv.scene_to_world(tv.rig.position)
	var base: Dictionary = {}
	for b in tv.radio.bases:
		if (
			base.is_empty()
			or (
				Vector2(b.lineup.x - at.x, b.lineup.y - at.y).length()
				< Vector2(base.lineup.x - at.x, base.lineup.y - at.y).length()
			)
		):
			base = b
	var hdg := float(base.get("hdg", base.rwy))
	var h := deg_to_rad(hdg)
	tv.rig.position = tv.world_to_scene(base.lineup - Vector3(sin(h), cos(h), 0.0) * dist + Vector3(0, 0, alt))
	tv.rig.basis = Basis.from_euler(Vector3(0.0, -h, 0.0), EULER_ORDER_YXZ)
	var flat := Vector3(sin(h), 0.0, -cos(h))
	var st0 := {"heading": hdg}
	tv.rig.rotate_object_local(Vector3.RIGHT, deg_to_rad(aoa - 3.0))
	if aoa != 0.0:
		# The stopped flight model reports 0° AoA: the instruments get `aoa` after the view's update, every frame.
		var gs := GDScript.new()
		gs.source_code = "extends Node\nvar cb: Callable\nfunc _process(_d):\n\tcb.call()\n"
		gs.reload()
		var n := Node.new()
		n.set_script(gs)
		n.set("cb", func(): tv.cockpit.state["aoa"] = aoa)
		n.process_priority = 1000
		root.add_child(n)
		_extra.append(n)
	var glide := (flat * cos(deg_to_rad(3.0)) + Vector3.DOWN * sin(deg_to_rad(3.0))) * 75.0
	tv.flight.start(
		settings().assets_dir().path_join("install"),
		tv.player.fm_section,
		tv.rig.position,
		Vector3(aoa - 3.0, 0.0, st0.heading),
		glide,
		airborne_flags(settings().real_data())
	)
	tv.forget_flight_state()
	return tv.weapons


## The airborne case put in a `deg` dive `agl` m above the ground under it at `speed` m/s.
func _dive(deg: float, agl: float, speed: float) -> void:
	var st0: Dictionary = tv.flight.state()
	var fwd: Vector3 = st0.forward
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	var g = tv.terrain.height_at(tv.rig.position)
	tv.rig.position.y = (float(g) if g != null else 0.0) + agl
	tv.rig.rotate_object_local(Vector3.RIGHT, deg_to_rad(-deg))
	var dir := (flat * cos(deg_to_rad(deg)) + Vector3.DOWN * sin(deg_to_rad(deg))).normalized()
	tv.flight.start(
		settings().assets_dir().path_join("install"),
		tv.player.fm_section,
		tv.rig.position,
		Vector3(-deg, 0.0, st0.heading),
		dir * speed,
		airborne_flags(settings().real_data())
	)
	tv.forget_flight_state()


func _put(p: Dictionary) -> void:
	if p.is_empty():
		return
	var o: Dictionary = w.own()
	var d := float(p.get("ahead_m", 5000.0))
	# "bearing_deg": that many degrees right of the nose (negative: left).
	var fwd: Vector3 = Vector3(o.fwd).rotated(Vector3(0, 0, 1), deg_to_rad(-float(p.get("bearing_deg", 0.0))))
	# "elevation_deg": that many degrees above the nose (negative: below), about the jet's right wing.
	fwd = fwd.rotated(Vector3(o.right).normalized(), deg_to_rad(float(p.get("elevation_deg", 0.0))))
	if p.has("unit_prefix"):
		for ent in tv.runtime.entities.values():
			if String(ent.name).begins_with(String(p.unit_prefix)):
				target = ent
				break
		if target.is_empty():
			return
		target.path = null
		target.vel = fwd * float(p.get("vel_ms", 0.0))  # flying away from the jet (a rear-aspect seeker's tone)
		if target.vel != Vector3.ZERO:  # facing its way: the model and the radar's track (radar.gd) take the heading
			target.heading = rad_to_deg(atan2(target.vel.x, target.vel.y))
		target.world = o.pos + fwd * d
		tv.mission_entity_moved(target)
		for ent in tv.runtime.entities.values():
			if ent != target and not ent.player:
				ent.visible = false
		tv.runtime.unit_serial += 1  # units hidden: the store (IafEntities) reads them again
	elif p.get("ground_unit", false):
		target = _ground_unit(tv)
		if not target.is_empty():
			_place(tv, w, target, {"pos": o.pos, "fwd": fwd}, d)


func _action(a: String) -> void:
	var arg := a.get_slice(":", 1)
	match a.get_slice(":", 0):
		"look":  # free look: the head turned yaw° right, pitch° up ("look:-60,10")
			var v: Vector2 = Vector2(float(arg.get_slice(",", 0)), float(arg.get_slice(",", 1))) * PI / 180.0
			tv.views.type = tv.views.FREE_LOOK
			tv.views.head = v
			tv.views._pan_from = v
			tv.views._pan_rate = Vector2.ZERO
		"lock":
			# R (event 0x2b) only to bring the radar into A-A: the F-35I's (radar.auto) already searches A-A
			# once airborne, and R would take it to A-G.
			if w.radar.off or not w.radar.aa:
				w.radar_event(0x2b)
			w.update(t)
			if not target.is_empty():
				w.radar_event(0x2a, target.key)
		"station":
			w.nav_key(0)
			w.stores.cur = int(arg)
			w._master_from_type(true)
		"ag":
			w.nav_key(0)
			w.stores.cur = int(arg)
			w.select_ag()
		"designate":  # the radar's designated point (a MAP click) on the placed unit
			if not target.is_empty():
				w.radar.designate(target.world.x, target.world.y, target.world.z, t)
		"pre":  # every GPS station's PRE target on the placed unit, as the briefing TSD sets it
			if not target.is_empty():
				var ts := {}
				for i in 9:
					ts[i] = [target.world.x, target.world.y, "T"]
				settings().gps_targets[tv.player_flight_number] = ts
		"flir", "tv":
			if not target.is_empty():
				w.eo.start(EoSensor.FLIR if a == "flir" else EoSensor.TV, a == "flir", target.world, t)
				w.eo.laser = a == "flir"
		"on_impact":
			# The placed ground unit moved onto the CCIP impact point (the pipper on it; delayed: the target under the
			# HUD-edge pipper); the A-G gun: the strafe pipper.
			var at: Vector3 = w.ag.target if w.ag.off else w.ag.impact
			if at == Vector3.ZERO and tv.cockpit.weapons.get("pipper") is Vector3:
				at = tv.cockpit.weapons.pipper
			if not target.is_empty() and at != Vector3.ZERO:
				target.world = at
				target.alt = at.z
				tv.mission_entity_moved(target)
		"goggles":  # Shift+N: the night-vision goggles on (Graphics → MORE "Night vision")
			tv._toggle_goggles()
		"fire":  # Space held (the release; bombs: the delayed CCIP's designation)
			w.fire_selected()
		"mfd":  # the MFDs' pages, left to right ("mfd:2,1": the radar and the stores; the F-16's real FCR and SMS)
			var ps := arg.split(",")
			for i in mini(ps.size(), tv.cockpit.mfds.size()):
				tv.cockpit.mfds[i].page = int(ps[i])
		"pcd":  # the F-35I's portals' formats, left to right ("pcd:TSD-1,SRCH,SMS,TWD"; pcd.gd)
			var fs := arg.split(",")
			for i in mini(fs.size(), 4):
				tv.cockpit.pcd._show(i, fs[i])
		"emitter":
			if not target.is_empty():
				w.rwr.lock(target.key)
		"key":
			key(tv, OS.find_keycode_from_string(arg))
		"wait":
			var until := Time.get_ticks_msec() + int(float(arg) * 1000.0)
			if frozen_start:
				var stop := t + float(arg)
				while t < stop:
					t += 0.05
					w.update(t)
				await frames(2)
			else:
				while Time.get_ticks_msec() < until:
					await process_frame
	w.update(t)


## The picture's crop: the whole frame, the HUD (a 16:10 box around the HUD centre, 38 % of the frame wide), the helmet
## display ("dash", around the head's line of sight) or one
## MFD with a margin.
func _crop(c: String, size: Vector2i, hud_w := 0.38, hud_dy := 0.0, at: Array = [0, 0], box: Array = []) -> Rect2i:
	var full := Rect2i(Vector2i.ZERO, size)
	match c:
		"box":  # [x0, y0, x1, y1], fractions of the frame
			var a := Vector2(box[0], box[1]) * Vector2(size)
			return Rect2i(Rect2(a, Vector2(box[2], box[3]) * Vector2(size) - a)).intersection(full)
		"hud":
			var centre: Vector2 = tv.cockpit.hud_centre_screen() + tv.cockpit.global_position
			var wd := int(size.x * hud_w)
			var ht := int(wd * 10 / 16)
			centre.y += size.y * (0.04 + hud_dy)  # the data rows under the scales; crop_dy moves the box
			return Rect2i(Vector2i(centre) - Vector2i(wd / 2, ht / 2), Vector2i(wd, ht)).intersection(full)
		"dash":  # the helmet display: a 16:10 box around the helmet's line of sight (the camera's centre), 45 % wide
			var hud = tv.cockpit.hud
			var los: Vector2 = hud.camera.unproject_position(
				hud.camera.global_position - hud.camera.global_basis.z * 1000.0
			)
			var wd := int(size.x * 0.45)
			var ht := int(wd * 10 / 16)
			return Rect2i(Vector2i(los) - Vector2i(wd / 2, ht / 2), Vector2i(wd, ht)).intersection(full)
		"compass", "panel":  # the compass / HSI dial (compass.gd) or the panel point `at`: a 16:10 box, crop_w wide
			var ck = tv.cockpit
			var p := Vector2(at[0], at[1])
			if c == "compass":
				p = load("res://shared/cockpit/compass.gd").instruments(String(ck.cockpit_dir).get_file())[0].centre
			var ctr: Vector2 = ck.panel_to_screen(p.x, p.y) + ck.global_position
			var wd := int(size.x * hud_w)
			var ht := int(wd * 10 / 16)
			ctr.y += size.y * hud_dy
			return Rect2i(Vector2i(ctr) - Vector2i(wd / 2, ht / 2), Vector2i(wd, ht)).intersection(full)
		"mfds":  # both MFDs and the panel between them, with a margin
			var r := Rect2()
			for m in tv.cockpit.mfds:
				var g: Rect2 = m.get_global_rect().grow(m.size.x * 0.06)
				r = g if not r.has_area() else r.merge(g)
			return Rect2i(r).intersection(full)
		"mfd_left", "mfd_right":
			for m in tv.cockpit.mfds:
				if m.index == (0 if c == "mfd_left" else 1):
					var r: Rect2 = m.get_global_rect().grow(m.size.x * 0.06)
					return Rect2i(r).intersection(full)
	return full


# --- callouts (the "annotations" of an entry) ------------------------------------------------------------

const ANN_FILL := Color(1.0, 0.8, 0.1)
const ANN_DARK := Color(0.05, 0.05, 0.05)
var _ann_errors := []
var _ann_font: SystemFont


## The HUD's texts and the radar's lock / DLZ, for writing the guide's examples from what the picture shows.
func _info(name: String) -> void:
	var hud = tv.cockpit.hud
	var texts := []
	var real: Dictionary = hud.real_hud_prims()
	for layer in ["field", "outer"]:
		for p in real.get(layer, []):
			if p.k == "text":
				texts.append(String(p.text))
	var rd: Dictionary = tv.cockpit.radar
	var lk: Dictionary = rd.get("lock", {})
	var names := []
	for i in 9:
		names.append(w.stores.name_of(i))
	var inp: Dictionary = hud._real_in
	var sk = w.get("seeker")
	print(
		(
			"GUIDE_INFO %s seeker_lock=%s shoot=%s"
			% [name, sk.lock if sk != null else "-", tv.cockpit.weapons.get("shoot", "-")]
		)
	)
	print(
		(
			"GUIDE_INFO %s texts=%s lock_m=%s closure=%s dlz=%s stores=%s points=%s"
			% [
				name,
				texts,
				lk.get("dist", "-"),
				rd.get("closure", "-"),
				rd.get("dlz", []),
				names,
				[inp.get("fpm"), inp.get("aoa"), inp.get("horizon"), inp.get("gun_cross"), inp.get("px_per_deg")]
			]
		)
	)
	var wi: Dictionary = inp.get("weapons", {})
	if wi.get("delay") != null:
		print("GUIDE_INFO %s delay ttg=%s at=%s designated=%s" % [name, wi.delay, wi.delay_at, wi.designated])


## An annotation's anchor in viewport pixels as a Rect2 (a text's box, a point's empty one; null: unresolved).
func _anchor(a: Dictionary, rect: Rect2i) -> Variant:
	if a.has("px"):
		return Rect2(Vector2(rect.position) + Vector2(a.px[0], a.px[1]) * Vector2(rect.size), Vector2.ZERO)
	var hud = tv.cockpit.hud
	var sym := String(a.get("sym", ""))
	var real: Dictionary = hud.real_hud_prims()
	var inp: Dictionary = hud._real_in
	var ci: CanvasItem = hud
	var p = null
	var half := Vector2.ZERO
	var box := Rect2()
	var found := false
	if sym.begins_with("text:"):
		var re := RegEx.create_from_string(sym.substr(5))
		var nth := int(a.get("nth", 1))
		for layer in ["field", "outer"]:
			for q in real.get(layer, []):
				if not found and q.k == "text" and re.search(String(q.text)) != null:
					nth -= 1
					if nth > 0:
						continue
					# The box the HUD draws the text in (hud.gd prim_text_box: the font's own width and cap height).
					ci = hud if layer == "field" else hud.outer
					box = hud.prim_text_box(q)
					found = true
	elif sym.begins_with("circle:"):
		# The N-th largest HUD circle (1 the largest), at its edge `edge`° clockwise from 12 o'clock.
		var cs: Array = []
		for layer in ["field", "outer"]:
			for q in real.get(layer, []):
				if q.k in ["circle", "arc"]:
					cs.append(q)
					q["layer"] = layer
		cs.sort_custom(func(x, y): return float(x.r) > float(y.r))
		var k := int(sym.substr(7)) - 1
		if k >= 0 and k < cs.size():
			var ang := deg_to_rad(float(a.get("edge", 270.0)))
			p = Vector2(cs[k].c) + Vector2(sin(ang), -cos(ang)) * float(cs[k].r)
			ci = hud if cs[k].layer == "field" else hud.outer
	else:
		match sym:
			"fpm", "gun_cross", "boresight", "horizon", "ils":
				p = inp.get(sym)
			"target", "steerpoint":
				p = inp.get(sym, {}).get("at")
			"seeker", "pipper", "lcos", "steering", "delay_at":
				p = inp.get("weapons", {}).get(sym)
			"gps_at":
				p = inp.get("weapons", {}).get("gps", {}).get("at")
	if box.has_area():
		var xf: Transform2D = ci.get_global_transform_with_canvas()
		if not a.has("d"):
			return Rect2(xf * box.position, xf.basis_xform(box.size))
		p = (box.get_center() - hud._c) / hud._s
	if p == null:
		return null
	if a.has("d"):  # a spot beside the symbol: a point
		p = Vector2(p) + Vector2(a.d[0], a.d[1])
		half = Vector2.ZERO
	var c: Vector2 = ci.get_global_transform_with_canvas() * hud._pt(p)
	var e: Vector2 = half * hud._s
	return Rect2(c - e, 2.0 * e)


func _draw_annotations(ov: Control, anns: Array, rect: Rect2i) -> void:
	_ann_errors.clear()
	if _ann_font == null:
		_ann_font = SystemFont.new()
		_ann_font.font_names = PackedStringArray(["Helvetica Neue", "Helvetica", "Arial", "DejaVu Sans"])
		_ann_font.font_weight = 700
	var u := float(mini(rect.size.x, rect.size.y))
	var r := 0.028 * u
	var lw := maxf(2.0, 0.0045 * u)
	var box := Rect2(rect)
	for a in anns:
		var anchor = _anchor(a, rect)
		if anchor == null:
			_ann_errors.append("callout %s: no %s on the HUD" % [str(int(a.get("n", 0))), a.get("sym", a.get("px"))])
			continue
		var centre: Vector2 = anchor.get_center()
		if OS.get_environment("GUIDE_DEBUG") != "":
			ov.draw_rect(anchor.grow(1.0), Color.RED, false, 1.0)
			ov.draw_circle(centre, 2.0, Color.RED)
		if not box.has_point(centre):
			_ann_errors.append("callout %s: %s outside the crop" % [int(a.get("n", 0)), centre])
		var off: Array = a.get("off", [0.08, -0.08])
		var at: Vector2 = centre + Vector2(off[0], off[1]) * u
		if a.has("label_at"):
			at = Vector2(rect.position) + Vector2(a.label_at[0], a.label_at[1]) * Vector2(rect.size)
		# The arrow ends on the anchor's box (a text's edge facing the marker), a little short of it.
		var tip: Vector2 = centre + (at - centre).clamp(-anchor.size / 2.0, anchor.size / 2.0)
		tip += (at - tip).normalized() * lw * 1.5
		if not box.grow(-r).has_point(at):
			_ann_errors.append("callout %s: marker outside the crop" % int(a.get("n", 0)))
		var d: Vector2 = tip - at
		if d.length() > r * 1.6:
			var dir := d.normalized()
			var head := r * 0.7
			var end: Vector2 = tip
			var base := end - dir * head
			var side := dir.orthogonal() * head * 0.5
			ov.draw_line(at, base, ANN_DARK, lw * 2.6, true)
			ov.draw_colored_polygon(
				PackedVector2Array([end + dir * lw, base + side * 1.5 - dir * lw, base - side * 1.5 - dir * lw]),
				ANN_DARK
			)
			ov.draw_line(at, base, ANN_FILL, lw, true)
			ov.draw_colored_polygon(PackedVector2Array([end, base + side, base - side]), ANN_FILL)
		ov.draw_circle(at, r + lw, ANN_DARK, true, -1.0, true)
		ov.draw_circle(at, r, ANN_FILL, true, -1.0, true)
		var label := str(int(a.n)) if a.get("n") is float else str(a.get("n", ""))
		var fs := int(r * 1.25)
		var sz := _ann_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		ov.draw_string(
			_ann_font,
			at + Vector2(-sz.x / 2.0, _ann_font.get_ascent(fs) * 0.36),
			label,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			fs,
			ANN_DARK
		)


class CamPin:
	extends Node
	var place: Callable

	func _process(_d: float) -> void:
		place.call()
