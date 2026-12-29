# The F-15C Baz's missions (modern-iaf/docs/research/f15baz.md §8.1), headless:
# - in English and Hebrew: the Hangar picks it (133 Squadron, Tel Nof), Scramble opens with Fly on;
# - a load it cannot carry is refused where it is made (the Loadout screen: Save and Fly off, the line), from a stored
#   load (Scramble: Fly off) and by the flight call; the conformal tanks are off by default;
# - Scramble flies in the Baz in the air, on Tel Nof's runway and cold in its shelter;
# - the Tel Nof tower answers a start-up call by its name;
# - a campaign CAP day of 133 Squadron: its row, its briefing, its flight, the day resolved, its debrief;
# - a strike day: its row, the load, the briefing, and the four-ship cold at Tel Nof with the GBU-31s and the conformal
#   tanks on every jet.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_baz_missions.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const Baz := preload("res://tests/_f15c_jet.gd")
const CID := "epic_fury"
## The EL/L-8222 needs the conformal tanks (research/f15baz.md §2.3).
const REFUSED := '{"1": {"id": "python-5", "count": 2}, "4": "ell-8222"}'

var fe: Control
var fly_gd: GDScript
var page: GDScript  # the campaign's screen (_campaign)


func run() -> void:
	var s := settings()
	await require_data()
	if sim_mission("tel_nof_free") < 0:
		check(false, "NEEDS DATA: Tel Nof's Scramble start (iaf-sim missions)")
		return
	fly_gd = load("res://flight/fly.gd")
	load("res://tests/test_front_end.gd").fixture(s)
	s.pilot_name = "Kidon 1"
	s.sim_jet = "f16i"
	await _front_end()
	for lang in ["en", "he"]:
		s.language = lang
		s.sim_jet = "f16i"
		await _screens(lang)
	s.language = "en"
	_refused_in_flight()
	for start in ["air", "runway", "ground"]:
		await _scramble(start)
	await _campaign()
	await _strike()
	s.pilot_name = ""


func _front_end() -> void:
	change_scene_to_file("res://main.tscn")
	await frames(4)
	fe = current_scene


func _b(n: String) -> Button:
	return fe.find_child(n, true, false) as Button


func _screens(lang: String) -> void:
	var s := settings()
	var db: String = s.records_db()
	fe.show_page("hangar")
	await frames(2)
	check(not _b("baz").disabled, "%s: offered, the Baz's row is on" % lang)
	_b("baz").pressed.emit()
	await frames(3)
	check(s.sim_jet == "f15c" and s.f15_variant == "f15c", "%s: a click picks the Baz (%s)" % [lang, s.sim_jet])
	check(int(fe.squadron(fe.jet()).get("number", 0)) == 133, "%s: 133 Squadron" % lang)
	check(str(fe.jet_facts(fe.jet())).contains("802"), "%s: its card: tail number 802" % lang)
	fe.show_page("missions")
	await frames(2)
	_b("Section_fly_now").pressed.emit()
	await frames(2)
	check(fe.page == "free" and not _b("Fly").disabled, "%s: Scramble: its screen, Fly on" % lang)
	check(load("res://menu/free_combat_page.gd").picks(fe).home == "TelNof", "%s: from Tel Nof" % lang)
	var stores: Dictionary = fe.arming(fe.missions[0]).slots
	check(
		not stores.has("0") and stores.size() == 7,
		"%s: the air patrol load, no conformal tanks (%s)" % [lang, stores.keys()]
	)
	# The refused load, stored by an older build: Scramble's Fly off with the line, the Loadout screen's Save and Fly.
	IafPilotLog.set_loadout(db, s.pilot(), "f15c", REFUSED)
	fe.show_page("free")
	await frames(2)
	check(_b("Fly").disabled, "%s: a stored load the Baz cannot carry: Scramble's Fly off" % lang)
	fe.show_page("arming")
	await frames(3)
	var need: String = fe.need_text(fe.arming(fe.missions[0], REFUSED))
	check(_b("SaveLoadout").disabled and _b("Fly").disabled and need != "", "%s: Save and Fly off: %s" % [lang, need])
	check(_b("SaveLoadout").tooltip_text == need, "%s: the line says why" % lang)
	# A preset saved with it, picked again: refused the same.
	var saved: int = IafPilotLog.save_loadout(db, s.pilot(), "f15c", "Old", REFUSED)
	_b("ArmReset").pressed.emit()
	await frames(3)
	check(not _b("Fly").disabled, "%s: the mission's own load flies" % lang)
	_b("LoadoutSaved%d" % saved).pressed.emit()
	await frames(3)
	check(_b("Fly").disabled, "%s: the saved preset is refused" % lang)
	IafPilotLog.delete_saved_loadout(db, s.pilot(), saved)
	IafPilotLog.set_loadout(db, s.pilot(), "f15c", "")


## The flight call: a stored load that cannot fly gives way to the mission's own.
func _refused_in_flight() -> void:
	var s := settings()
	IafPilotLog.set_loadout(s.records_db(), s.pilot(), "f15c", REFUSED)
	check(fly_gd.prepare(sim_mission("tel_nof_free")), "prepared")
	check(s.arm_loadouts.is_empty(), "the refused load gives way to the record's own (%s)" % [s.arm_loadouts])
	IafPilotLog.set_loadout(s.records_db(), s.pilot(), "f15c", "")


func _scramble(start: String) -> void:
	var s := settings()
	s.sim_jet = "f15c"
	var fc := {
		"flight": 4, "start": start, "home": "TelNof", "seed": 7, "start_min": 600, "year": 2026, "start_day": 172
	}
	fc.area = fly_gd.free_area(fc.home, fc.seed)
	check(fc.area != "" and fc.area != "TelNof", "%s: the fight's area (%s)" % [start, fc.area])
	check(fly_gd.prepare_free(sim_mission("tel_nof_free"), fc), "%s: prepared" % start)
	s.free_combat = fc
	var tv: Node = await start_mission(sim_mission("tel_nof_free"))
	s.mission_files_override = []
	await frames(20)
	check(s.airframe_id(110) == "f15c" and str(tv.player.get("plane", "")) == "f15c", "%s: in the Baz" % start)
	check(tv.flight.state().on_ground == (start != "air"), "%s: on the ground or not" % start)
	check(bool(tv.flight.state().get("engine_on", false)) == (start != "ground"), "%s: the engines" % start)
	tv.weapons._push_stores()
	var hung := range(9).map(func(i): return "%s×%d" % [tv.weapons.stores.name_of(i), tv.weapons.stores.displayed(i)])
	check(hung[0] == "PYTH-5×2" and hung[2] == "AIM-120×1" and hung[8] == "PYTH-5×2", "%s: %s" % [start, hung])
	if start == "ground":
		var sf: Node = tv.find_child("SimFlight", true, false)
		check(sf._base_name(tv.radio.base_at(tv.radio._pos()), 1) == "תל נוף", "the tower's Hebrew name")
		check(sf._base_name(tv.radio.base_at(tv.radio._pos()), 0) == "Tel Nof", "and its English one")
		tv.radio.said.clear()
		sf.pick("startup")
		var first: Dictionary = tv.radio.said[0] if not tv.radio.said.is_empty() else {}
		check(first.get("wavs") == ["plt_telnof_kidon1_start.ogg"], "the start-up call to Tel Nof (%s)" % [first])
	tv.queue_free()
	await frames(5)


func _campaign() -> void:
	var s := settings()
	if not s.has_converted("terrain/iran/meta.json"):
		check(false, "NEEDS DATA: the campaign part flies the Epic Fury map (iaf-sim terrain-iran)")
		return
	var db: String = s.records_db()
	var pilot: int = s.pilot()
	await _front_end()
	page = load("res://menu/campaign_page.gd")
	var day := Baz.campaign_day(s, page._terrain())
	check(not day.is_empty(), "a defensive day with a Baz four-ship")
	if day.is_empty():
		return
	var mine := {}
	for p in day.packages:
		for f in p.flights:
			if f.picked:
				mine = f
	check(mine.get("unit") == "f15c" and mine.get("refusal") == null and mine.get("pickable"), "its flight is picked")
	check(mine.get("load") != null and not mine.load.is_empty(), "its load listed (%s)" % [mine.get("load")])
	for lang in ["en", "he"]:
		s.language = lang
		fe.show_page("campaign_day")
		await frames(3)
		check(fe.page == "campaign_day" and _b("Fly") != null and not _b("Fly").disabled, "%s: the day, Fly on" % lang)
		_b("Briefing").pressed.emit()
		await frames(3)
		check(fe.page == "mission" and s.sim_jet == "f15c", "%s: its briefing opens, the Baz picked" % lang)
		check(str(fe.missions[0].start.base) == "Tel Nof", "%s: from Tel Nof" % lang)
		check(not fe.briefing_map(fe.missions[0], 1.5).is_empty(), "%s: its map" % lang)
	s.language = "en"
	check(fly_gd.prepare(s.CAMPAIGN_MENU_ID), "the flight call takes the day's mission")
	var tv: Node = await start_mission(s.CAMPAIGN_MENU_ID)
	var sf: Node = tv.find_child("SimFlight", true, false)
	var cd: Node = sf.get_node_or_null("CampaignDay")
	var raid: Node = sf.get_node_or_null("Raid")
	check(cd != null and raid != null and str(tv.player.get("plane", "")) == "f15c", "the CAP day flies in the Baz")
	if cd == null or raid == null:
		return
	cd.db = db
	for i in 600:
		if raid.flow != null:
			break
		await frames(1)
	var got := {"sortie": 0}
	cd.tree_exiting.connect(func(): got.sortie = cd.sortie)
	tv._eject()  # the jet lost: the raid closes, and the day with it (test_campaign_cap.gd)
	while is_instance_valid(tv) and current_scene == tv:
		await process_frame
	var after: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	check(int(after.day) == 3, "the day resolved")
	var rec = JSON.parse_string(String(IafPilotLog.debrief(db, int(got.sortie)))) if got.sortie > 0 else null
	check(rec is Dictionary and rec.get("kind") == "campaign", "the sortie logged with its debrief record")
	await frames(5)
	fe = current_scene
	for lang in ["en", "he"]:
		s.language = lang
		fe.show_page("debrief")
		await frames(3)
		check(fe.page == "debrief" and _b("BackMissions") != null, "%s: the debrief opens" % lang)
	IafCampaign.forget(db, pilot, CID)


func _strike() -> void:
	var s := settings()
	if not s.has_converted("terrain/iran/meta.json"):
		return  # said by _campaign
	var db: String = s.records_db()
	await _front_end()
	var day := Baz.campaign_day(s, page._terrain(), false)
	check(not day.is_empty(), "a strike day with a Baz four-ship picked")
	if day.is_empty():
		return
	for p in day.packages:
		for f in p.flights:
			if f.picked:
				check(f.pickable and String(f.load[0][0]).begins_with("GBU-31"), "its load listed (%s)" % [f.load])
	for lang in ["en", "he"]:
		s.language = lang
		fe.show_page("campaign_day")
		await frames(3)
		check(_b("Fly") != null and not _b("Fly").disabled, "%s: the strike day, Fly on" % lang)
		_b("Briefing").pressed.emit()
		await frames(3)
		check(fe.page == "mission" and str(fe.missions[0].start.base) == "Tel Nof", "%s: its briefing" % lang)
	s.language = "en"
	check(fly_gd.prepare(s.CAMPAIGN_MENU_ID), "the flight call takes the strike")
	check(s.arm_cft, "with the conformal tanks")
	var tv: Node = await start_mission(s.CAMPAIGN_MENU_ID)
	await frames(20)
	check(tv.flight.state().on_ground and str(tv.player.get("plane", "")) == "f15c", "in the Baz, on the ground")
	var hung := range(9).map(func(i): return str(tv.weapons.stores.name_of(i)))
	check(hung.filter(func(n): return n in ["GBU-31", "BLU109"]).size() == 3, "three bombs hang (%s)" % [hung])
	var full: float = tv.flight.state().fuel_lbs
	var mates := 0
	for m in tv.ai.flight_members():
		var ent: Dictionary = m[1]
		if ent == tv.runtime.player_entity() or not ent.has("pilot"):
			continue
		mates += 1
		var lbs: float = ent.pilot.flight.state().fuel_lbs
		check(
			full > 20000.0 and absf(lbs - full) < 500.0, "#%d has the tanks' fuel (%.0f, %.0f lb)" % [m[0], lbs, full]
		)
	check(mates == 3, "three AI Baz beside it (%d)" % mates)
	tv.queue_free()
	await frames(5)
	IafCampaign.forget(db, s.pilot(), CID)
