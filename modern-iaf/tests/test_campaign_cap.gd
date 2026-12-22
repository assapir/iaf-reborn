# A campaign CAP day (modern-iaf/docs/campaign-plan.md §14), headless, on a new pilot log: a defensive day of Epic
# Fury found by its seed, a CAP station's four-ship picked; its mission written and compiled (IafCampaign.mission)
# holds the station's raid with the day's drones; flown (Fly.prepare of the day's menu id): the raid's flow (raid.gd)
# and the day's end node (campaign_day.gd) both run; the player ejects: the raid closes
# (it logs nothing itself) and with it the day: the war moves to the next day, the station's row counts the sector's
# drones, the sortie is logged once with its debrief record.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_campaign_cap.gd --log-file <temp>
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
	# Day 2 of wars by seed until one is defensive (a big salvo: rules.big_salvo).
	var day := {}
	for seed in 60:
		IafCampaign.forget(db, pilot, CID)
		IafCampaign.start(db, pilot, CID)
		IafCampaign.prologue_flown(db, pilot, CID)
		var war: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
		war.seed = seed
		war.day = 2
		IafCampaign.set_state(db, pilot, CID, JSON.stringify(war))
		day = JSON.parse_string(IafCampaign.day(db, pilot, CID, "f16d", terrain))
		if day is Dictionary and bool(day.get("defensive", false)):
			break
	check(day is Dictionary and bool(day.get("defensive", false)), "a defensive day")
	var cap := -1
	for p in day.get("packages", []):
		for f in p.flights:
			if cap < 0 and f.task == "cap" and f.refusal == null:
				cap = int(f.i)
	check(cap >= 0, "a CAP four-ship can be picked")
	if cap < 0:
		quit()
		return
	check(IafCampaign.pick(db, pilot, CID, cap) == "", "picked")
	var path: String = IafCampaign.mission(db, pilot, CID, s.disk_path("res://data"), terrain, s.campaign_dir())
	check(path != "", "written")
	var m: Dictionary = s.load_json(path)
	var waves: Array = m.get("raid", {}).get("waves", [])
	check(not waves.is_empty(), "the station's raid with the day's drones")
	check(m.get("loadout", {}).values().has("aim-120"), "its CAP load")
	var fly: GDScript = load("res://flight/fly.gd")
	check(fly.prepare(s.CAMPAIGN_MENU_ID), "Fly.prepare takes the day's mission")
	var tv: Node = await start_mission(s.CAMPAIGN_MENU_ID)
	var sf: Node = tv.find_child("SimFlight", true, false)
	var cd: Node = sf.get_node_or_null("CampaignDay") if sf != null else null
	var raid: Node = sf.get_node_or_null("Raid") if sf != null else null
	check(cd != null and raid != null, "the day's end node and the raid's flow")
	if cd == null or raid == null:
		quit()
		return
	cd.db = db
	# The flow starts once the ground is in (raid.gd _place).
	for i in 600:
		if raid.flow != null:
			break
		await frames(1)
	check(raid.flow != null, "the raid's flow")
	if raid.flow == null:
		quit()
		return
	var mid: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	check(int(mid.day) == 2 and cd.result.is_empty(), "the raid not over: nothing written")
	var met := 0
	for w in waves:
		met += int(w.count)
	# The jet lost by an ejection: rule 1 ends the mission 5 s later, which closes the raid's record and with it the
	# day's; the flight stays for the parachute.
	var logged: int = JSON.parse_string(String(IafPilotLog.sorties(db, pilot))).size()
	tv._eject()
	await fly(tv, 6.0)
	check(is_instance_valid(tv) and current_scene == tv, "the flight still there 6 s after the ejection")
	check(raid.result.get("lost", false) and raid.sortie == 0, "the raid closed with the loss, logging nothing itself")
	# The day's node ends the flight into the debrief once it has written the day: it may be freed by then, so its
	# sortie is kept as it leaves the tree.
	var got := {"sortie": 0}
	cd.tree_exiting.connect(func(): got.sortie = cd.sortie)
	for i in 600:
		if not is_instance_valid(cd) or not cd.result.is_empty():
			break
		await frames(1)
	if is_instance_valid(cd):
		check(cd.result.get("debrief") is Dictionary, "the day resolved with the raid's end")
		got.sortie = cd.sortie
	var rec = JSON.parse_string(String(IafPilotLog.debrief(db, int(got.sortie)))) if got.sortie > 0 else null
	check(rec is Dictionary and rec.get("kind") == "campaign", "the sortie logged with its debrief record")
	while is_instance_valid(tv) and current_scene == tv:
		await process_frame
	var now: int = JSON.parse_string(String(IafPilotLog.sorties(db, pilot))).size()
	check(now == logged + 1, "one sortie logged (%d -> %d)" % [logged, now])
	var after: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	check(int(after.day) == 3, "the next day")
	var row := {}
	for p in after.get("results", {}).get("packages", []):
		for r in p.rows:
			if p.task == "cap" and r.picked:
				row = r
	check(not row.is_empty() and int(row.detail.of[1]) >= met, "the station's row: %s" % row)
	IafCampaign.forget(db, pilot, CID)
	quit()
