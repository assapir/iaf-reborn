# The update on start (docs/release.md §7) against a local fake release, offline: an older nightly finds the newer
# one in the release's nightly.json, shows its dialog (the front end's look, also over the setup wizard; a click
# outside is Later; Don't ask me again stores the choice; Always download asks nothing), downloads, checks and unpacks
# it beside a scratch game folder, and the swap puts it in place (the old one kept until cleanup); then setup's check
# on a scratch data folder finds nothing before a run finished a step there (Always download starts none), and the
# steps to run again after. Linux and macOS (tar).
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_update.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const OLD := "0.1.0-nightly.20261101+aaaaaaa"
const NEW := "0.1.0-nightly.20261125+bbbbbbb"


func run() -> void:
	var updater: GDScript = load("res://shared/util/updater.gd")
	var tmp := OS.get_cache_dir().path_join("iaf-test-update-%d" % OS.get_process_id())
	var release := tmp.path_join("release")
	var app := tmp.path_join("Modern IAF")
	DirAccess.make_dir_recursive_absolute(release)
	DirAccess.make_dir_recursive_absolute(app)
	DirAccess.make_dir_recursive_absolute(tmp.path_join("src/Modern IAF"))
	FileAccess.open(app.path_join("v"), FileAccess.WRITE).store_string("1")
	FileAccess.open(tmp.path_join("src/Modern IAF/v"), FileAccess.WRITE).store_string("2")
	var name := "modern-iaf-nightly-linux-x86_64.tar.gz"
	var tgz := release.path_join(name)
	OS.execute("tar", ["-czf", tgz, "-C", tmp.path_join("src"), "Modern IAF"])
	var size := FileAccess.get_file_as_bytes(tgz).size()
	var entry := {"name": name, "version": NEW, "size": size, "sha256": FileAccess.get_sha256(tgz)}
	FileAccess.open(release.path_join("nightly.json"), FileAccess.WRITE).store_string(
		JSON.stringify({"assets": [entry]})
	)
	OS.set_environment("IAF_UPDATE_NO_RESTART", "1")

	# Over the setup wizard (--setup after an update), whose theme has no panel or check box: the front end's look.
	var wizard := Control.new()
	wizard.theme = load("res://setup/wizard_theme.gd").make()
	root.add_child(wizard)
	current_scene = wizard
	var u := _updater(updater, app, release, tmp)
	await frames(2)
	check(u.offer.get("version", "") == NEW and u.bar.visible, "the newer nightly is offered: " + u.line.text)
	check(
		u.bar.theme != wizard.theme and u.bar.theme.has_stylebox("panel", "PanelContainer"),
		"over the setup wizard: the front end's look, its panel"
	)
	check(u.bar.theme.has_stylebox("focus", "CheckBox"), "over the setup wizard: the front end's check box")
	current_scene = null
	wizard.queue_free()
	check(u.line.text.contains(NEW) and u.update_button.visible, "its dialog names the version, with Update")
	check(u.dont_ask.visible and u.block.visible, "with Don't ask me again, over the screen")
	u._on_update()
	await _answered(u, ["unpacked", "failed"])
	var new := IafSetup.update_stage_dir(app).path_join("Modern IAF")
	check(u.state == "unpacked", "downloaded, checked and unpacked: " + u.state + " " + u.line.text)
	check(FileAccess.get_file_as_string(new.path_join("v")) == "2", "the new version is beside the game")
	check(IafSetup.update_swap(app, new) == "", "the swap")
	check(FileAccess.get_file_as_string(app.path_join("v")) == "2", "the game's folder holds the new version")
	var old := app.get_base_dir().path_join(".Modern IAF.old")
	check(FileAccess.get_file_as_string(old.path_join("v")) == "1", "the old version is kept until the new one starts")
	IafSetup.update_cleanup(app)
	check(not DirAccess.dir_exists_absolute(old), "cleanup removes the old version")
	u.queue_free()

	# Always download: no question, the download starts at once.
	settings().update_mode = "always"
	u = _updater(updater, app, release, tmp)
	await frames(2)
	check(not u.update_button.visible, "Always download asks nothing")
	await _answered(u, ["unpacked", "failed"])
	check(u.state == "unpacked", "Always download downloads and unpacks: " + u.state)
	u.queue_free()
	IafSetup.update_cleanup(app)
	OS.execute("rm", ["-rf", IafSetup.update_stage_dir(app)])
	settings().update_mode = "ask"

	# A click outside the dialog is Later; with Don't ask me again ticked, Later stores Never.
	u = _updater(updater, app, release, tmp)
	await frames(2)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	u.block.gui_input.emit(click)
	check(u.offer.is_empty() and settings().update_mode == "ask", "a click outside dismisses the dialog")
	u.queue_free()
	u = _updater(updater, app, release, tmp)
	await frames(2)
	u.dont_ask.button_pressed = true
	u.block.gui_input.emit(click)
	check(settings().update_mode == "never" and u.is_queued_for_deletion(), "Don't ask me again + Later: Never")
	settings().update_mode = "ask"

	# A settings file from before the three choices: the old switch's Off ([gameplay] update_check) reads as Never.
	var kept: ConfigFile = settings().write_config()
	var before := ConfigFile.new()
	before.set_value("gameplay", "update_check", false)
	settings().read_config(before)
	check(settings().update_mode == "never", "the old switch's Off reads as Never")
	before.set_value("gameplay", "update_check", true)
	settings().update_mode = "ask"
	settings().read_config(before)
	check(settings().update_mode == "ask", "the old switch's On keeps Ask")
	settings().read_config(kept)

	# A wrong checksum: refused, the game stays.
	entry.sha256 = "00" + entry.sha256.substr(2)
	FileAccess.open(release.path_join("nightly.json"), FileAccess.WRITE).store_string(
		JSON.stringify({"assets": [entry]})
	)
	u = _updater(updater, app, release, tmp)
	await frames(2)
	u._on_update()
	await _answered(u, ["unpacked", "failed"])
	check(u.state == "failed" and u.bar.visible, "a download with another SHA-256 is refused: " + u.line.text)
	u.queue_free()

	# A data folder inside the game's folder: refused with its line.
	OS.set_environment("IAF_ASSETS_DIR", app.path_join("data"))
	u = _updater(updater, app, release, tmp)
	await frames(2)
	u._on_update()
	check(u.state == "failed" and u.line.text == u.s("data_inside"), "a data folder inside the game's: " + u.line.text)
	u.queue_free()
	OS.unset_environment("IAF_ASSETS_DIR")

	# The old version could not be put back: its line, and Close (apply() hid the button) to quit the copy.
	u = _updater(updater, app, release, tmp)
	await frames(2)
	u.later_button.visible = false
	u._stuck(app)
	check(u.later_button.visible and u.later_button.text == u.s("close"), "stuck: its line with Close: " + u.line.text)
	u.queue_free()

	# The same version or none newer: no line. Setup's check on a data folder never set up (no choice file, no
	# stamp), with Always download: nothing, no run. Once a run finished a step there: its line.
	var assets := tmp.path_join("assets")
	DirAccess.make_dir_recursive_absolute(assets.path_join("converted/modern-iaf/missions"))
	OS.set_environment("IAF_ASSETS_DIR", assets)
	var mode: String = settings().update_mode
	settings().update_mode = "always"
	u = _stale_check(updater, release)
	await _answered(u, [""])
	check(not is_instance_valid(u), "never set up: no steps")
	check(not settings().setup_update, "never set up: Always download starts no setup")
	if is_instance_valid(u):
		u.queue_free()
	settings().update_mode = mode
	# The Include boxes' choice alone (no run): still nothing.
	IafSetup.sim_save_excluded(assets, PackedStringArray())
	u = _stale_check(updater, release)
	await _answered(u, [""])
	check(not is_instance_valid(u), "a choice but no run: no steps")
	if is_instance_valid(u):
		u.queue_free()
	FileAccess.open(assets.path_join("converted/modern-iaf/sim-db.stamp"), FileAccess.WRITE).store_string("older")
	u = _stale_check(updater, release)
	await _answered(u, [""])
	check(is_instance_valid(u) and u.offer.is_empty(), "no newer nightly: no offer")
	check(is_instance_valid(u) and u.stale.size() >= 6 and u.bar.visible, "setup's steps to run again: " + u.line.text)
	if is_instance_valid(u):
		u.queue_free()
	OS.unset_environment("IAF_ASSETS_DIR")
	OS.execute("rm", ["-rf", tmp])


## Waits until updater `u` is in one of `states` or freed (setup's check found nothing). By the clock: its jobs run on
## threads, and headless frames go by faster than a busy machine answers.
func _answered(u, states: Array) -> void:
	var end := Time.get_ticks_msec() + 20000
	while is_instance_valid(u) and not u.state in states and Time.get_ticks_msec() < end:
		await process_frame


## An updater of version NEW (no newer one in the release), added to the tree: it goes on to setup's check.
func _stale_check(updater: GDScript, release: String) -> CanvasLayer:
	var u: CanvasLayer = updater.new()
	u.own = NEW
	u.base = release
	u.os_name = "Linux"
	root.add_child(u)
	return u


## An updater of version OLD over the scratch game folder `app` and the local release, added to the tree.
func _updater(updater: GDScript, app: String, release: String, tmp: String) -> CanvasLayer:
	var u: CanvasLayer = updater.new()
	u.own = OLD
	u.app = app
	u.base = release
	u.os_name = "Linux"
	u.updates = tmp.path_join("updates")
	root.add_child(u)
	return u
