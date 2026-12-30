# Dev helper (not run by tools/test.sh): every labelled panel of the F-15I's cockpit (docs/f15i.md §4.1) close up from
# the seat's eye in a real render, by day and at night: SHOT_OUT/<view>_<day|night>.png. SHOT_VIEWS (names, commas) and
# SHOT_WHEN (day / night) take only some; SHOT_LAMPS=1 lights every lamp (the light test), as <view>_lamps_<when>.png,
# with "lox" taken as OXY TEST runs the oxygen gauge down.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_OUT=<dir> -- --log-file <t> \
#     --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_f15i_labels_shot.gd
extends "res://tests/_f15i_lights_shot.gd"

## [head yaw, head pitch over the cockpit's look-down, view across] deg.
const VIEWS := {
	"seat": [-1.98, -4.41, 83.3],
	"ufc": [0.0, -13.5, 18.0],
	"mpd_l": [-19.3, -10.7, 27.0],
	"mpd_r": [18.5, -10.4, 27.0],
	"mpcd": [0.0, -26.0, 26.0],
	"upper_l": [-16.5, -2.0, 14.0],
	"fire": [-30.0, -13.5, 17.0],
	"upper_r": [16.5, -2.0, 14.0],
	"hyd": [29.5, -11.0, 20.0],
	"armt": [-28.5, -22.0, 16.0],
	"emer_jett": [-12.0, -26.0, 14.0],
	"gear": [-28.5, -28.5, 16.0],
	"knee_l": [-19.0, -36.0, 14.0],
	"flap": [-12.6, -34.8, 9.0],
	"lower_r": [22.0, -23.5, 26.0],
	"jfs": [27.0, -27.5, 14.0],
	"pedestal": [0.0, -34.0, 24.0],
	"caution": [34.5, -24.0, 11.0],
	"con_l_fwd": [-45.0, -33.0, 34.0],
	"con_l_wall": [-75.0, -32.0, 34.0],
	"con_l_mid": [-85.0, -45.0, 40.0],
	"con_l_in": [-72.0, -60.0, 42.0],
	"con_l_aft": [-108.0, -48.0, 40.0],
	"con_r_fwd": [40.0, -36.0, 26.0],
	"lox": [45.0, -30.5, 9.0],
	"vtr": [40.0, -48.0, 20.0],
	"con_r_mid": [57.0, -36.0, 30.0],
	"con_r_aft": [80.0, -41.0, 40.0],
}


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
	c3d.body_off = true  # the pilot's arms stand over the left console
	c = tv.cockpit
	w = tv.weapons
	var tail := ""
	if OS.get_environment("SHOT_LAMPS") != "":
		c3d.lamp_test = true
		tail = "_lamps"
	var only := OS.get_environment("SHOT_VIEWS")
	for v: String in VIEWS:
		if only == "" or v in only.split(","):
			if tail != "" and v == "lox":
				tv.flight.set_switch("lox_test", 1)
				await fly(tv, 2.6)
			await _shoot(VIEWS[v], v + tail, v == "seat")
