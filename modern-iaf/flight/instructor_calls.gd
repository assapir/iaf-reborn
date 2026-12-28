# The instructor's calls in a lesson's flight (modern-iaf/docs/training.md §17): IafCalls (crates/iaf-tools calls.rs)
# decides from the flight's state which of the lesson's calls (its `calls` in data/training/lessons/<phase>.json)
# come now; each line plays on the radio's speech queue (after any call already playing; the F-16s' intercom clip
# without key clicks) with its subtitle in the screen's language, shown while its clip plays (radio.gd cue_subtitle).
extends Node

## A call said (its id in the lesson file): the demonstration starts on "my_controls" (training.md §18.2.3).
signal said(call: String)

## The state is read this often, s.
const EVERY_S := 0.2
## The quiet after an English intercom line, as the WSO's calls take it (sound.md §5.4).
const GAP := preload("wso.gd").GAP

var sim: Node  # sim_flight.gd
var host: Node  # terrain_view.gd
var calls: RefCounted = ClassDB.instantiate("IafCalls")
## The calls said, by id, in order (tests).
var done: Array[String] = []
## Each line said, its English and Hebrew, in order (tests).
var lines: Array = []
var _t := 0.0
## By call id: the clip of its last line while it waits its turn or plays, then the sim time it ended.
var _heard := {}


## Lesson `lesson` in jet `jet` from runway end `runway` ("": the base's main end); `startup_known`: no start-up calls.
## "" when it runs, else the error (and nothing is said).
func _init(s: Node, lesson: String, jet: String, runway: String, startup_known: bool) -> void:
	sim = s
	host = s.host
	var err := String(calls.open(lesson, jet, Settings.disk_path("res://data/airbases"), runway, startup_known))
	if err != "":
		push_warning("instructor: %s" % err)
		calls = null


func _process(delta: float) -> void:
	_t += delta
	if _t >= EVERY_S:
		poll()


## The flight's state read now and its calls said (sim_flight.gd _finish: the call the lesson's end brings, said before
## the pass's pause).
func poll() -> void:
	if calls == null or host.flight == null:
		return
	_t = 0.0
	var st: Dictionary = host.flight.state()
	var o: Vector2 = host.terrain.world_origin
	var p: Vector3 = host.rig.position
	var ins: Array = host.flight.ins_status()
	var fl: Dictionary = host.ai.flight_facts() if host.get("ai") != null else {}
	tick(
		{
			"on_ground": bool(st.on_ground),
			"x": o.x + p.x,
			"y": o.y - p.z,
			"alt_ft": float(st.alt_ft),
			"speed_kt": float(st.speed_kt),
			"heading": float(st.heading),
			"roll": float(st.roll),
			"vs_fpm": float(st.vs_fpm),
			"rpm": float(st.rpm) * 100.0,
			"ins_aligned": bool(ins[2]) and bool(st.get("avionics", false)),
			"engine_on": bool(st.get("engine_on", false)),
			"power": int(st.get("power", 2)),
			"items": PackedStringArray(sim.card.done.keys()),
			"answers": sim.answers,
			"hot": host.start_engine_on and not host.start_airborne,
			"called": sim.called,
			"aoa": float(st.get("aoa", 0.0)),
			"g": float(st.get("g", 1.0)),
			"failures": _failures(),
			"in_slot": bool(fl.get("in_slot", false)),
			"flight_joined": bool(fl.get("joined", false)),
			"flight_landed": bool(fl.get("landed", false)),
			"lead_orders": PackedStringArray(fl.get("orders", [])),
			"tanker": host.tanker.player_events if host.get("tanker") != null else PackedStringArray(),
			"route": _route(),
			"fight": _fight(),
			"kills": _kills(),
		}
	)


## The flight's failures on (training.md §15), by id: the engine fire only while it burns.
func _failures() -> PackedStringArray:
	if not host.flight.has_method("failures"):
		return PackedStringArray()
	var d: Dictionary = host.flight.failures()
	var out := PackedStringArray(d.get("active", PackedStringArray()))
	if not bool(d.get("fire", false)):
		out.erase("engine_fire")
	return out


## The route's steerpoints in the engine frame (terrain_view.gd `route`: each waypoint's `world`).
func _route() -> PackedVector2Array:
	var out := PackedVector2Array()
	for w in host.get("route") if host.get("route") != null else []:
		out.append(Vector2(w.world.x, w.world.y))
	return out


## The lesson's aggressor round (shared/ai/aggressor.gd): 0 none yet, 1 on, 2 over.
func _fight() -> int:
	var a: Node = host.get_node_or_null("Aggressor")
	if a == null:
		return 0
	return 2 if a.done() else 1


## The player's kills so far: aircraft the player destroyed (drones), and the aggressor by simulated shots.
func _kills() -> int:
	var n := 0
	var rt = host.get("runtime")
	if rt != null:
		for e in rt.entities.values():
			if int(e.get("state", 0)) >= 3 and bool(e.get("airborne_class", false)) and host.enemy_of_player(e):
				n += int(bool(e.get("killer", {}).get("player", false)))
	var a: Node = host.get_node_or_null("Aggressor")
	if a != null:
		n += a.kills.filter(func(k): return int(k[0]) == 0).size()
	return n


## The time since each call said was heard out, s, by id; -1 while it waits its turn or plays.
func heard() -> Dictionary:
	var out := {}
	for id in _heard:
		out[id] = host._sim_time - _heard[id] if _heard[id] is float else -1.0
	return out


func _on_heard(id: String, clip: Node) -> void:
	if _heard[id] is Node and _heard[id] == clip:  # not a call said again meanwhile
		_heard[id] = host._sim_time


## One frame of the flight (`now`: IafCalls.tick's): says the lines that come now; their calls' ids, one a line.
func tick(now: Dictionary) -> Array:
	var out: Array = []
	for s in calls.tick(now):
		out.append(String(s.call))
		var en := String(s.en)
		# The Hebrew to the pilot's gender (the Pilot screen's voice; calls.rs line_he), as the clip (sound_table hebrew).
		var he := String(s.he_f if Settings.radio_voice() == 1 else s.he)
		host.radio.bilingual(en, he)
		lines.append([en, he])
		# The English intercom clips end on their last word (Hebrew and radio ones end in quiet): the gap, in the same
		# line, so an urgent call does not cut in before it.
		var gap := Settings.language != "he" and String(s.file).begins_with("ins_")
		var snd = host.get("sounds")
		if snd != null:
			snd.phrase_group(true)
		var clip: Node = host.radio.play_intercom(String(s.file))
		if gap:
			host.radio.play_wav(GAP)
		if snd != null:
			snd.phrase_group(false)
		_heard[String(s.call)] = host._sim_time if clip == null else clip
		if clip != null:
			clip.tree_exiting.connect(_on_heard.bind(String(s.call), clip))
		host.radio.cue_subtitle(he if Settings.language == "he" else en, [clip])
		if done.is_empty() or done[-1] != String(s.call):
			done.append(String(s.call))
			said.emit(String(s.call))
	return out
