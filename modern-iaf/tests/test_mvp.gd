# The MVP probe (modern-iaf/docs/plan.md, item F; started by item E3b): the sim's two training missions flown headless
# for each MVP jet (the Sufa at Ramon, the Barak at Ramat David, the F-35I at Nevatim) with scripted inputs, each
# ending in a Pass from the run-time scoring (modern-iaf/docs/training.md §7–§9):
# - start-up: parked cold (no RPM, no power), the throttle starts nothing, the checklist by its keys (the F-16's
#   six steps, the F-35I's four; the Sufa's and the F-35I's by clicks on the 3D cockpit's switches) runs the
#   sequence, the displays come up, the engine idles; a step out of order fails; the recorder's RPM / avionics
#   columns; the debrief record and the pilot log;
# - take-off: the radio menu's three requests answered by the base's tower, a taxi along the base's taxi path
#   (the own iaf.ibx) to the lineup, the roll, the rotation, gear up on the runway heading; the debrief's goals;
# - the afterburner's sound: the light-off's rise and thump, the cut's tail (no mission);
# - a crash (the Sufa's start-up): the mission ends at once in a Fail with the crash first;
# - an ejection (the Sufa's take-off): no sound or radio afterwards, the debrief's reason "ejected", the eject event.
# The front end's part is test_front_end.gd (with `-- --fly` it flies a mission through the screens). Still open for
# item F: the run on a root that holds only the sim's files, macOS and Windows.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_mvp.gd --log-file <temp> [-- --jet f16i] [-- --only startup|takeoff|loadout|shutdown]
#     [-- --repeat 2]  (the jets' flights N times in one process; no ERROR line may show: gltf.gd `ahead`)
extends "res://../tests/godot/base.gd"

const SoundBuses := preload("res://shared/audio/sound_buses.gd")
const Click := preload("res://tests/test_switches_click.gd")
const Baz := preload("res://tests/_f15c_jet.gd")
const MISSIONS := "converted/modern-iaf/missions"
## airframe id -> [the jet, its base's missions' prefix, its iaf.ibx section]
const JETS := {
	"f16i": ["Sufa", "ramon", "Ramon"],
	"f16": ["Barak", "ramat_david", "David"],
	"f35i": ["F-35I", "nevatim", "Nevatim"],
}
## The probe's clock: the sim runs this much faster than the frames (time compression, as the C key).
const TIME_SCALE := 6.0
## The taxi: speed (m/s), slower within TURN_M of a turn; a point is passed within REACH_M; the jet steers to a point
## LOOK_M ahead on the leg (it follows the taxi line: off the pavement fails the mission, training.md §3.0).
const TAXI_MS := 10.0
const TURN_MS := 2.5
const TURN_M := 70.0
const REACH_M := 6.0
const LOOK_M := 12.0
## The take-off: the default rotation speed (kt) per jet (_roll's callers without a technique; the take-off mission
## rotates by _takeoff_technique), the climb's pitch, the rotation's pitch the pull stops at.
const ROTATE_KT := {"f16i": 155.0, "f16": 140.0, "f35i": 160.0}
const CLIMB_PITCH := 15.0
const ROTATE_PITCH := 12.0
## How far ahead (s) the rotation's pull looks at the pitch rate to ease off in time, and over how many degrees below
## the rotation's pitch it eases from full to none (past it, up to half the pull nose down).
const ROTATE_LEAD := 0.4
const ROTATE_EASE_DEG := 4.0
const MIL_THROTTLE := 0.74  # military power (test_card_landing.gd MIL)

var out := ""
## The back stick at the rotation speed (_roll).
var rotate_stick := 0.5
## The take-off's throttle and the rotation speed (_roll; a rotation speed 0: ROTATE_KT's).
var takeoff_throttle := 1.0
var rotate_kt := 0.0
var fly_gd: GDScript


## The sim's own data (./modern-iaf-setup), not the original's install.
func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-mvp-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var args := OS.get_cmdline_user_args()
	var only := args[args.find("--only") + 1] if args.has("--only") else ""
	var jet := args[args.find("--jet") + 1] if args.has("--jet") else ""
	if only == "loadout":  # --only loadout: the flight with a changed loadout alone
		await changed_loadout()
		return
	if only == "shutdown":  # --only shutdown: the throttle to OFF and the restart alone
		await shutdown()
		return
	if only == "clearance":  # --only clearance: each phase without the tower's clearance fails (the Sufa)
		await clearance()
		return
	if only == "no_score":  # --only no_score: a run that cannot be scored ends, failed, on sim time
		await no_score()
		return
	# A jet with no MVP start-up and take-off missions (the Ra'am's: its start-up and take-off are the course's lessons,
	# test_course_lessons.gd --jet f15i) fails here rather than passing on no checks.
	if jet != "" and not JETS.has(jet):
		check(false, "--jet %s: no MVP missions (%s)" % [jet, ", ".join(JETS.keys())])
		return
	var repeat := int(args[args.find("--repeat") + 1]) if args.has("--repeat") else 1
	for i in repeat:  # --repeat N: N runs in one process (the headless model loads, gltf.gd `ahead`)
		for id in JETS:
			if jet != "" and id != jet:
				continue
			if only != "takeoff":
				await startup(id)
			if only != "startup":
				await takeoff(id)
	if only == "" and jet in ["", "f16i"]:
		await ab_sound()
		await core_sound()
		await crash()
		await no_score()
		await eject()
		await wrong_order()
		await shutdown()
		await changed_loadout()
	Engine.time_scale = 1.0


## The flights' records folder goes with the run, passed or failed (base.gd's quit comes through here).
func _quit(code: int) -> void:
	if out.get_file().begins_with("modern-iaf-mvp-"):
		remove_dir(out)
	await super(code)


## Deletes the folder `dir` and everything in it.
func _start(name: String, armed := false) -> Node:
	var s := settings()
	var m: Dictionary = s.load_json(s.assets_dir().path_join(MISSIONS).path_join(name + ".json"))
	fly_gd.set_jet(m)
	s.arm_loadouts = {}
	if armed:
		fly_gd.arm(m, s.load_json("res://data/missions/%s.json" % name))
	s.mission_files_override = [{"name": name, "data": m}]
	Engine.time_scale = 1.0
	var tv: Node = await start_mission(int(m.sim.menu_id))
	s.mission_files_override = []
	tv.addon.out_dir = out
	Engine.time_scale = TIME_SCALE
	return tv


## A flight carrying a changed loadout (front-end.md §10): the Sufa's take-off with the pilot's stored loadout (fly.gd
## arm), MK-84s on 3 / 7 for their AIM-9Ms and three Mk 82 on a TER on 4 / 6 for the tanks: the pylons, the stores'
## mass, no tanks' fuel, the bombs' models on the jet, the gun's rounds the record's.
func changed_loadout() -> void:
	var s := settings()
	var db: String = s.records_db()
	var unit := ProjectSettings.globalize_path("res://data/db/units/f16i.json")
	var lo: String = IafBriefing.put(unit, IafBriefing.put(unit, "", 3, "mk-84", true), 4, "mk-82", true)
	IafPilotLog.set_loadout(db, s.pilot(), "f16i", lo)
	var tv := await _start("ramon_takeoff", true)
	IafPilotLog.set_loadout(db, s.pilot(), "f16i", "")
	s.arm_loadouts = {}
	var st = tv.weapons.stores
	var c: Dictionary = st.station(2)
	check(
		not c.is_empty() and int(c.w.id) == 2 and st.station(6).get("w", {}).get("id", 0) == 2,
		"loadout: an MK-84 on pylons C and G"
	)
	var d: Dictionary = st.station(3)
	check(
		not d.is_empty() and int(d.w.id) == 4 and int(d.count) == 3 and st.tank_fuel == 0.0,
		"loadout: three Mk 82 on pylon D's rack, no tanks"
	)
	# The stores' mass: four AIM-9M (86 kg), two Mk 84 (925), six Mk 82 (241) and the two TER-9/A racks on 4 / 6
	# (47.6 kg each, counted once per station): 344 + 1850 + 1446 + 95.2 = 3735.2 kg.
	var kg := 4.0 * 86.0 + 2.0 * 925.0 + 6.0 * 241.0 + 2.0 * 47.6
	check(absf(st.fm_mass - kg) < 3.0, "loadout: the stores' mass %.0f kg" % st.fm_mass)
	var weapons := ProjectSettings.globalize_path("res://data/db/weapons")
	var a = JSON.parse_string(IafBriefing.arming(unit, weapons, lo, ""))
	var skg = a.get("stores_kg") if a is Dictionary else null
	check(
		skg != null and absf(float(skg) - st.fm_mass) < 3.0, "loadout: the briefing's stores %s kg = the flight's" % skg
	)
	check(not tv.weapons._store_nodes.get(2, []).is_empty(), "loadout: the bomb's model on the jet")
	# Every Mk 82 drawn on its TER-9/A, each in its own place (front-end.md §10.1); one released, two still show.
	var ter: Array = tv.weapons._store_nodes.get(3, [])
	var at := {}
	for n in ter:
		at[(n.position * 100.0).round()] = true
	var racks: Array = tv.weapons._pod_nodes.filter(func(r): return r.get_meta("station", -1) == 3)
	check(
		ter.size() == 3 and at.size() == 3 and not racks.is_empty(), "loadout: three Mk 82 apart on their TER (%s)" % at
	)
	st.fired(3)
	tv.weapons._update_store_nodes()
	check(
		int(st.station(3).count) == 2 and not ter[2].visible and ter[0].visible and ter[1].visible,
		"loadout: after a release the other two still hang"
	)
	check(int(st.station(9).count) == 511, "loadout: the gun's 511 rounds")


## The take-off as the course teaches it (pattern.json's take-off notes): military power, the rotation 10 kt below the
## reference take-off speed at the jet's mass (its airframe's course figures, training.rs); the rotation speed.
func _takeoff_technique(tv: Node, airframe: String) -> float:
	var c: Dictionary = (
		JSON.parse_string(FileAccess.get_file_as_string("res://shared/extra/planes/%s/airframe.json" % airframe)).course
	)
	var kg := float(tv.flight.state().mass_kg)
	var pts: Array = c.takeoff_kt
	var ref := float(pts[0][1])
	for i in pts.size() - 1:
		if kg >= float(pts[i][0]):
			ref = remap(kg, pts[i][0], pts[i + 1][0], pts[i][1], pts[i + 1][1])
	takeoff_throttle = MIL_THROTTLE
	rotate_kt = ref - 10.0  # calibrated, against the state's true airspeed: at Ramon the pull comes about 3 % early
	return rotate_kt


func _press(tv: Node, k: Key, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.ctrl_pressed = ctrl
	e.pressed = true
	tv._unhandled_input(e)


## Waits until `cond` holds or `limit` s of sim time pass; true when it held.
func _until(tv: Node, cond: Callable, limit: float) -> bool:
	var t0: float = tv._sim_time
	while not cond.call():
		if tv._sim_time - t0 > limit:
			return false
		await process_frame
	return true


func startup(id: String) -> void:
	var jet: String = JETS[id][0]
	var tv := await _start(JETS[id][1] + "_startup")
	var st: Dictionary = tv.flight.state()
	check(
		not st.engine_on and float(st.rpm) == 0.0 and int(st.power) == 0 and tv.cockpit.power == 0,
		"%s start-up: parked cold (rpm %s, power %s)" % [jet, st.rpm, st.power]
	)
	tv.throttle = 0.3
	tv._throttle_event()
	await fly(tv, 2.0)
	check(not tv.flight.state().engine_on, "%s: the throttle starts nothing" % jet)
	tv.throttle = 0.0
	var a := await _call(tv, "startup")  # the start-up needs the tower's clearance (training.md §3.3)
	check(a == "ACFT_CLEAR_TO_START", "%s start-up: start-up request -> %s" % [jet, a])
	await _checklist(tv, id == "f35i", id in ["f16i", "f35i"])
	var ok := await _until(tv, func(): return not tv.addon.result.is_empty(), 150.0)
	var d: Dictionary = tv.addon.result
	check(ok and bool(d.get("pass", false)), "%s: start-up scored %s %s" % [jet, d.get("pass"), d.get("reasons")])
	var items := {}
	for it in d.get("items", []):
		items[it.id] = it
	check(
		not items.get("time_to_idle", {}).has("note") and float(items.get("time_to_idle", {}).get("value", 0)) > 30.0,
		"%s: time to idle %s s from the RPM column" % [jet, items.get("time_to_idle", {}).get("value")]
	)
	check(
		not items.get("time_to_avionics", {}).has("note"),
		"%s: time to avionics %s s from the avionics column" % [jet, items.get("time_to_avionics", {}).get("value")]
	)
	st = tv.flight.state()
	check(tv.cockpit.power == 2 and float(st.rpm) >= 0.6, "%s: idle with the displays up" % jet)
	_check_files(tv, jet)
	# The pass's panel (training.md §9): Debrief ends the flight into the sortie's debrief.
	var done: Node = await _accomplished(tv, jet)
	if done == null:
		return
	done.find_child("Debrief", true, false).pressed.emit()
	var t0 := Time.get_ticks_msec()
	while current_scene == tv or current_scene == null or current_scene.get("page") == null:
		if Time.get_ticks_msec() - t0 > 20000:
			break
		await process_frame
	await frames(3)
	# The front end opens the sortie's debrief from Settings.flown_sortie (test_front_end.gd's "fly", End the flight's
	# same path); this test's records stay in its own folder, so the front end finds none here.
	var fe: Node = current_scene
	check(fe != tv and fe.get("page") != null and not paused, "%s: Debrief ends the flight into the front end" % jet)


## The pass's panel over the paused flight (sim_flight.gd _accomplished), waited for in real time (the radio's speech
## first); null when it does not come.
func _accomplished(tv: Node, what: String) -> Node:
	var t0 := Time.get_ticks_msec()
	while tv.fe_overlay == null and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	var done: Node = tv.fe_overlay
	var ok: bool = done != null and done.page == "accomplished" and paused
	check(ok and done.find_child("Continue", true, false) != null, "%s: the pass pauses under its panel" % what)
	return done if ok else null


## A crash during the start-up: the run time ends the mission at once (IafTraining's live check).
## The afterburner's sound (modern-iaf/docs/sound.md §1.2): the burner loop at its own pitch, rising from 12 dB down
## with the light-off thump, no restart from stage 1 to 2, the cut's tail fading on the second player.
func ab_sound() -> void:
	Engine.time_scale = 1.0  # the real clock: the take-off before leaves TIME_SCALE, and a frame's dt fades the tail
	var fs_script = _flight_sounds()
	var fs = fs_script.create(null, 100)
	root.add_child(fs)
	var st := {"time": 0.0, "on_ground": false, "rpm": 1.0, "gear": 1.569, "crashed": false, "drag_x": 0.0}
	var inp := {"gear_down": false, "flaps": 0.0, "flaps_state": 0, "brakes": false, "in_cockpit": true}
	inp["agl_m"] = 3000.0
	for stage in [0, 1]:
		st["afterburner"] = stage
		fs.update(st, inp)
		await process_frame
	var vol: float = fs._engine.get_meta("base_volume")
	check(
		settings().ab_sound_real() and fs.engine_code == "SFX_DRY_THRUST" and is_equal_approx(fs.engine_pitch, 1.0),
		"the burner plays at its own pitch (%.2f)" % fs.engine_pitch
	)
	check(fs.played.has("SFX_AB_LIGHT/None"), "the light-off thump plays")
	check(vol < 0.3 and fs._tail.playing, "the burner starts 12 dB down, the dry loop fades (%.3f)" % vol)
	var stream = fs._engine.stream
	st["afterburner"] = 2
	for i in 3:
		fs.update(st, inp)
		await process_frame
	check(
		fs.engine_code == "SFX_AFTERBURNER_THRUST" and fs._engine.stream == stream and fs._engine.playing,
		"stage 1 -> 2: the same loop, no restart"
	)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1700:
		fs.update(st, inp)
		await process_frame
	vol = fs._engine.get_meta("base_volume")
	check(is_equal_approx(vol, 1.0), "the burner at its level after 1.5 s (%.3f)" % vol)
	st["afterburner"] = 0
	fs.update(st, inp)
	check(fs.engine_code == "SFX_START_ENGINE" and fs._tail.playing, "the cut: the dry loop, the burner's tail fading")
	# The level the tail has reached by the re-light (one frame's dt into its fade; a slow frame lowers it).
	var tail: float = fs.rules.tail_level()
	st["afterburner"] = 1
	fs.update(st, inp)
	check(
		tail > db_to_linear(-12.0) and is_equal_approx(fs.rules.gain(), tail),  # above the rise's floor (sound_rules.rs)
		"re-lit during the tail: the burner goes on at the tail's level (%.3f, the tail %.3f)" % [fs.rules.gain(), tail]
	)
	fs.queue_free()
	# A cut during the rise: the tail fades from the burner's level then, not from full.
	fs = fs_script.create(null, 100)
	root.add_child(fs)
	for stage in [0, 1, 0]:
		st["afterburner"] = stage
		fs.update(st, inp)
		await process_frame
	vol = fs._tail.get_meta("base_volume")
	check(vol < 0.3, "cut during the rise: the tail starts at the burner's level (%.3f)" % vol)
	fs.queue_free()


## flight_sounds.gd, loaded at run time (a preload compiles it before the autoloads exist).
func _flight_sounds() -> GDScript:
	return load("res://shared/audio/flight_sounds.gd")


## The dry engine, the JFS and the wind (modern-iaf/docs/sound.md §1.3–§1.6): the idle loop at its own pitch at idle and
## 6 dB down, 1.3 and full at military; the wind's level as the dynamic pressure.
func core_sound() -> void:
	var fs = _flight_sounds().create(null, 100)
	root.add_child(fs)
	var st := {"time": 0.0, "on_ground": true, "rpm": 0.6, "gear": 0.0, "crashed": false, "afterburner": 0}
	var inp := {"gear_down": true, "flaps": 0.0, "flaps_state": 0, "brakes": false, "in_cockpit": true, "kcas": 0.0}
	fs.update(st, inp)
	var vol: float = fs._engine.get_meta("base_volume")
	check(
		settings().core_sound_real() and is_equal_approx(fs.engine_pitch, 1.0) and absf(vol - 0.501) < 0.01,
		"idle: the loop at its own pitch, 6 dB down (%.2f, %.3f)" % [fs.engine_pitch, vol]
	)
	st["rpm"] = 1.0
	fs.update(st, inp)
	vol = fs._engine.get_meta("base_volume")
	check(is_equal_approx(fs.engine_pitch, 1.3) and is_equal_approx(vol, 1.0), "military: pitch 1.3, full level")
	st["rpm"] = 0.15
	fs.update(st, inp)
	check(is_equal_approx(fs.engine_pitch, 0.3) and fs._wind == null, "the crank: pitch 0.3; no wind standing")
	st["rpm"] = 1.0
	inp["kcas"] = 225.0
	inp["gear_down"] = false
	st["on_ground"] = false
	fs.update(st, inp)
	var w: float = fs._wind.get_meta("base_volume") if fs._wind != null else 0.0
	check(absf(w - 0.25) < 0.01, "the wind at 225 kt: a quarter of its 450 kt level (%.3f)" % w)
	inp["kcas"] = 700.0
	fs.update(st, inp)
	w = fs._wind.get_meta("base_volume") if fs._wind != null else 0.0
	check(is_equal_approx(w, 1.0), "the wind at 700 kt: capped at its row's level (%.3f)" % w)
	_cockpit_model(fs, st, inp)
	fs.queue_free()


## The cockpit sound model (modern-iaf/docs/sound.md §1.9): the outside classes on their canopy buses (a low-pass and
## the class's level) from the cockpit, unmuffled from outside; the inside sounds on their category buses.
func _cockpit_model(fs: Node, st: Dictionary, inp: Dictionary) -> void:
	var t: RefCounted = fs.table
	var buses := {}
	for k in [["SFX_START_ENGINE", "None"], ["SFX_WIND", "None"], ["SFX_AIRCRAFT_FIRED_WEAPON", "OST_GUNBULLET"]]:
		buses[k[0]] = SoundBuses.bus_for(t.row(k[0], k[1]))
	var inside := [
		SoundBuses.bus_for(t.row("VOC_BBETTY", "BTY_ALT")), SoundBuses.bus_for(t.row("SFX_WARNING", "WRN_AOA"))
	]
	check(
		(
			settings().cockpit_sound_model()
			and fs._engine.bus == "IafCanopy_engine_IafEngine"
			and buses.SFX_WIND == "IafCanopy_airframe_IafSfx"
			and buses.SFX_AIRCRAFT_FIRED_WEAPON == "IafCanopy_weapons_IafSfx"
			and inside == ["IafSpeech", "IafSfx"]
		),
		"the classes' buses: %s %s %s" % [fs._engine.bus, buses, inside]
	)
	var i := AudioServer.get_bus_index("IafCanopy_engine_IafEngine")
	var lp = AudioServer.get_bus_effect(i, 0) if i >= 0 else null
	check(
		(
			lp is AudioEffectLowPassFilter
			and absf(lp.cutoff_hz - 166.0) < 2.0
			and absf(AudioServer.get_bus_effect(i, 1).volume_db - 6.9) < 0.01
			and AudioServer.get_bus_effect(i, 2) is AudioEffectHardLimiter
			and not AudioServer.is_bus_bypassing_effects(i)
		),
		"from the cockpit: the low-pass at 166 Hz and the engine's level +6.9 dB"
	)
	var wi := AudioServer.get_bus_index("IafCanopy_weapons_IafSfx")
	var wlp = AudioServer.get_bus_effect(wi, 0) if wi >= 0 else null
	check(
		wlp is AudioEffectLowPassFilter and is_equal_approx(wlp.cutoff_hz, 700.0),
		"the gun's structure path: the low-pass at 700 Hz"
	)
	inp["in_cockpit"] = false
	fs.update(st, inp)
	check(
		AudioServer.get_bus_volume_db(i) == 0.0 and AudioServer.is_bus_bypassing_effects(i),
		"from outside: the engine unmuffled at its row's level"
	)
	inp["in_cockpit"] = true
	fs.update(st, inp)
	check(not AudioServer.is_bus_bypassing_effects(i), "back in the cockpit: muffled again")


func crash() -> void:
	var tv := await _start("ramon_startup")
	await fly(tv, 1.0)
	tv._on_crashed("test")
	await frames(3)
	var d: Dictionary = tv.addon.result
	check(
		not d.is_empty() and not bool(d.get("pass", true)) and d.get("reasons", [""])[0] == "crash",
		"a crash ends the start-up at once: %s %s" % [d.get("pass"), d.get("reasons")]
	)


## A fail whose score() keeps failing (its readable mission gone): after SCORE_TRIES tries the run ends, failed with
## "no_score", and the hold before the debrief runs on sim time (the statemachines audit, #9).
func no_score() -> void:
	var tv := await _start("ramon_startup")
	await fly(tv, 1.0)
	tv.addon.mission_name = "no_such_mission"
	tv.addon._why = "off_pavement"  # a fail the live check found
	var t0: float = tv._sim_time
	while tv.addon.result.is_empty() and tv._sim_time - t0 < 15.0:
		await frames(1)
	var d: Dictionary = tv.addon.result
	check(
		d.get("reasons", []) == ["no_score"] and not bool(d.get("pass", true)),
		"not scorable: failed with no_score after %d tries (%s)" % [tv.addon._score_fails, d.get("reasons")]
	)
	check(tv.addon._end_at > tv._sim_time, "the hold before the debrief on sim time (%.1f)" % tv.addon._end_at)


## An ejection in the take-off: the sortie ends (Settings.eject_ends_sortie): silent, Fail "ejected" first.
func eject() -> void:
	var tv := await _start("ramon_takeoff")
	await fly(tv, 1.0)
	tv._eject()
	var said: int = tv.radio.said.size()
	var played: int = tv.sounds.played.size()
	_press(tv, KEY_T, true)  # the radio menu, its Tower page and the first call
	_press(tv, KEY_1)
	_press(tv, KEY_1)
	await fly(tv, 1.0)
	check(
		tv.sounds.silenced and tv.radio.said.size() == said and tv.sounds.played.size() == played,
		(
			"after the ejection no radio call or sound plays (%d said, %d played)"
			% [tv.radio.said.size() - said, tv.sounds.played.size() - played]
		)
	)
	var d: Dictionary = tv.addon.result
	check(
		not d.is_empty() and d.get("reasons", [""])[0] == "ejected",
		"an ejection ends the take-off: %s %s" % [d.get("pass"), d.get("reasons")]
	)
	var rec := FileAccess.get_file_as_string(String(d.get("flight", "")))
	check(rec.contains('"event":"eject"'), "the recording holds the eject event")


## The start-up checklist by its keys (commands 210–215, training.md §7.1) and the throttle up from OFF for the idle
## step, each when its moment comes; the card ticks each step. `click`: the same steps by the mouse on the 3D
## cockpit's switches (f16_controls.json, f35i_controls.json, cockpit3d_controls.gd), each switch turned to its on
## position; the F-35I's engine step by its ENG switch (command 212).
func _checklist(tv: Node, f35: bool, click := false) -> void:
	var ids: Array = tv.addon.checklist
	await _fly_card(tv, func(it): return it.id in ids, not click)
	tv.views.snap = null
	check(tv.sounds.played.has("SFX_DOOR_CLOSE/None"), "the canopy step: the canopy closes")
	if not f35:
		await _until(tv, func(): return tv.sounds._jfs == null, 10.0)
		check(tv.sounds._jfs == null, "the JFS wound down after the generators")
	var st: Dictionary = tv.flight.state()
	var left: Array = ids.filter(func(id): return not tv.addon.card.done.has(id))
	check(
		left.is_empty() and tv.addon._fault_shown == "",
		(
			"the lesson's %d card items done, no fault (left %s, %s, power %s)"
			% [ids.size(), left, st.start_phase, st.power]
		)
	)


## The jet's checklist card (card.gd) worked from its current item while `go` holds for it: each item by real clicks on
## its controls (_do_item), then waited for until ticked. `keys`: the flight model's start-up steps by their keys'
## commands instead (the Barak's run). A Training lesson's ring is checked on each item's control first (_target).
func _fly_card(tv: Node, go: Callable, keys := false) -> void:
	var card = tv.addon.card
	for n in 100:
		await frames(1)
		var it: Dictionary = card.current()
		if it.is_empty() or not go.call(it):
			return
		await _do_item(tv, it, keys)
		var ok := await _until(tv, func(): return card.done.has(it.id), 150.0)
		check(ok, "%s card: %s ticked" % [tv.addon.plane, it.id])
		if not ok:
			return


## One card item by the cockpit's controls, as its line says: the start-up steps (the JFS's 20 %% RPM and the INS's
## alignment waited for), each "test" control to its test position, each "set" control clicked round to its position (a
## shut guard's first click lifts it), a lit lamp's reset, the gear handle, the speed brakes by their keys.
func _do_item(tv: Node, it: Dictionary, keys: bool) -> void:
	var c: Dictionary = it.check
	var card = tv.addon.card
	var f35: bool = tv.addon.plane == "f35i"
	var ctl: Array = it.get("control", [])
	var step := String(c.get("step", ""))
	var lesson: bool = not tv.addon.rules.is_empty()
	if lesson and step != "" and tv.addon.kneeboard.is_startup():  # the others' notebook opens on another page
		_card_shows(tv, String(it.id))
	var open := ctl.filter(func(n): return not (c.get("set", {}).has(n) and card.at(n, c.set[n])))
	if lesson and not open.is_empty() and step != "avionics" and not (step == "engine" and keys):
		await _target(tv, String(open[0]))
	match step:
		"main_power", "starter", "canopy":
			if step == "canopy" and not keys and "CANOPY_SPIDER" in ctl:
				# The F-16's: the canopy switch held at CLOSE until the canopy is down, then the lock lever clicked down.
				await _hold_control(tv, "CANOPY_SWITCH", func(): return tv.aircraft.canopy_open <= 0.0, 15.0)
				await _click_control(tv, "CANOPY_SPIDER")
			elif keys or ctl.is_empty():
				# MAIN PWR at BATT (the card's item before): the key turned the other way would put it OFF; p1 1 goes on
				var on := 1 if step == "main_power" and tv.flight.start_position(step) == 1 else 0
				tv._command([210 + tv.addon.STEP_IDS.find(step), on, 0])
			else:
				for k in 3:
					if step in tv.addon.done and (step != "main_power" or tv.flight.start_position(step) == 2):
						break
					# The first control not where the check wants it (the F-15s' JFS switch at ON, then the JFS handle).
					var at := func(n) -> bool: return c.get("set", {}).has(n) and card.at(n, c.set[n])
					var next := String(ctl.filter(func(n): return not at.call(n))[0])
					await _click_control(tv, next, _moves(tv, next))
		"engine":
			if f35:
				await fly(tv, 11.0)  # the card's WAIT: the IPP up to speed (10 s)
			if f35 and not keys:
				await _lift_guard(tv, "ENG", "ENG_GUARD")
				for k in 2:
					await _click_control(tv, "ENG")
			else:
				if not f35:  # the JFS cranks to the jet's idle step (the F-16s' 20 %, the F-15I's 18 %)
					var lo := float(tv.flight.state().get("lightoff_rpm", 0.2))
					var rpm := func() -> bool: return float(tv.flight.state().rpm) >= lo - 0.0005
					check(await _until(tv, rpm, 60.0), "the JFS cranks to %d %%" % roundi(lo * 100.0))
					await fly(tv, 1.0)  # within 0.05 % of it the throttle would come early: a hot start; the JFS holds there
				_press(tv, KEY_1)  # the Throttle idle key: no mouse on the throttle
				await fly(tv, 0.5)
		"avionics":
			if keys or ctl.is_empty():  # by keys, or a jet without avionics switches: the avionics key
				tv._command([213, 0, 0])
			else:
				await _avionics_clicks(tv)
		"ins":
			await _until(tv, func(): return bool(tv.flight.ins_status()[2]), 240.0)  # the Baz's STOR: 180 s
			for k in 4:
				if tv.flight.ins_knob() == tv.addon.INS_NAV:
					break
				if keys:
					tv._command([214, 0, 0])
				else:
					await _click_control(tv, "INS")
	for n in c.get("test", {}):
		for k in 5:
			if card.seen(n, float(c.test[n])):
				break
			await _click_control(tv, n, _moves(tv, n))
	for n in c.get("set", {}):
		var r: Dictionary = card.record(n)
		for k in 6:
			if card.at(n, c.set[n]):
				break
			var want: float = float(c.set[n][0] if c.set[n] is Array else c.set[n])
			# A continuous knob (the F-15I's lights): the wheel turns it, a click none. A click never brings a switch
			# down from beside its spring (the F-15s' EXT PWR at NORM goes to RESET): a drag does (_click_control).
			if r.get("mode", "") == "slide" or (r.has("spring") and tv.cockpit_3d.clickable.value(r) > want):
				var up: bool = tv.cockpit_3d.clickable.value(r) < want
				await _click_control(tv, n, true, MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN)
			else:
				await _click_control(tv, n, _moves(tv, n))
	if c.has("lamp_off") and bool(tv.cockpit_3d.lamps_lit.get(String(c.lamp_off), false)) and not ctl.is_empty():
		await _click_control(tv, String(ctl[0]), false)
	if c.has("gear") and tv.cockpit.gear_handle_down != (String(c.gear) == "down"):
		await _click_control(tv, String(ctl[0]))
	if c.has("lights_master") and not card.holds({"lights_master": c.lights_master}, {}):  # the F-35I's: its key
		tv._command([302, 4, 0])
	if c.has("speedbrake"):  # the SPD BRK switch's keys: open (held), then closed
		if String(c.speedbrake) == "cycled":
			tv._command([206, 1, 0])
			await fly(tv, 1.5)
			tv._command([206, 0, 0])
		tv._command([206, -1, 0])


## A click on control `node` shows a move that stays: not a push button, a spring or a shut guard's first click.
func _moves(tv: Node, node: String) -> bool:
	var r: Dictionary = tv.addon.card.record(node)
	var guard := String(r.get("guard", ""))
	var shut: bool = guard != "" and float(tv.cockpit_3d.switches.get(guard, 0.0)) < 0.5
	return not (r.get("mode", "") == "push" or r.has("rest") or shut)


## The take-off lesson flown by the card (the user, 17 Nov: "all of this should be part of the checklist"): the tower's
## start-up clearance, the card by clicks to its BEFORE TAKEOFF, the taxi, BEFORE TAKEOFF at the hold, the line-up,
## the take-off to its pass and Continue, then AFTER TAKEOFF in the climb. `pod`: the Litening on the right chin
## station (the pilot's loadout for this flight).
func _card_flight(id: String, pod := false) -> Node:
	var unit: String = "f16d" if id == "f16" else id
	var db: String = settings().records_db()
	if pod:
		var rec := ProjectSettings.globalize_path("res://data/db/units/%s.json" % unit)
		IafPilotLog.set_loadout(db, settings().pilot(), unit, IafBriefing.put(rec, "", 5, "litening", false))
	var tv := await _start(JETS[id][1] + "_takeoff", pod)
	if pod:
		IafPilotLog.set_loadout(db, settings().pilot(), unit, "")
	var sec := func(names: Array) -> Callable:
		return func(it): return String(tv.addon.card.sections[int(it.section)].id) in names
	check(await _call(tv, "startup") == "ACFT_CLEAR_TO_START", "%s: start-up clearance" % id)
	await _fly_card(tv, sec.call(["before_start", "start", "after_start", "before_taxi", "taxi"]))
	check(tv.flight.state().engine_on and tv.flight.state().avionics, "%s: the engine idles, the avionics up" % id)
	var a := await _call(tv, "taxi")
	check(a == "ACFT_TAXI_TO_RUNWAY", "%s: taxi request -> %s" % [id, a])
	var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[JETS[id][2]]
	var path: Array = []
	for i in int(s.TaxiWayPtsFrom):
		path.append(Vector2(float(s["FromTaxiPtX%d" % i]), float(s["FromTaxiPtY%d" % i])))
	var hdg := float(s.RunwayNumber)
	tv.brakes = false
	tv.flight.set_switch("parking_brake", 0)  # a ground start is held by it
	tv.scripted_stick = Vector2.ZERO
	check(await _taxi(tv, path.slice(0, -1), hdg, false), "%s: taxied" % id)
	await _fly_card(tv, sec.call(["before_takeoff"]))
	check(String(tv.addon.card.sections[tv.addon.card.section].id) == "after_takeoff", "%s: BEFORE TAKEOFF done" % id)
	check((await _call(tv, "lineup")).begins_with("ACFT_CLEAR_TO_LINEUP"), "%s: line-up clearance" % id)
	check(await _taxi(tv, [path[-1]], hdg), "%s: lined up" % id)
	check(await _call(tv, "takeoff") == "ACFT_CLEAR_TO_TAKEOFF", "%s: take-off clearance" % id)
	await _roll(tv, id, path[-1], hdg)
	check(bool(tv.addon.result.get("pass", false)), "%s: the take-off passed, the flight goes on" % id)
	Engine.time_scale = 1.0
	tv.scripted_stick = Vector2(0.0, 0.05)
	await _fly_card(tv, sec.call(["after_takeoff"]))
	return tv


## The start-up lesson's guidance (kneeboard.gd marks) shows the current step's control `node` (an outline in view,
## else a pointer at the screen's edge), and once the head is turned to it, an outline on the screen; not `done` (a
## switch of the same step already on). The user, 2026-11-15: "it never shows the avionics panel to turn it on".
func _target(tv: Node, node: String, done := "") -> void:
	var kb: Node = tv.addon.kneeboard
	await frames(2)
	var cur: int = kb._current()
	if cur >= kb.checklist().size() or not node in kb.checklist()[cur].get("control", []):
		return  # its item ticked meanwhile by itself (the engine lights going out)
	var on := func() -> Array: return kb.marks.filter(func(m): return node in m.get("parts", []))
	check(not on.call().is_empty(), "the guidance shows %s (%s)" % [node, kb.marks.map(func(m): return m.get("parts"))])
	check(
		done == "" or not kb.marks.any(func(m): return done in m.get("parts", [])),
		"the guidance left %s, already on" % done
	)
	var mi: MeshInstance3D = tv.cockpit_3d.find_child(node, true, false)
	if mi == null or on.call().is_empty():
		return
	var was = tv.views.snap
	await _aim(tv, func() -> Vector3: return mi.global_transform * mi.get_aabb().get_center(), 0.0)
	await frames(2)
	var m: Array = on.call()
	var view := Rect2(Vector2.ZERO, kb.flight.ui.size)
	# A step of several switches has a ring round each: this one's.
	var ring = m[0].polys[m[0].parts.find(node)] if m.size() == 1 and m[0].rect != null else null
	check(
		ring != null and Array(ring).all(func(p): return view.has_point(p)),
		"%s outlined on the screen with the head on it (%s)" % [node, m[0].rect if not m.is_empty() else null]
	)
	tv.views.snap = was


## A left click on the 3D cockpit's control `node` (f16_controls.json), the head turned to it, as the window's mouse
## events: hovering lights it, the click sends its command; a switch with a FlightGear property turns. `button`: a wheel
## notch instead (pressed only, as the wheel's events).
func _click_control(tv: Node, node: String, moves := true, button := MOUSE_BUTTON_LEFT) -> void:
	var c3d = tv.cockpit_3d
	var mi: MeshInstance3D = c3d.find_child(node, true, false) if c3d != null else null
	check(mi != null and c3d.clickable != null, "the 3D cockpit's control %s" % node)
	if mi == null:
		return
	var vp: Viewport = tv.get_viewport()
	var centre := func() -> Vector3: return mi.global_transform * mi.get_aabb().get_center()
	# On the part's own surface: its box's centre may lie off it (the F-35I's CANOPY lever seen from the leaning head).
	var at := Click._on_part(c3d, mi, await _aim(tv, centre, 0.0))
	check(vp.get_visible_rect().has_point(at), "%s: the head turned to it, on the screen at %s" % [node, at])
	var hover := InputEventMouseMotion.new()
	hover.position = at
	vp.push_input(hover)
	# Lit: this part, or its twin of the same switch (the F-16's LANDING TAXI switch is two parts of one property).
	var hov = c3d.clickable._hover
	var twin: bool = hov != null and _prop_of(c3d, mi) != "" and _prop_of(c3d, hov) == _prop_of(c3d, mi)
	check(mi.material_overlay != null or twin, "%s: the pointer over it lights it (at %s)" % [node, at])
	var rest := mi.transform
	var r: Dictionary = c3d.clickable._controls.filter(func(e): return e[0] == mi)[0][1]
	if button == MOUSE_BUTTON_WHEEL_DOWN and not c3d.clickable._wheeled(r):
		# A switch takes no wheel: pressed, dragged down to its lowest position and let go.
		vp.push_input(_click(at, MOUSE_BUTTON_LEFT, true))
		var drag := InputEventMouseMotion.new()
		drag.position = at
		drag.button_mask = MOUSE_BUTTON_MASK_LEFT
		drag.relative = Vector2(0.0, 2.0 * float(r.get("drag_px", c3d.clickable.DRAG_PX)))
		vp.push_input(drag)
		vp.push_input(_click(at, MOUSE_BUTTON_LEFT, false))
	else:
		vp.push_input(_click(at, button, true))
	if button == MOUSE_BUTTON_LEFT:
		vp.push_input(_click(at, button, false))
	await frames(2)
	if moves and node != "THROTTLE":  # the throttle: its own animation
		check(not mi.transform.is_equal_approx(rest), "%s: the switch turned" % node)
	hover.position = Vector2.ZERO
	vp.push_input(hover)


## The left button held on the 3D cockpit's control `node` until `done` holds (at most `limit` sim s), then let go.
func _hold_control(tv: Node, node: String, done: Callable, limit: float) -> void:
	var mi: MeshInstance3D = tv.cockpit_3d.find_child(node, true, false)
	check(mi != null, "the 3D cockpit's control %s" % node)
	if mi == null:
		return
	var vp: Viewport = tv.get_viewport()
	var centre := func() -> Vector3: return mi.global_transform * mi.get_aabb().get_center()
	var at := Click._on_part(tv.cockpit_3d, mi, await _aim(tv, centre, 0.0))
	var hover := InputEventMouseMotion.new()
	hover.position = at
	vp.push_input(hover)
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, true))
	check(await _until(tv, done, limit), "%s held: done" % node)
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, false))
	await frames(2)
	hover.position = Vector2.ZERO
	vp.push_input(hover)


## The FlightGear property of the 3D cockpit's control `mi` ("" when it has none).
static func _prop_of(c3d: Node, mi: Node) -> String:
	for e in c3d.clickable._controls:
		if e[0] == mi:
			return String(e[1].get("prop", ""))
	return ""


## The AVIONIC POWER panel by the mouse: a click on MMC moves it alone (the others and the step stay off); the last
## of the four takes the avionics step.
func _avionics_clicks(tv: Node) -> void:
	_card_shows(tv, "avionics")
	var sw: Dictionary = tv.cockpit_3d.switches
	var others := ["power-st-sta", "power-mfd", "power-ufc"].map(func(p): return float(sw.get("f16/avionics/" + p)))
	await _target(tv, "AVIONICS_MMC")
	await _click_control(tv, "AVIONICS_MMC")
	var now := ["power-st-sta", "power-mfd", "power-ufc"].map(func(p): return float(sw.get("f16/avionics/" + p)))
	check(
		float(sw.get("f16/avionics/power-mmc")) == 1.0 and now == others and now == [0.0, 0.0, 0.0],
		"MMC clicked alone: the others stay off %s" % [now]
	)
	check(not "avionics" in tv.addon.done, "one avionics switch does not take the step")
	check(tv.sounds.played.has("SFX_BUTTON/None"), "the switch clicks")
	for n in ["AVIONICS_ST_STA", "AVIONICS_MFD", "AVIONICS_UFC"]:
		await _target(tv, n, "AVIONICS_MMC")  # MMC on: the guidance moved on to the switches still off
		await _click_control(tv, n)
	check("avionics" in tv.addon.done, "the four avionics switches take the step")


## The first click on a guarded switch `node` lifts its guard `guard` (a node of its own) and leaves the switch.
func _lift_guard(tv: Node, node: String, guard: String) -> void:
	var c3d = tv.cockpit_3d
	var mi: MeshInstance3D = c3d.find_child(node, true, false) if c3d != null else null
	var gi: Node3D = c3d.find_child(guard, true, false) if c3d != null else null
	check(mi != null and gi != null, "the 3D cockpit's %s and its guard %s" % [node, guard])
	if mi == null or gi == null:
		return
	var vp: Viewport = tv.get_viewport()
	var at := await _aim(tv, func() -> Vector3: return mi.global_transform * mi.get_aabb().get_center(), 0.0)
	var rest := mi.transform
	var shut := gi.transform
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, true))
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, false))
	await frames(2)
	check(not gi.transform.is_equal_approx(shut), "%s: the first click lifts its guard" % node)
	check(mi.transform.is_equal_approx(rest), "%s: the switch stays until the next click" % node)


## The notebook's START-UP page marks step `id` as the current one, its switch's place on the page shown, no key
## named (training.md §11).
func _card_shows(tv: Node, id: String) -> void:
	var shown := _card_step(tv)
	check(shown[0] == id and shown[1], "the notebook marks the %s step with its place (%s)" % [id, shown])


## The notebook's current step: [its id ("" when all are taken), its switch's place on the page shown].
func _card_step(tv: Node) -> Array:
	var kb: Node = tv.addon.kneeboard
	var list: Array = kb.checklist()
	var i: int = kb._current()
	if i >= list.size():
		return ["", false]
	var c: Dictionary = list[i]
	var lang := "he" if settings().language == "he" else "en"
	var text: String = kb.board.page_text()
	return [String(c.id), kb.board.current_id() == "startup" and (not c.has("where") or String(c.where[lang]) in text)]


## A step out of order: the JFS before the main power ends the start-up at once, its fault first.
func wrong_order() -> void:
	var tv := await _start("ramon_startup")
	tv._command([211, 0, 0])
	await frames(3)
	var d: Dictionary = tv.addon.result
	check(
		not d.is_empty() and d.get("reasons", [""])[0] == "no_power" and tv.flight.state().start_phase == "off",
		"the JFS without main power: nothing runs, the start-up fails: %s" % [d.get("reasons")]
	)


## The throttle to OFF (training.md §7.2): the take-off's engine, started by Start engine, winds down, the
## generators drop with the displays and the HUD, the FTIT falls, the engine loop pitches down; the shutdown recorded
## and scored as the mission's fault; the JFS below 20 % and the throttle up from OFF restart it to idle, displays up.
func shutdown() -> void:
	var tv := await _start("ramon_takeoff")
	tv.addon.rules = {}  # the mission's end held off: the restart is flown on
	tv._command([200, 0, 0])  # Start engine: the take-off starts cold
	await _until(tv, func(): return tv.flight.state().engine_on and tv.cockpit.power == 2, 60.0)
	await fly(tv, 10.0)  # the FTIT settled at idle
	var rpm := func() -> float: return float(tv.flight.state().rpm)
	var temp := func() -> float: return float(tv.cockpit.state.get("engine_temp_c", [0.0])[0])
	check(tv.flight.state().engine_on and tv.cockpit.power == 2, "shutdown: the take-off's engine runs, displays up")
	var ftit: float = temp.call()
	var pitch: float = tv.sounds.engine_pitch
	tv._command([218, 0, 0])
	await frames(2)
	check(
		tv.addon._fault == "shutdown" and not tv.flight.state().engine_on and tv.throttle == 0.0,
		"shutdown: Throttle OFF cuts the fuel (fault %s)" % tv.addon._fault
	)
	var gen := await _until(tv, func(): return rpm.call() < 0.52, 5.0)
	await frames(2)
	check(gen and tv.cockpit.power < 2, "shutdown: below the generators' 52 %%, the displays dark (%.2f)" % rpm.call())
	check(not tv.cockpit.hud.visible, "shutdown: the HUD off")
	await fly(tv, 3.0)
	check(temp.call() < ftit, "shutdown: the FTIT falls (%.0f -> %.0f C)" % [ftit, temp.call()])
	check(
		tv.sounds.engine_pitch < pitch,
		"shutdown: the engine loop pitches down (%.2f -> %.2f)" % [pitch, tv.sounds.engine_pitch]
	)
	var d: Dictionary = tv.addon.score()
	check(d.get("reasons", [""])[0] == "shutdown", "shutdown: scored as the fault first: %s" % [d.get("reasons")])
	await _until(tv, func(): return rpm.call() < 0.2, 30.0)
	tv._command([211, 0, 0])  # the JFS
	await fly(tv, 2.0)
	tv.throttle = 0.1  # up from OFF: the idle step
	tv._throttle_event()
	var up := await _until(tv, func(): return tv.flight.state().engine_on and tv.cockpit.power == 2, 60.0)
	check(
		up and rpm.call() >= 0.6,
		"shutdown: the JFS restarts it to idle, displays up (%s)" % tv.flight.state().start_phase
	)


func _check_files(tv: Node, jet: String) -> void:
	var head = JSON.parse_string(FileAccess.get_file_as_string(String(tv.addon.result.flight)).get_slice("\n", 0))
	check(
		head is Dictionary and int(head.blackbox) == 2 and "rpm" in head.columns and "avionics" in head.columns,
		"%s: the recording is version 2 with rpm / avionics" % jet
	)
	var db := out.path_join("modern-iaf.sqlite")
	var d = JSON.parse_string(IafPilotLog.debrief(db, tv.addon.sortie))
	check(
		d is Dictionary and d.get("mission") == tv.addon.mission_name,
		"%s: sortie %d's debrief" % [jet, tv.addon.sortie]
	)
	var sum = JSON.parse_string(IafPilotLog.summary(db, settings().pilot()))
	var st = sum.missions.get(str(int(tv.mission_id)), {}).get("status") if sum is Dictionary else null
	check(st != null and int(st) == 1, "%s: the pilot log holds the pass" % jet)


## The radio menu: Ctrl+T opens it, 1 its Tower page with the ground calls the moment allows, `id` the next
## (training.md §8); its number picks; the tower's answer.
func _call(tv: Node, id: String) -> String:
	_press(tv, KEY_T, true)
	_press(tv, KEY_1)  # Tower (since e5c62019 the first page is Tower / Wingmen / AWACS)
	var shown: bool = tv.addon.open
	if not id in tv.addon.shown and "m:more" in tv.addon.shown:
		tv.addon.choose(tv.addon.shown.find("m:more") + 1)  # the page's lines after its first eight
	var i: int = tv.addon.shown.find(id)
	var plain: bool = not tv.addon.menu_text().contains("(")
	check(
		i >= 0 and tv.addon.next_call() == id and plain,
		"the radio menu lists %s, unmarked: %s" % [id, tv.addon.menu_text()]
	)
	_press(tv, KEY_1 + i)
	await fly(tv, 0.5)
	var said: Array = tv.radio.said
	return "%s%s" % ["" if shown else "(menu not shown) ", said[-2].template if said.size() >= 2 else "-"]


func takeoff(id: String) -> void:
	var jet: String = JETS[id][0]
	var tv := await _start(JETS[id][1] + "_takeoff")
	_ils_bars(tv, jet)
	await _hud_light(tv, jet)
	var a := await _call(tv, "startup")
	check(a == "ACFT_CLEAR_TO_START", "%s take-off: start-up request -> %s" % [jet, a])
	var pl: Array = tv.sounds.played
	check(
		pl.has("key_on.ogg") and pl.rfind("key_on.ogg") < pl.rfind("key_off.ogg"),
		"%s: the tower's answer is keyed: key_on.ogg, its clips, key_off.ogg (sound.md §5.2)" % jet
	)
	_press(tv, KEY_E, true)
	check(await _until(tv, func(): return tv.flight.state().engine_on, 120.0), "%s: the engine idles" % jet)
	# At idle: no call until the avionics are up (the Sufa's can be up by the time the engine idles), then taxi.
	var av: bool = tv.flight.state().avionics
	check(
		tv.addon.next_call() == ("taxi" if av else ""),
		"%s: idle, avionics %s: next %s" % [jet, "up" if av else "not up", tv.addon.next_call()]
	)
	check(await _until(tv, func(): return tv.flight.state().avionics, 120.0), "%s: the avionics up" % jet)
	a = await _call(tv, "taxi")
	check(a == "ACFT_TAXI_TO_RUNWAY", "%s: taxi request -> %s" % [jet, a])
	var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))[JETS[id][2]]
	var path: Array = []
	for i in int(s.TaxiWayPtsFrom):
		path.append(Vector2(float(s["FromTaxiPtX%d" % i]), float(s["FromTaxiPtY%d" % i])))
	var hdg := float(s.RunwayNumber)
	tv.brakes = false
	tv.flight.set_switch("parking_brake", 0)  # a ground start is held by it
	tv.scripted_stick = Vector2.ZERO
	# At the spot after taxi: every ground call and the radio check listed, none marked; take-off (4) out of order:
	# "negative, hold position, request line-up first", no clearance and no fail.
	_press(tv, KEY_T, true)
	_press(tv, KEY_1)  # Tower
	var calls: Array = tv.addon.shown.duplicate()  # the pick below closes the menu
	var none_next: bool = tv.addon.next_call() == ""
	_press(tv, KEY_4)
	await fly(tv, 0.5)
	var neg: Dictionary = tv.radio.said[-2]
	check(
		calls == ["startup", "taxi", "lineup", "takeoff", "radio_check"] and none_next,
		"%s: at the spot after taxi, every ground call, none next: %s" % [jet, calls]
	)
	check(
		neg.template == "ACFT_NEGATIVE" and "request line-up first" in String(neg.text),
		"%s: take-off out of order -> %s" % [jet, neg.text]
	)
	check(not "ACFT_CLEAR_TO_TAKEOFF" in tv.addon.answers and tv.addon.result.is_empty(), "%s: no clearance" % jet)
	# To the holding point, line-up there, onto the runway, then take-off (training.md §8; entering the runway or
	# rolling without its clearance fails, §3.3).
	var taxied := await _taxi(tv, path.slice(0, -1), hdg, false)
	check(taxied, "%s: taxied %d points to the holding point" % [jet, path.size() - 1])
	a = await _call(tv, "lineup")
	check(a.begins_with("ACFT_CLEAR_TO_LINEUP"), "%s: line-up request at the holding point -> %s" % [jet, a])
	check(await _taxi(tv, [path[-1]], hdg), "%s: lined up" % jet)
	check(tv.addon.result.is_empty(), "%s: on the runway with line-up clearance: no fail" % jet)
	a = await _call(tv, "takeoff")
	check(a == "ACFT_CLEAR_TO_TAKEOFF", "%s: take-off request -> %s" % [jet, a])
	# As the course teaches it: military power, a firm pull 10 kt before the reference, in real time.
	_takeoff_technique(tv, id)
	rotate_stick = 1.0
	var scale := Engine.time_scale
	Engine.time_scale = 1.0
	await _roll(tv, id, path[-1], hdg)
	Engine.time_scale = scale
	takeoff_throttle = 1.0
	rotate_kt = 0.0
	rotate_stick = 0.5
	var ok := await _until(tv, func(): return not tv.addon.result.is_empty(), 120.0)
	var d: Dictionary = tv.addon.result
	check(ok and bool(d.get("pass", false)), "%s: take-off scored %s %s" % [jet, d.get("pass"), d.get("reasons")])
	var goals := ["runway", "liftoff_speed", "reference_speed", "max_centreline_offset", "tower_calls"]
	check(d.get("goals", []) == goals, "%s: the debrief's goals %s" % [jet, d.get("goals")])
	var shown := ["taxi_time", "roll_length", "liftoff_speed", "gross_weight", "reference_speed", "gear_up_height"]
	for it in d.get("items", []):
		if it.id in shown + ["tower_calls"]:
			print("  %s %s %s" % [it.id, it.get("value"), it.get("unit", "")])
	var lift: Array = d.get("checks", []).filter(func(c): return c.id == "goal_liftoff")
	check(
		lift.size() == 1 and lift[0].mark == "ok",
		"%s: lift-off at the reference speed, no Warn: %s" % [jet, lift[0] if lift.size() == 1 else "none"]
	)
	_check_files(tv, jet)
	tv.scripted_stick = null
	tv.scripted_rudder = null


## Each phase done without the tower's clearance fails the Sufa's take-off at once (training.md §3.3): the reason
## first in the debrief, the tower's line said once and shown in the band. `upto`: the calls made first.
func _violation(calls: Array, why: String, act: Callable, mission := "ramon_takeoff") -> void:
	var tv := await _start(mission)
	for c in calls:
		if c == "start":
			_press(tv, KEY_E, true)
			check(await _until(tv, func(): return tv.flight.state().avionics, 120.0), "%s: the avionics up" % why)
		else:
			await _call(tv, c)
	await act.call(tv)
	var ok := await _until(tv, func(): return not tv.addon.result.is_empty(), 60.0)
	var d: Dictionary = tv.addon.result
	var r: Array = d.get("reasons", [])
	check(
		ok and not d.pass and not r.is_empty() and r[0] == why,
		"%s (%s): the mission fails first with it: %s" % [why, mission, r]
	)
	var tower: Array = tv.radio.said.filter(func(p): return p.template == "ACFT_" + why.to_upper())
	check(tower.size() == 1 and "without clearance" in String(tower[0].text), "%s: the tower says it once" % why)
	var said := func(): return tv.addon.ui.band_texts().any(func(t): return "without clearance" in t)
	check(await _until(tv, said, 20.0), "%s: in the band as the tower speaks" % why)
	check(String(d.get("strings", {}).get("he", {}).get(why, "")) != "", "%s: the reason in Hebrew" % why)
	var e := FileAccess.get_file_as_string(String(d.get("flight", "")))
	check('"event":"clearance"' in e and why in e, "%s: the recording's clearance event" % why)


func clearance() -> void:
	var s: Dictionary = settings().load_ibx(settings().own_dir().path_join("iaf.ibx"))["Ramon"]
	var path: Array = []
	for i in int(s.TaxiWayPtsFrom):
		path.append(Vector2(float(s["FromTaxiPtX%d" % i]), float(s["FromTaxiPtY%d" % i])))
	var hdg := float(s.RunwayNumber)
	await _violation([], "no_start_clearance", func(tv): _press(tv, KEY_E, true))
	# The start-up lessons too (the user, 2026-11-15: "I started without tower permissions and the mission didn't
	# failed"): the checklist's main power and JFS without the call.
	for m in ["ramon_startup", "ramat_david_startup", "nevatim_startup"]:
		var by_switches := func(tv: Node) -> void:
			for c in [210, 211]:
				tv._command([c, 0, 0])
				await frames(3)
			if m == "nevatim_startup":  # the F-35I's engine start after the IPP's 10 s
				await fly(tv, 11.0)
				tv._command([212, 0, 0])
		await _violation([], "no_start_clearance", by_switches, m)
	var go := func(tv: Node) -> void:
		tv.brakes = false
		tv.flight.set_switch("parking_brake", 0)  # a ground start is held by it
		tv.scripted_stick = Vector2.ZERO
		await _taxi(tv, path, hdg)
	await _violation(["startup", "start"], "no_taxi_clearance", go)
	await _violation(["startup", "start", "taxi"], "no_runway_clearance", go)
	var roll := func(tv: Node) -> void:
		tv.brakes = false
		tv.flight.set_switch("parking_brake", 0)  # a ground start is held by it
		tv.scripted_stick = Vector2.ZERO
		await _taxi(tv, path.slice(0, -1), hdg, false)
		await _call(tv, "lineup")
		await _taxi(tv, [path[-1]], hdg)
		await _roll(tv, "f16i", path[-1], hdg)
	await _violation(["startup", "start", "taxi"], "no_takeoff_clearance", roll)


## The HUD's ILS bars glide (the Mac play test's finding 24): 0.04° apart moves them under one HUD pixel, where the
## original game's whole-pixel rule (test_real_hud) holds them still.
func _ils_bars(tv: Node, jet: String) -> void:
	var hud = tv.cockpit.hud
	var gear: bool = tv.cockpit.gear_handle_down
	var ils = tv.cockpit.state.get("ils")
	tv.cockpit.gear_handle_down = true
	var at := []
	for dev in [Vector2(0.5, -1.0), Vector2(0.54, -1.04)]:
		tv.cockpit.state["ils"] = dev
		hud._real_frame = -1
		hud.real_hud_prims()
		at.append(hud._real_in.get("ils"))
	var d: Vector2 = at[1] - at[0] if at[0] != null and at[1] != null else Vector2.ZERO
	check(
		d.length() > 0.1 and absf(d.x) < 1.0 and absf(d.y) < 1.0,
		"%s: the ILS bars move %s HUD px for 0.04° (sub-pixel, no whole-pixel step)" % [jet, d]
	)
	tv.cockpit.gear_handle_down = gear
	if ils != null:
		tv.cockpit.state["ils"] = ils
	else:
		tv.cockpit.state.erase("ils")
	hud._real_frame = -1


## The HUD's light (Approvals A10, Settings.hud_daylight): the P43 green at the day level, the night floor in the
## dark, the HUD key stepping the level in eighths, drawn over the scene, and the combiner glass untinted.
func _hud_light(tv: Node, jet: String) -> void:
	var cp = tv.cockpit
	var level: float = settings().hud_brightness
	var light: float = cp.daylight
	settings().hud_brightness = 1.0
	cp.daylight = 1.0
	var own = cp.hud.real_hud_prims().get("colour")
	# The F-35I's helmet display (own != null) lights as the HUD does (docs/real-hud.md "Modern IAF's HUD light").
	check(_hud_c(cp) == Color8(40, 255, 50), "%s: the HUD by day in the P43 green (%s)" % [jet, _hud_c(cp)])
	cp.daylight = 0.0
	var k := 136.0 / 255.0
	var floor_c := Color(40.0 / 255.0 * k, k, 50.0 / 255.0 * k)
	check(_hud_c(cp).is_equal_approx(floor_c), "%s: at night at the floor (%s)" % [jet, _hud_c(cp)])
	settings().hud_brightness = 0.25
	cp.daylight = 1.0
	check(_hud_c(cp).is_equal_approx(Color8(40, 255, 50) * Color(0.25, 0.25, 0.25)), "%s: dimmed by the level" % jet)
	settings().hud_brightness = 1.0
	cp.daylight = 1.0
	tv._command([123, 0, 0])
	check(settings().hud_brightness == 0.125, "%s: the HUD key from full to the dimmest eighth" % jet)
	tv._command([123, 0, 0])
	check(settings().hud_brightness == 0.25, "%s: the HUD key one eighth up" % jet)
	check(
		cp.hud.material == null or not String(cp.hud.material.shader.code).contains("blend_add"),
		"%s: the HUD drawn over the scene, not added (no white core over the sky)" % jet
	)
	var glass = tv.cockpit_3d._glass if tv.cockpit_3d != null else null
	# The Barak's glass untinted, the Sufa's green at its definition's hud_tint (docs/real-hud.md "Combiner glass").
	var tint := float(settings().airframe(tv.player.type).get("hud_tint", 0.0))
	check(
		own != null or glass != null and is_equal_approx(glass.material_override.albedo_color.a, 0.14 * tint),
		"%s: the combiner glass at its tint %s (the F-35I: none)" % [jet, tint]
	)
	var mfd: float = settings().mfd_brightness
	# The F-16s' SYM wheel; the F-35I's HMD and MFD BRT rockers on the pedestal (f35i_controls.json).
	var knobs := (
		{"SYM": "hud_brightness"} if own == null else {"HMD_BRT": "hud_brightness", "MFD_BRT": "mfd_brightness"}
	)
	for node in knobs:
		if own == null:
			await _knob(tv, jet, node, knobs[node])
		else:
			await _rocker(tv, jet, node, knobs[node])
	if own == null:
		await _hud_mode(tv, jet)
	tv.views.snap = null
	settings().hud_brightness = level
	settings().mfd_brightness = mfd
	cp.daylight = light


## A brightness knob of the 3D cockpit (cockpit3d_controls.gd, <model>_controls.json), the head turned to it: hovering
## lights it, the mouse wheel and a drag on it turn it through its command (the HUD key's; the F-35I's MFD knob 216),
## the Settings level `key` follows, the knob turns and the settings file keeps it. The events go in at the window
## (the cockpit's own world: cockpit_origin.gd passes them on).
func _knob(tv: Node, jet: String, node: String, key: String) -> void:
	var c3d = tv.cockpit_3d
	var layer = c3d.clickable if c3d != null else null
	check(layer != null, "%s: the 3D cockpit's clickable controls (%s)" % [jet, layer])
	if layer == null:
		return
	var knob: MeshInstance3D = c3d.find_child(node, true, false)
	var vp: Viewport = tv.get_viewport()  # the window's: the events take the flight's own path to the cockpit
	var at := await _aim(tv, func() -> Vector3: return knob.global_transform * knob.get_aabb().get_center(), 0.0)
	var hover := InputEventMouseMotion.new()
	hover.position = at
	vp.push_input(hover)
	check(knob.material_overlay != null, "%s: hovering %s lights it (at %s)" % [jet, node, at])
	settings().set(key, 0.5)
	c3d._process(0.0)
	var rest := knob.transform.basis
	vp.push_input(_click(at, MOUSE_BUTTON_WHEEL_UP, true))
	check(is_equal_approx(settings().get(key), 0.525), "%s: the wheel up on %s: +2.5 %%" % [jet, node])
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, true))
	var drag := InputEventMouseMotion.new()
	drag.position = at
	drag.relative = Vector2(0, -20)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	vp.push_input(drag)
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, false))
	check(is_equal_approx(settings().get(key), 0.575), "%s: a 20 px drag up on %s: two more steps" % [jet, node])
	c3d._process(0.0)
	check(not knob.transform.basis.is_equal_approx(rest), "%s: %s turned" % [jet, node])
	var kept := float(settings().write_config().get_value("graphics", key))
	check(kept == settings().get(key), "%s: the settings file keeps %s's level (%s)" % [jet, node, kept])
	hover.position = Vector2.ZERO
	vp.push_input(hover)
	check(knob.material_overlay == null, "%s: off %s, unlit" % [jet, node])


## The F-35I's BRT rocker `node` on the pedestal's top strip (f35i.json `controls`, f35i_controls.json "system"):
## hovering lights it; a left press holds it up and steps the Settings level `key` 2.5 % (the HUD key's command, 123,
## or the displays' 216); let go it springs back to its middle (a switch of three positions leaves the wheel to the
## view's zoom); the settings file keeps the level.
func _rocker(tv: Node, jet: String, node: String, key: String) -> void:
	var c3d = tv.cockpit_3d
	var ctl = c3d.clickable if c3d != null else null
	var mi: MeshInstance3D = c3d.find_child(node, true, false) if c3d != null else null
	check(ctl != null and mi != null, "%s: the 3D cockpit's %s rocker" % [jet, node])
	if ctl == null or mi == null:
		return
	var vp: Viewport = tv.get_viewport()
	var at := await _aim(tv, func() -> Vector3: return mi.global_transform * mi.get_aabb().get_center(), 0.0)
	var hover := InputEventMouseMotion.new()
	hover.position = at
	vp.push_input(hover)
	check(mi.material_overlay != null, "%s: hovering %s lights it (at %s)" % [jet, node, at])
	settings().set(key, 0.5)
	c3d._process(0.0)
	var rest := mi.transform.basis
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, true))
	c3d._process(0.0)
	check(is_equal_approx(settings().get(key), 0.525), "%s: a press on %s: +2.5 %%" % [jet, node])
	check(not mi.transform.basis.is_equal_approx(rest), "%s: %s held up" % [jet, node])
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, false))
	c3d._process(0.0)
	check(mi.transform.basis.is_equal_approx(rest), "%s: %s let go: back to its middle" % [jet, node])
	var kept := float(settings().write_config().get_value("graphics", key))
	check(kept == settings().get(key), "%s: the settings file keeps %s's level (%s)" % [jet, node, kept])
	hover.position = Vector2.ZERO
	vp.push_input(hover)
	check(mi.material_overlay == null, "%s: off %s, unlit" % [jet, node])


## The F-16s' HUD DAY / AUTO BRT / NIGHT switch (f16.glb HUD_MODE, command 217): DAY keeps the day level at night,
## NIGHT the floor by day; a click on it steps it down (NIGHT back to DAY), the wheel up toward DAY; the lever turns and
## the settings file keeps it.
func _hud_mode(tv: Node, jet: String) -> void:
	var cp = tv.cockpit
	var c3d = tv.cockpit_3d
	var lever: MeshInstance3D = c3d.find_child("HUD_MODE", true, false) if c3d != null else null
	check(lever != null, "%s: the HUD's DAY / AUTO BRT / NIGHT switch" % jet)
	if lever == null:
		return
	var mode: int = settings().hud_brt_switch
	var light: float = cp.daylight
	settings().hud_brightness = 1.0
	settings().hud_brt_switch = settings().HUD_DAY
	cp.daylight = 0.0
	check(_hud_c(cp) == Color8(40, 255, 50), "%s: DAY at night: the day level (%s)" % [jet, _hud_c(cp)])
	settings().hud_brt_switch = settings().HUD_NIGHT
	cp.daylight = 1.0
	var k := 136.0 / 255.0
	check(_hud_c(cp).is_equal_approx(Color(40.0 / 255.0 * k, k, 50.0 / 255.0 * k)), "%s: NIGHT by day: the floor" % jet)
	settings().hud_brt_switch = settings().HUD_AUTO
	check(_hud_c(cp) == Color8(40, 255, 50), "%s: AUTO by day: the day level" % jet)
	var vp: Viewport = tv.get_viewport()
	var at := await _aim(tv, func() -> Vector3: return lever.global_transform * lever.get_aabb().get_center(), 0.0)
	c3d._process(0.0)
	var rest := lever.transform.basis
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, true))
	vp.push_input(_click(at, MOUSE_BUTTON_LEFT, false))
	check(
		settings().hud_brt_switch == settings().HUD_NIGHT,
		"%s: a click: AUTO to NIGHT (%d)" % [jet, settings().hud_brt_switch]
	)
	c3d._process(0.0)
	check(not lever.transform.basis.is_equal_approx(rest), "%s: the lever thrown" % jet)
	vp.push_input(_click(at, MOUSE_BUTTON_WHEEL_UP, true))
	vp.push_input(_click(at, MOUSE_BUTTON_WHEEL_UP, true))
	vp.push_input(_click(at, MOUSE_BUTTON_WHEEL_UP, true))
	check(settings().hud_brt_switch == settings().HUD_DAY, "%s: the wheel up: to DAY and no further" % jet)
	var kept := int(settings().write_config().get_value("graphics", "hud_brt_switch"))
	check(kept == settings().HUD_DAY, "%s: the settings file keeps the switch (%d)" % [jet, kept])
	settings().hud_brt_switch = mode
	cp.daylight = light


static func _click(at: Vector2, button: MouseButton, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.position = at
	e.button_index = button
	e.pressed = pressed
	return e


## The HUD's colour this moment (the Real HUD's frame made anew: it is kept for the frame).
static func _hud_c(cp) -> Color:
	cp.hud._real_frame = -1
	return cp.hud._hc()


## The heading error to `p` from the jet, degrees (−180, 180]; positive: `p` to the right.
static func _bearing_err(tv: Node, p: Vector2) -> float:
	var w: Vector3 = tv.player_world()
	var brg := rad_to_deg(atan2(p.x - w.x, p.y - w.y))
	return wrapf(brg - float(tv.flight.state().heading), -180.0, 180.0)


## Nose-wheel steering toward the bearing error (rudder right +), the speed held by throttle and brakes.
func _drive(tv: Node, err: float, target_ms: float) -> void:
	tv.scripted_rudder = clampf(err / 25.0, -1.0, 1.0)
	# The F-15s' nosewheel steering button in a tight turn, as a pilot presses it (Shift + M), and again after it.
	var wide: int = tv.flight.switch("nws_high")
	if wide == 0 and absf(err) > 40.0 or wide == 1 and absf(err) < 10.0:
		tv._command([280, 0, 0])
	var v: float = tv.flight.state().speed
	tv.throttle = clampf((target_ms - v) * 0.08, 0.0, 0.6)
	tv.brakes = v > target_ms + 0.5


func _taxi(tv: Node, path: Array, hdg: float, line_up := true) -> bool:
	var i := 0
	var t0: float = tv._sim_time
	var w0: Vector3 = tv.player_world()
	var from := Vector2(w0.x, w0.y)
	while i < path.size():
		if tv._sim_time - t0 > 900.0 or not tv.addon.result.is_empty():  # a clearance fail ends the flight
			return false
		var w: Vector3 = tv.player_world()
		var at := Vector2(w.x, w.y)
		var d := at.distance_to(path[i])
		if d < REACH_M or (i == path.size() - 1 and d < 25.0):
			from = path[i]
			i += 1
			continue
		var turn := d < TURN_M and i + 1 < path.size()
		var leg: Vector2 = path[i] - from
		var along := clampf((at - from).dot(leg.normalized()), 0.0, leg.length())
		var aim: Vector2 = from + leg.normalized() * minf(along + LOOK_M, leg.length())
		var err := _bearing_err(tv, aim)
		# Slow through a turn until the nose is on the new leg.
		# Slow on the last leg's end too, into the lineup (2026-11-13; then Ramon's route ended in a 900 m backtrack).
		var last := i == path.size() - 1 and d < TURN_M
		_drive(tv, err, TURN_MS if turn or absf(err) > 15.0 or last else TAXI_MS)
		await process_frame
	# Stopped on the lineup, then turned onto the runway heading, as a pilot lines up.
	var c: Vector2 = path[-1]
	var dir := Vector2(sin(deg_to_rad(hdg)), cos(deg_to_rad(hdg)))
	while line_up and absf(wrapf(hdg - float(tv.flight.state().heading), -180.0, 180.0)) > 3.0:
		if tv._sim_time - t0 > 900.0 or not tv.addon.result.is_empty():
			return false
		_drive(tv, _bearing_err(tv, c + dir * 150.0), TURN_MS)
		await process_frame
	tv.throttle = 0.0
	tv.brakes = true
	if not tv.addon.result.is_empty():
		return false
	return await _until(tv, func(): return tv.flight.state().speed < 0.5, 30.0)


## The roll on the centreline, the rotation, the climb on the heading, gear up 2 s into the climb. The wheels stay on
## the graded runway until the rotation (no airborne frame below the rotation speed) and leave it once; no sink back:
## no descent from 1 s to 8 s after gear up (the least climb there, 2026-11-16: the Sufa 370–590 fpm, the Barak 1,300,
## the F-35I 1,000–2,000; the pitch hold's gain 0.1: at 0.05 the Sufa's nose sagged to 4° and it sank 120 fpm).
func _roll(tv: Node, id: String, lineup: Vector2, hdg: float) -> void:
	var dir := Vector2(sin(deg_to_rad(hdg)), cos(deg_to_rad(hdg)))
	tv.brakes = false
	tv.flight.set_switch("parking_brake", 0)  # a ground start is held by it
	tv.throttle = takeoff_throttle
	tv._throttle_event()
	var rotate_at: float = rotate_kt if rotate_kt > 0.0 else ROTATE_KT[id]
	var t0: float = tv._sim_time
	var gear_at := INF
	var gear_up_at := INF
	var least_vs := INF  # the least vertical speed (fpm) 1–8 s after gear up
	var resettled := false
	var lift_kt := -1.0  # the speed at the first airborne frame
	var slow_aoa := 0.0  # the most |AoA| shown below 30 kt (the probe's rest: 0°)
	var fast_aoa := []  # [shown, true] AoA from 150 kt
	# A pass holds and the flight goes on: the climb continues until the AoA probe has its samples.
	var going := func():
		return tv.addon.result.is_empty() or tv.addon.result.get("pass", false) and fast_aoa.size() < 60
	var continued := false
	var scale := Engine.time_scale
	var last_pitch := 0.0
	var last_t := t0
	while tv._sim_time - t0 < 120.0:
		# The pass's panel waits for the radio's queued speech, which plays in real time (about 11 s): the wait for it
		# runs on the real clock, or a real window's fast clock spends the 120 s before the panel comes.
		Engine.time_scale = 1.0 if not continued and tv.addon.result.get("pass", false) else scale
		# The climb is probed until 8 s after gear up (gear_up_at: a local, not seen by a lambda's copy).
		var climbing: bool = tv.addon.result.get("pass", false) and tv._sim_time < gear_up_at + 8.0
		if not (going.call() or not continued and tv.addon.result.get("pass", false) or climbing):
			break
		if tv.crashed:
			break
		var done: Node = tv.fe_overlay
		if not continued and done != null and done.page == "accomplished":
			# The pass's panel (after the radio's speech, the jet flown meanwhile): Continue, and the flight goes on.
			check(paused, "%s: the pass pauses under its panel" % id)
			continued = true
			done.find_child("Continue", true, false).pressed.emit()
			await process_frame
			check(tv.fe_overlay == null and not paused, "%s: Continue resumes the flight" % id)
		var st: Dictionary = tv.flight.state()
		if float(st.speed_kt) < 30.0:
			slow_aoa = maxf(slow_aoa, absf(float(st.aoa)))
		elif float(st.speed_kt) > 150.0:
			fast_aoa.append([float(st.aoa), rad_to_deg(float(st.alpha))])
		var w: Vector3 = tv.player_world()
		var along := (Vector2(w.x, w.y) - lineup).dot(dir)
		var herr := wrapf(hdg - float(st.heading), -180.0, 180.0)
		if st.on_ground:
			resettled = resettled or lift_kt >= 0.0
			_drive_roll(tv, _bearing_err(tv, lineup + dir * (along + 300.0)))
			# The pull held to the rotation's pitch (the reference's 12°, sixdof.rs take_off_at), eased by where the
			# pitch rate takes the nose in ROTATE_LEAD s: a firm pull's rate carries it past the tail strike's 15°
			# (airframe.json tail_strike) when the stick is let go only at 12°.
			var rate := (float(st.pitch) - last_pitch) / maxf(tv._sim_time - last_t, 0.001)
			var ease := clampf((ROTATE_PITCH - float(st.pitch) - rate * ROTATE_LEAD) / ROTATE_EASE_DEG, -0.5, 1.0)
			tv.scripted_stick = Vector2(0, rotate_stick * ease if float(st.speed_kt) > rotate_at else 0.0)
		else:
			if gear_at == INF:
				gear_at = tv._sim_time + 2.0
				lift_kt = float(st.speed_kt)
			elif tv._sim_time > gear_at and tv.gear_down:
				tv._toggle_gear()
				gear_up_at = tv._sim_time
			if tv._sim_time - gear_up_at > 1.0 and tv._sim_time - gear_up_at < 8.0:
				least_vs = minf(least_vs, float(st.vs_fpm))
			tv.scripted_rudder = 0.0
			# The rotation's pitch until the gear is up, clear of the runway; then the climb's.
			var aim := ROTATE_PITCH if gear_up_at == INF else CLIMB_PITCH
			var pitch_cmd := clampf((aim - float(st.pitch)) * 0.1, -0.3, 0.5)
			var roll_cmd := clampf((clampf(herr * 2.0, -15.0, 15.0) - float(st.roll)) * 0.03, -0.5, 0.5)
			tv.scripted_stick = Vector2(roll_cmd, pitch_cmd)
		last_pitch = float(st.pitch)
		last_t = tv._sim_time
		await process_frame
	Engine.time_scale = scale
	check(
		lift_kt >= rotate_at and not resettled,
		(
			"%s: on the wheels until the rotation, off once (first airborne at %.0f kt, back on the ground %s)"
			% [id, lift_kt, resettled]
		)
	)
	# The AoA probe (modern-iaf/docs/cockpit.md §5.4): at rest from a standstill, following the flow from 150 kt.
	if not tv.addon.result.get("pass", false):
		return  # a failed take-off (the clearance runs): no climb to probe
	check(
		gear_up_at < INF and not tv.crashed and least_vs > 0.0 and least_vs < INF,
		"%s: climbs after gear up (least %.0f fpm, crashed %s)" % [id, least_vs, tv.crashed]
	)
	check(continued and tv.fe_overlay == null, "%s: the panel does not come back after Continue" % id)
	var shown := fast_aoa.map(func(e): return e[0])
	check(slow_aoa == 0.0, "%s: the AoA rests at 0° below 30 kt (most %.2f°)" % [id, slow_aoa])
	check(
		shown.size() > 30 and shown.max() - shown.min() > 1.0 and absf(fast_aoa[-1][0] - fast_aoa[-1][1]) < 1.0,
		"%s: the AoA moves from 150 kt (%s..%s, last %s)" % [id, shown.min(), shown.max(), fast_aoa.back()]
	)


func _drive_roll(tv: Node, err: float) -> void:
	tv.scripted_rudder = clampf(err / 10.0, -1.0, 1.0)


## The head turned until the point `p()` (world) is straight ahead (camera.rotation = (pitch, −yaw): terrain_view.gd),
## then lifted by `up` (rad); the point on the screen.
func _aim(tv: Node, p: Callable, up: float) -> Vector2:
	var cam: Camera3D = tv.cockpit_3d.camera
	var h := Vector2.ZERO
	for i in 6:  # `p` asked anew each step: the head bends forward looking down (terrain_view.gd LOOK_DOWN_LEAN)
		tv.views.snap = h
		await frames(3)
		var d: Vector3 = cam.global_transform.affine_inverse() * p.call()
		h += Vector2(-atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	tv.views.snap = h + Vector2(0.0, up)
	await frames(3)
	return cam.unproject_position(p.call())


## An F-15: the keys of the F-16's switches do nothing (terrain_view.gd SWITCH_KEYS), its own fuel selector's key works.
func _no_f16_keys(tv: Node) -> void:
	var f = tv.flight
	var was := [f.switch("master_fuel"), f.switch("eng_feed")]
	for cmd in [[231, 1, 0], [232, 0, 0], [270, 1, -1], [270, 2, -1]]:
		tv._command(cmd)
	check(not tv._mpo_key and not tv.cat3, "MANUAL PITCH and STORES CONFIG do nothing")
	check([f.switch("master_fuel"), f.switch("eng_feed")] == was, "MASTER FUEL and ENG FEED do nothing")
	var sel: int = f.switch("fuel_qty15")
	tv._command([270, 3, -1])
	check(sel >= 0 and f.switch("fuel_qty15") != sel, "FUEL QTY SEL turns the F-15's selector")
	tv._command([270, 3, sel])
