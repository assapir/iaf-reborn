# A campaign day's flight (modern-iaf/docs/campaign-plan.md §7.3, §7.4, §9.3), headless, on a new pilot log: Epic
# Fury's day 1 (its air defences already down, so the day hunts launchers) planned and its picked flight's mission
# written and compiled (IafCampaign.mission); flown (Fly.prepare of the day's menu id): the player's four-ship at its
# base, the target's area placed with each unit's campaign id (range.gd) and the day's end node (campaign_day.gd);
# the flight not ended writes nothing; a target's unit destroyed in the air and the flight ended: the war has it
# down and moves to day 2, the sortie is logged with its debrief record.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_campaign_day.gd --log-file <temp>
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
	IafCampaign.forget(db, pilot, CID)
	IafCampaign.start(db, pilot, CID)
	IafCampaign.prologue_flown(db, pilot, CID)
	# The air defences down: day 1 plans the launchers (vehicles the range stands at once, far from the loaded ground).
	var war: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	for t in war.targets:
		if String(t).begins_with("tor_") or String(t).begins_with("s300_") or String(t).begins_with("zsu_"):
			war.targets[t].left = 0
		if String(t).begins_with("radar_"):
			war.targets[t].left = 0
	check(IafCampaign.set_state(db, pilot, CID, JSON.stringify(war)), "the war set up")
	var terrain: String = s.converted("terrain/israel").get_base_dir()
	var day = JSON.parse_string(IafCampaign.day(db, pilot, CID, "f16i", terrain))
	check(day is Dictionary and not day.get("packages", []).is_empty(), "day 1 planned")
	var path: String = IafCampaign.mission(db, pilot, CID, s.disk_path("res://data"), terrain, s.campaign_dir())
	check(path != "" and FileAccess.file_exists(s.campaign_dir().path_join("campaign_day.sim.json")), "written")
	var m: Dictionary = s.load_json(path)
	check(m.get("route", []).any(func(p): return p.get("target", false)), "its target steerpoint")
	check(m.get("loadout", {}).values().has("gbu-12"), "its hunt load: the laser bombs")
	var units: Array = m.get("campaign", {}).get("targets", [])
	check(not units.is_empty(), "the target's units in the mission")
	var before: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	var fly: GDScript = load("res://flight/fly.gd")
	check(fly.prepare(s.CAMPAIGN_MENU_ID), "Fly.prepare takes the day's mission")
	var tv: Node = await start_mission(s.CAMPAIGN_MENU_ID)
	var sf: Node = tv.find_child("SimFlight", true, false)
	var cd: Node = sf.get_node_or_null("CampaignDay") if sf != null else null
	var rg: Node = sf.get_node_or_null("Range") if sf != null else null
	check(cd != null and rg != null, "the day's end node and the range")
	if cd == null or rg == null:
		quit()
		return
	await frames(20)
	var placed: Array = rg.placed.get("targets", [])
	check(placed.size() == units.size(), "the range stands the target's units (%d)" % placed.size())
	check(placed.all(func(e): return String(e.get("cid", "")) != ""), "each with its campaign id")
	await frames(30)
	var mid: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	check(int(mid.day) == 1 and cd.result.is_empty(), "on the ground: nothing written")
	await _strike_day_parts(tv, sf, cd, rg)
	var hit: Dictionary = placed[0]
	hit.state = 3
	cd.db = db
	# The jet lost by an ejection: the day is written at once, the flight stays for the parachute.
	var t0: float = tv._sim_time
	tv._eject()
	while cd.result.is_empty() and tv._sim_time - t0 < 3.0:
		await process_frame
	check(cd.result.get("debrief") is Dictionary, "the day resolved with the flight")
	await fly(tv, 6.0 - (tv._sim_time - t0))
	check(is_instance_valid(tv) and current_scene == tv, "the flight still there 6 s after the ejection")
	var after: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	var id := String(hit.cid)
	check(int(after.day) == 2, "day 2 next")
	check(int(after.targets[id].left) < int(before.targets[id].left), "the unit down in the air stays down (%s)" % id)
	check(int(s.flown_sortie) > 0 and cd.sortie == s.flown_sortie, "the sortie logged")
	var rec = JSON.parse_string(String(IafPilotLog.debrief(db, int(cd.sortie))))
	check(rec is Dictionary and rec.get("kind") == "campaign" and rec.has("items"), "its debrief record")
	var copy: Dictionary = s.load_json(s.readable_mission(String(rec.get("mission", ""))))
	check(String(copy.get("id", "")) == String(rec.get("mission", "")), "its day's own mission copy, by its own id")
	IafCampaign.forget(db, pilot, CID)
	quit()


## A strike day's parts in the scene: a site with a part the war destroyed, the aim points, the decision point's call.
func _strike_day_parts(tv: Node, sf: Node, cd: Node, rg: Node) -> void:
	var was: Array = rg.placed.sites.duplicate()
	var at: Vector3 = tv.player_world() + Vector3(5000, 5000, 0)
	var site := {"kind": "s300", "at": [at.x, at.y], "heading": 0.0, "cid": "hurt", "lost": [1]}
	var whole := {"kind": "s300", "at": [at.x + 3000.0, at.y], "heading": 0.0, "cid": "whole"}
	rg.spec.sites = [site, whole]
	rg.spec.nets = []
	rg.spec.aim = ["whole"]
	rg._place_sites()
	await frames(5)
	check(rg.placed.sites.size() == was.size() + 2, "two sites stood")
	var hurt: Dictionary = rg.placed.sites[was.size()]
	var fine: Dictionary = rg.placed.sites[was.size() + 1]
	check(int(hurt.ents[1].state) >= 3, "the lost track radar stands as a wreck")
	var u: Dictionary = cd.live().units.filter(func(x): return x.id == "hurt")[0]
	check(u.gone == [1] and u.was == [1] and u.out, "its record: %s" % [u])
	check(not u.hit, "a wreck alone is no hit")
	var aims: Array = rg.aim_points()
	var parts: Array = fine.ents.map(func(e): return e.world)
	check(aims.size() == parts.size() and aims[0] == parts[1], "the track radar first")
	check(aims.slice(1, 5) == parts.slice(2, 6), "then the launchers")
	rg.placed.sites = was
	var p: Vector3 = tv.player_world()
	sf._decide = {"km": 100.0, "go": false, "at": [p.x, p.y]}
	sf._decide_next = 0.0
	await frames(30)
	check(sf._decide.is_empty(), "the decision point's call made, once")
