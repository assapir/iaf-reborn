# The F-15I's A/G delivery modes (docs/f15i.md §4.3, §4.5), headless, its Scramble in the air with a GBU-28 and
# GBU-31(V)3s: the auto acquisition switch aft (command 290) steps CDIP → AUTO → DIRECT, the UFC's A/G DLVRY submenu
# picks the mode and takes the HUD RET depression, window 20 says the mode, a GPS bomb is GUIDED; a hung store stays,
# is passed over and leaves with the jettison.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_dlvry.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func run() -> void:
	await require_data()
	var s := settings()
	s.language = "en"
	s.sim_jet = "f15i"
	s.mpd_frame = true
	var db: String = s.records_db()
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", '{"3": "gbu-31v3", "4": "gbu-31v3", "5": "gbu-28"}')
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start": "air"}
	var id := sim_mission("hatzerim_free")
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble")
	s.free_combat = fc
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", "")
	await frames(2)
	tv.addon.rules = {}  # unscored
	var w = tv.weapons
	var c = tv.cockpit
	for k in 8:
		if w.hud_mode >= 4 and w.stores.current_name().begins_with("GBU-28"):
			break
		w.select_ag()
		await frames(5)
	check(w.delivery_on() and w.ag_submode() == "CCIP", "the GBU-28 in CDIP (%s)" % w.stores.current_name())
	await _window(tv, "CDIP")
	var said := []
	for k in 3:
		said.append(w.delivery_key(0))
	check(said == ["AUTO", "DIRECT", "CDIP"], "the auto acquisition switch aft (%s)" % [said])
	check(w.delivery_key(1) == "", "no fuze page on the F-15I")
	tv._command([290, 0, 0])
	await _window(tv, "AUTO")
	check(c.weapons.get("ag", {}).get("delivery", {}).get("target") != null, "AUTO has the steerpoint")
	# The UFC: MENU twice, PB2 the submenu, 150 then PB2 (HUD RET), PB7 MANUAL, PB8 DIRECT.
	for key in [12, 12, 32, 1, 5, 0, 32, 37]:
		tv._command([250, key, 0])
		await frames(2)
	check(c.depr_mr == 150.0 and c.ag_dlvry == "MAN", "HUD RET 150, MANUAL (%s %s)" % [c.depr_mr, c.ag_dlvry])
	check(c.ufc15_lines()[1].begins_with(" HUD RET 150"), "the UFC shows it (%s)" % [c.ufc15_lines()])
	await _window(tv, "MANUAL")
	tv._command([250, 33, 0])
	await _window(tv, "LADD")
	tv._command([250, 38, 0])
	await _window(tv, "DIRECT")
	# DIRECT releases at once.
	w.master_arm = true
	var n: int = w.stores.total(650, w.stores.current_name())
	w.releasing = true
	w._bomb_space()
	await fly(tv, 0.3)
	w.releasing = false
	check(w.stores.total(650, "GBU-28") < n, "DIRECT releases on the press")
	for k in 8:
		if w.stores.current_name().begins_with("BLU"):
			break
		w.select_ag()
		await frames(5)
	check(
		not w.delivery_on() and w.delivery_key(0) == "",
		"a GPS bomb has no delivery mode (%s)" % w.stores.current_name()
	)
	await _window(tv, "GUIDED")
	# A hung store (training.md §15): the first bomb stays, the next press drops the other, the jettison frees it.
	check(tv.addon.start_failure("hung_store") in [null, ""], "hung_store starts")
	w.release_pairs = false
	w.ripple_qty = 1
	n = w.stores.total(650, w.stores.current_name())
	await _press(tv)
	var hung: int = w.stores.hung
	check(hung >= 0 and w.stores.total(650, w.stores.current_name()) == n, "the first hangs (station %d)" % hung)
	check(int(c.weapons.get("hung", -1)) == hung and "hung_store" in tv.flight.failures().now, "the ARMT format has it")
	await _press(tv)
	check(
		w.stores.hung == hung and w.stores.total(650, w.stores.current_name()) == n - 1, "the next press: another one"
	)
	w.emergency_jettison()
	await frames(3)
	check(w.stores.hung < 0 and w.stores.displayed(hung) == 0, "the jettison frees it")
	s.mpd_frame = false
	tv.queue_free()
	await frames(3)


## One press of the release button.
func _press(tv: Node) -> void:
	tv.weapons.releasing = true
	tv.weapons._bomb_space()
	await fly(tv, 0.3)
	tv.weapons.releasing = false


## Window 20 of the drawn HUD begins with `mode`.
func _window(tv: Node, mode: String) -> void:
	await fly(tv, 0.3)
	var drawn: Dictionary = tv.cockpit.hud.real_hud()
	var seen := []
	for layer in ["field", "outer"]:
		for t in drawn.get(layer, [null, null, []])[2]:
			if (
				String(t).ends_with("RALT")
				or String(t).ends_with("BARO")
				or String(t).ends_with("LAS")
				or String(t).ends_with("AGR")
			):
				seen.append(String(t))
	check(seen.any(func(t): return t.begins_with(mode)), "window 20: %s (%s)" % [mode, seen])
