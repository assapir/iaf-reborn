# A campaign strike day's whole sortie (modern-iaf/docs/campaign-plan.md §17 phase 7), headless, on a new pilot log:
# Epic Fury's day 1 planned (the picked flight: four F-16Is from Ramon against the Tor-M1 site at Kermanshah), its
# mission written and flown (Fly.prepare of the day's menu id) with the player's jet under the test's pilot (IafAi
# `pilot`: the lead's tree flies it as an AI lead, docs/ai.md §8) and the game's top time compression, x4 (C). Each leg:
#   - the tower's start-up clearance (the radio), the start, the taxi and the take-off from parking, the wingmen after;
#   - the route to the tanker over Iraq; there the pilot's radio calls: the door open, "request refuelling" and
#     "Refuel" to the flight; the player's jet and each wingman on the boom (tanker.gd: the piloted jet gets its
#     stations as a wingman does), the fuel taken, all let go together;
#   - the push point, then the target: the sites switch their radars on (range.gd), the GBU-31s released in their GPS
#     LAR, the flight's "Engage" on the site and the turn home (the next steerpoint); hits on the site;
#   - home over the descent point: the landing at Ramon and the stop, which ends the day (campaign_day.gd): the war
#     resolved (day 2), the sortie logged with its debrief record.
# Every kilometre is flown (about 2,500 km in about 4 hours): at x4 and 60 frames a simulated second, the run takes
# about 40 minutes of wall time on the laptop, so tools/test.sh gives it its own time limit.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_campaign_sortie.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const CID := "epic_fury"
## The game's top time compression (terrain_view.gd _time_compress: x1, x2, x4).
const TIME_SCALE := 4
## The pilot's radio calls to the tanker this far from it, m.
const TANKER_CALL_M := 60_000.0

var tv: Node
var _wall0 := 0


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
	var day = JSON.parse_string(IafCampaign.day(db, pilot, CID, "f16i", terrain))
	var picked := {}
	for p in day.get("packages", []) if day is Dictionary else []:
		for f in p.flights:
			if f.get("picked", false):
				picked = f
	check(picked.get("task", "") == "strike" and picked.get("tanker", false), "day 1: a strike flight with a tanker")
	var path: String = IafCampaign.mission(db, pilot, CID, s.disk_path("res://data"), terrain, s.campaign_dir())
	var m: Dictionary = s.load_json(path) if path != "" else {}
	var site_id := String(m.get("campaign", {}).get("sites", [{}])[0].get("id", ""))
	check(m.get("start", {}).get("at", "") == "parking" and site_id != "", "its mission: from parking, at %s" % site_id)
	var before: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	check(load("res://flight/fly.gd").prepare(s.CAMPAIGN_MENU_ID), "Fly.prepare takes the day's mission")
	tv = await start_mission(s.CAMPAIGN_MENU_ID)
	var sf: Node = tv.find_child("SimFlight", true, false)
	var cd: Node = sf.get_node_or_null("CampaignDay") if sf != null else null
	var rg: Node = sf.get_node_or_null("Range") if sf != null else null
	var fa = tv.ai.flight_ai if tv.get("ai") != null else null
	check(
		cd != null and rg != null and fa != null and tv.tanker != null, "the day, the range, the flight and the tanker"
	)
	if cd == null or rg == null or fa == null or tv.tanker == null:
		quit()
		return
	cd.db = db
	_wall0 = Time.get_ticks_msec()
	var addon: Node = tv.addon
	addon.answers = ["ACFT_CLEAR_TO_START", "ACFT_TAXI_TO_RUNWAY", "ACFT_CLEAR_TO_TAKEOFF"]
	check(fa.pilot(1, true), "the test's pilot flies the player's jet, Kidon 1-1")
	check(addon.pick("startup") == "ACFT_CLEAR_TO_START", "the tower clears the flight to start")
	tv._set_time_factor(TIME_SCALE)
	var wings := [2, 3, 4]

	# The start, the taxi and the take-off; the wingmen after the lead.
	var up := await _until(func(): return tv.flight.ap_airborne(), 1800.0)
	if not _leg("airborne"):
		return
	check(up, "Kidon 1-1 airborne (%s)" % fa.state(1).get("stage", ""))
	var all_up := func(): return wings.all(func(n): return fa.state(n).get("stage", "") != "" and _airborne(n))
	check(await _until(all_up, 900.0), "the wingmen airborne")
	if not _leg("all airborne"):
		return

	# The tanker: the calls once within TANKER_CALL_M, then each jet on the boom in turn.
	var tk: Node = tv.tanker
	var near := func(): return tk.position.distance_to(tv.rig.position) < TANKER_CALL_M
	check(await _until(near, 9000.0), "at the tanker (%.0f km)" % (tk.position.distance_to(tv.rig.position) / 1000.0))
	if not _leg("at the tanker"):
		return
	var fuel0 := _fuel_kg()
	var wing_fuel0: Array = wings.map(func(n): return float(fa.state(n).fuel_kg))
	tv._command([296, 1, 0])  # Shift + F1: the door open
	addon.request_refuelling()
	addon.flight_command(0, "refuel")
	var started := func(): return bool(fa.state(1).refuelling)
	check(await _until(started, 60.0), "Kidon 1-1 on the tanker's stations")
	var done := func():
		return not bool(fa.state(1).refuelling) and wings.all(func(n): return not fa.state(n).refuelling)
	var refuelled := await _until(done, 3600.0)
	if not _leg("refuelled"):
		return
	check(refuelled, "every jet refuelled and let go (%s)" % [tk.said.slice(-8)])
	check(tk.player_events.has("contact") and tk.player_events.has("complete"), "Kidon 1-1: %s" % [tk.player_events])
	check(float(tk._given) > 300.0, "Kidon 1-1 took %.0f kg (%.0f kg before)" % [tk._given, fuel0])
	for i in wings.size():
		var took: bool = tk.said.has(["complete", wings[i]])
		check(took, "Kidon 1-%d refuelled (%.0f -> %.0f kg)" % [wings[i], wing_fuel0[i], fa.state(wings[i]).fuel_kg])
	tv._command([296, -1, 0])  # the door closed

	# The push point, then the target's area.
	var route: Array = tv.route
	var tgt := route.find(route.filter(func(w): return int(w.get("action", 0)) == 5)[0])
	check(await _until(func(): return tv.cockpit.current_waypoint >= tgt, 9000.0), "past the push point")
	if not _leg("pushed"):
		return
	var at: Vector2 = route[tgt].world
	var dist := func(): return Vector2(tv.player_world().x, tv.player_world().y).distance_to(at)
	check(await _until(func(): return not rg.placed.get("sites", []).is_empty(), 600.0), "the target's sites stand")
	var sites: Array = rg.placed.get("sites", []).filter(func(r): return r.cid == site_id)
	check(not sites.is_empty(), "%s placed" % site_id)
	if sites.is_empty():
		quit()
		return
	var site: Dictionary = sites[0]
	var w = tv.weapons
	w.select_ag()
	for i in 12:
		if String(w.stores.current_name()).to_lower().contains("gbu-31"):
			break
		_tap(KEY_BRACKETLEFT)
		await frames(2)
	check(String(w.stores.current_name()).to_lower().contains("gbu-31"), "the GBU-31 selected")
	w.master_arm = true
	var in_rng := func(): return w.ag.get("gps", {}).get("in_range", false)
	var lar := await _until(in_rng, 900.0)
	check(lar, "IN RNG on the run-in (%.1f km to go)" % (dist.call() / 1000.0))
	var gbus := func(): return w.stores.total(w.stores.current_type(), w.stores.current_name())
	var carried: int = gbus.call()
	if lar:
		for n in 2:
			w.fire_selected()
			await _until(func(): return false, 0.5)
			w.release_selected()
			await _until(func(): return false, 0.5)
	check(carried - int(gbus.call()) == 2, "both GBU-31s released (%d carried)" % carried)
	addon.flight_command(0, "engage")
	# The egress: the pilot steps to the next steerpoint (the descent point, home) and turns away from the site.
	tv.autopilot.set_waypoint(tgt + 1)
	if not _leg("released"):
		return
	check(not rg._off.has(site), "the site's radars on")
	var hit := func(): return site.ents.any(func(e): return float(e.get("damage", 0.0)) > 0.0 or int(e.state) >= 3)
	check(await _until(hit, 300.0), "hits on %s" % site_id)
	var tels: Array = rg.placed.get("targets", []).filter(func(e): return e.has("tel"))
	var out_s: float = rg.spec.get("targets", []).map(func(t): return float(t.get("tel", {}).get("out_s", INF))).min()
	if not tels.is_empty() and float(tv.runtime.now) > out_s + 120.0:
		check(tels.any(func(e): return e.visible or int(e.state) >= 3), "a launcher out of its hide")

	# Home: the landing at Ramon and the stop end the day (campaign_day.gd), and the flight's scene with it.
	var home: Vector2 = route[-1].world
	# Filled in place (a lambda's assignment to a captured local stays inside it). The sortie's id is read as the day's
	# node leaves (its finish() logged it), before the front end the day's end opens takes Settings.flown_sortie
	# (campaign_page.gd `returned`).
	var last := {}
	cd.tree_exiting.connect(func(): last.sortie = cd.sortie)
	var ended := func():
		if not is_instance_valid(tv) or not is_instance_valid(cd):
			return true
		var st: Dictionary = tv.flight.state()
		var p: Vector3 = tv.player_world()
		last.merge(
			{"on_ground": st.on_ground, "home_km": Vector2(p.x, p.y).distance_to(home) / 1000.0, "kt": st.speed_kt},
			true
		)
		return not cd.result.is_empty()
	check(await _until(ended, 12000.0, false), "the day ended")
	_leg("ended", false)
	check(
		last.get("on_ground", false) and float(last.get("home_km", INF)) < 5.0, "landed and stopped at home: %s" % last
	)
	var after: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, CID))
	check(int(after.day) == 2, "day 2 next")
	var hits_left := int(after.targets[site_id].left) < int(before.targets[site_id].left)
	check(hits_left, "%s: %d -> %d" % [site_id, before.targets[site_id].left, after.targets[site_id].left])
	var sortie := int(last.get("sortie", 0))
	check(sortie > 0, "the sortie logged")
	var rec = JSON.parse_string(String(IafPilotLog.debrief(db, sortie)))
	check(rec is Dictionary and rec.get("kind") == "campaign", "its debrief record")
	IafCampaign.forget(db, pilot, CID)
	quit()


## Waits until `f` holds, at most `limit` s of flight (the runtime's clock); every 10 minutes of flight a line of the
## flight's state. `scene`: the flight's scene must stay (false: `f` itself checks it).
func _until(f: Callable, limit: float, scene := true) -> bool:
	var t0: float = tv._sim_time
	var next := t0 + 600.0
	while not f.call():
		if scene and not is_instance_valid(tv):
			return false
		if tv._sim_time - t0 > limit:
			return false
		if tv._sim_time > next:
			next += 600.0
			_status()
		await process_frame
	return true


func _fuel_kg() -> float:
	return float(tv.flight.state().fuel_lbs) * 0.45359


func _airborne(n: int) -> bool:
	for mm in tv.ai.flight_members():
		if int(mm[0]) == n:
			return mm[1].pilot.flight.ap_airborne()
	return false


func _status() -> void:
	var st: Dictionary = tv.flight.state()
	var p: Vector3 = tv.player_world()
	print(
		(
			"  %5.0f s: wp %d, %s, %.0f m, %.0f kt, fuel %.0f kg, (%.0f, %.0f)"
			% [
				tv._sim_time,
				tv.cockpit.current_waypoint,
				tv.flight.ap_stage(),
				p.z,
				float(st.speed_kt),
				_fuel_kg(),
				p.x,
				p.y
			]
		)
	)


## The leg's line: its flight and wall times. False, a failure and the end of the run: the flight's scene ended
## before it (the player's jet lost). `scene` false: the leg itself ends the scene (the day's end).
func _leg(name: String, scene := true) -> bool:
	var t: float = tv._sim_time if is_instance_valid(tv) else -1.0
	print("LEG %s: %.0f s of flight, %.0f s of wall time" % [name, t, (Time.get_ticks_msec() - _wall0) / 1000.0])
	if scene and not is_instance_valid(tv):
		check(false, "the flight went on to %s" % name)
		quit()
		return false
	return true


func _tap(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		tv._unhandled_input(e)
