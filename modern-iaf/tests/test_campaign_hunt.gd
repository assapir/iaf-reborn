# A campaign day's launcher hunt (modern-iaf/docs/campaign-plan.md §9.4 items 3-4; docs/ai.md §29), headless, on a new
# pilot log: a hunt flight of Epic Fury is picked; its compiled range (sim.range) holds the launchers with their `tel`,
# and flown, the range stands each in its hide (unseen, out of reach), drives one out (seen, a target), draws a boost
# and hands its loss to the day (campaign_day.gd live).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_campaign_hunt.gd --log-file <temp>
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
	IafCampaign.forget(db, pilot, CID)
	IafCampaign.start(db, pilot, CID)
	IafCampaign.prologue_flown(db, pilot, CID)
	var war: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	# Every target down but the launchers: the day plans their hunt.
	for t in war.targets:
		if not String(t).begins_with("launchers"):
			war.targets[t].left = 0
	IafCampaign.set_state(db, pilot, CID, JSON.stringify(war))
	var day = JSON.parse_string(IafCampaign.day(db, pilot, CID, "f16i", terrain))
	var m := {}
	for p in day.get("packages", []) if day is Dictionary else []:
		for f in p.flights:
			if not m.is_empty() or f.task != "hunt" or f.refusal != null:
				continue
			if IafCampaign.pick(db, pilot, CID, int(f.i)) == "":
				var path := IafCampaign.mission(db, pilot, CID, s.disk_path("res://data"), terrain, s.campaign_dir())
				m = s.load_json(path) if path != "" else {}
	check(not m.is_empty(), "a hunt flight's mission")
	if m.is_empty():
		quit()
		return
	var sim: Dictionary = s.load_json(s.campaign_dir().path_join("campaign_day.sim.json")).get("sim", {})
	var tels: Array = sim.get("range", {}).get("targets", []).filter(func(t): return t.has("tel"))
	check(not tels.is_empty() and float(tels[0].tel.out_s) >= 0.0, "the compiled launchers: %s" % [tels.slice(0, 1)])
	var fly: GDScript = load("res://flight/fly.gd")
	check(fly.prepare(s.CAMPAIGN_MENU_ID), "Fly.prepare takes the day's mission")
	var tv: Node = await start_mission(s.CAMPAIGN_MENU_ID)
	var sf: Node = tv.find_child("SimFlight", true, false)
	var rg: Node = sf.get_node_or_null("Range") if sf != null else null
	var cd: Node = sf.get_node_or_null("CampaignDay") if sf != null else null
	check(rg != null and cd != null, "the range and the day")
	if rg == null or cd == null:
		quit()
		return
	await frames(20)
	var ents: Array = rg.placed.get("targets", []).filter(func(e): return e.has("tel"))
	check(ents.size() == tels.size(), "every launcher placed: %d of %d" % [ents.size(), tels.size()])
	if ents.is_empty():
		quit()
		return
	var e: Dictionary = ents[0]
	check(not e.visible and not e.damageable, "in its hide: unseen and out of reach")
	# Out now: seen, a target, driving to its launch point.
	var now := float(tv.runtime.now)
	e.tel = IafTel.create(e.world, now, 1, 270.0)
	var from: Vector3 = e.world
	await frames(30)
	check(e.visible and e.damageable, "out of its hide: seen and a target")
	check(e.world.distance_to(from) > 0.1 or float(tv.runtime.now) <= now, "it drives: %s" % [e.world - from])
	# Its missile's boost drawn: the model over it, gone with the boost.
	rg._boost(e, {"pos": e.world + Vector3(0, 0, 500), "vel": Vector3(0, 50, 200), "age": 2.0})
	check(e.get("boost_node") != null and e.boost_node.is_inside_tree(), "the boost's missile drawn")
	rg._boost(e, null)
	check(not e.has("boost_node"), "the boost gone")
	# Destroyed in the open: it stays down, and the day counts it lost.
	tv.runtime.set_damage_level(e, 3)
	await frames(5)
	check(e.get("tel_down", false), "the launcher down")
	var lost: Array = cd.live().units.filter(func(u): return u.id == e.cid and u.lost > 0)
	check(not lost.is_empty(), "the day counts it lost: %s" % [cd.live().units])
	IafCampaign.forget(db, pilot, CID)
	quit()
