# Every jet of Modern IAF draws every part its model has, headless: AircraftModel hides a node the descriptor does not
# list as a part, so a mesh under such a node is a piece missing from the jet (the F-15I's front cockpit and shut gear
# doors were). A node that stays hidden for a reason is in HIDDEN. The F-15I's seats leave with their crew.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_model_parts.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## Node name's start -> why it is hidden without a part.
const HIDDEN := {
	"conformal_tanks": "the F-15C's tanks: shown when the loadout has them (show_conformal_tanks)",
	"Pylon": "the store pylons: shown with a store on their station (player_weapons.gd station_pylon)",
	"Panel_": "the exterior lights: shown by their switches at night (night_lights.gd)",
	"NavLights": "the navigation lights: at night",
	"Strobe": "the strobe: in its flash",
	"Afterburner_": "the flame: lit by its engine's afterburner (_flames checks that it shows)",
}


func run() -> void:
	# Loaded here: a preload compiles it before the Settings autoload exists (-s).
	var AircraftModel: GDScript = load("res://shared/aircraft/aircraft_model.gd")
	var planes: Dictionary = AircraftModel.index()
	# The F-35I is in the repo; the other jets' models are converted data.
	var s := settings()
	if not FileAccess.file_exists(s.converted(s.planes_folder().path_join("aircraft.json"))):
		print("NOTE: no converted jets (./modern-iaf-setup); only the repo's are checked")
		check(planes.has("f35i"), "the repo's jets (%s)" % [planes.keys()])
	else:
		check(planes.has("f16") and planes.has("f35i"), "the jets' folders (%s)" % [planes.keys()])
	for plane: String in planes:
		# The F-16's folder is two jets: the Barak and the Sufa, each its own model.
		for jet: String in ["f16", "f16i"] if plane == "f16" else [plane]:
			settings().set_jet(jet)
			var m: Node3D = AircraftModel.create(plane, int(planes[plane].get("type", -1)), false, 0)
			check(m != null, "%s loads" % jet)
			if m == null:
				continue
			var missing := []
			for n in m.root_frame.get_children():
				if n is Node3D and not n.visible and not m.parts.has(str(n.name)) and _drawn(n) and not _allowed(n):
					missing.append(str(n.name))
			check(missing.is_empty(), "%s: every part of the model is drawn or a part (hidden: %s)" % [jet, missing])
			_flames(m, jet)
			if m.root_frame.get_node_or_null("seat") != null:
				_seats(m, jet)
			m.free()


## Each engine has its flame, at its nozzle: out at military power, lit by the afterburner, out with it damaged.
func _flames(m: Node3D, jet: String) -> void:
	var eng: Dictionary = m.desc.engines
	check(m.flames.size() == int(eng.pairs) and int(eng.pairs) > 0, "%s: a flame an engine" % jet)
	for f: MeshInstance3D in m.flames:
		var side := str(f.name).trim_prefix("Afterburner_")
		var shown := []
		for i: Dictionary in [{}, {"afterburner": 2}, {"afterburner": 2, "ab_damage": [true, true]}]:
			m.update({"rpm": 1.0}.merged(i), 0.05)
			f.rebuild()
			shown.append(f.visible)
		var p: Array = eng[side]
		check(shown == [false, true, false], "%s: the %s flame lit by the afterburner alone (%s)" % [jet, side, shown])
		check(f.nozzle.is_equal_approx(Vector3(p[0], p[1], p[2])), "%s: the %s flame at its nozzle" % [jet, side])
	m.update({"rpm": 0.7}, 0.05)


## The tub, the seats and the crew are drawn; after an ejection the seats are gone with the crew, the tub stays.
func _seats(m: Node3D, jet: String) -> void:
	for ejected: bool in [false, true]:
		m.ejected = ejected
		m.update({"rpm": 0.7}, 0.05)
		for part: String in ["cockpit", "seat", "seatB", "pilot", "pilotB"]:
			var n: Node3D = m.root_frame.get_node_or_null(part)
			if n != null:
				var want := part == "cockpit" or not ejected
				check(n.visible == want, "%s, ejected %s: %s drawn %s" % [jet, ejected, part, want])


func _allowed(n: Node) -> bool:
	return HIDDEN.keys().any(func(start: String) -> bool: return str(n.name).begins_with(start))


## A mesh with triangles at or under `n`.
func _drawn(n: Node) -> bool:
	if n is MeshInstance3D and n.mesh != null and n.mesh.get_surface_count() > 0:
		return true
	return n.get_children().any(_drawn)
