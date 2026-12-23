# Every base's arresting cables (data/airbases/<icao>.json `arresting_gear`, compiled into airbases.json): as many as
# the IAF's chart draws, each square across its runway at the file's distance, and each stops the F-15I that rolls over
# it at 120 kt with the hook down, while the same roll with the hook up goes on. Each is drawn on the runway along its
# whole width: no part of it is under the ground or more than CLEAR_MAX above it.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_cables.gd --log-file <temp>
extends "res://tests/test_runway_grade.gd"

## ICAO code -> its cables on the chart.
const CABLES := {"LLRM": 8, "LLHB": 8, "LLNV": 9, "LLRD": 11, "LLEK": 12}
const CLEAR_MAX := 0.06  # m from the ground to the cable's underside (base_furniture.gd: 3.4 cm)
const START_M := 100.0  # the roll starts this far before the cable
const KT := 120.0
const RUNOUT_M := 290.0  # gear.rs ARREST_RUNOUT_M
const STANDS_M := 15.0  # the jet's middle past its hook (gear.rs HOOK_ARM_M), the idle thrust's few metres

var origin := Vector2.ZERO  # the scene's origin (engine metres) for height_at


func run() -> void:
	await require_data()
	settings().set_jet("f15i")
	terrain_gd = load("res://shared/terrain/terrain.gd")
	meta = settings().load_json(settings().converted(settings().theatre_dir()).path_join("meta.json"))
	var bases: Array = load("res://shared/terrain/airbases.gd").bases()
	for icao: String in CABLES:
		var found: Array = bases.filter(func(b): return b.get("icao", "") == icao)
		check(found.size() == 1, "%s is compiled" % icao)
		if found.is_empty():
			continue
		var n := 0
		var missed := []
		var clear := Vector2(INF, -INF)  # the cables' undersides over the ground: the least, the most (m)
		var gear := {}  # the runway's designator -> its file's rows, in the compiled order
		for r: Dictionary in settings().load_json("res://data/airbases/%s.json" % icao.to_lower()).runways:
			gear[r.designator] = r.get("arresting_gear", [])
		for r: Dictionary in found[0].runways:
			var rows: Array = gear["/".join(r.designators)]
			check(rows.size() == r.get("cables", []).size(), "%s %s: the file's cables" % [icao, r.designators])
			var a := deg_to_rad(float(r.heading))
			var along := Vector2(sin(a), cos(a))  # east, north
			for i in r.get("cables", []).size():
				var c: Array = r.cables[i]
				n += 1
				var p := Vector2(c[0][0], c[0][1])
				var q := Vector2(c[1][0], c[1][1])
				var over := _clearance(c)
				clear = Vector2(minf(clear.x, over.x), maxf(clear.y, over.y))
				var square := absf(along.dot((q - p).normalized())) < 0.01
				# From the row's end toward the other end (negative: on the stopway before it).
				var k: int = r.designators.find(rows[i].from)
				var from := Vector2(r.ends[k][0], r.ends[k][1])
				var m := ((p + q) / 2.0 - from).dot(along if k == 0 else -along)
				var placed := absf(m - float(rows[i].m)) < 1.0
				var past := _roll(p - (p + q) / 2.0, along, true)
				if not (square and placed and past > 0.0 and past < RUNOUT_M + STANDS_M):
					missed.append([r.designators, rows[i], m, past])
		check(n == CABLES[icao], "%s: %d cables" % [icao, n])
		check(missed.is_empty(), "%s: the hook catches each cable %s" % [icao, missed])
		check(
			clear.x > 0.0 and clear.y < CLEAR_MAX,
			"%s: every cable lies on the runway, %.1f to %.1f cm over it" % [icao, clear.x * 100.0, clear.y * 100.0]
		)
	var free := _roll(Vector2(20, 0), Vector2(0, 1), false)
	check(free > RUNOUT_M + 50.0, "the hook up: rolls on (%.0f m)" % free)


## The ground under a scene point about `origin`, as terrain.gd answers it to base_furniture.gd.
func height_at(p: Vector3) -> Variant:
	return _h(origin + Vector2(p.x, -p.z))


## The least and the most the underside of the cable between `ends`, as drawn, is over the ground (m), sampled every
## 0.1 m or closer; -INF if its pieces leave a gap or stop short of an end.
func _clearance(ends: Array) -> Vector2:
	origin = Vector2(ends[0][0], ends[0][1]).round()
	var furniture: GDScript = load("res://shared/terrain/base_furniture.gd")
	var low: float = furniture.CABLE_UP - furniture.CABLE_D / 2.0
	var out := Vector2(INF, -INF)
	var at := Vector2(ends[0][0] - origin.x, ends[0][1] - origin.y)  # where the piece before ended (east, north)
	for t: Transform3D in furniture.cable_pieces(ends, origin, self):
		var from := t * Vector3(-0.5, 0, 0)
		if at.distance_to(Vector2(from.x, -from.z)) > 0.01:
			return Vector2(-INF, INF)
		var to := t * Vector3(0.5, 0, 0)
		at = Vector2(to.x, -to.z)
		for i in 21:
			for z: float in [-furniture.CABLE_D / 2.0, furniture.CABLE_D / 2.0]:
				var p := t * Vector3(i / 20.0 - 0.5, low, z)
				var over: float = p.y - height_at(p)
				out = Vector2(minf(out.x, over), maxf(out.y, over))
	var end := Vector2(ends[1][0] - origin.x, ends[1][1] - origin.y)
	return out if at.distance_to(end) < 0.01 else Vector2(-INF, INF)


## The F-15I run up to KT along `along` (east, north), then rolling at idle over a cable START_M ahead whose half is
## `half`: how far past the cable it stands (m), INF if it still rolls 40 s after.
func _roll(half: Vector2, along: Vector2, hook: bool) -> float:
	var s := settings()
	var flight: RefCounted = ClassDB.instantiate("IafFlight")
	var err: String = flight.start(
		s.own_dir(),
		s.fm_section(110),
		Vector3.ZERO,
		Vector3(0.0, 0.0, rad_to_deg(along.angle_to(Vector2.DOWN))),
		Vector3.ZERO,
		{"engine_on": true, "f15_variant": s.f15_variant, "sixdof_data": s.sixdof_data()}
	)
	if err != "":
		check(false, "the F-15I starts: " + err)
		return -INF
	flight.set_ground_height(0.0)
	flight.set_switch("parking_brake", 0)
	flight.set_switch("hook", int(hook))
	flight.set_controls(Vector2.ZERO, 0.0, 1.0, 0.0, true, false)
	for i in 60 * 60:
		if flight.state().speed_kt >= KT:
			break
		flight.step(1.0 / 60.0)
	flight.set_controls(Vector2.ZERO, 0.0, 0.0, 0.0, true, false)
	var at: Vector3 = flight.state().position
	var mid := Vector2(at.x, -at.z) + along * START_M
	flight.set_cables(PackedFloat64Array([mid.x - half.x, mid.y - half.y, mid.x + half.x, mid.y + half.y]))
	for i in 40 * 60:
		flight.step(1.0 / 60.0)
	if flight.state().speed_kt > 2.0:
		return INF
	at = flight.state().position
	return (Vector2(at.x, -at.z) - mid).dot(along)
