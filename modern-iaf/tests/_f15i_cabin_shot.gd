# Dev helper (not run by tools/test.sh): the F-15I's lights and cabin effects (docs/f15i.md §4.1) in a real render, the
# cameras the same before and after: SHOT_OUT/<name>.png. SHOT_WHEN day | night | ground picks a run.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_cabin_shot.gd
extends "res://tests/_f15i_lights_shot.gd"

## Outside, [orbit heading off the nose, pitch] deg and the distance's share of the chase view's.
const OUT := {
	"side": [90.0, 8.0, 0.8],
	"rear": [150.0, 18.0, 0.9],
	"front": [30.0, 6.0, 0.8],
	# close, from the left, to judge the formation strips; "photo" near the reference photo's angle (docs/f15i.md §4.1)
	"photo": [-75.0, -6.0, 0.5],
	"side_close": [-90.0, 10.0, 0.5],
	"rear_close": [-145.0, 22.0, 0.5],
}


func _flight(start_min: int) -> void:
	await _fly_at(start_min, "air")
	for k: String in ["f35i/lights/master", "f15i/console/lt_anti_coll", "f15i/console/lt_tail_flood"]:
		c3d.switches[k] = {"f35i/lights/master": 6.0, "f15i/console/lt_anti_coll": 1.0}.get(k, 2.0)
	c3d.switches["f15i/console/lt_formation"] = 1.0
	await fly(tv, 1.0)
	await _outside()
	tv.views.set_cockpit(tv.views.COCKPIT)
	await fly(tv, 0.5)
	await _shoot(AT.seat, "seat", true)
	for k: String in ["f15i/console/lt_chart", "f15i/console/lt_ufc", "f15i/console/lt_stby_comp"]:
		c3d.switches[k] = 1.0
	await _shoot(AT.seat, "seat_lights", true)
	await _shoot([55.0, -30.0, 60.0], "right_console")
	await _shoot([0.0, 8.0, 70.0], "windshield")
	if c3d.get("fog_shown") != null:
		c3d.fog_shown = 0.8
	await _shoot([0.0, 8.0, 70.0], "windshield_fog")
	if c3d.get("fog_shown") != null:
		c3d.fog_shown = -1.0
	await _shoot([-55.0, -24.0, 45.0], "left_sill")
	await _shoot([28.0, -32.0, 40.0], "vent_handle")
	await _shoot([-20.0, -32.0, 40.0], "canopy_handle")
	c3d.switches["f15i/canopy/jettison"] = 1.0
	tv.flight.set_switch("canopy_jett", 1)
	await fly(tv, 2.0)
	await _shoot([-20.0, -32.0, 40.0], "canopy_pulled")
	await _shoot([0.0, 8.0, 70.0], "canopy_gone")


func _fly_at(start_min: int, at: String) -> void:
	var s := settings()
	var id := sim_mission("hatzerim_free")
	var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": start_min, "start": at}
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's start")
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


func _outside() -> void:
	tv.views.set_orbit(tv.rig, tv.CHASE_OFFS, 1.0, tv.views.CHASE, false)
	for name: String in OUT:
		var v: Array = OUT[name]
		tv.views.orbit_heading = deg_to_rad(v[0]) - PI
		tv.views.orbit_pitch = -deg_to_rad(v[1])
		tv.views.dist = tv.views.dmin * v[2] * 1.8
		await fly(tv, 0.8)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_dir.path_join("%s_%s.png" % [name, _when]))
		print("SHOT ", name, " ", _when)
