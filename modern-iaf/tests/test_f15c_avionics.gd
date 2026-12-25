# The F-15C Baz's displays and avionics in flight (modern-iaf/docs/research/f15baz.md §11), headless, in the Baz itself
# (_f15c_jet.gd), on hatzerim_free put in the air:
# - the radar scope and the round warning scope draw their own formats, inside the glass; the armament page names the
#   Baz's stations;
# - the radar panel's knobs and the steering knob work the radar, the HUD and the mechanical HSI; VI hides the g;
# - the HUD's scales and rows stay on the combiner glass seen from the seat, at their widest, in every mode;
# - AIM-7Ms are ready with a tank aboard (its waiver) and with the conformal tanks;
# - the jammer works only while the EL/L-8222 hangs on the jet, an AI Baz's too; no missile approach warner; the
#   interrogator;
# - the autopilot steers to no TACAN station; no radar altimeter; no NCTR or EWWS on the COOLIE switch;
# - the F-15C's own voice set, and nobody in a back seat.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15c_avionics.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const Baz := preload("res://tests/_f15c_jet.gd")
const LOAD := {
	"0": "cft",
	"1": {"id": "python-5", "count": 2},
	"3": "aim-7m",
	"4": "ell-8222",
	"5": "tank-610",
	"6": "aim-120",
	"7": "aim-7m",
	"9": {"id": "python-5", "count": 2}
}


func run() -> void:
	await require_data()
	var s := settings()
	s.language = "en"
	Baz.register(s)
	var id := sim_mission("hatzerim_free")
	check(load("res://flight/fly.gd").prepare(id), "hatzerim_free prepared as the front end's Fly")
	var m: Dictionary = s.mission_files_override[0].data
	Baz.rebadge(m)
	s.set_jet("f15c")
	var unit: String = s.disk_path("res://data/db/units/f15c.json")
	var weapons: String = s.disk_path("res://data/db/weapons")
	var a: Dictionary = JSON.parse_string(IafBriefing.arming(unit, weapons, JSON.stringify(LOAD), ""))
	check(not a.blocked and a.unmet.is_empty(), "Sparrows, a tank, the pod and the conformal tanks (%s)" % [a.unmet])
	var flight := int(load("res://shared/mission/mission_runtime.gd").player_flight(m).flight)
	s.arm_loadouts = {flight: JSON.parse_string(IafBriefing.sim_load(unit, weapons, JSON.stringify(LOAD)))}
	s.arm_cft = true
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	var def: Dictionary = s.airframe(tv.player.type)
	check(s.airframe_id(tv.player.type) == "f15c" and not tv.cockpit.displays.is_empty(), "in the Baz")
	check(not bool(def.get("wso", false)), "one seat: nobody in the back speaks")
	var st0: Dictionary = tv.flight.state()
	var g = tv.terrain.height_at(st0.position)
	var pos: Vector3 = st0.position + Vector3(0, 3000.0 + float(g if g != null else 0.0) - st0.position.y, 0)
	tv.rig.position = pos
	var vel: Vector3 = (st0.forward * Vector3(1, 0, 1)).normalized() * 200.0
	var flags := airborne_flags()
	flags["cft"] = s.arm_cft
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, st0.heading), vel, flags)
	await fly(tv, 1.0)
	_scopes(tv)
	await _hud_on_glass(tv)
	await _stores(tv)
	await _radar(tv)
	await _steering(tv)
	_wind(tv)
	await _autopilot(tv)
	_absent(tv)
	_ai_jammer(tv)
	await _ew(tv)
	tv.queue_free()
	await frames(5)


## The Real HUD on its combiner (tools/f15c/cockpit.json [HUD]) at the wide view and zoomed in: every scale and row at
## its widest inside the glass seen from the seat, in NAV, ILS with the gear down, the radar missile, the Python, the
## gun, a GPS bomb and the gun on the ground. The field's corners and the world-fixed symbols may leave the glass.
func _hud_on_glass(tv: Node) -> void:
	var was: Vector2i = await project_window()
	var c = tv.cockpit
	for zoom in [c.ZOOM_MIN, c.ZOOM_MAX]:
		c.zoom = zoom
		await frames(5)
		var ins: Array = widest_real_hud_inputs(c.hud)
		var strafe: Dictionary = ins[0].duplicate(true)
		strafe.weapons.hud_mode = 4
		ins.append(strafe)
		for i in ins:
			i.gear_down = false
		for y in [5.0, -5.0]:
			var ils: Dictionary = ins[0].duplicate(true)
			ils.merge({"gear_down": true, "ils": Vector2(10.0, y), "steer": "ILS-N"}, true)
			ins.append(ils)
		for i in ins:
			i.g = -9.0
			var off := {}
			for alt in range(49500, 50000, 50):  # the scales' labels at every place they pass
				i.alt_ft = float(alt)
				i.kcas = 800.0 + (alt - 49500) / 10.0
				i.heading = 330.0 + (alt - 49500) / 50.0
				for p in ClassDB.instantiate("IafRealHud").frame(c.hud._field(), i).outer:
					var pts := real_hud_points(c.hud, {"outer": [p]})
					if not pts.all(func(q): return Geometry2D.is_point_in_polygon(c.hud.position + q, c.hud_clip)):
						off[String(p.get("text", p.k))] = true
			check(
				c.hud_on_glass and off.is_empty(),
				(
					"the HUD on the glass, mode %d%s, zoom %.1f (outside: %s)"
					% [i.weapons.hud_mode, " with the gear down" if i.gear_down else "", zoom, off.keys()]
				)
			)
	c.zoom = c.ZOOM_MIN
	root.size = was
	await frames(5)


func _row(tv: Node, node: String) -> Dictionary:
	return tv.cockpit_3d.clickable._controls.filter(func(e): return e[0].name == node)[0][1]


func _turn(tv: Node, node: String, to: float) -> float:
	var cl = tv.cockpit_3d.clickable
	cl.put(_row(tv, node), to)
	await fly(tv, 0.3)
	return cl.value(_row(tv, node))


func _scopes(tv: Node) -> void:
	var c = tv.cockpit
	check([c.mpd.state(0).shown, c.mpd.state(1).shown] == ["VSD", "RWR"], "the two scopes' formats")
	check(c.mfds[0].f15.shown.size() > 0 and c.mfds[1].f15.shown.has("rwr"), "both drawn")
	var rwr = c.mfds[1].f15._fmt("RWR")
	check(rwr.R < 64.0 and rwr.K * rwr.R + rwr.SIZE < 64.0, "the warning scope's symbols stay inside the round glass")


func _stores(tv: Node) -> void:
	var w = tv.weapons
	var c = tv.cockpit
	var names: Array = range(9).map(func(i): return w.stores.name_of(i))
	check("AIM-7M" in names and "ECM" in names, "the load: %s" % [names])
	w.select_aa()
	await fly(tv, 0.3)
	for k in 9:
		if w.stores.name_of(w.stores.cur) == "AIM-7M":
			break
		w.select_station(names.find("AIM-7M"))
		await fly(tv, 0.2)
	check(w.stores.name_of(w.stores.cur) == "AIM-7M", "a Sparrow selected (%s)" % w.stores.name_of(w.stores.cur))
	check(w.unmet_need() == "", "ready with a tank aboard: the Baz's waiver (%s)" % w.unmet_need())
	c.mpd.show(2, "ARMT")
	await frames(4)
	check(c.mpd.state(2).shown == "ARMT", "the armament page on the colour display")


func _radar(tv: Node) -> void:
	var r = tv.weapons.radar
	tv._press([62, 0, 0])  # A/A
	await fly(tv, 0.5)
	await _turn(tv, "BAZ_RDR_EL", 2.0)
	check(int(r.real.get("bars", 0)) == 4, "EL SCAN: four bars (%s)" % r.real.get("bars"))
	await _turn(tv, "BAZ_RDR_EL", 0.0)
	check(int(r.real.get("bars", 0)) == 1, "one bar (%s)" % r.real.get("bars"))
	await _turn(tv, "BAZ_RDR_AZ", 0.0)
	check(int(r.real.get("half", 0)) == 10, "AZ SCAN: 10° either side (%s)" % r.real.get("half"))
	await _turn(tv, "BAZ_RDR_AZ", 2.0)
	check(int(r.real.get("half", 0)) == 60, "60° (%s)" % r.real.get("half"))
	for at in [0.0, 2.0]:
		var got := await _turn(tv, "BAZ_RDR_RANGE", at)
		check(is_equal_approx(got, at), "RANGE at %s (%s, scale %s)" % [at, got, tv.cockpit.radar.get("idx")])
	for at in [0.0, 1.0, 2.0]:
		var got := await _turn(tv, "BAZ_RDR_FRAME", at)
		var kept := int(r.real.cntl[6])
		check(is_equal_approx(got, at) and kept == int(at), "FRAME STORE at %s: %s older frames" % [at, kept])
	for at in [1.0, 2.0, 0.0]:
		var got := await _turn(tv, "BAZ_RDR_MODE", at)
		var now := "VSR" if r.real.vsr else "TWS" if r.mode == 5 else "RWS" if r.mode == 4 else str(r.mode)
		check(is_equal_approx(got, at) and now == ["RWS", "TWS", "VSR"][int(at)], "MODE SEL at %s: %s" % [at, now])


func _steering(tv: Node) -> void:
	var c = tv.cockpit
	tv._press([98, 0, 0])
	await fly(tv, 0.5)
	var want := {0.0: "NAV", 1.0: "TCN", 2.0: "ILS-N", 3.0: "ILS-T"}
	for at in want:
		await _turn(tv, "BAZ_STEER_MODE", at)
		check(c.steering() == want[at], "the steering knob at %d: %s" % [at, c.steering()])
		var word: String = want[at].replace("-", "")  # as TO 1F-15A-1 fig. 1-15 draws it
		check(_hud_says(tv, word), "the HUD's NAV window: %s" % word)
	await _turn(tv, "BAZ_STEER_MODE", 0.0)
	var stp: Dictionary = c.steer_bearing()
	var hands: Dictionary = c.hsi_hands()
	var hdg: float = c.true_deg(float(c.state.heading))
	var off := 999.0 if stp.is_empty() else absf(wrapf(hands.bearing + hdg - float(stp.bearing), -180.0, 180.0))
	check(off < 0.5, "the HSI's bearing pointer on the steerpoint (%s, %s)" % [hands, stp])
	var power: int = c.power
	check(hands.flag == 0.0, "the HSI's flag away with the power on")
	c.power = 0
	check(c.hsi_hands().flag == 1.0, "the HSI's red flag without power")
	c.power = power
	await _turn(tv, "BAZ_HSI_CRS", 0.25)
	hands = c.hsi_hands()
	hdg = c.true_deg(float(c.state.heading))
	check(absf(wrapf(hands.course + hdg - 90.0, -180.0, 180.0)) < 1.0, "the course arrow at 090 (%s)" % hands.course)
	var g_shown := _hud_says(tv, "G")
	tv.cockpit_3d.clickable.put(_row(tv, "BAZ_MODE_VI"), 1.0)
	await fly(tv, 0.3)
	check(c.hud_vi and int(c.mpd.state(0).master) == 1, "VI: an A/A mode of its own")
	check(g_shown and not _hud_says(tv, "G"), "the HUD's g, none in VI")
	tv._press([98, 0, 0])
	await fly(tv, 0.3)
	check(not c.hud_vi, "another master mode ends it")


## The wind on the up-front display: a true wind from the north keeps a bearing of 0 to 360 on the grid.
func _wind(tv: Node) -> void:
	var was: int = tv.radio.wind_from
	for at in [0, 360]:
		tv.radio.wind_from = at
		tv.apply_wind()
		check(tv.wind_from >= 0.0 and tv.wind_from <= 360.0, "the wind from %d: %.1f on the grid" % [at, tv.wind_from])
	tv.radio.wind_from = was
	tv.apply_wind()


## A text of the Real HUD (the F-15A/C's) ends in `s`.
func _hud_says(tv: Node, s: String) -> bool:
	return tv.cockpit.hud.real_hud_prims().outer.any(
		func(p: Dictionary) -> bool: return str(p.get("text", "")).ends_with(s)
	)


## No coupled steering (TO 1F-15A-1 p. 1-31): with the knob at TCN, or turned to it, the autopilot follows no station.
func _autopilot(tv: Node) -> void:
	await _turn(tv, "BAZ_STEER_MODE", 1.0)
	tv._on_autopilot(2)
	await fly(tv, 0.3)
	check(not tv.f15_coupled and not tv.flight.f15_ap_on(), "the knob at TCN: the autopilot not coupled to it")
	await _turn(tv, "BAZ_STEER_MODE", 0.0)
	tv._on_autopilot(2)
	await fly(tv, 0.3)
	check(tv.autopilot.mode == 2, "the route's mode flies")
	await _turn(tv, "BAZ_STEER_MODE", 1.0)
	check(not tv.f15_coupled and tv.autopilot.mode == 2 and not tv.f15_auto_plt, "turned to TCN: it flies on")
	tv._on_autopilot(0)
	await _turn(tv, "BAZ_STEER_MODE", 0.0)


## What the jet lacks: the radar altimeter, whatever the power-up brought up, and the COOLIE switch's NCTR and EWWS.
func _absent(tv: Node) -> void:
	var c = tv.cockpit
	check(c.power == 2 and not c.up("rdr_alt") and c.up("fcr"), "no radar altimeter; the radar up")
	check(not c._ufc15_nav().has("agl_ft"), "no radar height for the up-front display")
	var path := OS.get_temp_dir().path_join("modern-iaf-f15c-coolie-%d.jsonl" % OS.get_process_id())
	var was = tv._log
	tv._log = FileAccess.open(path, FileAccess.WRITE)
	tv._log_st = tv.flight.state()
	tv._cockpit_note("the log takes a note")
	tv._press([305, 4, 0])
	tv._log = was
	var said := FileAccess.get_file_as_string(path)
	DirAccess.remove_absolute(path)
	check("takes a note" in said and not "NCTR" in said, "COOLIE inboard: no word of an NCTR or EWWS")


## An AI Baz jams with the pod on its stations and not without it.
func _ai_jammer(tv: Node) -> void:
	var cb = tv.ai.combat
	var u = cb.Unit.new()
	var ent := {"key": "test baz", "type_code": int(tv.player.type)}
	cb.units[ent.key] = u
	u.stations = [{"w": {"name": "AIM-7M"}, "count": 1}, {"w": {"name": "ECM"}, "count": 1}]
	tv.ai._set_jam(ent, true)
	check(is_equal_approx(ent.jam, 0.3), "an AI Baz with the pod jams (%s)" % ent.jam)
	tv.ai._set_jam(ent, false)
	check(ent.jam == 0.0, "off by its tree")
	u.stations[1].count = 0
	tv.ai._set_jam(ent, true)
	check(ent.jam == 0.0, "without the pod it does not (%s)" % ent.jam)
	cb.units.erase(ent.key)


func _ew(tv: Node) -> void:
	var w = tv.weapons
	var c = tv.cockpit
	check(w.ews != null and not w.ews.maw and w.ews.aiff, "the interrogator, no missile approach warner")
	await _turn(tv, "BAZ_AAI_MASTER", 0.0)
	check(not w.ews.aiff, "the AAI master off: no interrogation")
	await _turn(tv, "BAZ_AAI_MASTER", 1.0)
	check(w.jammer_aboard(), "the pod's jammer")
	tv._press([70, 0, 0])
	await fly(tv, 0.2)
	check(w.ecm_on() and is_equal_approx(w.jam_share(), 0.3), "J: it jams (%s)" % w.jam_share())
	var pod: int = range(9).filter(func(i): return w.stores.name_of(i) == "ECM")[0]
	w._drop_stations([pod], true)
	await fly(tv, 0.3)
	check(not w.jammer_aboard() and not w.ecm_on() and w.jam_share() == 0.0, "the pod gone: no jammer, its lamp out")
	tv._press([70, 0, 0])
	await fly(tv, 0.2)
	check(not w.ecm_on(), "J: nothing to switch on")
	w.ews.twd_button(4)
	await fly(tv, 0.5)
	var shown: Array = c.mfds[1].f15.shown.rwr.labels
	check(shown.size() == 4, "SYS TEST's four threats on the round warning scope (%s)" % [shown])
	check(c.ews.get("maw", []).is_empty(), "no missile warning drawn")
