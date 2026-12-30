# Dev helper (not run by tools/test.sh): the F-15I's canopy bow lights and HUD control panel (docs/f15i.md §4.1) in a
# real render, on its Scramble air start: SHOT_OUT/<name>_<day|night>.png, the camera the same for each light off and
# on. With an older model in place, whose lights have no nodes, only the pictures it can show are taken.
#   bow_off / bow_on               the whole canopy bow, every light out and lit
#   ready_off / ready_on           READY, the refuelling door shut and open
#   lock_off / lock_on             LOCK / SHOOT, without a lock and with the radar locked on the wingman
#   panel_<nav|aa|ag|inst>         the HUD panel close, each master mode's button lit
#   panel_rej_bit                  SYM at REJ 1 with VID CONT at OFF; the BIT indicator white
#   seat                           the whole front from the seat, the camera of the photo "F-15e cockpit.jpg"
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_lights_shot.gd
extends "res://tests/test_f15i_lights.gd"

## [head yaw, head pitch over the cockpit's look-down, view across] deg.
const AT := {
	"ready": [-20.0, 24.5, 20.0],
	"lock": [-31.0, 17.5, 20.0],
	"bow": [0.0, 26.0, 75.0],
	"panel": [0.0, -19.5, 22.0],
	"seat": [-1.98, -4.41, 83.3],
}

## The photo's camera off the eye (_f15i_cockpit_shot.gd PHOTO_LEAN).
const PHOTO_LEAN := Vector3(-0.0125, 0.009, 0.029) * 0.5

var _dir := ""
var _when := ""


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	_dir = OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(_dir)
	var s := settings()
	s.sim_jet = "f15i"
	s.show_info = false
	s.invulnerable = true
	s.mpd_frame = true
	for hour in [600, 1320]:
		_when = "day" if hour == 600 else "night"
		if OS.get_environment("SHOT_WHEN") in ["", _when]:
			await _flight(hour)
	s.mpd_frame = false


func _flight(start_min: int) -> void:
	var s := settings()
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": start_min, "start": "air"}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble air start")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	await fly(tv, 3.0)
	c3d = tv.cockpit_3d
	c = tv.cockpit
	w = tv.weapons
	print("night ", c.night, " power ", c.power)
	await _take("bow", "bow_off")
	await _take("ready", "ready_off")
	tv._press([296, 1, 0])
	await fly(tv, 0.5)
	await _take("ready", "ready_on")
	await _take("seat", "seat")
	tv._press([296, -1, 0])
	await _take("lock", "lock_off")
	if c3d.find_child("HUD_AA", true, false) == null:  # the older model
		await _take("panel", "panel_nav")
		return
	c.master_button(1)
	await _lock()
	await fly(tv, 0.5)
	check(bool(c3d.lamps_lit.get("lock_shoot", false)), "LOCK / SHOOT lit")
	await _take("lock", "lock_on")
	tv._press([296, 1, 0])
	await fly(tv, 0.5)
	await _take("bow", "bow_on")
	tv._press([296, -1, 0])
	await _take("panel", "panel_aa")
	for m in [[2, "ag"], [3, "inst"], [0, "nav"]]:
		c.master_button(m[0])
		await _take("panel", "panel_" + m[1])
	tv._press([305, 6, 0])
	tv._press([305, 7, 1])
	tv.player_damage.flags[12] = true
	await _take("panel", "panel_rej_bit")
	tv.player_damage.flags[12] = false


func _take(at: String, name: String) -> void:
	await _shoot(AT[at], name, at == "seat")


func _shoot(v: Array, name: String, lean := false) -> void:
	tv.views.lean_to = PHOTO_LEAN if lean else null
	c.focal_3d = c.get_viewport_rect().size.x / 2.0 / tan(deg_to_rad(v[2]) / 2.0)
	tv.views.snap = Vector2(deg_to_rad(v[0]), deg_to_rad(v[1]))
	await fly(tv, 0.6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join("%s_%s.png" % [name, _when]))
	print("SHOT ", name, " ", _when)
