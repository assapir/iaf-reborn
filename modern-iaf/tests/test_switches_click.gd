# The checklist's switches by the mouse (the switches audit's M1, modern-iaf/docs/cockpit.md §5.2): in each jet's cold
# start-up flight every switch the notebook's start-up, taxi / take-off and landing pages name is a clickable part of
# the 3D cockpit, lights under the pointer and sends its key's command on a click (recorded, not run: the order of the
# steps is test_mvp.gd's); the throttle and the stick take no mouse (the user, 2026-11-15): neither is a control, the
# pointer on them finds none.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_switches_click.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const MISSIONS := "converted/modern-iaf/missions"
## airframe id -> [its start-up mission (the Ra'am's: its engine-start lesson's), [node, its command on a click (empty:
## a switch that only moves; a list of commands: all of them in order)]...]; an F-16 power switch (AVIONIC POWER, SNSR
## PWR) its own (219, p1 1: on from the cold jet's OFF, p2 its index), a guarded switch once its cover is lifted.
const JETS := {
	"f16i": ["ramon_startup", F16],
	"f16": ["ramat_david_startup", F16],
	"f35i":
	[
		"nevatim_startup",
		[
			["BATT", [210, 1, 0]],  # OFF to ON (its system row: p1 1 on)
			["IPP", [211, 0, 0]],
			["ENG", []],  # OFF to MOTOR: the switch moves only (NORM sends [212, 1, 0])
			["START", []],
			["CANOPY", [215, 0, 0]],
			["gear_handle", [14, 0, 0]],
		]
	],
	"f15i":
	[
		"f15i_ground_engine",
		[
			["GEN_L", [320, 6, 1]],  # OFF to ON: its generator (command 320, cockpit3d_controls.gd TWIN_SWITCHES)
			["GEN_R", [320, 7, 1]],
			# guarded: the guard up, then the switch: ON (the cold jet's, the TO's interior check) to OFF, its fuel cut
			["ENG_MASTER_L", [320, 2, 0]],
			["ENG_MASTER_R", [320, 3, 0]],
			["JFS", [320, 19, 1]],  # OFF to ON: it arms the JFS and stays ON
			["JFS_HANDLE", [211, 1, 0]],
			["RADAR", [219, 2, 4]],  # a knob, OFF to STBY
			["JTIDS", []],  # OFF to POLL: it moves (no data link on this jet; TO Fig 1-44)
			["RDR_ALT", [219, 1, 5]],  # OFF to ON (then OVERRIDE: TO Fig 1-44)
			["LAND_TAXI", []],  # on the MISC panel (TO FO-2): OFF to TAXI, the light's property only
			["INS", [214, 0, 0]],
			["CANOPY", [215, 0, 0]],
			["gear_handle", [14, 0, 0]],
		]
	],
}
const F16 := [
	["MAIN_PWR", [210, 2, 0]],  # OFF to BATT (p1 2: the in-between position, sim_flight.gd IN_BETWEEN)
	["JFS", [211, 1, 0]],  # OFF to START 2
	["AVIONICS_MMC", [219, 1, 0]],
	["AVIONICS_ST_STA", [219, 1, 1]],
	["AVIONICS_MFD", [219, 1, 2]],
	["AVIONICS_UFC", [219, 1, 3]],
	["FCR", [219, 1, 4]],
	["RDR_ALT", [219, 2, 5]],  # OFF to STBY
	["INS", [214, 0, 0]],
	["GEAR_LEVER", [14, 0, 0]],
	["CANOPY_SWITCH", []],  # held at CLOSE, sprung back: the canopy runs meanwhile (test_canopy_spider.gd), no command
	["CANOPY_SPIDER", [215, 1, 0]],  # the lock lever, up on the cold jet: down
	["SW_PARKING_BRAKE", [270, 0, 0]],  # set on the ground start: off (cockpit.md §5.7)
	["SW_MASTER_FUEL", [270, 1, 0]],  # MASTER to OFF
	["SW_KNOB_ENG_FEED", [270, 2, 2]],  # NORM to AFT
	["FQS_sel-knob", [270, 3, 2]],  # NORM to RSVR
	["drift", [252, 6, 2]],  # NORM to DRIFT C/O (cockpit.md §5.8)
]


## The cockpit's command path recorded: the throttle's commands run (the detent reads the lever), the rest only kept.
class Rec:
	var tv: Node
	var sent := []
	var throttle: float:
		get:
			return float(tv.throttle)
	var sounds: Object:
		get:
			return tv.sounds

	func run(cmd: Array) -> void:
		sent.append(cmd.map(func(x): return int(x)))  # the tables' JSON numbers are floats
		if int(cmd[0]) in [5, 6, 218]:
			tv._press(cmd)


## The sim's own data (./modern-iaf-setup), not the original's install.
func run() -> void:
	await require_data()
	var fly_gd: GDScript = load("res://flight/fly.gd")
	for id in JETS:
		var s := settings()
		var name: String = JETS[id][0]
		var m: Dictionary = s.load_json(s.assets_dir().path_join(MISSIONS).path_join(name + ".json"))
		fly_gd.set_jet(m)
		s.mission_files_override = [{"name": name, "data": m}]
		var tv: Node = await start_mission(int(m.sim.menu_id))
		s.mission_files_override = []
		await frames(5)
		var c3d = tv.cockpit_3d
		check(c3d != null and c3d.clickable != null, "%s: the 3D cockpit's clickable controls" % id)
		if c3d == null or c3d.clickable == null:
			continue
		var own: Callable = c3d.command
		var rec := Rec.new()
		rec.tv = tv
		c3d.command = Callable(rec, "run")
		for sw in JETS[id][1]:
			await _switch(tv, rec, id, sw[0], sw[1])
		await _no_mouse(tv, rec, id)
		if id != "f35i":
			await _knob(tv, rec, id, "INS", 214)
		if id == "f15i":
			c3d.command = own
			await _fire_test(tv)
		tv.views.snap = null


## Switch `node`: found among the clickable controls, lit under the pointer, its click sends `cmd` (a guarded one's
## first click, on its shut cover or on what shows of it, lifts the cover; one with a FlightGear property flips it).
func _switch(tv: Node, rec: Rec, id: String, node: String, cmd: Array) -> void:
	var c3d = tv.cockpit_3d
	var e = c3d.clickable._controls.filter(func(c): return c[0].name == node)
	check(e.size() == 1, "%s: %s is a clickable control" % [id, node])
	if e.is_empty():
		return
	var mi: MeshInstance3D = e[0][0]
	var r: Dictionary = e[0][1]
	var at := _on_part(c3d, mi, await _aim(tv, mi))
	var hit = c3d.clickable.at(at)
	var vp: Viewport = tv.get_viewport()
	var sent: int = rec.sent.size()
	if r.has("guard"):
		var on_it: bool = hit != null and (hit[0] == mi or hit[1].get("prop", "") == r.guard)
		check(on_it, "%s: the pointer at the shut %s finds it or its cover" % [id, node])
		vp.push_input(_click(at, true))
		vp.push_input(_click(at, false))
		await frames(30)
		check(c3d.switches.get(r.guard, 0.0) == 1.0, "%s: a click lifts the cover of %s" % [id, node])
		check(rec.sent.size() == sent, "%s: the cover's click throws no switch" % id)
		at = _on_part(c3d, mi, await _aim(tv, mi))
		hit = c3d.clickable.at(at)
	check(hit != null and hit[0] == mi, "%s: the pointer at %s finds %s" % [id, node, hit[0].name if hit else null])
	var hover := InputEventMouseMotion.new()
	hover.position = at
	vp.push_input(hover)
	check(mi.material_overlay != null, "%s: %s lights under the pointer" % [id, node])
	var was = c3d.switches.get(r.get("prop", ""), null)
	var n: int = rec.sent.size()
	vp.push_input(_click(at, true))
	vp.push_input(_click(at, false))
	var got: Array = rec.sent.slice(n)
	var want: Array = cmd if cmd.is_empty() or cmd[0] is Array else [cmd]
	check(got == want, "%s: a click on %s sends %s (%s)" % [id, node, want, got])
	if r.get("toggle", false):
		check(c3d.switches.get(r.prop) != was, "%s: %s moved (%s -> %s)" % [id, node, was, c3d.switches.get(r.prop)])
	hover.position = Vector2.ZERO
	vp.push_input(hover)


## The Ra'am's FIRE EXT held at TEST on external power: both fire lights lit and the fire voice warning; let go (it
## springs back to OFF), dark (TO 1F-15E-1 pp. 1-9, 2-7).
func _fire_test(tv: Node) -> void:
	var c3d = tv.cockpit_3d
	tv.flight.set_switch("ext_pwr", 2)
	await frames(2)
	check(tv.cockpit.power >= 1, "f15i: EXT PWR RESET: power")
	var r: Dictionary = c3d.clickable._controls.filter(func(c): return c[0].name == "FIRE_EXT")[0][1]
	var n: int = tv.sounds.played.size()
	c3d.clickable.press(r)
	c3d._process(0.0)
	var both := func() -> bool: return c3d.lamps_lit.get("eng_fire_l", false) and c3d.lamps_lit.get("eng_fire_r", false)
	check(both.call(), "f15i: FIRE EXT at TEST lights the fire lights")
	# The F-15E's own call (TO p. 1-9; the left engine's first, iaf_flight::ows::Call), once any call before it is over.
	var said := func() -> bool: return tv.sounds.played.slice(n).has("VOC_BBETTY/BTY_ENGINE_FIRE_L")
	for i in 600:
		if said.call():
			break
		await frames(1)
	check(said.call(), "f15i: TEST sounds WARNING, ENGINE FIRE LEFT: %s" % [tv.sounds.played.slice(n)])
	c3d.clickable.release()
	c3d._process(0.0)
	check(not c3d.lamps_lit.get("eng_fire_l", true), "f15i: FIRE EXT back at OFF, the fire lights dark")
	# The L ENG FIRE push-light: pressed, the left engine's fuel off (TO 1F-15E-1 p. 1-8A); pressed again, restored.
	var push: Dictionary = c3d.clickable._controls.filter(func(c): return c[0].name == "lamp_eng_fire_0")[0][1]
	for want in [1, 0]:
		c3d.clickable.press(push)
		c3d.clickable.release()
		check(tv.flight.switch("fire_push_l") == want, "f15i: L ENG FIRE pushed: %d" % want)
	# A caution of the jet's own lights MASTER CAUTION until it is pushed.
	tv.flight.set_switch("hook", 1)
	await frames(90)
	c3d._process(0.0)
	check(Array(tv.flight.f15_cautions()).has("HOOK"), "f15i: the hook down: HOOK %s" % tv.flight.f15_cautions())
	check(c3d.lamps_lit.get("master_caution", false), "f15i: HOOK lights MASTER CAUTION")
	c3d.acknowledge()
	c3d._process(0.0)
	check(not c3d.lamps_lit.get("master_caution", true), "f15i: MASTER CAUTION pushed: out")
	tv.flight.set_switch("hook", 0)


## The throttle and the stick take no mouse: neither is a control, and the pointer on them finds none of theirs. On the
## F-16 the MAX POWER switch beside the grip is clickable (the grip's hit area once hid it).
func _no_mouse(tv: Node, rec: Rec, id: String) -> void:
	if id in ["f16i", "f16"]:
		await _switch(tv, rec, id, "SW_MAX_POWER", [])
	var c3d = tv.cockpit_3d
	for node in ["THROTTLE", "throttle", "anim000", "STICK"]:
		var mi: MeshInstance3D = c3d.find_child(node, true, false)
		if mi == null:
			continue
		check(not c3d.clickable._controls.any(func(e): return e[0] == mi), "%s: %s takes no mouse" % [id, node])
		var at := await _aim(tv, mi)
		var hit = c3d.clickable.at(at)
		check(hit == null or hit[0] != mi, "%s: the pointer on %s finds no control" % [id, node])


## A knob by the mouse (the INS knob, cockpit.md §5.2): the wheel up a position on ([cmd, 1, 0]), the wheel down a
## position back ([cmd, -1, 0]), a drag up and down each a position per step, a click a position on ([cmd, 0, 0]).
func _knob(tv: Node, rec: Rec, id: String, node: String, cmd: int) -> void:
	var mi: MeshInstance3D = tv.cockpit_3d.find_child(node, true, false)
	var at := await _aim(tv, mi)
	var vp: Viewport = tv.get_viewport()
	var n: int = rec.sent.size()
	vp.push_input(_wheel(at, MOUSE_BUTTON_WHEEL_UP))
	vp.push_input(_wheel(at, MOUSE_BUTTON_WHEEL_DOWN))
	check(rec.sent.slice(n) == [[cmd, 1, 0], [cmd, -1, 0]], "%s: %s: the wheel a position on and back" % [id, node])
	n = rec.sent.size()
	var px := float(tv.cockpit_3d.clickable._controls.filter(func(c): return c[0] == mi)[0][1].drag_px)
	await _drag(vp, at, int(ceil(2.0 * px / 20.0)), -1.0)
	check(rec.sent.slice(n).count([cmd, 1, 0]) >= 2, "%s: %s: a drag up turns it on %s" % [id, node, rec.sent.slice(n)])
	n = rec.sent.size()
	await _drag(vp, at, int(ceil(2.0 * px / 20.0)), 1.0)
	check(rec.sent.slice(n).count([cmd, -1, 0]) >= 2, "%s: %s: a drag down turns it back" % [id, node])


## A left drag of `steps` × 20 px from `at`, down (way 1) or up (−1).
func _drag(vp: Viewport, at: Vector2, steps: int, way: float) -> void:
	vp.push_input(_click(at, true))
	for i in steps:
		var m := InputEventMouseMotion.new()
		m.position = at + Vector2(0.0, way * 20.0 * (i + 1))
		m.relative = Vector2(0.0, way * 20.0)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		vp.push_input(m)
		await frames(2)
	vp.push_input(_click(at, false))


## Of the part's triangles' centres seen on the screen, the one nearest `at` where the pointer finds `mi`: the hit area
## is the part's own surface, and its box's centre may lie off it (the F-35I's gear handle: a long lever, most of it
## inside the panel); `at` when none.
static func _on_part(c3d: Node, mi: MeshInstance3D, at: Vector2) -> Vector2:
	var cam: Camera3D = c3d.camera
	var f: PackedVector3Array = mi.mesh.get_faces()
	var best := at
	var best_d := INF
	for i in range(0, f.size(), 3):
		var c: Vector3 = mi.global_transform * ((f[i] + f[i + 1] + f[i + 2]) / 3.0)
		if cam.is_position_behind(c):
			continue
		var p := cam.unproject_position(c)
		if p.distance_to(at) < best_d:
			var hit = c3d.clickable.at(p)
			if hit != null and hit[0] == mi:
				best = p
				best_d = p.distance_to(at)
	return best


## The head turned until `mi`'s centre is straight ahead (test_mvp.gd _aim); its place on the screen.
func _aim(tv: Node, mi: MeshInstance3D) -> Vector2:
	var cam: Camera3D = tv.cockpit_3d.camera
	var p := func() -> Vector3: return mi.global_transform * mi.get_aabb().get_center()
	var h := Vector2.ZERO
	for i in 6:
		tv.views.snap = h
		await frames(3)
		var d: Vector3 = cam.global_transform.affine_inverse() * p.call()
		h += Vector2(-atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	tv.views.snap = h
	await frames(3)
	return cam.unproject_position(p.call())


static func _click(at: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.position = at
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	return e


static func _wheel(at: Vector2, button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.position = at
	e.button_index = button
	e.pressed = true
	return e
