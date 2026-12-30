# The campaign screens (modern-iaf/docs/campaign-plan.md §11), headless, in English and Hebrew, on a new pilot log: the
# Missions screen's Campaign card opens the Campaign screen; its two cards, each one column of four (Epic Fury open and
# focused, Near future greyed "Coming soon"); without the Epic Fury map the "Map needed" chip, the panel's one line and
# Open Setup, Start opening the prologue's briefing; the prologue's return makes day 1 next; with the map, Continue
# opens the day: the packages, the picked flight marked by the pilot's initials and numbered Kidon 1, pairs and the
# tanker dimmed out of the focus, a pick renumbering, the side panel's facts; Briefing writes the picked flight's
# mission (IafCampaign.mission) and opens its briefing; a quit leaves the day open; the flight flown to its end opens
# its debrief (no Fly again), whose Back opens the day's results with the enemy's day, and Continue the next day;
# Start over asks first.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_campaign.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## Loaded in run(): the page reads the Settings autoload, up only once the test runs.
var campaign_page: GDScript


func run() -> void:
	campaign_page = load("res://menu/campaign_page.gd")
	var s := settings()
	if not FileAccess.file_exists(s.assets_dir().path_join("converted/modern-iaf/missions/missionlist.json")):
		print("NEEDS DATA: this test reads the sim's compiled missions (./modern-iaf-setup)")
		return
	load("res://tests/test_front_end.gd").fixture(s)
	IafPilotLog.set_pilot(s.records_db(), s.pilot(), "Noa Golan", "")
	s.sim_jet = "f16i"
	# The map missing: a terrain folder with today's theatre only.
	var no_map := OS.get_temp_dir().path_join("iaf-campaign-test-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(no_map.path_join("israel"))
	FileAccess.open(no_map.path_join("israel/meta.json"), FileAccess.WRITE).store_string("{}")
	var with_map := OS.get_temp_dir().path_join("iaf-campaign-test-map-%d" % OS.get_process_id())
	for t in ["israel", "iran"]:
		DirAccess.make_dir_recursive_absolute(with_map.path_join(t))
		FileAccess.open(with_map.path_join(t + "/meta.json"), FileAccess.WRITE).store_string("{}")
	change_scene_to_file("res://main.tscn")
	await frames(3)
	var fe: Control = current_scene
	for lang in ["en", "he"]:
		var he: bool = lang == "he"
		s.language = lang
		IafCampaign.forget(s.records_db(), s.pilot(), "epic_fury")
		campaign_page.terrain_dir = no_map
		fe.show_page("missions")
		await frames(2)
		var camp: Button = fe.find_child("Section_campaign", true, false)
		camp.pressed.emit()
		await frames(2)
		check(fe.page == "campaign", "%s: the Campaign card opens the Campaign screen" % lang)
		var ef: Button = fe.find_child("Campaign_epic_fury", true, false)
		check(ef != null and fe.get_viewport().gui_get_focus_owner() == ef, "%s: Epic Fury focused" % lang)
		var nf: Button = fe.find_child("Campaign_near_future", true, false)
		check(
			(
				nf != null
				and nf.disabled
				and nf.focus_mode == Control.FOCUS_NONE
				and _has(nf, "בקרוב" if he else "Coming soon")
			),
			"%s: Near future greyed, Coming soon" % lang
		)
		var row: Control = fe.find_child("Campaigns", true, false)
		check(row.find_children("*", "Button", true, false).size() == 2, "%s: a card per campaign, no other" % lang)
		check(
			is_equal_approx(ef.size.x, nf.size.x) and ef.size.x < row.size.x * 0.25,
			"%s: each a column of four wide (%s of %s)" % [lang, ef.size.x, row.size.x]
		)
		check(_has(ef, "נדרשת מפה" if he else "Map needed"), "%s: Map needed" % lang)
		check(fe.find_child("MapNote", true, false) != null, "%s: the map's one line" % lang)
		check(fe.find_child("OpenSetup", true, false) != null, "%s: Open Setup" % lang)
		check(_has(fe, "40 ימים" if he else "40 days"), "%s: not started: its length" % lang)
		var go: Button = fe.find_child("Continue", true, false)
		check(go.text == ("התחלה" if he else "Start") and not go.disabled, "%s: Start" % lang)
		go.pressed.emit()
		await frames(2)
		check(fe.page == "mission" and fe.section == "campaign", "%s: Start opens the prologue's briefing" % lang)
		check(s.sim_jet == "f35i", "%s: the prologue's F-35I" % lang)
		# The flight's return (Fly → the flight → the front end): left from the pause menu (no sortie) it is not flown;
		# flown to its end (its sortie logged, raid.gd) its debrief opens, then Back to the Campaign screen, day 1 next.
		campaign_page.pending = "prologue"
		campaign_page.flying()
		campaign_page.returned(fe)
		await frames(2)
		check(
			fe.page == "campaign" and fe.find_child("Continue", true, false).text == ("התחלה" if he else "Start"),
			"%s: a quit is not flown (Start again)" % lang
		)
		var rec := {
			"mission": "great_drone_night", "pass": true, "kind": "raid", "items": [], "checks": [], "reasons": []
		}
		s.flown_sortie = IafPilotLog.log_sortie(s.records_db(), s.pilot(), 2101, JSON.stringify(rec))
		campaign_page.pending = "prologue"
		campaign_page.flying()
		campaign_page.returned(fe)
		await frames(2)
		check(fe.page == "debrief", "%s: the prologue's debrief" % lang)
		fe.find_child("BackMissions", true, false).pressed.emit()
		await frames(2)
		check(fe.page == "campaign" and _has(fe, "יום 1 מתוך 40" if he else "Day 1 of 40"), "%s: day 1 next" % lang)
		go = fe.find_child("Continue", true, false)
		check(go.disabled, "%s: without the map day 1 is refused" % lang)
		campaign_page.terrain_dir = with_map
		s.sim_jet = "f16i"
		fe.show_page("campaign")
		await frames(2)
		check(fe.find_child("OpenSetup", true, false) == null, "%s: with the map: no Open Setup" % lang)
		fe.find_child("Continue", true, false).pressed.emit()
		await frames(2)
		check(fe.page == "campaign_day", "%s: Continue opens the day" % lang)
		var rows := fe.find_children("Flight*", "Button", true, false)
		var picked: Array = rows.filter(func(b): return b.find_child("Me", true, false) != null)
		check(picked.size() == 1, "%s: one flight marked by the initials" % lang)
		check(_has(picked[0], "כידון 1" if he else "Kidon 1"), "%s: the pick is Kidon 1" % lang)
		var dim: Array = rows.filter(func(b): return b.disabled)
		check(not dim.is_empty() and dim.all(func(b): return b.focus_mode == Control.FOCUS_NONE), "%s: dimmed" % lang)
		check(fe.find_child("Side_cmp_load", true, false) != null, "%s: the side panel's facts" % lang)
		var other: Array = rows.filter(func(b): return not b.disabled and b != picked[0])
		if not other.is_empty():
			var n: String = other[0].name
			other[0].pressed.emit()
			await frames(2)
			var b: Button = fe.find_child(n, true, false)
			check(
				b.find_child("Me", true, false) != null and _has(b, "כידון 1" if he else "Kidon 1"), "%s: repick" % lang
			)
		check(
			fe.find_child("Fly", true, false) != null and fe.find_child("Briefing", true, false) != null,
			"%s: Fly" % lang
		)
		fe.find_child("Briefing", true, false).pressed.emit()
		await frames(2)
		var m: Dictionary = fe.missions[0] if not fe.missions.is_empty() else {}
		check(
			fe.page == "mission" and str(m.get("id", "")) == s.CAMPAIGN_DAY and int(m.menu_id) == s.CAMPAIGN_MENU_ID,
			"%s: Briefing opens the day's own mission" % lang
		)
		check(
			FileAccess.file_exists(s.campaign_dir().path_join(s.CAMPAIGN_DAY + ".sim.json")),
			"%s: the day's mission compiled" % lang
		)
		# Left from the pause menu (no sortie): not flown, the day still open.
		campaign_page.pending = "day"
		campaign_page.flying()
		campaign_page.returned(fe)
		await frames(2)
		check(
			fe.page == "campaign_day" and _has(fe, "יום 1" if he else "Day 1"), "%s: a quit leaves the day open" % lang
		)
		# Flown to its end (flight/campaign_day.gd): the day resolved with what the flight did, its sortie logged.
		var live := {"units": [], "jets": [{"lost": false}, {"lost": false}, {"lost": false}, {"lost": false}]}
		var d = JSON.parse_string(IafCampaign.flown(s.records_db(), s.pilot(), "epic_fury", JSON.stringify(live)))
		check(d is Dictionary and d.get("debrief") is Dictionary, "%s: the day resolved" % lang)
		var drec: Dictionary = d.debrief
		drec.mission = s.CAMPAIGN_DAY + "_1"  # the day's own copy (campaign_day.gd)
		s.flown_sortie = IafPilotLog.log_sortie(s.records_db(), s.pilot(), s.CAMPAIGN_MENU_ID, JSON.stringify(drec))
		campaign_page.pending = "day"
		campaign_page.flying()
		campaign_page.returned(fe)
		await frames(2)
		check(fe.page == "debrief", "%s: the day's debrief" % lang)
		check(fe.find_child("FlyAgain", true, false).disabled, "%s: a day is flown once" % lang)
		fe.find_child("BackMissions", true, false).pressed.emit()
		await frames(2)
		check(fe.page == "campaign_results", "%s: the day's results" % lang)
		check(not fe.find_children("Result", "", true, false).is_empty(), "%s: results rows" % lang)
		check(fe.find_child("EnemyDay", true, false) != null, "%s: the enemy's day" % lang)
		var cont: Button = fe.find_child("Continue", true, false)
		check(cont != null and cont.text == ("המשך: יום 2" if he else "Continue: Day 2"), "%s: Continue: Day 2" % lang)
		cont.pressed.emit()
		await frames(2)
		check(fe.page == "campaign_day" and _has(fe, "יום 2" if he else "Day 2"), "%s: day 2" % lang)
		key(fe, KEY_ESCAPE)
		await frames(2)
		check(fe.page == "campaign", "%s: Esc goes up to the Campaign screen" % lang)
		fe.find_child("StartOver", true, false).pressed.emit()
		await frames(2)
		check(fe.find_child("Modal", true, false) != null, "%s: Start over asks first" % lang)
		fe.find_child("ModalOk", true, false).pressed.emit()
		await frames(2)
		check(_has(fe, "40 ימים" if he else "40 days"), "%s: started over" % lang)
	campaign_page.terrain_dir = ""
	remove_dir(no_map)
	remove_dir(with_map)


func _labels(root: Node) -> Array:
	return (
		root
		. find_children("*", "", true, false)
		. filter(func(n): return n is Label or n is Button)
		. map(func(n): return n.text)
	)


func _has(root: Node, t: String) -> bool:
	return _labels(root).any(func(x): return x == t)
