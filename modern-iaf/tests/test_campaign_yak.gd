# A campaign day over Tehran (modern-iaf/docs/campaign-plan.md §3, §9.4 item 2), headless, on a new pilot log: a flight
# of Epic Fury whose target is in Tehran is picked; its compiled mission's range (sim.range) holds the area's patrol,
# and flown, the range puts the pair of Yak-130s in the air on their station over the city (range.gd
# `_place_flights`, ai_flights.gd `cap_pair`): each on its own plane and 6-DoF, at the station's height, on the
# player's enemy side, with its two R-73s and no radar, flown by the enemy brain on its CAP. The CPU per AI jet per
# frame at time scale 1 is printed (X5).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_campaign_yak.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const CID := "epic_fury"


func run() -> void:
	var s := settings()
	if not s.has_converted("terrain/iran/meta.json"):
		print("NEEDS DATA: this test flies the Epic Fury map (iaf-sim terrain-iran)")
		return
	load("res://tests/test_front_end.gd").fixture(s)
	var db: String = s.records_db()
	var pilot: int = s.pilot()
	var terrain: String = s.converted("terrain/israel").get_base_dir()
	var m := {}
	# Day 1 of wars by seed until a flight's mission is over Tehran.
	for seed in 20:
		IafCampaign.forget(db, pilot, CID)
		IafCampaign.start(db, pilot, CID)
		IafCampaign.prologue_flown(db, pilot, CID)
		var war: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
		war.seed = seed
		# The air defences of the west down: the day plans the S-300 areas (Tehran, Isfahan).
		for t in war.targets:
			var id := String(t)
			var west := id.contains("kermanshah") or id.contains("tabriz") or id.contains("hamadan")
			if west and not id.begins_with("launchers"):
				war.targets[t].left = 0
		IafCampaign.set_state(db, pilot, CID, JSON.stringify(war))
		var day = JSON.parse_string(IafCampaign.day(db, pilot, CID, "f16i", terrain))
		for p in day.get("packages", []) if day is Dictionary else []:
			for f in p.flights:
				if not m.is_empty() or f.refusal != null or IafCampaign.pick(db, pilot, CID, int(f.i)) != "":
					continue
				var path := IafCampaign.mission(db, pilot, CID, s.disk_path("res://data"), terrain, s.campaign_dir())
				var c: Dictionary = s.load_json(path) if path != "" else {}
				if not c.get("campaign", {}).get("flights", []).is_empty():
					m = c
		if not m.is_empty():
			break
	check(not m.is_empty(), "a day over Tehran")
	if m.is_empty():
		quit()
		return
	var sim: Dictionary = s.load_json(s.campaign_dir().path_join("campaign_day.sim.json")).get("sim", {})
	var fl: Array = sim.get("range", {}).get("flights", [])
	check(fl.size() == 1 and fl[0].unit == "yak130" and fl[0].jets.size() == 2, "the compiled patrol: %s" % [fl])
	if fl.is_empty():
		quit()
		return
	var fly: GDScript = load("res://flight/fly.gd")
	check(fly.prepare(s.CAMPAIGN_MENU_ID), "Fly.prepare takes the day's mission")
	var tv: Node = await start_mission(s.CAMPAIGN_MENU_ID)
	var sf: Node = tv.find_child("SimFlight", true, false)
	var rg: Node = sf.get_node_or_null("Range") if sf != null else null
	check(rg != null, "the range")
	if rg == null:
		quit()
		return
	await frames(20)
	check(rg.placed.get("flights", []).is_empty(), "no patrol in the air while the jet is far (%d km)" % _km(tv, fl[0]))
	# Placed here at once: the sites once their ground has loaded, far in Iran; the patrol once the jet is near.
	if rg.placed.get("sites", []).is_empty() and not rg.spec.get("sites", []).is_empty():
		rg._place_sites()
	rg._place_flights()
	check(rg.placed.flights.size() == 1, "the patrol in the air")
	if rg.placed.flights.is_empty():
		quit()
		return
	var f: Dictionary = tv.ai.enemy_flights[-1]
	var mine := int(tv.runtime.player_entity().get("side", 2))
	var station := Vector3(fl[0].station[0], fl[0].station[1], fl[0].station[2])
	for mm in f.members:
		var e: Dictionary = mm[1]
		var st: Dictionary = e.pilot.flight.state()
		check(
			e.pilot.plane == "yak130" and int(e.type_code) == 1030,
			"its plane and type: %s, %d" % [e.pilot.plane, e.type_code]
		)
		check(not bool(st.on_ground) and bool(st.engine_on), "#%d in the air, its engines running" % mm[0])
		check(absf(float(e.world.z) - station.z) < 300.0, "#%d at the station's height (%.0f m)" % [mm[0], e.world.z])
		check(int(e.side) != mine, "#%d on the player's enemy side" % mm[0])
		check(st.has("tef"), "#%d on its 6-DoF" % mm[0])
		var u = tv.ai.combat.units.get(e.key)
		var aa := func(t: int): return u.stations.filter(func(x): return int(x.w.get("type", 0)) == t and x.count > 0)
		check(
			u != null and aa.call(570).size() + aa.call(580).size() == 2 and aa.call(610).is_empty(),
			"#%d carries its two R-73s" % mm[0]
		)
	check(not tv.ai.has_radar(1030) and tv.ai.has_radar(1020), "the Yak-130 has no radar, the MiG-29A has")
	if not f.net.is_empty():
		print("the patrol on the area's network")
	# The CPU per AI jet per frame at time scale 1 (X5), 10 s on station.
	tv.ai.cost_us = 0
	tv.ai.cost_frames = 0
	await fly(tv, 10.0)
	var ms: float = tv.ai.cost_us / 1000.0 / maxi(tv.ai.cost_frames, 1) / maxi(tv.ai.pilots.size(), 1)
	print("X5: %.3f ms per AI jet per frame (CPU; %d jets, %d frames)" % [ms, tv.ai.pilots.size(), tv.ai.cost_frames])
	check(String(f.ai.state(1).phase) == "cap", "the lead on its CAP: %s" % [f.ai.state(1)])
	IafCampaign.forget(db, pilot, CID)
	quit()


func _km(tv: Node, f: Dictionary) -> int:
	var w: Vector3 = tv.player_world()
	return int(Vector2(w.x, w.y).distance_to(Vector2(f.station[0], f.station[1])) / 1000.0)
