# Modern IAF's second screen (modern-iaf/docs/cockpit.md §9; Preferences → Graphics "Second screen"): with a second
# monitor, a borderless window on it shows the jet's cockpit displays, as the exported displays of other sims: the
# MFDs ("mfds") or the moving map alone ("map"). It shows the pictures the 3D cockpit's screens already draw
# (cockpit3d.gd exported_displays: their SubViewports' textures), so nothing is drawn twice. The window never takes
# the focus: the keyboard stays with the jet. A click on a display works it as a tap in the cockpit (the MFDs' push
# buttons by their labels, the F-35I's touch areas). With one monitor or with the setting Off it is never made. Its
# mode and monitor are the ones set when the flight starts (a change applies at the next flight).
extends Window

const Look := preload("../menu/look.gd")
## The gap between two displays side by side (px of screen 2).
const GAP := 24

var host: Node
var _pics: Array = []  # TextureRect per display shown
var _shown: Array = []  # this frame's displays (cockpit3d.gd exported_displays)
var _note: Label  # the one-line notice: the map shown on no display
var _lang := ""
var _map := false  # the mode set at the flight's start: the map alone


## True when this flight opens the window: the setting on, a second monitor and native windows.
static func wanted() -> bool:
	return (
		Settings.second_screen != "off"
		and DisplayServer.get_screen_count() >= 2
		and DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS)
	)


## The monitor the window goes to (Settings.second_screen_monitor `chosen`, -1 none chosen; `main` the game's, `count`
## the monitors connected): the chosen one while it is connected and not the game's, else the first that is not the
## game's. [monitor, the choice connected] (false: the Settings row's notice, the chosen monitor unplugged).
static func screen_of(chosen: int, main: int, count: int) -> Array:
	if chosen >= 0 and chosen < count and chosen != main:
		return [chosen, true]
	return [1 if main == 0 else 0, chosen < count]


func _init(h: Node) -> void:
	host = h
	_map = Settings.second_screen == "map"
	name = "SecondScreen"
	title = "Modern IAF"
	force_native = true
	unfocusable = true
	borderless = true
	transient = false
	exclusive = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	var s: int = screen_of(
		Settings.second_screen_monitor, DisplayServer.window_get_current_screen(), DisplayServer.get_screen_count()
	)[0]
	current_screen = s
	position = DisplayServer.screen_get_position(s)
	size = DisplayServer.screen_get_size(s)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_note = Label.new()
	_note.theme = Look.make()
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.set_anchors_preset(Control.PRESET_FULL_RECT)
	_note.add_theme_color_override("font_color", Look.MUTED)
	add_child(_note)


func _ready() -> void:
	# Its own swap chain without vsync: a vsynced second window waits for that monitor's refresh too, which can halve
	# the flight's frame rate (§9).
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED, get_window_id())


func _process(_delta: float) -> void:
	var c3d = host.get("cockpit_3d")
	var shown: Array = c3d.exported_displays(_map) if c3d != null else []
	_shown = shown
	while _pics.size() < shown.size():
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var at := AtlasTexture.new()
		at.filter_clip = true  # a cropped portal never samples its neighbour
		t.texture = at
		t.gui_input.connect(_tap.bind(t))
		add_child(t)
		_pics.append(t)
	var area := Vector2(size)
	var n := shown.size()
	var w := (area.x - GAP * maxi(n - 1, 0)) / maxi(n, 1)
	for i in _pics.size():
		var t: TextureRect = _pics[i]
		t.visible = i < n
		if not t.visible:
			continue
		var d: Array = shown[i]
		var at := t.texture as AtlasTexture
		at.atlas = d[0]
		at.region = d[1] if (d[1] as Rect2).size != Vector2.ZERO else Rect2(Vector2.ZERO, d[0].get_size())
		var b := clampf(float(d[2]), 0.0, 1.0)
		t.modulate = Color(b, b, b)
		t.position = Vector2((w + GAP) * i, 0)
		t.size = Vector2(w, area.y)
	if _lang != Settings.language:
		_lang = Settings.language
		_note.text = str(Settings.strings("res://menu/strings").get("second_screen_no_map", ""))
	_note.visible = n == 0 and c3d != null


## A left click on display picture `t`: the point in its texture's px (through the centred fit and the map's crop)
## given to the display's own tap (exported_displays); true when it hit.
func _tap(event: InputEvent, t: TextureRect) -> bool:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	var i := _pics.find(t)
	if i < 0 or i >= _shown.size():
		return false
	var region: Rect2 = (t.texture as AtlasTexture).region
	var k := minf(t.size.x / region.size.x, t.size.y / region.size.y)
	var f: Vector2 = (event.position - (t.size - region.size * k) / 2.0) / (region.size * k)
	if not (Rect2(0, 0, 1, 1).has_point(f) and _shown[i][3].call(region.position + f * region.size)):
		return false
	t.accept_event()
	return true
