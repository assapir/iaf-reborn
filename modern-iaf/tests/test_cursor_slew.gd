# The cursor keys (Ctrl + arrows, commands 139 / 140) held while they go over to another sensor, on each jet, headless
# in the air: let go there, the radar's cursor stops, as it does with nothing changed. The F-16s' keys follow the
# display command (the HSD commanded), the F-35I's and the F-15I's the pod's picture (started). The other way on the
# F-16s: the pod slewed, then the radar commanded, stops too.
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
	var fc := {"flight": 1, "area": "Ramon", "home": HOMES[jet], "seed": 7, "start_min": 600}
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
	for change in [false, true]:
		check(await _command(true), "%s: the radar commanded (%s)" % [jet, c.soi_format()])
		w.radar.set_cursor(0.3, 0.5)
		await fly(tv, 0.2)
		var at := _cursor()
		tv._apply_held(-1, [139, 40, 0])
		await fly(tv, 0.3)
		check(_cursor().distance_to(at) > 0.001, "%s: the key moves the cursor" % jet)
		if change and jet.begins_with("f16"):
			check(await _command(false), "%s: another display commanded (%s)" % [jet, c.soi_format()])
		elif change:
			w._eo_start(w.EoSensor.FLIR)
			check(w.eo.mode == w.EoSensor.FLIR, "%s: the pod's picture started" % jet)
		tv._apply_held(-1, [139, 0, 0])
		await fly(tv, 0.2)
		at = _cursor()
		await fly(tv, 0.5)
		check(
			_cursor().distance_to(at) < 0.001,
			"%s: the key let go%s: it stops (%s -> %s)" % [jet, " after the change" if change else "", at, _cursor()]
		)
	if jet.begins_with("f16"):
		tv._press([240, 0, 0])  # the HUD commanded: the keys slew the pod
		w._eo_start(w.EoSensor.FLIR)
		await frames(2)
		tv._apply_held(-1, [139, 40, 0])
		check(w.eo.track == w.eo.FREE and w.eo.rate.x != 0.0, "%s: the key slews the pod" % jet)
		check(await _command(true), "%s: the radar commanded" % jet)
		tv._apply_held(-1, [139, 0, 0])
		check(w.eo.track == w.eo.TRACK, "%s: the key let go: the pod stops" % jet)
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
