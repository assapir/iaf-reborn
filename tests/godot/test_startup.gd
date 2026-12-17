# The start-up (iaf-reborn/menu/startup.gd, docs/front-end.md §18): without assets/install the main scene opens the
# setup wizard (checked on an empty scratch assets folder, so it runs without game data too); with the game data it
# opens the main menu at once, and with Extras → CD launcher the poster shows first and PLAY goes on to the menu.
extends "res://../tests/godot/base.gd"


func wait_scene(path: String) -> bool:
	for i in 300:
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func wait_menu() -> bool:
	return await wait_scene("res://menu/front_end.tscn")


func run() -> void:
	var st = settings()
	# No game data (an empty assets folder, the way a fresh clone or an uninstall leaves it): the setup wizard.
	var empty := OS.get_temp_dir().path_join("iaf-startup-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(empty)
	OS.set_environment("IAF_ASSETS_DIR", empty)
	change_scene_to_file("res://menu/startup.tscn")
	check(await wait_scene("res://setup/wizard.tscn"), "no assets/install: the setup wizard")
	OS.unset_environment("IAF_ASSETS_DIR")
	remove_dir(empty)
	if failures > 0:  # a failed wizard check stays a FAIL, also without the data (the sweep's needs-data)
		return
	await require_data()

	change_scene_to_file("res://menu/startup.tscn")
	await frames(2)
	check(await wait_menu(), "the main menu at once")

	# CD launcher: the poster first; PLAY goes on to the menu.
	st.cd_launcher = true
	change_scene_to_file("res://menu/startup.tscn")
	await frames(3)
	var s: Node = current_scene
	var a: Control = s.get_child(s.get_child_count() - 1)
	check(a.has_signal("play") and s.scene_file_path == "res://menu/startup.tscn", "CD launcher shows first")
	a.press(a.PLAY)
	check(await wait_menu(), "PLAY: the main menu follows")
	st.cd_launcher = false
