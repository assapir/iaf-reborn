# Real-render pictures of telemetry's screens (modern-iaf/docs/telemetry-plan.md §4), English and Hebrew, on a scratch
# telemetry folder (nothing of the player's read or written; no endpoint, nothing sent):
#   tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=/tmp/tel SHOT_PART=setup -- --log-file /tmp/tel.log \
#     --path modern-iaf --resolution 1100x720 -s ../modern-iaf/tests/_telemetry_shot.gd
#   the same with SHOT_PART=game and --resolution 1920x1080 for the front end's.
# Writes SHOT_DIR/setup_<lang>.png (setup's first page, one answer picked), hangar_<lang>.png (the Hangar's question),
# general_<lang>.png (Settings → General) and sent_<lang>.png (Show what is sent).
extends "res://../tests/godot/base.gd"


func run() -> void:
	var dir := OS.get_environment("SHOT_DIR")
	check(dir != "", "SHOT_DIR is set")
	DirAccess.make_dir_recursive_absolute(dir)
	var s := get_root().get_node("Settings")
	var tel := OS.get_cache_dir().path_join("iaf-telemetry-shot-%d" % OS.get_process_id())
	s.telemetry_force_ask = true
	var setup := OS.get_environment("SHOT_PART") == "setup"
	for lang in ["en", "he"]:
		IafTelemetry.open(tel.path_join(lang + "-setup"), "dev")
		s.language = lang
		if not setup:
			await _game(dir, lang, tel)
			continue
		change_scene_to_file("res://setup/wizard.tscn")
		await frames(5)
		var w: Control = current_scene
		w._consent("usage", "send")
		await frames(8)
		_snap(dir, "setup_" + lang)
	s.language = "en"
	s.telemetry_force_ask = false
	_rm(tel)


func _game(dir: String, lang: String, tel: String) -> void:
	var s := get_root().get_node("Settings")
	IafTelemetry.open(tel.path_join(lang + "-game"), "dev")
	change_scene_to_file("res://main.tscn")
	await frames(8)
	var fe: Control = current_scene
	fe.close_modal()
	fe.show_page("hangar")
	fe.consent_modal()
	await frames(8)
	_snap(dir, "hangar_" + lang)
	fe.close_modal()
	s.telemetry_usage = "send"
	s.telemetry_crash = "send"
	IafTelemetry.record({"t": "campaign", "id": "epic_fury", "day": 3, "result": "day_done"})
	fe.pref_group = "general"
	fe.show_page("prefs")
	fe._about("telemetry_usage")
	await frames(8)
	_snap(dir, "general_" + lang)
	fe.show_page("telemetry")
	await frames(8)
	_snap(dir, "sent_" + lang)


func _snap(dir: String, name: String) -> void:
	var path := dir.path_join(name + ".png")
	check(get_root().get_texture().get_image().save_png(path) == OK, "saved " + path)


func _rm(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		_rm(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
