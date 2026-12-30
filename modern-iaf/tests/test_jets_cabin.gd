# The F-16s' and the F-35I's cabin air, oxygen, fog and canopy (modern-iaf/docs/cockpit.md §5.14; the F-15I's:
# test_f15i_cabin.gd), headless, per jet:
# - every start leaves a crew awake and a clear canopy with no switch touched: a cold jet started by its keys, a hot
#   start, an air start, and lessons (the cockpit, the flameout with its airstart, the night circuit);
# - in the air each control, clicked in the 3D cockpit, does what its switch says: the F-16s' regulator, AIR SOURCE,
#   TEMP, DEFOG and CANOPY JETTISON, the F-35I's CABIN PRESS and DEFOG; the F-35I's formation strips;
#   smoke in the cockpit goes out at AIR SOURCE RAM and CABIN PRESS DUMP;
# - a take-off aborted at 180 kt: hot brakes, a wheel on fire and the fire crew (flight-model.md §9.20), each told.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_jets_cabin.gd --log-file <temp> [-- --jet f16i] [-- --only starts|controls|brakes]
extends "res://tests/test_mvp.gd"

const NightLights := preload("res://shared/terrain/night_lights.gd")
const LESSONS := ["ground_cockpit", "pattern_flameout", "pattern_night"]
const REST := {
	"f16": {"oxy_supply": 1, "oxy_100": 0, "oxy_emerg": 1, "air_source": 1, "temp_mode": 0, "defog": 50},
	"f35i": {"cabin_press": 1, "defog": 50},
}

var tv: Node
var c3d: Node


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-cabin-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var args := OS.get_cmdline_user_args()
	var jet := args[args.find("--jet") + 1] if args.has("--jet") else ""
	var only := args[args.find("--only") + 1] if args.has("--only") else ""
	for id: String in ["f16i", "f16", "f35i"]:
		if jet != "" and id != jet:
			continue
		if only in ["", "starts"]:
			await _starts(id)
		if only in ["", "controls"]:
			await _controls(id)
		if only in ["", "brakes"]:
			await _hot_brakes(id)
	Engine.time_scale = 1.0


## A Scramble flight in the jet, started `at` "air", "runway" or "ground".
func _free(id: String, at: String) -> void:
	var s := settings()
	s.sim_jet = "f16d" if id == "f16" else id
	s.invulnerable = true
	var home: Array = {"f16i": ["Ramon", "ramon"], "f16": ["David", "ramat_david"], "f35i": ["Nevatim", "nevatim"]}[id]
	var fc := {"flight": 1, "area": "Hatzerim", "home": home[0], "seed": 7, "start_min": 1320, "start": at}
	var m := sim_mission(home[1] + "_free")
	check(fly_gd.prepare_free(m, fc), "%s: the Scramble (%s)" % [id, at])
	s.free_combat = fc
	Engine.time_scale = 1.0
	tv = await start_mission(m)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}


## The crew breathes, sees out and hears nothing: `s` s flown first.
func _fine(id: String, what: String, s: float, started := true) -> void:
	await fly(tv, s)
	var a: Dictionary = tv.flight.cabin()
	var rest: Dictionary = REST["f35i" if id == "f35i" else "f16"]
	var moved: Array = rest.keys().filter(func(k): return tv.flight.switch(k) != rest[k])
	check(moved.is_empty(), "%s %s: the switches where the checklist leaves them (%s)" % [id, what, moved])
	check(
		not a.is_empty() and a.oxygen and float(a.hypoxia) == 0.0 and float(a.fog) == 0.0 and not a.oxy_low,
		"%s %s: oxygen, no hypoxia, no fog (%s)" % [id, what, a]
	)
	check(not started or float(a.cabin_alt_ft) < 10000.0, "%s %s: cabin at %s ft" % [id, what, a.cabin_alt_ft])
	check(tv.g_effects.hypoxia == 0.0 and String(a.cabin_felt) == "", "%s %s: the view clear" % [id, what])


func _starts(id: String) -> void:
	tv = await _start(JETS[id][1] + "_startup")
	await _fine(id, "cold and dark", 5.0, false)
	check(await _call(tv, "startup") == "ACFT_CLEAR_TO_START", "%s: start-up clearance" % id)
	await _checklist(tv, id == "f35i")
	check(tv.flight.state().engine_on, "%s: started by the keys" % id)
	await _fine(id, "after the cold start", 0.0)  # the lesson is over: its clock stands
	for at in ["ground", "runway", "air"]:
		await _free(id, at)
		check(at == "ground" or tv.flight.state().engine_on, "%s: the engine runs (%s)" % [id, at])
		await _fine(id, "start " + at, 10.0)
	for le: String in LESSONS:
		tv = await _start("%s_%s" % ["f16d" if id == "f16" else id, le], true)
		await _fine(id, "lesson " + le, 5.0)


## Clicks `node` until the flight model's `switch` reads `want`.
func _to(node: String, switch: String, want: int) -> void:
	for k in 8:
		if tv.flight.switch(switch) == want:
			return
		await _click_control(tv, node)
		await frames(2)
	check(tv.flight.switch(switch) == want, "%s at %d, not %d" % [node, tv.flight.switch(switch), want])


func _cabin() -> Dictionary:
	return tv.flight.cabin()


func _controls(id: String) -> void:
	await _free(id, "air")
	await fly(tv, 2.0)
	c3d = tv.cockpit_3d
	check(c3d != null, "%s: the 3D cockpit" % id)
	if id == "f35i":
		await _f35()
	else:
		await _f16(id)


func _wheel(node: String, button: MouseButton, n: int) -> void:
	for k in n:
		await _click_control(tv, node, false, button)


## DEFOG by the wheel, MIN and MAX, and the fog drawn (when it forms: ecs.rs's tests).
func _fog(id: String) -> void:
	await _wheel("DEFOG", MOUSE_BUTTON_WHEEL_DOWN, 6)
	check(tv.flight.switch("defog") == 0, "%s: DEFOG at MIN (%d)" % [id, tv.flight.switch("defog")])
	c3d.fog_shown = 0.8
	await fly(tv, 0.3)
	var pane := c3d.find_child("WindshieldFog", true, false) as Node3D
	check(pane != null and pane.visible, "%s: the canopy's fog drawn" % id)
	c3d.fog_shown = -1.0
	await _wheel("DEFOG", MOUSE_BUTTON_WHEEL_UP, 11)
	await fly(tv, 0.3)
	check(tv.flight.switch("defog") == 100, "%s: DEFOG at MAX" % id)
	check(pane != null and not pane.visible, "%s: a clear canopy" % id)


## Smoke in the cockpit (flight-model.md §9.29): the haze, its own steps' switch that clears it, no light.
func _smoke(id: String, node: String, switch: String, vent: int, rest: int) -> void:
	await _to(node, switch, rest)
	check(tv.addon.start_failure("smoke_oil") == "", "%s: smoke starts" % id)
	await fly(tv, 20.0)
	var pane: Control = tv.g_effects._smoke_pane
	check(pane != null and pane.visible and tv.g_effects.smoke > 0.6, "%s: a haze over the cockpit" % id)
	await _to(node, switch, vent)
	await fly(tv, 18.0)
	check(tv.g_effects.smoke == 0.0 and not pane.visible, "%s: %s clears it" % [id, node])
	check(not tv.addon._failures_now.has("smoke_oil"), "%s: the smoke over for the recording" % id)
	await _to(node, switch, rest)


func _hot_brakes(id: String) -> void:
	await _free(id, "runway")
	tv.flight.set_invulnerable(false)
	await fly(tv, 2.0)
	Engine.time_scale = 2.0
	tv.flight.set_switch("parking_brake", 0)  # a ground start is held by it
	tv.brakes = false
	tv.throttle = 1.0
	await _until(tv, func(): return float(tv.flight.state().speed_kt) > 180.0, 60.0)
	tv.throttle = 0.0
	tv.brakes = true
	await _until(tv, func(): return float(tv.flight.state().speed_kt) < 1.0, 90.0)
	var st: Dictionary = tv.flight.state()
	check(bool(st.on_ground) and not bool(st.crashed), "%s: aborted, stopped" % id)
	check(st.brake_hot.has(true) and tv.addon._hot >= 1, "%s: hot brakes told (%s)" % [id, st.brake_energy])
	await _until(tv, func(): return tv.addon._hot == 2, 30.0)
	check(tv.flight.state().wheel_fire.has(true), "%s: a wheel on fire" % id)
	await _until(tv, func(): return tv.addon._hot < 2, 120.0)
	check(not tv.flight.state().wheel_fire.has(true), "%s: the crew has the fire out" % id)


func _f16(id: String) -> void:
	tv.throttle = 0.7
	tv._command([292, 0, 1])  # the autopilot's PITCH switch up twice: ALT HOLD, the clicks take minutes
	tv._command([292, 0, 1])
	await _to("PBG", "oxy_supply", 2)
	check(_cabin().oxygen, "%s: PBG breathes" % id)
	await _to("PBG", "oxy_supply", 0)
	await fly(tv, 1.0)
	check(not _cabin().oxygen, "%s: the regulator OFF: no oxygen" % id)
	await _to("PBG", "oxy_supply", 1)
	await _to("O2", "oxy_100", 1)
	await _to("O2", "oxy_100", 0)
	await _to("EM-NO-TE", "oxy_emerg", 0)
	await _to("EM-NO-TE", "oxy_emerg", 1)
	await _to("TEMP_knob", "temp_mode", 2)
	await _to("TEMP_knob", "temp_mode", 0)
	await _to("AirSource_knob", "air_source", 2)
	await fly(tv, 60.0)
	check(float(_cabin().cabin_alt_ft) > 10000.0, "%s: DUMP empties the cabin: %s" % [id, _cabin()])
	check(tv.g_effects.hypoxia == 0.0, "%s: on oxygen the thin air does nothing" % id)
	await _to("PBG", "oxy_supply", 0)
	await fly(tv, 20.0)
	check(tv.g_effects.hypoxia > 0.0, "%s: without it hypoxia sets in" % id)
	await _to("PBG", "oxy_supply", 1)
	await fly(tv, 20.0)
	check(tv.g_effects.hypoxia == 0.0, "%s: oxygen brings the pilot back" % id)
	await _to("AirSource_knob", "air_source", 1)
	await _smoke(id, "AirSource_knob", "air_source", 3, 1)
	await _fog(id)
	await _click_control(tv, "CANOPY_JETT")
	await fly(tv, 4.0)
	check(bool(_cabin().canopy_off) and tv.aircraft.canopy_gone, "%s: the canopy jettisoned" % id)
	check(not tv.ejected, "%s: the pilot still in the seat" % id)
	var frame := tv.own_bc.find_child("Canopy", true, false) as Node3D
	check(frame != null and not frame.visible, "%s: its frame gone from the cockpit" % id)
	var glass: Array = tv.aircraft.parts.values().filter(func(p): return p.id in [0x16, 0x17])
	check(not glass.is_empty() and glass.all(func(p): return not p.node.visible), "%s: gone from outside" % id)
	check(bool(c3d.lamps_lit.get("canopy", false)), "%s: the CANOPY light" % id)


func _f35() -> void:
	check(tv.flight.switch("canopy_jett") == -1, "the F-35I: no canopy jettison")
	await _to("CABIN_PRESS", "cabin_press", 0)
	await fly(tv, 60.0)
	check(_cabin().oxygen, "the F-35I: DUMP leaves the oxygen on")
	await _smoke("f35i", "CABIN_PRESS", "cabin_press", 0, 1)
	await fly(tv, 1.0)
	var held := float(_cabin().cabin_alt_ft)
	await _lift_guard(tv, "IPP_EMER_OFF", "IPP_EMER_OFF_GUARD")
	await _click_control(tv, "IPP_EMER_OFF", false)  # springs back: the IPP stays off
	await fly(tv, 60.0)
	check(
		not tv.flight.start_on("starter") and float(_cabin().cabin_alt_ft) > held + 1000.0 and _cabin().oxygen,
		"the F-35I: IPP EMER OFF, the cabin leaks, the backup oxygen (%.0f -> %s)" % [held, _cabin()]
	)
	await _click_control(tv, "IPP")
	await fly(tv, 1.0)
	check(absf(float(_cabin().cabin_alt_ft) - held) < 1000.0, "the F-35I: the IPP on again, the cabin held")
	await _fog("f35i")
	check(c3d.lights_master() == 1, "the F-35I: the Lights Master on")
	await fly(tv, 1.0)
	var form := tv.aircraft.root_frame.get_node_or_null("Panel_formation") as MeshInstance3D
	check(form != null, "the F-35I: its formation strips")
	if form != null:
		var lit: PackedVector3Array = form.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		check(lit.size() == 6 * 8 * 6, "six strips, each whole on the skin: %d vertices" % lit.size())
		# Nothing pokes through: every triangle's corners and edges' middles lie outside the skin and the model's own strip.
		var skin := NightLights._airframe(tv.aircraft.root_frame)
		var under := 0
		for i in range(0, lit.size(), 3):
			for k in 3:
				for p: Vector3 in [lit[i + k], (lit[i + k] + lit[i + (k + 1) % 3]) * 0.5]:
					var side := signf(p.x)
					var x := NightLights._skin_x(skin, side, p.y, p.z)
					if not is_nan(x) and (p.x - x) * side < 0.002:
						under += 1
		check(under == 0, "the strips clear of the skin: %d points under it" % under)
	check(not c3d.ext_lights().anti_coll, "the F-35I: no anti-collision light of ours")
