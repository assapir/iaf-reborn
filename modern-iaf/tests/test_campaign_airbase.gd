# A campaign day against an Iranian airbase (modern-iaf/docs/campaign-plan.md §3, §9.4 items 5 and 8), headless, on
# a new pilot log: a strike flight of Epic Fury on an airbase's hardened aircraft shelters is picked; its compiled range
# (sim.range) holds the base's four shelters (target_shelter) at their own places, and flown, the range stands them
# on the base, hardened: a 2,000 lb bomb's blast on one only damages it, a penetrator's (the GBU-31(V)3) puts it out
# (campaign-plan.md §9.4 item 5), and the day's results count it.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_campaign_airbase.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const CID := "epic_fury"
## The GBU-31's blast on our damage scale (data/db/weapons/gbu-31.json: power, blast_m).
const POWER := 21450.0
const BLAST_M := 100.0
## The GBU-31(V)3: modern_weapons.gd's record (the BLU-109's fill and penetration on the MK-84).
const PENETRATOR := 1004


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
	# Every target down but the airbases and production: the day plans the airbases (the war's order, SETS).
	for t in war.targets:
		if not String(t).begins_with("shelters_") and not String(t).contains("plant"):
			war.targets[t].left = 0
	IafCampaign.set_state(db, pilot, CID, JSON.stringify(war))
	var day = JSON.parse_string(IafCampaign.day(db, pilot, CID, "f16i", terrain))
	var m := {}
	for p in day.get("packages", []) if day is Dictionary else []:
		for f in p.flights:
			if not m.is_empty() or f.task != "strike" or f.refusal != null:
				continue
			if IafCampaign.pick(db, pilot, CID, int(f.i)) == "":
				var path := IafCampaign.mission(db, pilot, CID, s.disk_path("res://data"), terrain, s.campaign_dir())
				var c: Dictionary = s.load_json(path) if path != "" else {}
				var units: Array = c.get("campaign", {}).get("targets", [])
				if units.any(func(u): return u.get("unit", "") == "target_shelter"):
					m = c
	check(not m.is_empty(), "a strike flight on an airbase")
	if m.is_empty():
		quit()
		return
	var sim: Dictionary = s.load_json(s.campaign_dir().path_join("campaign_day.sim.json")).get("sim", {})
	var shelters: Array = sim.get("range", {}).get("targets", []).filter(func(t): return t.unit == "target_shelter")
	check(shelters.size() == 4, "the compiled base's four shelters: %d" % shelters.size())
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
	var ents: Array = rg.placed.get("targets", []).filter(func(e): return String(e.cid).begins_with("shelters_"))
	check(ents.size() == 4, "the range stands the four shelters: %d" % ents.size())
	if ents.size() != 4:
		quit()
		return
	# Each at its compiled place on the base (on its ground where that has loaded), facing its doors' heading.
	for k in 4:
		var e: Dictionary = ents[k]
		var at: Array = shelters[k].at
		var d := Vector2(e.world.x, e.world.y).distance_to(Vector2(at[0], at[1]))
		check(d < 1.0, "%s at its place (%.1f m off)" % [e.name, d])
		var g = tv.mission_ground(e.world)
		check(g == null or absf(float(e.world.z) - float(g)) < 1.0, "%s on its ground" % e.name)
		check(e.damageable and is_equal_approx(float(e.strength), 24000.0), "%s a target of its strength" % e.name)
		check(is_equal_approx(float(e.get("hardness_m", 0.0)), 1.0), "%s hardened" % e.name)
		# Drawn as the shelter's own model at scale 1: its pad 21.3 m wide and 62.6 m long, its middle 10 m before the
		# shelter's toward the doors (-z), the shelter's middle on the place (targets.py hardened_shelter, ORIGIN)
		var box: AABB = load("res://shared/util/gltf.gd").model_aabb(e.node)
		check(
			(
				absf(box.size.x - 21.3) < 0.5
				and absf(box.size.z - 62.6) < 1.0
				and absf(box.get_center().z + 10.0) < 0.5
				and e.node.scale.is_equal_approx(Vector3.ONE)
			),
			"%s drawn as the shelter model (%s, scale %s)" % [e.name, box, e.node.scale]
		)
	# A 2,000 lb bomb's blast on the first shelter only damages it; a penetrator's puts it out; the war counts it after
	# the flight.
	var me: Dictionary = tv.runtime.player_entity()
	var at: Vector3 = tv.runtime._world_of(ents[0])
	var hit: Array = tv.runtime.area_damage(at, POWER, BLAST_M, me, "bomb")
	check(
		hit.has(ents[0]) and int(ents[0].state) == 1 and float(ents[0].damage) < 0.25,
		"a GBU-31 only damages it (state %d, %.2f)" % [int(ents[0].state), float(ents[0].damage)]
	)
	var w: Dictionary = tv.weapons.db.by_id(PENETRATOR)
	check(
		float(w.get("penetration_m", 0.0)) > 1.0 and float(w.get("power", POWER)) < POWER,
		"the GBU-31(V)3's record: %s" % [w]
	)
	hit = tv.runtime.area_damage(
		at,
		float(w.get("power", 0.0)),
		float(w.get("radius", 0.0)),
		me,
		"bomb",
		null,
		float(w.get("penetration_m", 0.0))
	)
	check(
		hit.has(ents[0]) and int(ents[0].state) >= 3,
		"the shelter a penetrator hit is out (state %d)" % int(ents[0].state)
	)
	var id := String(ents[0].cid)
	var lost: Array = cd.live().units.filter(func(u): return u.id == id and u.lost > 0)
	check(not lost.is_empty(), "the day counts it lost")
	cd.db = db
	cd.finish()
	var res: Dictionary = cd.result.get("results", {})
	var rows: Array = []
	for p in res.get("packages", []):
		rows += p.rows.filter(func(r): return r.picked)
	check(
		rows.size() == 1 and rows[0].result != "missed" and int(rows[0].detail.of[0]) >= 1,
		"the day's results count the shelters down: %s" % [rows]
	)
	var after: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	check(int(after.targets[id].left) <= 3, "the shelter down stays down (%s)" % id)
	IafCampaign.forget(db, pilot, CID)
	quit()
