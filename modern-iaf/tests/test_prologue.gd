# The prologue's flow (The Great Drone Night: modern-iaf/docs/campaign-plan.md §13; docs/ai.md §28; flight/raid.gd over
# IafRaid), headless. The compiled mission prepared as the Campaign card's Start: its thirteen waves, five batteries and
# the flight lined up on Nevatim's runway with the engines running. Then a short wave table in place of the 65-minute
# night (two Shahed-238s from just east of the border, an Emad at Nevatim, the interception zone round the jet): the
# scramble call, the salvo, the leaker call and the last layer bringing the leaker down before its aim, the ballistic
# warning and its end, picture clean, the zone call. The flow's end logs the sortie: the flight returns to the front
# end, the prologue counts as flown, its debrief opens with the goal failed (one passed the sector).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_prologue.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

var tv: Node
var raid: Node


func _until(f: Callable, s: float) -> bool:
	var t0: float = tv._sim_time
	while tv._sim_time - t0 < s and not f.call():
		await fly(tv, 0.5)
	return f.call()


func _said(template: String) -> bool:
	return raid.said.any(func(c): return c[0] == template)


func run() -> void:
	await require_data()
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	var id := sim_mission("great_drone_night")
	check(id > 0, "the prologue compiled (menu id %d)" % id)
	if id <= 0:
		return
	check(load("res://flight/fly.gd").prepare(id), "prepared as the Campaign card's Start")
	var m: Dictionary = s.mission_files_override[0].data
	var full: Dictionary = m.sim.raid
	check(full.waves.size() == 18 and full.batteries.size() == 5, "eighteen waves, five batteries")
	check(m.formations.items[0].members.size() == 4, "Kidon 1, four jets")
	# A short night: the real border and batteries, two jet drones 3 km east of the border at Nevatim's latitude to 9 km
	# inside it, an Emad on Nevatim shown 60 s before it lands, the ballistic warning at 10 s.
	var home := Vector3(full.home[0], full.home[1], 0)
	var bx := _border_x(full.border, home.y)
	var short := full.duplicate(true)
	short.waves = [
		{
			"id": "t1",
			"at_s": 0,
			"unit": "SHAHED-238",
			"count": 2,
			"interval_s": 3,
			"route": [[bx + 3000.0, home.y, 0], [bx - 9000.0, home.y, 0]],
			"call": ["AWX_LOW_FAST", "AWX_JET_DRONES"],
			"target": "nevatim",
			"layer": "iron_dome",
		},
		{
			"id": "t3",
			"at_s": 20,
			"unit": "EMAD",
			"aims": [full.home],
			"interval_s": 10,
			"from_deg": 80,
			"show_s": 60,
			"target": "nevatim",
			"layer": "arrow3",
			"call": ["", ""],
		},
	]
	short.ballistic_call_s = 10
	# The jet goes up 20 km north of the drones' line, 4 km high, inside a zone round it.
	var me := Vector3(bx - 5000.0, home.y + 20000.0, 4000.0)
	short.zones = [
		{"system": "arrow", "at": [me.x, me.y], "r_m": 30000.0, "floor_m": 0.0, "from_s": 0.0, "to_s": 600.0}
	]
	m.sim.raid = short
	s.mission_files_override = [{"name": s.mission_files_override[0].name, "data": m}]
	IafCampaign.forget(s.records_db(), s.pilot(), "epic_fury")
	IafCampaign.start(s.records_db(), s.pilot(), "epic_fury")
	tv = await start_mission(id)
	check(tv.start_engine_on, "the engines running on the runway")
	raid = tv.addon.get_node_or_null("Raid")
	check(raid != null, "the raid's flow under the flight")
	if raid == null:
		return
	s.invulnerable = true
	var w = tv.weapons
	tv.rig.position = tv.world_to_scene(me)
	var v: Vector3 = w.Terrain.dir_to_scene(Vector3(0, 1, 0)) * 180.0
	tv.flight.start(s.own_dir(), tv.player.fm_section, tv.rig.position, Vector3(0, 0, 0), v, airborne_flags())
	tv.gear_down = false
	tv.throttle = 0.8
	check(await _until(func(): return raid.flow != null, 10.0), "the batteries and the flow placed")
	var ad: Node = load("res://shared/ai/air_defence.gd").of(tv)
	check(ad.sites.filter(func(x): return x.friendly).size() == 5, "five batteries on our side")
	check(_said("RAID_SCRAMBLE"), "the scramble call (%s)" % [raid.said])
	check(await _until(func(): return _said("RAID_AIRBORNE"), 5.0), "the pilot's airborne call (%s)" % [raid.said])
	check(await _until(func(): return raid.salvos.has(0), 5.0), "the jet drones launched")
	check(await _until(func(): return _said("RAID_LEAKER"), 120.0), "the leaker call (%s)" % [raid.said])
	var down := func():
		return (
			raid.threats.has(0)
			and raid.threats.has(1)
			and raid.threats.values().slice(0, 2).all(func(e): return int(e.state) >= 3)
		)
	check(await _until(down, 120.0), "both drones brought down")
	for i in [0, 1]:
		var e: Dictionary = raid.threats[i]
		check(
			Vector2(e.world.x - (bx - 9000.0), e.world.y - home.y).length() > 500.0, "drone %d down before its aim" % i
		)
	check(_said("RAID_BALLISTIC"), "the ballistic warning")
	check(await _until(func(): return _said("RAID_BALLISTIC_OVER"), 120.0), "the ballistic launches over")
	check(await _until(func(): return _said("RAID_CLEAN_RTB"), 10.0), "picture clean, return to base")
	check(_said("RAID_ZONE"), "the zone call")
	# The zone the jet is in: the moving map's ring and the DED's CNI line (campaign-plan.md §16.7).
	var zone: Dictionary = tv.cockpit.raid_zone
	check(
		zone.get("system") == "arrow" and is_equal_approx(float(zone.get("r", 0.0)), 30000.0), "the zone (%s)" % [zone]
	)
	var ded: PackedStringArray = tv.cockpit.ufc.lines(tv.cockpit.ufc_nav()) if tv.cockpit.ufc != null else []
	check(ded.size() == 5 and ded[1].strip_edges() == "ARROW ZONE", "the DED names the zone (%s)" % [ded])
	check(raid.flow.passed() >= 1, "the leaker passed the sector (%d)" % raid.flow.passed())
	# The end: the sortie logged, the flight back at the front end, the prologue flown and its debrief open.
	s.campaign_flight = {"id": "epic_fury", "what": "prologue"}
	raid.flow.end_now()
	raid.finish()
	var fe: Node = null
	for k in 600:
		await process_frame
		fe = current_scene
		if fe != null and fe.get("page") == "debrief":
			break
	check(fe != null and fe.get("page") == "debrief", "the prologue's debrief opens")
	var rec: Dictionary = fe.record if fe != null else {}
	check(rec.get("kind") == "raid" and rec.get("pass") == false, "the goal failed (%s)" % [rec.get("reasons")])
	check(str(rec.get("checks", [{}])[0].get("label", {}).get("he", "")).contains('כטב"מים'), "the goal's Hebrew line")
	var st = JSON.parse_string(IafCampaign.state(s.records_db(), s.pilot(), "epic_fury"))
	check(st is Dictionary and bool(st.get("prologue_flown", false)), "the prologue counts as flown")


## The border's x at `y` (world), as raid.rs Plan::inside reads it.
func _border_x(b: Array, y: float) -> float:
	if y >= float(b[0][1]):
		return float(b[0][0])
	for i in b.size() - 1:
		var a: Array = b[i]
		var c: Array = b[i + 1]
		if y <= float(a[1]) and y >= float(c[1]):
			return lerpf(float(a[0]), float(c[0]), (float(a[1]) - y) / (float(a[1]) - float(c[1])))
	return float(b[-1][0])
