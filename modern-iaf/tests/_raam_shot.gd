# Dev helper (not run by tools/test.sh): pictures of the F-15I Ra'am (docs/f15i.md §7.1): its Scramble start at Hatzerim
# cut to a pair, in the air (Fly.prepare_free) and parked cold at its spot, seen from a free camera at a few angles
# round the player's jet, unscored. SHOT_DIR names the folder. STARTS: the starts (default "air,ground"; "runway" lines
# up on Hatzerim's runway and takes off at full throttle). START_MIN: the start time, minutes after midnight (default
# 600). AREA: the air start's area, another base (default Ramon: over the Negev). COCKPIT=1 adds the view ahead from the
# seat with the HUD (raam_cockpit_ahead) to the air start. LOW_M: the air start becomes a low pass, the jet put at
# START_ALT_M (m above sea level, default 1,200) and flown down by a scripted stick to LOW_M above the ground, then
# held there (the LOW views). The runway start releases the parking brake every ground start sets (terrain_view.gd)
# and rotates to 10 deg at 150 kt. A real render:
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- \
#     --log-file <temp> --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_raam_shot.gd
extends "res://../tests/godot/base.gd"

## [name, behind (m), right (m), up (m), look-ahead (m)] of each in-flight picture.
const AIR := [
	["raam_air_rear_left", 26.0, -14.0, 6.0, 0.0],
	["raam_air_side", 2.0, 30.0, 1.5, 0.0],
	["raam_air_front_high", -30.0, -12.0, 9.0, 0.0],
	["raam_air_pair", 60.0, 30.0, 14.0, 20.0],
]
## The same round the jet on its spot.
const RUNWAY := [
	["raam_takeoff_side", 6.0, 45.0, 4.0, 0.0],
	["raam_takeoff_rear", 45.0, 18.0, 6.0, 0.0],
]
## The low pass's, from the right and ahead.
const LOW := [
	["raam_low_side", 4.0, 32.0, 2.0, 0.0],
	["raam_low_front_right", -28.0, 22.0, 3.0, 0.0],
]
const GROUND := [
	["raam_ground_front_left", -16.0, -10.0, 2.5, 0.0],
	["raam_ground_rear_right", 18.0, 12.0, 3.0, 0.0],
	["raam_ground_stencil_nose_left", -5.0, -2.6, 0.2, 7.0],
	["raam_ground_stencil_nose_right", -5.0, 2.6, 0.2, 7.0],
	["raam_ground_stencil_intake_left", -2.5, -3.6, -0.2, 3.0],
]

var tv: Node
var _cam: Camera3D
var _view: Array = []
## The scripted stick's aim: "climb" rotates and climbs out at 10 deg, "low" holds LOW_M above the ground.
var _stick := ""
var _low_m := 0.0


func _pre_draw() -> void:
	if not is_instance_valid(_cam) or _view.is_empty():
		return
	var lead: Vector3 = tv.player_world()
	var h := deg_to_rad(float(tv.flight.state().heading))
	var fwd := Vector3(sin(h), cos(h), 0)
	var right := Vector3(cos(h), -sin(h), 0)
	var e3: Vector3 = tv.world_to_global(lead - fwd * _view[1] + right * _view[2] + Vector3(0, 0, _view[3]))
	var at: Vector3 = tv.world_to_global(lead + fwd * _view[4])
	var xf := Transform3D(Basis.looking_at(at - e3, Vector3.UP), e3)
	_cam.global_transform = xf
	RenderingServer.camera_set_transform(_cam.get_camera_rid(), xf)
	_cam.set_perspective(40.0, 0.5, 60000.0)


## The scripted stick of `_stick`, each frame: a pitch aim by a proportional stick, the wings held level.
func _fly_stick() -> void:
	if _stick == "":
		return
	var st: Dictionary = tv.flight.state()
	var pitch := float(st.pitch)
	var aim := 0.0
	if _stick == "climb":
		aim = 10.0 if float(st.speed_kt) > 150.0 else pitch
	else:
		# A climb or sink rate toward LOW_M (m/s), as a flight-path angle at the jet's speed; level where the ground
		# under the jet is not loaded yet.
		var agl: Variant = _agl()
		var vs := clampf((_low_m - agl) * 0.4, -50.0, 15.0) if agl != null else 0.0
		aim = rad_to_deg(asin(clampf(vs / maxf(float(st.speed), 50.0), -1.0, 1.0)))
	var y := clampf((aim - pitch) * 0.08, -0.4, 0.5)
	tv.scripted_stick = Vector2(clampf(-float(st.roll) * 0.03, -0.3, 0.3), y)


## The player's jet's height above the ground under it (m), null where the ground is not loaded.
func _agl() -> Variant:
	var p: Vector3 = tv.player_world()
	var g: Variant = tv.mission_ground(p)
	return p.z - float(g) if g != null else null


func run() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	DirAccess.make_dir_recursive_absolute(dir)
	await require_data()
	var s := settings()
	s.show_info = false
	s.language = "en"
	s.sim_jet = "f15i"
	s.invulnerable = true
	var fly_gd = load("res://flight/fly.gd")
	for start in _env("STARTS", "air,ground").split(","):
		var id := sim_mission("hatzerim_free")
		var fc := {
			"flight": 2,
			"area": _env("AREA", "Ramon"),
			"home": "Hatzerim",
			"seed": 7,
			"start_min": int(_env("START_MIN", "600")),
			"year": 2026,
			"start_day": 300,
			"start": start
		}
		check(fly_gd.prepare_free(id, fc), "the Ra'am's Scramble start (%s)" % start)
		_low_m = float(_env("LOW_M", "0"))
		if start == "air" and _low_m > 0.0:
			_start_low(float(_env("START_ALT_M", "1200")))
		s.free_combat = fc
		tv = await start_mission(id)
		s.mission_files_override = []
		await frames(2)
		tv.addon.rules = {}
		tv.addon.ui.visible = false
		check(tv.player.plane == "f15i", "the player flies our F-15I (%s)" % tv.player.plane)
		await ground_streamed(tv, 30000, 10)
		tv.in_cockpit = false
		_cam = tv.chase
		RenderingServer.frame_pre_draw.connect(_pre_draw)
		process_frame.connect(_fly_stick)
		if start == "runway":
			tv.flight.set_switch("parking_brake", 0)
			tv.throttle = 1.0
			tv._throttle_event()
			_stick = "climb"
		var views: Array = {"air": AIR, "runway": RUNWAY}.get(start, GROUND)
		if start == "air" and _low_m > 0.0:
			views = LOW
			tv.autopilot._engage(0)  # the air start's level autopilot off: the stick flies (autopilot.gd)
			tv.throttle = 0.6  # about 450 kt down low: the ground streams in ahead of the jet
			tv._throttle_event()
			_stick = "low"
			# Down to the pass's height and settled there (at most 3 min).
			var t0: float = tv._sim_time
			var steady := 0.0
			while steady < 8.0 and tv._sim_time - t0 < 180.0:
				await fly(tv, 1.0)
				var agl: Variant = _agl()
				steady = steady + 1.0 if agl != null and absf(agl - _low_m) < 25.0 else 0.0
			print("low pass at %.0f s, %s m above the ground" % [tv._sim_time - t0, _agl()])
			await ground_streamed(tv, 30000)
		for v in views:
			_view = v
			await fly(tv, 16.0 if start == "runway" else 0.5)
			await frames(20)
			await RenderingServer.frame_post_draw
			var img := root.get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.save_png(dir.path_join(String(v[0]) + ".png"))
			print("saved " + String(v[0]))
		RenderingServer.frame_pre_draw.disconnect(_pre_draw)
		process_frame.disconnect(_fly_stick)
		_stick = ""
		tv.scripted_stick = null
		if start == "air" and _env("COCKPIT", "") == "1":
			tv.in_cockpit = true
			await fly(tv, 2.0)
			await RenderingServer.frame_post_draw
			var cimg := root.get_viewport().get_texture().get_image()
			cimg.convert(Image.FORMAT_RGB8)
			cimg.save_png(dir.path_join("raam_cockpit_ahead.png"))
			print("saved raam_cockpit_ahead")
		tv.queue_free()
		await frames(3)
	print("RESULT PASS" if failures == 0 else "RESULT FAIL")


## The player's flight in the pending Scramble mission put at `alt_m` (the entities' 0x2f8, world m), its route's
## point with it.
func _start_low(alt_m: float) -> void:
	var m: Dictionary = settings().mission_files_override[0].data
	var ids: Array = m.formations.items[0].members.map(func(x): return int(x["0x41a"]))
	for e in m.entities.items:
		if ids.has(int(e.get("0x1e", -1))):
			e["0x2f8"] = alt_m
