# Modern IAF's music (modern-iaf/docs/sound.md §1.12, menu/music.gd): the sting on the start, then the theme looped on
# the music's player (the Master bus, the music volume); Fly fades it out and stops it while the flight loads; back in
# the front end the theme plays again.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_music.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


func until(cond: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame
	return cond.call()


func run() -> void:
	var s := settings()
	if not FileAccess.file_exists(s.assets_dir().path_join("converted/modern-iaf/missions/missionlist.json")):
		print("NEEDS DATA: this test reads the sim's compiled missions (./modern-iaf-setup)")
		return
	load("res://tests/test_front_end.gd").fixture(s)
	s.sim_jet = "f16i"
	change_scene_to_file("res://main.tscn")
	await frames(3)
	var fe: Control = current_scene
	var p: AudioStreamPlayer = root.get_node_or_null("MenuMusic")
	check(p != null and p.playing and not p.stream.loop, "the start plays the sting")
	check(absf(p.stream.get_length() - 12.06) < 0.05, "the sting: 12 s")
	var music: GDScript = load("res://menu/music.gd")
	music.fade()  # Fly during the sting: its end must not start the theme
	p.stop()
	p.finished.emit()
	await frames(1)
	check(not p.playing, "a sting faded out by Fly: no theme after it")
	p.get_meta("fade").kill()
	music.sting()
	p.stop()  # the sting at its end
	p.finished.emit()
	await frames(1)
	var theme := p.stream as AudioStreamOggVorbis
	check(
		p.playing and theme != null and theme.loop and absf(theme.get_length() - 224.0) < 0.01,
		"the theme follows, looped (224 s)"
	)
	check(p.bus == "Master" and p.get_parent() == root, "the music plays on the Master bus, from the root")
	fe.show_page("mission")
	await frames(2)
	check(p.playing and p.stream == theme, "the other screens keep the theme on")
	fe.fly_mission(fe.missions[fe.mission_i])
	await frames(2)
	check(p.has_meta("fade") and p.get_meta("fade").is_valid(), "Fly: the theme fades out")
	check(
		await until(func(): return current_scene != null and current_scene.name == "TerrainView", 60.0),
		"Fly starts the flight"
	)
	check(await until(func(): return not p.playing, 30.0), "the theme has stopped in the flight")
	change_scene_to_file("res://main.tscn")
	await frames(3)
	check(p.playing and (p.stream as AudioStreamOggVorbis).loop, "back in the front end the theme plays again")
