# Modern IAF's launches, bursts and chaff each play their own sound (modern-iaf/docs/sound.md §1.15), headless in the
# Sufa on its weapons range: the own rail launch, an ejector's, a cold and a shoulder launch heard from where they left
# with the motor's loop held until it lights, the bursts by the warhead, a cannon round, the chaff; the F-15s' engine
# rows (§1.16).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_launch_sounds.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const CHAFF := 540  # stores.gd CHAFF (preloading it here compiles it before the Settings autoload)
const ADIR := 1000  # the F-35I's type code: its bays (stations C, D, F, G) eject


func run() -> void:
	await require_data()
	var s := settings()
	var id := sim_mission("ramon_range")
	load("res://flight/fly.gd").prepare(id)
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	tv.addon.out_dir = DirAccess.create_temp("modern-iaf-ls", false).get_current_dir()
	tv.addon.result = {"pass": true}
	s.invulnerable = true
	await fly(tv, 0.5)
	var w = tv.weapons
	var played: Array = tv.sounds.played
	var recs := {}
	for r in w.db.weapons.values():
		recs[String(r.name)] = r
	var o: Dictionary = w.own()
	var near: Vector3 = o.pos + o.fwd * 300.0

	var own = w.launch_homing(recs["AIM-9M"], near, o, "", 1.0, w._me())
	w.launch_sound(own, 0)
	check(played.has("SFX_AIRCRAFT_FIRED_WEAPON/LAUNCH_RAIL"), "the own missile off its rail")
	check(own.get_meta("sound").playing, "its motor's loop at once")

	# [record, the name it flies under, launcher, station, sound]
	for c in [
		["AIM-120", "AIM-120", {"key": "x", "type_code": ADIR}, 2, "LAUNCH_EJECT"],
		["AIM-120", "AIM-120", {"key": "x", "type_code": ADIR}, 0, "LAUNCH_RAIL"],
		["AIM-120", "48N6E2", {"key": "x"}, -1, "LAUNCH_COLD"],
		["AIM-9M", "IGLA", {"key": "x", "shoulder": true}, -1, "LAUNCH_SHOULDER"],
	]:
		var rec: Dictionary = recs[c[0]].duplicate()
		rec.name = c[1]
		var n: int = played.count(c[4] + "/far")
		var mis = w.launch_homing(rec, near, o, "", 1.0, c[2])
		w.launch_sound(mis, c[3])
		var loop = mis.get_meta("sound")
		check(loop.playing == (c[4] == "LAUNCH_RAIL"), "%s: the loop waits for the motor" % c[4])
		await fly(tv, 2.5)
		check(played.count(c[4] + "/far") == n + 1, "%s from station %d: %s" % [c[1], c[3], c[4]])
		check(not is_instance_valid(loop) or loop.playing, "%s: the motor is lit" % c[4])

	near = w.own().pos
	w._burst_sound("OST_BOMB", recs["MK-84"], near)
	w._burst_sound("OST_BOMB", recs["MK-82"], near)
	w._burst_sound("OST_RADARMISSILE", recs["AIM-120"], near)
	w.gun_hit_effect(near)
	await fly(tv, 0.5)
	check(played.count("BURST_LARGE/far") == 1, "a 2,000 lb bomb's burst")
	check(played.count("BURST_SMALL/far") >= 2, "a 500 lb bomb's and a missile's")
	check(played.count("BURST_SHELL/far") >= 1, "a cannon round's hit")

	w.release_decoy(CHAFF, w.own().pos, w.own(), "x", false, 1.0)
	check(played.has("SFX_AIRCRAFT_FIRED_WEAPON/CHAFF"), "the chaff's own sound")

	for j in ["f15i", "f15c"]:
		check(s.airframe_def(j).get("engine_sound", "") == "F15", "%s: the F-15's engine" % j)
	for code in ["SFX_START_ENGINE", "SFX_DRY_THRUST", "SFX_AFTERBURNER_THRUST"]:
		check(tv.sounds._engine_table(code).get("sub1") == "None", "the Sufa's %s" % code)
		tv.sounds._engine_sub = "F15"
		var r: Dictionary = tv.sounds._engine_table(code)
		tv.sounds._engine_sub = "None"
		check(r.get("sub1") == "F15" and tv.sounds.table.stream(r) != null, "the F-15s' %s" % code)
