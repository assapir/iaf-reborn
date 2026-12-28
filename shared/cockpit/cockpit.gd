# The original 2D cockpit of any aircraft, laid out from its converted cockpit.ibx (cockpit.json).
#
# All layout values are in the original 640x480 screen space; we scale by
# screen height / 480 and centre the 1920 px panel strip, so wide screens show
# more of the strip instead of stretching it.
#
# Draw order matters: instruments that sit behind the panel's transparent holes
# (attitude ball, tapes) are drawn first, the panel on top, then needles, text
# and the HUD.
extends Control

const ORIGINAL_HEIGHT := 480.0
const Img := preload("res://shared/util/img.gd")
const WorldMap := preload("res://shared/util/world_map.gd")
const Gauges := preload("res://shared/cockpit/gauges.gd")
const Display3D := preload("res://shared/cockpit/cockpit3d_display.gd")
const Compass := preload("res://shared/cockpit/compass.gd")
const Hud := preload("res://shared/cockpit/hud.gd")
const Instruments := preload("res://shared/cockpit/instruments.gd")
const Mfd := preload("res://shared/cockpit/mfd.gd")
const PANEL_CENTRE_X := 960.0
## HUD colour table (renderer+0x2864, COLORREFs 0x2400 … 0xbcf8): eight greens dark to bright,
## near-white, red, amber. Index 0 at the start of a run; key H cycles (idx + 1) % 11 (docs/mfd.md §2).
const HUD_COLOURS := [
	Color8(0, 0x24, 0),
	Color8(0, 0x34, 0),
	Color8(0, 0x54, 0),
	Color8(0, 0x6c, 0),
	Color8(0, 0x88, 0),
	Color8(0, 0xa4, 0),
	Color8(0, 0xe4, 0),
	Color8(0, 0xfc, 0),
	Color8(0xf8, 0xf4, 0xf0),
	Color8(0xf8, 0, 0),
	Color8(0xf8, 0xbc, 0)
]
## Kept for the run (the original's global 0x82f4c4), not saved.
static var hud_colour_index := 0


static func hud_colour() -> Color:
	return HUD_COLOURS[hud_colour_index]


## The cockpit the scene loads at once (terrain_preload.gd decodes its art ahead): the F-16's (default_dir).
const DEFAULT_DIR := "converted/cockpits/f16"
## Under assets/.
@export var cockpit_dir := DEFAULT_DIR
## The jet's aircraft definition's Real HUD (its `hud`: "f15e" on the Ra'am, "f35" on the F-35I), "" for its cockpit's
## own; set by the flight scene with the jet (real_hud_key).
var hud_key := ""

## Flight state shown by the instruments. Angles in degrees, speed in knots,
## altitude in feet, vertical speed in ft/min, fuel in lbs, rpm/throttle 0..1.
var state := {
	"speed_kt": 0.0,
	"mach": 0.0,
	"alt_ft": 0.0,
	"vs_fpm": 0.0,
	"pitch": 0.0,
	"roll": 0.0,
	"heading": 0.0,
	"aoa": 0.0,
	"g": 1.0,
	"rpm": 0.0,
	"throttle": 0.0,
	"fuel_lbs": 0.0,
	"internal_fuel_kg": 0.0,
	# From IafFlight.instruments (iaf_flight::instruments): S+0x330 / 0x334 / 0x33c, 0x3c, 0x1058, the engine needles.
	"tas_kt": 0.0,
	"ground_kt": 0.0,
	"ias_kt": 0.0,
	"agl_ft": 0.0,
	"fuel_fill": 0.0,
	"engines": PackedFloat32Array([0, 0, 0, 0, 0, 0]),
	"world": Vector2.ZERO,  # ownship in mission world coordinates (X east, Y north, metres)
	"north": 0.0,  # the grid's turn from true north at the ownship (°, Settings.north): true = heading + north
}
## The weapons snapshot for the HUD and the stores page (player_weapons.gd _publish; {} = none).
var weapons := {}
## Stores page station buttons (event 0x4c(station)), set by the flight scene.
var on_station_select: Callable
## Stores page quantity / interval buttons (events 0x4a / 0x4b: ripple_event(ev, up)).
var on_ripple_event: Callable
## The radar snapshot (player_weapons.gd radar_snapshot()) and its key events (radar_event(ev, arg)).
var radar := {}
var on_radar_event: Callable
## The EO sensor snapshot (player_weapons.gd: mode, camera, fov, flir {..}, tv {..}, flir_pod), its picture
## (the EO camera's SubViewport, terrain_view.gd) and the HARM list ({list, field, dpsi, dtheta, no_source,
## in_range}); MFD events for them (mfd_event(ev, arg)) and MENU "FLIR" (flir_on(mfd) -> bool).
var eo := {}
var eo_texture: Texture2D
## Ours, Modern IAF: the pod's monochrome video (terrain_view.gd eo_video), null in the 1998 game.
var eo_video: Texture2D
## Ours (Modern IAF, the F-35I's DAS format; pcd_formats.gd das): the DAS camera's picture (terrain_view.gd
## _update_das_view), when the format last drew (ms; the camera renders only while it does) and its picture's aspect.
var das_texture: Texture2D
var das_drawn_ms := -100000
var das_aspect := 2.0
var harm := {}
## Ours, Modern IAF's F-16s: the navigation pod (nav_pod.gd state(): the FLIR and the TFR; {} without one).
var nav := {}
## Ours, the F-15I: the HUD's velocity vector caged by the laser fire button (player_weapons.gd laser_button).
var vv_caged := false
## Ours, the F-15I: the central computer failed (the HUD's back-up mode, TO p. 1-82).
var cc_failed := false
## The F-15s' air data computer or INS failed (IafFlight.instruments): the HUD, the ADI and the HSI drop its values.
var adc_out := false
var ins_out := false
var on_mfd_event: Callable
var on_flir: Callable
## The RWR copy (FUN_00446200 → state+0xe80..: the first `count` slots): [{type, pos: Vector2, launch, active}].
var rwr: Array = []
## Ours, the modern F-16s (player_weapons.gd ews, ews.gd state): the threat display's symbols, the MAW, the CMDS, the
## AIFF's replies and the data link's tracks; {} on any other jet.
var ews := {}
## The player's route: [{name, world: Vector2}], and the current waypoint index.
var waypoints: Array = []
var current_waypoint := 0
## The MFD TSD map (map.emf, or the OpenStreetMap one) as world-coordinate polygons, held and cut to a display's window
## in Rust (IafMapClip: fill, outline).
var map_clip: RefCounted = ClassDB.instantiate("IafMapClip")
## The TSD's SAM sites (state+0x1148, FUN_00446270): [{pos (world X / Y), r (ring radius, m)}].
var sam_sites: Array = []
## Ours, a raid's interception zone the jet is in (IafRaid.zone, set by Modern IAF's raid.gd): {system, pos (world X /
## Y), r (m), ded (the DED's name)}; {} outside one. The moving maps ring it, the DED's CNI page names it.
var raid_zone := {}
var mfds: Array = []
## Ours, the F-16's modern MFDs (Settings.modern_mfds; docs/mfd.md §9 "Modern MFDs"): the sensor of interest, -1 the
## HUD, else the MFD's index (0 left, 1 right); it starts on the left MFD, the FCR's (inferred).
var soi := 0

## Panel lights (docs/cockpit.md "Panel lights"). Indicators 0..8: master, (left) engine fire,
## right engine fire, AI, SAM, air brake, ECM, hook, autopilot; the gear handle (LIGHT009) follows
## `gear_handle_down`; SLIGHT000..002 show the gear legs, SLIGHT003 the flaps (0 up / 1 moving / 2 down).
var indicators := [false, false, false, false, false, false, false, false, false]
## The player's damage flags 0..24 (docs/damage.md §5) for the MFD damage page, and whether the jet
## has two engines (damage page ENG L / ENG R rows).
var damage_flags: Array = []
## The pilot fault list's messages F-ACK acknowledged (cockpit3d.gd fault_ack): off the list until a fault recall.
var pfl_acked: Array = []
## The F-16 autopilot's FLCS A/P FAIL and FLCS A/P DEGR (IafFlight.ap_state, cockpit3d.gd ap_inputs).
var ap_faults := [false, false]
var twin_engines := false
var gear_handle_down := true
var gear_legs := [2, 2, 2]
var flaps_state := 0
var _blink := {}  # light index -> [phase, ms]
var _handle_frame := -1
var _handle_ms := 0.0
## Mission subtitle console lines (newest last), drawn at x=4, y=10+15n of the 640x480 screen in
## 12 px Arial and the HUD colour (FUN_005201b0).
var subtitles: Array[String] = []
## What the view draws (FUN_0051f8e0, docs/views.md §4): 0 the cockpit (types 1, 0x12, 0x16), 1 the HUD only
## (type 5), 2 only the message lines (every external view).
var view_mode := 0
## Head yaw / pitch (radians, right / up +): the panel art pans with them (FUN_0051f610, docs/cockpit.md "Pans").
var head := Vector2.ZERO
## Time compression rate (sim clock +0x48 via HUD +0x10f4): "%1dX" top right while > 1 (docs/views.md §2).
var time_factor := 1
## I-mode (S+0xe68, F12) and the gather's last list (S+0xe04, `IafImode.scan`); hud.gd draws them.
var imode := false
var imode_entries: Array = []
var _console_font: SystemFont
var _counter_font: SystemFont
var _console_squeeze := 1.0
## How far the panel is raised: 0 = forward view (original MainOffsetY), 1 = full panel
## ("panel down" view). `panel_target` is where it is sliding to.
var panel_shift := 0.8
var panel_target := 0.8
const PANEL_SLIDE_SPEED := 2.5  # full travel per second
## 1.0 = the original proportions (640x480 scaled to the screen); smaller shows more world.
var zoom := 0.6
const ZOOM_MIN := 0.6
const ZOOM_MAX := 1.0

var layout := {}
var tex := {}
var mfd_font: FontFile
var dir := ""
@onready var hud: Control = $Hud

## Night (FUN_0052df40, applied once at load in the original): the panel and the HUD glass are darkened by the [PANEL]
## Night*Scale shifts, the lights bitmap by [LIGHTSON]'s (R >>= shift per channel of the 16-bit art: ×2^−shift here).
var night := false
## Ours, Modern IAF's HUD light (Settings.hud_daylight): the scene's daylight, 0 night .. 1 day (hud.gd daylight(),
## set by terrain_view.gd from the sun).
var daylight := 1.0
## The electrical power (the flight model's `power`): 0 none, 1 the battery (the lamps), 2 the displays' power up.
## Always 2 in the original game; Modern IAF's cold jet starts at 0 (modern-iaf/docs/training.md §7).
var power := 2
## Each system up (the flight model's `systems`: the F-16's MMC, ST STA, MFD, UFC, FCR, RDR ALT, each with its own
## power switch; modern-iaf/docs/cockpit.md §5.2); empty in the original game: every system with the power.
var systems := {}


## System `name` ("mmc", "st_sta", "mfd", "ufc", "fcr", "rdr_alt", "l_hdpt", "r_hdpt") up.
## The radar altimeter (rdr_alt) never on a jet whose displays lack it (`displays.without` RALT: the F-15C Baz's).
func up(name: String) -> bool:
	if name == "rdr_alt" and "RALT" in displays.get("without", []):
		return false
	return power == 2 and bool(systems.get(name, true))


func _night_mod(section: String) -> Color:
	if not night:
		return Color.WHITE
	var p: Dictionary = layout.get(section, {})
	return Color(
		pow(2.0, -float(p.get("NightRScale", 0))),
		pow(2.0, -float(p.get("NightGScale", 0))),
		pow(2.0, -float(p.get("NightBScale", 0)))
	)


## The Real HUD's display key, every IafRealHud call's `cockpit` (Jet::of_cockpit): the definition's hud_key, else
## the cockpit dir.
func real_hud_key() -> String:
	return hud_key if hud_key != "" else cockpit_dir


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	load_cockpit(default_dir() if cockpit_dir == DEFAULT_DIR else cockpit_dir)


## The F-16's cockpit: its aircraft definition's `cockpit` where it names one (Modern IAF's, which has no panel art),
## else the original's (DEFAULT_DIR).
static func default_dir() -> String:
	return Settings.airframe(100).get("cockpit", DEFAULT_DIR)


## Loads the cockpit `rel` (e.g. "converted/cockpits/f4-2000"): layout, art, TSD map and MFDs. A second call
## replaces the first (the flight scene loads the player's jet's cockpit once it knows the type).
func load_cockpit(rel: String) -> void:
	cockpit_dir = rel
	for m in mfds + [pcd, _pcd_sheen, better_instruments] + compasses:
		if m != null:
			m.free()
	better_instruments = null
	mfds.clear()
	compasses.clear()
	pcd = null
	_pcd_sheen = null
	mpd = null
	_mpd_master = -1
	tex.clear()
	map_clip = ClassDB.instantiate("IafMapClip")
	# An extra plane's cockpit lives in the repo (res://shared/extra/..., docs/adding-a-plane.md §4); a test's anywhere.
	dir = cockpit_dir if cockpit_dir.is_absolute_path() else Settings.converted(cockpit_dir)
	layout = Settings.load_json(dir.path_join("cockpit.json"))
	if layout.is_empty():
		push_error("cockpit: %s/cockpit.json not found — run iaf-convert cockpit" % dir)
		return
	for a in _art(dir, layout):
		var t := Img.load_texture(a[1], a[2])
		if t != null:
			tex[a[0]] = t
	_load_panel_mask()
	_load_tsd_map()
	_create_mfds()
	_create_ufc()
	hud.cockpit = self


## The cockpit's art: [tex key, file, mipmaps] — the converted art of the original image files (lower-case .png; ours
## may be .webp).
static func _art(d: String, lay: Dictionary) -> Array:
	var out := []
	var add := func(key: String, file: String, mipmaps: bool) -> void:
		var ext := ".webp" if file.get_extension().to_lower() == "webp" else ".png"
		out.append([key, _file_in(d, lay, file.get_basename().to_lower() + ext), mipmaps])
	for key in ["PANEL", "HUD", "LENHORIZON", "PANELVARIO", "PANELAOA"]:
		var file: String = lay.get(key, {}).get("FileName", "")
		if file != "":
			add.call(key, file, true)
	var lights_file: String = lay.get("LIGHTSON", {}).get("FileName", "")
	if lights_file != "":
		add.call("LIGHTS", lights_file, false)
	# Ours (the F-35I): a panel and lamps rendered for the night, shown instead of the darkened day art.
	for pair in [["PANEL", "PANEL_NIGHT"], ["LIGHTSON", "LIGHTS_NIGHT"]]:
		var night_file: String = lay.get(pair[0], {}).get("NightFileName", "")
		if night_file != "":
			add.call(pair[1], night_file, pair[0] == "PANEL")
	add.call("MFDS", "mfds.bmp", false)
	add.call("RWRSYMB", "rwrsymb.bmp", false)
	return out


## Decodes the art of the cockpits `rels` (as load_cockpit takes them; the flight loads each in turn) on worker
## threads ahead of the flight (terrain_preload.gd): ~230 ms of the flight scene's first frame otherwise. A file two
## of them load (an extra plane's cockpit borrows the MFD and RWR art) serves both.
static func prefetch_art(rels: Array) -> void:
	var uses := {}
	for rel in rels:
		var d: String = rel if rel.is_absolute_path() else Settings.converted(rel)
		for a in _art(d, Settings.load_json(d.path_join("cockpit.json"))):
			uses[[a[1], a[2]]] = int(uses.get([a[1], a[2]], 0)) + 1
	for k in uses:
		Img.prefetch(k[0], k[1], uses[k])


## The converted art of an original cockpit image file (as _art() names it) as tex[key], when present.
func _add_tex(key: String, file: String, mipmaps := false) -> void:
	var ext := ".webp" if file.get_extension().to_lower() == "webp" else ".png"
	var t := Img.load_texture(_file(file.get_basename().to_lower() + ext), mipmaps)
	if t != null:
		tex[key] = t


## A cockpit file: an Extras option's copy (Settings.cockpit_extra), else the cockpit's own, else (an extra plane's
## cockpit, `"Shared": "<converted cockpit>"`) the converted cockpit's it borrows the original art from (the MFD
## atlas, RWR symbols, TSD map, ADI ball).
func _file(name: String) -> String:
	return _file_in(dir, layout, name)


static func _file_in(d: String, lay: Dictionary, name: String) -> String:
	var extra: String = Settings.cockpit_extra(Settings.cockpit_folder(d), name)
	if extra != "":
		return extra
	var own := d.path_join(name)
	if FileAccess.file_exists(Settings.readable(own)) or not lay.has("Shared"):
		return own
	return Settings.converted("cockpits".path_join(String(lay.Shared)).path_join(name))


## map.emf points (normalised to its 12601 x 16383 frame) -> world (FUN_00531a50 inverse), in the
## TSD's world frame: u = (X + WORLD_X_SHIFT) / WORLD_W · f, v = (WORLD_H − WORLD_Y_SHIFT − Y) / WORLD_H · f
## with f = MAP_X_FACTOR (1043816 = WORLD_H − WORLD_Y_SHIFT).
func _load_tsd_map() -> void:
	var data := Settings.load_json(_file("map.json"))
	if data.is_empty():
		return
	var f: float = WorldMap.MAP_X_FACTOR
	for op in data.ops:
		if op.t != "polygon" or op.brush == null:
			continue
		var pts := PackedVector2Array()
		var ring: Array = op.rings[0]
		for i in range(0, ring.size(), 2):
			pts.append(
				Vector2(
					ring[i] / f * WorldMap.WORLD_W - WorldMap.WORLD_X_SHIFT,
					WorldMap.WORLD_H - WorldMap.WORLD_Y_SHIFT - ring[i + 1] / f * WorldMap.WORLD_H
				)
			)
		map_clip.push(pts, Color8(op.brush[0], op.brush[1], op.brush[2]))


## Ours: the panoramic display's layers (pcd.gd), null without a [PCD] section.
var pcd: Control
## Ours, the F-15I's display frame (IafMpd; docs/f15i.md §4.2): the layout's [MFD] Frame "mpd" makes the three
## displays (the left MPD, the right MPD, the MPCD) draw through f15_mpd.gd; null on every other
## jet.
var mpd: RefCounted
var _mpd_master := -1
## The UFC's settings this frame (IafUfc.state, set by the host each frame; {} without the UFC).
var ufc_state := {}
## Ours, the F-15I's overload warning system (its definition's `ows`; iaf_flight::ows): the maximum allowable g this
## frame, 0 on every other jet (the HUD then shows the flight data's limit).
var ows_g := 0.0
var _pcd_sheen: Control


func _pcd_layer(l: int) -> Control:
	var n := preload("res://shared/cockpit/pcd.gd").new()
	n.setup(self, l)
	add_child(n)
	return n


## One MFD node per active [MFD] side, with the default pages of FUN_00448120: Left radar;
## 3 MFDs: Right RWR, Middle TSD; 2 MFDs: Right RWR without a panel RWR, else TSD.
func _create_mfds() -> void:
	var m: Dictionary = layout.get("MFD", {})
	# Ours: a panoramic display (F-35I) as `Portals`, [x, y, scale, page] each (the page's top-left in panel px).
	if m.has("Portals"):
		# Its display ([PCD], pcd.gd): the glass, the strip and the formats in the portals; the sheen over them.
		if layout.has("PCD"):
			pcd = _pcd_layer(0)
		for i in m.Portals.size():
			var pt: Array = m.Portals[i]
			var node := Mfd.new()
			node.setup(self, i, int(pt[3]))
			node.portal_scale = float(pt[2])
			# With the panoramic display the node only keeps the page (pcd.gd draws the formats and hides it).
			node.visible = pcd == null
			add_child(node)
			mfds.append(node)
		if layout.has("PCD"):
			_pcd_sheen = _pcd_layer(1)
		return
	if m.get("Frame", "") == "mpd" and Settings.mpd_frame:
		mpd = ClassDB.instantiate("IafMpd")
		for i in 3:
			var node := Mfd.new()
			node.setup(self, i, 2)
			add_child(node)
			mfds.append(node)
		return
	var active := []
	for i in 3:
		if int(m.get(["Left", "Right", "Middle"][i] + "Active", 1)) == 1:
			active.append(i)
	var rwr_panel := int(layout.get("PANELRWR", {}).get("Active", 0)) == 1
	for i in active:
		var page := 2
		if i == 1:
			page = 7 if active.size() == 3 or not rwr_panel else 3
		elif i == 2:
			page = 3
		var node := Mfd.new()
		node.setup(self, i, page)
		add_child(node)
		mfds.append(node)


## "Activate TSD / Damage report" keys (event 0x5a): the page replaces Left, or Right when Left
## shows the radar; ignored when already shown. Returns the MFD changed (null = none) and keeps the page it
## showed in `replaced_page`.
var replaced_page := -1


func show_mfd_page(page: int) -> Node:
	for m in mfds:
		if m.page == page:
			return null
	if mfds.is_empty():
		return null
	var target = mfds[0]
	if target.page == 2 and mfds.size() > 1:
		target = mfds[1]
	replaced_page = target.page
	target.page = page
	return target


## A master mode's page (FUN_00449810): ignored when already shown (FUN_00449f90), else on the slot of
## FUN_00449f20 (IafModes.free_slot: the first MFD not on the radar; none with 2 MFDs both on the radar).
func place_mfd_page(page: int) -> Node:
	var pages := PackedInt32Array()
	for m in mfds:
		if m.page == page:
			return null
		pages.append(m.page)
	var i: int = ClassDB.class_call_static("IafModes", "free_slot", pages)
	if i < 0 or i >= mfds.size():
		return null
	replaced_page = mfds[i].page
	mfds[i].page = page
	return mfds[i]


## Ours, the modern MFDs: the format of the sensor of interest ("" the HUD, or an MFD whose format cannot be the SOI,
## which hands the SOI to the HUD: IafF16Mfd.soi_valid).
func soi_format() -> String:
	if mpd != null:
		return String(mpd.soi())  # the F-15I: the commanded format's sensor (IafMpd soi)
	if pcd != null:
		return pcd.soi_format()  # the F-35I: the portal with the cursor (pcd.gd)
	var ok := _soi_ok()
	soi = ClassDB.class_call_static("IafF16Mfd", "soi_valid", soi, ok[0], ok[1])
	if soi < 0 or soi >= mfds.size():
		return ""
	return String(mfds[soi].real.shown())


## Whether each of the two MFDs shows a format that can be the SOI (IafF16Mfd state soi).
func _soi_ok() -> Array:
	var ok := [false, false]
	for i in mini(mfds.size(), 2):
		ok[i] = mfds[i].real != null and bool(mfds[i].real.soi())
	return ok


## Ours, the modern MFDs' DMS (keys; IafF16Mfd.dms / step): 0 up (the SOI to the HUD), 1 down (to an MFD, then the
## other), 2 left / 3 right (the left / right MFD's next format).
func dms(dir: int) -> void:
	if mpd != null:  # the F-15I's castle switch: 0 forward, 1 aft, 2 left, 3 right moved, 4 pressed (IafMpd)
		if dir == 4:
			mpd.castle_press()
		else:
			mpd.castle(dir)
		return
	var ok := _soi_ok()
	if dir < 2:
		soi = ClassDB.class_call_static("IafF16Mfd", "dms", soi, dir == 1, ok[0], ok[1])
		return
	var i := dir - 2
	if i < mfds.size() and mfds[i].real != null:
		var f: String = mfds[i].real.step()
		if f != "":
			mfds[i].real_fmt.show_format(f)


## Ours, the FLIR page key: the display with the pod's picture takes command, so the cursor keys move the pod (eo_pan).
## The F-35I's cursor goes to the TFLIR's portal, the F-15I's castle switch (pressed, then moved) to the TGT IR's
## display (the right MPD takes the format when none shows it); the F-16's SOI stays with the DMS.
func command_pod() -> void:
	if pcd != null:
		pcd.command_tflir()
	elif mpd != null:
		var at := range(3).filter(func(u: int) -> bool: return String(mpd.state(u).shown) == "TGT_IR")
		if at.is_empty():
			mpd.show(1, "TGT_IR")
			at = [1]
		mpd.set_mc_held(false)  # with MASTER CAUTION held the castle switch would move the cautions there
		mpd.castle_press()
		mpd.castle([2, 3, 1][at[0]])


# --- Ours, Modern IAF's F-16 up-front controls and HUD control panel (modern-iaf/docs/ufc.md) -------------

## The ICP and DED (IafUfc), with the modern F-16 MFDs and Modern IAF's F-35I (its CNI); reborn's jets: null.
var ufc: RefCounted
## The markpoints (steerpoints 26 to 30, the DED's MARK page): {world, alt (m), number, mark}; and the one steered
## to (an index into marks), -1 while a route steerpoint is.
var marks: Array = []
var steer_mark := -1
## The HUD control panel's switches (the 3D cockpit's, command 252): scales 0 VV/VAH, 1 VAH, 2 OFF; fpm 0 ATT/FPM,
## 1 FPM, 2 OFF; velocity 0 CAS, 1 TAS, 2 GND SPD; alt 0 RADAR, 1 BARO, 2 AUTO; ded 0 DED, 1 PFL, 2 OFF; depr 0 STBY,
## 1 PRI, 2 OFF; and the ICP's DRIFT C/O switch, drift 1 NORM, 2 DRIFT C/O (its WARN RESET, 0, springs back to NORM:
## terrain_view.gd command 252). HUD_PANEL lists them in command 252's p1 order.
const HUD_PANEL := ["scales", "fpm", "velocity", "alt", "ded", "depr", "drift"]
var hud_panel := {"scales": 1, "fpm": 0, "velocity": 0, "alt": 1, "ded": 2, "depr": 1, "drift": 1}
## The RET DEPR wheel's depression of the standby reticle (mr); on the F-15I the HUD RET of its UFC.
var depr_mr := 0.0
## Ours, the F-15I's A/G delivery mode ("CCIP" its CDIP, "CCRP" its AUTO, "DIRECT", "MAN"; iaf_avionics::delivery).
var ag_dlvry := "CCIP"
## The EHSI's mode (its M button): false NAV, true TCN (the TACAN station's bearing and range).
var ehsi_tcn := false
## The markpoints' sensors' points (the host's, terrain_view.gd mark_points): {fcr_at, tgp_at, hud_at}.
var mark_points: Callable

## The TACAN tuned to the home base once the jet is placed (home_tacan).
var _tacan_homed := false


## Tunes the TACAN to the station nearest the jet, once, at the start (IafUfc.tune_nearest; modern-iaf/docs/ufc.md);
## the F-15I's UHF 1 to that base's tower (IafUfc.tune_home_uhf; docs/f15i.md §4.5).
func home_tacan() -> void:
	if ufc != null and not _tacan_homed and state.world != Vector2.ZERO:
		ufc.tune_nearest(state.world.x, state.world.y)
		if mpd != null:
			ufc.tune_home_uhf(state.world.x, state.world.y)
		_tacan_homed = true


## Modern IAF's F-35I keeps the same state behind its CNI format (pcd.gd: radios, TACAN, IFF; the ICP keys work it);
## the F-15I's display frame (mpd) for its HSI's TACAN and steerpoints.
func _create_ufc() -> void:
	var f16 := Settings.modern_mfds() and Settings.real_mfd(Settings.cockpit_folder(cockpit_dir)) != ""
	var adir := Settings.modern_mfds() and pcd != null
	ufc = ClassDB.instantiate("IafUfc") if (f16 or adir or mpd != null) and ClassDB.class_exists("IafUfc") else null


## A grid heading or bearing (°) at the ownship as the instruments read it: true, 0..360 (state.north added; Modern
## IAF's grid turns 1–11° from true north; the 1998 game's not at all, so its value is returned as it is).
func true_deg(grid: float) -> float:
	var n := float(state.get("north", 0.0))
	return grid if n == 0.0 else fposmod(grid + n, 360.0)


## The steerpoints the DED, HUD and EHSI steer by: the route, then the markpoints.
func steer_route() -> Array:
	return waypoints + marks


## The index into steer_route() steered to.
func steer_index() -> int:
	return waypoints.size() + steer_mark if steer_mark >= 0 and steer_mark < marks.size() else current_waypoint


## The jet and the route for IafUfc (its `nav`; UTM 36N metres: Modern IAF's mission world).
func ufc_nav() -> Dictionary:
	var route := []
	var all := steer_route()
	for i in all.size():
		var w: Dictionary = all[i]
		var t := float(w.get("tos", -1.0))
		# Floats: the bridge reads the array's numbers as floats.
		route.append([float(w.get("number", i + 1)), w.world.x, w.world.y, float(w.get("elev_ft", 0.0)), t])
	var wind: Vector2 = state.get("wind", Vector2.ZERO)
	var aa := -1
	if not weapons.is_empty() and int(weapons.get("hud_mode", 0)) > 0:
		aa = 1 if int(weapons.hud_mode) <= 3 else 0
	var nav := {
		"e": state.world.x,
		"n": state.world.y,
		"alt_ft": state.get("alt_ft", 0.0),
		"heading": state.get("heading", 0.0),
		"ground_kt": state.get("ground_kt", 0.0),
		"fuel_lbs": state.get("fuel_lbs", 0.0),
		"fuel_pph": state.get("fuel_pph", 0.0),
		"tod": state.get("tod", 0.0),
		"wind_from": wind.x,
		"wind_kt": wind.y,
		"bingo_lbs": float(Settings.bingo_lbs),
		"ins": _ins_floats(),
		"route": route,
		"stpt": steer_index(),
		"master": aa
	}
	if mark_points.is_valid():
		nav.merge(mark_points.call())
	nav.ews = ews.get("ded", {})  # the modern F-16s' EW pages (ews.gd)
	if not raid_zone.is_empty():
		nav.zone = raid_zone.ded
	return nav


## The INS for IafUfc: [knob, seconds run, its length, done] with the numbers as floats (the bridge's reading).
func _ins_floats() -> Array:
	var i: Array = state.get("ins", [3, 0.0, 0.0, true])
	return [float(i[0]), float(i[1]), float(i[2]), bool(i[3])]


## The INS can navigate (aligned, the knob at NAV or IN FLT ALIGN); always without the UFC.
func ins_nav() -> bool:
	if ins15.has("navigating"):  # the F-15I's rule (ins.rs Align::navigating: also taken off on HOLD)
		return bool(ins15.navigating)
	var i: Array = state.get("ins", [3, 0.0, 0.0, true])
	return ufc == null or pcd != null or (bool(i[3]) and int(i[0]) in [3, 4])  # the F-35I: its own 90 s step


## The F-15I's INS frame (IafUfc.f15_step: {offset, title, source, mode4_caution, mode3, emergency, bst}); {} on
## every other jet.
var ins15 := {}


## The F-15I's INS model fitted with the aircraft definition's drift (NM an hour; 0 none: the steering stays exact).
func fit_ins(drift_nm_h: float) -> void:
	if ufc != null and mpd != null:
		ufc.f15_ins_fit(drift_nm_h)


## Ours: the aircraft definition's `displays` on the F-15I's display frame (IafMpd.fit; the F-15C Baz's: its two scopes,
## its colour display's formats, its up-front control display `ufcd`); {} the F-15I's own.
var displays := {}


func fit_displays(d: Dictionary) -> void:
	displays = d
	if mpd == null or d.is_empty():
		return
	mpd.fit(d)
	if ufc != null and bool(d.get("ufcd", false)):
		ufc.set_ufcd()


## The jet has the F-15E's display systems (its HUD's windows, video recorder, training mode), not only its frame.
func f15e() -> bool:
	return mpd != null and displays.is_empty()


## The F-15C Baz's steering mode knob (TO 1F-15A-1 fig. 1-13: NAV, TCN, ILS/NAV, ILS/TCN) by hsi_mode, as the HUD names
## it; "" on every other jet.
func steering() -> String:
	return "" if displays.is_empty() else String(["TCN", "ILS-T", "NAV", "ILS-N", "NAV"][hsi_mode])


## The selected steerpoint: {number, bearing (true), range_m}; {} none, or before the INS navigates (as the HUD).
func steer_bearing() -> Dictionary:
	var r: Array = steer_points() if ins_nav() else []
	var i := steer_index()
	if i < 0 or i >= r.size():
		return {}
	var v: Vector2 = r[i].world - state.world
	return {
		"number": int(r[i].get("number", i + 1)),
		"bearing": true_deg(rad_to_deg(atan2(v.x, v.y))),
		"range_m": v.length()
	}


## The F-15C's mechanical HSI's hands: deg clockwise from the lubber line, the bearing pointer on the steering
## source (straight down without one); the deviation -1..1 for its two dots, 10° either way or the localizer's 2.5°.
func hsi_hands() -> Dictionary:
	var hdg := true_deg(ahrs_hdg if att_ahrs else float(state.get("heading", 0.0)))
	var tacan := steering() in ["TCN", "ILS-T"]
	var to: Dictionary = (ufc.tacan(ufc_nav()) if ufc != null else {}) if tacan else steer_bearing()
	var off := 0.0
	if hsi_mode in [1, 3] and state.has("ils"):
		off = float(state.ils.x) / 2.5
	elif not to.is_empty():
		off = wrapf(float(to.bearing) - hsi_crs, -180.0, 180.0) / 10.0
	return {
		"course": fposmod(hsi_crs - hdg, 360.0),
		"heading": fposmod(hsi_hdg - hdg, 360.0),
		"bearing": 180.0 if to.is_empty() else fposmod(float(to.bearing) - hdg, 360.0),
		"deviation": clampf(off, -1.0, 1.0),
		"flag": float(power < 2)
	}


## Its VI master mode: the A/A mode without the g on the HUD, until another mode is picked.
var hud_vi := false


## The F-15C Baz's up-front control display (IafUfc.ufcd), {} without it or the jet's power.
func ufcd_page() -> Dictionary:
	if ufc == null or not bool(displays.get("ufcd", false)) or power < 2:
		return {}
	return ufc.ufcd(_ufc15_nav())


## Where the F-15I's steering and displays put the jet less where it is (UTM m); zero on every other jet.
func ins_offset() -> Vector2:
	return ins15.get("offset", Vector2.ZERO)


## steer_route() as the steering sees it: each point moved by the INS's offset, so a bearing or range from the true
## position reads as the F-15I's INS (or its PP keeping) gives it. Copies; steer_route() itself when there is none.
func steer_points() -> Array:
	var o := ins_offset()
	var all := steer_route()
	if o == Vector2.ZERO:
		return all
	var out := []
	for w in all:
		var c: Dictionary = w.duplicate()
		c.world = (w.world as Vector2) - o
		out.append(c)
	return out


## The route's own points (waypoints) as steer_points moves them.
func nav_waypoints() -> Array:
	return waypoints if ins_offset() == Vector2.ZERO else steer_points().slice(0, waypoints.size())


## An ICP key (command 250; IafUfc.press): the DED's page changes, and what it changes outside it is applied here:
## the steerpoint, an edited one (the autopilot's route too), a markpoint, the bingo, the MODE page's master mode, the
## EWS page's CMDS programs, BINGO quantities and options.
## Returns the effect's kind ("" none).
func ufc_press(btn: int) -> String:
	if ufc == null:
		return ""
	if mpd != null:  # the F-15I's UFC (IafUfc.f15_press: command 250's numbers; docs/f15i.md §4.5)
		return _ufc_effect(ufc.f15_press(btn, _ufc15_nav()))
	return _ufc_effect(ufc.press(btn, ufc_nav()))


## The F-15I's UFC rows (IafUfc.f15_lines), [] without the UFC or the jet's power.
func ufc15_lines() -> PackedStringArray:
	if ufc == null or mpd == null or power < 2:
		return PackedStringArray()
	return ufc.f15_lines(_ufc15_nav())


## ufc_nav with the F-15I's view (IafUfc air_of): the speeds, the radar altitude, the autopilot's mode and the
## navigation pod's TF and NAV FLIR (nav_pod.gd state, `nav`).
func _ufc15_nav() -> Dictionary:
	var n := ufc_nav()
	n.steer_mode = [1, 3, 2, 3, 0][hsi_mode]  # TCN, ILST, GT, ILSN, NAV as the autopilot's (IafUfc air_of)
	n.kcas = float(state.get("ias_kt", 0.0))
	n.ap_ralt = bool(state.get("ap_ralt", false))
	n.ktas = float(state.get("tas_kt", 0.0))
	n.mach = float(state.get("mach", 0.0))
	if up("rdr_alt") and state.get("agl_ft") != null:
		n.agl_ft = float(state.agl_ft)
	n.ap = int(state.get("ap_mode", 0))
	if nav.has("tf_rdr"):
		n.tf_rdr = int(nav.tf_rdr)
		n.tf_operating = bool(nav.get("operating", false))
		n.tf_mode = String(nav.get("mode", "NORM"))
	if nav.has("flir"):
		n.flir = int(nav.flir)
		n.black_hot = bool(nav.get("black_hot", false))
	n.ins_mode = state.get("ins_mode", [false, false])
	n.airborne = bool(state.get("airborne", false))
	n.ins_out = ins_out
	n.pitch = float(state.get("pitch", 0.0))
	n.roll = float(state.get("roll", 0.0))
	n.dlvry = ag_dlvry
	n.ret_mr = depr_mr
	return n


## Applies what a UFC key changed outside it (IafUfc.press's dictionary); returns its kind.
func _ufc_effect(fx: Dictionary) -> String:
	match String(fx.get("kind", "")):
		"steer":
			steer_to(int(fx.index))
		"edit":
			var i := int(fx.index)
			var w: Dictionary = steer_route()[i]
			w.world = Vector2(fx.e, fx.n)
			w.elev_ft = fx.elev_ft
			if fx.tos != null:
				w.tos = fx.tos
			if i < waypoints.size() and on_route_changed.is_valid():
				on_route_changed.call()
		"mark":
			var k := int(fx.number) - 26
			var m := {"world": Vector2(fx.e, fx.n), "number": int(fx.number), "mark": true}
			m.elev_ft = (
				fx.elev_ft
				if not is_nan(float(fx.elev_ft))
				else float(state.get("alt_ft", 0.0)) - float(state.get("agl_ft", 0.0))
			)
			if k < marks.size():
				marks[k] = m
			else:
				marks.append(m)
		"bingo":
			Settings.bingo_lbs = int(fx.value)
		"master":
			if on_master.is_valid():
				on_master.call(bool(fx.aa))
		"cmds_program", "cmds_bingo", "cmds_opts":
			if on_cmds.is_valid():
				on_cmds.call(fx)
		"ap_radar":  # its ALT HOLD on the radar altimeter (terrain_view.gd f15_ap_radar)
			var h := get_parent()
			while h != null and not h.has_method("f15_ap_radar"):
				h = h.get_parent()
			if h != null:
				h.f15_ap_radar(float(fx.ft))
		"autopilot":  # the F-15I's A/P key and autopilot submenu
			if on_autopilot.is_valid():
				on_autopilot.call(int(fx.mode))
		"dlvry":  # the F-15I's A/G DLVRY submenu: the mode, the HUD reticle's depression
			ag_dlvry = String(fx.sub)
			if on_dlvry.is_valid():
				on_dlvry.call()
		"hud_ret":
			depr_mr = float(fx.mr)
		"ins_pp":  # the F-15I's PP entered: the INS realigns on the ground (IafFlight.ins_new_pp)
			if on_ins_pp.is_valid():
				on_ins_pp.call()
		"nav_flir", "tf_scp":  # the F-15I's NAV FLIR submenu, MENU 1's TF set clearance (nav_pod.gd osb)
			if on_mfd_event.is_valid():
				on_mfd_event.call(-40, fx.action if fx.kind == "nav_flir" else "scp=%d" % int(fx.ft))
	return String(fx.get("kind", ""))


## Steers to steer_route()'s index i: a route steerpoint (through on_steer) or a markpoint (the DED's STPT, the MFD
## RESET MENU's STPT step).
func steer_to(i: int) -> void:
	if i < waypoints.size():
		steer_mark = -1
		if on_steer.is_valid():
			on_steer.call(i)
		else:
			current_waypoint = i
	else:
		steer_mark = i - waypoints.size()


## The host's: select route steerpoint i (the autopilot's set_waypoint), the route edited (the autopilot's copy
## again), the MODE page's master mode (true A-A); the EWS page's entries.
var on_steer: Callable
var on_route_changed: Callable
var on_master: Callable
## Ours, Modern IAF's F-16s: the MFD RESET MENU's SBC entries (cockpit3d.gd sbc): MFD i's display levels [SYM, BRT,
## CON] set (an empty array: left as they are); returns them.
var on_sbc: Callable
## The modern F-16s' EWS page entries (ews.gd ded_edit).
var on_cmds: Callable
## The F-15I's UFC: the autopilot to a mode (0 off, 1 level, 2 NAV; terrain_view.gd set_autopilot).
var on_autopilot: Callable
## The F-15I's UFC: a present position entered (the flight model's INS realigns: IafFlight.ins_new_pp).
var on_ins_pp: Callable
## Set by the host: the F-15I's A/G delivery mode picked on the UFC (player_weapons.gd release_mode_changed).
var on_dlvry: Callable


## The DED's lines (IafUfc), [] without the UFC or its power (AVIONIC POWER's UFC switch).
func ded_lines() -> PackedStringArray:
	if ufc == null or not up("ufc"):
		return PackedStringArray()
	return ufc.lines(ufc_nav())


## The pilot fault list's flags (iaf-avionics cockpit3d.rs FAULTS): the damage flags, and at 32 / 33 the autopilot's
## A/P FAIL and A/P DEGR (ap_faults).
func pfl_flags() -> Array:
	var f := damage_flags.duplicate()
	while f.size() < 32:
		f.append(false)
	return f + ap_faults + failure_flags()


## The fault list's flags of a lesson's failures (IafFlight.failures, crates/iaf-flight/src/sixdof/failures.rs), after
## the autopilot's: 34 the fire burning, 35 the engine failed for good, 36 a hydraulic system lost, 37 the
## main generator, 38 the standby generator off line, 39 the FLCS on its standby gains, 40 the gear fault,
## 41 the F-15s' AMAD fire, 42 and 43 the left and right engines' burn-through. All false without failures.
func failure_flags() -> Array:
	var f: Dictionary = state.get("failures", {})
	if f.is_empty():
		return [false, false, false, false, false, false, false, false, false, false]
	var burn: Array = f.get("burn_through", [false, false])
	var hyd: Array = f.get("hyd", [true, true])
	var gens: Array = f.get("gens", [true, true])
	return [
		bool(f.get("fire", false)),
		bool(f.get("seized", false)),
		not (bool(hyd[0]) and bool(hyd[1])),
		not bool(gens[0]),
		not bool(gens[1]),
		bool(f.get("standby_gains", false)),
		bool(f.get("gear_fault", false)),
		bool(f.get("amad_fire", false)),
		bool(burn[0]),
		bool(burn[1]),
	]


## Ours, the F-15I's HUD control panel's NAV and INST buttons: the display frame's master mode `m` (IafMpd), the
## store's next change taking it back.
func master_button(m: int) -> void:
	_mpd_master = 0
	mpd.set_master(m)
	hud_vi = hud_vi and m == 1


## The Real HUD's panel input (real_hud.rs `panel`), {} without the UFC (reborn's HUD as it is).
func hud_panel_input() -> Dictionary:
	if pcd != null:  # the F-35I's helmet has no HUD control panel
		return {}
	if mpd != null and not f15e():  # the F-15C's HUD has none of the F-15E's windows
		return {"backup": cc_failed, "adc_out": adc_out, "ins_out": ins_out}
	if mpd != null:  # ours, the Ra'am's: its nav pod's cues and the F-15E HUD's windows
		vv_caged = ClassDB.class_call_static("IafRealHud", "cage_kept", vv_caged, int(weapons.get("hud_mode", 0)))
		var p := {
			"tf": nav.get("hud_tf"),
			"flir_shift": bool(nav.get("shifted", false)),
			"vv_caged": vv_caged,
			"in_cmd": bool(mpd.state(0).hud_cmd),
			"backup": cc_failed,
			"adc_out": adc_out,
			"ins_out": ins_out,
			"trng": mpd.trng(),
		}
		if bool(mpd.vtrs().recording.hud):  # the HUD's recording cue, the clock time
			p.rec_s = float(state.get("tod", state.get("time", 0.0)))
		p.merge(mpd.hud_ctl())
		if not ins15.is_empty():
			p.ins_title = String(ins15.title)  # the F-15I's INS titling, HUD window 16
		return p
	if ufc == null:  # ours: a jet without the F-16's panel gets its nav pod's cues
		return {} if nav.is_empty() else {"tf": nav.get("hud_tf"), "flir_shift": bool(nav.get("shifted", false))}
	var ded := PackedStringArray()
	if int(hud_panel.ded) == 0:
		ded = ded_lines()
	elif int(hud_panel.ded) == 1:
		ded = PackedStringArray(Display3D.pfl_lines(pfl_flags(), pfl_acked))
	var ins: Array = state.get("ins", [3, 0.0, 0.0, true])
	var align = null
	if int(ins[0]) in [1, 2]:
		align = bool(ins[3]) or float(ins[1]) >= float(ins[2])
	var st: Dictionary = ufc.state()
	return {
		"scales": hud_panel.scales,
		"fpm": hud_panel.fpm,
		"velocity": hud_panel.velocity,
		"alt": hud_panel.alt,
		"ded": ded,
		"depr_mr": depr_mr if int(hud_panel.depr) == 0 else null,
		"alow_ft": st.alow_ft,
		"align": align,
		"over": int(weapons.get("override", 0)),
		"sim": bool(weapons.get("sim", false)),
		"soi": soi < 0,
		"drift_co": int(hud_panel.drift) == 2,
		# Ours: the navigation pod's TFR cues and the FLIR picture shifted (nav_pod.gd; modern-iaf/docs/weapons.md §7.4).
		"tf": nav.get("hud_tf"),
		"flir_shift": bool(nav.get("shifted", false))
	}


## Whether a display shows the radar: an MFD's radar page; on the F-35I's panoramic display SRCH on the glass, in a
## shown portal or a window (pcd.gd on_glass; its hidden MFD nodes do not count).
func radar_shown() -> bool:
	return pcd.on_glass("SRCH") if pcd != null else mfds.any(func(m): return m.page == 2)


## The MFD showing the radar (radar keys first put the radar on the Left MFD if none shows it). On the panoramic
## display: SRCH into its left portal (an open pop-up closed) unless the glass shows it; null.
func radar_mfd() -> Node:
	if pcd != null:
		if not radar_shown():
			pcd._show(0, "SRCH")
		return null
	for m in mfds:
		if m.page == 2:
			return m
	if mfds.is_empty():
		return null
	mfds[0].page = 2
	return mfds[0]


## Screen scale factor from the original 640x480 layout. Ours, the 3D cockpit: the scale whose original focal length
## (686.2 px × it) is the 3D view's (view_3d_focal), so the HUD's layout keeps its place on the world.
func ui_scale() -> float:
	if three_d():
		return view_3d_focal() / (VIEW_WIDTH / 2.0 / tan(deg_to_rad(VIEW_FOV_DEG) / 2.0))
	return size.y / ORIGINAL_HEIGHT * zoom


## The original 3D projection (docs/cockpit.md "3D view"): viewport 0 has a 50° field of view across
## its 640 px width (renderer+0x1ac, FUN_004d9790 → TgenAPI FUN_00403a20), so the focal length is
## 320 / tan 25° = 686.2 px of the 640x480 screen (FUN_00413f90), with square pixels.
const VIEW_FOV_DEG := 50.0
const VIEW_WIDTH := 640.0
## The cockpit camera looks this far below the nose axis (v1.1 FUN_00585270: max(head pitch − 5.5°,
## 0.1·(|head yaw| − 90°)) with the head straight ahead; v1.0 8°).
const VIEW_LOOK_DOWN_DEG := 5.5
## Real HUD view (ours): head yaw or pitch at which the view is back to the original's. The panel pans 1920 px per 90°
## of yaw (head_pan), so at 20° the glass (≤ 98 px from the centre) has left the 640 px screen.
const REAL_VIEW_HEAD_DEG := 20.0


## Focal length of the 3D view in screen pixels: the original's, scaled like the 2D art. A wider or
## taller window keeps it and shows more of the world around the original frame. Real HUD view (ours): the focal
## length whose pixels per degree fit the jet's real HUD field of view in the HUD glass (IafRealHud), with the head
## forward; turned past REAL_VIEW_HEAD_DEG (the glass off the screen), the original's, blended in between, so the
## look-around views keep the original's view of the cockpit model (real-hud.md "Real view").
func focal_length() -> float:
	if three_d():  # the 3D cockpit's view (Real HUD view has nothing to fit)
		return view_3d_focal()
	var f0 := VIEW_WIDTH / 2.0 / tan(deg_to_rad(VIEW_FOV_DEG) / 2.0) * ui_scale()
	var away := clampf(maxf(absf(head.x), absf(head.y)) / deg_to_rad(REAL_VIEW_HEAD_DEG), 0.0, 1.0)
	if Settings.hud_style == "real" and Settings.hud_view == "real" and away < 1.0:
		var h: Dictionary = layout.get("HUD", {})
		var l: float = h.get("LeftBorder", 98)
		var t: float = h.get("TopBorder", 70)
		# The whole dir: the F-35I's ends in ".../f35i/cockpit", which alone would read as the F-16's.
		var glass := Rect2(-l, -t, l + float(h.get("RightBorder", 98)), t + float(h.get("BottomBorder", 70)))
		var k: float = ClassDB.class_call_static("IafRealHud", "real_view_px_per_deg", real_hud_key(), glass)
		if k > 0.0:
			return lerpf(k / tan(deg_to_rad(1.0)) * ui_scale(), f0, away)
	return f0


## Ours, the full MFD view (terrain_view.gd _mfd_step): the 3D cockpit's focal length (px) while above 0, in place of
## the zoom's (view_3d_focal).
var focal_3d := 0.0
## Ours, Modern IAF's main view over several monitors (modern-iaf/flight/monitor_window.gd spread): the share of the
## window's width the 3D cockpit's zoom angles span (the game's own monitor's), so the wider window shows a wider view
## at the same scale; 1 in one window on one monitor.
static var view_share := 1.0
## Ours, the 3D cockpit's widest view (zoom at ZOOM_MIN, the default): this many degrees across the viewport, so the
## HUD and the whole front panel show looking ahead (the user's pick of 2026-11-08 from 75 / 85 / 90°; DCS's F-16C
## shows about 78°, docs/cockpit.md).
const VIEW_3D_WIDE_DEG := 85.0
## Ours, the 3D cockpit's look-down with the head straight ahead (the original's VIEW_LOOK_DOWN_DEG is 5.5°): a
## seated eye rests about 15° below the horizontal (inferred), and 12° shows the MFDs and gauges whole.
const VIEW_3D_LOOK_DOWN_DEG := 12.0

## Ours, the 3D cockpit's narrowest view with the mouse look (Settings.cockpit_mouse_look): this many degrees across
## the viewport, the MFDs' pages readable from the seat (inferred).
const VIEW_3D_NARROW_DEG := 20.0

## Ours, the 3D cockpit's zoom out past the wide view: this much zoom below ZOOM_MIN (4 steps of the keys / wheel) to
## Settings.cockpit_widest_deg() across the viewport (Modern IAF's 100°, docs/views.md §4.4).
const ZOOM_OUT := 0.2


## The zoom's lower bound: ZOOM_MIN (the wide view); in the 3D cockpit, where Settings.cockpit_widest_deg() is wider
## than the wide view, ZOOM_OUT below it.
func zoom_floor() -> float:
	return ZOOM_MIN - ZOOM_OUT if three_d() and Settings.cockpit_widest_deg() > VIEW_3D_WIDE_DEG else ZOOM_MIN


## The zoom's upper bound: ZOOM_MAX (the true size); with the mouse look in the 3D cockpit as far again beyond it,
## on to the narrow view (view_3d_focal).
func zoom_limit() -> float:
	return ZOOM_MAX + (ZOOM_MAX - ZOOM_MIN) if three_d() and Settings.cockpit_mouse_look() else ZOOM_MAX


## The 3D cockpit's focal length (px): the zoom keys / wheel (zoom, ZOOM_MIN..ZOOM_MAX) step from the wide view
## (VIEW_3D_WIDE_DEG) to the true-size one (true_scale_focal), evenly in the focal length's ratio; beyond ZOOM_MAX
## (zoom_limit) on to the narrow view (VIEW_3D_NARROW_DEG) the same way; below ZOOM_MIN (zoom_floor) out to the widest
## view (Settings.cockpit_widest_deg) the same way.
func view_3d_focal(seat := false) -> float:
	if focal_3d > 0.0 and not seat:
		return focal_3d
	var w := get_viewport_rect().size.x / 2.0 * view_share
	var wide := w / tan(deg_to_rad(VIEW_3D_WIDE_DEG) / 2.0)
	var narrow := w / tan(deg_to_rad(VIEW_3D_NARROW_DEG) / 2.0)
	if zoom < ZOOM_MIN:  # zoomed out past the wide view (zoom_floor), on to the widest, the same way
		var widest := w / tan(deg_to_rad(maxf(Settings.cockpit_widest_deg(), VIEW_3D_WIDE_DEG)) / 2.0)
		return wide * pow(widest / wide, minf((ZOOM_MIN - zoom) / ZOOM_OUT, 1.0))
	var t := clampf((zoom - ZOOM_MIN) / (ZOOM_MAX - ZOOM_MIN), 0.0, 2.0)
	# The true size kept between the wide and the narrow view, so each zoom step narrows the view: where the true size
	# was wider than the wide view (a big or low-density screen; 72 dpi where macOS does not know the display's size)
	# zooming in first widened the view, then narrowed it (the Mac play test's P1 of 2026-11-11). Where it is narrower
	# than the narrow view the view reaches the narrow end at ZOOM_MAX and holds there.
	var true_f := clampf(true_scale_focal(), wide, narrow)
	if t <= 1.0:
		return wide * pow(true_f / wide, t)
	return true_f * pow(narrow / true_f, t - 1.0)


## Ours, the 3D cockpit's true-size view (cockpit3d.gd, zoomed fully in): the eye VIEW_DISTANCE_M from the screen
## (inferred: a desk monitor or a laptop at arm's length), so the world and the cockpit show at their true angular size.
const VIEW_DISTANCE_M := 0.6
## A screen whose density the system does not give: a 96 dpi desktop's.
const FALLBACK_DPI := 96.0

## The screen's density for true_scale_focal (0: to read) and the window's place and size it was read at. Asking the
## OS costs about 130 µs (X11) and the 3D cockpit asks 40 times a frame, so it is read again only when the window has
## moved (perhaps to another screen) or changed size, or its screen's DPI changed (the OS's notice).
var _dpi := 0.0
var _dpi_at := Rect2i()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_DPI_CHANGE:
		_dpi = 0.0


## The 3D cockpit's focal length (px of this viewport): the viewing distance in the screen's pixels. The screen's
## density (DisplayServer.screen_get_dpi, physical px per inch) gives px per metre; the viewport's px per window px
## scales it when the window's content is stretched.
func true_scale_focal() -> float:
	var win := get_window()
	var at := Rect2i(win.position, win.size)
	if _dpi <= 0.0 or at != _dpi_at:
		_dpi_at = at
		_dpi = float(DisplayServer.screen_get_dpi(win.current_screen))
		if _dpi <= 0.0:
			_dpi = FALLBACK_DPI
	var k := get_viewport_rect().size.x / maxf(float(win.size.x), 1.0)
	return VIEW_DISTANCE_M * _dpi / 0.0254 * k


## The panel art for FUN_0052e750 (null: no art, the viewport is 480 rows) and its per-column D cache.
var _panel_img: Image
var _col_d := {}


## The original viewport's projection centre: the middle of the viewport rows [0, view_bottom()) and the
## screen's centre column (FUN_00413f90), placed like the 2D art (relative to the panel top, unpanned).
func projection_centre() -> Vector2:
	var main_y: float = layout.get("PANEL", {}).get("MainOffsetY", 190)
	return Vector2(size.x / 2, panel_top() + (view_bottom() / 2.0 - main_y) * ui_scale())


## Bottom row of the original 3D viewport (FUN_0051f610, cockpit views): min(480, (D + MainOffsetY + 7 +
## vpan) & ~7), D = FUN_0052e750(pan) = the larger D of the panel columns under the two screen edges (panel x
## = pan + 640 and pan + 1280). A turned head moves the projection centre with it.
func view_bottom() -> float:
	if _panel_img == null:
		return 480.0
	var hp := head_pan()
	var pan := -int(hp.x)
	var main_y := int(layout.get("PANEL", {}).get("MainOffsetY", 190))
	var d := maxi(_column_d(pan + 640), _column_d(pan + 1280))
	return minf(480.0, (d + main_y + 7 + int(hp.y)) & ~7)


## D of one panel column x (FUN_0052e750): the panel row below the column's lowest transparent pixel inside
## its 320-px slice (slices start at {MaskOffsetY1, MaskOffsetY2, 0, 0, MaskOffsetY2, MaskOffsetY1}), the
## slice top if none; a column off the six slices gives PanelHeight + 1.
func _column_d(x: int) -> int:
	var p: Dictionary = layout.get("PANEL", {})
	var slice := x / 320
	if slice < 0 or slice > 5 or x % 320 < 0:
		return int(p.get("PanelHeight", 352)) + 1
	if _col_d.has(x):
		return _col_d[x]
	var a: float = layout.get("image_scale", 1)
	var y1: float = p.get("MaskOffsetY1", 0)
	var y2: float = p.get("MaskOffsetY2", 0)
	var top := int([y1, y2, 0.0, 0.0, y2, y1][slice])
	var col := top
	for y in range(int(_panel_img.get_height() / a) - 1, top - 1, -1):
		if _panel_img.get_pixel(mini(int((x + 0.5) * a), _panel_img.get_width() - 1), int((y + 0.5) * a)).a < 0.5:
			col = y + 1
			break
	_col_d[x] = col
	return col


func _load_panel_mask() -> void:
	_col_d.clear()
	_panel_img = tex.PANEL.get_image() if tex.has("PANEL") else null
	if _panel_img != null and _panel_img.is_compressed():
		_panel_img.decompress()


## dash()'s glass test as last made: [screen, position, glass] and its answer.
var _dash_key := []
var _dash_off_glass := false


## The HUD is the helmet display (FUN_00530b70, docs/cockpit.md "HUD dash repeater"): `[HUD] Dash` 1, the
## cockpit drawn, and the panel panned ≥ 250 px aside or ≥ 200 px down.
## Ours, the 3D cockpit with a combiner glass (hud_on_glass): only while no part of that glass is on the screen, so
## the HUD stays on its glass whenever the glass shows (looking down at the dash, aside at the consoles: the Mac play
## test's finding 10; the pan's bounds moved it to the helmet with the glass still in view). Without a glass (the
## F-35I's helmet display) the pan's rule.
func dash() -> bool:
	if view_mode != 0 or int(layout.get("HUD", {}).get("Dash", 0)) != 1:
		return false
	if three_d() and hud_on_glass:
		var screen := get_viewport_rect()
		# The glass clipped against the screen once while neither moves (15–19 calls a frame).
		var key := [screen, global_position, hud_clip]
		if key != _dash_key:
			_dash_key = key
			var glass := PackedVector2Array()
			for p in hud_clip:
				glass.append(p + global_position)
			var r := PackedVector2Array(
				[screen.position, Vector2(screen.end.x, 0), screen.end, Vector2(0, screen.end.y)]
			)
			_dash_off_glass = glass.size() < 3 or Geometry2D.intersect_polygons(glass, r).is_empty()
		return _dash_off_glass
	var hp := head_pan()
	return absf(hp.x) >= 250.0 or hp.y >= 200.0


## Original screen point of the helmet display's centre.
const DASH_CENTRE := Vector2(320, 220)


## The HUD centre (cx, cy) = R+0x2768 / +0x276c in screen pixels (the cockpit's parent): (320 − pan,
## MainOffsetY − CenterY + vpan), i.e. CenterY above the panned panel top; the helmet display's (320, 220)
## unpanned.
func hud_centre_screen() -> Vector2:
	var s := ui_scale()
	if dash():
		if three_d():  # ours: the helmet's cross on the camera axis, the helmet's line of sight (views.gd padlock_raise)
			return projection_centre()
		var main_y: float = layout.get("PANEL", {}).get("MainOffsetY", 190)
		return Vector2(size.x / 2 + (DASH_CENTRE.x - 320.0) * s, panel_top() + (DASH_CENTRE.y - main_y) * s)
	var pan := view_shift if three_d() else head_pan() * s  # the 3D cockpit: the HUD on the nose (cockpit3d.gd)
	return Vector2(size.x / 2, panel_top() - float(layout.get("HUD", {}).get("CenterY", 0)) * s) + pan


## Top of the panel in screen pixels. The forward view shows only the top part of the
## panel (pushed down by MainOffsetY, like the original); the down view shows all of it.
func panel_top() -> float:
	var p: Dictionary = layout.get("PANEL", {})
	if three_d():  # no panel art: the projection centre (the eye's line 5.5° under the nose) in the screen's middle
		return size.y / 2.0 - (view_bottom() / 2.0 - float(p.get("MainOffsetY", 190))) * ui_scale()
	var height: float = p.get("PanelHeight", 352)
	var shown: float = height - p.get("MainOffsetY", 190) * (1.0 - panel_shift)
	return size.y - shown * ui_scale()


## Panel-space point (original pixels) to screen.
func panel_to_screen(x: float, y: float) -> Vector2:
	var s := ui_scale()
	return Vector2(size.x / 2 + (x - PANEL_CENTRE_X) * s, panel_top() + y * s)


## Screen position of the HUD boresight (where the aircraft nose points).
func boresight() -> Vector2:
	var h: Dictionary = layout.get("HUD", {})
	return Vector2(size.x / 2, view_y(panel_top() - h.get("BorePositionY", 135) * ui_scale()))


## A screen row placed for the original projection (the HUD layout's boresight, gun cross) → the row of the same
## direction under the current focal length (Real HUD view; unchanged with the original's).
func view_y(y: float) -> float:
	var c := projection_centre().y
	var f0 := VIEW_WIDTH / 2.0 / tan(deg_to_rad(VIEW_FOV_DEG) / 2.0) * ui_scale()
	return c + (y - c) * focal_length() / f0


## One PgUp/PgDn step: a tenth of the panel's travel (positive = show more panel).
const PANEL_STEP := 0.1


## Move the panel by `steps` PgUp/PgDn steps (animated).
func slide_panel(steps: int) -> void:
	panel_target = clamp(snappedf(panel_target + steps * PANEL_STEP, PANEL_STEP), 0.0, 1.0)


## V (ours): the whole panel, or from there none (animated). Held longer than GLANCE_S, its release returns the
## panel to where it was: from the forward view, a glance down at the panel and up again.
func toggle_panel() -> void:
	_glance_from = panel_target
	_glance_at = Time.get_ticks_msec()
	panel_target = 0.0 if panel_target >= 1.0 else 1.0


func release_panel() -> void:
	if _glance_from >= 0.0 and Time.get_ticks_msec() - _glance_at >= GLANCE_S * 1000.0:
		panel_target = _glance_from
	_glance_from = -1.0


## Ours, the F-15I's, one for both displays: the HSI's steer mode (f15/hsi.gd MODES) and course, deg; the attitude
## and heading source (the ADI's PB4: false INS, true AHRS) with the AHRS heading, deg grid; the CAS BIT's state
## (IafFlight.f15_systems bit).
var hsi_mode := 4
var hsi_crs := 0.0
var att_ahrs := false
var ahrs_hdg := 0.0
## The HSI's command heading (its marker; magnetic as the card).
var hsi_hdg := 0.0
var cas_bit := 0

## The VTRS recording last frame (the flight recorder keeps each start and stop).
var _vtrs_rec := false
## A V press held this long (s) is a glance; shorter is a tap (the jump stays).
const GLANCE_S := 0.3
var _glance_from := -1.0
var _glance_at := 0


func _process(delta: float) -> void:
	_lag_dt = delta
	if mpd != null:
		mpd.tick(delta)
		if ufc != null and state.has("ins"):
			ins15 = ufc.f15_step(delta, _ufc15_nav())
		# the store's master mode when it changes (INST, the HUD panel's, stays until then)
		var g: int = ClassDB.class_call_static("IafMpd", "master_of", int(weapons.get("master", 0)))
		if not weapons.is_empty() and g != _mpd_master:
			_mpd_master = g
			hud_vi = hud_vi and g == 1
			mpd.set_master(g)
		# The A/G radar's take command refused in A/A priority or within 15 s of release (IafMpd set_ag_refusal).
		var ag: Dictionary = weapons.get("ag", {})
		var ttr = ag.get("delivery", {}).get("ttr")
		if ttr == null:
			ttr = float(ag.get("ttg", -1.0)) if ag.get("off", false) else -1.0
		mpd.set_ag_refusal(bool(radar.get("aa", false)), float(ttr))
		# Ours, the formats' own time (IafMpd tick_formats): BIT's tests, the VTRS (weapon consent: the trigger held in
		# A/G; AUTO: the gun selected with a radar target within 10 NM, TO 1F-15E-1 p. 1-136).
		var lock_m := float(radar.get("lock_m", -1.0))
		var gun_close: bool = int(weapons.get("selected", -1)) == 9 and lock_m >= 0.0 and lock_m <= 18520.0
		mpd.tick_formats(delta, damage_flags, bool(weapons.get("firing", false)) and _mpd_master == 2, gun_close)
		var rec := bool(mpd.vtrs().recording.any)
		if rec != _vtrs_rec:
			_vtrs_rec = rec
			preload("res://shared/cockpit/f15_mpd.gd").blackbox(self, {"event": "vtrs", "recording": rec})
	panel_shift = move_toward(panel_shift, panel_target, PANEL_SLIDE_SPEED * delta)
	position = (view_shift if three_d() else head_pan() * ui_scale()) if view_mode == 0 else Vector2.ZERO
	# The mission computer draws the HUD's symbology. Ours, the full MFD view (focal_3d): the display alone, without the
	# look-down readout or the helmet's symbols over its buttons.
	# On the emergency generator alone the HUD is lit only when the jet's emer_gen_lit lists it (the F-15I's does not:
	# TO 1F-15E-1 p. 3-23, only the front MPCD is powered).
	var hud_dark: bool = state.get("emer_gen_only", false) and not state.get("emer_gen_hud", true)
	hud.visible = view_mode != 2 and up("mmc") and focal_3d == 0.0 and not hud_dark
	for m in mfds + [pcd, _pcd_sheen]:
		if m != null:
			# The PCD's portal nodes keep the pages only; unpowered, the screens stay dark (their black ground).
			m.visible = view_mode == 0 and (pcd == null or m not in mfds) and up("mfd")
	_update_compasses()
	_update_instruments()
	_update_hud_mask()
	queue_redraw()
	hud.queue_redraw()


## Ours, the 3D cockpit (Extras "Cockpit": 3D, cockpit3d.gd): the combiner glass's outline seen from the eye
## (px in this node), which the HUD is clipped to; null with the 2D panel. The panel art, needles and lamps are then
## not drawn (the 3D model shows them) and the MFD nodes draw into the 3D screens.
var hud_clip = null
## The 3D cockpit has a combiner glass (cockpit3d.gd); false for a helmet display only (the F-35I), whose look-aside
## mode keeps the head pan's rule in dash().
var hud_on_glass := false
## Ours, the 3D F-16's HMCS SYM INT knob (cockpit3d_controls.gd): off, the helmet display (dash) shows nothing.
var helmet_power := true
## Ours, the 3D cockpit with a combiner glass (cockpit3d.gd _sight_in_cockpit): the helmet looks into the cockpit (the
## rail, the consoles), and its display blanks there, as the JHMCS's cockpit blanking (docs/real-hud.md "DASH helmet").
var helmet_blanked := false


## The helmet display dark: switched off, or blanked looking into the cockpit.
func helmet_dark() -> bool:
	return not helmet_power or helmet_blanked


## Ours, Modern IAF's F-16s: the night-vision goggles (IafGoggles, terrain_view.gd _goggles_key; modern-iaf/docs/
## cockpit.md §5.5), null until their key is first pressed; while down the helmet display shows no symbols.
var goggles: RefCounted
## The 3D cockpit's shift of the HUD with the head (px): where the nose is on the screen against where it is with the
## head straight ahead, so the HUD stays on its glass (the 2D panel pans by head_pan instead).
var view_shift := Vector2.ZERO
var _hud_mask: ShaderMaterial


func three_d() -> bool:
	return hud_clip != null


## The HUD and its outer layer drawn through hud_glass.gdshader with hud_clip's corners (everywhere while the helmet
## display draws). Drawn over the scene (blend_mix): until 2026-11-11 Modern IAF's HUD was added to the scene's light
## (blend_add), and its P43 green over the bright sky came out as a white core (the Mac play test; docs/real-hud.md).
func _update_hud_mask() -> void:
	# Modern IAF's bisect switch "glass" (Settings.safe_off): the HUD drawn plain and unclipped.
	if hud_clip == null or Settings.safe_off("glass"):
		if _hud_mask != null:
			for n in [hud, hud.outer]:
				n.material = null
			_hud_mask = null
		return
	if _hud_mask == null:
		_hud_mask = ShaderMaterial.new()
		_hud_mask.shader = load(HUD_GLASS)
		for n in [hud, hud.outer]:
			n.material = _hud_mask
	var view := get_viewport_rect().size
	var pts := PackedVector2Array()
	for p in hud_clip.slice(0, 32):
		pts.append((p + global_position) / view)
	var n := pts.size()
	_hud_mask.set_shader_parameter("count", 0 if dash() else (n if n >= 3 else -1))
	pts.resize(32)
	_hud_mask.set_shader_parameter("corners", pts)


const HUD_GLASS := "res://shared/cockpit/hud_glass.gdshader"

## Ours, "Better cockpit" turning_compass (compass.gd): the panel compasses turn with the heading; made on first
## use, hidden while off (the static art shows).
var compasses: Array = []


func _update_compasses() -> void:
	var on := view_mode == 0 and not three_d() and Settings.better_cockpit_on("turning_compass")
	if on and compasses.is_empty():
		for spec in Compass.instruments(Settings.cockpit_folder(cockpit_dir)):
			var n := Compass.new()
			n.setup(self, spec)
			add_child(n)
			move_child(n, hud.get_index())  # under the HUD (the helmet display may cross the panel)
			compasses.append(n)
	if compasses.is_empty():
		return
	var nav: Dictionary = Hud.nav_cues(state, waypoints, current_waypoint)
	# The course: the leg from the previous waypoint to the current one (from the jet on the first leg).
	var course: float = nav.bearing_deg
	if current_waypoint > 0 and current_waypoint < waypoints.size():
		var d: Vector2 = waypoints[current_waypoint].world - waypoints[current_waypoint - 1].world
		if d != Vector2.ZERO:
			course = rad_to_deg(atan2(d.x, d.y))
	for n in compasses:
		n.visible = on
		if on:
			n.update(true_deg(float(state.heading)), true_deg(nav.bearing_deg), true_deg(course))


## Ours, "Better cockpit" aoa_indexer / standby_instruments / warning_lamps (instruments.gd): one node for the
## cockpit's entries, made on first use; it draws only the items that are on.
var better_instruments: Control


func _update_instruments() -> void:
	if better_instruments == null:
		var specs: Array = Instruments.instruments(Settings.cockpit_folder(cockpit_dir))
		if specs.is_empty() or not Settings.better_cockpit:
			return
		better_instruments = Instruments.new()
		better_instruments.setup(self, specs)
		add_child(better_instruments)
		move_child(better_instruments, hud.get_index())  # under the HUD symbology
	better_instruments.visible = view_mode == 0 and not three_d()
	better_instruments.refresh()


## The panel's screen shift for the head angles (original pixels): pan = 1920 / AzimutAngleDeg (rad) · yaw,
## vpan = (PanelHeight + [HUD] CenterY) / ElevationAngleDeg (rad) · pitch, vpan ≥ 480 − MainOffsetY −
## PanelHeight (and ≥ −MainOffsetY · (1 − panel_shift), ours, unless `original_bound`); the panel moves left by pan
## and down by vpan.
func head_pan(original_bound := false) -> Vector2:
	if head == Vector2.ZERO:
		return Vector2.ZERO
	var p: Dictionary = layout.get("PANEL", {})
	var az := deg_to_rad(float(p.get("AzimutAngleDeg", 90.0)))
	var el := deg_to_rad(float(p.get("ElevationAngleDeg", 15.0)))
	var ph := float(p.get("PanelHeight", 352))
	var pan := roundf(1920.0 / az * head.x)
	var main_y := float(p.get("MainOffsetY", 190))
	# Ours: the panel raised (panel_shift) rises less with the head, so its bottom row never leaves the screen's bottom
	# (the world showed under the art); with panel_shift 0 the original's bound alone.
	var vpan := maxf(
		roundf((ph + float(layout.get("HUD", {}).get("CenterY", 0))) / el * head.y),
		maxf(480.0 - main_y - ph, -INF if original_bound else -main_y * (1.0 - panel_shift))
	)
	return Vector2(-pan, vpan)


## The cockpit camera's pitch (rad) for the head angles `h`: FUN_00585270, max(head pitch − 5.5°, 0.1·(|yaw| − 90°)),
## so −9° at most looking ahead. Ours: where the raised panel's bound (head_pan) holds the panel lower than the
## original's bound would, the camera takes the head pitch that pans the panel that far, so the world stops with the
## panel and HUD (the HUD's symbols stay on the world) instead of looking further down; with the original's bound in
## force the original's pitch.
func view_pitch(h: Vector2) -> float:
	var hy := h.y
	var vpan := head_pan().y
	if vpan != head_pan(true).y and not three_d():
		var p: Dictionary = layout.get("PANEL", {})
		var el := deg_to_rad(float(p.get("ElevationAngleDeg", 15.0)))
		hy = vpan * el / (float(p.get("PanelHeight", 352)) + float(layout.get("HUD", {}).get("CenterY", 0)))
	return maxf(hy - deg_to_rad(VIEW_LOOK_DOWN_DEG), 0.1 * (absf(h.x) - PI / 2.0))


func _draw() -> void:
	if layout.is_empty():
		return
	if view_mode != 0 or three_d():
		if _lens != null:
			_lens.visible = false
		_draw_console()
		return
	var s := ui_scale()
	_draw_adi(s)
	_draw_standby_horizon(s)
	# The tapes (FUN_005280b0 / FUN_00528270): the window shows the tape's middle at 0, moved Height / 60000 px per
	# ft/min (vario, up for a climb) and Height / 50 px per degree of AoA (S+0x50, down), truncated.
	var vario: Dictionary = layout.get("PANELVARIO", {})
	_draw_tape("PANELVARIO", -int(state.vs_fpm * float(vario.get("Height", 0)) / 60000.0), s)
	var aoa: Dictionary = layout.get("PANELAOA", {})
	_draw_tape("PANELAOA", int(float(aoa.get("Height", 0)) * 0.02 * state.aoa), s)

	var p: Dictionary = layout.PANEL
	if tex.has("PANEL"):
		var tl := panel_to_screen(0, 0)
		var art_scale: float = layout.get("image_scale", 1)
		var width: float = tex.PANEL.get_width() / art_scale
		if night and tex.has("PANEL_NIGHT"):
			draw_texture_rect(tex.PANEL_NIGHT, Rect2(tl, Vector2(width, p.PanelHeight) * s), false)
		else:
			draw_texture_rect(tex.PANEL, Rect2(tl, Vector2(width, p.PanelHeight) * s), false, _night_mod("PANEL"))

	_draw_lights(s)
	_draw_panel_rwr(s)
	_draw_needle("SPEEDCLOCK", state.tas_kt, s)
	# The altimeter (FUN_00527c10) ignores FullClock: a long needle at one turn per 1000 ft and one 3 px shorter at
	# one turn per 10,000 ft.
	# Better metric_gauges: metres on the MiGs' metric faces (gauges.gd altitude).
	var alt := Gauges.altitude(self)
	_draw_needle("ALTITUDELOCK", alt, s, 1000.0)
	_draw_needle("ALTITUDELOCK", alt, s, 10000.0, 3.0)
	# Engine needles [THROTTLE, RPM, TEMP] left then right (the *SECONDARY needles, twin-engine cockpits); the
	# Better cockpit's values where its items are on (gauges.gd).
	var en := Gauges.engine_needles(state)
	for e in 2:
		var sfx := "SECONDARY" if e == 1 else ""
		_draw_needle("THROTTLECLOCK" + sfx, en[3 * e], s, Gauges.needle_full("THROTTLECLOCK" + sfx, layout))
		_draw_needle("RPMCLOCK" + sfx, en[3 * e + 1], s)
		_draw_needle("TEMPCLOCK" + sfx, en[3 * e + 2], s)
	# Better dials_by_label (and the MiG dial items): those needles on the dials their labels name instead
	# (gauges.gd DIALS).
	for d in Gauges.dial_needles(self):
		var g: Dictionary = layout[d.style]
		var at := panel_to_screen(d.centre.x, d.centre.y)
		var tip: Vector2 = at + Vector2(sin(d.angle), -cos(d.angle)) * float(d.r) * s * 0.9
		draw_line(at, tip, _colorref(int(g.NeedleColor)), max(1.0, g.NeedleWidth * s * 0.6), true)
	# FUELCLOCK "LBS x1000 TOTAL INTERNAL" (the fill), VARIOCLOCK "CLIMB 1000 FT/MIN".
	_draw_needle("FUELCLOCK", Gauges.fuel_fill(state), s)
	Gauges.draw(self, s)
	_draw_needle("VARIOCLOCK", state.vs_fpm, s)
	var fuel: Dictionary = layout.get("FUELDIGITAL", {})
	if fuel.get("Active", 0) == 1:
		var col := Color8(int(fuel.ColorR), int(fuel.ColorG), int(fuel.ColorB))
		var font := digits_font()
		draw_string(
			font,
			panel_to_screen(fuel.OffsetX, fuel.OffsetY + 9),
			"%05d" % int(state.fuel_lbs),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			maxi(int(11 * s), 1),
			col
		)
	# Ours: a digital throttle (an extra cockpit without a throttle clock, e.g. the F-35I's display): percent of the
	# lever, AB in afterburner.
	var thr: Dictionary = layout.get("THROTTLEDIGITAL", {})
	if thr.get("Active", 0) == 1:
		var col := Color8(int(thr.ColorR), int(thr.ColorG), int(thr.ColorB))
		var t := "%3d%s" % [int(round(state.throttle * 100.0)), " AB" if float(state.get("afterburner", 0)) > 0 else ""]
		draw_string(
			digits_font(),
			panel_to_screen(thr.OffsetX, thr.OffsetY + 9),
			t,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			maxi(int(11 * s), 1),
			col
		)

	_draw_decoy_counters(s)
	_draw_console()
	if tex.has("HUD"):
		var h: Dictionary = layout.HUD
		var w: float = h.Width * s
		var hh: float = h.Height * s
		draw_texture_rect(tex.HUD, Rect2(size.x / 2 - w / 2, panel_top() - hh, w, hh), false, _night_mod("PANEL"))


## Chaff / flare counters (FUN_0052eab0): "%03d" of stores stations 10 / 11 at [CHAFF] / [FLARE]
## OffX / OffY (default 36 / 36), Arial h10 w5, pale yellow 0xb3ffff = RGB(255, 255, 179), top-left.
func _draw_decoy_counters(s: float) -> void:
	if weapons.is_empty() or layout.has("PCD"):  # ours: the F-35I's display shows them (pcd.gd)
		return
	if _counter_font == null:
		_counter_font = Img.arial()
	var fs := int(round(10.0 / 1.15 * s))
	if fs < 1:
		return
	for pair in [["CHAFF", "chaff"], ["FLARE", "flares"]]:
		var c: Dictionary = layout.get(pair[0], {})
		var at := panel_to_screen(float(c.get("OffX", 36)), float(c.get("OffY", 36)))
		draw_string(
			_counter_font,
			at + Vector2(0, _counter_font.get_ascent(fs)),
			"%03d" % int(weapons.get(pair[1], 0)),
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			fs,
			Color8(255, 255, 179)
		)


func _draw_console() -> void:
	if subtitles.is_empty() and time_factor <= 1:
		return
	var s := size.y / ORIGINAL_HEIGHT
	# CreateFontA(12, 4, …, "ARIAL"): a 12 px cell (em = 12 / 1.15) with a 4 px average character
	# width: Arial squeezed horizontally to that width.
	var em := 12.0 / 1.15
	if _console_font == null:
		_console_font = Img.arial()
		var avg: float = (
			(
				_console_font
				. get_string_size(
					"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ", HORIZONTAL_ALIGNMENT_LEFT, -1, 100
				)
				. x
			)
			/ 52.0
			/ 100.0
			* em
		)
		_console_squeeze = 4.0 / avg
	var fs := int(round(em * s))
	if fs < 1:
		return
	var left := size.x / 2 - 320.0 * s - position.x  # the message lines do not pan with the panel
	for n in subtitles.size():
		var pos := Vector2(left + 4 * s, (10 + 15 * n) * s + _console_font.get_ascent(fs) - position.y)
		draw_set_transform(pos, 0.0, Vector2(_console_squeeze, 1.0))
		draw_string(_console_font, Vector2.ZERO, subtitles[n], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, hud_colour())
	# Time compression (FUN_005201b0 @520414): "%1dX" (0x65c6c4) with TA_RIGHT at (630, 10), same font
	# and colour, while the rate is > 1.0.
	if time_factor > 1:
		var t := "%1dX" % time_factor
		var w := _console_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * _console_squeeze
		draw_set_transform(
			Vector2(left + 630 * s - w, 10 * s + _console_font.get_ascent(fs) - position.y),
			0.0,
			Vector2(_console_squeeze, 1.0)
		)
		draw_string(_console_font, Vector2.ZERO, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, hud_colour())
	draw_set_transform(Vector2.ZERO)


## rwrsymb.bmp glyph row (10 × 10 at (0, y)) per emitter bdb type code (FUN_00531470): SAM / AAA radars
## 290–390, aircraft 100–200; other types are not drawn.
const RWR_GLYPH := {
	290: 0,
	300: 10,
	310: 20,
	320: 30,
	330: 40,
	340: 50,
	360: 60,
	380: 60,
	390: 60,
	350: 70,
	150: 80,
	160: 90,
	180: 100,
	170: 110,
	120: 120,
	200: 120,
	110: 130,
	100: 140,
	130: 150,
	190: 150,
	140: 160
}
## The RWR distance scale: 37060 m (0x60c3d8 / 0x60c3e0) at the radius, farther emitters on the rim.
const RWR_RANGE := 37060.0


## The RWR symbols (FUN_00531470) on `ci` about `centre` with `radius` (the MFD page: (66,66) r 56; the panel
## dial: [PANELRWR] Center / Radius), `s` = canvas px per original px: heading-up, the active entries,
## launch-flag ones blinking at 300 ms. `blit` (src, dest, modulate) draws a symbol instead (the crisp MFD page).
func draw_rwr_symbols(ci: CanvasItem, centre: Vector2, radius: float, s: float, blit := Callable()) -> void:
	if not tex.has("RWRSYMB"):
		return
	var a: float = layout.get("image_scale", 1)
	var own: Vector2 = state.get("world", Vector2.ZERO)
	var hdg := deg_to_rad(float(state.heading))
	var blink_on := int(Time.get_ticks_msec() / 300) % 2 == 0
	for e in rwr:
		if not e.active or not RWR_GLYPH.has(int(e.type)):
			continue
		if e.launch and not blink_on:
			continue
		var off := rwr_offset(e.pos, own, hdg, radius)
		var src := Rect2(0, RWR_GLYPH[int(e.type)], 10, 10)
		var dest := Rect2(centre + (off - Vector2(5, 5)) * s, Vector2(10, 10) * s)
		if blit.is_valid():
			blit.call(src, dest, _night_mod("LIGHTSON"))
		else:
			ci.draw_texture_rect_region(
				tex.RWRSYMB, dest, Rect2(src.position * a, src.size * a), _night_mod("LIGHTSON")
			)


## An emitter's symbol centre from the dial centre (FUN_00531470 @53160d): heading-up, 37060 m = radius, the
## horizontal offset clamped to 37060 m, each axis truncated.
static func rwr_offset(pos: Vector2, own: Vector2, hdg: float, radius: float) -> Vector2:
	var k := RWR_RANGE / radius
	var sin_h := sin(hdg)
	var cos_h := cos(hdg)
	var dx: float = pos.x - own.x
	var dy: float = own.y - pos.y
	var d := sqrt(dx * dx + dy * dy)
	if d > RWR_RANGE:
		dx = dx / d * RWR_RANGE
		dy = dy / d * RWR_RANGE
	return Vector2(int((cos_h * dx + sin_h * dy) / k), int((cos_h * dy - sin_h * dx) / k))


## The panel RWR dial (FUN_00531330, [PANELRWR] Active): the symbols at Center with Radius; nothing with RWR
## damage (state+0x590 = damage flag 14).
func _draw_panel_rwr(s: float) -> void:
	var r: Dictionary = layout.get("PANELRWR", {})
	if int(r.get("Active", 0)) != 1 or (damage_flags.size() > 14 and damage_flags[14]):
		return
	draw_rwr_symbols(self, panel_to_screen(float(r.CenterX), float(r.CenterY)), float(r.Radius), s)


## One frame of a light (frames stacked under Top in the lights bitmap) at its panel position; ours: `Scale`
## draws it larger (a new cockpit's small lamps).
func _draw_light(l: Dictionary, frame: int, s: float) -> void:
	if int(l.get("Active", 0)) != 1 or not tex.has("LIGHTS"):
		return
	var a: float = layout.get("image_scale", 1)
	var w := float(l.Right) - float(l.Left)
	var h := float(l.Bottom) - float(l.Top)
	var src := Rect2(float(l.Left), float(l.Top) + frame * h, w, h)
	var t: Texture2D = tex.LIGHTS_NIGHT if night and tex.has("LIGHTS_NIGHT") else tex.LIGHTS
	draw_texture_rect_region(
		t,
		Rect2(panel_to_screen(l.OffsetX, l.OffsetY), Vector2(w, h) * s * float(l.get("Scale", 1.0))),
		Rect2(src.position * a, src.size * a)
	)


func _draw_lights(s: float) -> void:
	var dt := get_process_delta_time() * 1000.0
	for i in 9:
		var l: Dictionary = layout.get("LIGHT%03d" % i, {})
		if l.is_empty():
			continue
		var frame := 1 if indicators[i] else 0
		if int(l.get("Blink", 0)) == 1:
			# Blinking lights alternate dark / lit every 300 ms, starting dark.
			var b: Array = _blink.get(i, [0, 0.0])
			if indicators[i]:
				b[1] += dt
				if b[1] > 300.0:
					b[1] = 0.0
					b[0] = 1 - b[0]
			else:
				b = [0, 0.0]
			_blink[i] = b
			frame = b[0]
		_draw_light(l, frame, s)
	# Gear handle: steps one frame per AnimTime / AnimFrames ms toward its end frame.
	var hl: Dictionary = layout.get("LIGHT009", {})
	if not hl.is_empty():
		var frames := maxi(1, int(hl.get("AnimFrames", 2)))
		var target := frames - 1 if gear_handle_down else 0
		if _handle_frame < 0:
			_handle_frame = target
		var step_ms := float(int(float(hl.get("AnimTime", 2000)) / frames))
		if _handle_frame != target:
			_handle_ms += dt
			if _handle_ms >= step_ms:
				_handle_ms = 0.0
				_handle_frame += signi(target - _handle_frame)
		_draw_light(hl, _handle_frame, s)
	for j in 4:
		var sl: Dictionary = layout.get("SLIGHT%03d" % j, {})
		if not sl.is_empty():
			var v: int = gear_legs[j] if j < 3 else flaps_state
			_draw_light(sl, v if v >= 0 and v <= 2 else 0, s)


## The lens ADI ([LENHORIZON], FUN_005276f0): the ball shader (lens_adi.gdshader) on a 2R square behind the
## panel (show_behind_parent), seen through the panel's hole. Roll / pitch: the state's (S+0x10 / S+0xc).
var _lens: ColorRect


func _draw_adi(s: float) -> void:
	var a: Dictionary = layout.get("LENHORIZON", {})
	var on: bool = a.get("Active", 0) == 1 and tex.has("LENHORIZON")
	if on and _lens == null:
		_lens = ColorRect.new()
		_lens.show_behind_parent = true
		_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lens.material = ShaderMaterial.new()
		_lens.material.shader = load("res://shared/cockpit/lens_adi.gdshader")
		add_child(_lens)
	if _lens == null:
		return
	_lens.visible = on
	if not on:
		return
	var r := float(a.Radius)
	_lens.position = panel_to_screen(a.CenterX, a.CenterY) - Vector2(r, r) * s
	_lens.size = Vector2(2 * r, 2 * r) * s
	var m: ShaderMaterial = _lens.material
	m.set_shader_parameter("ball", tex.LENHORIZON)
	m.set_shader_parameter("radius", r)
	m.set_shader_parameter("factor", float(a.Factor))
	m.set_shader_parameter("roll", deg_to_rad(state.roll))
	m.set_shader_parameter("pitch", state.pitch)


## The panel horizon disc ([HORIZON] with OnMfd 0, FUN_005268b0): drawn under the panel, shown through its hole.
func _draw_standby_horizon(s: float) -> void:
	var h: Dictionary = layout.get("HORIZON", {})
	if h.is_empty() or int(h.get("OnMfd", 0)) != 0 or int(h.get("Active", 1)) != 1:
		return
	# The exe defaults (FUN_005228a0): ClockCenterX 0x3c0, ClockCenterY 0xbf (the Mirage leaves X empty).
	draw_horizon_disc(self, panel_to_screen(h.get("ClockCenterX", 960), h.get("ClockCenterY", 191)), s)


## The horizon disc of FUN_005268b0 mode 4 (the MFD ADI page FUN_00526fe0 draws the same), on `ci` (from its
## _draw) at `c`, `px` screen px per original px. Roll and pitch in whole degrees (truncated, mod 360; a pitch past
## ±90° folds over with the roll turned 180°); with sin / cos of the roll times [HORIZON] Scale, a point (x, y)
## maps to (sin·y + cos·x, cos·y − sin·x) + pitch / 2 · (sin, cos), truncated to pixels: 0.5 px per degree of
## pitch at Scale 1. Clipped to the ±Radius square: GndColor fill, the SkyColor rectangle (−30, 0)..(30, −90) above
## the horizon, outlined, and the 12 white lines (0x65cec0: four ground perspective lines, pitch ticks every 8°).
## `line_px` > 0: the lines that wide and antialiased (the crisp MFD page).
func draw_horizon_disc(ci: CanvasItem, c: Vector2, px: float, line_px := 0.0) -> void:
	var h: Dictionary = layout.get("HORIZON", {})
	var r := float(h.get("Radius", 40))
	var k := float(h.get("Scale", 1.0))
	var roll := int(state.roll) % 360
	var pitch := int(state.pitch) % 360
	if roll < 0:
		roll += 360
	if pitch < 0:
		pitch += 360
	if pitch > 90 and pitch < 270:
		pitch = 180 - pitch
		roll += 180
	elif pitch > 270:
		pitch -= 360
	var sn := sin(deg_to_rad(roll)) * k
	var cs := cos(deg_to_rad(roll)) * k
	var o := Vector2(int(pitch * sn * 0.5), int(pitch * cs * 0.5))
	var at := func(x: float, y: float) -> Vector2:
		return c + (Vector2(int(sn * y + cs * x), int(cs * y - sn * x)) + o) * px
	var box := Rect2(c - Vector2(r, r) * px, Vector2(2 * r, 2 * r) * px)
	var clip := PackedVector2Array(
		[box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	)
	ci.draw_rect(box, _colorref(int(h.get("GndColor", 0x9bb4))))
	var sky := PackedVector2Array([at.call(-30, 0), at.call(30, 0), at.call(30, -90), at.call(-30, -90)])
	for piece in Geometry2D.intersect_polygons(sky, clip):
		if piece.size() >= 3 and not Geometry2D.triangulate_polygon(piece).is_empty():
			ci.draw_colored_polygon(piece, _colorref(int(h.get("SkyColor", 0xa06cfc))))
	var lines := [sky[0], sky[1], sky[1], sky[2], sky[2], sky[3], sky[3], sky[0]]
	for l in HORIZON_LINES:
		lines.append(at.call(l[0], l[1]))
		lines.append(at.call(l[2], l[3]))
	for i in range(0, lines.size(), 2):
		for seg in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([lines[i], lines[i + 1]]), clip):
			if seg.size() >= 2:
				ci.draw_polyline(seg, Color.WHITE, line_px if line_px > 0.0 else maxf(1.0, px * 0.6), line_px > 0.0)


## The disc's white lines (0x65cec0, x0 y0 x1 y1): ground perspective lines, then pitch ticks (4 px = 8°).
const HORIZON_LINES := [
	[0, 0, 20, 6],
	[0, 0, -20, 6],
	[0, 0, 15, 15],
	[0, 0, -15, 15],
	[-3, -4, 3, -4],
	[-8, -8, 8, -8],
	[-3, -12, 3, -12],
	[-8, -16, 8, -16],
	[-3, 4, 3, 4],
	[-8, 8, 8, 8],
	[-3, 12, 3, 12],
	[-8, 16, 8, 16]
]


## The original MFD font (FUELDIGITAL, the MFD ADI page's numbers), loaded once.
func digits_font() -> Font:
	if mfd_font == null:
		mfd_font = Hud.load_original_font("mfd")
	return mfd_font if mfd_font != null else get_theme_default_font()


func _colorref(c: int) -> Color:
	# Win32 COLORREF is 0x00BBGGRR.
	return Color8(c & 0xff, (c >> 8) & 0xff, (c >> 16) & 0xff)


## Vertical tape (vario / AOA) behind a panel window: the PanelHeight rows from Height / 2 − PanelHeight / 2 +
## `shift`, clamped to the tape.
func _draw_tape(key: String, shift: int, s: float) -> void:
	var t: Dictionary = layout.get(key, {})
	if t.get("Active", 0) != 1 or not tex.has(key):
		return
	var tx: Texture2D = tex[key]
	var k := tx.get_height() / float(t.Height)
	var window: int = int(t.PanelHeight)
	var src_y: int = clampi(int(t.Height / 2.0) - int(window / 2.0) + shift, 0, int(t.Height) - window)
	draw_texture_rect_region(
		tx,
		Rect2(panel_to_screen(t.OffsetX, t.OffsetY), Vector2(t.Width, window) * s),
		Rect2(0, src_y * k, t.Width * k, window * k)
	)


## A needle's angle (rad) for `value` (FUN_00527e50: max(value · 2π / FullClock, 0) + AngleOffset — no needle turns
## below its zero, the vario rests at 0 in a descent); NAN when the gauge is inactive or Better dials_by_label
## moved it (gauges.gd). `full` > 0 replaces FullClock.
func needle_angle(key: String, value: float, full := 0.0) -> float:
	var g: Dictionary = layout.get(key, {})
	if g.get("Active", 0) != 1 or Gauges.replaced(self).has(key):
		return NAN
	return g.AngleOffset + maxf(value / (full if full > 0.0 else float(g.FullClock)) * TAU, 0.0)


## The drawn needles' angles this frame (the values `_draw` passes): {section: angle}.
func needle_angles() -> Dictionary:
	var out := {}
	var en := Gauges.engine_needles(state)
	var values := {"SPEEDCLOCK": state.tas_kt, "FUELCLOCK": Gauges.fuel_fill(state), "VARIOCLOCK": state.vs_fpm}
	for e in 2:
		var sfx := "SECONDARY" if e == 1 else ""
		values["THROTTLECLOCK" + sfx] = en[3 * e]
		values["RPMCLOCK" + sfx] = en[3 * e + 1]
		values["TEMPCLOCK" + sfx] = en[3 * e + 2]
	for k in values:
		var a := needle_angle(k, lagged(k, values[k]), Gauges.needle_full(k, layout))
		if not is_nan(a):
			out[k] = a
	var alt := needle_angle("ALTITUDELOCK", lagged("ALTITUDELOCK", Gauges.altitude(self)), 1000.0)
	if not is_nan(alt):
		out["ALTITUDELOCK"] = alt
	return out


## Ours, Better cockpit `smooth_needles` (docs/cockpit.md "Smooth needles"): the time constant (s) of the lag a
## needle follows its input with, as a real instrument's (inferred).
const NEEDLE_LAG_S := 0.3
var _lag := {}  # needle id -> [shown value, process frame]
var _lag_dt := 0.0  # this frame's delta (_process)


## The value the needle `id` shows for its input `value` this frame: the input itself, or with smooth_needles a
## first-order lag of it (frame-rate independent, advanced once per frame however often it is asked). A needle not
## shown in the last frame starts at its input.
func lagged(id: String, value: float) -> float:
	if not Settings.better_cockpit_on("smooth_needles"):
		return value
	var f := Engine.get_process_frames()
	var e: Array = _lag.get(id, [value, -2])
	if f - int(e[1]) > 1:
		e = [value, f]
	elif int(e[1]) != f:
		e = [lerpf(value, e[0], exp(-_lag_dt / NEEDLE_LAG_S)), f]
	_lag[id] = e
	return e[0]


## `full` > 0 replaces the gauge's FullClock; `shorter` px off its Radius.
func _draw_needle(key: String, value: float, s: float, full := 0.0, shorter := 0.0) -> void:
	var angle := needle_angle(key, lagged(key, value), full)
	if is_nan(angle):
		return
	var g: Dictionary = layout[key]
	var c := panel_to_screen(g.OffsetX, g.OffsetY)
	var tip: Vector2 = c + Vector2(cos(angle), sin(angle)) * (float(g.Radius) - shorter) * s * 0.9
	var col := _colorref(int(g.NeedleColor))
	draw_line(c, tip, col, max(1.0, g.NeedleWidth * s * 0.6), true)
