# Dev helper (not run by tools/test.sh): the infrared pictures at night, dusk and day (docs/rendering.md §8.4) with
# every graphics option on, each camera and hour the same on every run. PART=pod: the F-15I's targeting pod over the
# city, the open desert and the coast (<scene>_<hour>_pod.png the pod's video, _cockpit.png the window); PART=units: a
# unit on the ground; PART=nav: its navigation pod's picture on the HUD; PART=main: the main view alone.
# SCENE=<name>: the pod over one scene.
# PART=water: the pod over the gulf, the lakes, the pans and the coasts, at night (heat) and by day from the same camera
# (<scene>_heat.png, <scene>_heat_day.png, <scene>_normal.png); WATER=0: with Preferences "Water" off.
# PART=clouds: the same with single clouds between the jet and the ground, the clouds in the normal picture too.
# PART=das: the F-35I's DAS format and the helmet's DAS video. Prints each picture's GPU ms. YEAR_DAY=<day> flies on
# another night (another moon). A real render: run it hidden, one at a time,
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 PART=pod SHOT_DIR=<dir> -- \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_ir_shot.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const HOURS := {"night": 22.0, "dusk": 17.2, "day": 12.0}
## Scene: the jet's world x, y, height (m) and heading, the pod's azimuth and elevation (°) and zoom.
const SCENES := {
	"city": [684000.0, 3541000.0, 1100.0, 300.0, 0.0, -9.0, 1],
	"cityzoom": [676000.0, 3546000.0, 1100.0, 300.0, 0.0, -14.0, 8],
	"desert": [685500.0, 3389800.0, 1500.0, 45.0, 0.0, -9.0, 1],
	"coast": [673000.0, 3560000.0, 1100.0, 235.0, 0.0, -9.0, 1],
	"edge": [689000.0, 3275000.0, 1500.0, 190.0, 0.0, -9.0, 1],  # the terrain's data ends 20 km south
	"clouds": [684000.0, 3541000.0, 5000.0, 300.0, 0.0, -14.0, 1],  # above the single clouds
}
## The pictures of PART=water, as SCENES.
const WATERS := {
	"eilat": [689000.0, 3275000.0, 1500.0, 190.0, 0.0, -9.0, 1],
	"eilat_far": [692500.0, 3291000.0, 3000.0, 190.0, 0.0, -7.0, 2],
	"dead_sea": [738000.0, 3490000.0, 1200.0, 180.0, 0.0, -9.0, 1],
	"dead_sea_70km": [690000.0, 3425000.0, 4000.0, 40.0, 0.0, -4.0, 1],
	"pans": [729500.0, 3447500.0, 1200.0, 180.0, 0.0, -9.0, 1],
	"pans_far": [729000.0, 3466000.0, 3000.0, 180.0, 0.0, -9.0, 2],
	"galilee": [737000.0, 3649000.0, 1200.0, 180.0, 0.0, -9.0, 1],
	"galilee_far": [735000.0, 3664000.0, 3000.0, 175.0, 0.0, -7.0, 1],
	"gaza": [640000.0, 3496000.0, 1100.0, 235.0, 0.0, -9.0, 1],
	"lebanon": [706000.0, 3690000.0, 1100.0, 215.0, 0.0, -9.0, 1],
	"wehda": [770500.0, 3641800.0, 7000.0, 180.0, 0.0, -21.5, 4],
	"golan": [772000.0, 3611000.0, 6500.0, 0.0, 0.0, -14.0, 2],
	"qaraoun": [750500.0, 3695000.0, 7000.0, 0.0, 0.0, -14.0, 4],
	"valley": [738000.0, 3552000.0, 1200.0, 180.0, 0.0, -9.0, 1],
	"valley_far": [737000.0, 3562000.0, 4000.0, 180.0, 0.0, -8.0, 2],
}
## The pictures of PART=clouds, as SCENES: from above the clouds (their tops 2,500 m over the ground), and from below.
const CLOUDS := {
	"above": [684000.0, 3541000.0, 5000.0, 300.0, 0.0, -14.0, 1],
	"abovezoom": [684000.0, 3541000.0, 5000.0, 300.0, 0.0, -14.0, 4],
	"level": [685500.0, 3389800.0, 3600.0, 45.0, 0.0, -4.0, 1],
	"below": [684000.0, 3541000.0, 900.0, 300.0, 0.0, 6.0, 1],
}

var tv: Node
var dir := ""


func _put(p: Array) -> void:
	var pos: Vector3 = tv.world_to_scene(Vector3(p[0], p[1], p[2]))
	var h := deg_to_rad(p[3])
	tv.rig.position = pos
	tv.flight.start(
		settings().own_dir(),
		tv.player.fm_section,
		pos,
		Vector3(0, 0, p[3]),
		Vector3(sin(h), 0, -cos(h)) * 215.0,
		airborne_flags()
	)
	tv.gear_down = false


func _clock(h: float) -> void:
	tv.runtime.misc["0x460"] = h * 3600.0 - tv.runtime.now
	tv._tod_t = -INF


## Viewport `rid`'s mean GPU ms over 60 frames (its first ten left out).
func _ms(rid: RID) -> float:
	RenderingServer.viewport_set_measure_render_time(rid, true)
	await frames(10)
	var sum := 0.0
	for i in 60:
		await RenderingServer.frame_post_draw
		sum += RenderingServer.viewport_get_measured_render_time_gpu(rid) / 60.0
	return sum


func _grab(vp: Viewport, name: String, crop := Rect2i()) -> void:
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if crop.has_area():
		img = img.get_region(crop)
	if img.get_width() < 1000:
		var k := ceili(1000.0 / img.get_width())
		img.resize(img.get_width() * k, img.get_height() * k, Image.INTERPOLATE_NEAREST)
	img.save_png(dir.path_join(name + ".png"))
	var small: Image = img.duplicate()
	small.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for i in 4096:
		sum += small.get_pixel(i % 64, i / 64).get_luminance() / 4096.0
	print("SHOT %s mean %.3f" % [name, sum])


func _look(az: float, el: float) -> void:
	var w = tv.weapons
	var h := deg_to_rad(az)
	var e := deg_to_rad(el)
	w.eo.start(2, true, w.own().pos + Vector3(sin(h) * cos(e), cos(h) * cos(e), sin(e)) * 1.0e6, w.now)


func _zoom(z: int) -> void:
	for i in 4:
		tv.weapons.eo.zoom_step(false)
	while tv.weapons.eo.zoom < z:
		tv.weapons.eo.zoom_step(true)


func run() -> void:
	var fly_gd: GDScript = load("res://flight/fly.gd")  # at run time: it needs the autoloads
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	dir = OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	var s := settings()
	var p: Dictionary = load("res://shared/util/pref_choices.gd").preset("everything")
	for k in p:
		s.set(k, p[k])
	s.water = OS.get_environment("WATER") != "0"
	if OS.get_environment("PART") == "water":
		s.clouds = "original"  # none in the infrared: the water stays in sight
	s.show_info = false
	s.invulnerable = true
	var das := OS.get_environment("PART") == "das"
	var id := sim_mission("nevatim_range" if das else "hatzerim_free")
	if das:
		fly_gd.prepare(id)
	else:
		s.sim_jet = "f15i"
		var day := int(OS.get_environment("YEAR_DAY")) if OS.has_environment("YEAR_DAY") else 300
		var fc := {"flight": 2, "area": "desert", "home": "Hatzerim", "seed": 7, "start_min": 1000, "year": 2026}
		fc.merge({"start_day": day, "start": "air"})
		check(fly_gd.prepare_free(id, fc), "start")
		s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	tv.addon.result = {"pass": true}
	tv.addon.ui.visible = false
	tv.views.set_cockpit(tv.views.COCKPIT)
	tv.in_cockpit = true
	tv._apply_view()
	if das:
		await _das()
	else:
		tv.addon.rules = {}
		match OS.get_environment("PART"):
			"units":
				await _units()
			"main":
				await _main()
			"water":
				await _water(WATERS)
			"clouds":
				await _water(CLOUDS)
			"nav":
				await _nav()
			_:
				await _pod()
	print("RESULT PASS")
	tv.queue_free()
	await frames(5)


func _pod() -> void:
	var w = tv.weapons
	tv.cockpit.mpd.show(1, "TGT_IR")
	var only := OS.get_environment("SCENE")
	for n in SCENES:
		if only != "" and n != only:
			continue
		var c: Array = SCENES[n]
		_put(c)
		await ground_streamed(tv, 60000, 10)
		for h in HOURS:
			_put(c)
			_clock(HOURS[h])
			w._eo_start(2)
			_look(c[3] + c[4], c[5])
			_zoom(c[6])
			await fly(tv, 3.0)
			await _grab(tv.eo_video, "%s_%s_pod" % [n, h])
			if n != "cityzoom":
				await _grab(root, "%s_%s_cockpit" % [n, h])
			var ms := await _ms(tv.eo_viewport.get_viewport_rid())
			print("MS %s %s pod %.2f main %.2f" % [n, h, ms, await _ms(root.get_viewport_rid())])


func _water(scenes: Dictionary) -> void:
	tv.cockpit.mpd.show(1, "TGT_IR")
	var only := OS.get_environment("SCENE")
	for n in scenes:
		if only != "" and n != only:
			continue
		var c: Array = scenes[n]
		_put(c)
		await ground_streamed(tv, 60000, 10)
		for h in ["night", "day"]:
			_put(c)
			_clock(HOURS[h])
			tv.weapons._eo_start(2)
			_look(c[3] + c[4], c[5])
			_zoom(c[6])
			await fly(tv, 2.0)
			tv.frozen = true
			_put(c)
			_look(c[3] + c[4], c[5])
			if tv.vclouds != null:
				tv.vclouds._wind = Vector3.ZERO  # the same clouds on every run
			await frames(20)
			await _grab(tv.eo_video, n + ("_heat" if h == "night" else "_heat_day"))
			if h == "night":
				var pod := await _ms(tv.eo_viewport.get_viewport_rid())
				print("MS %s pod %.2f main %.2f" % [n, pod, await _ms(root.get_viewport_rid())])
			else:
				await _normal(n + "_normal")
			tv.frozen = false


## The pod camera's place and field of view, drawn as the eye sees it.
func _normal(name: String) -> void:
	var vp := SubViewport.new()
	vp.world_3d = root.world_3d
	vp.size = Vector2i(1024, 1024)
	var cam := Camera3D.new()
	vp.add_child(cam)
	tv.add_child(vp)
	cam.cull_mask = tv.eo_camera.cull_mask
	tv._sensor_look(cam, false)
	cam.keep_aspect = tv.eo_camera.keep_aspect
	cam.fov = tv.eo_camera.fov
	cam.near = tv.eo_camera.near
	cam.far = tv.eo_camera.far
	cam.global_transform = tv.eo_camera.global_transform
	cam.current = true
	var clouds: bool = tv.vclouds != null and OS.get_environment("PART") == "clouds"
	if clouds:
		tv.vclouds.attach([cam] as Array[Camera3D], 1 << tv.VolumetricClouds.VIEW_LAYER_0, false)
		cam.cull_mask |= 1 << tv.VolumetricClouds.VIEW_LAYER_0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await frames(24 if clouds else 5)
	await _grab(vp, name)
	if clouds:
		tv.vclouds.views.pop_back().quad.queue_free()
	vp.queue_free()


## A unit on the ground seen from 3 km.
func _units() -> void:
	var w = tv.weapons
	tv.cockpit.mpd.show(1, "TGT_IR")
	var unit = null
	for e in tv.runtime.entities.values():
		if e.get("node") != null and is_instance_valid(e.node) and e != tv.player and e.node.visible:
			var g = tv.terrain.height_at(e.node.position)
			if g != null and absf(e.node.position.y - g) < 8.0:
				unit = e
				break
	if unit == null:
		print("no ground unit")
		return
	var at: Vector3 = tv.scene_to_world(unit.node.position)
	print("unit ", unit.get("name", unit.get("type", "?")), " ", at)
	for h in HOURS:
		_put([at.x - 1800.0, at.y - 1800.0, at.z + 900.0, 45.0])
		_clock(HOURS[h])
		await ground_streamed(tv, 60000, 10)
		w._eo_start(2)
		await fly(tv, 1.0)
		w.eo.start(2, true, at, w.now)
		_zoom(8)
		await fly(tv, 0.5)
		await _grab(tv.eo_video, "units_%s_pod" % h)


## The main view with no infrared picture shown, held still: the same picture on every branch.
func _main() -> void:
	tv.cockpit.mpd.show(1, "ADI")
	for n in ["city", "desert"]:
		_put(SCENES[n])
		await ground_streamed(tv, 60000, 10)
		for h in HOURS:
			for view in ["in", "out"]:
				tv.in_cockpit = view == "in"
				tv._apply_view()
				_put(SCENES[n])
				_clock(HOURS[h])
				await frames(3)
				tv.frozen = true
				_put(SCENES[n])
				await frames(40)
				await _grab(root, "main_%s_%s_%s" % [n, h, view])
				print("MS main %s %s %s %.2f" % [n, h, view, await _ms(root.get_viewport_rid())])
				tv.frozen = false


func _nav() -> void:
	var nav = tv.weapons.nav
	tv.cockpit.mpd.show(1, "ADI")
	tv.cockpit_3d.clickable._system_put("nav_flir", 1.0, 0.0)
	while not tv.cockpit.up("l_hdpt"):
		await fly(tv, 1.0)  # the pod's power
	await fly(tv, 0.5)
	for n in ["city", "desert", "coast", "clouds"]:
		_put(SCENES[n])
		await ground_streamed(tv, 60000, 10)
		for h in HOURS:
			_put(SCENES[n])
			_clock(HOURS[h])
			tv.cockpit_3d.clickable._system_put("nav_flir", 1.0, 2.0)
			await fly(tv, 2.0)
			var off := await _ms(root.get_viewport_rid())
			tv.cockpit_3d.clickable._system_put("nav_flir", 2.0, 1.0)
			nav.power_at = -1.0e6
			await fly(tv, 1.0)
			await _grab(root, "nav_%s_%s_cockpit" % [n, h])
			await _grab(root, "nav_%s_%s_hud" % [n, h], Rect2i(560, 40, 800, 520))
			var ms := await _ms(root.get_viewport_rid())
			var ir := await _ms(tv.ir_viewport.get_viewport_rid()) if "ir_viewport" in tv and tv.ir_viewport else 0.0
			print("MS nav %s %s main off %.2f on %.2f own camera %.2f %s" % [n, h, off, ms, ir, nav.picture_on()])


func _das() -> void:
	tv.cockpit.pcd._show(2, "DAS")
	for n in ["city", "desert", "coast", "clouds"]:
		_put(SCENES[n])
		await ground_streamed(tv, 60000, 10)
		for h in HOURS:
			_put(SCENES[n])
			_clock(HOURS[h])
			await fly(tv, 3.0)
			await _grab(tv.das_viewport, "das_%s_%s" % [n, h])
			print("MS das %s %s %.2f" % [n, h, await _ms(tv.das_viewport.get_viewport_rid())])
	for h in HOURS:
		_put(SCENES.city)
		_clock(HOURS[h])
		await fly(tv, 2.0)
		var off := await _ms(root.get_viewport_rid())
		tv._command([302, 3, 0])
		tv._command([302, 3, 0])  # the DAS video
		await fly(tv, 1.0)
		await _grab(root, "helmet_city_%s" % h)
		var ms := await _ms(root.get_viewport_rid())
		var ir := await _ms(tv.ir_viewport.get_viewport_rid()) if "ir_viewport" in tv and tv.ir_viewport else 0.0
		print("MS helmet %s main off %.2f on %.2f own camera %.2f" % [h, off, ms, ir])
		tv._command([302, 3, 0])
