# The cursor keys (Ctrl + arrows, commands 139 / 140) on each jet, headless in the air: they move the sensor whose
# display is commanded (the radar's cursor with the pod's picture running too), and it stops when they are let go, also
# after the display command moved on with the key held: the F-16s' to the HSD, the F-35I's and the F-15I's to the pod.
# The other way too: the pod slewed, then the radar commanded. A pod that tracks keeps its track when the radar's cursor
# moves. The FLIR page key commands the pod's display, brought up first where the F-35I's layout hides it.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_cursor_slew.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## Per jet its Scramble mission and the DMS commands (cockpit.gd dms) that step the display command round.
const JETS := {
	"f16i": ["ramon_free", [1]],
	"f16d": ["ramat_david_free", [1]],
	"f35i": ["nevatim_free", [1, 3]],
	"f15i": ["hatzerim_free", [4, 2, 4, 3, 4, 0, 4, 1]]
}

const HOMES := {"f16i": "Ramon", "f16d": "Ramat David", "f35i": "Nevatim", "f15i": "Hatzerim"}

var tv: Node
var c: Control
var w


func run() -> void:
	await require_data()
	for jet in JETS:
		await _jet(jet)


func _jet(jet: String) -> void:
	var s := settings()
	s.sim_jet = jet
	s.invulnerable = true
	s.mpd_frame = jet == "f15i"
	var id := sim_mission(JETS[jet][0])
	var fc := {"flight": 1, "area": "desert", "home": HOMES[jet], "seed": 7, "start_min": 600}
	fc.merge({"year": 2026, "start_day": 300, "start": "air"})
	check(load("res://flight/fly.gd").prepare_free(id, fc), "%s: the air start" % jet)
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	await fly(tv, 2.0)
	c = tv.cockpit
	w = tv.weapons
	if jet.begins_with("f16"):  # the radar on the left MFD, the HSD on the right one: both can be commanded
		c.mfds[0].real_fmt.show_format("FCR")
		c.mfds[1].real_fmt.show_format("HSD")
		await frames(2)
	else:  # the pod's picture running, on the F-15I's right MPD
		if jet == "f15i":
			c.mpd.show(1, "TGT_IR")
		if w.eo.mode == w.EoSensor.NONE:
			w._eo_start(w.EoSensor.FLIR)
		await frames(3)
	for change in [false, true]:
		check(await _command(true), "%s: the radar commanded (%s)" % [jet, c.soi_format()])
		w.radar.set_cursor(0.3, 0.5)
		await fly(tv, 0.2)
		var at := _cursor()
		tv._apply_held(-1, [139, 40, 0])
		await fly(tv, 0.3)
		check(_cursor().distance_to(at) > 0.001, "%s: the key moves the cursor" % jet)
		if change:
			check(await _command(false), "%s: another display commanded (%s)" % [jet, c.soi_format()])
		tv._apply_held(-1, [139, 0, 0])
		await fly(tv, 0.2)
		at = _cursor()
		await fly(tv, 0.5)
		check(
			_cursor().distance_to(at) < 0.001,
			"%s: the key let go%s: it stops (%s -> %s)" % [jet, " after the change" if change else "", at, _cursor()]
		)
	# The pod: with the HUD commanded on the F-16s (no pod on them here), by the FLIR page key on the others.
	if jet.begins_with("f16"):
		tv._press([240, 0, 0])
		w._eo_start(w.EoSensor.FLIR)
	else:
		check(await _command(true), "%s: the radar commanded, the pod's picture running" % jet)
		tv._press([90, 6, 0])
	await frames(3)
	check(c.soi_format() == ("" if jet.begins_with("f16") else "TGP"), "%s: commanded (%s)" % [jet, c.soi_format()])
	var radar_at := _cursor()
	tv._apply_held(-1, [139, 40, 0])
	check(w.eo.track == w.eo.FREE and w.eo.rate.x != 0.0, "%s: the key slews the pod" % jet)
	await fly(tv, 0.3)
	check(_cursor().distance_to(radar_at) < 0.001, "%s: not the radar's cursor" % jet)
	check(await _command(true), "%s: the radar commanded" % jet)
	tv._apply_held(-1, [139, 0, 0])
	check(w.eo.track == w.eo.TRACK, "%s: the key let go: the pod stops" % jet)
	# A slew ended by the picture going off, then a unit tracked: the radar's cursor leaves that track alone.
	w.eo.pan(40, 0, w.now, Vector2.ZERO, Vector3.ZERO, null)
	w.eo.stop()
	w.eo.start(w.EoSensor.FLIR, true, "unit", w.now)
	check(w.eo.target == "unit", "%s: the pod tracks a unit" % jet)
	tv._apply_held(-1, [139, 40, 0])
	tv._apply_held(-1, [139, 0, 0])
	check(w.eo.target == "unit", "%s: the radar's cursor moved, the pod keeps its track" % jet)
	if jet == "f35i":  # a layout whose TFLIR is on a hidden portal: the FLIR page key brings it up and commands it
		w.eo.stop()
		for i in 8:
			if "TFLIR" in c.pcd.main and not c.pcd.shown(c.pcd.main.find("TFLIR")):
				break
			tv._press([300, 8, 0])
			await frames(2)
		check(not c.pcd.on_glass("TFLIR"), "%s: the TFLIR hidden (%s)" % [jet, c.pcd.main])
		check(await _command(true), "%s: the radar commanded, the TFLIR hidden" % jet)
		tv._press([90, 6, 0])
		await frames(3)
		check(c.pcd.on_glass("TFLIR") and c.soi_format() == "TGP", "%s: I shows and commands it" % jet)
	s.mpd_frame = false
	tv.queue_free()
	await frames(5)


func _cursor() -> Vector2:
	return w.radar.real.cursor


## Steps the display command to the radar (`radar`), or to a display that is neither the radar nor the HUD.
func _command(radar: bool) -> bool:
	for i in 12:
		var soi: String = c.soi_format()
		if (soi == "FCR") if radar else (soi != "FCR" and soi != ""):
			return true
		var steps: Array = JETS[settings().sim_jet][1]
		tv._press([240, steps[i % steps.size()], 0])
		await frames(2)
	return false
