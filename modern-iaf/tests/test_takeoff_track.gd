# The take-off roll keeps the runway: the Ra'am and the Sufa (the same runway, a regression guard) lined up as a pair
# on Hatzerim's runway by the Scramble's runway start, held by the parking brake as every ground start is
# (terrain_view.gd), the brake released (PARKING BRAKE off, as Shift + G) and full afterburner hands off, stay within
# a metre of the lineup's line and 0.2 deg of its heading until 150 kt. Left set, the parking brake drags both mains
# at their friction limit; on the runway's cross-slope the low main carries more load, drags harder and yaws the jet
# off the runway (both jets: 24 m left by 32 s, the F-15I's take-off pictures before 16 Dec 2026).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_takeoff_track.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## Each jet's Scramble mission and the variant the player flies.
const JETS := {"f15i": ["hatzerim_free", "f15_variant", "raam"], "f16i": ["ramon_free", "f16_variant", "sufa"]}


func run() -> void:
	await require_data()
	var s := settings()
	s.show_info = false
	s.language = "en"
	s.invulnerable = true
	var fly_gd = load("res://flight/fly.gd")
	var ibx: Dictionary = fly_gd._ibx()
	var line: Vector3 = fly_gd._lineup(ibx, "Hatzerim")
	var hdg := float(ibx["Hatzerim"].get("RunwayNumber", "0"))
	var right := Vector2(cos(deg_to_rad(hdg)), -sin(deg_to_rad(hdg)))
	for jet in JETS:
		var id := sim_mission(JETS[jet][0])
		var fc := {
			"flight": 2,
			"area": "desert",
			"home": "Hatzerim",
			"seed": 7,
			"start_min": 600,
			"year": 2026,
			"start_day": 300,
			"start": "runway"
		}
		check(fly_gd.prepare_free(id, fc), "%s: the runway start" % jet)
		s.free_combat = fc
		var tv: Node = await start_mission(id)
		s.mission_files_override = []
		await frames(2)
		tv.addon.rules = {}
		var variant := str(s.get(JETS[jet][1]))
		check(variant == JETS[jet][2], "%s: the player flies the %s (%s)" % [jet, JETS[jet][2], variant])
		check(int(tv.flight.switch("parking_brake")) == 1, "%s: the start held by the parking brake" % jet)
		tv.flight.set_switch("parking_brake", 0)
		tv.throttle = 1.0
		tv._throttle_event()
		var worst := 0.0
		var worst_hdg := 0.0
		var t0: float = tv._sim_time
		var st: Dictionary = tv.flight.state()
		while tv._sim_time - t0 < 60.0 and float(st.speed_kt) < 150.0 and bool(st.on_ground):
			await process_frame
			st = tv.flight.state()
			var p: Vector3 = tv.player_world()
			worst = maxf(worst, absf(Vector2(p.x - line.x, p.y - line.y).dot(right)))
			worst_hdg = maxf(worst_hdg, absf(wrapf(float(st.heading) - hdg, -180.0, 180.0)))
		check(float(st.speed_kt) >= 150.0, "%s: rolled to 150 kt (%.0f)" % [jet, float(st.speed_kt)])
		check(worst < 1.0, "%s: within 1 m of the runway's line (worst %.1f m)" % [jet, worst])
		check(worst_hdg < 0.2, "%s: within 0.2 deg of the runway's heading (worst %.2f)" % [jet, worst_hdg])
		tv.queue_free()
		await frames(3)
	print("RESULT PASS" if failures == 0 else "RESULT FAIL")
