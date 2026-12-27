# The F-15s' checklist cards on their 3D cockpits (the Ra'am's and the Baz's, modern-iaf/docs/training.md §12): from the
# cold jet of its check ride (<jet>_ground_check), every card item is worked by real clicks on the cockpit's controls,
# in the card's order
# (test_mvp.gd _do_item, as the lessons' runs; the start-up's power, JFS and engines too; the light knobs by the
# wheel), and each switch reaches the position the card asks for. The taxi, take-off and landing items are checked on
# the ground: their switches, not the flight (the gear handle and the throttle to OFF are the lessons' own). Then the
# start's sounds: the canopy's own clip, the F-15's JFS and both engines' loops.
# Before it, every control and lamp of the cockpit's tables has its record and its part in the model.
# The clicks act once a frame: run it with `--fixed-fps 60` (test_checklist_card.gd).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_raam_card_switches.gd --log-file <temp> [-- --jet f15c]
extends "res://tests/test_mvp.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-raam-card-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	var args := OS.get_cmdline_user_args()
	var only := args[args.find("--jet") + 1] if args.has("--jet") else ""
	for jet in ["f15i", "f15c"]:
		if only == "" or only == jet:
			await _card(jet)


## Every control of the cockpit's table that works a system has its record and its part in the model (one without a
## record is left out with an error, cockpit3d_controls.gd setup), every lamp its part; the AMAD FIRE light presses.
func _records(tv: Node, jet: String) -> void:
	var c3d = tv.cockpit_3d
	var bound := {}
	for e in c3d.clickable._controls:
		bound[String(e[0].name)] = e[1]
	var rows: Dictionary = c3d._rows
	var systems := rows.keys().filter(func(k): return rows[k] is Dictionary and rows[k].has("system"))
	var missing := systems.filter(func(k): return not bound.has(k) or not bound[k].has("prop"))
	check(systems.size() > 40 and missing.is_empty(), "%s: every control has its record (missing %s)" % [jet, missing])
	var dark: Array = c3d.meta.lamps.keys().filter(func(k): return c3d._cabin.find_child(k, true, false) == null)
	check(dark.is_empty(), "%s: every lamp has its part (missing %s)" % [jet, dark])
	for on in [1, 0]:
		c3d.clickable.press(bound.get("lamp_amad_fire", {}))
		c3d.clickable.release()
		await fly(tv, 0.2)
		check(tv.flight.switch("amad_push") == on, "%s: the AMAD FIRE light pressed (%d)" % [jet, on])


func _card(jet: String) -> void:
	var tv := await _start(jet + "_ground_check", true)
	tv.addon.rules = {}  # unscored: the items are worked out of the flight's order
	Engine.time_scale = 1.0
	await fly(tv, 1.0)
	await _records(tv, jet)
	var card = tv.addon.card
	var d: Dictionary = settings().load_json("res://data/checklists/%s.json" % jet)
	var n := 0
	var jfs_heard := false  # the JFS's sound playing after some card item (between or during the starts)
	for sec in d.sections:
		for it: Dictionary in sec.items:
			var c: Dictionary = it.get("check", {})
			if c.is_empty() or c.has("throttle_off") or c.has("gear"):
				continue
			if it.id == "jfs_off":  # JFS READY goes out by itself at the generators: a lamp, no click
				var lit := func() -> bool: return not bool(tv.cockpit_3d.lamps_lit.get("jfs_run", false))
				check(await _until(tv, lit, 120.0), "JFS READY out")
			if it.id == "avionics":  # the displays' rockers and the HUD's knob need the generators (start.rs)
				check(await _until(tv, func(): return tv.cockpit.power == 2, 120.0), "the generators on line")
				var h := String(tv.addon.kneeboard.hint())  # the F-16's AVIONIC POWER switches are not this jet's
				var now := String(card.current().get("id", ""))
				check(now == "avionics" and h == "", 'the displays\' step names no F-16 switch (%s: "%s")' % [now, h])
			await _do_item(tv, it, false)
			jfs_heard = jfs_heard or tv.sounds._jfs != null
			if it.id == "starter":  # the JFS turning: the engine monitor shows RPM and TEMP (TO p. 1-13)
				var on_jfs := func() -> bool: return bool(tv.flight.twin_power().jfs_gen)
				check(await _until(tv, on_jfs, 30.0), "the JFS generator runs")
			if it.id == "starter" and jet == "f15i":  # (the Baz has round gauges)
				var emd: Array = tv.flight.instruments([]).get("emd", [])
				var main := bool(tv.flight.twin_power().main)
				check(
					emd.size() == 2 and emd.all(func(e): return e[0][0] != "" and (main or e[0][2] == "")),
					"the engine monitor display on the JFS start: RPM shown, FF only with the main buses (%s)" % [emd]
				)
			for k in c.get("set", {}):
				check(card.at(k, c.set[k]), "%s: %s at %s (%s)" % [it.id, k, c.set[k], card.record(k).get("prop")])
			if it.id == "hud_on":  # no avionics master: the three rockers and the HUD's knob are the avionics step
				check(tv.flight.start_on("avionics"), "the avionics on by the rockers and the HUD's knob")
			for k in c.get("test", {}):
				check(card.seen(k, float(c.test[k])), "%s: %s seen at %s" % [it.id, k, c.test[k]])
			n += 1
	check(n > 30, "the card's switch items worked (%d)" % n)
	# Its sounds (modern-iaf/docs/sound.md §1.4, §1.7): the hydraulic canopy's own clip, the F-15's JFS for both
	# engines, wound down once both run, and each engine's own loop.
	var snd = tv.sounds
	check(snd.played.has("SFX_DOOR_CLOSE/F15"), "%s: the canopy closes with the F-15's own sound" % jet)
	check(snd.played.has("SFX_JFS_F15/None") and jfs_heard, "the F-15's JFS heard during the start")
	var st: Dictionary = tv.flight.state()
	var phases := PackedStringArray(st.get("twin_phase", []))
	check(phases == PackedStringArray(["running", "running"]), "both engines running (%s)" % [phases])
	check(await _until(tv, func(): return snd._jfs == null, 15.0), "the JFS wound down with both engines running")
	check(snd._engine.playing and snd._engine2.playing, "each engine plays its own loop")
	tv.addon.result = {"pass": true}  # not flown on: no sortie logged at the exit
