# The small details of Modern IAF's F-16 cockpits (Settings.cockpit_details; modern-iaf/docs/cockpit.md §5.16), added
# to the finished cockpit (cockpit3d.gd setup), all made by tools/f16d/details.py beside the model:
#   <model>_details.glb   the screws' heads, the glareshield's cables, the right wall's
#                         fittings, the dials' glasses;
#   <model>_wear.ktx2, <model>_grain.png   the plates' greys, dust, worn paint and edges: in the baked light's pass;
#   <model>_glass.png     what the glasses and the displays mirror, by day;
#   <model>_seat_folds.ktx2   the seat's sheet with folds in its cloth, in the place of the model's.
extends RefCounted

const Img := preload("res://shared/util/img.gd")
const Gltf := preload("res://shared/util/gltf.gd")
const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")
const MARKS := preload("res://shared/cockpit/cockpit3d_marks.gdshader")
const GLASS := preload("res://shared/cockpit/cockpit3d_glass.gdshader")
## How much of a clear glass's mirror picture shows on the dials' covers and on the coated displays.
const DIAL := 0.8
const DISPLAY := 0.22
const SEAT := "pilot_seat"
## The glareshield's materials, by a word of their names, and the yellowish primer their edges are rubbed to.
const SHIELD := ["panelsMinor", "plain_4"]
const PRIMER := Vector3(0.20, 0.18, 0.11)

var _model: Node3D
var _fitting: StandardMaterial3D
var _glasses: Array[ShaderMaterial] = []
var _hosts := []  # [a display's material, the pass hung on it]
var _seats := []  # [a seat's material, its own sheet, the folded one]
var _worn: Array[ShaderMaterial] = []
var _on := true


## The details of the cockpit `n` (its files at `base`), `screens` its displays' materials: the materials that take the
## cockpit's fill; [] when the files are missing.
func setup(n: Node3D, base: String, screens: Array) -> Array:
	var m = Gltf.open(base + "_details.glb")
	if m == null:
		return []
	_model = Gltf.instance(m)
	n.add_child(_model)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var own := mi.mesh.surface_get_material(0) as StandardMaterial3D
		match mi.name:
			"DETAIL_marks":
				var marks := _material(MARKS)
				marks.set_shader_parameter("sheet", own.albedo_texture)
				mi.material_override = marks
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"DETAIL_fittings":
				_fitting = own
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # under the sill and the shield
				_fitting.roughness = 0.7
				_fitting.metallic_specular = 0.08
				_fitting.emission_enabled = true
				_fitting.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				_fitting.emission_texture = _fitting.albedo_texture
				_fitting.emission_energy_multiplier = _fitting.albedo_color.srgb_to_linear().r
			"DETAIL_glass":
				mi.material_override = _glass(base, _in(mi, n), DIAL)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wear := _blocks(base + "_wear.ktx2")
	var folds := _blocks(base + "_seat_folds.ktx2")
	var grain := Img.load_texture(base + "_grain.png", true)
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.material_override in screens:
			var pane := _glass(base, _in(mi, n), DISPLAY)
			mi.material_override.next_pass = pane
			_hosts.append([mi.material_override, pane])
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null:
				continue
			if mat.resource_name == SEAT and not _seats.any(func(e): return e[0] == mat):
				_seats.append([mat, mat.albedo_texture, folds])
			var p := mat.next_pass as ShaderMaterial
			if p == null or p in _worn or p.get_shader_parameter("light") == null:
				continue
			p.set_shader_parameter("wear", wear)
			p.set_shader_parameter("grain", grain)
			p.set_shader_parameter("paint", mat.albedo_color)
			p.set_shader_parameter("worn", 1.0)
			if SHIELD.any(func(w): return w in mat.resource_name):
				p.set_shader_parameter("bare", PRIMER)
			_worn.append(p)
	_dress(true)
	return [_fitting]


func _dress(folded: bool) -> void:
	for e in _seats:
		e[0].albedo_texture = e[2] if folded else e[1]
		if e[0].emission_texture != null:  # the cockpit's fill
			e[0].emission_texture = e[0].albedo_texture


## A sheet kept as ready BC7 blocks with their mipmaps.
static func _blocks(path: String) -> ImageTexture:
	var img := Image.new()
	img.load_ktx_from_buffer(FileAccess.get_file_as_bytes(Settings.readable(path)))
	return ImageTexture.create_from_image(img)


## The cockpit's fill, as the fittings have it (cockpit3d.gd _lighting), on what the glasses mirror, which is a daylight
## picture: it fades with the day, and `night` (the cockpit's lamps in place of the sun) has none.
func light(night: bool) -> void:
	var c := Vector3(_fitting.emission.r, _fitting.emission.g, _fitting.emission.b)
	var day := 0.0 if night else smoothstep(0.05, 0.4, c[c.max_axis_index()])
	for g in _glasses:
		g.set_shader_parameter("sky", c * day)


## The details shown or not (the pictures and the bench compare the two).
func use(on: bool) -> void:
	if on == _on:
		return
	_on = on
	_model.visible = on
	for h in _hosts:
		h[0].next_pass = h[1] if on else null
	_dress(on)
	for p in _worn:
		p.set_shader_parameter("worn", float(on))


static func _in(mi: Node3D, n: Node3D) -> Transform3D:
	return n.global_transform.affine_inverse() * mi.global_transform


static func _material(s: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ShaderWarmup.shader(s.code)
	return m


var _room: Texture2D


func _glass(base: String, at: Transform3D, strength: float) -> ShaderMaterial:
	if _room == null:
		_room = Img.load_texture(base + "_glass.png", true)
	var m := _material(GLASS)
	m.render_priority = 2
	m.set_shader_parameter("room", _room)
	m.set_shader_parameter("at", at)
	m.set_shader_parameter("strength", strength)
	_glasses.append(m)
	return m
