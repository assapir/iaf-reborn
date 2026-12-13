# Modern IAF's second screen (modern-iaf/docs/cockpit.md §9; Preferences → Graphics "Second screen"): with a second
# monitor, a borderless window on it shows the jet's cockpit displays, as the exported displays of other sims: the
# MFDs ("mfds") or the moving map alone ("map"). It shows the pictures the 3D cockpit's screens already draw
# (cockpit3d.gd exported_displays: their SubViewports' textures), so nothing is drawn twice. The window never takes
# the focus: the keyboard stays with the jet. With one monitor or with the setting Off it is never made. Its mode is
# the one set when the flight starts (a change applies at the next flight).
extends Window

const Look := preload("../menu/look.gd")
## The gap between two displays side by side (px of screen 2).
const GAP := 24

var host: Node
var _pics: Array = []  # TextureRect per display shown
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


## The monitor the window goes to: the first that is not the game's.
static func screen_of(main: int) -> int:
	return 1 if main == 0 else 0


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
	var s := screen_of(DisplayServer.window_get_current_screen())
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
	while _pics.size() < shown.size():
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var at := AtlasTexture.new()
		at.filter_clip = true  # a cropped portal never samples its neighbour
		t.texture = at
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
