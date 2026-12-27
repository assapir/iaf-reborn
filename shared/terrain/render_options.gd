# Our render options for high resolutions (Preferences > Graphics → MORE; docs/rendering.md): anti-aliasing, the
# terrain close up (detail texture, normal detail, 16× anisotropic filtering), the atmospheric sky and the water. The
# defaults are the look we had (the original's look, rendered by Godot); each improvement is opt-in. Rendering
# only: nothing here touches the simulation.
extends RefCounted

const GroundTextures := preload("res://shared/terrain/ground_textures.gd")
const Scenery := preload("res://shared/terrain/scenery.gd")
const ImageryLayers := preload("res://shared/terrain/imagery_layers.gd")
const Weather := preload("res://shared/terrain/weather.gd")
const TimeOfDay := preload("res://shared/terrain/time_of_day.gd")

## Anti-aliasing: Settings.antialiasing -> [MSAA 3D, screen-space AA, TAA].
const AA := {
	"msaa4": [Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_DISABLED, false],
	"msaa4_fxaa": [Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_FXAA, false],
	"taa": [Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED, true],
	# The temporal upscaler (temporal_mode()) anti-aliases the 3D scene itself, in place of MSAA and TAA.
	"temporal": [Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED, false],
}

## Upscaling: Settings.upscaling -> the 3D render scale; "off" = native (1.0). The 3D scene renders at that fraction
## of the window and an upscaler scales it up to the window (upscale_mode()). With the other anti-aliasing choices it
## is spatial (MetalFX spatial on Metal, FSR 1 on other drivers) and the anti-aliasing row still applies, at the lower
## resolution. With anti-aliasing "temporal" it is the temporal upscaler (FSR 2.2; MetalFX temporal on Metal), which
## also anti-aliases, at every scale (at native it is anti-aliasing only). Temporal needs motion vectors, the pass TAA
## pays too (about 4 ms at 4K, docs/graphics-research.md §3.10). The 2D cockpit, HUD and MFDs are canvas items:
## Godot draws them after the upscale, at the window's resolution. The 3D cockpit is laid again at the window's
## resolution over the upscaled view (cockpit_origin.gd SHARP). Godot lowers the texture mip bias itself.
const UPSCALE := {"off": 1.0, "quality": 0.77, "balanced": 0.67}

## Terrain close up: the detail texture's strength (0 = off; global shader parameter, terrain.gdshader).
const DETAIL := 1.0
## The value last given to the global shader parameter (the RenderingServer does not read it back at run time).
static var terrain_detail := 0.0
## Water: 1 = waves, sun glint and sky reflection on the water (global `terrain_water`, terrain.gdshader), 0 = the
## original flat-shaded water.
static var terrain_water := 0.0
## Ground textures: 1 = the ambientCG textures near the camera (global `ground_tex`, terrain/ground_textures.gd),
## 0 = the original look (also when setup has not downloaded them).
static var ground_tex := 0.0
## Colour grading: the albedo knee given to the global `terrain_grade` (0 = off).
static var terrain_grade := 0.0

## terraintype.dat around the camera for the close up and the water (global `terrain_surface`: R = water, G = airbase):
## SURF_N² texels of SURF_CELL m (24.6 km across), rasterised in Rust (IafSurface) once the camera is SURF_MOVE m from
## its centre.
const SURF_N := 256
const SURF_CELL := 96.0
const SURF_MOVE := 4000.0
static var _surf_img: Image
static var _surf_tex: ImageTexture
static var _surf_origin := Vector2(INF, INF)  # x0, z0 of the texture shown
## Its water alone for the infrared pictures (global `ir_water`): IRW_N² texels of IRW_CELL m around the camera (196 km
## across: past the infrared's haze, terrain_view.gd IR_RANGE), made afresh once the camera is IRW_MOVE m from its
## centre, a tile of IRW_TILE² a frame (the first time IRW_FIRST of them). Only once an infrared picture was drawn
## (`ir_drawn`).
const IRW_N := 1536
const IRW_CELL := 128.0
const IRW_MOVE := 8000.0
const IRW_TILE := 96
const IRW_FIRST := 8
static var ir_drawn := false
static var _irw_img: Image  # the raster in the making, its tiles so far
static var _irw_tiles := 0
static var _irw_tex: ImageTexture
static var _irw_shown := false  # the texture is this flight's
static var _irw_centre := Vector2(INF, INF)  # of the raster shown or in the making
## The winter green's texture (far_ground.gdshaderinc terrain_green_tex): its texel (m) and what it was made for (the
## terrain node and its shaders' origin).
const GREEN_CELL := 1000.0
static var _green_tex: ImageTexture
static var _green_key := ""

## Atmospheric sky: the camera altitude given to the sky shader, in steps of SKY_ALT_STEP m.
const SKY_ALT_STEP := 250.0
## Atmospheric sky: the ambient light. Godot takes the sky's share (SKY_SHARE, ambient_light_sky_contribution) at the
## sky's full radiance, and the rest from ambient_light_color × ambient_light_energy (SKY_AMBIENT): bounce(), the
## sunlit ground's and the haze's light, warm (BOUNCE per unit of the sun's light on level ground; tuned: the shade
## about 1/5 of the sunlit ground and a little cooler, as in photographs). The sky's radiance alone lit a shade with
## 1.8× the sun's light, deep blue: every shadow navy, the sunlit ground blue (docs/rendering.md §1.2).
const SKY_AMBIENT := 1.0
const SKY_SHARE := 0.1
const BOUNCE := Color(0.64, 0.62, 0.48)
const BOUNCE_SIN := 0.64
## Atmospheric sky: the haze's scale height (m; the shader's Mie scale height). The fog's density is the sea level's
## times the mean over the air below the camera, so from altitude the ground stays clear (haze_factor()).
const HAZE_HEIGHT := 1500.0
## Sky "levant" (docs/rendering.md §1.2, docs/deviations.md): the Atmospheric sky tuned toward a dusty Levant summer
## (the look study's Epic Fury reference): the sky shader's values (a darker sky and a deeper blue up high, the haze in
## a thinner layer with its own long path near the horizon, and its warm dust), the haze's scale height for
## haze_factor() too.
const LEVANT := {
	"exposure": 0.6,
	"air_depth": Vector3(0.025, 0.09, 0.5),
	"max_air_mass": 4.0,
	"haze_depth": 0.06,
	"haze_height": 800.0,
	"haze_mass": 40.0,
	"dust": Vector3(5.5, 4.5, 2.8),
}
## Sky Levant: the haze over the ground takes this share of the sky's colour (aerial perspective; the Atmospheric
## sky's: 1), the rest the fog's own colour, levant_fog(): Godot takes the sky's colour from its radiance blurred by
## the distance, so a far hill's haze is the whole sky's average blue, whatever the horizon's colour.
const LEVANT_AERIAL := 0.3
## Sky Levant: the haze's own colour, LEVANT_FOG_GAIN × the ground's warm bounce (bounce()), so it dims and reddens
## with the sun.
const LEVANT_FOG_GAIN := 0.8
## The haze's scale height in use: HAZE_HEIGHT, or LEVANT's.
static var haze_height := HAZE_HEIGHT
## Atmospheric sky's auto-exposure: the 3D scene's mean luminance (Godot's: the mean of each pixel's brightest
## channel; ≈ 1 by day, the blue sky's) that keeps the exposure at 1, and the factor either way it may adapt by (to
## 1 / RANGE … RANGE). Godot's default speed (0.5: about 2 s) eases a glance from the sky to the ground in.
const EXPOSURE_REF := 1.0
const EXPOSURE_RANGE := 1.25

## Colour grading "natural" (Settings.colour_grading, docs/rendering.md §1.9): the photo's albedo knee (global
## `terrain_grade`, terrain.gdshader), the contrast and saturation after the tone mapper, and the auto-exposure's
## target luminance (EXPOSURE_REF × GRADE_EXPOSURE: the graded ground is darker than the blue sky, so the exposure
## follows the ground's mean).
const GRADE := 3.0
const GRADE_CONTRAST := 1.15
const GRADE_SATURATION := 1.1
const GRADE_EXPOSURE := 0.6

## Godot compiles each mesh's pipelines in the background when it enters the scene, for the sample count of this
## project setting (read every frame), not the viewport's. With TAA or the temporal upscaler (no MSAA) the 4× ones did
## not fit, so 23–28 pipelines compiled while drawing the flight's first frames. Kept at the 3D view's sample count
## (docs/rendering.md §1.6).
const PIPELINE_MSAA := "rendering/anti_aliasing/quality/msaa_3d"


## Sets PIPELINE_MSAA for the anti-aliasing setting: by the mission screens (terrain_preload.gd), the front end's
## shader warm-up (its view, and after its 3D cockpit window at 4×, shader_warmup.gd) and the flight's start
## (apply_aa(), also from apply(): `force`), before the flight's meshes enter the scene. Not while the warm-up holds it
## at 4× for the 3D cockpit (ShaderWarmup.holds_samples) but by the flight's start: a mission page opened then changed
## it under the cockpit's quads, which made a 2.5–3 s menu frame and left the cockpit's 4× pipelines unmade for an
## 11 s loading frame, cold (docs/rendering.md section 1.6).
static func sync_pipeline_samples(force := false) -> void:
	if not force and load("res://shared/util/shader_warmup.gd").holds_samples():
		return
	ProjectSettings.set_setting(PIPELINE_MSAA, AA.get(Settings.antialiasing, AA["msaa4"])[0])


## Modern IAF's night glow (with Detailed effects, docs/rendering.md §6): only what is brighter than GLOW_THRESHOLD
## (the motors, the intercepts' flashes and fireballs) blooms, over wide levels, as the night photographs of the
## salvos show their flashes lighting the sky round them (campaign-plan.md §16.3).
const GLOW_THRESHOLD := 1.5
const GLOW_INTENSITY := 0.9
const GLOW_LEVELS := [0.0, 0.5, 0.0, 0.8, 0.0, 1.0, 0.0]


## Switches the night glow on or off (terrain_view.gd's time of day; off by day and in the 1998 game).
static func night_glow(env: Environment, on: bool) -> void:
	if env.glow_enabled == on:
		return
	env.glow_enabled = on
	if not on:
		return
	env.glow_hdr_threshold = GLOW_THRESHOLD
	env.glow_intensity = GLOW_INTENSITY
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for i in GLOW_LEVELS.size():
		env.set_glow_level(i, GLOW_LEVELS[i])


## The flight's 3D view's MSAA.
static func msaa() -> Viewport.MSAA:
	return AA.get(Settings.antialiasing, AA["msaa4"])[0]


## Whether the flight's 3D view draws motion vectors (TAA, the temporal upscaler): the views that warm its shaders
## draw them too (docs/rendering.md §1.6).
static func motion_vectors() -> bool:
	return Settings.antialiasing in ["taa", "temporal"]


## The anti-aliasing and the render scale on `vp` (and PIPELINE_MSAA): apply()'s first part, which the flight also
## runs at the start of its loading, so its first frames draw as the flight will (docs/rendering.md §1.6).
static func apply_aa(vp: Viewport) -> void:
	var aa: Array = AA.get(Settings.antialiasing, AA["msaa4"])
	sync_pipeline_samples(true)
	vp.msaa_3d = aa[0]
	vp.screen_space_aa = aa[1]
	vp.use_taa = aa[2]
	var scale: float = UPSCALE.get(Settings.upscaling, 1.0)
	vp.scaling_3d_scale = scale
	vp.scaling_3d_mode = upscale_mode(scale)


## Applies the options to the flight's viewport and its WorldEnvironment.
static func apply(vp: Viewport, env: Environment) -> void:
	apply_aa(vp)
	var close: bool = Settings.terrain_closeup
	vp.anisotropic_filtering_level = (
		Viewport.ANISOTROPY_16X
		if close
		else ProjectSettings.get_setting("rendering/textures/default_filters/anisotropic_filtering_level", 2)
	)
	terrain_detail = DETAIL if close else 0.0
	RenderingServer.global_shader_parameter_set("terrain_detail", terrain_detail)
	terrain_water = 1.0 if Settings.water else 0.0
	RenderingServer.global_shader_parameter_set("terrain_water", terrain_water)
	ground_tex = 1.0 if Settings.ground_textures == "ambientcg" and GroundTextures.load_globals() else 0.0
	RenderingServer.global_shader_parameter_set("ground_tex", ground_tex)
	# The Survey 2 m photo's pale hills warmed from grey to tan (terrain.gdshader, docs/imagery.md §5): the original
	# game's Survey 2 m modern layer, and Modern IAF's theatre, whose photo is the same.
	var warm := (
		Settings.own_survey_photo()
		or Settings.imagery_israel == "mapi2015_modern" and ImageryLayers.available("mapi2015_modern")
	)
	RenderingServer.global_shader_parameter_set("terrain_warm", 1.0 if warm else 0.0)
	# Snow on the high ground and the winter green on a dated flight (time_of_day.gd apply_season).
	TimeOfDay.apply_season()
	# Scenery (docs/scenery.md §3): drawn only when Scenery.wanted (terrain.gd makes the node); its wall textures are
	# read here, at the flight's start, not at the first town.
	if Scenery.wanted(ImageryLayers.selected()):
		Scenery.walls()
	_surf_origin = Vector2(INF, INF)  # rebuilt around the camera (a new flight has its own world origin)
	_irw_img = null
	_irw_shown = false
	_irw_centre = Vector2(INF, INF)
	ir_drawn = false
	RenderingServer.global_shader_parameter_set("ir_water_rect", Vector4.ZERO)
	if not close and not Settings.water and ground_tex == 0.0 and _surf_tex != null:
		RenderingServer.global_shader_parameter_set("terrain_surface", null)
		_surf_tex = null
		_surf_img = null
	var grade := Settings.colour_grading == "natural"
	terrain_grade = GRADE if grade else 0.0
	RenderingServer.global_shader_parameter_set("terrain_grade", terrain_grade)
	_apply_grade(env, grade)
	_apply_sky(env, Settings.sky, vp.find_world_3d().camera_attributes)


## The 3D scaling mode at `scale`: the temporal upscaler with anti-aliasing "temporal"; else bilinear at native and the
## spatial upscaler below (MetalFX spatial on Metal, FSR 1 on the others).
static func upscale_mode(scale: float) -> Viewport.Scaling3DMode:
	if Settings.antialiasing == "temporal":
		return temporal_mode()
	if scale >= 1.0:
		return Viewport.SCALING_3D_MODE_BILINEAR
	if RenderingServer.get_current_rendering_driver_name() == "metal":
		return Viewport.SCALING_3D_MODE_METALFX_SPATIAL
	return Viewport.SCALING_3D_MODE_FSR


## The temporal upscaler of the running driver: MetalFX temporal on Metal (cheaper there, §3.10), FSR 2.2 on the others.
static func temporal_mode() -> Viewport.Scaling3DMode:
	if RenderingServer.get_current_rendering_driver_name() == "metal":
		return Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	return Viewport.SCALING_3D_MODE_FSR2


## The temporal upscaler's name on the Anti-aliasing row.
static func temporal_name() -> String:
	return "MetalFX" if temporal_mode() == Viewport.SCALING_3D_MODE_METALFX_TEMPORAL else "FSR 2"


## "Atmospheric": a physically based sky (terrain/atmosphere.gdshader: Rayleigh / Mie scattering with multiple
## scattering, the sun's disc and glare), the ambient light from that sky and the ground's bounce (SKY_*), the
## distance haze taken from it (aerial perspective, sun scatter), thinning with the camera's altitude (update_view),
## and a bounded auto-exposure (EXPOSURE_*). No glow (bloom) by day: 3 ms on an Iris Xe for little (night_glow).
## "levant": the same with LEVANT's values. "original": the gradient sky as before.
static func _apply_sky(env: Environment, sky_mode: String, attrs: CameraAttributes) -> void:
	var on := sky_mode != "original"
	var levant := sky_mode == "levant"
	haze_height = LEVANT.haze_height if levant else HAZE_HEIGHT
	var keys := ["sky", "fog_aerial_perspective", "fog_sun_scatter", "ambient_light_sky_contribution", "fog_density"]
	if not env.has_meta("original_sky"):
		var o := {}
		for k in keys:
			o[k] = env.get(k)
		env.set_meta("original_sky", o)
	var orig: Dictionary = env.get_meta("original_sky")
	if attrs != null:
		var ref := EXPOSURE_REF * (GRADE_EXPOSURE if Settings.colour_grading == "natural" else 1.0)
		attrs.auto_exposure_enabled = on
		attrs.auto_exposure_scale = ref
		# Sensitivity (ISO) = luminance / 0.00125 (Godot's conversion at its ISO 100 exposure).
		attrs.set("auto_exposure_min_sensitivity", ref / EXPOSURE_RANGE / 0.00125)
		attrs.set("auto_exposure_max_sensitivity", ref * EXPOSURE_RANGE / 0.00125)
	if not on:
		for k in keys:
			env.set(k, orig[k])
		return
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shared/terrain/atmosphere.gdshader")
	var sky := Sky.new()
	# The radiance (ambient light) is re-rendered over several frames when the sky changes, not in one.
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.sky_material = mat
	env.sky = sky
	env.fog_aerial_perspective = 1.0
	env.fog_sun_scatter = 0.1
	env.ambient_light_sky_contribution = SKY_SHARE
	if levant:
		for k in LEVANT:
			mat.set_shader_parameter(k, LEVANT[k])
		env.fog_aerial_perspective = LEVANT_AERIAL


## Colour grading "natural": the Environment's adjustments after the tone mapper (GRADE_*); off: the scene's own.
static func _apply_grade(env: Environment, on: bool) -> void:
	if not env.has_meta("original_adjustments"):
		env.set_meta(
			"original_adjustments",
			[env.adjustment_enabled, env.adjustment_contrast, env.adjustment_saturation, env.adjustment_brightness]
		)
	var o: Array = env.get_meta("original_adjustments")
	env.adjustment_enabled = on or o[0]
	env.adjustment_contrast = GRADE_CONTRAST if on else o[1]
	env.adjustment_saturation = GRADE_SATURATION if on else o[2]
	env.adjustment_brightness = 1.0 if on else o[3]


## Atmospheric sky: the ambient light's own colour, BOUNCE times the sun's light (`color`, `energy`) on level ground,
## `sin_elev` the sine of its elevation; terrain_view.gd sets it with the time of day, when dry. The diffuse light
## falls slower than the direct light as the sun goes down (inferred): by √sin, equal to sin at BOUNCE_SIN (the sun
## 40° up). By sin alone the scene at 19:30 (the sun 6° up) was black in the shade.
static func bounce(color: Color, energy: float, sin_elev: float) -> Color:
	var c := BOUNCE * color * (energy * sqrt(BOUNCE_SIN * maxf(sin_elev, 0.0)))
	c.a = 1.0
	return c


## Sky Levant: the haze's own colour by day from the ground's bounce `b` (bounce(); terrain_view.gd sets the fog's
## colour with it in place of the original's).
static func levant_fog(b: Color) -> Color:
	var c := b * LEVANT_FOG_GAIN
	c.a = 1.0
	return c


## The mean of the haze's density (exp(−h / haze_height)) over the air from sea level up to `alt` m, over its sea
## level's: 1 on the ground, 0.3 at 5000 m (Levant: 0.16).
static func haze_factor(alt: float) -> float:
	var x := maxf(alt, 1.0) / haze_height
	return (1.0 - exp(-x)) / x


## The haze's density changes by this share at once (under 0.2 % of a pixel's colour, half an 8-bit step).
const FOG_STEP := 0.005


## Whether `to` is more than `step` (an 8-bit one) from `was` in a channel.
static func colour_step(was: Color, to: Color, step := 1.0 / 255.0) -> bool:
	return maxf(maxf(absf(was.r - to.r), absf(was.g - to.g)), absf(was.b - to.b)) > step


## Per frame with the camera's position: the atmospheric sky's altitude, its overcast in the rain (Weather.grey()), the
## haze's density by altitude when dry, and the surface types for the close up and the water.
static func update_view(env: Environment, cam: Vector3, terrain: Node) -> void:
	if env.sky != null and env.sky.sky_material is ShaderMaterial:
		var mat: ShaderMaterial = env.sky.sky_material
		var alt := snappedf(maxf(cam.y, 0.0), SKY_ALT_STEP)
		if mat.get_shader_parameter("altitude") != alt:
			mat.set_shader_parameter("altitude", alt)
		# The overcast at the camera (none above the rain's deck), in steps: each change re-renders the sky's radiance.
		var overcast := snappedf(Weather.grey(), 0.05) if Weather.wet > 0.0 else 0.0
		if mat.get_shader_parameter("overcast") != overcast:
			mat.set_shader_parameter("overcast", overcast)
		if Weather.level().is_empty():
			# In steps of FOG_STEP: each write re-renders the sky's radiance (Godot 4.8).
			var density := float(env.get_meta("original_sky").fog_density) * haze_factor(cam.y)
			if absf(density - env.fog_density) > FOG_STEP * env.fog_density:
				env.fog_density = density
	if (terrain_detail > 0.0 or terrain_water > 0.0 or ground_tex > 0.0) and terrain != null:
		_update_surface(Vector2(cam.x, cam.z), terrain)
	if ir_drawn and terrain != null:
		_update_ir_water(Vector2(cam.x, cam.z), terrain)
	if TimeOfDay.green > 0.0 and terrain != null:
		_update_green(terrain)


## The winter green's weight by the year's rainfall over the theatre's box (IafSky.green_grid, ≈ 1 km a texel), made
## once a flight and placed in the shaders' frame.
static func _update_green(terrain: Node) -> void:
	var o: Vector2 = terrain.shader_origin()
	var key := "%d %s" % [terrain.get_instance_id(), o]
	if key == _green_key:
		return
	var m: Dictionary = terrain.meta
	var th: Array = m.get("theatre", [])
	if th.size() < 4:
		return
	var mpu := float(m.get("units_to_metres", 1.0))
	var west := float(m.get("x_shift", 0)) + float(th[0]) * mpu
	var north := float(m.get("y_shift", 0)) - float(th[1]) * mpu
	var w := ceili((float(th[2]) - float(th[0])) * mpu / GREEN_CELL)
	var h := ceili((float(th[3]) - float(th[1])) * mpu / GREEN_CELL)
	_green_key = key
	var px: PackedByteArray = IafSky.green_grid(terrain.data_dir.get_file(), west, north, GREEN_CELL, w, h)
	_green_tex = ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, px))
	RenderingServer.global_shader_parameter_set("terrain_green_tex", _green_tex)
	RenderingServer.global_shader_parameter_set(
		"terrain_green_rect", Vector4(west - o.x, o.y - north, 1.0 / (w * GREEN_CELL), 1.0 / (h * GREEN_CELL))
	)


static func _update_ir_water(c: Vector2, terrain: Node) -> void:
	var side := IRW_N * IRW_CELL
	if _irw_img == null:
		if c.distance_to(_irw_centre) < IRW_MOVE:
			return
		_irw_shown = _irw_shown and c.distance_to(_irw_centre) < side / 4.0  # a jump: fast, as the first
		_irw_centre = (c / IRW_CELL).round() * IRW_CELL
		if terrain.surface_types_file() == "":
			return  # no water known: the shader goes by the photo's colour and the level ground alone
		_irw_img = Image.create_empty(IRW_N, IRW_N, false, Image.FORMAT_R8)
		_irw_tiles = 0
	var at := _irw_centre - Vector2(0.5, 0.5) * side
	var o: Vector2 = terrain.shader_origin()  # as _update_surface
	var row := IRW_N / IRW_TILE
	for i in 1 if _irw_shown else IRW_FIRST:
		var t := Vector2i(_irw_tiles % row, _irw_tiles / row) * IRW_TILE
		var rg := IafSurface.raster_rg8(o.x + at.x + t.x * IRW_CELL, o.y - at.y - t.y * IRW_CELL, IRW_CELL, IRW_TILE)
		var tile := Image.create_from_data(IRW_TILE, IRW_TILE, false, Image.FORMAT_RG8, rg)
		tile.convert(Image.FORMAT_R8)
		_irw_img.blit_rect(tile, Rect2i(0, 0, IRW_TILE, IRW_TILE), t)
		_irw_tiles += 1
	if _irw_tiles < row * row:
		return
	_irw_img.generate_mipmaps()
	if _irw_tex == null:
		_irw_tex = ImageTexture.create_from_image(_irw_img)
		RenderingServer.global_shader_parameter_set("ir_water", _irw_tex)
	else:
		_irw_tex.update(_irw_img)
	_irw_img = null
	_irw_shown = true
	RenderingServer.global_shader_parameter_set("ir_water_rect", Vector4(at.x, at.y, 1.0 / side, 0.0))


static func _update_surface(c: Vector2, terrain: Node) -> void:
	var side := SURF_N * SURF_CELL
	if c.distance_to(_surf_origin + Vector2(0.5, 0.5) * side) < SURF_MOVE:
		return
	_surf_origin = (c / SURF_CELL).round() * SURF_CELL - Vector2(0.5, 0.5) * side
	# Godot (x, z) -> engine metres (X east, Y north): X = origin.x + x, Y = origin.y - z.
	var o: Vector2 = terrain.shader_origin()  # `c` in the shaders' frame (terrain_view.gd origin_shift)
	var rg: PackedByteArray = IafSurface.raster_rg8(o.x + _surf_origin.x, o.y - _surf_origin.y, SURF_CELL, SURF_N)
	_surf_img = Image.create_from_data(SURF_N, SURF_N, false, Image.FORMAT_RG8, rg)
	if _surf_tex == null:
		_surf_tex = ImageTexture.create_from_image(_surf_img)
		RenderingServer.global_shader_parameter_set("terrain_surface", _surf_tex)
	else:
		_surf_tex.update(_surf_img)
	RenderingServer.global_shader_parameter_set(
		"terrain_surface_rect", Vector4(_surf_origin.x, _surf_origin.y, 1.0 / side, 0.0)
	)
