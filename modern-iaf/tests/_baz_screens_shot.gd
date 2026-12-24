# Dev helper (not run by tools/test.sh): the front end with the F-15C Baz offered (_f15c_jet.gd offer; the switch of
# modern-iaf/docs/research/f15baz.md §8.2), in English and Hebrew at 1920 × 1080: the Hangar, Scramble, the Loadout
# screen (the default load, then one refused), a campaign day with 133 Squadron's CAP four-ship, its briefing and its
# debrief.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <log> --path modern-iaf -s ../modern-iaf/tests/_baz_screens_shot.gd
# Writes <dir>/{hangar,scramble,loadout,refused,day,briefing,debrief}_<lang>.png.
extends "res://../tests/godot/base.gd"

const Baz := preload("res://tests/_f15c_jet.gd")
const REFUSED := '{"1": {"id": "python-5", "count": 2}, "4": "ell-8222"}'

var vp: SubViewport
var fe: Control


func run() -> void:
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	Baz.offer(s)
	var db: String = s.records_db()
	var page: GDScript = load("res://menu/campaign_page.gd")
	s.sim_jet = "f15c"
	vp = SubViewport.new()
	vp.size = Vector2i(1920, 1080)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	fe = load("res://main.tscn").instantiate()
	vp.add_child(fe)
	await frames(5)
	for lang in ["en", "he"]:
		s.language = lang
		s.pilot_name = "כידון 1" if lang == "he" else "Kidon 1"
		s.sim_jet = "f15c"
		await _page("hangar", "hangar", 60)
		fe.show_page("missions")
		await frames(3)
		fe.find_child("Section_fly_now", true, false).pressed.emit()
		await _shot("scramble", 10)
		await _page("arming", "loadout", 10)
		IafPilotLog.set_loadout(db, s.pilot(), "f15c", REFUSED)
		await _page("arming", "refused", 10)
		IafPilotLog.set_loadout(db, s.pilot(), "f15c", "")
		page.id = "epic_fury"
		check(not Baz.campaign_day(s, page._terrain()).is_empty(), "a day with a Baz flight")
		await _page("campaign_day", "day", 10)
		fe.find_child("Briefing", true, false).pressed.emit()
		await _shot("briefing", 60)
		# The day flown: every jet home, the sector's drones all down.
		var met := 0
		for w in fe.missions[0].raid.waves:
			met += int(w.count)
		var live := {"jets": [{"lost": false}], "cap": {"met": met, "passed": 0}}
		var d: Dictionary = JSON.parse_string(IafCampaign.flown(db, s.pilot(), "epic_fury", JSON.stringify(live)))
		var rec: Dictionary = d.debrief
		rec.mission = s.CAMPAIGN_DAY
		rec.date = Time.get_datetime_string_from_system()
		s.flown_sortie = IafPilotLog.log_sortie(db, s.pilot(), s.CAMPAIGN_MENU_ID, JSON.stringify(rec))
		page.pending = "day"
		page.flying()
		page.returned(fe)
		await _shot("debrief", 10)
	s.language = "en"
	s.pilot_name = ""


func _page(page: String, name: String, n: int) -> void:
	fe.show_page(page)
	await _shot(name, n)


func _shot(name: String, n: int) -> void:
	await frames(n)
	var path := OS.get_environment("SHOT_DIR").path_join("%s_%s.png" % [name, settings().language])
	check(vp.get_texture().get_image().save_png(path) == OK, "saved " + name)
