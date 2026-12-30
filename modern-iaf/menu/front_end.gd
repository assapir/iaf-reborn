# Modern IAF's front end (modern-iaf/docs/front-end.md): the Hangar, Pick a mission, Preferences, the
# Debrief, the Pilot log and Attributions, one screen per step in the frame of the round-3 design (where you are and
# the pilot at the top, key hints and the screen's buttons at the bottom). Hebrew mirrors every screen: the root's
# layout direction is right to left, so containers, anchors, sliders, toggles and radio lists flip; the jet photos
# never flip. The main scene (main.tscn) and, over a frozen flight, the pause menu and the Preferences
# (Settings.front_end_overlay: terrain_view.gd sets `flight` and `screen`).
extends Control

const Look := preload("res://menu/look.gd")
const Fly := preload("res://flight/fly.gd")
const MonitorWindow := preload("res://flight/monitor_window.gd")
const CrashPage := preload("res://menu/crash_page.gd")
const Wizard := preload("res://setup/wizard.gd")
const Updater := preload("res://shared/util/updater.gd")
const SoundBuses := preload("res://shared/audio/sound_buses.gd")
const SoundTable := preload("res://shared/audio/sound_table.gd")
const KeysScreen := preload("res://menu/keys_screen.gd")
const TelemetryScreen := preload("res://menu/telemetry_screen.gd")
const JoystickScreen := preload("res://menu/joystick_screen.gd")
const PrefChoices := preload("res://shared/util/pref_choices.gd")
const FileExport := preload("res://shared/util/file_export.gd")
const TerrainPreload := preload("res://shared/terrain/terrain_preload.gd")
const Img := preload("res://shared/util/img.gd")
const KeyTable := preload("res://shared/controls/key_table.gd")
const BriefingPage := preload("res://menu/briefing_page.gd")
const DebriefPage := preload("res://menu/debrief_page.gd")
const CombatPage := preload("res://menu/combat_page.gd")
const LoadoutScreen := preload("res://menu/loadout_screen.gd")
const FreeCombatPage := preload("res://menu/free_combat_page.gd")
const MissionList := preload("res://shared/mission/mission_list.gd")
const Turntable := preload("res://shared/aircraft/turntable.gd")
const AircraftModel := preload("res://shared/aircraft/aircraft_model.gd")
const Music := preload("res://menu/music.gd")
const CampaignPage := preload("res://menu/campaign_page.gd")

## The settings file Export offers to write (Settings → footer, FileExport).
const SETTINGS_FILE := "modern-iaf-settings.cfg"
## The Settings' data (front-end.md §14.1): the frame costs measured on the Iris Xe laptop (cost.json,
## tools/settings_cost.sh) and the graphics settings' Off / On pictures (<setting>.webp, previews.json,
## tests/_settings_previews.gd).
const SETTINGS_DATA := "res://data/settings"
## A monitor's displays (MFDs or Map): the frame's added time (ms) on the Iris Xe laptop (cockpit.md §9).
const DISPLAYS_MS := 3.5
## A monitor's side view (the world and the cockpit drawn once more): the frame's added time (ms) on the Iris Xe laptop
## (modern-iaf/docs/cockpit.md §9), the chip's cost.
const OUTSIDE_MS := 30.5
## The main view spread over another monitor of the same size: the frame's added time (ms) on the Iris Xe laptop.
const SPAN_MS := 32.0
## The monitors' layout's drawing area (px of the canvas).
const LAYOUT_SIZE := Vector2(760, 230)
## The Settings' columns on the 1920 × 1080 canvas (the r3 mock): the side list, the gap after it, the rows' list.
const NAV_W := 280
const NAV_GAP := 52
const LIST_W := 820
## The Pilot screen's form column (the name and nickname fields, the skill, the picture), px.
const FORM_W := 520
## The logo's height in the top bar (canvas px; the bar is 97 tall).
const MARK_H := 64.0
## The logo's height on the start's splash (canvas px).
const SPLASH_H := 112.0
## The Devices rows a joystick works (keyboard = 0): Keyboard with none connected (_pref_row).
const JOY_ROWS := ["flight_controls", "rudder", "throttle"]
## The start-up steps' switches cropped from each jet's 3D cockpit: <unit>/<step>.webp (tests/_switch_crops.gd).
const SWITCHES := "res://data/switches"
## The canvas the screens lay out on: the window shows it scaled to its height (Look's sizes are its pixels).
const CANVAS := Vector2i(1920, 1080)
## The right-to-left mark (full_name).
const RLM := "\u200f"
## Each Sound slider's sample, a clip of its class from the sim's own sounds (SoundTable: [code, sub code] or a file)
## on that slider's bus: the engine, the master caution tone, a tower call.
const SAMPLES := {
	"engine_volume": [["SFX_START_ENGINE", "None"], SoundBuses.ENGINE],
	"sfx_volume": [["SFX_WARNING", "WRN_MASTER"], SoundBuses.SFX],
	"speech_volume": ["twr_takeoff.wav", SoundBuses.SPEECH],
}
## The planes the sim flies, each from its home base (strings <name>, base_<base>; the squadron: data/airbases).
const JETS := [
	{"unit": "f16i", "airframe": "f16i", "name": "sufa", "code": "F-16I", "base": "ramon", "icao": "llrm"},
	{"unit": "f16d", "airframe": "f16", "name": "barak", "code": "F-16D", "base": "ramat_david", "icao": "llrd"},
	{"unit": "f35i", "airframe": "f35i", "name": "adir", "code": "F-35I", "base": "nevatim", "icao": "llnv"},
	{"unit": "f15i", "airframe": "f15i", "name": "raam", "code": "F-15I", "base": "hatzerim", "icao": "llhb"},
	{"unit": "f15c", "airframe": "f15c", "name": "baz", "code": "F-15C", "base": "tel_nof", "icao": "llek"},
]
## The Settings: [group, [[setting, control, choices]]]. Controls: "segments" (segmented buttons, [[label key, value]];
## a label without a string is shown as written), "switch" (choices: [off value, on value], default [false, true]),
## "slider" (0..1), "detent" (the afterburner detent: Off or the lever's place), "page" (a button that opens that
## screen: keys_screen → keys). A row reborn shows too has no choices here: they come from shared/util/pref_choices.gd
## (pref_choices), each named by the string "<setting>_<value>", else "<value>". Realism and aids have no switch
## (plan.md "physics"; sim_settings.gd PROFILE). The first group is Graphics: its rows carry the cost chips and open
## with the Preset row (§14.1). Monitors is its own section (cockpit.md §9): the monitors' layout on top, the picked
## monitor's row under it, each with its chip (_fill_monitors). The last is General: the language and Updates on start
## (the user, 3 Dec 2026), then telemetry's rows (telemetry-plan.md §4.2; "action": a button that does it,
## _act_<setting>).
const PREFS := [
	[
		"graphics",
		[
			["antialiasing", "segments"],
			["upscaling", "segments"],
			["shadows", "switch", []],
			["shadow_reach", "switch"],
			["terrain_detail", "slider", []],
			["clouds", "segments"],
			["scenery", "segments"],
			["fullscreen", "switch"],
			["vsync", "switch", []],
		]
	],
	[
		"monitors",
		[
			[
				"monitor_views",
				"segments",
				[
					["off", "off"],
					["monitor_mfds", "mfds"],
					["monitor_map", "map"],
					["monitor_outside", "outside"],
					["monitor_span", "span"]
				]
			],
		]
	],
	[
		"sound",
		[
			["music_volume", "slider", []],
			["engine_volume", "slider", []],
			["sfx_volume", "slider", []],
			["speech_volume", "slider", []],
			["mute", "switch", []],
		]
	],
	[
		"devices",
		[
			["flight_controls", "segments", [["keyboard", 0], ["joystick", 1]]],
			["rudder", "segments", [["keyboard", 0], ["pedals", 1]]],
			["throttle", "segments", [["keyboard", 0], ["lever", 1]]],
			["throttle_detent", "detent", []],
			["stick_response", "segments", [["linear", "linear"], ["soft", "soft"]]],
			["keys_screen", "page", []],
			["joystick_screen", "page", []],
		]
	],
	[
		"general",
		[
			["language", "segments"],
			[
				"update_mode",
				"segments",
				[["update_mode_ask", "ask"], ["update_mode_always", "always"], ["update_mode_never", "never"]]
			],
			["telemetry_usage", "segments", [["telemetry_send", "send"], ["telemetry_dont", "dont"]]],
			["telemetry_crash", "segments", [["telemetry_send", "send"], ["telemetry_dont", "dont"]]],
			["telemetry_screen", "page", []],
			["telemetry_delete", "action", []],
			["telemetry_privacy", "action", []],
			["report_problem", "action", []],
		]
	],
]
## The Missions screen's sections (front-end.md §2, the user's menu flow of 15 Nov): [id, the missions' `category`]; a
## section without missions is greyed. Scramble (§2.1, id fly_now) is the jet's Scramble start (category fly_now) and
## opens its own screen (free_combat_page.gd). Training is the jet's course (training.md §18.5), no missions'
## category: the missions of category "training" are the tests' and --mission's, listed in no section.
const SECTIONS := [["training", ""], ["campaign", "campaign"], ["single", "single"], ["fly_now", "fly_now"]]
## The screen each breadcrumb opens (_header).
const CRUMB_PAGES := {
	"hangar": "hangar",
	"missions": "missions",
	"sec_training": "phases",
	"preferences": "prefs",
	"devices": "prefs",  # the Keys and Joystick screens' crumb: the Preferences on their section
	"general": "prefs",  # Show what is sent's crumb
	"pilot_log": "log",
	"pilot": "pilot",
	"pilots": "pilots",
	"credits": "credits",
	"manuals": "manuals"
}
## The screens that show the picked jet: the Hangar opens in their place before the first pick.
const NEEDS_JET := [
	"missions",
	"section",
	"mission",
	"arming",
	"free",
	"phases",
	"lessons",
	"campaign",
	"campaign_day",
	"campaign_results"
]
## Esc on each screen goes here (the Hangar's: the Quit prompt).
const BACK := {
	"missions": "hangar",
	"section": "missions",
	"campaign": "missions",
	"campaign_day": "campaign",
	"campaign_results": "campaign",
	"free": "missions",
	"phases": "missions",
	"lessons": "phases",
	"mission": "section",
	"arming": "mission",
	"prefs": "hangar",
	"debrief": "section",
	"log": "pilot",
	"credits": "hangar",
	"manuals": "hangar",
	"pilot": "hangar",
	"pilots": "pilot",
	"keys": "prefs",
	"joystick": "prefs",
	"telemetry": "prefs",
}

## Over a flight: terrain_view.gd sets these before adding the overlay ("flytsd": the pause menu, "pref"; "done": a
## training mission accomplished, flight/sim_flight.gd).
var flight: Node = null
var screen := ""
var page := ""
var strings := {}
var setup_strings := {}
## The Missions screen's section open (SECTIONS), its missions of the Hangar's jet (section_missions), the
## one picked, and the debrief record shown.
var section := "training"
var missions: Array = []
var mission_i := 0
## The Training phase picked on the phases screen (its index), the lesson list's.
var phase_i := 0
var record := {}
## The screen More stats (combat_page.gd) was opened from: "pilot" the logbook, "debrief" the sheet; its Back.
var combat_from := "pilot"
var record_sortie := 0
## The Settings section shown beside the list (_page_prefs), and the search typed over them ("" none).
var pref_group := ""
var pref_search := ""
## The Settings' parts filled by _fill_prefs: the rows' list, the right pane, each row by its setting, the cost chips,
## the Preset row's buttons; the setting the pane tells about; the other language's strings (the search's).
var _pref_list: VBoxContainer
var _about_box: VBoxContainer
## The monitor picked in the Monitors section's layout (_fill_monitors): its row is shown under the boxes; -1 the
## first.
var monitor_pick := -1
var _pref_rows := {}
var _chips := {}
var _preset_buttons := {}
var _about_key := ""
var _strings_other := {}
## The frame costs measured on the Iris Xe laptop (data/settings/cost.json), read once.
static var _cost := {}
## The Settings' preview pictures, loaded once (_preview).
var _textures := {}
var _focus: Control
## The Sound sliders' sample player and the sound table it reads (made at the first slider move).
var _sample: AudioStreamPlayer
var _sounds: RefCounted
## The sim's key table for the briefing's keys (KeyTable.load_table, loaded once).
var _keys: RefCounted = null
## The unit records' folder (a test's own records: tests/_loadout_shot.gd's lowered maximum).
var units_dir := "res://data/db/units"
static var _theme: Theme = null
## The records store's view, read once per page: the sorties (Pilot log) and the summary (the Hangar).
var _sorties = null
var _summary = null
## The pilot's profile (IafPilotLog.pilot: name, nickname, picture), read once per page; the pictures' textures.
var _profile = null
static var _pictures := {}
## The Pilot screen's draft, stored by Save: `name`, `nickname`, `picture` (a file just chosen, "" = the stored
## one) and `skill` (the enemy's: 0 low, 1 medium, 2 high).
var draft := {}
## The Pilot screen makes a new pilot (New pilot on the pilot list) instead of editing the active one.
var creating := false
## The Pilot log's filters: a jet's unit ("" = every jet), a mission's id (-1 = every mission).
var log_jet := ""
var log_mission := -1
static var _args_done := false


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection)
	if flight != null:
		process_mode = Node.PROCESS_MODE_ALWAYS
		_fit_overlay()
		get_viewport().size_changed.connect(_fit_overlay)
		show_page({"pref": "prefs", "done": "accomplished"}.get(screen, "pause"))
		return
	# The update on start (docs/release.md §7): a newer nightly, setup steps to run again; the update's own start.
	if Updater.start(get_tree()):
		return
	# The game's start event (telemetry-plan.md §2.2), once per run: the computer read in Rust.
	IafTelemetry.record_start(Settings.language, get_window().content_scale_factor)
	# A release bundle starts here: without the sim's data, or with --setup, its setup wizard (./start-modern-iaf and
	# ./modern-iaf-setup do this in the checkout).
	var built := DirAccess.dir_exists_absolute(Settings.converted("modern-iaf/missions"))
	if Settings.bundled() and not _args_done and (Settings.setup_asked() or not built):
		_args_done = true
		get_tree().change_scene_to_file.call_deferred("res://setup/wizard.tscn")
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	win.content_scale_size = CANVAS
	if not _args_done:
		_args_done = true
		await _loading_line()
		if start_args(OS.get_cmdline_user_args()):
			return
		Music.sting()  # on the start's splash; the theme follows it
	Music.theme()
	if CampaignPage.returned(self):
		return
	if Settings.flown_sortie > 0:
		var id := Settings.flown_sortie
		Settings.flown_sortie = 0
		if open_debrief(id):
			return
	show_page("hangar")
	# An install from before telemetry, or one whose setup was not run: the first-run question here (§4.7).
	if Settings.telemetry_ask():
		consent_modal()


## The start's splash (modern-iaf/docs/front-end.md, the intro): the logo and "Modern IAF — loading…" in English and
## in Hebrew. A frame of it is drawn before the first screen is built, and the window keeps showing it while that
## build and its first frame's shader compiles hold the main loop. Show_page clears it. None in a headless run.
func _loading_line() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _theme == null:
		_theme = Look.make()
	theme = _theme
	splash(self)
	await get_tree().process_frame  # the next frame draws the splash
	await get_tree().process_frame  # it has been drawn and presented
	await get_tree().process_frame  # one more: a margin for a renderer that presents a frame late
	# The briefing map's roads, towns and tile list, read once a run: beside a first start's shader compiles they held the
	# first mission page for over a second.
	var began := Time.get_ticks_msec()
	var at := PackedFloat64Array([0, 0, 1, 1])
	var origin := PackedFloat64Array([0, 0])
	IafBriefing.layers(_map_file({"start": {"unit": JETS[0].unit}}), briefing_theatre(), at, origin, 1.0)
	IafBriefing.tiles(briefing_theatre(), at, origin, 1.0)
	Settings.ran("map data", began)


## The splash on `parent` (full rect, the front end's theme), the same in every language: on the navy, the English
## horizontal lockup (Wizard.logo, SPLASH_H canvas px tall) with its line under it, then the Hebrew pair, centred.
## The boot splash image (project.godot application/boot_splash/image, branding/splash.png) is this picture, drawn by
## tests/_splash_shot.gd.
static func splash(parent: Control) -> void:
	var bg := ColorRect.new()
	bg.color = Look.BG
	parent.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.name = "Splash"
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 56)
	parent.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for lang in ["en", "he"]:
		var pair := VBoxContainer.new()
		pair.add_theme_constant_override("separation", 18)
		box.add_child(pair)
		var name_of := str(Settings.strings("res://setup/strings", lang).get("name", ""))
		var logo := Wizard.logo(lang, SPLASH_H, name_of)
		logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pair.add_child(logo)
		var line := Label.new()
		line.name = "LoadingLine_" + lang
		line.text = "%s — %s" % [name_of, Settings.strings("res://menu/strings", lang).get("loading_line", "")]
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pair.add_child(line)


## `-- --mission <id>`: flies that mission at once (true when it starts).
func start_args(args: PackedStringArray) -> bool:
	var at := args.find("--mission") + 1
	return at > 0 and at < args.size() and Fly.start(int(args[at]))


func _exit_tree() -> void:
	if flight == null:
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED


## The overlay lays out on the same 1080-high canvas, scaled to the window.
func _fit_overlay() -> void:
	Look.fit(self, get_viewport_rect().size)
	position = Vector2.ZERO


func s(key: String) -> String:
	return str(strings.get(key, key))


## Count `n` in string `key`'s form for it: `<key>_1` for one where the language has it ("1 flight", "כישלון אחד"),
## else `<key>_n`.
func counted(key: String, n: int) -> String:
	return s(key + "_1") if n == 1 and strings.has(key + "_1") else s(key + "_n") % n


func he() -> bool:
	return Settings.language == "he"


## The jet's squadron at its base ({unit, number, name: {en, he}, source}; {} where the base file names none).
## "846 · 201 Squadron The One · Ramon": the jet's tail number (its unit record's `tail`), its squadron and its base
## (the user, 2026-11-09: the wing is the base, so it is left out).
func subtitle(j: Dictionary, with_tail := true) -> String:
	if j.is_empty():
		return ""
	var parts := []
	var tail := str(Settings.load_json("res://data/db/units/%s.json" % j.unit).get("tail", "")) if with_tail else ""
	if tail != "":
		parts.append(tail)
	var sq := squadron(j)
	if not sq.is_empty():
		parts.append(s("squadron") % [int(sq.number), str(sq.name.get("he" if he() else "en", ""))])
	parts.append(s("base_" + j.base))
	return " · ".join(parts)


func squadron(j: Dictionary) -> Dictionary:
	for sq in Settings.load_json("res://data/airbases/%s.json" % j.icao).get("squadrons", []):
		if sq.get("unit") == j.unit:
			return sq
	return {}


## The picked jet's row of JETS ({} before the first pick).
func jet() -> Dictionary:
	for j in JETS:
		if j.unit == Settings.sim_jet:
			return j
	return {}


# --- the frame --------------------------------------------------------------------------------------------------------


## Builds screen `p` in the current language.
func show_page(p: String) -> void:
	if p in NEEDS_JET and jet().is_empty():
		p = "hangar"
	var page_was := page
	page = p
	strings = Settings.strings("res://menu/strings")
	setup_strings = Settings.strings("res://setup/strings")
	if _theme == null:
		_theme = Look.make()
	theme = _theme
	_sorties = null
	_summary = null
	_profile = null
	# No profile yet (the first start): the Pilot screen makes it before the Hangar, or the pilot list when the records
	# hold other pilots (the pictures' sample pilot, Settings.pilot_name, has one).
	if p == "hangar" and flight == null and first_start():
		var others = JSON.parse_string(IafPilotLog.pilots(Settings.records_db()))
		p = "pilots" if others is Array and not others.is_empty() else "pilot"
		page = p
	if p != page_was:
		IafTelemetry.screen(p)  # counted for the session's screens event (telemetry-plan.md §2.4)
	var dir := Control.LAYOUT_DIRECTION_RTL if he() else Control.LAYOUT_DIRECTION_LTR
	# Over a flight the overlay itself stays left to right: a right-to-left control under a CanvasLayer mirrors its own
	# position by its unscaled width (_fit_overlay), which pushed the pause menu off the screen. Its children carry
	# the direction instead (below).
	layout_direction = dir if flight == null else Control.LAYOUT_DIRECTION_LTR
	if flight == null:
		get_window().title = str(setup_strings.get("name", ""))
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_focus = null
	if flight != null:
		var dim := ColorRect.new()
		dim.color = Color(Look.BG, 0.94 if p.begins_with("prefs") or p in ["keys", "joystick"] else 0.7)
		add_child(dim)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		var bg := ColorRect.new()
		bg.color = Look.BG
		add_child(bg)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if p != "pilot":
		creating = false
	elif page_was != "pilot":
		var was := {} if creating else profile()
		draft = {
			"name": str(was.get("name", "")),
			"nickname": str(was.get("nickname", "")),
			"picture": "",
			"skill": int(was.get("skill", 1)),
			"voice": int(was.get("voice", 0)),
		}
	# The section's list again, except on a mission's own screens while the list is the picked jet's (the briefing and
	# Arming keep the mission opened: a test's sample mission, modern-iaf/tests/data, too).
	if p == "free":
		section = "fly_now"  # the Scramble screen lists the jet's Scramble start
	var kept := p in ["mission", "arming"] and not missions.is_empty()
	if kept and str(missions[0].get("start", {}).get("unit", "")) != Settings.sim_jet:
		kept = false
	if not jet().is_empty() and not kept:
		missions = section_missions(section)
		mission_i = clampi(mission_i, 0, maxi(missions.size() - 1, 0))
	var began := Time.get_ticks_msec()
	call("_page_" + p)
	Settings.ran("page " + p, began)
	if flight != null:
		for c in get_children():
			c.layout_direction = dir
	if _focus != null:
		_grab.call_deferred(_focus)


## The logo in the screen's language (Wizard.logo: the mark beside the screen's name, "Modern IAF" or "הזרוע הארוכה"),
## `h` canvas px tall, at the inline start of `parent`: the top bar's, the pause menu's.
func _mark(parent: Control, h: float) -> TextureRect:
	var t := Wizard.logo("he" if he() else "en", h, str(setup_strings.get("name", "")))
	t.name = "Mark"
	parent.add_child(t)
	return t


## The top bar: the logo and where you are (`crumbs`, the last one current), the pilot with the jet.
func _header(crumbs: Array) -> void:
	var shade := _shade(true)
	shade.offset_bottom = 120
	var bar := _margin(self, 67, 0)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 97
	var h := _hbox(bar, 10)
	_mark(h, MARK_H)
	_spacer_px(h, 0).custom_minimum_size.x = 16
	for i in crumbs.size():
		if i > 0:
			_label(h, "·", "Crumb").size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# A crumb: a strings key, a text (a jet's name: the Hangar) or [text, the screen it opens].
		var cr = crumbs[i]
		var t: String = str(cr[0]) if cr is Array else (s(cr) if strings.has(cr) else cr)
		# Every crumb but the current one opens its screen.
		var to: String = str(cr[1]) if cr is Array else CRUMB_PAGES.get(cr, "hangar")
		var c: Control
		if i == crumbs.size() - 1:
			c = _label(h, t, "CrumbOn")
			c.name = "CrumbOn"
		else:
			c = _button(h, t, "CrumbLink", _crumb.bind(to))
			c.name = "Crumb_" + (to if cr is Array or strings.has(cr) else "jet")
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_spacer(h)
	if page == "pilot" and not creating and first_start():
		return  # the first start: no pilot yet to show
	# The Hangar: the Settings (a gear and the word) before the pilot, who is one button (the nickname, the name
	# under it, the picture) that opens the Pilot screen.
	var block: Button = null
	var host: Control = h
	if page == "hangar":
		var gear := _button(h, s("preferences"), "Secondary", func(): show_page("prefs"))
		gear.name = "Settings"
		_gear(gear)
		gear.add_theme_font_size_override("font_size", 20)
		gear.custom_minimum_size = Vector2(0, 46)
		gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_spacer_px(h, 0).custom_minimum_size.x = 18
		block = _action("", "PilotLink", show_page.bind("pilot"))
		block.name = "PilotBlock"
		block.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(block)
		var m := _margin(block, 12, 6)
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		host = _hbox(m, 10)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", -4)
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	host.add_child(who)
	var who_name := _label(who, pilot_name(), "Strong")
	who_name.name = "PilotName"
	who_name.size_flags_horizontal = Control.SIZE_SHRINK_END
	var j := jet()
	if page == "hangar":
		# The Hangar: the name under the nickname (the nickname alone when it is the only one).
		var full := str(profile().get("name", ""))
		if Settings.pilot_name == "" and str(profile().get("nickname", "")) != "" and full != "":
			var l := _label(who, full, "Muted")
			l.name = "PilotFullName"
			l.size_flags_horizontal = Control.SIZE_SHRINK_END
	elif not j.is_empty():
		_label(who, "%s · %s" % [full_name(j), subtitle(j)], "Muted")
	# The picture in its 3:4 frame, else the initials in a disc.
	var pic := picture()
	if pic != null:
		_picture_frame(host, Vector2(42, 56), pic).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else:
		var av := PanelContainer.new()
		av.add_theme_stylebox_override("panel", Look.box(Look.ACCENT, Look.ACCENT, 0, 26, Vector2.ZERO))
		av.custom_minimum_size = Vector2(52, 52)
		av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		host.add_child(av)
		var ini := _label(av, initials(pilot_name()), "Avatar")
		ini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if block != null:
		for c in block.find_children("*", "Control", true, false):
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		block.custom_minimum_size = host.get_parent().get_combined_minimum_size()


## The bottom bar: the photo credit and the screen's buttons (none when it has neither); `at_end`: the credit at the
## bar's inline end (right in English, left in Hebrew), smaller; `start`: buttons at the bar's inline start. Returns
## the credit's label (null without one).
func _footer(credit := "", actions: Array = [], at_end := false, start: Array = []) -> Label:
	if credit == "" and actions.is_empty() and start.is_empty():
		return null
	var shade := _shade(false)
	shade.offset_top = -130
	var bar := _margin(self, 67, 0)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -97
	var h := _hbox(bar, 40)
	h.name = "Footer"
	for a in start:
		h.add_child(a)
		a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_spacer(h)
	var c: Label = null
	if credit != "":
		c = _label(h, credit, "Small")
		c.name = "Credit"
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if at_end:
			c.add_theme_font_size_override("font_size", 16)
		else:
			# A long credit (the plane screen's five photos) wraps instead of pushing the buttons off the screen.
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			c.size_flags_stretch_ratio = 8.0
			_spacer(h)
	for a in actions:
		h.add_child(a)
		a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c


## A fade from the bar's edge so the bars read over a photo.
func _shade(top: bool) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(Look.BG, 0.9 if top else 0.92))
	g.set_color(1, Color(Look.BG, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0 if top else 1)
	tex.fill_to = Vector2(0, 1 if top else 0)
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
	return r


## The screen's body between the bars, `inline` px from the sides.
func _body(inline := 96, top := 112, bottom := 112) -> MarginContainer:
	var m := _margin(self, inline, 0)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.offset_top = top
	m.offset_bottom = -bottom
	return m


# --- Hangar -----------------------------------------------------------------------------------------------------------


## The Hangar (front-end.md §1, the user's A25, 2026-11-13): the sim's first screen, in place of Home, Pick a plane and
## the jet's Training page. The jets at the inline start, the picked one turning in 3D in the middle with its full
## name faint behind it, its card at the inline end: the squadron and base, facts and Fly,
## which opens the Missions screen. The jet picked is the one flown or picked last, else the first (no jet unpicked).
func _page_hangar() -> void:
	if jet().is_empty():
		_pick_jet_quiet(JETS[0])
		missions = section_missions(section)
	var j := jet()
	# The floor: the roundel blue lit under the jet, fading into the page.
	var floor_g := Gradient.new()
	floor_g.offsets = PackedFloat32Array([0.0, 1.0])
	floor_g.colors = PackedColorArray([Look.RAISED, Look.BG])
	var floor_t := GradientTexture2D.new()
	floor_t.gradient = floor_g
	floor_t.fill = GradientTexture2D.FILL_RADIAL
	floor_t.fill_from = Vector2(0.5, 0.58)
	floor_t.fill_to = Vector2(0.5 + 0.47 / 0.7, 0.58)
	var stage := TextureRect.new()
	stage.texture = floor_t
	stage.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The jet's full name, large and faint, behind the jet.
	var ghost := _label(self, full_name(j).to_upper() if not he() else full_name(j), "Jet")
	ghost.name = "Ghost"
	ghost.add_theme_font_size_override("font_size", 150)
	ghost.add_theme_color_override("font_color", Color(1, 1, 1, 0.045))
	ghost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ghost.clip_text = true
	_place(ghost, 400, 450, 185, 0)
	_jet_view(j)
	_header(["hangar"])
	_rail(j)
	_jet_card(j)
	# The sources and licences, the model's among them (docs/credits.md: the credit lives on Attributions).
	var cr := _button(self, s("credits"), "CrumbLink", func(): show_page("credits"))
	cr.name = "credits"
	cr.add_theme_font_size_override("font_size", 17)
	_place(cr, 60, -1, -66, 0)
	# Quit (the user, 2026-11-17: "we don't have a quit button"); Esc asks the same.
	var q := _button(self, s("quit"), "CrumbLink", back)
	q.name = "quit"
	q.add_theme_font_size_override("font_size", 17)
	# The manuals (modern-iaf/docs/manuals.md), between the two.
	var mn := _button(self, s("manuals"), "CrumbLink", func(): show_page("manuals"))
	mn.name = "manuals"
	mn.add_theme_font_size_override("font_size", 17)
	var at := 60 + int(cr.get_combined_minimum_size().x) + 36
	_place(mn, at, -1, -66, 0)
	_place(q, at + int(mn.get_combined_minimum_size().x) + 36, -1, -66, 0)
	_hangar_focus()


## The Hangar's focus order (F1), by Tab and by the arrows: the top bar (Settings, the pilot), the jets, the jet's view
## (Tab only: with the focus its arrows orbit the jet), Fly, Attributions, Manuals, Quit. Down from the top bar goes to
## the picked jet, Down from the last jet to Attributions; Down from Fly stays (the foot is the list's, not the card's).
## Without missions Fly takes no focus.
func _hangar_focus() -> void:
	var gear: Control = find_child("Settings", true, false)
	var block: Control = find_child("PilotBlock", true, false)
	var jets: Array = find_child("Jets", true, false).get_children().filter(
		func(c): return c is Button and c.focus_mode != Control.FOCUS_NONE
	)
	var picked: Control = jets.filter(func(b): return b.button_pressed).front()
	var fly: Button = find_child("Fly", true, false)
	var cr: Control = find_child("credits", true, false)
	var card: Control = fly if fly.focus_mode != Control.FOCUS_NONE else null
	var view: Control = find_child("Turntable", true, false)
	var views := [view] if view != null and not view.is_queued_for_deletion() else []
	var quit_b: Control = find_child("quit", true, false)
	var mn: Control = find_child("manuals", true, false)
	_chain([gear, block] + jets + views + ([card] if card != null else []) + [cr, mn, quit_b])
	# The sides on the screen: the inline start is the right in Hebrew.
	var start := "right" if he() else "left"
	var end := "left" if he() else "right"
	_nb(gear, {"top": gear, end: block, "bottom": picked})
	_nb(block, {"top": block, start: gear, end: block, "bottom": picked})
	_nb(jets[0], {"top": gear})
	_nb(jets[-1], {"bottom": cr})
	for b in jets:
		_nb(b, {start: b, end: card if card != null else b})
	if card != null:
		_nb(card, {"top": gear, start: picked, end: card, "bottom": card})
	_nb(cr, {"top": jets[-1], start: cr, end: mn, "bottom": cr})
	_nb(mn, {"top": jets[-1], start: cr, end: quit_b, "bottom": mn})
	_nb(quit_b, {"top": jets[-1], start: mn, end: card if card != null else quit_b, "bottom": quit_b})


## Tab and Shift + Tab through `controls` in that order, round.
func _chain(controls: Array) -> void:
	for i in controls.size():
		controls[i].focus_next = controls[i].get_path_to(controls[(i + 1) % controls.size()])
		controls[i].focus_previous = controls[i].get_path_to(controls[i - 1])


## Sets `c`'s focus neighbours: {"top" / "bottom" / "left" / "right": the control there}.
func _nb(c: Control, to: Dictionary) -> void:
	for side in to:
		c.set("focus_neighbor_" + side, c.get_path_to(to[side]))


## Places `c` by its edges on the canvas: `start` px from the inline start (-1: none), `end` px from the inline end
## (-1: none), `top` px from the top (negative: from the bottom), `h` its height (0: its own).
func _place(c: Control, start: int, end: int, top: int, h: int) -> void:
	c.anchor_left = 0.0 if start >= 0 else 1.0
	c.anchor_right = 1.0 if end >= 0 else 0.0
	c.anchor_top = 0.0 if top >= 0 else 1.0
	c.anchor_bottom = c.anchor_top
	c.offset_left = start if start >= 0 else -end
	c.offset_right = -end if end >= 0 else start
	c.offset_top = top
	c.offset_bottom = top + (h if h > 0 else c.get_combined_minimum_size().y)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH if start >= 0 and end >= 0 else Control.GROW_DIRECTION_END


## The jets the sim flies. A click (or Enter) picks a jet; the arrows move between them, then on to the card.
func _rail(j: Dictionary) -> void:
	var rail := _vbox(self, 10)
	rail.name = "Jets"
	_place(rail, 68, -1, 130, 0)
	rail.custom_minimum_size.x = 330
	rail.offset_right = rail.offset_left + 330
	var h3 := _label(rail, s("aircraft").to_upper(), "H3")
	h3.add_theme_font_size_override("font_size", 19)
	_spacer_px(rail, 2)
	var group := ButtonGroup.new()
	for row in JETS:
		var b := Button.new()
		b.name = row.name
		b.theme_type_variation = "JetRow"
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = row.unit == j.unit
		b.custom_minimum_size.y = 90
		rail.add_child(b)
		var v := _vbox(_margin(b, 20, 12), 0)
		v.get_parent().set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_label(v, full_name(row), "JetName")
		_label(v, "%s · %s" % [s("squadron_n") % int(squadron(row).get("number", 0)), s("base_" + row.base)], "Small")
		for c in b.find_children("*", "Control", true, false):
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.pressed.connect(_hangar_pick.bind(row))


## A jet picked in the Hangar: stored (the F-16 switch too) and the screen shown again with it, the focus kept on it.
func _hangar_pick(j: Dictionary) -> void:
	if j.unit == Settings.sim_jet:
		return
	_pick_jet_quiet(j)
	show_page("hangar")
	_focus = find_child(j.name, true, false)
	_grab.call_deferred(_focus)


## The jet turning in the middle (shared/aircraft/turntable.gd) with its stores: the pilot's loadout for it, else its
## unit record's (the missions' own). Its still picture (jet_still) until the turntable draws it, and when the model
## does not load or its converted descriptor is missing (no model load tried then); on a first start with the line that
## says why it takes long.
func _jet_view(j: Dictionary) -> void:
	Settings.set_jet(j.airframe)  # the F-16 switch picks the Sufa's or the Barak's model
	var plane := str(
		Settings.load_json("res://shared/extra/planes/%s/airframe.json" % j.airframe).get("base", j.airframe)
	)
	plane = str(Settings.airframe_def(j.airframe).get("plane", plane))  # its own plane folder (the F-15I's)
	# The model only when its descriptor is there: a fresh install before setup has none of the converted planes.
	if not AircraftModel.load_descriptor(plane).is_empty():
		var tt: TextureRect = Turntable.new()
		tt.name = "Turntable"
		add_child(tt)
		_place(tt, 380, 470, 250, 800)
		if tt.show_jet(plane, jet_stores(j)):
			if tt.shown:
				return
			var still := _hangar_still(j)
			var why: Label = null
			if not Turntable.ShaderWarmup.ready():
				why = _label(self, s("loading_slow"), "Muted")
				why.name = "Slow"
				why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				_place(why, 380, 470, 900, 0)
			tt.appeared.connect(
				func():
					still.visible = tt.failed
					if why != null:
						why.queue_free()
					if tt.failed:
						tt.queue_free()
						_hangar_focus()
			)
			return
		tt.queue_free()
	_hangar_still(j)


func _hangar_still(j: Dictionary) -> TextureRect:
	var still := jet_still(j.unit, "_rtl" if he() else "")
	add_child(still)
	_place(still, 380, 470, 250, 800)
	return still


## Jet `unit`'s still picture `view`: "" as the turntable starts in the Hangar, "_rtl" in a right-to-left layout,
## "_below" on the Loadout screen with the unit record's stores, "_below_bare" there without stores. Each is the
## turntable's whole view (made by tests/_hangar_shot.gd STILLS=1), so in the turntable's place it lies on the 3D
## jet's first frame: the height fills, the middle stays in the middle.
static func jet_still(unit: String, view: String) -> TextureRect:
	var still := TextureRect.new()
	still.name = "Still"
	still.texture = Img.load_texture(Settings.disk_path("res://data/hangar/%s%s.webp" % [unit, view]), true)
	still.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	still.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return still


## The jet's stores for the turntable: {engine station (A..I 0..8, J 12, K 13): {path, count, lugged, bomb}} from
## loadout `lo` (JSON text, "" the unit record's: a caller with a mission passes its own load; null: the pilot's now,
## as the Loadout screen shows it; IafBriefing.arming; each slot's `pylon` maps the real station number to the
## engine's pylon, the F-35I's 5 to D, the F-16's 10 to J and 11 to K).
func jet_stores(j: Dictionary, lo = null) -> Dictionary:
	var m := {"start": {"unit": j.unit}}
	var out := {}
	var slots: Dictionary = arming(m, _arm_now(m) if lo == null else str(lo)).get("slots", {})
	for st in slots:
		var w := Settings.load_json("res://data/db/weapons/%s.json" % str(slots[st].id))
		if str(w.get("kind", "")) == "conformal_tank":
			out[Turntable.CFT] = {}
		if str(w.get("model", "")) == "":
			continue
		var k := str(w.get("kind", ""))
		if slots[st].get("pylon") == null:
			continue
		out[int(slots[st].pylon)] = {
			"path": str(w.model),
			"count": int(slots[st].count),
			# By its top from the station's lugs, as the flight hangs it (stores.gd LUGGED: bombs, tanks and pods).
			"lugged": k in ["bomb", "laser_bomb", "tank", "pod"],
			"bomb": k == "bomb",
			# On a rack: the record's rack entry (a count over one, with the rack_kg the flight's load carries).
			"racked": int(slots[st].get("max", 1)) > 1,
		}
	return out


## The picked jet's card: its name, squadron and base, its facts and Fly, which opens the Missions screen. The
## course's progress is in the Pilot screen's logbook only (Approvals A135).
func _jet_card(j: Dictionary) -> void:
	# The sim's missions built (the jet's Scramble start).
	var built := not section_missions("fly_now").is_empty()
	var card := PanelContainer.new()
	card.name = "JetCard"
	add_child(card)
	_place(card, -1, 68, 130, 0)
	card.offset_left = -68 - 420
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var v := _vbox(_margin(card, 32, 30), 18)
	var name := _label(v, full_name(j), "Name")
	name.name = "JetTitle"
	name.add_theme_font_size_override("font_size", 64 if (j.code + s(j.name)).length() <= 9 else 58)
	# This jet's own data, the same three for every jet (the user, A31): its squadron (a long name wraps), its base
	# and its tail number.
	var facts := _vbox(v, 14)
	facts.name = "Facts"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var all := jet_facts(j)
	for f in all:
		var cell := _vbox(facts if f == all[0] else row, 0)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(cell, f[0], "Small").add_theme_font_size_override("font_size", 16)
		var val := _text(cell, f[1], "Fact")
		val.add_theme_font_size_override("font_size", 28)
	facts.add_child(row)
	if not built:
		# No missions (the sim's data not built): what is missing and the setup command.
		var nbox := PanelContainer.new()
		nbox.name = "SetupNote"
		nbox.add_theme_stylebox_override("panel", Look.box(Color(0, 0, 0, 0), Look.LINE, 1, 6, Vector2(16, 14)))
		v.add_child(nbox)
		_setup_note(_vbox(nbox, 8))
	var go := _button(v, s("fly"), "Fly", func(): show_page("missions"))
	go.name = "Fly"
	go.custom_minimum_size.y = 76
	_focus = go
	if not built:
		# Disabled, drawn dim (its plain box) and out of the focus: the picked jet takes it.
		go.disabled = true
		go.focus_mode = Control.FOCUS_NONE
		go.add_theme_stylebox_override("disabled", go.get_theme_stylebox("normal"))
		go.modulate = Color(1, 1, 1, 0.45)
		_focus = find_child(j.name, true, false)


## The jet's own data: [label, value] for its squadron (its airbase file's), its base and its tail number (its unit
## record's, the number painted on its model).
func jet_facts(j: Dictionary) -> Array:
	var sq := squadron(j)
	var tail := str(Settings.load_json("res://data/db/units/%s.json" % j.unit).get("tail", ""))
	return [
		[
			s("squadron_l"),
			"%d %s" % [int(sq.get("number", 0)), str(sq.get("name", {}).get("he" if he() else "en", ""))]
		],
		[s("base_l"), s("base_" + j.base)],
		[s("tail_number"), tail],
	]


## What is missing without the sim's data and the command that builds it (./modern-iaf-setup; Windows: its .ps1) on a
## line of its own, left to right in both languages, at the inline start.
func _setup_note(parent: Control) -> VBoxContainer:
	var v := _vbox(parent, 6)
	v.name = "NoMissions"
	_text(v, s("no_missions"), "Row")
	var cmd := _label(v, ".\\modern-iaf-setup.ps1" if OS.get_name() == "Windows" else "./modern-iaf-setup", "Strong")
	cmd.name = "SetupCommand"
	cmd.text_direction = Control.TEXT_DIRECTION_LTR
	cmd.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT  # mirrored by the layout: the right in Hebrew
	return v


## "F-16I Sufa" / "F-16I סופה": the jet's code and name, everywhere the jet is named (the user, A25).
## In Hebrew a right-to-left mark leads: a Label takes its paragraph's direction from the first strong letter, and the
## Latin code would make the line left to right, the code read last ("סופה F-16I"; the user, A31).
func full_name(j: Dictionary) -> String:
	if j.is_empty():
		return ""
	return "%s%s %s" % [RLM if he() else "", j.code, s(j.name)]


# --- Missions --------------------------------------------------------------------------------------------------------


## The crumbs to a section's screens: Hangar · the jet (the Missions screen) · the section (its list).
func section_crumbs() -> Array:
	return [
		"hangar", [full_name(jet()), "missions"], [s("sec_" + section), "free" if section == "fly_now" else "section"]
	]


## The Missions screen (front-end.md §2, the user's menu flow of 15 Nov): a card per section (SECTIONS), its number and
## title, at its foot the pilot's progress; a section without missions greyed, "Coming later", out of the focus and
## without a click (no subtitle or contents list: the user, 2026-11-16). Training's progress is the jet's course
## (course_book). Enter or a click opens the section's list (Training: its phases); Back (Esc) the Hangar.
func _page_missions() -> void:
	var j := jet()
	_header(["hangar", full_name(j), "missions"])
	var v := _vbox(_body(96, 130, 130), 34)
	_title(v, s("missions"), s("flown_in") % full_name(j))
	var row := _hbox(v, 28)
	row.name = "Sections"
	# The cards' own height, the row in the middle of the room under the title.
	row.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	var cards := []
	var built := false  # the sim's missions built (the course is in the library)
	for sec in SECTIONS:
		var list := section_missions(sec[1]) if sec[1] != "" else []
		var progress := []
		# Campaign opens its own screen (campaign_page.gd), no progress at its foot.
		var live: bool = sec[0] == "campaign"
		if sec[0] == "training":
			# The course of the Hangar's jet (training.md §18.5): its phases' lessons passed of all.
			list = course_book().get("phases", [])
			progress = course_total(list)
		else:
			built = built or not list.is_empty()
			if not list.is_empty() and sec[0] != "fly_now" and not live:
				progress = [passed_count(list), list.size()]
		var b := _section_card(row, SECTIONS.find(sec) + 1, s("sec_" + sec[0]), progress)
		b.name = "Section_" + sec[0]
		b.custom_minimum_size.y = 320
		var cv: VBoxContainer = b.get_child(0).get_child(0)
		if list.is_empty() and not live:
			# Not built yet: greyed, "Coming later", no click and no focus.
			var soon := _hbox(cv, 0)
			_chip(soon, s("coming_later"), false).name = "ComingLater"
			b.disabled = true
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))
			b.modulate = Color(1, 1, 1, 0.6)
		else:
			b.pressed.connect(open_section.bind(sec[0]))
			cards.append(b)
			if sec[0] == section or _focus == null:
				_focus = b
	var back := back_button()
	_footer("", [], false, [back])
	if not built:
		# The sim's data not built: what is missing and the setup command.
		row.visible = false
		_setup_note(v).custom_minimum_size.x = 900
		_focus = back
		return
	_chain(cards + [back])
	for c in cards:
		_nb(c, {"bottom": back})
	_nb(back, {"top": _focus})


## The campaign screens (campaign_page.gd, campaign-plan.md §11): the Campaign screen, the day, the day's results.
func _page_campaign() -> void:
	CampaignPage.page(self)


func _page_campaign_day() -> void:
	CampaignPage.day_page(self)


func _page_campaign_results() -> void:
	CampaignPage.results_page(self)


## Opens section `id`'s list.
func open_section(id: String) -> void:
	section = id
	if id == "fly_now":
		FreeCombatPage.reset()  # 0800 today on each opening
	if id == "training":
		# The focus on the first phase not yet passed (all passed: the first; the user, A140).
		var phases: Array = course_book().get("phases", [])
		var open := phases.filter(func(ph): return int(ph.passed) < int(ph.lessons_n))
		phase_i = phases.find(open[0]) if not open.is_empty() else 0
	show_page({"fly_now": "free", "training": "phases", "campaign": "campaign"}.get(id, "section"))


## A card in the Missions screen's look (front-end.md §2) in `parent`: its number `n`, its title and, with
## `progress` [passed, of], the "passed" line and bar at its foot; `foot` replaces the "passed" line (a campaign's
## "Day 4 of 40", "Won"). The texts go in the card's MarginContainer > VBoxContainer; they take no pointer.
func _section_card(parent: Control, n: int, title: String, progress: Array, foot := "") -> Button:
	var b := Button.new()
	b.theme_type_variation = "Card"
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	var cv := _vbox(_margin(b, 32, 30), 14)
	cv.get_parent().set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label(cv, "%02d" % n, "Num").add_theme_font_size_override("font_size", 36)
	var h2 := _label(cv, title, "H2")
	h2.name = "CardTitle"
	h2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h2.custom_minimum_size.x = 200
	_spacer(cv, true)  # the progress (or Coming later) at the card's foot
	if foot != "" or not progress.is_empty():
		_label(cv, foot if foot != "" else s("passed_of") % progress, "Small").name = "Passed"
	if not progress.is_empty():
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size.y = 8
		bar.max_value = maxi(int(progress[1]), 1)
		bar.value = progress[0]
		cv.add_child(bar)
	for c in b.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


# --- Training: the course (training.md §18.5) -----------------------------------------------------------------------


## The course's lessons passed and lessons of all, over its phases (course_book's "phases").
func course_total(phases: Array) -> Array:
	var total := [0, 0]
	for ph in phases:
		total = [total[0] + int(ph.passed), total[1] + int(ph.lessons_n)]
	return total


## The course of jet `unit` (the Hangar's by default; IafTraining.course) with the pilot's logbook of it
## (IafPilotLog.course_logbook) folded in: per phase its `passed` and `lessons`, per lesson its `best` grade ("pass",
## "marginal", "unsat" or null), its `date` and `attempts`. {} for a jet without a course.
func course_book(unit := "") -> Dictionary:
	if unit == "":
		unit = Settings.sim_jet
	var course = JSON.parse_string(IafTraining.course(unit))
	var book = JSON.parse_string(IafPilotLog.course_logbook(Settings.records_db(), Settings.pilot(), unit))
	if not course is Dictionary:
		return {}
	var phases: Array = course.phases
	for i in phases.size():
		var ph: Dictionary = phases[i]
		var mine: Dictionary = book.phases[i] if book is Dictionary else {}
		ph.passed = int(mine.get("passed", 0))
		ph.lessons_n = ph.lessons.size()
		var res: Array = mine.get("results", [])
		for k in ph.lessons.size():
			var r: Dictionary = res[k] if k < res.size() else {}
			ph.lessons[k].best = r.get("best")
			ph.lessons[k].date = r.get("date")
			ph.lessons[k].attempts = int(r.get("attempts", 0))
	return course


## The course lesson mission `m` flies (its `lesson`) in the jet it is flown in: {phase, index (both from 0), lesson
## (course_book's)}; {} for a mission outside the course.
func lesson_of(m: Dictionary) -> Dictionary:
	if str(m.get("lesson", "")) == "":
		return {}
	var phases: Array = course_book(str(m.get("start", {}).get("unit", ""))).get("phases", [])
	for i in phases.size():
		for k in phases[i].lessons.size():
			if str(phases[i].lessons[k].get("mission", "")) == str(m.get("id", "")):
				return {"phase": i, "index": k, "lesson": phases[i].lessons[k]}
	return {}


## Lesson `k` of the phase open (phase_i): its briefing (its mission in the Hangar's jet, the mission page); nothing
## for a lesson whose phase has no missions yet.
func open_lesson(k: int) -> void:
	var ph: Dictionary = course_book().get("phases", [])[phase_i]
	var m := mission_by_name(str(ph.lessons[k].get("mission", "")))
	if m.is_empty():
		return
	missions = [m]
	mission_i = 0
	show_page("mission")


## A label of the course data ({"en", "he"}) in the screen's language.
func tr_label(d) -> String:
	return str(d.get("he" if he() else "en", "")) if d is Dictionary else ""


## Training (training.md §18.5, Approvals A130): the jet's eight phases as the Missions screen's cards, two rows of
## four, each with its number, title and the lessons passed of its own; the focus on the first phase not yet passed
## (open_section). A card opens the phase's lessons; Back (Esc) the Missions screen.
func _page_phases() -> void:
	var j := jet()
	_header(["hangar", full_name(j), "missions", "sec_training"])
	var v := _vbox(_body(96, 104, 100), 16)
	var book := course_book()
	var phases: Array = book.get("phases", [])
	_title(v, s("sec_training"), s("passed_of") % course_total(phases))
	var grid := GridContainer.new()
	grid.name = "Phases"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 20)
	grid.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	v.add_child(grid)
	var cards := []
	for i in phases.size():
		var ph: Dictionary = phases[i]
		var b := _section_card(grid, i + 1, tr_label(ph.title), [int(ph.passed), int(ph.lessons_n)])
		b.name = "Phase%d" % (i + 1)
		# ponytail: fixed row heights for the course's titles (three lines at most in the first row, two in the second);
		# a longer title needs a taller row here.
		b.custom_minimum_size.y = 390 if i < 4 else 330
		b.pressed.connect(open_phase.bind(i))
		cards.append(b)
	var back := back_button()
	_footer("", [], false, [back])
	if cards.is_empty():
		_focus = back
		return
	_chain(cards + [back])
	for i in cards.size():
		if i >= cards.size() - 4:
			_nb(cards[i], {"bottom": back})
	_nb(back, {"top": cards[mini(phase_i, cards.size() - 1)]})
	_focus = cards[mini(phase_i, cards.size() - 1)]


## Opens phase `i`'s lessons.
func open_phase(i: int) -> void:
	phase_i = i
	show_page("lessons")


## A phase's lessons (Approvals A131): the section list's rows, numbered phase.lesson, each with its title, what it
## trains and the pilot's best grade on it (Pass and Marginal in the pass chip, Unsatisfactory in the fail chip, else
## Not flown yet), the focus on the first not yet passed; beside them the side panel on the lesson under the focus or
## the pointer. Back (Esc) the phases.
func _page_lessons() -> void:
	var j := jet()
	var phases: Array = course_book().get("phases", [])
	if phases.is_empty():
		show_page("missions")
		return
	phase_i = clampi(phase_i, 0, phases.size() - 1)
	var ph: Dictionary = phases[phase_i]
	_header(["hangar", full_name(j), "sec_training", s("phase_n") % (phase_i + 1)])
	var title := "%s · %s" % [s("phase_n") % (phase_i + 1), tr_label(ph.title)]
	var frame := _list_frame(title, s("passed_of") % [ph.passed, ph.lessons_n], 6)
	var side: PanelContainer = frame[1]
	var rows := []
	for i in ph.lessons.size():
		var le: Dictionary = ph.lessons[i]
		var n := "%d.%d" % [phase_i + 1, i + 1]
		var r := _list_row(frame[0], "Lesson%d" % (i + 1), n, tr_label(le.title), tr_label(le.line), 80, 6)
		var b: Button = r[0]
		b.pressed.connect(open_lesson.bind(i))
		b.focus_entered.connect(_lesson_side.bind(side, i, le))
		b.mouse_entered.connect(_lesson_side.bind(side, i, le))
		var tx := s("not_flown") if le.best == null else grade_text(str(le.best))
		_row_status(r[1], 210, tx, le.best != null, str(le.best) != "unsat")
		rows.append(b)
	_list_footer(rows)
	# The focus on the first lesson not yet passed (all passed: the first; the user, A140).
	var first := 0
	for i in ph.lessons.size():
		if ph.lessons[i].best in [null, "unsat"]:
			first = i
			break
	_focus = rows[first]
	_lesson_side(side, first, ph.lessons[first])


## A lesson's grade ("pass", "marginal", "unsat") in words.
func grade_text(id: String) -> String:
	return s("pass") if id == "pass" else s("grade_" + id)


## The side panel on the lesson list for lesson `i` (`le`): its number and title, what it trains, the pilot's best
## grade with its day.
func _lesson_side(side: PanelContainer, i: int, le: Dictionary) -> void:
	if side.has_meta("lesson") and int(side.get_meta("lesson")) == i:
		return
	side.set_meta("lesson", i)
	for c in side.get_children():
		side.remove_child(c)
		c.queue_free()
	var v := _vbox(side, 16)
	v.name = "SideBox"
	_label(v, s("lesson_n") % [phase_i + 1, i + 1], "H3").add_theme_font_size_override("font_size", 17)
	_text(v, tr_label(le.title), "H2").name = "SideTitle"
	BriefingPage._heading(self, v, s("learn"))
	var line := BriefingPage._rich(self, v, tr_label(le.line))
	line.name = "SideLine"
	line.add_theme_color_override("default_color", Look.ACCENT_TEXT)
	_spacer_px(v, 4)
	_rule(v, Look.LINE)
	var grid := GridContainer.new()
	grid.name = "SideFacts"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	_label(grid, s("last_result"), "Small").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var last := s("not_flown") if le.best == null else "%s · %s" % [grade_text(str(le.best)), day_text(str(le.date))]
	var val := _label(grid, last, "Row")
	val.name = "Side_last_result"
	val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if le.get("mission") == null:  # its phase has no flights yet: the row opens nothing (open_lesson)
		_chip(_hbox(v, 0), s("coming_later"), false).name = "ComingLater"


## The list screens' frame (a section's list, a phase's lessons) under the top bar: the title with `sub`, the scrolled
## list ("List", `gap` px between its rows) and the side panel beside it ("Side"). [the list, the side panel].
func _list_frame(title: String, sub: String, gap: int) -> Array:
	var cols := _hbox(_body(96, 130, 130), 56)
	var v := _vbox(cols, 26)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title(v, title, sub)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := _vbox(scroll, gap)
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var side := PanelContainer.new()
	side.name = "Side"
	side.add_theme_stylebox_override("panel", Look.box(Color(Look.PANEL, 0.94), Look.LINE, 1, 6, Vector2(32, 28)))
	side.custom_minimum_size.x = 560
	cols.add_child(side)
	return [list, side]


## A row of the list screens in `list`, `h` px tall with `pad` px above and below: its number `n`, its title and
## `line` under it. [the row's button, its HBoxContainer for the chips at its end].
func _list_row(list: Control, id: String, n: String, title: String, line: String, h: int, pad: int) -> Array:
	var b := Button.new()
	b.name = id
	b.theme_type_variation = "JetRow"
	b.custom_minimum_size.y = h
	list.add_child(b)
	var hb := _hbox(_margin(b, 24, pad), 22)
	hb.get_parent().set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var num := _label(hb, n, "Num")
	num.custom_minimum_size.x = 56
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tv := _vbox(hb, 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_label(tv, title, "JetName")
	_label(tv, line, "Small")
	return [b, hb]


## A list row's result at its end, `w` px wide ("Status"): `text` in a chip (`ok`: the pass look) with `chip`, else
## as small text (not flown).
func _row_status(hb: HBoxContainer, w: int, text: String, chip: bool, ok: bool) -> void:
	var box := _hbox(hb, 0)
	box.custom_minimum_size.x = w
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if chip:
		_chip(box, text, ok).name = "Status"
	else:
		_label(box, text, "Small").name = "Status"


## The list screens' foot: the rows' texts take no pointer, the footer's Back, Tab through the rows to Back, the
## arrows up and down the rows only.
func _list_footer(rows: Array) -> void:
	for b in rows:
		for c in b.find_children("*", "Control", true, false):
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := back_button()
	_footer("", [], false, [back])
	_chain(rows + [back])
	for i in rows.size():
		_nb(rows[i], {"left": rows[i], "right": rows[i]})
	_nb(rows[-1], {"bottom": back})
	_nb(back, {"top": rows[-1]})


## A section's list (front-end.md §2): the Hangar jet's missions of the section in order (section_missions), numbered
## 1, 2 …, each with its title, base and what it trains, and the pilot's last result (passed with the best time,
## failed, not flown). The next one to fly (MissionList.after_last_flown; all flown: the first not passed) is marked
## and takes the focus; Enter or a click opens its briefing. Beside the list a panel tells about the mission under the
## focus or the pointer (_side); Back (Esc) the Missions screen.
func _page_section() -> void:
	if section == "fly_now":
		show_page("free")
		return
	if missions.is_empty():
		show_page("missions")
		return
	var j := jet()
	_header(section_crumbs().slice(0, 2) + ["sec_" + section])
	var frame := _list_frame(
		s("sec_" + section),
		"%s · %s" % [s("passed_of") % [passed_count(missions), missions.size()], s("flown_in") % full_name(j)],
		10
	)
	var side: PanelContainer = frame[1]
	# Every mission passed: no Next, the first one focused.
	var all_passed := passed_count(missions) == missions.size()
	var next := -1 if all_passed else next_index()
	var rows := []
	for i in missions.size():
		var m: Dictionary = missions[i]
		var line := "%s · %s" % [s("base_" + base_of(m)), s("desc_" + kind(m))]
		var r := _list_row(frame[0], "Mission%d" % (i + 1), str(i + 1), title_of(m), line, 96, 12)
		var b: Button = r[0]
		var h: HBoxContainer = r[1]
		b.toggle_mode = true
		b.button_pressed = i == next  # the next one tinted as a picked jet
		b.pressed.connect(open_mission.bind(i))
		b.focus_entered.connect(_side.bind(side, m))
		b.mouse_entered.connect(_side.bind(side, m))
		if i == next:
			_chip(h, s("next_up"), true).name = "NextUp"
		var st := status(m)
		var tx := s("not_flown")
		if st >= 0:
			tx = s("pass" if st == 1 else "fail")
			if st == 1 and best_time(m) > 0:
				tx += " · " + clock(best_time(m))
		_row_status(h, 190, tx, st >= 0, st == 1)
		rows.append(b)
	_list_footer(rows)
	_focus = rows[maxi(next, 0)]
	_side(side, missions[maxi(next, 0)])


## The side panel on the section's list for mission `m`: its title and number, what it is for (its briefing's purpose),
## its base, the time allowed, the pilot's last result (with its day) and best time on it.
func _side(side: PanelContainer, m: Dictionary) -> void:
	if side.has_meta("menu_id") and int(side.get_meta("menu_id")) == int(m.menu_id):
		return
	side.set_meta("menu_id", int(m.menu_id))
	for c in side.get_children():
		side.remove_child(c)
		c.queue_free()
	var v := _vbox(side, 16)
	v.name = "SideBox"
	_label(v, s("mission_n") % (_index_of(int(m.menu_id)) + 1), "H3").add_theme_font_size_override("font_size", 17)
	var t := _label(v, title_of(m), "H2")
	t.name = "SideTitle"
	BriefingPage._heading(self, v, s("learn" if str(m.get("category", "")) == "training" else "purpose"))
	var lang := "he" if he() else "en"
	var purpose := BriefingPage._rich(
		self, v, BriefingPage.fill_text(self, m, str(m.get("briefing", {}).get("purpose", {}).get(lang, "")))
	)
	purpose.name = "SidePurpose"
	purpose.add_theme_color_override("default_color", Look.ACCENT_TEXT)
	_spacer_px(v, 4)
	_rule(v, Look.LINE)
	var minutes := int(float(m.get("training", {}).get("time_budget_s", 0)) / 60.0)
	var last := last_result(m)
	var best := best_time(m)
	var facts := [
		["base_l", s("base_" + base_of(m))],
		["time_allowed", "%d %s" % [minutes, s("min")] if minutes > 0 else "—"],
		["last_result", last],
		["best_time", clock(best) if best > 0 else "—"],
	]
	var grid := GridContainer.new()
	grid.name = "SideFacts"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	for f in facts:
		_label(grid, s(f[0]), "Small").size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var val := _label(grid, f[1], "Row")
		val.name = "Side_" + f[0]
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## The pilot's last result on mission `m`: "Pass · 2 Nov 2026" / "Fail · …", or not flown yet.
func last_result(m: Dictionary) -> String:
	for i in range(sorties().size() - 1, -1, -1):
		var a: Dictionary = sorties()[i]
		if int(a.mission_id) == int(m.menu_id):
			return "%s · %s" % [s("pass" if int(a.result) == 1 else "fail"), day_text(str(a.date))]
	return s("not_flown")


## The mission's base as its strings key's tail ("Ramat David" → ramat_david).
static func base_of(m: Dictionary) -> String:
	return str(m.get("start", {}).get("base", "")).to_lower().replace(" ", "_")


## The section's mission to fly next: the one after the last one flown (MissionList.after_last_flown); when the last
## one was flown, the first one not passed, else the first.
func next_index() -> int:
	var ids := missions.map(func(m): return int(m.menu_id))
	var id := MissionList.after_last_flown(ids, func(i): return status(missions[ids.find(i)]) >= 0)
	if id != 0:
		return ids.find(id)
	return maxi(missions.map(func(m): return status(m) == 1).find(false), 0)


## Mission `i` of the section: its briefing.
func open_mission(i: int) -> void:
	mission_i = i
	show_page("mission")


## The briefing of the mission picked (briefing_page.gd): its map, what it is for and how to fly it; Arming and Fly.
func _page_mission() -> void:
	if section == "fly_now":
		show_page("free")
		return
	if missions.is_empty():
		show_page("missions")
		return
	var m: Dictionary = missions[mission_i]
	var lo := lesson_of(m)
	if section == "campaign":
		_header(["hangar", [full_name(jet()), "missions"], [s("sec_campaign"), "campaign"], s("lo_briefing")])
	elif lo.is_empty():
		_header(section_crumbs() + [title_of(m)])
	else:
		phase_i = int(lo.phase)
		var n := [int(lo.phase) + 1, int(lo.index) + 1]
		_header(["hangar", [full_name(jet()), "missions"], [s("phase_n") % n[0], "lessons"], s("lesson_n") % n])
	BriefingPage.build(self, m, lo)


## Where the briefing's Back (and Esc) goes: a lesson's list of its phase, else the section's list.
func mission_back() -> String:
	if section == "campaign":
		return "campaign_day" if CampaignPage.pending == "day" else "campaign"
	var m: Dictionary = missions[mission_i] if mission_i < missions.size() else {}
	return "lessons" if not lesson_of(m).is_empty() else "section"


## The Scramble screen (front-end.md §2.1, free_combat_page.gd): the flight and the start, then Fly.
func _page_free() -> void:
	mission_i = 0  # the jet's one Scramble start
	FreeCombatPage.build(self)


## Fly on the Scramble screen (and its Arming): the picks the screen allows (FreeCombatPage.refusal) flown from the
## jet's Scramble start, the flight cut to their size and put in the air or on the runway for those starts; a new seed
## for the draw of the fight's area (Fly.free_area) and of the enemy, placed in flight (flight/free_combat.gd).
func fly_free() -> void:
	if missions.is_empty() or FreeCombatPage.refusal(self) != "":
		return
	Music.fade()
	var fc: Dictionary = FreeCombatPage.picks(self)
	fc.seed = randi()
	fc.area = Fly.free_area(fc.home, fc.seed)
	fc.start_min = IafFreeCombat.start_time(fc.seed, fc.time_random, fc.time)
	fc.year = FreeCombatPage.year()
	fc.start_day = IafFreeCombat.start_day(fc.seed, fc.date_random, fc.year, fc.date)
	Settings.free_combat = fc.duplicate()
	for k in ["home", "time", "time_random", "date", "date_random", "year", "start_day"]:
		Settings.free_combat.erase(k)  # the time and date are not kept
	Settings.save()
	if Fly.prepare_free(int(missions[0].menu_id), fc):
		TerrainPreload.fly(get_tree())
	else:
		Fly.start(int(missions[0].menu_id))  # the crash page says what is missing


## The picked mission's Loadout screen (front-end.md §10.1, loadout_screen.gd), opened by the briefing's Edit.
func _page_arming() -> void:
	if missions.is_empty():
		show_page("mission")
		return
	LoadoutScreen.page(self)


## The Settings' gear (Look.gear_icon) before button `b`'s word, 22 canvas px, crisp at every window size.
func _gear(b: Button) -> void:
	b.icon = Look.gear_icon(22)
	b.add_theme_constant_override("icon_max_width", 22)
	b.add_theme_constant_override("h_separation", 10)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## A store's name in a slot or the inventory: its short one where the full one runs long ("GBU-31" for "GBU-31 JDAM",
## "370 gal tank"), else the full one; the full one is the tooltip.
func short_store(id: String) -> String:
	return s("short_" + id) if strings.has("short_" + id) else s("store_" + id)


## The unit's Arming figures (IafBriefing.arming of its record with the loadout `lo`, JSON text; "" the mission's
## own, Fly.own_loadout, else the record's default; on mission `m`, its lesson's needs too): {stores, slots, loadout,
## fuel_kg, tank_fuel_kg, takeoff_kg, over, blocked, unmet, allowed, inventory, …}.
func arming(m: Dictionary, lo := "") -> Dictionary:
	var a = JSON.parse_string(
		IafBriefing.arming(
			_unit_file(m),
			Settings.disk_path("res://data/db/weapons"),
			lo if lo != "" else Fly.own_loadout(m),
			mission_file(m)
		)
	)
	return a if a is Dictionary else {}


## The short line that says what arming `a` is missing (its first `unmet`: "GBU-12 needs the Litening pod";
## docs/weapons.md §7.1), "" when nothing is unmet.
func need_text(a: Dictionary) -> String:
	var un: Array = a.get("unmet", []) if a.get("unmet") is Array else []
	if un.is_empty():
		return ""
	var u: Dictionary = un[0]
	if str(u.need) in ["ground", "air"]:  # a lesson's ground kills, a raid's air-to-air load (briefing::mission_arming)
		return s("need_" + str(u.need)) % short_store(str(u.store))
	var w := short_store(str(u.weapon))
	var giver := short_store(str(u.store)) if u.get("store") != null else ""
	return s("need_" + str(u.need)) % [w, giver]


## Station `st`'s name on the screens: arming `a`'s record label (the F-16's chin hardpoints 5R / 5L), else its number.
func station_label(a: Dictionary, st: String) -> String:
	var labels = a.get("labels")
	var label := str(labels.get(st, st)) if labels is Dictionary else st
	return s("short_cft") if label == "CFT" else label  # the conformal tanks: the store's own word


## The mission's unit record, an absolute path (in `units_dir`).
func _unit_file(m: Dictionary) -> String:
	return Settings.disk_path(units_dir.path_join("%s.json" % str(m.get("start", {}).get("unit", ""))))


## The loadout mission `m` flies with: the pilot's for its jet, "" (the mission's own, else the record's) where the
## mission fixes it.
func mission_loadout(m: Dictionary) -> String:
	return "" if bool(m.get("fixed_loadout", false)) else _arm_now(m)


## The pilot's loadout for the mission's jet now (JSON text; "": none stored, the mission's own or the record's flies).
func _arm_now(m: Dictionary) -> String:
	return IafPilotLog.loadout(Settings.records_db(), Settings.pilot(), str(jet_of(m).get("unit", "")))


## "16,069": kilograms with a thousands separator.
static func kg_text(v) -> String:
	return Look.group(int(v))


## "0800": the mission's HH:MM as military time.
static func military_time(hhmm: String) -> String:
	return hhmm.replace(":", "")


## "250° / 8": the wind as pilots read it, direction and speed (its unit beside it, `kt`), from the mission's
## wind_from and wind_kt ("000° / 0" when calm).
func wind_text(m: Dictionary) -> String:
	return Look.wind(m)


## A fact's value: its figures left to right (a label of their own, so "16,069 / 23,582" keeps its order inside a
## Hebrew line) and its unit beside them at the inline end ("ק"ג" to their left in Hebrew).
func _fact(parent: Control, figures: String, unit: String) -> HBoxContainer:
	var h := _hbox(parent, 7)
	h.name = "Fact"
	_label(h, figures, "Fact").text_direction = Control.TEXT_DIRECTION_LTR
	if unit != "":
		_label(h, unit, "Fact")
	return h


## The objectives: what the scorer judges (training.md §3), in the rules' figures.
func objectives(m: Dictionary, budget: String) -> Array:
	var out := []
	if kind(m) == "takeoff":
		out.append(s("obj_runway") % _ltr(str(m.get("runway", ""))))
		out.append(s("obj_climb") % int(m.training.get("heading_tolerance_deg", 10)))
	elif kind(m) == "range":
		for k in ["air_kills", "ground_kills"]:
			if int(m.training.get(k, 0)) > 0:
				out.append(s("obj_" + k) % int(m.training[k]))
	else:
		out.append_array([s("obj_idle"), s("obj_avionics")])
	out.append_array([s("obj_within") % budget, s("obj_safe")])
	return out


## IafBriefing's map of mission `m` at `aspect` (width / height): {} when it cannot be made (the error logged).
func briefing_map(m: Dictionary, aspect: float) -> Dictionary:
	var began := Time.get_ticks_msec()
	var d = JSON.parse_string(
		IafBriefing.map(
			mission_file(m), Settings.disk_path("res://data/airbases"), _map_file(m), briefing_theatre(), aspect
		)
	)
	Settings.ran("briefing map", began)
	if not d is Dictionary or d.has("error"):
		push_warning("briefing map: %s" % (d.error if d is Dictionary else "no answer"))
		return {}
	return d


## The true heading of mission `m`'s runway (the briefing map's `heading`, without making the map), null without one.
func runway_heading(m: Dictionary) -> Variant:
	if not m.get("runway") is String:
		return null
	var base := str(m.get("start", {}).get("base", ""))
	var h := IafBriefing.runway_heading(Settings.disk_path("res://data/airbases"), base, m.runway)
	return roundf(h) if h >= 0.0 else null


## The briefing map's layers over `view` ([x0, y0, x1, y1], the map's metres from `origin`, its north-west corner in
## UTM metres) at `m_per_px` metres a pixel (IafBriefing.layers): {fills, roads, places}, {} when they cannot be made.
func briefing_layers(
	m: Dictionary, view: PackedFloat64Array, origin: PackedFloat64Array, m_per_px: float
) -> Dictionary:
	var began := Time.get_ticks_msec()
	var d = JSON.parse_string(IafBriefing.layers(_map_file(m), briefing_theatre(), view, origin, m_per_px))
	Settings.ran("briefing layers", began)
	if not d is Dictionary or d.has("error"):
		push_warning("briefing map layers: %s" % (d.error if d is Dictionary else "no answer"))
		return {}
	return d


## The theatre's folder (absolute): its colour nodes, roads and towns.
func briefing_theatre() -> String:
	return ProjectSettings.globalize_path(Settings.converted("terrain/israel"))


## The compiled TSD map of mission `m`'s jet (absolute).
func _map_file(m: Dictionary) -> String:
	var dir: String = Settings.own_cockpits.path_join(str(jet_of(m).get("unit", "")))
	return ProjectSettings.globalize_path(dir if dir.is_absolute_path() else Settings.converted(dir)).path_join(
		"map.json"
	)


## Readable mission `m`'s file, an absolute path: its `_file` (a test's sample mission, modern-iaf/tests/data), else
## Settings.readable_mission (res://data/missions/<id>.json, a campaign day's beside the records).
static func mission_file(m: Dictionary) -> String:
	return Settings.disk_path(str(m._file)) if m.has("_file") else Settings.readable_mission(str(m.get("id", "")))


## Mission `m`'s flights (IafBriefing.flights: [{callsign, unit, count, task, player, start, route, stores}]), the
## player's first; [] when it cannot be read.
func flights(m: Dictionary) -> Array:
	var d = JSON.parse_string(IafBriefing.flights(mission_file(m), Settings.disk_path(units_dir)))
	return d if d is Array else []


## "25R · 246°": the runway end and its grid heading (IafBriefing: the HUD's and the compass's), left to right.
func runway_text(runway: String, heading) -> String:
	return runway if heading == null else s("runway_heading") % [runway, roundi(float(heading))]


## Key record `record` of the sim's key table as bound ("⌘" for Ctrl, "Option" for Alt on macOS).
func key_name(record: int) -> String:
	if _keys == null:
		_keys = KeyTable.load_table()
	return _keys.record_key_name(record, Settings.key_bindings)


## A key name or a designator kept whole and left to right inside a Hebrew line.
static func _ltr(t: String) -> String:
	return "\u2066%s\u2069" % t.replace(" ", "\u00a0")


## Fly: the mission's flight scene (flight/fly.gd), with the ground preloaded on this page (_preload_ground).
func fly_mission(m: Dictionary) -> void:
	if section == "fly_now":
		fly_free()  # the Loadout screen's Fly on the Scramble start
		return
	# The one load rule (weapons.md §7.1), whichever button asked: a load that cannot fly (a laser bomb with no pod,
	# over the maximum weight) is never flown.
	if bool(arming(m, mission_loadout(m)).get("blocked", false)):
		return
	Music.fade()
	if section == "campaign":
		CampaignPage.flying()  # the flight's return resolves the campaign's day (CampaignPage.returned)
	if Fly.prepare(int(m.menu_id)):
		TerrainPreload.fly(get_tree())
	else:
		Fly.start(int(m.menu_id))  # the crash page says what is missing


func _process(_delta: float) -> void:
	_preload_ground()


## While the mission page is open, the ground around the picked mission's start and its models load in the background
## (reborn's preload, shared/terrain/terrain_preload.gd) so Fly starts at once; another mission re-aims it, leaving the
## page stops it and drops what it loaded.
var _preload := Vector2i(-1, -1)


func _preload_ground() -> void:
	var id := -1
	if page in ["mission", "arming", "free"] and flight == null and mission_i < missions.size():
		id = int(missions[mission_i].menu_id)
	if page in ["free", "arming"] and section == "fly_now" and FreeCombatPage.picks(self).start == "air":
		id = -1  # the air start is 60 km from the area (drawn at Fly), not at the parking Fly.prepare loads
	_preload = TerrainPreload.follow(get_tree(), _preload, Vector2i(id, Settings.player_flight), Fly.prepare)


# --- Preferences ------------------------------------------------------------------------------------------------------


## The Settings (front-end.md §4, the approved r3 mock): the search over every section, the sections listed at the
## inline start with their counts, the picked one's rows beside them (the first section until one is picked), and the
## right pane telling about the setting under the pointer or the focus. Graphics opens with the Preset row; each
## graphics row carries its cost chip (§14.1). Over a flight the same screen, its crumb and Back to the pause menu.
func _page_prefs() -> void:
	# Over a flight the same bars: the crumb back is the pause menu, the footer's Back too.
	_header(["hangar", "preferences"] if flight == null else [[s("paused"), "pause"], "preferences"])
	if PREFS.all(func(g): return g[0] != pref_group):
		pref_group = PREFS[0][0]
	var f := settings_frame(s("preferences"), "", 44)
	var field := PanelContainer.new()
	field.name = "SearchBox"
	field.custom_minimum_size = Vector2(560, 52)
	field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	field.add_theme_stylebox_override("panel", Look.box(Look.FIELD, Look.EDGE, 1, 5, Vector2(18, 0)))
	f.top.add_child(field)
	var sh := _hbox(field, 12)
	var icon := TextureRect.new()
	icon.texture = Look.search_icon(22)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(22, 22)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(icon)
	var search := LineEdit.new()
	search.name = "Search"
	search.placeholder_text = s("search_hint")
	search.text = pref_search
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	search.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	search.clear_button_enabled = true
	sh.add_child(search)
	search.focus_entered.connect(func(): field.get_theme_stylebox("panel").border_color = Look.ACCENT)
	search.focus_exited.connect(func(): field.get_theme_stylebox("panel").border_color = Look.EDGE)
	search.text_changed.connect(
		func(t):
			pref_search = t.strip_edges()
			_fill_prefs()
	)
	var group := ButtonGroup.new()
	group.allow_unpress = true  # the search unlights them all
	for g in PREFS:
		var tab := Button.new()
		tab.name = "Section_" + g[0]
		tab.theme_type_variation = "Tab"
		tab.toggle_mode = true
		tab.button_group = group
		tab.custom_minimum_size = Vector2(NAV_W, 60)
		tab.button_pressed = g[0] == pref_group
		tab.pressed.connect(_open_section.bind(g[0]))
		f.nav.add_child(tab)
		# The name and the count as a row inside the tab, so both mirror in Hebrew.
		var m := _margin(tab, 22, 0)
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var th := _hbox(m, 8)
		th.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tl := _label(th, s(g[0]), "Row")
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var n := _label(th, "", "Small")
		n.name = "Count"
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if g[0] == pref_group:
			_focus = tab
	var scroll := ScrollContainer.new()
	scroll.name = "SectionPane"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size.x = LIST_W
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	f.h.add_child(scroll)
	_pref_list = _vbox(scroll, 0)
	_pref_list.name = "Rows"
	_pref_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var about := PanelContainer.new()
	about.name = "About"
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	about.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	about.add_theme_stylebox_override("panel", Look.box(Look.PANEL, Look.LINE, 1, 6, Vector2(20, 20)))
	f.h.add_child(about)
	_about_box = _vbox(about, 14)
	var defaults := _action(s("defaults"), "Secondary", pref_defaults)
	defaults.name = "Defaults"
	var start := [defaults]
	# The settings to / from a file (FileExport, reborn's Extras Settings file); over the flight the pause menu's own.
	if flight == null:
		var exp := _action(
			s("export_settings"), "Secondary", FileExport.settings_file.bind(self, true, SETTINGS_FILE, {}, Callable())
		)
		exp.name = "ExportSettings"
		var imp := _action(
			s("import_settings"),
			"Secondary",
			FileExport.settings_file.bind(self, false, SETTINGS_FILE, {}, import_settings)
		)
		imp.name = "ImportSettings"
		start += [exp, imp]
	# Back (as Esc): to the Hangar, or over a flight to the pause menu.
	var back_b := back_button()
	if flight == null:
		back_b.text = s("back_hangar")
	_footer("", [back_b], false, start)
	_fill_prefs()


## The Settings' frame, the Keys and Joystick screens' too: the title row (`title`, `sub` under it, `gear` px of the
## Settings' gear before it; more beside it in `top`), then the side list (`nav`, NAV_W wide) and the rest of the
## row (`h`) beside it. {"top", "nav", "h"}.
func settings_frame(title: String, sub: String, gear := 0) -> Dictionary:
	var v := _vbox(_body(68), 34)
	var top := _hbox(v, NAV_GAP)
	var tv := _vbox(top, 0)
	tv.custom_minimum_size.x = NAV_W
	_title(tv, title, sub, gear)
	var h := _hbox(v, NAV_GAP)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var nav := _vbox(h, 4)
	nav.custom_minimum_size.x = NAV_W
	return {"top": top, "nav": nav, "h": h}


## The rows again: the section picked, or with a search every row whose name, description or choices (English or
## Hebrew) hold the words, under its section's name; the sections' counts follow (rows, or matches while searching).
func _fill_prefs() -> void:
	for c in _pref_list.get_children():
		_pref_list.remove_child(c)
		c.queue_free()
	_pref_rows = {}
	_chips = {}
	_preset_buttons = {}
	var first := ""
	var focusables: Array = []
	for g in PREFS:
		var shown: Array = _rows(g).filter(func(row): return pref_search == "" or _pref_matches(row))
		var tab: Button = find_child("Section_" + g[0], true, false)
		tab.find_child("Count", true, false).text = str(shown.size())
		# While searching no section is lit: the list holds every section's matches.
		tab.set_pressed_no_signal(pref_search == "" and g[0] == pref_group)
		if pref_search == "" and g[0] != pref_group or shown.is_empty():
			continue
		if pref_search != "":
			var head := _label(_margin(_pref_list, 18, 10), s(g[0]), "H3")
			head.name = "Head_" + g[0]
		elif g[0] == "graphics":
			_preset_row(_pref_list)
			first = "preset"
		elif g[0] == "monitors":
			shown = _fill_monitors(shown)
		for row in shown:
			_pref_row(_pref_list, row)
			if first == "":
				first = row[0]
	if first == "":
		_text(_margin(_pref_list, 18, 18), s("search_none"), "Muted")
	_about_key = ""  # the pane again: a preset or Defaults changed the settings it tells about
	_about(first)
	# Tab: the search, the sections, the rows' controls in order, the footer, the crumb.
	for c in _pref_list.find_children("*", "Control", true, false):
		if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is BaseButton and c.disabled):
			focusables.append(c)
	var tabs := PREFS.map(func(g): return find_child("Section_" + g[0], true, false))
	var foot: Array = find_child("Footer", true, false).get_children().filter(func(c): return c is Button)
	var crumb := find_child("Crumb_hangar", true, false)
	var order: Array = [find_child("Search", true, false)] + tabs + focusables + foot + ([crumb] if crumb else [])
	_chain(order)


## True when a row's names, description or choices (in either language) hold every word of the search.
func _pref_matches(row: Array) -> bool:
	var key: String = row[0]
	var hay := ""
	for t in [strings, _other_strings()]:
		hay += " %s %s" % [t.get(_string_key(key), ""), t.get(_string_key(key) + "_about", "")]
		for c in pref_choices(row):
			hay += " " + str(t.get(c[0], c[0]))
	hay = _plain(hay)
	return Array(_plain(pref_search).split(" ", false)).all(func(w): return hay.contains(w))


## `t` lower-cased, the Hebrew geresh and gershayim (U+05F3, U+05F4) as the keyboard's ' and "
## (a Hebrew keyboard types those).
static func _plain(t: String) -> String:
	return t.to_lower().replace("\u05f3", "'").replace("\u05f4", '"')


## The Preset row's Custom: never a pick (always disabled), lit as a picked segment while the settings match no preset.
func _custom_lit(b: Button, on: bool) -> void:
	b.disabled = true
	b.focus_mode = Control.FOCUS_NONE
	b.set_pressed_no_signal(on)
	if on:
		b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("pressed"))
		b.add_theme_color_override("font_disabled_color", Look.NAVY)
	else:
		b.remove_theme_stylebox_override("disabled")
		b.remove_theme_color_override("font_disabled_color")


## The strings of the language not shown (the search finds a setting by its name in either).
func _other_strings() -> Dictionary:
	if _strings_other.is_empty() or _strings_other.lang != Settings.language:
		var other := "en" if he() else "he"
		_strings_other = {"lang": Settings.language, "t": Settings.strings("res://menu/strings", other)}
	return _strings_other.t


## Graphics' first row: the presets (PrefChoices.PRESETS, Custom when the settings match none) and the cost column's
## head.
func _preset_row(parent: Control) -> void:
	var p := PanelContainer.new()
	p.name = "Pref_preset"
	p.add_theme_stylebox_override("panel", Look.box(Look.PANEL, Look.LINE, 1, 6, Vector2(18, 14)))
	parent.add_child(p)
	_spacer_px(parent, 10)
	var h := _hbox(p, 20)
	var name_l := _label(h, s("preset"), "Strong")
	name_l.custom_minimum_size.x = 110
	name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var seg := _hbox(h, -1)
	seg.name = "Control"
	seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var g := ButtonGroup.new()
	var now := PrefChoices.preset_of(PrefChoices.preset_values())
	for name in PrefChoices.PRESETS.keys() + ["custom"]:
		var b := _segment(seg, s("preset_" + name), g, name == now)
		b.name = "Choice_" + name
		_preset_buttons[name] = b
		if name == "custom":
			_custom_lit(b, name == now)
		else:
			b.pressed.connect(_apply_preset.bind(name))
		_hover(b, "preset")
	var cost := _label(h, s("cost"), "Muted")
	cost.custom_minimum_size.x = 84
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if not he() else HORIZONTAL_ALIGNMENT_LEFT
	cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hover(p, "preset")


## Preset `name`: its settings stored at once, the rows again.
func _apply_preset(name: String) -> void:
	var p := PrefChoices.preset(name)
	for k in p:
		Settings.set(k, p[k])
	Settings.save()
	_fill_prefs()
	_grab.call_deferred(find_child("Pref_preset", true, false).find_child("Choice_" + name, true, false))


## Defaults: the section's rows (with a search, the rows found) back to their defaults (Settings.default_value, as
## reborn's DEFAULT: _pref_defaults), the language kept.
func pref_defaults() -> void:
	for g in PREFS:
		if pref_search == "" and g[0] != pref_group:
			continue
		for row in _rows(g):
			# The telemetry rows are the player's consent and its actions, not preferences: Defaults leaves them.
			if row[0] == "language" or row[1] in ["page", "action"] or row[0].begins_with("telemetry_"):
				continue
			if pref_search == "" or _pref_matches(row):
				Settings.set(row[0], Settings.default_value(row[0]))
	Settings.save()
	SoundBuses.apply()
	Music.apply()
	_fill_prefs()


## A segmented control's button: `text`, in group `g`, lit when `on`.
func _segment(parent: Control, text: String, g: ButtonGroup, on: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "Segment"
	b.toggle_mode = true
	b.button_group = g
	b.button_pressed = on
	b.custom_minimum_size.y = 44
	parent.add_child(b)
	return b


## The right pane tells about `key` while `c` has the pointer or the focus.
func _hover(c: Control, key: String) -> void:
	c.mouse_entered.connect(_about.bind(key))
	if c.focus_mode != Control.FOCUS_NONE:
		c.focus_entered.connect(_about.bind(key))


## The right pane for setting `key` (or "preset"): its Off / On picture (our own renders, tests/_settings_previews.gd)
## for a graphics setting, its name, what it does (strings <key>_about), and for the graphics the frame time measured
## on this computer (§14.2); hidden for Updates (its <key>_about is the game manual's). Its row lit.
func _about(key: String) -> void:
	if _about_box == null or not is_instance_valid(_about_box):
		return
	for k in _pref_rows:
		_pref_rows[k].add_theme_stylebox_override("panel", _row_box(k == key))
	if key == _about_key and _about_box.get_child_count() > 0:
		return
	_about_key = key
	for c in _about_box.get_children():
		_about_box.remove_child(c)
		c.queue_free()
	var graphics := _costed(key) or key == "preset"
	# Updates has no pane: the game manual explains it (the user, 25 Nov 2026: "the explanation box ... remove it").
	_about_box.get_parent().visible = key not in ["", "update_mode"]
	if not _about_box.get_parent().visible:
		return
	var pic := _preview(key)
	if pic != null:
		_about_box.add_child(pic)
	var t := _label(_about_box, s(_string_key(key)), "Strong")
	t.add_theme_font_size_override("font_size", 30)
	t.name = "AboutTitle"
	var d := _text(_about_box, s(_string_key(key) + "_about"), "Muted")
	d.name = "AboutText"
	d.add_theme_color_override("font_color", Look.TEXT)
	if graphics:
		_rule(_about_box, Look.LINE)
		_frame_time(_about_box)


## The row's box: lit (an accent edge on a raised fill) while it is the one the pane tells about.
func _row_box(on: bool) -> StyleBoxFlat:
	return Look.box(
		Color(Look.RAISED, 0.6) if on else Color(0, 0, 0, 0),
		Look.ACCENT if on else Color(0, 0, 0, 0),
		1,
		6,
		Vector2(18, 7)
	)


## Setting `key`'s split picture (data/settings/<key>.webp, previews.json the two choices drawn): its halves named by
## their choices at the top corners, a line between them. null when it has none.
func _preview(key: String) -> Control:
	var pairs: Dictionary = Settings.load_json(SETTINGS_DATA.path_join("previews.json"))
	var file := Settings.disk_path(SETTINGS_DATA.path_join(key + ".webp"))
	if not pairs.has(key) or not FileAccess.file_exists(file):
		return null
	if not _textures.has(file):
		_textures[file] = Img.load_texture(file)
	var box := Control.new()
	box.name = "Preview"
	box.custom_minimum_size = Vector2(0, 315)
	box.layout_direction = Control.LAYOUT_DIRECTION_LTR  # a picture never flips: its low choice stays at the left
	var r := TextureRect.new()
	r.texture = _textures[file]
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.clip_contents = true
	box.add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line := ColorRect.new()
	line.color = Color.WHITE
	box.add_child(line)
	line.anchor_left = 0.5
	line.anchor_right = 0.5
	line.anchor_bottom = 1.0
	line.offset_left = -1
	line.offset_right = 1
	var row := [key, ""]
	for p in PREFS:
		for rr in p[1]:
			if rr[0] == key:
				row = rr
	for side in 2:
		var v = pairs[key][side]
		var tag := _label(box, _choice_name(row, v), "Chip")
		tag.name = "Side%d" % side
		tag.add_theme_color_override("font_color", Look.TEXT)
		tag.add_theme_stylebox_override(
			"normal", Look.box(Color(Look.BG, 0.85), Color(0, 0, 0, 0), 0, 4, Vector2(10, 4))
		)
		tag.position = Vector2(10, 10)
		if side == 1:
			tag.anchor_left = 1.0
			tag.anchor_right = 1.0
			tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			tag.offset_right = -10
			tag.offset_left = -10
			tag.offset_top = 10
	return box


## A choice's name on its row (the switches' Off / On, a slider's percent).
func _choice_name(row: Array, v) -> String:
	if v is bool:
		return s("on") if v else s("off")
	if v is float:
		return "%d %%" % roundi(v * 100)
	for c in pref_choices(row):
		if c[1] == v:
			return s(c[0]) if strings.has(c[0]) else c[0]
	return str(v)


## The frame time measured on this computer during the last flight (Settings.frame_measured, flight/frame_meter.gd):
## the bar up to 33 ms (30 frames a second) with the line at 60 frames a second; when the settings differ from those
## it was measured with, the estimate for them from the Iris Xe costs (§14.1) scaled to this computer.
func _frame_time(parent: Control) -> void:
	var fm: Dictionary = Settings.frame_measured
	var size: Array = fm.get("size", [])
	var head := s("frame_measured") % ("%d × %d" % [size[0], size[1]] if size.size() == 2 else "")
	_text(parent, head if size.size() == 2 else s("frame_measured_none_head"), "Muted").name = "FrameHead"
	if fm.is_empty():
		_text(parent, s("frame_none"), "Small").name = "FrameNone"
		return
	var ms := float(fm.ms)
	var bar := ProgressBar.new()
	bar.name = "FrameBar"
	bar.max_value = 1000.0 / 30.0
	bar.value = ms
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	bar.add_theme_stylebox_override("fill", Look.box(Look.AMBER, Look.AMBER, 0, 4, Vector2(0, 3)))
	parent.add_child(bar)
	var mark := ColorRect.new()
	mark.color = Look.TEXT
	bar.add_child(mark)
	mark.anchor_left = 0.5
	mark.anchor_right = 0.5
	mark.anchor_bottom = 1.0
	mark.offset_left = -1
	mark.offset_right = 1
	mark.offset_top = -6
	mark.offset_bottom = 6
	var h := _hbox(parent, 12)
	var l := _label(h, s("frame_ms") % [_ms(ms), roundi(1000.0 / ms)], "Row")
	l.name = "FrameMs"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(h, s("frame_line"), "Muted")
	var now := PrefChoices.preset_values()
	var then: Dictionary = fm.get("settings", {})
	if now.keys().any(func(k): return not PrefChoices._same(then.get(k), now[k])):
		var est := ms * cost_estimate(now) / maxf(cost_estimate(then), 0.1)
		_text(parent, s("frame_estimate") % _ms(est), "Small").name = "FrameEstimate"


static func _ms(ms: float) -> String:
	return str(roundi(ms)) if ms >= 10.0 else "%.1f" % ms


## The frame time (ms) settings `values` would take on the Iris Xe laptop: the measured preset High's plus each
## setting's difference from High's choice (data/settings/cost.json).
static func cost_estimate(values: Dictionary) -> float:
	var t: Dictionary = _cost_table()
	var high := PrefChoices.PRESETS.high
	var ms := float(t.get("base_ms", 0.0))
	for k in high:
		ms += cost_of(k, values.get(k, high[k])) - cost_of(k, high[k])
	return ms


## The frame time choice `v` of setting `key` adds on the Iris Xe laptop over the preset High's choice (ms; a slider's
## between its measured points); 0 for a setting not measured.
static func cost_of(key: String, v) -> float:
	var pts: Array = _cost_table().get("rows", {}).get(key, [])
	if v is float or v is int:
		var lo: Array = pts[0] if not pts.is_empty() else [0.0, 0.0]  # below the first point: its cost
		for p in pts:
			if not (p[0] is float or p[0] is int):
				continue
			if is_equal_approx(float(p[0]), float(v)):
				return float(p[1])
			if float(p[0]) < float(v):
				lo = p
			else:
				var span := float(p[0]) - float(lo[0])
				return lerpf(float(lo[1]), float(p[1]), (float(v) - float(lo[0])) / span if span > 0 else 1.0)
		return float(lo[1])
	for p in pts:
		if p[0] == v:
			return float(p[1])
	return 0.0


## What a row's chip measures: the frame time choice `v` of `key` adds over the row's plain choice (Off, Native,
## MSAA 4×, Flat layer, the lowest terrain detail: cost.json lists it first), on the Iris Xe laptop; 0 within the
## measurement's noise.
static func chip_cost(key: String, v) -> float:
	var pts: Array = _cost_table().get("rows", {}).get(key, [])
	var ms := cost_of(key, v) - (cost_of(key, pts[0][0]) if not pts.is_empty() else 0.0)
	# A difference within the measurement's noise (half the High runs' spread, tools/settings_cost.sh) is no cost found.
	return ms if absf(ms) >= float(_cost_table().get("noise_ms", 0.0)) else 0.0


## The cost chip's word for `ms` (front-end.md §14.1): saves below -0.3, none below 0.3, low below 1.5, medium below 4,
## else high.
static func cost_band(ms: float) -> String:
	if ms < -0.3:
		return "saves"
	if ms < 0.3:
		return "none"
	if ms < 1.5:
		return "low"
	return "medium" if ms < 4.0 else "high"


## True when `v` is row `key`'s plain choice (cost.json's first point: the chip's reference).
static func is_plain(key: String, v) -> bool:
	var pts: Array = _cost_table().get("rows", {}).get(key, [])
	return pts.is_empty() or pts[0][0] == v


## The chip's text for a cost the measurement cannot tell from its noise: "under <noise_ms> ms" (Hebrew too).
func cost_under() -> String:
	return s("cost_under") % ("%.1f" % float(_cost_table().get("noise_ms", 0.0)))


static func _cost_table() -> Dictionary:
	if _cost.is_empty():
		_cost = Settings.load_json(SETTINGS_DATA.path_join("cost.json"))
	return _cost


## Row `key`'s chip again (its choice now), and the Preset row's pick.
func _after_change(key: String) -> void:
	if _chips.has(key) and is_instance_valid(_chips[key]):
		_set_chip(_chips[key], key)
	var now := PrefChoices.preset_of(PrefChoices.preset_values())
	for name in _preset_buttons:
		var b: Button = _preset_buttons[name]
		if is_instance_valid(b):
			b.set_pressed_no_signal(name == now)
			if name == "custom":
				_custom_lit(b, name == now)
	if _about_key in PrefChoices.PRESET_KEYS or _about_key == "preset":
		var k := _about_key
		_about_key = ""
		_about(k)


func _set_chip(chip: Label, key: String) -> void:
	var v = Settings.get(key)
	var band := "none" if not key in PrefChoices.PRESET_KEYS else cost_band(chip_cost(key, v))
	# A monitor's side view, measured on its own (modern-iaf/docs/cockpit.md §9): a second draw of the world.
	if key.begins_with("monitor_") and v is String and v in ["outside", "span"]:
		band = cost_band(OUTSIDE_MS if v == "outside" else SPAN_MS)
	chip.text = s("cost_" + band)
	# A choice other than the plain one whose difference the noise hides: no cost found, at most the noise.
	if band == "none" and key in PrefChoices.PRESET_KEYS and not is_plain(key, v):
		chip.text = cost_under()
	# A monitor's displays (§9: 2 to 5 ms).
	if key.begins_with("monitor_") and v is String and v in ["mfds", "map"]:
		band = cost_band(DISPLAYS_MS)
		chip.text = s("cost_" + band)
	chip.add_theme_color_override("font_color", Look.AMBER if band == "high" else Look.MUTED)
	chip.add_theme_stylebox_override(
		"normal", Look.box(Color(0, 0, 0, 0), Look.AMBER if band == "high" else Look.EDGE, 1, 18, Vector2(14, 2))
	)


## Reads the settings file at `path` (FileExport.import_settings: the sim's own rules, Hebrew without its font in
## English), then the sound levels and the screen again (its language too). The pilot flying and the jet picked stay
## this computer's (the pilot is a row of its records database).
func import_settings(path: String) -> void:
	var who := [Settings.pilot_id, Settings.sim_jet]
	if not FileExport.import_settings(path):
		return
	if who != [Settings.pilot_id, Settings.sim_jet]:
		Settings.pilot_id = who[0]
		Settings.sim_jet = who[1]
		Settings.save()
	SoundBuses.apply()
	Music.apply()
	show_page(page)


func _open_section(group: String) -> void:
	pref_group = group
	pref_search = ""
	show_page("prefs")


## One setting: its name at the inline start (a line why when it is greyed), its control (segmented choices, a switch,
## a slider, a button), the cost chip at the inline end for a graphics row. The row lights while the pane tells about
## it.
func _pref_row(parent: Control, row: Array) -> void:
	var key: String = row[0]
	var m := PanelContainer.new()
	m.name = "Pref_" + key
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_theme_stylebox_override("panel", _row_box(false))
	parent.add_child(m)
	_pref_rows[key] = m
	_hover(m, key)
	var h := _hbox(m, 20)
	h.custom_minimum_size.y = 46
	var t := _vbox(h, 0)
	t.custom_minimum_size.x = 230
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_label(t, _row_name(key), "Row")
	# Greyed with its why: Scenery without setup's scenery step (PrefChoices.state), the afterburner detent and the
	# Joystick screen with no joystick connected (they come alive when one is plugged in, _on_joy_connection).
	var why := ""
	var choices := pref_choices(row)
	if key == "scenery" and not PrefChoices.state(key, "on").available:
		# Left out in setup (modern-iaf/docs/setup.md: the choice file), or not built yet.
		var left: Dictionary = Settings.load_json(Settings.converted("modern-iaf/setup.json"))
		why = "scenery_left_out" if "sim-scenery" in left.get("excluded", []) else "scenery_missing"
	elif key in ["joystick_screen", "throttle_detent"] and Joystick.device() < 0:
		why = "joy_none"
	elif key == "monitor_views":
		why = "monitor_none"  # shown only with one monitor (_rows)
	var off := why != ""
	if off:
		_text(t, s(why), "Small").custom_minimum_size.x = 230
		m.modulate.a = 0.5
	var ctl := _hbox(h, 12)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var value = Settings.get(key)
	if key == "monitor_views":
		value = "off"
	elif key.begins_with("monitor_") and Settings.monitor_of(key) >= DisplayServer.get_screen_count():
		# A monitor with a choice, unplugged (monitor_window.gd plan): no window; its row says so under its name.
		var gone := _text(t, s("monitor_gone") % (Settings.monitor_of(key) + 1), "Small")
		gone.name = "Gone"
		gone.custom_minimum_size.x = 230
	elif key.begins_with("monitor_") and Settings.monitor_of(key) in _monitor_plan().apart:
		# Main view on a monitor that does not join the game's side by side: not spread over; its row says so.
		var apart := _text(t, s("monitor_apart"), "Small")
		apart.name = "Apart"
		apart.custom_minimum_size.x = 230
	# With no joystick connected the controls are the keyboard's (Joystick reads no axis): the row shows Keyboard, the
	# device's choice greyed; the stored choice comes back when one is plugged in.
	var no_joy: bool = key in JOY_ROWS and Joystick.device() < 0
	if no_joy:
		value = 0
	match row[1]:
		"segments":
			var seg := _hbox(ctl, -1)
			seg.name = "Control"
			var g := ButtonGroup.new()
			for c in choices:
				# A left-to-right mark keeps "MSAA 4×" whole in a right-to-left line.
				var b := _segment(seg, s(c[0]) if strings.has(c[0]) else c[0] + "\u200e", g, c[1] == value)
				b.name = "Choice_" + str(c[1])
				b.disabled = off or not PrefChoices.state(key, c[1]).available or no_joy and c[1] != 0
				b.pressed.connect(_set_pref.bind(key, c[1]))
				_hover(b, key)
		"switch":
			var vals: Array = choices.map(func(c): return c[1]) if not choices.is_empty() else [false, true]
			var c := CheckButton.new()
			c.name = "Control"
			c.button_pressed = value == vals[1]
			c.toggled.connect(func(on): _set_pref(key, vals[1] if on else vals[0]))
			ctl.add_child(c)
			_hover(c, key)
		"slider":
			var sl := HSlider.new()
			sl.name = "Control"
			sl.custom_minimum_size = Vector2(300, 30)
			sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sl.max_value = 1.0
			sl.step = 0.05
			sl.value = float(value)
			ctl.add_child(sl)
			var pct := _label(ctl, "%d %%" % roundi(float(value) * 100), "Row")
			pct.text_direction = Control.TEXT_DIRECTION_LTR
			pct.custom_minimum_size.x = 72
			sl.value_changed.connect(
				func(x):
					pct.text = "%d %%" % roundi(x * 100)
					_set_pref(key, x)
			)
			_hover(sl, key)
		"detent":
			# Ours, reborn's Devices "Detent = MIL" (joystick.gd detent_map): the lever's raw position in its click, past
			# it the afterburner; Off = the lever linear. Two choices, Off and the lever's place (once set, its percent).
			var seg := _hbox(ctl, -1)
			seg.name = "Control"
			var g := ButtonGroup.new()
			var no := _segment(seg, s("off"), g, int(value) < 0)
			no.name = "Off"
			no.pressed.connect(_set_detent.bind(-1))
			var at := s("set_at_lever") if int(value) < 0 else s("detent_at") % int(value)
			var lever := _segment(seg, at, g, int(value) >= 0)
			lever.name = "Lever"
			lever.pressed.connect(_set_detent.bind(0))
			for b in [no, lever]:
				b.disabled = off
				_hover(b, key)
		"page":
			var open := s("show") if key == "telemetry_screen" else s("change")
			var b := _button(ctl, open, "Secondary", show_page.bind(key.trim_suffix("_screen")))
			b.name = "Control"
			b.disabled = off
			b.custom_minimum_size = Vector2(150, 48)
			_hover(b, key)
		"action":
			var does := s("delete") if key == "telemetry_delete" else s("show")
			var b := _button(ctl, does, "Secondary", Callable(self, "_act_" + key))
			b.name = "Control"
			if key == "telemetry_privacy":
				b.tooltip_text = Settings.privacy_url()
			b.custom_minimum_size = Vector2(150, 48)
			_hover(b, key)
	if _costed(key):
		var chip := _label(h, "", "Chip")
		chip.name = "Cost"
		chip.custom_minimum_size.x = 84
		chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_set_chip(chip, key)
		_chips[key] = chip
	_rule(parent, Look.LINE)


## A row's [[label, value], ...]: its own, or for a row reborn shows too the shared choices (PrefChoices.CHOICES), each
## labelled by the string "<setting>_<value>", else "<value>", else the choice's own name (the temporal upscaler's by
## the machine: MetalFX on a Mac, PrefChoices.state).
func pref_choices(row: Array) -> Array:
	if row.size() > 2:
		return row[2]
	var key: String = row[0]
	var out := []
	for c in PrefChoices.CHOICES.get(key, []):
		var label := "%s_%s" % [key, c[1]]
		if not strings.has(label):
			label = str(c[1]) if strings.has(str(c[1])) else String(c[0])
		var name: String = PrefChoices.state(key, c[1]).name
		out.append([name if name != "" else label, c[1]])
	return out


## True when setting `key` carries a cost chip: a Graphics row or a monitor's.
static func _costed(key: String) -> bool:
	return key.begins_with("monitor_") or _rows(PREFS[0]).any(func(r): return r[0] == key)


## The Monitors section without a search: the monitors' layout on top, and of its `rows` (_rows) the one of the monitor
## picked there, then each unplugged monitor's with a choice (no box to pick it by). With one monitor, the greyed row.
func _fill_monitors(rows: Array) -> Array:
	var n := DisplayServer.get_screen_count()
	var ms: Array = rows.map(func(r): return Settings.monitor_of(r[0])).filter(func(m): return m >= 0 and m < n)
	if ms.is_empty():
		return rows
	if monitor_pick not in ms:
		monitor_pick = ms[0]
	_monitor_layout(_pref_list)
	return rows.filter(
		func(r):
			var m := Settings.monitor_of(r[0])
			return m == monitor_pick or m >= n
	)


## Group `g`'s rows: its own, the monitors' row as one row per monitor other than the game's, then each unplugged
## one with a choice ("monitor_<n>", monitor_window.gd plan); with one monitor the monitors' row itself, greyed with
## its why.
static func _rows(g: Array) -> Array:
	var out := []
	for row in g[1]:
		if row[0] != "monitor_views":
			out.append(row)
			continue
		var at := Array(_monitor_plan().rows)
		if at.is_empty():
			out.append(row)
		for m in at:
			out.append(["monitor_%d" % m, row[1], row[2]])
	return out


## The monitors' layout on top of the Monitors section (modern-iaf/docs/front-end.md, the operating systems' display
## settings and DCS's monitor setup): each monitor a box in its place and size on the desktop, its number and what it
## shows; the game's box marked Game. A click on another box (or Enter) picks it: its row shows under the layout. The
## boxes keep the desktop's left and right in Hebrew too.
func _monitor_layout(parent: Control) -> void:
	var n := DisplayServer.get_screen_count()
	var box := PanelContainer.new()
	box.name = "Monitors"
	box.add_theme_stylebox_override("panel", _row_box(false))
	parent.add_child(box)
	var area := Control.new()
	area.layout_direction = Control.LAYOUT_DIRECTION_LTR  # the desktop's arrangement, never mirrored
	area.custom_minimum_size = LAYOUT_SIZE
	box.add_child(area)
	var all := Rect2i(DisplayServer.screen_get_position(0), DisplayServer.screen_get_size(0))
	for i in n:
		all = all.merge(Rect2i(DisplayServer.screen_get_position(i), DisplayServer.screen_get_size(i)))
	var k := minf(LAYOUT_SIZE.x / all.size.x, LAYOUT_SIZE.y / all.size.y)
	var at := (LAYOUT_SIZE - Vector2(all.size) * k) / 2.0
	var main := DisplayServer.window_get_current_screen()
	for i in n:
		var r := Rect2(
			Vector2(DisplayServer.screen_get_position(i) - all.position) * k + at,
			Vector2(DisplayServer.screen_get_size(i)) * k
		)
		var b := Button.new()
		b.name = "Screen_%d" % i
		b.theme_type_variation = "Segment"
		b.toggle_mode = true
		var v: String = Settings.get("monitor_%d" % i)
		b.button_pressed = i == monitor_pick
		b.text = "%d\n%s" % [i + 1, s("monitor_game") if i == main else (s("off") if v == "off" else s("monitor_" + v))]
		b.position = r.position + Vector2(4, 4)
		b.size = r.size - Vector2(8, 8)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.clip_text = true
		area.add_child(b)
		if i == main:
			b.disabled = true
			b.focus_mode = Control.FOCUS_NONE
			continue
		b.pressed.connect(_pick_monitor.bind(i))
		_hover(b, "monitor_%d" % i)


## The choice `value` of row `key` focused (after the rows were made again).
func _grab_choice(key: String, value: Variant) -> void:
	var row: Node = _pref_list.find_child("Pref_" + key, true, false)
	if row != null:
		_grab(row.find_child("Choice_" + str(value), true, false))


## Monitor `m` picked in the layout: its row under the boxes, its box focused again.
func _pick_monitor(m: int) -> void:
	monitor_pick = m
	_fill_prefs()
	_grab.call_deferred(_pref_list.find_child("Screen_%d" % m, true, false))


## The monitors' plan for the rows (monitor_window.gd plan, the game's monitor now).
static func _monitor_plan() -> Dictionary:
	return MonitorWindow.flight_plan(DisplayServer.window_get_current_screen())


## The strings' key of setting `key`'s name and description: a monitor's row has the monitors' row's.
static func _string_key(key: String) -> String:
	return "monitor_views" if key.begins_with("monitor_") else key


## A row's name: the setting's, a monitor's "Monitor N" with its size while it is connected.
func _row_name(key: String) -> String:
	var m := Settings.monitor_of(key)
	if m < 0:
		return s(key)
	var name := s("monitor_n") % (m + 1)
	if m < DisplayServer.get_screen_count():
		var px := DisplayServer.screen_get_size(m)
		name += " (%d\u200e × \u200e%d)" % [px.x, px.y]  # the marks keep "1920 × 1080" left to right in Hebrew
	return name


## A joystick plugged in or out: the Devices section again, its Joystick row greyed or alive.
func _on_joy_connection(_device: int, _connected: bool) -> void:
	if page == "prefs" and pref_group == "devices":
		show_page.call_deferred("prefs")
	elif page == "joystick":
		show_page.call_deferred("joystick")  # a second device plugged in or out: its axes come and go


## Preferences → Devices → Keys and Joystick (modern-iaf/docs/front-end.md §9).
func _page_keys() -> void:
	KeysScreen.page(self)


func _page_joystick() -> void:
	JoystickScreen.page(self)


## Preferences → General → Show what is sent (telemetry-plan.md §4.3).
func _page_telemetry() -> void:
	TelemetryScreen.page(self)


## Preferences → General → Delete my data (telemetry-plan.md §4.4), after its question.
func _act_telemetry_delete() -> void:
	modal(s("telemetry_delete_q"), s("telemetry_delete_text"), s("delete"), IafTelemetry.delete_remote)


## Preferences → General → Privacy: the site's privacy page in the browser (telemetry-plan.md §7.1).
func _act_telemetry_privacy() -> void:
	Settings.open_outside(Settings.privacy_url())


## Preferences → General → Report a problem: the crash page's prefilled GitHub issue (front-end.md §11) in the browser,
## with nothing failed; the player writes what happened and sends it there.
func _act_report_problem() -> void:
	Settings.open_outside(report_url())


func report_url() -> String:
	var lines: Array[String] = []
	if Settings.timed_log != null:
		lines = Settings.timed_log.tail()
	return CrashPage.issue_link("", "", lines)


## A Secondary button that opens the privacy page (the first-run question, Show what is sent), named Privacy.
func privacy_button() -> Button:
	var b := _action(s("privacy"), "Secondary", _act_telemetry_privacy)
	b.name = "Privacy"
	b.tooltip_text = Settings.privacy_url()
	return b


## A footer's Back (Esc does the same: back()): the screens with a footer Back. No key cap (the user, 2026-11-16).
func back_button() -> Button:
	var b := _action(s("back"), "Secondary", back)
	b.name = "Back"
	return b


## The afterburner detent by the 1998 game's Devices rule (Joystick.detent_choice), then the row again.
func _set_detent(off_or_lever: int) -> void:
	_set_pref("throttle_detent", Joystick.detent_choice(off_or_lever >= 0))
	show_page("prefs")


func _set_pref(key: String, value: Variant) -> void:
	Settings.set(key, value)
	Settings.save()
	_after_change(key)
	if key in ["music_volume", "engine_volume", "sfx_volume", "speech_volume", "mute"]:
		SoundBuses.apply()
		Music.apply()
	if SAMPLES.has(key):
		play_sample(key)
	if key.begins_with("monitor_") and page == "prefs":
		# The rows and the layout again (an unplugged monitor set Off goes, a notice comes or goes, the boxes follow),
		# the choice picked focused.
		_fill_prefs.call_deferred()
		_grab_choice.call_deferred(key, value)
	if key == "language":
		# Every string switches at once: the screen again in the new language.
		show_page(page)


## A Sound slider moved: its sample at the new level (its bus' volume). A sample already playing keeps on and
## follows the slider; another slider's starts in its place.
func play_sample(key: String) -> void:
	if _sounds == null:
		_sounds = SoundTable.load_table()
	var spec: Array = SAMPLES[key]
	var clip = spec[0]
	var st: AudioStream = _sounds.stream_file(clip) if clip is String else _sounds.stream(_sounds.row(clip[0], clip[1]))
	if st == null:
		return
	if not is_instance_valid(_sample):
		_sample = AudioStreamPlayer.new()
		_sample.name = "Sample"
		add_child(_sample)
	if _sample.playing and _sample.stream == st:
		return
	_sample.stream = st
	_sample.bus = spec[1]
	_sample.play()


# --- Pilot ------------------------------------------------------------------------------------------------------------


## The Pilot screen (the Hangar → the pilot's name): the picture in a service ID photo's fixed 3:4 frame, the name,
## the nickname (the one every screen's top bar shows), the enemy's skill and the player's radio voice. The edits are a
## draft: Save stores them in the records (IafPilotLog) and opens the Hangar; Back leaves them, after a prompt when
## something changed.
func _page_pilot() -> void:
	var first := not creating and first_start()
	_header(["pilot"] if first else ["hangar", "pilot"])
	var v := _vbox(_body(), 30)
	if first:
		_title(v, s("first_pilot"), s("first_pilot_sub"))
	else:
		_title(v, s("new_pilot") if creating else s("pilot"), "")
	var h := _hbox(v, 72)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# The form in one column (the fields, the picture under them), the logbook beside it to the inline end. Narrower
	# than the logbook's first look (the user, 24 Nov 2026: "make the left side (name, nick etc) a bit smaller").
	var f := _vbox(h, 10)
	f.custom_minimum_size.x = FORM_W
	var col := VBoxContainer.new()  # added under the fields below: the picture, Choose picture as its bottom edge
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	# 165 × 220 (3:4): the fields, the enemy's skill and the radio voice above it fit the page's height at 1080.
	var fr := _picture_frame(col, Vector2(165, 220), draft_picture())
	fr.name = "Picture"
	# The picture (or its placeholder) opens the file picker as the button does.
	fr.mouse_filter = Control.MOUSE_FILTER_STOP
	fr.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	fr.tooltip_text = s("choose_picture")
	fr.gui_input.connect(_picture_click)
	if draft_picture() == null:
		# No picture: the initials as the name is typed, a head and shoulders before there is a name.
		var empty := TextureRect.new()
		empty.name = "Placeholder"
		empty.texture = Look.person_icon(251)
		empty.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		empty.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fr.add_child(empty)
		var ini := _label(fr, "", "Jet")
		ini.name = "Initials"
		ini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ini.add_theme_color_override("font_color", Look.MUTED)
		ini.add_theme_font_size_override("font_size", 87)  # the Jet size (127) scaled to the frame's width
		# Set here: the frame is not in the tree yet, so _show_initials (find_child) would not reach it.
		ini.text = initials(str(draft.name))
		empty.visible = ini.text == ""
	# Choose picture as the picture's bottom (the user, 24 Nov 2026: "choose pic button as the bottom of the pic").
	var pick := _button(col, s("choose_picture"), "Secondary", choose_picture)
	pick.name = "ChoosePicture"
	pick.size_flags_horizontal = Control.SIZE_FILL
	pick.custom_minimum_size.x = 0  # the picture's width, its text in the narrower padding below
	pick.add_theme_font_size_override("font_size", 17)  # within the 165 px picture
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box: StyleBox = _theme.get_stylebox(st, "Secondary").duplicate()
		box.content_margin_left = 10
		box.content_margin_right = 10
		pick.add_theme_stylebox_override(st, box)
	for field in ["name", "nickname"]:
		_label(f, s("pilot_" + field), "Strong").add_theme_font_size_override("font_size", 22)
		var e := LineEdit.new()
		e.name = "Field_" + field
		e.text = str(draft.get(field, ""))
		# A hint, never the name: the name in grey read as the field's own text, which no click could edit.
		e.placeholder_text = s("pilot_%s_hint" % field)
		e.max_length = 40
		e.custom_minimum_size = Vector2(FORM_W, 52)
		e.text_changed.connect(_edit.bind(field))
		e.gui_input.connect(_field_keys.bind(e))
		f.add_child(e)
		if _focus == null:
			_focus = e
		_spacer_px(f, 8)
	# The enemy's skill (docs/ai.md §17): three segments, the medium for a pilot who never picked.
	_label(f, s("enemy_skill"), "Strong").add_theme_font_size_override("font_size", 22)
	var seg := _hbox(f, -1)
	seg.name = "Skill"
	var g := ButtonGroup.new()
	for i in 3:
		var b := _segment(seg, s("skill_%d" % i), g, int(draft.get("skill", 1)) == i)
		b.name = "Skill_%d" % i
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): draft.skill = i)
	_spacer_px(f, 8)
	# The pilot's gender (modern-iaf/docs/sound.md §3.2): a man's or a woman's, a man's for a pilot who never picked. It
	# sets the player's own radio voice and how the Hebrew instructor addresses the pilot (and the cockpit's body, off:
	# sim_settings.gd pilot_body); the wingmen and the tanker's boom operator take the cast's other voices.
	_label(f, s("radio_voice"), "Strong").add_theme_font_size_override("font_size", 22)
	var vs := _hbox(f, -1)
	vs.name = "Voice"
	var vg := ButtonGroup.new()
	for i in 2:
		var b := _segment(vs, s("radio_voice_%d" % i), vg, int(draft.get("voice", 0)) == i)
		b.name = "Voice_%d" % i
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): draft.voice = i)
	_text(f, s("radio_voice_about"), "Muted")
	f.add_child(col)
	_logbook(h, creating or first)
	var save := _action(s("save"), "Primary", save_pilot)
	save.name = "Save"
	save.disabled = str(draft.name).strip_edges() == ""
	var actions := [save]
	if not first:  # the first pilot has no Back (a button made and never added leaks at exit)
		var back := _action(s("back"), "Secondary", pilot_back)
		back.name = "Back"
		actions.push_front(back)
	if not first and not creating:
		var reset := _action(s("reset_log"), "Secondary", reset_log)
		reset.name = "ResetLog"
		reset.disabled = sorties().is_empty()
		var del := _action(s("delete_profile"), "Secondary", delete_profile)
		del.name = "DeleteProfile"
		var other := _action(s("other_pilots"), "Secondary", pilot_back.bind("pilots"))
		other.name = "OtherPilots"
		actions = [reset, del, other] + actions
	_footer("", actions)
	# Tab: the fields, the skill, the radio voice, the picture, the Pilot log, More stats, the bottom bar, the crumb.
	var names := ["Field_name", "Field_nickname", "Skill_0", "Skill_1", "Skill_2", "Voice_0", "Voice_1"]
	names += ["ChoosePicture", "CombatMore"]
	var order := (names + ["pilot_log"]).map(func(n): return find_child(n, true, false))
	_chain((order + actions + [find_child("Crumb_hangar", true, false)]).filter(func(c): return c != null))


func _picture_click(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		choose_picture()


## The logbook beside the profile, a panel down to the bottom bar: per plane flown (most hours first) its flight time
## and flights, and per mission its passes and fails (IafPilotLog.logbook). A pilot being made (`new`) has none yet:
## the same panel with "No flights yet." and no Pilot log.
func _logbook(parent: Control, new := false) -> void:
	var panel := PanelContainer.new()
	panel.name = "Logbook"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", Look.box(Look.PANEL, Look.LINE, 1, 6, Vector2(28, 24)))
	parent.add_child(panel)
	var book := _vbox(panel, 10)
	var top := _hbox(book, 16)
	top.custom_minimum_size.y = 60
	var caption := _label(top, s("logbook"), "Strong")
	caption.add_theme_font_size_override("font_size", 25)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_spacer(top)
	if new:
		_rule(book, Look.LINE)
		_label(book, s("no_flights"), "Sub")
		return
	# The Pilot log (every flight, each opening its debrief): reached from here only.
	_button(top, s("pilot_log"), "Secondary", pilot_back.bind("log")).name = "pilot_log"
	var units := {}
	var list := Settings.load_json(Settings.converted(Settings.missions_folder().path_join("missionlist.json")))
	for id in list:
		units[id] = str(mission_by_name(str(list[id][0])).get("start", {}).get("unit", ""))
	var planes = JSON.parse_string(IafPilotLog.logbook(Settings.records_db(), Settings.pilot(), JSON.stringify(units)))
	if not planes is Array or planes.is_empty():
		_rule(book, Look.LINE)
		_label(book, s("no_flights"), "Sub")
		return
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	book.add_child(scroll)
	var pad := MarginContainer.new()  # the figures clear of the scroll bar
	pad.add_theme_constant_override("margin_left" if he() else "margin_right", 22)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(pad)
	var rows := _vbox(pad, 6)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CombatPage.logbook(self, top, rows)
	for pl in planes:
		_rule(rows, Look.LINE)
		var j := _jet(str(pl.plane))
		var head := _hbox(rows, 16)
		head.name = "Plane_" + str(pl.plane)
		var name := _label(head, full_name(j) if not j.is_empty() else str(pl.plane), "Strong")
		name.add_theme_font_size_override("font_size", 25)
		_spacer(head)
		var t := _label(head, clock(float(pl.time_s)), "Strong")
		t.text_direction = Control.TEXT_DIRECTION_LTR
		_label(head, s("flight_time"), "Muted")
		var counts := [
			counted("logbook_flights", int(pl.flights)),
			counted("logbook_passed", int(pl.passes)),
			counted("logbook_failed", int(pl.fails))
		]
		_label(rows, " · ".join(counts), "Muted")
		_course_box(rows, str(pl.plane))
		for m in pl.missions:
			var r := _hbox(rows, 12)
			var mm := mission_by_id(int(m.mission_id))
			var title := _label(r, title_of(mm) if not mm.is_empty() else str(m.mission), "Row")
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title.clip_text = true
			_chip(r, s("passes_n") % int(m.passes), true)
			_chip(r, s("fails_n") % int(m.fails), false)


## The logbook's training course box of jet `unit` (Approvals A135), once a lesson of it was flown: the phase the pilot
## is in (the first not yet passed) of all, the lessons passed of all with their bar, and the last lesson flown with
## its best grade and day.
func _course_box(rows: Control, unit: String) -> void:
	var phases: Array = course_book(unit).get("phases", [])
	var passed := 0
	var total := 0
	var at := phases.size()
	var last := []  # [date, "2.2", title, best]
	for i in phases.size():
		passed += int(phases[i].passed)
		total += int(phases[i].lessons_n)
		if at == phases.size() and int(phases[i].passed) < int(phases[i].lessons_n):
			at = i + 1
		for k in phases[i].lessons.size():
			var le: Dictionary = phases[i].lessons[k]
			if le.get("date") != null and (last.is_empty() or str(le.date) > str(last[0])):
				last = [str(le.date), "%d.%d" % [i + 1, k + 1], tr_label(le.title), str(le.best)]
	if last.is_empty():
		return
	var box := PanelContainer.new()
	box.name = "Course_" + unit
	box.add_theme_stylebox_override("panel", Look.box(Color(0, 0, 0, 0), Look.LINE, 1, 6, Vector2(16, 14)))
	rows.add_child(box)
	var tv := _vbox(box, 8)
	var th := _hbox(tv, 10)
	_label(th, s("course_box"), "Strong")
	_spacer(th)
	_label(th, s("course_line") % [at, phases.size(), passed, total], "Small")
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	bar.max_value = total
	bar.value = passed
	tv.add_child(bar)
	var line := _label(tv, s("course_last") % [last[1], last[2], grade_text(last[3]), day_text(last[0])], "Small")
	line.name = "CourseLast"


## A field typed in: the draft, the initials in the empty picture, and Save only with a name.
func _edit(t: String, field: String) -> void:
	draft[field] = t
	_show_initials()
	var save: Button = find_child("Save", true, false)
	if save != null:
		save.disabled = str(draft.name).strip_edges() == ""


## The empty picture: the draft name's initials, else the head and shoulders.
func _show_initials() -> void:
	var ini: Label = find_child("Initials", true, false)
	if ini == null:
		return
	ini.text = initials(str(draft.name))
	(find_child("Placeholder", true, false) as Control).visible = ini.text == ""


## Up / Down (ui_up / ui_down, the gamepad's too) move between Name and Nickname, from Nickname down to the skill
## picked, and from Name up to the Hangar crumb (a gamepad has no Tab; a LineEdit keeps the arrows otherwise).
func _field_keys(event: InputEvent, e: LineEdit) -> void:
	var to: Control = null
	if event.is_action_pressed("ui_down"):
		to = find_child("Field_nickname" if e.name == "Field_name" else "Skill_%d" % int(draft.skill), true, false)
	elif event.is_action_pressed("ui_up"):
		to = find_child("Field_name" if e.name == "Field_nickname" else "Crumb_hangar", true, false)
	if to == null:
		return
	e.accept_event()
	if not (to is Button and to.disabled):
		to.grab_focus()


## True when the draft differs from the stored profile (a new pilot's: empty).
func pilot_changed() -> bool:
	var was := {} if creating else profile()
	for k in ["name", "nickname"]:
		if str(draft.get(k, "")).strip_edges() != str(was.get(k, "")):
			return true
	if int(draft.get("voice", 0)) != int(was.get("voice", 0)):
		return true
	return str(draft.get("picture", "")) != "" or int(draft.get("skill", 1)) != int(was.get("skill", 1))


## Save: the draft into the records, then the Hangar.
func save_pilot() -> void:
	if str(draft.name).strip_edges() == "":
		return
	var db := Settings.records_db()
	if creating:
		var id: int = IafPilotLog.add_pilot(db, str(draft.name).strip_edges(), str(draft.nickname).strip_edges())
		if id <= 0:
			return
		use_pilot(id)
	else:
		IafPilotLog.set_pilot(db, Settings.pilot(), str(draft.name).strip_edges(), str(draft.nickname).strip_edges())
	if draft.picture != "":
		_pictures.erase(IafPilotLog.set_picture(db, Settings.pilot(), draft.picture))
	IafPilotLog.set_skill(db, Settings.pilot(), int(draft.get("skill", 1)))
	IafPilotLog.set_voice(db, Settings.pilot(), int(draft.get("voice", 0)))
	show_page("hangar")


## Reset: the pilot's flights and debriefs deleted after a warning and a second confirm (the profile stays).
func reset_log() -> void:
	var sure := func(): modal(s("reset_sure_title"), s("reset_sure_text"), s("reset"), _reset_now)
	modal(s("reset_title"), s("reset_text") % pilot_name(), s("reset"), sure)


func _reset_now() -> void:
	IafPilotLog.reset(Settings.records_db(), Settings.pilot())
	show_page(page)


## Delete profile: the pilot with its flights, debriefs and picture deleted after a warning and a second confirm; then
## the pilot list, or Create your pilot when no other pilot is left.
func delete_profile() -> void:
	var sure := func(): modal(s("delete_sure_title"), s("delete_sure_text"), s("delete"), _delete_now)
	modal(s("delete_title"), s("delete_text") % pilot_name(), s("delete"), sure)


func _delete_now() -> void:
	var db := Settings.records_db()
	if not IafPilotLog.delete_pilot(db, Settings.pilot()):
		return
	_pictures.erase(str(profile().get("picture", "")))
	draft = {"name": "", "nickname": "", "picture": "", "skill": 1, "voice": 0}
	var others = JSON.parse_string(IafPilotLog.pilots(db))
	show_page("pilots" if others is Array and not others.is_empty() else "pilot")


## A breadcrumb: its screen; from the Pilot screen through Back's discard prompt.
func _crumb(to: String) -> void:
	if flight != null and to == "pause":
		flight._apply_preferences()  # leaving the Settings over a flight, as Esc does (back)
		show_page(to)
	elif page == "pilot":
		pilot_back(to)
	else:
		show_page(to)


## Back (and Esc): the Hangar (a new pilot: the pilot list), or screen `to`, after a prompt to discard the changes when
## there are any.
func pilot_back(to := "") -> void:
	if not creating and first_start():
		return  # the first start: Save is the way on
	if to == "":
		to = "pilots" if creating else "hangar"
	if pilot_changed():
		modal(s("discard_title"), s("discard_text"), s("discard"), show_page.bind(to), s("keep_editing"))
	else:
		show_page(to)


## The pilot list (the Pilot screen's Change pilot): every pilot with a name, the active one marked; a click makes
## that pilot the active one (Settings.pilot_id, kept in settings.cfg) and opens the Hangar. New pilot opens an empty
## Pilot screen.
func _page_pilots() -> void:
	_header(["hangar", "pilot", "pilots"])
	var v := _vbox(_body(), 26)
	_title(v, s("pilots"), "")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := _vbox(scroll, 0)
	list.name = "Pilots"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var all = JSON.parse_string(IafPilotLog.pilots(Settings.records_db()))
	for p in all if all is Array else []:
		var b := Button.new()
		b.name = "Pilot_%d" % int(p.id)
		b.theme_type_variation = "Menu"
		b.pressed.connect(use_pilot.bind(int(p.id), true))
		list.add_child(b)
		var row := _hbox(_margin(b, 20, 10), 24)
		row.get_parent().set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var tex := _texture(str(p.picture))
		var fr := _picture_frame(row, Vector2(48, 64), tex)
		if tex == null:
			var ini := _label(fr, initials(str(p.name)), "Avatar")
			ini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			ini.add_theme_color_override("font_color", Look.MUTED)
		var names := _vbox(row, 0)
		names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(names, str(p.nickname) if str(p.nickname) != "" else str(p.name), "Row")
		if str(p.nickname) != "":
			_label(names, str(p.name), "Muted")
		if int(p.id) == Settings.pilot():
			_chip(row, s("current"), true)
			_focus = b
		for c in b.find_children("*", "Control", true, false):
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.custom_minimum_size.y = row.get_parent().get_combined_minimum_size().y
		_rule(list, Look.LINE)
	var back := _action(s("back"), "Secondary", show_page.bind("pilot"))
	back.name = "Back"
	var add := _action(s("new_pilot"), "Primary", new_pilot)
	add.name = "NewPilot"
	_footer("", [back, add])


## The pilot `id` as the active one, kept in the settings; `home`: then the Hangar.
func use_pilot(id: int, home := false) -> void:
	Settings.pilot_id = id
	Settings.save()
	if home:
		show_page("hangar")


## True when the active pilot has no profile yet (no name stored) and no sample pilot is set: the first start.
func first_start() -> bool:
	return Settings.pilot_name == "" and str(profile().get("name", "")) == ""


## New pilot: the Pilot screen, empty, making a pilot on Save.
func new_pilot() -> void:
	creating = true
	show_page("pilot")


## Choose a picture: the system's file dialog where there is one (FileExport.dialog).
func choose_picture() -> void:
	var d := FileExport.dialog(self, false, "*.png, *.jpg, *.jpeg, *.webp ; " + s("pictures"), "", set_picture)
	d.name = "PictureDialog"


## The file at `path` as the draft's picture (copied beside the records on Save), then the screen again. False when
## it is no picture.
func set_picture(path: String) -> bool:
	if path.get_extension().to_lower() not in ["png", "jpg", "jpeg", "webp"] or Image.load_from_file(path) == null:
		return false
	draft.picture = path
	_pictures.erase(path)
	show_page(page)
	return true


## The draft's picture: the one just chosen, else the stored one; null without one.
func draft_picture() -> Texture2D:
	return _texture(str(draft.get("picture", ""))) if str(draft.get("picture", "")) != "" else picture()


## A modal over the screen: `title`, `text`, a button that closes it (Cancel, or `no`; focused, also Esc) and the
## button `ok` that closes it and runs `on_ok`.
func modal(title: String, text: String, ok: String, on_ok: Callable, no := "") -> void:
	var dim := ColorRect.new()
	dim.name = "Modal"
	dim.color = Color(Look.BG, 0.8)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var v := _vbox(_margin(panel, 48, 40), 22)
	_label(v, title, "H2")
	if text != "":
		_text(v, text, "Row")
	var h := _hbox(v, 20)
	_spacer(h)
	var cancel := _button(h, no if no != "" else s("cancel"), "Secondary", close_modal)
	cancel.name = "ModalCancel"
	var go := _button(
		h,
		ok,
		"Primary",
		func():
			close_modal()
			on_ok.call()
	)
	go.name = "ModalOk"
	_grab.call_deferred(cancel)


## The first-run question (telemetry-plan.md §4.1; approved A174, one panel): Usage data and Crash reports, each Send
## or Don't send, over the screen; Done once both are answered. Setup's first page asks the same (setup/wizard.gd).
func consent_modal() -> void:
	var dim := ColorRect.new()
	dim.name = "Modal"
	dim.color = Color(Look.BG, 0.8)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1000, 0)
	center.add_child(panel)
	var v := _vbox(_margin(panel, 48, 40), 18)
	_label(v, s("telemetry_title") % str(setup_strings.get("name", "")), "H2")
	for g in ["usage", "crash"]:
		_text(v, s("telemetry_q_" + g), "Row")
		var seg := _hbox(v, -1)
		seg.name = "Consent_" + g
		var group := ButtonGroup.new()
		for c in ["send", "dont"]:
			var b := _segment(seg, s("telemetry_" + c), group, Settings.get("telemetry_" + g) == c)
			b.name = "Choice_" + c
			b.pressed.connect(
				func():
					Settings.set("telemetry_" + g, c)
					dim.find_child("ModalOk", true, false).disabled = not Settings.telemetry_answered()
			)
		_spacer(seg)
	_text(v, s("telemetry_change"), "Muted")
	var h := _hbox(v, 20)
	h.add_child(privacy_button())
	_spacer(h)
	var done := _button(h, s("telemetry_done"), "Primary", close_modal)
	done.name = "ModalOk"
	done.disabled = not Settings.telemetry_answered()
	_grab.call_deferred(v.find_child("Choice_send", true, false))


## Closes the modal (Cancel, Esc); false when none is open.
func close_modal() -> bool:
	var m := get_node_or_null("Modal")
	if m == null:
		return false
	remove_child(m)
	m.queue_free()
	return true


## The pilot's profile ({name, nickname, picture}; empty strings before the Pilot screen).
func profile() -> Dictionary:
	if _profile == null:
		var d = JSON.parse_string(IafPilotLog.pilot(Settings.records_db(), Settings.pilot()))
		_profile = d if d is Dictionary else {}
	return _profile


## The pilot's picture, null without one.
func picture() -> Texture2D:
	return _texture(str(profile().get("picture", "")))


## The picture file at `path` as a texture (read once), null for "" or a file that is no picture.
func _texture(path: String) -> Texture2D:
	if path == "":
		return null
	if not _pictures.has(path):
		_pictures[path] = Img.load_texture(path)
	return _pictures[path]


## A service ID photo's frame of `size` (3:4): the picture cropped to fill it, square corners, a thin edge.
func _picture_frame(parent: Node, size: Vector2, tex: Texture2D) -> PanelContainer:
	var fr := PanelContainer.new()
	fr.add_theme_stylebox_override("panel", Look.box(Look.PANEL, Look.EDGE, 1, 0, Vector2(2, 2)))
	fr.custom_minimum_size = size
	fr.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	parent.add_child(fr)
	if tex != null:
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.clip_contents = true
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fr.add_child(r)
	return fr


# --- Debrief ----------------------------------------------------------------------------------------------------------


## Opens the debrief record of sortie `id` (the records database, training.md §4); false when it has none.
func open_debrief(id: int) -> bool:
	var j := String(IafPilotLog.debrief(Settings.records_db(), id))
	var d = JSON.parse_string(j) if j != "" else null  # "": no record of that sortie
	if not d is Dictionary or not d.has("items"):
		return false
	record = d
	record_sortie = id
	show_page("debrief")
	return true


## More stats (combat_page.gd): the combat logbook in full, of every flight or of the debrief's.
func _page_combat() -> void:
	CombatPage.page(self)


## The debrief (debrief_page.gd): the record's mission as flown, in the record's jet (its `plane`; a record from
## before it: the mission's own), its section picked for the crumbs.
func _page_debrief() -> void:
	var m := mission_by_name(str(record.get("mission", "")))
	var j := jet_of(m)
	var cat := str(m.get("category", ""))
	var sec: Array = SECTIONS.filter(func(x): return x[1] != "" and x[1] == cat)
	if not sec.is_empty():
		section = sec[0][0]
	if not lesson_of(m).is_empty():
		_header(["hangar", [full_name(j), "missions"], [s("sec_training"), "phases"], "debrief"])
	else:
		_header(["hangar", [full_name(j), "missions"], [s("sec_" + section), "section"], "debrief"])
	DebriefPage.build(self, m)


## Back to missions: the list of the flown mission's section (its category) with the jet flown picked.
func back_to_missions(m: Dictionary) -> void:
	_to_section(m)
	if section == "campaign":
		# The prologue's debrief: back to the Campaign screen; a day's: to the day's results (campaign-plan.md §11.5).
		show_page("campaign_results" if int(m.get("menu_id", 0)) == Settings.CAMPAIGN_MENU_ID else "campaign")
		return
	var lo := lesson_of(m)
	if not lo.is_empty():
		phase_i = int(lo.phase)  # a lesson's: its phase's lessons
		show_page("lessons")
		return
	show_page("section")


## Fly again: the flown mission's briefing in the jet flown, Fly focused.
func fly_again(m: Dictionary) -> void:
	_to_section(m)
	if not lesson_of(m).is_empty():
		missions = [m]  # a lesson's briefing (open_lesson)
		open_mission(0)
	else:
		open_mission(maxi(_index_of(int(m.get("menu_id", 0))), 0))
	_focus = find_child("Fly", true, false)
	if _focus != null:
		_grab.call_deferred(_focus)


## Next mission: the briefing of the mission after `m` in its section (next_of).
func next_mission(m: Dictionary) -> void:
	var id := next_of(m)
	_to_section(m)
	if not lesson_of(m).is_empty():
		missions = [mission_by_id(id)]  # the next lesson's briefing
		open_mission(0)
		return
	open_mission(maxi(_index_of(id), 0))


## The menu id of the mission after `m` in its section's order for its jet (MissionList.next_in), 0 after the last one.
func next_of(m: Dictionary) -> int:
	if m.is_empty():
		return 0
	var lo := lesson_of(m)
	if not lo.is_empty():
		# A lesson's: the course's next lesson with a mission in this jet (0 after the last).
		var after := false
		for ph in course_book(str(m.get("start", {}).get("unit", ""))).get("phases", []):
			for le in ph.lessons:
				var nm := mission_by_name(str(le.get("mission", ""))) if after and le.get("mission") != null else {}
				if not nm.is_empty():
					return int(nm.menu_id)
				after = after or le.get("mission") == str(m.get("id", ""))
		return 0
	var unit := str(m.get("start", {}).get("unit", ""))
	var ids := section_missions(str(m.get("category", "")), unit).map(func(x): return int(x.menu_id))
	return MissionList.next_in(ids, int(m.get("menu_id", 0)))


## The jet `m` was flown in picked (the Hangar's) and its section open, the list loaded.
func _to_section(m: Dictionary) -> void:
	var j := jet_of(m)
	if not j.is_empty() and j.unit != Settings.sim_jet:
		_pick_jet_quiet(j)
	for sec in SECTIONS:
		if sec[1] != "" and sec[1] == str(m.get("category", "")):
			section = sec[0]
	missions = section_missions(section)


## The index of menu id `id` in the section's list, -1 without it.
func _index_of(id: int) -> int:
	return missions.map(func(x): return int(x.menu_id)).find(id)


func _pick_jet_quiet(j: Dictionary) -> void:
	Settings.sim_jet = j.unit
	Settings.set_jet(j.airframe)
	Settings.save()


## The day of a record's date ("2026-11-02T08:14…"): "2 Nov 2026" (Hebrew "2 בנובמבר 2026"), "" without one.
func day_text(date: String, long := false) -> String:
	var day := date.get_slice("T", 0).split("-")
	if day.size() != 3:
		return ""
	var months: Array = strings.get("months_long" if long else "months", [])
	if months.is_empty():
		return "%d.%d.%s" % [int(day[2]), int(day[1]), day[0]]
	return "%d %s %s" % [int(day[2]), months[int(day[1]) - 1], day[0]]


# --- Pilot log --------------------------------------------------------------------------------------------------------


func _page_log() -> void:
	_header(["hangar", "pilot", "pilot_log"])
	var v := _vbox(_body(), 26)
	_title(v, s("pilot_log"), "")
	var att := sorties()
	var back := back_button()
	_footer("", [back])
	if att.is_empty():
		_label(v, s("no_flights"), "Sub")
		_focus = back
		return
	# The filters: a jet, a mission (those flown; with a jet picked, its own), each "All" first.
	var jets := [""]
	var ids := [-1]
	var unit_of := {}  # a sortie's mission id -> its jet's unit
	for a in att:
		var unit := str(jet_of(mission_by_id(int(a.mission_id))).get("unit", ""))
		unit_of[int(a.mission_id)] = unit
		if unit != "" and unit not in jets:
			jets.append(unit)
	# A filter kept from another pilot's log (or a mission of another jet): every one again.
	if log_jet not in jets:
		log_jet = ""
	for id in unit_of:
		if log_jet == "" or unit_of[id] == log_jet:
			ids.append(id)
	if log_mission not in ids:
		log_mission = -1
	var bar := _hbox(v, 20)
	bar.name = "Filters"
	var by_jet := _filter(bar, "FilterJet", jets.map(func(u): return s("all_jets") if u == "" else full_name(_jet(u))))
	by_jet.select(maxi(jets.find(log_jet), 0))
	by_jet.item_selected.connect(func(i): _log_filter(jets[i], log_mission))
	var by_mission := _filter(
		bar, "FilterMission", ids.map(func(id): return s("all_missions") if id < 0 else mission_title(id))
	)
	by_mission.select(maxi(ids.find(log_mission), 0))
	by_mission.item_selected.connect(func(i): _log_filter(log_jet, ids[i]))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := _vbox(scroll, 0)
	list.name = "Log"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_row(list, [s("date"), s("mission"), s("plane_flown")], -1, null)
	for i in range(att.size() - 1, -1, -1):
		var a: Dictionary = att[i]
		var m := mission_by_id(int(a.mission_id))
		var j := jet_of(m)
		if (
			(log_jet != "" and str(j.get("unit", "")) != log_jet)
			or (log_mission >= 0 and int(a.mission_id) != log_mission)
		):
			continue
		var cells := [
			"%s · %s" % [day_text(str(a.date)), str(a.date).get_slice("T", 1).left(5)],
			title_of(m) if not m.is_empty() else str(a.mission_id),
			full_name(j),
		]
		var b := _log_row(list, cells, int(a.result), a)
		b.name = "Sortie_%d" % int(a.id)
		if _focus == null:
			_focus = b


## A pilot log filter: a dropdown of `items` named `n`.
func _filter(parent: Control, n: String, items: Array) -> OptionButton:
	var o := OptionButton.new()
	o.name = n
	o.custom_minimum_size = Vector2(360, 52)
	for x in items:
		o.add_item(x)
	parent.add_child(o)
	return o


## The log again with filter jet `unit` and mission `id`, the dropdown just used still focused.
func _log_filter(unit: String, id: int) -> void:
	var used := "FilterJet" if unit != log_jet else "FilterMission"
	log_jet = unit
	log_mission = id
	show_page("log")
	_grab.call_deferred(find_child(used, true, false))


## The jet of unit id `unit` (JETS), {} when none.
func _jet(unit: String) -> Dictionary:
	for j in JETS:
		if j.unit == unit:
			return j
	return {}


func _log_row(list: Control, cells: Array, result: int, a) -> Control:
	var row: Control
	if a == null:
		row = _margin(list, 20, 8)
	else:
		var b := Button.new()
		b.theme_type_variation = "Menu"
		b.custom_minimum_size.y = 58
		var id := int(a.id)
		b.disabled = not a.has_debrief
		b.pressed.connect(func(): open_debrief(id))
		list.add_child(b)
		row = _margin(b, 20, 8)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var h := _hbox(row, 30)
	for i in cells.size():
		var l := _label(h, cells[i], "Muted" if a == null else "Row")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_stretch_ratio = [1.0, 1.3, 0.9][i]
	# The result column: a box, so its label or chip sits at the column's inline start in both directions.
	var last := _hbox(h, 0)
	last.custom_minimum_size.x = 140
	if a == null:
		_label(last, s("result"), "Muted")
	else:
		_chip(last, s("pass" if result == 1 else "fail"), result == 1)
	for c in row.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule(list, Look.LINE)
	return row.get_parent() if a != null else row


# --- Attributions -----------------------------------------------------------------------------------------------------


func _page_credits() -> void:
	_header(["hangar", "credits"])
	var v := _vbox(_body(), 24)
	_title(v, s("credits"), s("version") % Settings.version())  # docs/release.md
	var scroll := ScrollContainer.new()
	scroll.name = "Credits"
	scroll.focus_mode = Control.FOCUS_ALL
	scroll.theme_type_variation = "ListScroll"  # the focus ring (look.gd), as a row's
	scroll.draw_focus_border = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_focus = scroll
	# The arrows (the gamepad's pad) and Page Up / Down scroll it, as the briefing's card; at its end Down reaches Back.
	scroll.gui_input.connect(func(e: InputEvent): BriefingPage._scroll_keys(scroll, e))
	var back := back_button()
	_footer("", [back])
	_chain([scroll, back])
	_nb(scroll, {"bottom": back})
	_nb(back, {"top": scroll})
	var list := _vbox(scroll, 18)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in Wizard.credits():
		var box := _vbox(list, 4)
		var head := _hbox(box, 16)
		var name := _label(head, c.name, "Strong")
		name.text_direction = Control.TEXT_DIRECTION_LTR
		_label(head, str(setup_strings.get(c.use, "")), "Muted")
		for line in c.lines:
			# The licence lines stay as their licences word them: English, left to right.
			var l := _text(box, line, "Small")
			l.text_direction = Control.TEXT_DIRECTION_LTR
		_rule(list, Look.LINE)


# --- Manuals ----------------------------------------------------------------------------------------------------------


## The manuals (modern-iaf/docs/manuals.md): [[id, the PDF's path on the disk], ...] of
## modern-iaf/manuals/manuals.json, the PDFs the build keeps under modern-iaf/manuals/pdf/ of a source checkout.
## A manual's edition in the game's language (`of`: its manual, `lang`) takes that manual's row: in Hebrew the game
## manual's row opens the Hebrew PDF; the jets' manuals are English in both.
static func manuals() -> Array:
	var dir := Settings.disk_path("res://manuals")
	var list: Dictionary = Settings.load_json(dir.path_join("manuals.json")).get("manuals", {})
	var out := []
	for id in list:
		if list[id].has("of"):
			continue
		var file := str(list[id].file)
		for e in list.values():
			if e.get("of", "") == id and e.get("lang", "") == Settings.language:
				file = str(e.file)
		out.append([id, dir.path_join("pdf").path_join(file)])
	return out


## The list of the manuals; a row opens its PDF in the system's viewer.
func _page_manuals() -> void:
	_header(["hangar", "manuals"])
	var v := _vbox(_body(), 24)
	_title(v, s("manuals"), s("manuals_sub"))  # in Hebrew: which of them is in Hebrew
	var rows := []
	for m in manuals():
		var of: Array = JETS.filter(func(j): return j.unit == m[0])
		var t: String = full_name(of[0]) if not of.is_empty() else str(setup_strings.get("name", ""))
		var b := _button(v, t, "Secondary", func(): Settings.open_outside(m[1]))
		b.name = "Manual_" + str(m[0])
		b.disabled = not FileAccess.file_exists(m[1])
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.custom_minimum_size.x = 520
		rows.append(b)
	var back := back_button()
	_footer("", [back])
	_chain(rows + [back])
	_focus = rows[0] if not rows.is_empty() else back


# --- Over a flight: the pause menu ------------------------------------------------------------------------------------


func _page_pause() -> void:
	# Centred by a container, so it stays centred whatever its labels and the view measure (a preset's offsets are
	# fixed at the size it had then).
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "Pause"
	center.add_child(panel)
	panel.custom_minimum_size = Vector2(560, 0)
	var v := _vbox(_margin(panel, 48, 40), 22)
	_mark(v, MARK_H)
	_label(v, s("paused"), "H2")
	# What is flown: the mission and the jet.
	var id = flight.get("mission_id")
	if id != null:
		var what := _text(v, "%s · %s" % [mission_title(int(id)), full_name(jet())], "Muted")
		what.name = "Flying"
		what.custom_minimum_size.x = 464
	var go := _button(v, s("resume"), "Primary", func(): flight.close_front_end())
	go.name = "Resume"
	_focus = go
	var prefs := _button(v, s("preferences"), "Secondary", func(): show_page("prefs"))
	prefs.name = "PausePrefs"
	_gear(prefs)
	var end := _button(v, s("end_flight"), "Secondary", func(): flight._end_flight(true))
	end.name = "EndFlight"
	var q := _button(v, s("quit_desktop"), "Secondary", func(): modal(s("quit_q"), "", s("quit"), Settings.quit))
	q.name = "QuitDesktop"


## A training mission accomplished (training.md §9): the flight paused under the pause menu's panel, Continue the
## flight (Esc too: back()) or Debrief (the flight ends into its debrief, as End the flight does).
func _page_accomplished() -> void:
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.name = "Accomplished"
	center.add_child(panel)
	panel.custom_minimum_size = Vector2(560, 0)
	var v := _vbox(_margin(panel, 48, 40), 22)
	_mark(v, MARK_H)
	_label(v, s("fl_complete"), "H2")
	_text(v, s("fl_kept"), "Muted").custom_minimum_size.x = 464
	var go := _button(v, s("resume"), "Primary", func(): flight.close_front_end())
	go.name = "Continue"
	_focus = go
	_button(v, s("debrief"), "Secondary", func(): flight._end_flight(true)).name = "Debrief"


# --- keys -------------------------------------------------------------------------------------------------------------


## Esc: a picked slot left as it was, a modal closed, else the screen before (back).
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		return
	get_viewport().set_input_as_handled()
	if close_modal():
		return
	var lo_screen := get_node_or_null("Loadout")
	if lo_screen != null and lo_screen.escape():
		return
	back()


## Esc: the screen before this one; over a flight, back to the flight (the Preferences apply then).
func back() -> void:
	if flight != null:
		if page in ["keys", "joystick"]:
			show_page("prefs")
		elif page == "prefs" and screen != "pref":
			flight._apply_preferences()
			show_page("pause")
		else:
			flight.close_front_end()
		return
	if page == "pilot":
		pilot_back()
		return
	if page == "hangar":
		modal(s("quit_q"), "", s("quit"), func(): Settings.quit())
		return
	if page == "combat":
		show_page(combat_from)
		return
	if page == "debrief":
		var bm := find_child("BackMissions", true, false)
		if bm != null:
			bm.pressed.emit()  # the section's list in the jet flown, as the button
			return
	var to: String = mission_back() if page == "mission" else BACK.get(page, "")
	if to != "":
		show_page(to)


# --- data -------------------------------------------------------------------------------------------------------------


## A section's missions (their `category`; "" none) for jet `unit` ("" the Hangar's): the compiled list (iaf-sim
## missions) read from their readable files (res://data/missions), those that jet flies (`start.unit`; the user, 15 Nov:
## "show only the same plane missions"), by menu id. The list numbers them 1, 2 … in this order.
func section_missions(category: String, unit := "") -> Array:
	if unit == "":
		unit = Settings.sim_jet
	if category == "":
		return []
	# Kept until setup writes the list again: reading every mission took 30-76 ms, several times a page.
	var file := Settings.converted(Settings.missions_folder().path_join("missionlist.json"))
	var key := [file, category, unit, FileAccess.get_modified_time(file)]
	if _sections.has(key):
		return _sections[key].duplicate(true)  # a flight changes its mission (fly_free)
	var list := Settings.load_json(file)
	var out := []
	for id in list:
		var m := Settings.load_json("res://data/missions/%s.json" % str(list[id][0]))
		# A course lesson's mission is the lesson list's (_page_lessons), in no section.
		if (
			str(m.get("category", "")) == category
			and str(m.get("start", {}).get("unit", "")) == unit
			and not m.has("lesson")
		):
			out.append(into_wind(m))
	out.sort_custom(func(a, b): return int(a.menu_id) < int(b.menu_id))
	_sections[key] = out
	return out.duplicate(true)


static var _sections := {}  # section_missions()'s lists


## Mission `m` with its `runway` the one the tower flies in its wind (IafBriefing.runway_in_use: the other end with
## the wind behind it, docs/autopilot.md §2.4), so every screen names the runway the tower names.
static func into_wind(m: Dictionary) -> Dictionary:
	if m.get("runway") is String and float(m.get("wind_kt", 0)) > 0.0:
		var base := str(m.get("start", {}).get("base", ""))
		var a := Settings.disk_path("res://data/airbases")
		m.runway = IafBriefing.runway_in_use(a, base, m.runway, float(m.wind_kt), float(m.get("wind_from", 0)))
	return m


## How many of `list` the pilot passed (their last result).
func passed_count(list: Array) -> int:
	return list.filter(func(m): return status(m) == 1).size()


func mission_by_name(name: String) -> Dictionary:
	return into_wind(Settings.load_json(Settings.readable_mission(name))) if name.is_valid_filename() else {}


func mission_by_id(id: int) -> Dictionary:
	if id == Settings.CAMPAIGN_MENU_ID:
		return CampaignPage.day_mission(self)  # a campaign day's (every day the one menu id)
	var list := Settings.load_json(Settings.converted(Settings.missions_folder().path_join("missionlist.json")))
	return mission_by_name(str(list[str(id)][0])) if list.has(str(id)) else {}


func mission_title(id: int) -> String:
	var m := mission_by_id(id)
	return title_of(m) if not m.is_empty() else str(id)


func title_of(m: Dictionary) -> String:
	var t: Dictionary = m.get("title", {})
	return str(t.get("he" if he() else "en", t.get("en", "")))


static func kind(m: Dictionary) -> String:
	return str(m.get("training", {}).get("kind", "startup"))


static func jet_of(m: Dictionary) -> Dictionary:
	var unit := str(m.get("start", {}).get("unit", ""))
	for j in JETS:
		if j.unit == unit:
			return j
	return {}


## The pilot's sorties, oldest first (IafPilotLog.sorties: {id, mission_id, mission, date, result, elapsed_s,
## has_debrief}).
func sorties() -> Array:
	if _sorties == null:
		var a = JSON.parse_string(IafPilotLog.sorties(Settings.records_db(), Settings.pilot()))
		_sorties = a if a is Array else []
	return _sorties


## The pilot log's summary (IafPilotLog.summary: flights, flight_time_s, last, missions by menu id).
func summary() -> Dictionary:
	if _summary == null:
		var d = JSON.parse_string(IafPilotLog.summary(Settings.records_db(), Settings.pilot()))
		_summary = d if d is Dictionary else {}
	return _summary


func _grab(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree():
		c.grab_focus()


## The mission's last result: 1 pass, 0 fail, -1 not flown.
func status(m: Dictionary) -> int:
	return int(summary().get("missions", {}).get(str(int(m.menu_id)), {}).get("status", -1))


## The shortest passing flight of the mission, s (0 = none).
func best_time(m: Dictionary) -> float:
	return float(summary().get("missions", {}).get(str(int(m.menu_id)), {}).get("best_s", 0.0))


## The pilot's name as every screen shows it: the nickname, else the name (the Pilot screen), else the computer's user
## name (Settings.pilot_name when set: the pictures' sample pilot).
func pilot_name() -> String:
	if Settings.pilot_name != "":
		return Settings.pilot_name
	for k in ["nickname", "name"]:
		if str(profile().get(k, "")) != "":
			return str(profile()[k])
	var user := OS.get_environment("USER")
	if user == "":
		user = OS.get_environment("USERNAME")
	return user.capitalize() if user != "" else "Pilot"


static func initials(name: String) -> String:
	var out := ""
	for w in name.split(" ", false):
		out += w.left(1).to_upper()
	return out.left(2)


## m:ss (h:mm:ss past an hour).
static func clock(sec: float) -> String:
	var t := int(sec)
	if t >= 3600:
		return "%d:%02d:%02d" % [t / 3600, t % 3600 / 60, t % 60]
	return "%d:%02d" % [t / 60, t % 60]


# --- building blocks --------------------------------------------------------------------------------------------------


func _label(parent: Node, t: String, kind_name := "") -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = kind_name
	parent.add_child(l)
	return l


func _text(parent: Node, t: String, kind_name := "") -> Label:
	var l := _label(parent, t, kind_name)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## A screen's title and the line under it; `gear` > 0: the Settings' gear that size before the title.
func _title(parent: Node, title: String, sub: String, gear := 0) -> void:
	var v := _vbox(parent, 2)
	if gear > 0:
		var h := _hbox(v, 18)
		var g := TextureRect.new()
		g.name = "Gear"
		g.texture = Look.gear_icon(gear)
		g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		g.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		g.custom_minimum_size = Vector2(gear, gear)
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(g)
		_label(h, title, "H1")
	else:
		_label(v, title, "H1")
	if sub != "":
		_label(v, sub, "Sub")


## The side list of a long page (Keys, Joystick): a tab's click scrolls `scroll` to its part (`heads`, children of the
## scrolled list), and the tab of the part at the pane's top follows the scroll (the last one at the bottom). The tab
## clicked stays on while its own scroll runs, even when the page's end stops it short of the top.
func spy(scroll: ScrollContainer, tabs: Array, heads: Array) -> void:
	var held := [null]
	for i in tabs.size():
		tabs[i].pressed.connect(
			func():
				held[0] = tabs[i]
				tabs[i].button_pressed = true
				scroll.scroll_vertical = int(heads[i].position.y)
				held[0] = null
		)
	var bar := scroll.get_v_scroll_bar()
	bar.value_changed.connect(
		func(v: float):
			if held[0] != null:
				return
			var on := 0
			for i in heads.size():
				if heads[i].position.y <= v + 8:
					on = i
			if v >= bar.max_value - bar.page - 1 and v > 0:
				on = heads.size() - 1
			tabs[on].button_pressed = true
			if tabs.has(scroll.get_viewport().gui_get_focus_owner()):
				tabs[on].grab_focus()  # the focus box on the lit tab, not on another
	)


func _button(parent: Node, t: String, kind_name: String, on: Callable) -> Button:
	var b := _action(t, kind_name, on)
	parent.add_child(b)
	return b


func _action(t: String, kind_name: String, on: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.theme_type_variation = kind_name
	b.pressed.connect(on)
	if kind_name in ["Primary", "Secondary"]:
		b.custom_minimum_size = Vector2(178, 60)
	return b


func _chip(parent: Node, t: String, ok: bool) -> Label:
	var l := _label(parent, t, "ChipOk" if ok else "Chip")
	l.add_theme_stylebox_override(
		"normal", Look.box(Color(0, 0, 0, 0), Look.ACCENT if ok else Look.EDGE, 1, 18, Vector2(16, 3))
	)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _rule(parent: Node, c: Color, px := 1) -> void:
	var r := ColorRect.new()
	r.color = c
	r.custom_minimum_size.y = px
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)


func _margin(parent: Node, x: int, y: int) -> MarginContainer:
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, x)
	for side in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, y)
	parent.add_child(m)
	return m


func _hbox(parent: Node, sep: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	parent.add_child(h)
	return h


func _vbox(parent: Node, sep: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v


func _spacer(parent: Node, vertical := false) -> void:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(c)


func _spacer_px(parent: Node, px: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = px
	parent.add_child(c)
	return c
