# Real-render pictures of the campaign screens (campaign-plan.md §11, front-end.md §2.3) in English and Hebrew at
# 1920 × 1080 in a viewport of their own: the Campaign screen on day 4 (three days resolved from a fixed seed), not
# started with and without the Epic Fury map, won; the day (the default pick focused) and a flight refused (the
# F-35I squadron without jets); the day's results, and a quiet night (no repairs, no moves):
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <log> --path modern-iaf -s ../modern-iaf/tests/_campaign_shot.gd
# Writes <dir>/{campaign,nomap,notstarted,won,day,refusal,results,quiet}_<lang>.png.
extends "res://../tests/godot/base.gd"

## Loaded in run(): the page reads the Settings autoload, up only once the test runs.
var campaign_page: GDScript
const ID := "epic_fury"

var dir := ""
var vp: SubViewport
var fe: Control
## SHOT_JET: the player's jet (the Sufa, f16i, if unset; f15i: 69 Squadron's days).
var jet := "f16i"


func run() -> void:
	campaign_page = load("res://menu/campaign_page.gd")
	dir = OS.get_environment("SHOT_DIR")
	check(dir != "", "SHOT_DIR is set")
	jet = OS.get_environment("SHOT_JET") if OS.get_environment("SHOT_JET") != "" else "f16i"
	DirAccess.make_dir_recursive_absolute(dir)
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	var db: String = s.records_db()
	var tmp := OS.get_temp_dir().path_join("iaf-campaign-shot-%d" % OS.get_process_id())
	for t in ["map/israel", "map/iran", "nomap/israel"]:
		DirAccess.make_dir_recursive_absolute(tmp.path_join(t))
		FileAccess.open(tmp.path_join(t + "/meta.json"), FileAccess.WRITE).store_string("{}")
	s.sim_jet = jet
	vp = SubViewport.new()
	vp.size = Vector2i(1920, 1080)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	fe = load("res://main.tscn").instantiate()
	vp.add_child(fe)
	await frames(5)
	for lang in ["en", "he"]:
		s.language = lang
		s.pilot_name = "נועה גולן" if lang == "he" else "Noa Golan"
		s.sim_jet = jet
		IafCampaign.forget(db, s.pilot(), ID)
		campaign_page.id = ID
		campaign_page.terrain_dir = tmp.path_join("nomap")
		await _page("campaign", "nomap", lang)
		campaign_page.terrain_dir = tmp.path_join("map")
		await _page("campaign", "notstarted", lang)
		# Day 4: the war from seed 7, the prologue flown, three days resolved.
		IafCampaign.start(db, s.pilot(), ID)
		var st: Dictionary = JSON.parse_string(IafCampaign.state(db, s.pilot(), ID))
		st.seed = 7
		st.prologue_flown = true
		check(IafCampaign.set_state(db, s.pilot(), ID, JSON.stringify(st)), "state set")
		for d in 3:
			IafCampaign.day(db, s.pilot(), ID, jet, campaign_page._terrain())
			IafCampaign.flown(db, s.pilot(), ID, "")
		var day4: String = IafCampaign.state(db, s.pilot(), ID)
		await _page("campaign", "campaign", lang)
		campaign_page.focus_i = -1
		await _page("campaign_day", "day", lang)
		# A flight refused: the F-35I squadron (140) left with two jets; its four-ship focused.
		st = JSON.parse_string(IafCampaign.state(db, s.pilot(), ID))
		st.squadrons["140"].jets_lost = 14
		check(IafCampaign.set_state(db, s.pilot(), ID, JSON.stringify(st)), "state set")
		fe.show_page("campaign_day")
		await frames(2)
		for b in fe.find_children("Flight*", "Button", true, false):
			if not b.disabled:
				var side: Control = fe.find_child("Side", true, false)
				b.grab_focus()
				await frames(2)
				if side.find_child("Refusal", true, false) != null:
					break
		await _shot("refusal", lang)
		check(IafCampaign.set_state(db, s.pilot(), ID, day4), "state set")
		IafCampaign.day(db, s.pilot(), ID, jet, campaign_page._terrain())
		IafCampaign.flown(db, s.pilot(), ID, "")
		await _page("campaign_results", "results", lang)
		st = JSON.parse_string(IafCampaign.state(db, s.pilot(), ID))
		st.results.enemy.repairs = []
		st.results.enemy.moves = []
		check(IafCampaign.set_state(db, s.pilot(), ID, JSON.stringify(st)), "state set")
		await _page("campaign_results", "quiet", lang)
		st.status = "won"
		check(IafCampaign.set_state(db, s.pilot(), ID, JSON.stringify(st)), "state set")
		await _page("campaign", "won", lang)
	s.language = "en"
	s.pilot_name = ""
	campaign_page.terrain_dir = ""
	remove_dir(tmp)


func _page(page: String, name: String, lang: String) -> void:
	fe.show_page(page)
	await _shot(name, lang)


func _shot(name: String, lang: String) -> void:
	await frames(10)
	var path: String = dir.path_join("%s_%s.png" % [name, lang])
	check(vp.get_texture().get_image().save_png(path) == OK, "saved " + path)
