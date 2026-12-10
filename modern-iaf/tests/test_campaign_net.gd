# A campaign day against an S-300 area (modern-iaf/docs/campaign-plan.md §9.4 item 2), headless, on a new pilot log:
# a flight of Epic Fury whose day's mission holds a standing S-300 battery is picked; its compiled mission's range
# (sim.range) holds the battery's network, and flown, the range stands the network over the area's sites
# (range.gd, air_defence.gd spawn_net).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_campaign_net.gd --log-file <temp>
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
	var path := ""
	var m := {}
	# Day 1 of wars by seed until a flight's mission meets an S-300 battery.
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
				path = IafCampaign.mission(db, pilot, CID, s.disk_path("res://data"), terrain, s.campaign_dir())
				var c: Dictionary = s.load_json(path) if path != "" else {}
				if not c.get("campaign", {}).get("nets", []).is_empty():
					m = c
		if not m.is_empty():
			break
	check(not m.is_empty(), "a day against an S-300 battery")
	if m.is_empty():
		quit()
		return
	var sim: Dictionary = s.load_json(s.campaign_dir().path_join("campaign_day.sim.json")).get("sim", {})
	var nets: Array = sim.get("range", {}).get("nets", [])
	check(
		nets.size() == 1 and nets[0].radar.size() == 2 and nets[0].post.size() == 2, "the compiled network: %s" % [nets]
	)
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
	# The sites stand once their ground has loaded, far in Iran: placed here at once (each on the ground found, else 0).
	if rg.placed.get("sites", []).is_empty():
		rg._place_sites()
	# Loaded at run time: a preload compiles it before the Settings autoload exists.
	var ad: Node = load("res://shared/ai/air_defence.gd").of(tv)
	check(rg.placed.nets.size() == 1 and rg.placed.nets[0].size() == 2, "the network's radar and post placed")
	check(
		ad.nets.size() == 1 and ad.nets[0].sites.size() == m.campaign.sites.size(),
		"the network over every site of the area"
	)
	IafCampaign.forget(db, pilot, CID)
	quit()
