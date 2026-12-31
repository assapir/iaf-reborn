# Ours, Modern IAF's daylight look (Settings.real_look(); docs/rendering.md §1.11): what made the picture read
# as painted, set after photographs. By day only, faded out as the sun sets (`day`); the 1998 game, the night and the
# goggles keep theirs. Its parts (PARTS; tests switch them with use()):
#   light    less light without a direction outside: the shade is darker, and the sky's blue (terrain_view.gd);
#   camera   a photograph's contrast and calmer colours after the tone mapper (grade());
#   cockpit  the F-16s' cockpit: part of its flat fill from the canopy, a black footwell, calmer glass (cockpit3d.gd);
#   surface  the jets' baked contact shade and their paint's fine relief and sheen (dress()).
extends RefCounted

const SettingsBase := preload("res://shared/settings.gd")

const PARTS := ["light", "camera", "cockpit", "surface"]
## The ambient light's own part (RenderOptions.bounce(): the ground's and the haze's, from every side) times this; the
## sky's share stays, so the shade turns toward its blue. Sunlit grey paint to a cast shadow on it, as shown: 11 to 1;
## photographs of Sufas in flight 13 to 1 and more.
const AMBIENT := 0.7
## The Environment's adjustments after the tone mapper.
const CONTRAST := 1.05
const SATURATION := 0.88
## The sun's heights (°) over which the look comes in.
const RISE := Vector2(0.0, 4.0)
const AO_DIR := "res://shared/extra/models/ao"

static var parts := PARTS.duplicate()
static var day := 0.0
static var _dressed := []  # [weakref of a jet's MeshInstance3D, surface, its own override, the dressed material]
static var _graded := false


static func _settings() -> Node:
	return Engine.get_main_loop().root.get_node("Settings")


## How much of `part` shows now: 0 (off, at night) to 1.
static func amount(part: String) -> float:
	return day if part in parts else 0.0


## The sun at `el` degrees (terrain_view.gd's time of day); in tenths, so what follows it is not written every second.
static func sun_at(el: float) -> void:
	var was := day
	day = snappedf(smoothstep(RISE.x, RISE.y, el), 0.1) if _settings().real_look() else 0.0
	if (was > 0.0) != (day > 0.0):
		_show_paint()


## The camera's part on the flight's environment; nothing where the look never was on.
static func grade(env: Environment) -> void:
	var k := amount("camera")
	if k == 0.0 and not _graded:
		return
	_graded = k > 0.0
	env.adjustment_enabled = _graded
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = lerpf(1.0, CONTRAST, k)
	env.adjustment_saturation = lerpf(1.0, SATURATION, k)


## The contact shade of the model parsed in `state` from `path` (tools/bake_ao.py), onto its meshes' UV2 (x), which
## dress() reads: on the parse's thread, before the meshes are made.
static func shade(state: GLTFState, path: String) -> void:
	var file := SettingsBase.readable(AO_DIR.path_join(path.get_file().get_basename() + ".ao"))
	if not FileAccess.file_exists(file) or path.contains("/cockpit3d/"):  # the cockpits share the jets' names
		return
	var data := FileAccess.get_file_as_bytes(file)
	var at := 0
	for gm: GLTFMesh in state.get_meshes():
		var im := gm.mesh
		var surfaces := []
		for s in im.get_surface_count():
			var a := im.get_surface_arrays(s)
			var n: int = a[Mesh.ARRAY_VERTEX].size()
			var idx = a[Mesh.ARRAY_INDEX]
			var baked := data.decode_u32(at) if at + 4 <= data.size() else 0
			var corners: bool = baked != n and idx != null and baked == idx.size()  # tools/bake_ao.py
			if baked != n and not corners:
				push_warning("%s does not fit %s: no contact shade" % [file, path])
				return
			var uv2 := PackedVector2Array()
			uv2.resize(n)
			for i in baked:
				# Short of the ends: model_detail.gd's ramp repeats, and fully open skin (1.0) would read half dark.
				uv2[idx[i] if corners else i] = Vector2(clampf(data[at + 4 + i] / 255.0, 0.002, 0.998), 0.0)
			at += 4 + baked
			a[Mesh.ARRAY_TEX_UV2] = uv2
			surfaces.append([im.get_surface_primitive_type(s), a, im.get_surface_material(s), im.get_surface_name(s)])
		if im.get_blend_shape_count() > 0:
			continue
		im.clear()
		for s: Array in surfaces:
			im.add_surface(s[0], s[1], [], {}, s[2], s[3])
	state.set_meta("shaded", true)


## Gives the jet `model` (aircraft_model.gd, its materials settled) the surface part: its opaque paint through Model
## detail's shader with the baked shade.
static func dress(model: Node3D) -> void:
	if not _settings().real_look():
		return
	var detail: GDScript = load("res://shared/util/model_detail.gd")
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.material_override != null:
			continue
		for s in mi.mesh.get_surface_count():
			var own := mi.get_active_material(s)
			if own == null or own.resource_name.begins_with("ac_"):  # the seats' inside, seen in the cockpit
				continue
			var ao: bool = mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0
			var m: Material = detail.dressed(own, ao)
			if m != null:
				_dressed.append([weakref(mi), s, mi.get_surface_override_material(s), m])
	_show_paint()


## Takes the surface part off the jet `model` for good: its own paint again (a burned copy darkens that).
static func undress(model: Node) -> void:
	for d: Array in _dressed:
		var mi: MeshInstance3D = d[0].get_ref()
		if mi != null and (mi == model or model.is_ancestor_of(mi)):
			mi.set_surface_override_material(d[1], d[2])
			d[0] = weakref(null)


## Every dressed jet in the look's paint by day, in its own at night.
static func _show_paint() -> void:
	_dressed = _dressed.filter(func(d): return d[0].get_ref() != null)
	for d: Array in _dressed:
		d[0].get_ref().set_surface_override_material(d[1], d[3] if amount("surface") > 0.0 else d[2])


## Tests: the look with only `on` of PARTS in the flight `tv`, at once.
static func use(tv: Node, on: Array) -> void:
	parts = on.duplicate()
	_show_paint()
	tv._tod_t = -INF
