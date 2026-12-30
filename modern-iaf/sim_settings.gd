# Modern IAF's Settings (autoload, modern-iaf/README.md): the shared settings with the sim's data roots and profile.
# The sim reads its own data only: the readers of the original game's resource layout take converted/own (the same
# layout, compiled by iaf-sim), and the install is a path that does not exist, so a shared reader that still reaches
# for the original's files finds nothing. The 1998-only switches are fixed (PROFILE).
extends "res://shared/settings.gd"

## The switches between the 1998 game and our replacements, fixed to ours (no preferences row in the sim; plan.md
## "physics", "options"). The F-16 switch follows the jet flown (set_jet). The cockpit (modern-iaf/docs/cockpit.md): the
## 3D cockpit, the Real HUD and the real MFD formats (in colour by the jets' definitions, the Barak's in
## data/planes/f16.json). No
## textured sky: its cloud layer is the original's art (Clouds Volumetric, ours, stays a choice). The look switches
## whose "original" is the 1998 art the sim does not have are ours too: the airbases (the sim's own runways, taxiways
## and aprons, airbases_file()), the water, the night lights, the effects (2026-11-08: "original" airbases drew no
## taxiway or apron in the sim). The ground renders as in the original game flown at its best (the user, 2026-11-13:
## "just copy what it does"): Sky Atmospheric, Colour grading Original (modern-iaf/docs/terrain.md §15). The ground and
## model textures, the roads and the scenery follow their data (_apply_profile). No aids: the original Gameplay page's
## switches are off (the user, 2026-11-08).
const PROFILE := {
	"airbases": "detailed",
	"sky": "atmospheric",
	"colour_grading": "original",
	"terrain_closeup": true,
	"water": true,
	"night_lights": "detailed",
	"particle_effects": true,
	"rolling_wheels": true,
	"hud_ladder": "conformal",
	"bomb_release": "real",
	"briefing_map": "modern",
	# The weather is the mission's (no Rain row): dry until a mission brings its own (weather.gd level).
	"rain": "mission",
	"cockpit_3d": "3d",
	"textured_sky": false,
	"hud_style": "real",
	"real_mfds": "real",
	"models": "detailed",
	"world_scale": "real",
	"flight_data": "real",
	"weapon_data": "real",
	"f15_variant": "raam",
	# Its towns are denser over the whole theatre (modern-iaf/docs/scenery.md §6).
	"scenery_far": "light",
	# The walls in their own colours at any distance (look study proposal 2, modern-iaf/docs/scenery.md §7).
	"building_palette": true,
	# No town labels: the 1998 game's (shared/terrain/town_labels.gd); the sim draws no names over the view (the Mac
	# play test, 2026-11-11).
	"town_labels": false,
	# The threat display shows the SAM and AAA radars searching the jet, not only their locks (docs/rwr.md §7, ai.md §15).
	"rwr_search": true,
}
## No aids (the user, 2026-11-08): the original's Gameplay page's switches, all off (easy_landing's default is on).
## Applied with PROFILE; never logged (has_setting): the sim has no such switch.
const NO_AIDS := {
	"no_wind": false,
	"no_blackouts": false,
	"no_spins": false,
	"no_stalls": false,
	"easy_landing": false,
	"easy_aiming": false,
	"no_malfunctions": false,
	"invulnerable": false,
	"no_crashes": false,
	"unlimited_ammo": false,
	"unlimited_fuel": false,
}
## The bisect switch (front-end.md §11.1): the graphics features IAF_SAFE=<list> or `--safe <list>` (comma-separated,
## "all" for every one) turns off for one run, whatever the settings say; each name with the settings it forces (the
## others are read through safe_off). The settings file keeps the player's own values (write_config).
const SAFE := {
	"sky": {"sky": "original"},
	"grading": {"colour_grading": "original"},
	"closeup": {"terrain_closeup": false},
	"textures": {"ground_textures": "original"},
	"water": {"water": false},
	"clouds": {"clouds": "original"},
	"scenery": {"scenery": "off"},
	"shadows": {"shadows": false},
	"taa": {"antialiasing": "msaa4"},
	"upscaling": {"upscaling": "off"},
	"cockpit_origin": {},
	"patches": {},
	"glass": {},
	"hudglow": {},
	"look": {},
}
## The sim's front end script (front_end_overlay, has_setting).
const FRONT_END := "res://menu/front_end.gd"
## The sim's own planes data (under modern-iaf/: merged over an aircraft definition, airframe_def; the cockpit folders).
const PLANES := "data/planes"
## The sim's display and UI font (the user's choice, 2026-11-03): Heebo (SIL OFL 1.1, data/fonts/OFL.txt), a variable
## font (wght 100-900). modern-iaf/docs/cockpit.md §5.
const UI_FONT := "data/fonts/Heebo-VariableFont_wght.ttf"
## The HUD / MFD / PCD face (Approvals A9: a stroke font): Hershey's Roman Simplex as a TTF
## (tools/modern-iaf/hershey_font.py; the notice in data/fonts/HERSHEY.txt). modern-iaf/docs/cockpit.md §5.
const HUD_FONT := "data/fonts/HersheySimplex.ttf"
## The joystick's axis roles in the order of joy_axes (x, y, throttle, rudder, the rocker; iaf_tools::devices ROLES).
const JOY_ROLES := ["roll", "pitch", "throttle", "rudder", "trim"]
## The known joysticks' default maps (modern-iaf/docs/front-end.md §9.3).
const DEVICE_MAPS := "data/devices"
## The only parts of assets/converted the sim reads (converted()): its compiled data, its terrain, its missions and
## object database, and objects.json (its "sim.bdb" key; modern-iaf/README.md "How the sim reads its data").
## The 1998 game's UNINSTALL keeps them (iaf_setup::SIM_CONVERTED; its test checks the two lists match).
const OWN_CONVERTED := [
	"own/", "terrain/israel/", "terrain/iran/", "modern-iaf/", "missions/sim.bdb.json", "objects/objects.json"
]

## The original game's paths refused since the start (converted(), install()): the M0 probe fails on any.
var rejected: PackedStringArray = []
## The features off for this run (SAFE's names; parse_safe); a test sets its own.
var safe := parse_safe()
var _safe_kept := {}  # the player's values of the settings `safe` forces, for the settings file
var _safe_logged := {}

## The cockpit dirs' root: under assets/ (relative) or absolute (a test's).
var own_cockpits := "converted/own/cockpits"
var _sim_airframes := {}
var _sim_planes := {}  # _planes()'s
## The plane the pilot picked on the front end: its unit id (f16i, f16d, f35i; settings.cfg [sim] jet); "" before the
## first pick.
var sim_jet := ""
## The sortie the last flight stored (flight/sim_flight.gd), for the front end to open its debrief when the flight
## ends; 0 = none.
var flown_sortie := 0
## The campaign flight in the air (menu/campaign_page.gd flying): {id, what ("prologue", "day")}, for the front end to
## resolve when the flight ends; {} = none.
var campaign_flight := {}
## The checklist notebook's help line was shown (flight/kneeboard.gd: once, in the pilot's first start-up mission;
## settings.cfg [sim] notebook_help_seen).
var notebook_help_seen := false
## Setup's Done page adds Modern IAF to the system's applications menu (setup/wizard.gd menu_entry; settings.cfg [sim]
## menu_entry): on until the player unticks it.
var menu_entry := true
## The frame time measured during the last flight on this computer (flight/frame_meter.gd; settings.cfg [sim]
## frame_measured): {"ms", "size" [w, h], "settings" (the Preset row's settings then)}; {} before the first flight.
var frame_measured := {}
## The Scramble screen's picks and the last Fly's draw (front-end.md §2.1; settings.cfg [sim] free_combat): {flight
## (1, 2, 4), start (air, runway, ground), area (a place's name, IafFreeCombat.area, drawn at Fly), seed (the enemy's
## draw)}; modern-iaf/flight/free_combat.gd draws and places the enemy from it. {} before the first visit.
var free_combat := {}
## Settings → General's Usage data and Crash reports (modern-iaf/docs/telemetry-plan.md §4.2): "send", "dont", or ""
## before the first-run question was answered. Kept by IafTelemetry in user://telemetry, not in settings.cfg.
var telemetry_usage: String:
	get:
		return _consent("usage")
	set(v):
		IafTelemetry.set_consent("usage", v == "send")
var telemetry_crash: String:
	get:
		return _consent("crash")
	set(v):
		IafTelemetry.set_consent("crash", v == "send")
## A picture of the first-run question in a test run (tests/_telemetry_shot.gd): asked though the run is a test.
var telemetry_force_ask := false
var _fonts := {}  # display_font's, by style
var _symbol_files: Array[FontFile] = []  # _symbol_fonts'
var _keys: Array = []  # has_setting's
## The player's joystick axes (devices_file); a test sets its own.
var devices_path := ""
## The laptop key map (front-end.md §9.1: no numpad keys), picked on a platform without a numpad: macOS. A Mac with a
## full keyboard gets it too; its player can put any command on the numpad on the Keys screen. A test sets it.
var laptop_keys := OS.get_name() == "macOS"


func _init() -> void:
	super()
	scenery = "on"  # the sim's default (the DEFAULT button's too)
	shadow_reach = "far"  # the sim's default (look study proposal 5)


func _ready() -> void:
	super()
	if restarting:
		return
	if OS.get_name() == "Windows" and DisplayServer.get_name() != "headless":
		IafTelemetry.watch_window(DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE))
	# Telemetry's folder; a test, CI or agent run opens none (it records, asks and sends nothing, telemetry-plan.md §4.5).
	if not isolated() and not IafTelemetry.test_run():
		IafTelemetry.open(ProjectSettings.globalize_path("user://telemetry"), version())
		_watch_run()
	var key_table: GDScript = load("res://shared/controls/key_table.gd")
	key_table.mac_symbols = true  # "Option" and "⌘" on a Mac (front-end.md §9.1)
	key_table.combos = true  # two modifiers on a key (docs/controls.md §2)
	_apply_profile()
	_take_old_bindings()
	apply_devices.call_deferred()  # after the Joystick autoload is in the tree
	ThemeDB.get_default_theme().default_font = display_font("ui")  # every Control's text unless it sets its own


## The running mark's sign of life (telemetry-plan.md §2.7), once a minute on every screen, paused or not.
func _watch_run() -> void:
	var t := Timer.new()
	t.name = "RunAlive"
	t.wait_time = 60.0
	t.autostart = true
	t.ignore_time_scale = true
	t.process_mode = Node.PROCESS_MODE_ALWAYS
	t.timeout.connect(IafTelemetry.alive)
	add_child(t)


## The player asked to quit: from here the run counts as ended cleanly, so a game that takes seconds to close (setup's
## last step, a load) and is ended by hand is no crash. A flight quit with the jet lost keeps its record.
func quit() -> void:
	IafTelemetry.quitting()
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("close_if_lost"):
		scene.close_if_lost()
	# Godot first ends the warm-up's queued compiles, 3-13 s on a first start: the window goes at once, not frozen.
	if load("res://shared/util/shader_warmup.gd").under_way():
		get_window().mode = Window.MODE_MINIMIZED
	await super()


func read_config(cfg: ConfigFile) -> void:
	super(cfg)
	sim_jet = str(cfg.get_value("sim", "jet", ""))
	var pid = cfg.get_value("sim", "pilot", -1)
	pilot_id = pid if pid is int else -1
	notebook_help_seen = cfg.get_value("sim", "notebook_help_seen", false) == true
	menu_entry = cfg.get_value("sim", "menu_entry", true) != false
	var fm = cfg.get_value("sim", "frame_measured", {})
	frame_measured = fm if fm is Dictionary else {}
	var fc = cfg.get_value("sim", "free_combat", {})
	free_combat = fc if fc is Dictionary else {}
	_apply_profile()


func write_config(values := {}) -> ConfigFile:
	# The player's values of the settings still forced (one changed in Preferences during the run is the player's).
	var kept := {}
	for n in safe:
		for key in SAFE.get(n, {}):
			if _safe_kept.has(key) and get(key) == SAFE[n][key]:
				kept[key] = _safe_kept[key]
	var cfg := super(values.merged(kept))
	cfg.set_value("sim", "jet", sim_jet)
	cfg.set_value("sim", "pilot", pilot_id)
	cfg.set_value("sim", "notebook_help_seen", notebook_help_seen)
	cfg.set_value("sim", "menu_entry", menu_entry)
	if not frame_measured.is_empty():
		cfg.set_value("sim", "frame_measured", frame_measured)
	if not free_combat.is_empty():
		cfg.set_value("sim", "free_combat", free_combat)
	return cfg


## The tower's taxi greeting by the clock of the day (the user, 2026-11-12: no good morning at 23:00): MORNING
## 05:00–12:00, AFTERNOON 12:00–17:00, EVENING 17:00–05:00.
func tower_greeting(hour: int) -> String:
	var h := posmod(hour, 24)
	if h >= 5 and h < 12:
		return "MORNING"
	if h >= 12 and h < 17:
		return "AFTERNOON"
	return "EVENING"


## The sim's front end (menu/front_end.gd, modern-iaf/docs/front-end.md): where the game starts and a flight ends.
func front_end_scene() -> String:
	return "res://main.tscn"


## Over the frozen flight: the pause menu (Esc) or the Preferences.
func front_end_overlay() -> Control:
	return load(FRONT_END).new()


## The records' folder: user://, or in isolated runs (tests) a temporary folder of the process's own, removed at its
## exit (two test runs at once never share one). The records database is in it and the JSON records from before it
## (debriefs/, pilots/) that its first open imports (storage.md §5).
func records_dir() -> String:
	return OS.get_temp_dir().path_join("modern-iaf-records-%d" % OS.get_process_id()) if isolated() else "user://"


func _exit_tree() -> void:
	IafTelemetry.quitting()  # a quit without quit(): the wizard's Close
	super()
	if isolated() and DirAccess.dir_exists_absolute(records_dir()):  # a free flight writes no records
		_remove_dir(records_dir())


## Deletes the folder `dir` and everything in it.
static func _remove_dir(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		_remove_dir(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


## The records database (IafPilotLog, storage.md §5), an absolute path.
func records_db() -> String:
	return ProjectSettings.globalize_path(records_dir().path_join("modern-iaf.sqlite"))


## A campaign day's picked flight's mission (IafCampaign.mission, campaign-plan.md §9.3): its name and menu id
## (iaf_campaign CAMPAIGN_MENU_ID), written beside the records, not into assets/.
const CAMPAIGN_DAY := "campaign_day"
const CAMPAIGN_MENU_ID := 2190


func campaign_dir() -> String:
	return records_db().get_base_dir().path_join("campaign")


## Readable mission `name`'s file, an absolute path: a campaign day's in campaign_dir() (`campaign_day`, and each day's
## own copy `campaign_day_<day>` that its sortie names), else res://data/missions. Every reader of a readable mission
## asks here.
func readable_mission(name: String) -> String:
	if name.begins_with(CAMPAIGN_DAY):
		return campaign_dir().path_join(name + ".json")
	return disk_path("res://data/missions/%s.json" % name)


## The active pilot, whose sorties the log holds: Settings.pilot_id (the front end's pilot list, settings.cfg [sim]
## pilot), else the default pilot 14.
func pilot() -> int:
	return pilot_id if pilot_id >= 0 else IafPilotLog.default_pilot()


func _apply_profile() -> void:
	for key in PROFILE:
		set(key, PROFILE[key])
	for key in NO_AIDS:
		set(key, NO_AIDS[key])
	# The stores in kg (data-formats.md §3): without it a tank-370's 2470 lb would load as 2470 kg of fuel.
	better["fix_stores_weight"] = true
	# Real behaviour (modern-iaf/docs/flight-model.md §9.12, weapons.md): the mission's wind moves the AI jets and the
	# falling stores and turns the runways into it (the 6-DoF feels it and its gusts always), and the original's bugs
	# fixed. The flight-model options of the set belong to the original model, which the player never flies here.
	for id in [
		"wind", "fix_fall_heading", "fix_skill_damage", "fix_lock_threat", "fix_bomb_burst", "fix_ghost_collision"
	]:
		better[id] = true
	# The CC0 textures setup downloads (assets/thirdparty/ambientcg): ours whenever they are there.
	var ground: GDScript = load("res://shared/terrain/ground_textures.gd")
	ground_textures = "ambientcg" if ground.available() else "original"
	model_detail = "ambientcg" if load("res://shared/util/model_detail.gd").available() else "original"
	# The roads: the sim's own once it has them. The scenery is the player's (Preferences → Graphics, On by default,
	# _init), Off without setup's files.
	ground_roads = "detailed" if load("res://shared/terrain/ground_roads.gd").available() else "original"
	if not load("res://shared/terrain/scenery.gd").available():
		scenery = "off"
	_apply_safe()


## The names in IAF_SAFE and after `--safe` (SAFE; "all" = every one), unknown ones warned about.
static func parse_safe() -> PackedStringArray:
	var text := OS.get_environment("IAF_SAFE")
	var args := OS.get_cmdline_user_args()
	var at := args.find("--safe") + 1
	if at > 0 and at < args.size():
		text += "," + args[at]
	var out := PackedStringArray()
	for n in text.split(",", false):
		n = n.strip_edges()
		if n == "all":
			out.append_array(PackedStringArray(SAFE.keys()))
		elif SAFE.has(n):
			out.append(n)
		elif n != "":
			push_warning("IAF_SAFE: no feature %s (%s)" % [n, ", ".join(SAFE.keys())])
	return out


## Forces the settings of the features in `safe` (SAFE), keeping the player's values for the settings file, and turns
## the close up's colour patches off; each name logged the first time it applies.
func _apply_safe() -> void:
	for n in safe:
		var forced: Dictionary = SAFE.get(n, {})
		var was := []
		for key in forced:
			if not _safe_kept.has(key) or get(key) != forced[key]:
				_safe_kept[key] = get(key)  # the player's value (read again from the settings file: read_config)
			was.append("%s %s -> %s" % [key, _safe_kept[key], forced[key]])
			set(key, forced[key])
		if n == "patches":
			RenderingServer.global_shader_parameter_set("terrain_patches", 0.0)
		if not _safe_logged.has(n):
			_safe_logged[n] = true
			print("safe: %s off%s" % [n, " (%s)" % ", ".join(was) if not was.is_empty() else ""])


func safe_off(what: String) -> bool:
	return what in safe


## The shader check after a flight's first frames (front-end.md §11.1): every ShaderMaterial drawn in the scene (the
## sub-viewports' too) logged with its shader and whether it compiled (its uniform list: empty when the compile failed
## while the code declares uniforms), and the shader errors the log caught (timed_log.gd shader_errors). Any failure is
## a crash naming the shader files.
func flight_drawn(view: Node) -> void:
	var shaders := {}  # Shader -> the first node seen drawing it
	for n in view.get_tree().root.find_children("*", "", true, false):
		for m in _materials(n):
			while m != null:
				if m is ShaderMaterial and m.shader != null and not shaders.has(m.shader):
					shaders[m.shader] = n
				m = m.next_pass
	var failed := PackedStringArray()
	var uniform := RegEx.create_from_string("(?m)^\\s*uniform\\s")
	for sh: Shader in shaders:
		var where: String = sh.resource_path if sh.resource_path != "" else "inline in %s" % shaders[sh].get_path()
		var count := sh.get_shader_uniform_list().size()
		var ok := count > 0 or uniform.search(sh.code) == null
		print("shader: %s %s (%d uniforms)" % ["ok" if ok else "FAILED", where, count])
		if not ok:
			failed.append(where)
	var errors: PackedStringArray = timed_log.shader_errors if timed_log != null else PackedStringArray()
	print("shaders: %d in use, %d failed, %d shader errors logged" % [shaders.size(), failed.size(), errors.size()])
	if timed_log != null:
		timed_log.shader_errors.clear()  # the next flight's check counts its own
	if not failed.is_empty() or not errors.is_empty():
		crash("Shaders failed: %s" % "; ".join(failed + errors), "first frames")


## The materials node `n` draws with (the overrides, its mesh's surfaces, a multimesh's, the sky, a canvas item's).
func _materials(n: Node) -> Array:
	var out := []
	if n is GeometryInstance3D:
		out.append_array([n.material_override, n.material_overlay])
	var mesh: Mesh = null
	if n is MeshInstance3D:
		mesh = n.mesh
		for i in n.get_surface_override_material_count():
			out.append(n.get_surface_override_material(i))
	elif n is MultiMeshInstance3D and n.multimesh != null:
		mesh = n.multimesh.mesh
	if mesh != null:
		for i in mesh.get_surface_count():
			out.append(mesh.surface_get_material(i))
	if n is CanvasItem or n is FogVolume:
		out.append(n.material)
	if n is GPUParticles3D:
		out.append(n.process_material)
	if n is WorldEnvironment and n.environment != null and n.environment.sky != null:
		out.append(n.environment.sky.sky_material)
	return out


## The settings the sim has, for the logs: its profile, its Preferences rows (menu/front_end.gd PREFS) and the
## recorder; the rest of the shared settings mean nothing here.
func has_setting(key: String) -> bool:
	if _keys.is_empty():
		_keys = PROFILE.keys() + ["blackbox", "show_info", "ground_textures", "model_detail", "ground_roads"]
		for g in load(FRONT_END).PREFS:
			for row in g[1]:
				# The consent and the action buttons: not settings.
				if row[1] != "action" and not row[0].begins_with("telemetry_"):
					_keys.append(row[0])
	return key in _keys


## A flight's settings snapshot (modern-iaf/docs/telemetry-plan.md §2.3): every setting the sim has (has_setting's
## fixed list: its profile, its Preferences rows and the recorder; none holds free text) and the Graphics preset.
## IafTelemetry keeps each only as a yes / no, a number, a word or a list of words.
func telemetry_settings() -> Dictionary:
	has_setting("")  # _keys filled
	var out := settings_of(_keys)
	var choices = load("res://shared/util/pref_choices.gd")
	out["preset"] = choices.preset_of(choices.preset_values())
	# The monitors' choices as words (the collector keeps no dictionary): "mfds,outside", "" with none.
	var views := monitor_views.values()
	views.sort()
	out["monitor_views"] = ",".join(views)
	return out


static func _consent(group: String) -> String:
	return ["", "dont", "send"][IafTelemetry.consent(group) + 1]


## True when the first-run question is still to be asked (telemetry-plan.md §4.5): either answer missing, and not a
## test run (IafTelemetry.test_run: IAF_DEFAULT_SETTINGS=1, CI, headless, a script, --mission).
func telemetry_ask() -> bool:
	return (not IafTelemetry.test_run() or telemetry_force_ask) and not telemetry_answered()


## Both first-run questions answered.
func telemetry_answered() -> bool:
	return telemetry_usage != "" and telemetry_crash != ""


## The privacy page on the site (site/src/build.py PRIVACY_PAGES; telemetry-plan.md §7.1), in the game's language.
func privacy_url() -> String:
	return "https://moderniaf.fly/privacy/" + ("he.html" if language == "he" else "")


## A path that does not exist: the sim reads nothing of the original game's install.
func install_dir() -> String:
	return assets_dir().path_join("iaf-2026-reads-no-install")


## The gate on the original game's converted data: `rel` under assets/converted when it is the sim's own
## (OWN_CONVERTED), else a path that does not exist, refused (_refuse), so a shared reader that still reaches for the
## original's files fails loudly.
func converted(rel: String) -> String:
	rel = rel.trim_prefix("converted/")
	for own in OWN_CONVERTED:
		if rel.begins_with(own) or rel == own.trim_suffix("/"):
			return super(rel)
	_refuse("converted/" + rel)
	return install_dir().path_join("converted").path_join(rel)


## The crash page (menu/crash_page.gd, modern-iaf/docs/front-end.md §11) over everything, the game paused under it;
## once.
var crashed := false


func crash(what: String, step := "", source := "") -> void:
	if crashed:
		return
	crashed = true
	print("crash: %s%s" % [what, " (loading step %s)" % step if step != "" else ""])
	# Its fixed reason, or where in the game's or the engine's source the error came from (telemetry-plan.md §2.7).
	IafTelemetry.crash("crash_page", what, step, source)
	var page: Control = load("res://menu/crash_page.gd").new()
	page.what = what
	page.step = step
	page.log_path = timed_log.path if timed_log != null and timed_log.path != "" else "(--log-file)"
	page.log_lines = timed_log.tail() if timed_log != null else ([] as Array[String])
	var layer := CanvasLayer.new()
	layer.name = "Crash"
	layer.layer = 128
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(page)
	get_tree().root.add_child.call_deferred(layer)
	get_tree().paused = true


## Only the sim's own data exists for it: false for the rest, without a refusal (a probe, not a read).
func has_converted(rel: String) -> bool:
	rel = rel.trim_prefix("converted/")
	for own in OWN_CONVERTED:
		if rel.begins_with(own) or rel == own.trim_suffix("/"):
			return super(rel)
	return false


## The gate on the original game's install: every read refused (_refuse), the answer a path that does not exist
## (the readers then take their no-file case).
func install(rel: String) -> String:
	_refuse("install/" + rel)
	return install_dir().path_join(rel)


## A refused read: counted in `rejected` (as converted/<rel> or install/<rel>), an error naming the caller the first
## time a path is asked.
func _refuse(what: String) -> void:
	if not what in rejected:
		var stack := get_stack()
		var caller: Dictionary = stack[2] if stack.size() > 2 else {}
		push_error(
			(
				"Modern IAF reads none of the original game's data: %s asked by %s:%s %s()"
				% [what, caller.get("source", "?"), caller.get("line", "?"), caller.get("function", "?")]
			)
		)
	rejected.append(what)


## The sim draws its effects with its own sprites (effect_art: `iaf-sim own`'s, modern-iaf/docs/weapons.md §2).
func original_art() -> bool:
	return false


## The sim's bdb holds each jet's real gun rounds (its unit record's loadout, modern-iaf/docs/weapons.md §1).
func real_bdb() -> bool:
	return true


## Every flight starts with the master arm safe (modern-iaf/docs/weapons.md §3).
func starts_safe() -> bool:
	return true


## The radar's modern rules and the real F-16 FCR (docs/radar.md §9).
func modern_radar() -> bool:
	return true


## The F-16's modern MFDs (docs/mfd.md §9.6).
func modern_mfds() -> bool:
	return true


## The player's flight under Modern IAF's AI (modern-iaf/docs/ai-plan.md §6).
func new_ai() -> bool:
	return true


## A steerpoint is passed only near it, also from the north (docs/autopilot.md §2.2).
func closed_nav_box() -> bool:
	return true


## Modern IAF's countermeasures: the seekers' decoy chance and the jammers' burn-through.
func modern_ew() -> bool:
	return true


## Modern IAF's proximity fuzes on the physical missiles.
func modern_fuzes() -> bool:
	return true


## The sim's aircraft descriptors (`iaf-sim own`: the F-16's from our model) and its compiled missions.
func planes_folder() -> String:
	return "own/planes"


func missions_folder() -> String:
	return "modern-iaf/missions"


## The original's message table (msgs.trx) is not the sim's: no in-flight message texts until its own table.
func msgs() -> PackedStringArray:
	return PackedStringArray()


## The sim's object database stands in for the original's default6_1.bdb.
func default_bdb() -> String:
	return "sim.bdb"


## The sim's own loading screen (the front end's look, the mission's title and base in the sim's language).
func loading_screen_scene() -> String:
	return _sim_res("flight/loading_screen.gd")


## The sim's own copy of the original's resource layout (resource/md, resource/soundfiles, resource/weaponsmotion,
## iaf.ibx, terraintype.dat), compiled by `iaf-sim`.
func own_dir() -> String:
	return converted("own")


## Modern IAF's theatre: UTM 36N at 1:1 from open data (`iaf-sim terrain`, modern-iaf/docs/terrain.md).
func theatre_dir() -> String:
	return "converted/terrain/israel"


## The scenery and the road layer of the theatre, in its frame, under assets/converted (`iaf-sim scenery`,
## modern-iaf/docs/scenery.md).
func scenery_dir() -> String:
	return "terrain/israel/scenery"


func roads_dir() -> String:
	return "terrain/israel/roads"


## The Epic Fury map beside the theatre when setup built it (`iaf-sim terrain-iran`, modern-iaf/docs/terrain.md §18).
func extra_theatres() -> Array:
	return ["converted/terrain/iran"] if has_converted("terrain/iran/meta.json") else []


## Its road layers (its meta.json "roads", beside it).
func extra_road_dirs() -> Array:
	var out := []
	for t in extra_theatres():
		for r in load_json(converted(t).path_join("meta.json")).get("roads", []):
			out.append(String(t).path_join(r))
	return out


## Its 2 m photo is the Survey levelled per sheet, as the original game's Survey 2 m modern layer (iaf-sim terrain).
func own_survey_photo() -> bool:
	return true


## The Epic Fury map's buildings (its `scenery`, `iaf-sim terrain-iran`, modern-iaf/docs/scenery.md §10).
func extra_scenery_dirs() -> Array:
	return (
		extra_theatres()
		. map(func(t): return String(t).path_join("scenery"))
		. filter(func(d): return has_converted(d.path_join("theatre.json")))
	)


## The theatre's ground is its own photo everywhere: the scenery stands on all of it.
func scenery_everywhere() -> bool:
	return true


## The towns in the air photo's colours, the roads to the buildings' range (modern-iaf/docs/scenery.md §7).
func scenery_ortho() -> bool:
	return true


## The cockpit in its own world about the origin: steady at any distance from the flight's start (the Mac play test's
## finding 25: 3.1 mm jumps 30 km out, 4.4 mm at 60 km; cockpit_origin.gd).
func cockpit_at_origin() -> bool:
	return not safe_off("cockpit_origin")


## The ILS lines glide: the original's whole-pixel steps (1/12°) jump on the 3D cockpit's wide HUD glass (the Mac
## play test's finding 24).
func hud_subpixel() -> bool:
	return true


## The HUD draws in the P43 green over the scene, dimmed at night, its brightness the player's (Approvals A10,
## modern-iaf/docs/cockpit.md §5.1).
func hud_daylight() -> bool:
	return not safe_off("hudglow")


## The 3D cockpit's knobs and switches work with the mouse (the user, 2026-11-09: "the HUD colour should be adjustable
## like in the plane, not in Preferences!"; modern-iaf/docs/cockpit.md §5.1).
func cockpit_controls() -> bool:
	return true


## The mouse looks about the cockpit: a right drag, a double right-click to centre, the wheel's zoom down to a narrow
## view for reading the displays (the Mac play test's finding 9).
func cockpit_mouse_look() -> bool:
	return true


## The head turns 155° each side at most: a strapped pilot's neck, eyes and torso twist (the user, 2026-12-03: "why I
## can do 360 with my head via the mouse?"; docs/views.md §4.4). The mouse, the keys, the hat, the snap views and the
## padlock stop there.
func head_yaw_max() -> float:
	return deg_to_rad(155.0)


## The cockpit zooms out to 100° across the screen (the user, 2026-12-03, after comparing 85°, 100° and 120°: "lets
## stay with 85 by default allowed to 100"; docs/views.md §4.4).
func cockpit_widest_deg() -> float:
	return 100.0


## The pilot's legs and hands in the 3D cockpit: off in every jet (the user, 2026-12-24: "turn the pilot body off in all
## jets"; modern-iaf/docs/cockpit.md §5.3). True loads and draws them again.
var pilot_body := false


func cockpit_pilot_body() -> bool:
	return pilot_body


## Looking down, the head bends forward on the neck (terrain_view.gd LOOK_DOWN_LEAN), with the body drawn or not.
func cockpit_neck_bend() -> bool:
	return true


## The burner rises over 1.5 s with a thump and dies away (the Mac play test's finding 27,
## modern-iaf/docs/sound.md §1.2).
func ab_sound_real() -> bool:
	return true


## The engine at its own pitch at idle and louder to military, the JFS whine and the wind (Approvals item A12,
## modern-iaf/docs/sound.md §1.3–§1.6).
func core_sound_real() -> bool:
	return true


## The outside sounds through the canopy and the helmet from the cockpit, unmuffled from outside (Approvals item A13,
## modern-iaf/docs/sound.md §1.9).
func cockpit_sound_model() -> bool:
	return true


## The grid's turn from true north at `at` (°; UTM 36N's meridian convergence, IafUfc.north: about 1° over Israel,
## 11° over Tehran): the instruments read true headings and bearings.
func north(at: Vector2) -> float:
	return IafUfc.north(at.x, at.y)


## The scene frame's origin follows the jet (terrain_view.gd `_move_origin`): the kept positions stay near Godot's
## origin all the way to Iran.
func origin_moves() -> bool:
	return true


## The sun at its real place over the camera and the sim's own sky colours by its height
## (modern-iaf/docs/terrain.md §17).
func real_sun() -> bool:
	return true


## The daylight look after photographs (shared/util/real_look.gd).
func real_look() -> bool:
	return not safe_off("look")


## The F12 info line: the mission and the FPS only (the Mac play test, 2026-11-11; modern-iaf/docs/front-end.md §8).
func info_line_full() -> bool:
	return false


## No band line for anything but the radio (the user, 2026-11-19 and 2026-11-25; modern-iaf/docs/front-end.md §8).
func cockpit_notes() -> bool:
	return false


## Each radio call opens with the press-to-talk click and closes with the squelch tail (modern-iaf/docs/sound.md §5.2).
func radio_key_clicks() -> bool:
	return true


func keys_file() -> String:
	var laptop := own_dir().path_join("keys_laptop.json")
	return laptop if laptop_keys and FileAccess.file_exists(laptop) else own_dir().path_join("keys.json")


## The player's device store (iaf_tools::devices, front-end.md §9): user://devices.json; in isolated runs (tests) a
## temporary file of this process, so no run reads another's, or `devices_path` when set.
func devices_file() -> String:
	if devices_path != "":
		return devices_path
	if isolated():
		return OS.get_temp_dir().path_join("iaf2026-devices-%d.json" % OS.get_process_id())
	return ProjectSettings.globalize_path("user://devices.json")


## The connected joystick's device map (DEVICE_MAPS), "" = none.
func devices_map() -> String:
	var js := _joystick()
	if js == null or not ClassDB.class_exists("IafDevices") or js.device() < 0:
		return ""
	return IafDevices.find_map(joy_maps_dir(), js.joy_name(js.device()))


## The sim's own maps (JSON, DEVICE_MAPS): the shared reader finds no .joy there, so it reads no install.
func joy_maps_dir() -> String:
	return _sim_file(DEVICE_MAPS)


func joystick_connected(_name: String) -> void:
	_map_buttons(devices_map())
	apply_devices()


## The device map's button column as the joystick's default buttons (KeyTable.default_joystick), as reborn's .joy
## files set them: a record the map leaves out has none.
func _map_buttons(map: String) -> void:
	var js := _joystick()
	if js == null or map == "":
		return
	js.default_buttons = IafDevices.int_column(map, "buttons", false)


## The keys and buttons a devices.json from before 2026-11-14 held (keys {record: key}, buttons {record: button}, each
## column apart): into key_bindings, the store both games use (key_table.gd), then out of the file.
func _take_old_bindings() -> void:
	var old := load_json(devices_file())
	if not old.has("keys") and not old.has("buttons") or not ClassDB.class_exists("IafDevices"):
		return
	for c in 2:
		var col: Dictionary = IafDevices.int_column(devices_file(), ["keys", "buttons"][c], true)
		for k in col:
			var e: Array = key_bindings.get(k, [null, null])
			e[c] = col[k]
			key_bindings[k] = e
	if not isolated():
		write_config().save(PATH)
	IafDevices.drop_bindings(devices_file())


## The store's axes to the joystick: joy_axes, the invert and dead zone of each (Joystick.tune), the device of each
## (Joystick.role_names: a throttle or pedals as a second device), the trim rocker on
## while the trim role has an axis. The hat is the 1998 game's: its eight directions are the snap views (Joystick.poll).
func apply_devices() -> void:
	var js := _joystick()
	if js == null or not ClassDB.class_exists("IafDevices"):
		return
	var a = JSON.parse_string(IafDevices.axes(devices_file(), devices_map(), stick_response == "soft"))
	if not a is Dictionary:
		return
	joy_axes = []
	js.tune = []
	js.role_names = []
	js.button_devices = JSON.parse_string(IafDevices.button_devices(devices_file()))
	for r in JOY_ROLES:
		joy_axes.append(int(a[r].axis))
		js.tune.append([bool(a[r].invert), float(a[r].dead)])
		js.role_names.append(str(a[r].device))
	rocker_trim = joy_axes[4] >= 0


## The slot of device `key`'s buttons (Joystick.button_of), the device added to the store when new.
func button_slot(key: String) -> int:
	var s: int = IafDevices.button_slot(devices_file(), key)
	apply_devices()
	return s


func save() -> void:
	apply_devices()  # the dead zones follow Stick response
	super()


func _joystick() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Joystick") if tree != null else null


## The flight-model name by type code on the sim's own bd.ibx (IafFlight.fm_type, iaf_flight::fm_name_in: 100 F-16,
## 110 F-15, 1000 F-35I; the F-16 / F-15 switches then pick the Sufa / Ra'am), never the original's converted
## descriptor. A code the own bd.ibx has no section for flies as the F-16 (modern-iaf/docs/flight-model.md §1).
func fm_section(type: int) -> String:
	var t := ""
	if ClassDB.class_exists("IafFlight"):
		t = ClassDB.class_call_static("IafFlight", "fm_type", own_dir(), type, real_data())
	if t == "":
		push_warning("type %d has no section in the sim's bd.ibx (%s): it flies as the F-16" % [type, own_dir()])
		t = "F-16"
	return t


## The sim's bases stand at their real places already (its frame is 1:1, modern-iaf/docs/terrain.md): World scale
## Real's base move is the original game's and never runs here (the extension's moves cleared).
func sync_bases() -> bool:
	if ClassDB.class_exists("IafBases") and IafBases.active():
		IafBases.setup(false, assets_dir(), own_dir())
	return false


## The F-16 and F-15 switches from the player's jet: the aircraft definition of its Objects row ("airframe",
## modern-iaf/docs/data-formats.md §3). f16i flies as the Sufa, any other as the Barak (f16); f15c as the Baz, any
## other as the Ra'am (f15i), and every F-15 of the flight with it.
func set_jet(airframe_id: String) -> void:
	f16_variant = "sufa" if airframe_id == "f16i" else "barak"
	f15_variant = "f15c" if airframe_id == "f15c" else "raam"


## The shared definition with the sim's own file (data/planes/<id>.json) merged over it, key by key, and the
## jet's cockpit dir (_planes).
func airframe_def(id: String) -> Dictionary:
	if not _sim_airframes.has(id):
		var own := load_json(_sim_file(PLANES).path_join(id + ".json"))
		if own.is_empty() and not _planes().has(id):
			_sim_airframes[id] = super(id)
			return _sim_airframes[id]
		var d: Dictionary = super(id).duplicate(true)
		d.merge(own, true)
		if _planes().has(id):
			d.cockpit = own_cockpits.path_join(_planes()[id].unit)
		d.make_read_only()
		_sim_airframes[id] = d
	return _sim_airframes[id]


## The sim's flyable planes by aircraft definition id, read once from their definitions: {id: {unit, family}}. A plane
## is a unit (data/db/units/<unit>.json, its "airframe" the id) with a cockpit folder (data/planes/<unit>/cockpit/),
## which `iaf-sim own` compiles into own_cockpits/<unit>, the jet's cockpit dir (modern-iaf/docs/cockpit.md §4). Its
## family is its aircraft definition's base (shared/extra/planes/<id>/airframe.json "base"), else the id: the name the
## shared cockpit tables key it on (cockpit_folder; the Sufa's and the Barak's "f16").
func _planes() -> Dictionary:
	if _sim_planes.is_empty():
		var units := _sim_file("data/db/units")
		for f in DirAccess.get_files_at(units):
			var u := load_json(units.path_join(f))
			var id := String(u.get("airframe", ""))
			if id != "" and DirAccess.dir_exists_absolute(_sim_file(PLANES).path_join(u.id).path_join("cockpit")):
				_sim_planes[id] = {"unit": String(u.id), "family": String(IafAirframe.family(id))}
	return _sim_planes


## The sim's part of the flight scene: the radio menu and the training run (flight/sim_flight.gd).
func flight_addon(host: Node) -> Node:
	return loaded(flight_addon_script()).create(host)


func flight_addon_script() -> String:
	return _sim_res("flight/sim_flight.gd")


## The enemy's skill the active pilot picked on the Pilot screen (docs/ai.md §17): 0 low, 1 medium, 2 high.
func enemy_skill() -> int:
	var p = JSON.parse_string(IafPilotLog.pilot(records_db(), pilot()))
	return int(p.get("skill", 1)) if p is Dictionary else 1


## The player's own radio voice the active pilot picked on the Pilot screen (docs/sound.md §3.2): 0 a man's, 1 a
## woman's.
func radio_voice() -> int:
	var p = JSON.parse_string(IafPilotLog.pilot(records_db(), pilot()))
	return int(p.get("voice", 0)) if p is Dictionary else 0


## The recorder with the RPM and avionics columns (docs/blackbox.schema.json version 2).
func blackbox_version() -> int:
	return 2


## The engine starts by the Start engine command only (modern-iaf/docs/training.md §7).
func throttle_starts_engine() -> bool:
	return false


## An ejection ends the sortie (training.md §3.0): the sounds and the radio stop, the view stays outside.
func eject_ends_sortie() -> bool:
	return true


## A real flight's net: a break said on time, the net gone with the jet (shared/settings.gd real_radio_net).
func real_radio_net() -> bool:
	return true


func ag_freeze_ends() -> bool:
	return true


## Every base of the own iaf.ibx has a talking tower (modern-iaf/docs/airbases.md §9), in the file's order.
func tower_bases(sections: Dictionary) -> Array:
	return sections.keys().filter(func(k): return k != "")


## A sim cockpit dir keys the shared cockpit tables by its plane's family (_planes): the Sufa's and the Barak's as the
## F-16's ("f16": its HUD, the real MFD formats, the 3D cockpit).
func cockpit_folder(dir: String) -> String:
	if dir.get_base_dir() == own_cockpits:
		for p in _planes().values():
			if p.unit == dir.get_file():
				return p.family
	return super(dir)


## Every HUD and display raster font is HUD_FONT (hud.gd load_original_font takes it as an outline font).
func hud_font_path(_name: String) -> String:
	return _sim_file(HUD_FONT)


## HUD_FONT on the HUD and the displays, UI_FONT ("ui") on the sim's screens (weight 400): the displays' strokes
## emboldened (as the original's bold system fonts), the HUD's thin.
func display_font(style: String) -> Font:
	if not _fonts.has(style):
		var f := FontFile.new()
		f.load_dynamic_font(_sim_file(UI_FONT if style == "ui" else HUD_FONT))
		var v := FontVariation.new()
		v.base_font = f
		if style == "ui":
			v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 400}
		elif style != "hud":
			v.variation_embolden = 0.4
		if style != "ui":
			v.fallbacks = _symbol_fonts(v.variation_embolden)
		v.set_cache_capacity(FONT_STRINGS, 16)
		_fonts[style] = v
	return _fonts[style]


## The system's fonts for the displays' symbols, which HUD_FONT has not, with its `embolden`: the fonts Godot picks
## itself, but looked up once. Without them it asks the system each time it shapes a string with a symbol (5 to 25 ms on
## Linux: modern-iaf/docs/cockpit.md §5). The letters' fonts first: a symbol font may have the letters too.
func _symbol_fonts(embolden: float) -> Array[Font]:
	if _symbol_files.is_empty():
		for c in "°α▲▼↻":
			if _symbol_files.any(func(f): return f.has_char(c.unicode_at(0))):
				continue
			for path in OS.get_system_font_path_for_text(HUD_FONT.get_file().get_basename(), c):
				var f := FontFile.new()
				if f.load_dynamic_font(path) == OK and f.has_char(c.unicode_at(0)):
					_symbol_files.append(f)
					break
	var out: Array[Font] = []
	for f in _symbol_files:
		var v := FontVariation.new()
		v.base_font = f
		v.variation_embolden = embolden
		out.append(v)
	return out


## The absolute path of the sim's file `rel` (under modern-iaf/): its folder is res:// in its own project and
## res://../modern-iaf when a test of the original's project loads this script (which globalize_path and DirAccess do
## not resolve: joined to the project's folder by hand).
func _sim_file(rel: String) -> String:
	if bundled():
		return disk_path(_sim_res(rel))
	return ProjectSettings.globalize_path("res://").path_join(_sim_res(rel).trim_prefix("res://")).simplify_path()


## The res:// path of the sim's file `rel`, from either project (as _sim_file).
func _sim_res(rel: String) -> String:
	var s: Script = get_script()
	while s.resource_path == "":  # a test's subclass made at run time
		s = s.get_base_script()
	return s.resource_path.get_base_dir().path_join(rel)


## The sim's cockpit dirs hold its own display data (the original game's Extras copy is in the 1998 frame).
func cockpit_extra(_folder: String, _name: String) -> String:
	return ""


## The sim's strings are its own: Hebrew needs no pack.
func hebrew_available() -> bool:
	return true


## The original's splash and icon are not the sim's: its icon is project.godot's (modern-iaf/branding/), and it shows no
## splash image (the user, 2026-11-10: "remove the Godot flash").
func _update_splash() -> void:
	pass


func _set_icon() -> void:
	pass
