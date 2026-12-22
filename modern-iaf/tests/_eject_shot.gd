# Dev helper (not run by tools/test.sh): an ejection in a real render (docs/f15i.md §4.7), from a Scramble air start.
# SHOT_JET: f15i (without), f16i, f16d or f35i. SHOT_OUT/<jet>_<t>.png at each of SHOTS' times after the pull (s): the
# fly-by view, on the jet, from 5 s on the player's parachute.
#   flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_JET=f15i SHOT_OUT=<dir> -- \
#     --log-file <t> --resolution 1920x1080 --path modern-iaf -s ../modern-iaf/tests/_eject_shot.gd
extends "res://../tests/godot/base.gd"

## In a flight the debrief comes 5 s after the pull; air_start holds it open for the later ones.
const SHOTS := [2.3, 2.8, 4.5, 7.0]


func run() -> void:
	if DisplayServer.get_name() == "headless":
		check(false, "needs a window")
		return
	await require_data()
	var jet := OS.get_environment("SHOT_JET") if OS.has_environment("SHOT_JET") else "f15i"
	var tv: Node = await load("res://tests/test_eject_own.gd").air_start(self, jet)
	var dir := OS.get_environment("SHOT_OUT")
	DirAccess.make_dir_recursive_absolute(dir)
	tv._eject()
	var t0: float = tv._sim_time
	for t: float in SHOTS:
		while tv._sim_time - t0 < t:
			await process_frame
		await _save(dir.path_join("%s_%.1f.png" % [jet, t]))
		print("SHOT ", jet, " ", t, " seats ", tv._seats.size(), " parachuters ", tv._parachuters.size())
	check(tv._chute != null, "%s: the player's parachute" % jet)


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
