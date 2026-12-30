# A campaign day against a command post in Tehran (modern-iaf/docs/campaign-plan.md §16.10), headless, on a new pilot
# log: the range's building stands on ground free of the town's own (its record's `clear_m`, range.gd clear_ground),
# with the town round it.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_campaign_buildings.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const CID := "epic_fury"
const POSTS := ["irgc_hq", "af_command"]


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
	for t in war.targets:  # only the command posts stand: the day plans them
		if not String(t) in POSTS:
			war.targets[t].left = 0
	IafCampaign.set_state(db, pilot, CID, JSON.stringify(war))
	var day = JSON.parse_string(IafCampaign.day(db, pilot, CID, "f16i", terrain))
	var found := false
	for p in day.get("packages", []) if day is Dictionary else []:
		for f in p.flights:
			if found or f.task != "strike" or f.refusal != null:
				continue
			if IafCampaign.pick(db, pilot, CID, int(f.i)) == "":
				found = IafCampaign.mission(db, pilot, CID, s.disk_path("res://data"), terrain, s.campaign_dir()) != ""
	check(found, "a strike flight on a command post")
	if not found:
		return
	var fly: GDScript = load("res://flight/fly.gd")
	check(fly.prepare(s.CAMPAIGN_MENU_ID), "Fly.prepare takes the day's mission")
	var tv: Node = await start_mission(s.CAMPAIGN_MENU_ID)
	s.invulnerable = true
	var rg: Node = tv.find_child("SimFlight", true, false).get_node("Range")
	var posts: Array = rg.spec.targets.filter(func(t): return t.unit in ["target_building", "target_af_command"])
	check(not posts.is_empty(), "the compiled range has the building (%d)" % posts.size())
	for t in posts:
		var at := Vector3(t.at[0], t.at[1], 0.0)
		var sp: Vector3 = tv.world_to_scene(Vector3(at.x, at.y - 1500.0, 3500.0))
		tv.rig.position = sp
		tv.flight.start(s.own_dir(), tv.player.fm_section, sp, Vector3.ZERO, Vector3(0, 0, -200), airborne_flags())
		tv.gear_down = false
		await ground_streamed(tv, 60000, 30)
		var size: Array = s.load_json("res://data/db/units/%s.json" % t.unit).clear_m
		var inside := 0
		var outside := 0
		for x in range(-300, 301, 10):
			for y in range(-300, 301, 10):
				# the clearing's own frame: across and along its heading
				var o := Vector2(x, y).rotated(-deg_to_rad(float(t.heading)))
				if IafScenery.top(at + Vector3(o.x, o.y, 0.0)) > 0.0:
					if absf(x) < size[0] / 2.0 and absf(y) < size[1] / 2.0:
						inside += 1
					else:
						outside += 1
		check(outside > 20, "%s: the town round it (%d points)" % [t.unit, outside])
		check(inside == 0, "%s: none of the town on its ground (%d points)" % [t.unit, inside])
