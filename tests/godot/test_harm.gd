# The HARM (590; docs/weapons.md §11.6): the anti-radiation missile flies the homing motion at the HARM page's
# selected target. Mission 231 for every jet (the seven Jet list jets and the F-35I) with an AGM-88 on station 0
# and a Shrike on station 8: the HARM sensor's scan (docs/mfd.md "HARM (10)") lists two radar-class units 15 and
# 25 km ahead, nearest preselected, Ctrl+Return steps to the other and back; HUD mode 8 shows the diamond and
# "In Range", the launch goes at the selected one and the hit destroys it. The flight model is frozen; the weapons
# run on a scripted sim time. Extras "HARM targets: RWR": only the RWR's active emitters are listed, the selection
# is kept over a refresh and Ctrl+Return steps that list. Mission 322 "Uncle SAM" with "HARM targets: RWR": the dummy
# SA-2 radar (brain −1) never locks, so the RWR never lists it (as the exe), but the HARM page lists it as a searching
# site and the HARM goes at it.
extends "res://../tests/godot/base.gd"

## [Jet list id, F-35I slot, type].
const CASES := [
	[-1, -1, 100], [0, -1, 110], [2, -1, 120], [3, -1, 200], [4, -1, 140], [5, -1, 130], [6, -1, 190], [4, 4, 1000]
]
const HARM := 30
const SHRIKE := 59


func run() -> void:
	# A real-render run (the screenshots) takes the F-16 only.
	for c in CASES if DisplayServer.get_name() == "headless" else CASES.slice(0, 1):
		settings().f35i_slot = c[1]
		settings().jet_id = c[0]
		var tv = await start_mission(231)
		await frames(3)
		var name := "type %d" % c[2]
		check(tv.player.type == c[2], "%s flies mission 231" % name)
		await _case(tv, name, c[2] == 100)
		await _rwr_case(tv, name)
	settings().jet_id = -1
	settings().f35i_slot = -1
	await _uncle_sam()


func _case(tv, name: String, shots: bool) -> void:
	var w = airborne_case(tv, [HARM, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, SHRIKE, 1, 25, 235, 33, 90, 34, 60])
	var t := 1.0
	# A ground unit (a radar's class) 15 km ahead on the terrain; every other unit hidden.
	var sites := _radar_units(tv, 2)
	check(sites.size() == 2, "%s: two radar-class units" % name)
	if sites.size() < 2:
		return
	var site: Dictionary = sites[0]
	var p := _place(tv, w, site, w.own(), 15000.0)
	_place(tv, w, sites[1], w.own(), 25000.0)
	w.update(t)
	w.nav_key(0)
	w.stores.cur = 0
	w.select_ag()  # '['
	t += 0.05
	w.update(t)
	check(
		w.master == 4 and w.hud_mode == 8 and tv.cockpit.mfds.any(func(m): return m.page == 10),
		"%s: AGM88 selected: master 4, HUD mode 8, the HARM page" % name
	)
	var cp = tv.cockpit
	check(
		cp.harm.list.size() == 2 and cp.harm.list[0].selected and w.harm.selected == site.key,
		"%s: the HARM page lists both, the nearest preselected" % name
	)
	w.harm_next()
	check(w.harm.selected == sites[1].key, "%s: Ctrl+Return: the next target" % name)
	w.harm_next()
	check(w.harm.selected == site.key, "%s: Ctrl+Return wraps to the first" % name)
	t += 0.05
	w.update(t)
	var wp: Dictionary = cp.weapons
	check(wp.get("harm_point") != null and cp.harm.in_range, "%s: the HUD diamond on the emitter, In Range" % name)
	if shots:
		await frames(2)
		tv.views.set_cockpit(tv.views.COCKPIT)
		await frames(2)
		await _save("harm_hud.png")
	w.fire_selected()
	w.release_selected()
	check(
		w.missiles.size() == 1 and w.missiles[0].target_key == site.key and int(w.missiles[0].weapon.type) == 590,
		"%s: the HARM launched at the emitter" % name
	)
	var terminal := false
	var site_scene: Vector3 = site.node.global_position
	for i in 1200:
		t += 0.05
		w.update(t)
		if shots and i == 40:
			await frames(2)
			await _save("harm_flight.png")
		if shots and not terminal and not w.missiles.is_empty() and (w.missiles[0].position(t) - p).length() < 1200.0:
			terminal = true
			tv.views.set_two(w.missiles[0].get_meta("node"), site.node)
			await frames(3)
			await _save("harm_terminal.png")
		if w.missiles.is_empty():
			break
	check(
		w.missiles.is_empty() and int(site.state) != 1,
		"%s: the HARM hit the emitter (state %d)" % [name, int(site.state)]
	)
	if shots:
		var mark := Node3D.new()
		tv.add_child(mark)
		mark.global_position = site_scene
		tv.views.set_circle(mark, 120.0, tv.views.WRECK)
		await frames(6)
		await _save("harm_hit.png")
		tv.views.set_cockpit(tv.views.COCKPIT)
		mark.queue_free()
	# The Shrike (590 too): nothing left in the list (the far unit hidden), it flies at the point 7 km ahead
	# (_fireEndVec).
	sites[1].visible = false
	tv.runtime.unit_serial += 1  # units shown / hidden: the store (IafEntities) reads them again
	w.select_ag()  # '[': the next AG store
	t += 2.1
	w.update(t)
	check(w.stores.current_name() == "SHRIKE" and w.hud_mode == 8, "%s: SHRIKE: HUD mode 8" % name)
	w.fire_selected()
	w.release_selected()
	check(
		w.missiles.size() == 1 and not w.missiles[0].has_target,
		"%s: no emitter: the SHRIKE flies at its end point" % name
	)


## Extras "HARM targets: RWR": the far unit locks the jet (an RWR emitter), the near one is silent.
func _rwr_case(tv, name: String) -> void:
	settings().harm_targets = "rwr"
	var w = airborne_case(tv, [HARM, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, SHRIKE, 1, 25, 235, 33, 90, 34, 60])
	var t := 1.0
	var sites := _radar_units(tv, 2)
	if sites.size() < 2:
		settings().harm_targets = "original"
		return
	# The second airborne case starts 3000 m higher: farther out to stay inside the ±15° cone.
	_place(tv, w, sites[0], w.own(), 25000.0)
	_place(tv, w, sites[1], w.own(), 35000.0)
	w.update(t)
	w.rwr.lock(sites[1].key)
	w.nav_key(0)
	w.stores.cur = 0
	w.select_ag()
	t += 0.05
	w.update(t)
	check(
		w.harm.list.size() == 1 and w.harm.selected == sites[1].key, "%s: RWR source: only the emitter is listed" % name
	)
	w.rwr.lock(sites[0].key)
	t += 2.1  # the RWR's refresh recaptures
	w.update(t)
	check(
		w.harm.list.size() == 2 and w.harm.selected == sites[1].key,
		"%s: RWR source: both emitters, the selection kept" % name
	)
	w.harm_next()
	check(w.harm.selected == sites[0].key, "%s: RWR source: Ctrl+Return steps (wraps to the nearest)" % name)
	settings().harm_targets = "original"


## Mission 322: the SA-2 radar 15 km ahead with "HARM targets: RWR".
func _uncle_sam() -> void:
	settings().harm_targets = "rwr"
	var tv = await start_mission(322)
	await frames(3)
	var w = airborne_case(tv, [HARM, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, SHRIKE, 1, 25, 235, 33, 90, 34, 60])
	var site: Dictionary = {}
	for e in tv.runtime.entities.values():
		if e.name == "RADARSA2 radar":
			site = e
	check(not site.is_empty() and tv.ai.combat.brain_of(site) == null, "322: the SA-2 radar, no brain")
	if site.is_empty():
		settings().harm_targets = "original"
		return
	_place(tv, w, site, w.own(), 15000.0)
	var t := 1.0
	for i in 400:  # 20 s of the ground units' sensors and brains
		t += 0.05
		tv.ai.combat.update(t)
	w.update(t)
	check(w.rwr._find(site.key) < 0, "322: the SA-2 radar never locks: not on the RWR")
	w.nav_key(0)
	w.stores.cur = 0
	w.select_ag()
	t += 0.05
	w.update(t)
	check(w.harm.selected == site.key, "322: RWR source: the SA-2 radar listed and preselected (%s)" % [w.harm.list])
	w.fire_selected()
	w.release_selected()
	check(w.missiles.size() == 1 and w.missiles[0].target_key == site.key, "322: the HARM launched at the SA-2 radar")
	settings().harm_targets = "original"
