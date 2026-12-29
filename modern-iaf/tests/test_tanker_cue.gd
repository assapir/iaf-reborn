# The AWACS's unasked vector to the tanker (docs/ai.md §24.2), headless: Epic Fury's day 1 strike mission of the Sufa,
# the jet put in the air on its way home 960 km from Ramon with 1,200 kg, short of the fuel to land, and flown towards
# the tanker (on its track 650 km out and more) by the level autopilot: 100 km before it at most, the call "Kidon 1,
# vector ..., ... miles, tanker" comes once, in English and Hebrew; with the fuel to land no call comes.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_tanker_cue.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const CID := "epic_fury"
const SPEED := 240.0
const FROM_M := 960_000.0
const TO_M := 770_000.0


func run() -> void:
	var s := settings()
	if not s.has_converted("terrain/iran/meta.json"):
		print("NEEDS DATA: this test flies the Epic Fury map (iaf-sim terrain-iran)")
		return
	load("res://tests/test_front_end.gd").fixture(s)
	await _home("he", 1200.0, 1)
	await _home("en", 4500.0, 0)
	s.language = "en"
	IafCampaign.forget(s.records_db(), s.pilot(), CID)


## The way home with `kg` aboard, the game in `lang`: the calls are `calls`.
func _home(lang: String, kg: float, calls: int) -> void:
	var s := settings()
	s.language = lang
	var db: String = s.records_db()
	var pilot: int = s.pilot()
	var terrain: String = s.converted("terrain/israel").get_base_dir()
	IafCampaign.forget(db, pilot, CID)
	IafCampaign.start(db, pilot, CID)
	IafCampaign.prologue_flown(db, pilot, CID)
	IafCampaign.day(db, pilot, CID, "f16i", terrain)
	IafCampaign.mission(db, pilot, CID, s.disk_path("res://data"), terrain, s.campaign_dir())
	check(load("res://flight/fly.gd").prepare(s.CAMPAIGN_MENU_ID), "Fly.prepare takes the day's mission")
	var tv: Node = await start_mission(s.CAMPAIGN_MENU_ID)
	await frames(20)
	var r: Node = tv.radio
	var home: Vector3 = r.awacs_ask().get("home", Vector3.ZERO)
	check(tv.tanker != null and home != Vector3.ZERO, "%s: the tanker and the home base" % lang)
	if tv.tanker == null:
		return
	# On the line from the base over the tanker's track, heading home.
	var a: Array = tv.addon._tanker_spec.anchor
	var out := Vector2(a[0] - home.x, a[1] - home.y).normalized()
	var at := Vector3(home.x + out.x * FROM_M, home.y + out.y * FROM_M, 7600.0)
	var hdg := rad_to_deg(atan2(-out.x, -out.y))
	tv.rig.position = tv.world_to_scene(at)
	var vel := Vector3(-out.x, 0.0, out.y) * SPEED
	tv.flight.start(s.own_dir(), tv.player.fm_section, tv.rig.position, Vector3(0, 0, hdg), vel, airborne_flags())
	tv.gear_down = false
	tv.flaps = 0.0
	tv.throttle = 0.7
	tv.flight.set_fuel_aboard(kg)
	tv._press(tv.keys.records[18].press)  # the autopilot level
	var hold := func() -> void: tv.throttle = clampf(0.6 + (SPEED - float(tv.flight.state().speed)) * 0.05, 0.0, 1.0)
	process_frame.connect(hold)
	r.said.clear()
	tv._set_time_factor(4)
	var dist := func() -> float: return Vector2(tv.player_world().x - home.x, tv.player_world().y - home.y).length()
	# [how far the tanker is ahead of it, seen from home, m; English, Hebrew, shown]
	var said_at := []
	var t0: float = tv._sim_time
	var next := t0 + 100.0
	while dist.call() > TO_M and tv._sim_time - t0 < 1200.0 and not tv.crashed:
		await process_frame
		if tv._sim_time > next:
			next += 100.0
			print("  %.0f km from home, %.0f kg" % [dist.call() / 1000.0, float(tv.flight.state().fuel_lbs) * 0.45359])
		for p in r.said:
			if String(p.text).ends_with("tanker") and String(p.text).contains("vector"):
				var w: Vector3 = tv.tanker.ent.world
				var ahead: float = dist.call() - Vector2(w.x - home.x, w.y - home.y).length()
				said_at.append([ahead, p.text, p.text_he, p.shown])
		r.said.clear()
	process_frame.disconnect(hold)
	print("CUE %s, %.0f kg: %s" % [lang, kg, said_at])
	check(dist.call() <= TO_M, "%s: flown to the tanker (%.0f km from home)" % [lang, dist.call() / 1000.0])
	check(said_at.size() == calls, "%s, %.0f kg: %d call(s) (%d)" % [lang, kg, calls, said_at.size()])
	if said_at.size() == 1:
		var c: Array = said_at[0]
		check(c[0] > 40_000.0 and c[0] < 100_500.0, "%s: the tanker still ahead (%.1f km)" % [lang, c[0] / 1000.0])
		check(String(c[1]).begins_with("Kidon 1, vector ") and String(c[1]).ends_with("tanker"), "the words: %s" % c[1])
		check(String(c[2]).contains("כידון 1") and String(c[2]).contains("תדלוק"), "in Hebrew: %s" % c[2])
		check(c[3] == (c[2] if lang == "he" else c[1]), "%s: shown in the game's language: %s" % [lang, c[3]])
	tv._set_time_factor(1)
	tv.queue_free()
	await frames(5)
