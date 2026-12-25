# The light through the canopy (docs/cockpit.md §5.5), headless, in the F-15C Baz (_f15c_jet.gd): it shines on the
# cockpit's parts and not on the panel, whose fill is baked with its shade; the parts' flat fill is less by its share;
# it is out at the cockpit's night; the round instruments' glasses add only what they reflect; the
# lamps' lenses are dark while off.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_canopy_light.gd --log-file <temp>
extends "res://tests/test_f15c_cockpit.gd"


func run() -> void:
	await require_data()
	fly_gd = load("res://flight/fly.gd")
	out = OS.get_temp_dir().path_join("modern-iaf-canopy-light-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(out)
	Baz.register(settings())
	var tv := await _start_baz("f15i_ground_check")
	tv.addon.rules = {}
	await fly(tv, 1.0)
	var c3 = tv.cockpit_3d
	var light := c3.find_child("CanopyLight", true, false) as DirectionalLight3D
	check(light != null and light.visible and light.light_energy > 0.0, "the light through the canopy by day")
	check(light.light_cull_mask == c3.CANOPY_LAYER, "it lights the cockpit's parts only")
	var baked := 0
	var parts := 0
	var glasses := 0
	for mi: MeshInstance3D in c3.find_children("*", "MeshInstance3D", true, false):
		var lit: bool = mi.layers & c3.CANOPY_LAYER != 0
		for k in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(k) as BaseMaterial3D
			if mat == null:
				continue
			if mat.resource_name == "cockpit_baked":
				baked += 1
				check(not lit, "%s: the baked paint takes no light from it" % mi.name)
				check(mat.emission_texture != mat.albedo_texture, "%s: its fill is its own picture" % mi.name)
			elif mat.resource_name.begins_with("knob"):
				parts += 1
				check(lit, "%s: a knob takes it" % mi.name)
				check(mat.shading_mode == BaseMaterial3D.SHADING_MODE_PER_VERTEX, "%s: lit per vertex" % mi.name)
				var full: Color = mat.albedo_color * c3._lit * (float(c3.meta.day_fill) / c3.FILL)
				var left: float = 1.0 - float(c3.meta.canopy_light[0])
				check(absf(mat.emission.g - full.g * left) < 0.0001, "%s: its fill less the light's share" % mi.name)
			elif mat.resource_name.begins_with("lens_") and mat.resource_name not in ["lens_print", "lens_ar_ready"]:
				var dark := mat.albedo_color.srgb_to_linear().v < 0.05
				check(dark, "%s: a lamp's lens is dark while it is off" % mi.name)
			elif mat.resource_name == "gauge_glass":
				glasses += 1
				var clear := mat.blend_mode == BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA and mat.albedo_color.a == 0.0
				check(clear, "%s: a glass shows only its reflection" % mi.name)
	check(baked > 0 and parts > 0 and glasses > 0, "%d baked, %d knobs, %d glasses" % [baked, parts, glasses])
	tv.cockpit.night = true
	c3._lit = Color(-1, -1, -1)
	c3._lighting()
	check(not light.visible, "out at the cockpit's night")
	tv.addon.result = {"pass": true}
