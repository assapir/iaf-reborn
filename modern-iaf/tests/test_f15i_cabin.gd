# The Ra'am's lights, cabin and handles (docs/f15i.md §4.1), headless, at night on its Scramble air start: every control
# worked by the mouse on the 3D cockpit and its effect read; the cursor keys on the designated point; BCN.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_cabin.gd --log-file <temp>
extends "res://tests/test_mvp.gd"

var tv: Node
var c: Control
var c3d: Node
var w


func run() -> void:
	await require_data()
	var s := settings()
	s.sim_jet = "f15i"
	s.invulnerable = true
	s.mpd_frame = true
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": 1320, "start": "air"}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's night Scramble")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	await fly(tv, 2.0)
	c = tv.cockpit
	c3d = tv.cockpit_3d
	w = tv.weapons
	check(c.night and c.power == 2 and c3d != null, "the 3D cockpit at night, powered")
	if c3d != null:
		await _exterior()
		await _interior()
		await _cursor_and_beacon()
		await _vent_and_canopy()
	s.mpd_frame = false


## Clicks `node` until its control reads `want` (at most `most` times).
func _turn_to(node: String, prop: String, want: float, most := 12) -> void:
	for k in most:
		if is_equal_approx(float(c3d.switches.get(prop, c3d.meta.controls[node].get("modelled", 0.0))), want):
			return
		await _click_control(tv, node)
		await frames(3)
	check(false, "%s did not reach %s: %s" % [node, want, c3d.switches.get(prop)])


func _node(name: String) -> Node3D:
	return tv.aircraft.root_frame.get_node_or_null(name) as Node3D


func _exterior() -> void:
	await _turn_to("EXT_LIGHTS", "f35i/lights/master", 6.0)
	await _turn_to("LT_ANTI_COLL", "f15i/console/lt_anti_coll", 1.0)
	await _turn_to("LT_TAIL_FLOOD", "f15i/console/lt_tail_flood", 2.0)
	for k in 3:
		await _click_control(tv, "LT_FORMATION", true, MOUSE_BUTTON_WHEEL_UP)
	await fly(tv, 0.5)
	var nav := _node("NavLights")
	var steady := true
	for k in 20:
		await fly(tv, 0.1)
		steady = steady and nav.visible
	check(steady and float(c3d.ext_lights().wing) == 1.0, "anti-collision on: the position lights steady and bright")
	await _turn_to("LT_ANTI_COLL", "f15i/console/lt_anti_coll", 0.0)
	await _turn_to("EXT_LIGHTS", "f35i/lights/master", 7.0)
	var blinks := 0
	for k in 40:
		await fly(tv, 0.1)
		blinks |= 1 if nav.visible else 2
	check(blinks == 3, "FLASH: the position lights flash")
	await _turn_to("EXT_LIGHTS", "f35i/lights/master", 0.0)
	await fly(tv, 0.3)
	check(not nav.visible, "OFF: the position lights dark")
	await _turn_to("EXT_LIGHTS", "f35i/lights/master", 6.0)
	await _turn_to("LT_ANTI_COLL", "f15i/console/lt_anti_coll", 1.0)
	var form := _node("Panel_formation")
	check(form != null and form.visible, "the formation lights")
	var lit: PackedVector3Array = (form as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check(lit.size() == 6 * 8 * 6, "six strips, each whole on the skin: %d vertices" % lit.size())
	var seen := 0
	for k in 40:
		await fly(tv, 0.1)
		var a := _node("Panel_anti_collision")
		seen |= 1 if a != null and a.visible else 2
	check(seen == 3, "the anti-collision lights flash")
	var floods: Array = tv.aircraft.root_frame.find_children("TailFlood*", "SpotLight3D", false, false)
	check(floods.size() == 2 and floods.all(func(l): return l.visible), "the tail floods")
	var aims: Array = settings().airframe(110).exterior_lights.tail_flood
	for i in 2:  # each beam runs from its lamp to its fin in the jet's own frame, whatever the jet's attitude
		var want := (_v3(aims[i][1]) - _v3(aims[i][0])).normalized()
		check((-floods[i].basis.z).dot(want) > 0.999, "tail flood %d lights its fin: %s" % [i, -floods[i].basis.z])
	var bright: float = floods[0].light_energy
	await _turn_to("LT_TAIL_FLOOD", "f15i/console/lt_tail_flood", 1.0)
	await fly(tv, 0.2)
	check(floods[0].light_energy < bright, "DIM is dimmer than BRT")


func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _energy(name: String) -> float:
	var mi := c3d.find_child(name, true, false) as MeshInstance3D
	return (mi.material_override as StandardMaterial3D).emission_energy_multiplier


func _interior() -> void:
	var mpd := _energy("MPD_L")
	await _turn_to("LT_DISPLAY", "f15i/console/lt_display", 0.0)
	await fly(tv, 0.3)
	check(
		is_equal_approx(_energy("MPD_L"), mpd * 0.5),
		"DISPLAY NIGHT halves the displays: %s %s" % [mpd, _energy("MPD_L")]
	)
	await _turn_to("LT_DISPLAY", "f15i/console/lt_display", 1.0)
	var ufc := _energy("UFC_LCD")
	await _click_control(tv, "LT_UFC", true, MOUSE_BUTTON_WHEEL_UP)
	await fly(tv, 0.3)
	check(not is_equal_approx(_energy("UFC_LCD"), ufc), "the UFC light: %s %s" % [ufc, _energy("UFC_LCD")])
	for k in 4:
		await _click_control(tv, "LT_CHART", true, MOUSE_BUTTON_WHEEL_UP)
	await _turn_to("LT_STBY_COMP", "f15i/console/lt_stby_comp", 1.0)
	await fly(tv, 0.3)
	check(c3d._chart != null and c3d._chart.visible and c3d._chart.light_energy > 0.0, "the chart light")
	var cl: Dictionary = settings().airframe(tv.player.type).chart_light
	var aim := Vector3(cl.aim[0] - cl.at[0], cl.aim[1] - cl.at[1], cl.aim[2] - cl.at[2]).normalized()
	check((-c3d._chart.transform.basis.z).dot(aim) > 0.999, "the chart light shines on its aim")
	check(c3d._compass != null and c3d._compass.visible, "the standby compass's light")


func _cursor_and_beacon() -> void:
	w.select_ag()
	c.on_radar_event.call(0x2b)
	await fly(tv, 3.0)
	var at = w.spi()
	check(at != null and c.soi_format() == "", "A/G, the HUD commanded")
	w.eo_pan(100, 0)
	await fly(tv, 1.0)
	w.eo_pan(0, 0)
	check(w.radar.designated and w.radar.desig.distance_to(at) > 100.0, "the cursor keys move the designated point")
	var kept: Vector3 = w.radar.desig
	await fly(tv, 0.5)
	check(w.radar.desig.distance_to(kept) < 1.0, "the keys let go: it stays")
	c.mpd.show(0, "TSD")
	await frames(3)
	c.dms(4)
	c.dms(2)
	check(c.soi_format() == "TSD", "the TSD commanded: %s" % c.soi_format())
	w.eo_pan(-100, 0)
	await fly(tv, 0.5)
	w.eo_pan(0, 0)
	check(w.radar.desig.distance_to(kept) > 100.0, "the TSD's cursor moves the designated point")
	w.nav_key(0)  # off the visual delivery, which ranges in AGR; then the radar's own A-G map
	if int(w.radar.real.get("ag", {}).size()) == 0:
		c.on_radar_event.call(0x2b)
	await fly(tv, 3.0)
	c.mpd.show(0, "AG_RDR")
	await frames(3)
	c.mfds[0].press(9)
	await fly(tv, 0.3)
	check(c.mfds[0].f15._fmt("AG_RDR").beacon, "PB9: the beacon mode")
	check(c.ufc.beacons().size() > 0, "the beacons to reply")
	await fly(tv, 0.5)
	var drawn: Dictionary = c.mfds[0].f15.shown.get("ag", {})
	check(int(drawn.get("beacons", 0)) > 0, "a beacon's reply drawn: %s" % drawn)


func _vent_and_canopy() -> void:
	check(tv.flight.switch("emer_vent") == 0, "the vent handle in")
	await _click_control(tv, "EMER_VENT")
	await fly(tv, 3.0)
	var s: Dictionary = tv.flight.f15_systems()
	check(tv.flight.switch("emer_vent") == 1 and not bool(s.ecs_air), "pulled: the ECS air off")
	c3d.fog_shown = 0.8
	await fly(tv, 0.3)
	var pane := c3d.find_child("WindshieldFog", true, false) as Node3D
	check(pane != null and pane.visible, "the windshield's fog drawn")
	c3d.fog_shown = -1.0
	await _click_control(tv, "CANOPY_JETT")
	await fly(tv, 4.0)
	check(tv.flight.switch("canopy_jett") == 1 and tv.aircraft.canopy_gone, "the canopy gone")
	var frame := c3d.find_child("canopy_frame", true, false) as Node3D
	check(frame == null or not frame.visible, "its frame gone from the cockpit")
	var glass: Array = tv.aircraft.parts.values().filter(func(p): return p.id in [0x16, 0x17])
	check(not glass.is_empty() and glass.all(func(p): return not p.node.visible), "the canopy gone from outside")
