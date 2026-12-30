extends Node3D

## The look of chaff and flares in the air (docs/weapons.md §10). Every rendered frame the original
## draws each live decoy by its render type (FUN_00412c60):
## - flare (model 0x753e, type 5): the missFLR.tga sprite (FUN_00411f80, size 0.8..1.2 re-rolled
##   each frame, centred, white) plus one white smoke3 puff (event 0x8400) of 0.3 s, 3.2 -> 9.6 m;
## - chaff (model 0x753f, type 6): an event 0x10004 of 20 chaff.bmp triangles (FUN_00417bb0 /
##   FUN_00417d40): from the decoy's spot, velocity (rand%15 - 7)·2 m/s per axis, spin
##   (rand%65 - 32)·0.1 rad/s per axis, start delay rand%30·0.01 s, then 3 s falling (y - 15 t²),
##   grey 220, unlit.
## Ours: the same at a fixed 30 Hz (the original's density follows its frame rate); the flare
## additive; the chaff pieces are one shader-driven MultiMesh (a ring of CAP pieces). Modern IAF (its own art, not
## original_art()) draws a flare's smoke as a thin trail ribbon (trails.gd FLARE) in place of the 1998 puffs, which
## at its own sprites' scale read as a smoke cloud rather than flares (modern-iaf/docs/weapons.md §2). With its
## Detailed effects (always on) the flare is the missile smoke's (missile_fx.gd): a white-hot light (flare_head) and a
## smoke trail along its falling path (`point` with flare). Its chaff is a cloud of thin strips (CLOUD_SHADER): one per
## decoy, flying and stopping with it, spreading, glinting and fading (modern-iaf/docs/weapons.md §2).

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")
const Stores := preload("res://shared/weapons/stores.gd")
const Img := preload("res://shared/util/img.gd")
const GpuFx := preload("res://shared/mission/gpu_fx.gd")
const RATE := 30.0
## missFLR.tga is 64 px; sprite width = 0.2 · size · texture width (docs/damage.md §6.1).
const FLARE_W := 0.2 * 64.0
## [Animations] smokeFlare 0.25 on the 64 px smoke3 sprite; slot 7 lifetime 0.3 s.
const FLARE_SMOKE_W := 0.2 * 0.25 * 64.0
const FLARE_SMOKE_LIFE := 0.3
const CHAFF_PIECES := 20
const CHAFF_LIFE := 3.0
const CHAFF_SPEED := 2.0
const CHAFF_MAX_DELAY := 0.29
const CAP := 32768
## The piece (0x416380): one triangle, engine coordinates (z negated here), uv (0,0) (1,0) (1,1).
const PIECE := [Vector3(0.25, 0.4, 0.25), Vector3(0.6, 0.15, -0.5), Vector3(-0.15, -0.1, -0.3)]
const CHAFF_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform float now;
uniform float life;
uniform vec3 wind = vec3(0.0);

mat3 rot(vec3 a) {
	vec3 c = cos(a);
	vec3 s = sin(a);
	mat3 rx = mat3(vec3(1, 0, 0), vec3(0, c.x, s.x), vec3(0, -s.x, c.x));
	mat3 ry = mat3(vec3(c.y, 0, -s.y), vec3(0, 1, 0), vec3(s.y, 0, c.y));
	mat3 rz = mat3(vec3(c.z, s.z, 0), vec3(-s.z, c.z, 0), vec3(0, 0, 1));
	return rz * ry * rx;
}

void vertex() {
	// INSTANCE_CUSTOM: velocity (m/s), start time; COLOR.rgb: spin (rad/s), COLOR.a: phase.
	float t = now - INSTANCE_CUSTOM.w;
	if (t < 0.0 || t > life) {
		VERTEX = vec3(0.0);
	} else {
		VERTEX = rot(COLOR.rgb * t + COLOR.a * vec3(1.0, 2.0, 3.0)) * VERTEX
			+ (INSTANCE_CUSTOM.xyz + wind) * t - vec3(0.0, 15.0 * t * t, 0.0);
	}
}

void fragment() {
	ALBEDO = texture(tex, UV).rgb * (220.0 / 255.0);
}
"""

## Modern IAF's chaff cloud (ours): its strips, their data one batch from Rust (iaf_avionics fx.rs `chaff_cloud`), and
## its life (s; inferred: a real cloud hangs for minutes, too thin to see long before).
const STRIPS := 900
const CLOUD_LIFE := 9.0
## Each strip is a flat ribbon facing the camera around its own axis, tumbling; it flashes as its face turns the sun
## toward the camera. At least a pixel wide: below that its alpha thins instead.
const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float now;
uniform float life = 9.0;
uniform vec3 wind = vec3(0.0);
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.5);
uniform vec3 sun_col : source_color = vec3(1.0);
uniform vec3 ambient : source_color = vec3(0.72, 0.78, 0.86);
uniform float day = 1.0;
uniform float px_m = 0.0;
instance uniform float born = 0.0;
instance uniform float turn = 0.0;
instance uniform vec3 path = vec3(0.0);  // from the cloud back to the release point
varying vec3 v_col;
varying float v_a;
void vertex() {
	// COLOR: the place in the unit ball, how far it trails along the release path; INSTANCE_CUSTOM: the spin axis
	// (azimuth, height), the spin (rad/s), the size.
	float t = now - born;
	if (t < 0.0 || t > life) {
		VERTEX = vec3(0.0);
		v_a = 0.0;
	} else {
		float c = cos(turn);
		float s = sin(turn);
		mat3 r = mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
		// It blooms within about a second, then drifts apart.
		float spread = 0.8 + 7.0 * (1.0 - exp(-t / 0.7)) + 0.9 * t;
		vec3 p = r * COLOR.rgb * spread + path * 0.6 * pow(COLOR.a, 3.0) + wind * t;
		p.y -= 0.5 * t * (0.6 + 0.8 * COLOR.a);
		float ax = INSTANCE_CUSTOM.x + turn;
		float h = sqrt(max(1.0 - INSTANCE_CUSTOM.y * INSTANCE_CUSTOM.y, 0.0));
		vec3 k = vec3(h * cos(ax), INSTANCE_CUSTOM.y, h * sin(ax));
		vec3 u = normalize(cross(k, abs(k.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 w = cross(k, u);
		float ang = INSTANCE_CUSTOM.z * t + 40.0 * COLOR.a;
		vec3 along = normalize(u * cos(ang) + w * sin(ang) + k * 0.35);
		vec3 face = normalize(cross(along, k));
		vec3 to_cam = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz - p;
		float d = length(to_cam);
		vec3 view = to_cam / max(d, 1e-3);
		float px = px_m > 0.0 ? d * px_m : 2.0 * d / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
		float wide = 0.03 * INSTANCE_CUSTOM.w;
		float tall = 0.28 * INSTANCE_CUSTOM.w;
		float wd = max(wide, 1.1 * px);
		float ld = max(tall, 1.6 * px);
		vec3 side = cross(along, view);
		side = length(side) > 1e-3 ? normalize(side) : INV_VIEW_MATRIX[0].xyz;
		VERTEX = p + side * VERTEX.x * wd + along * VERTEX.y * ld;
		vec3 sun = normalize(sun_dir);
		float glint = pow(abs(dot(face, normalize(sun + view))), 24.0);
		v_col = (ambient * 0.4 + sun_col * (0.7 * abs(dot(face, sun)) + 3.0 * glint)) * day;
		// The share of a pixel it covers, softened: a far cloud stays a faint shimmer.
		v_a = sqrt(clamp(wide * tall / (wd * ld), 0.0, 1.0)) * (0.55 + 0.45 * glint)
			* smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.35 * life, life, t)) * smoothstep(0.5, 2.0, d);
	}
}
void fragment() {
	ALBEDO = v_col;
	ALPHA = v_a;
}
"""

## damage_effects.gd (the flare's smoke puffs); null = no smoke.
var effects: Node
## trails.gd (Modern IAF's flare smoke trails); null = none.
var trails: Node
## missile_fx.gd (Modern IAF's flare light and smoke, Detailed effects); null = the sprite and trails.gd's ribbon.
var _smoke: Node3D
var _rng := RandomNumberGenerator.new()
var _flare_tex: Texture2D
var _flares := {}  # decoy (Dictionary) -> {node, next}
var _chaff_next := {}  # decoy -> next emission time
var _mm: MultiMesh
var _mat: ShaderMaterial
var _cursor := 0
## The live chaff bursts (time, scene position), for tests: pieces are drawn until time + 0.29 + 3.
var bursts: Array = []
## Modern IAF's chaff clouds: decoy -> its node; `_mm` is then the one batch they all show.
var _clouds := {}


func _ready() -> void:
	_flare_tex = _texture("missflr.png", "missflr.tga")
	if not Settings.original_art():
		_make_cloud()
		return
	_mat = ShaderMaterial.new()
	_mat.shader = ShaderWarmup.shader(CHAFF_SHADER)
	_mat.set_shader_parameter("tex", _texture("chaff.png", "chaff.bmp"))
	_mat.set_shader_parameter("life", CHAFF_LIFE)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		st.set_uv([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)][i])
		st.add_vertex(PIECE[i])
	var mesh := st.commit()
	mesh.surface_set_material(0, _mat)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = mesh
	_mm.instance_count = CAP
	_mm.visible_instance_count = 0
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = _mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The pieces move in the shader: never cull the (static) instance bounds.
	inst.custom_aabb = AABB(Vector3(-1e6, -1e6, -1e6), Vector3(2e6, 2e6, 2e6))
	add_child(inst)


func _make_cloud() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = ShaderWarmup.shader(CLOUD_SHADER)
	_mat.set_shader_parameter("life", CLOUD_LIFE)
	var strip := QuadMesh.new()
	strip.material = _mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = strip
	_mm.instance_count = STRIPS
	_mm.buffer = IafFx.chaff_cloud(STRIPS, 1)
	_cloud(-1e6)  # one long faded cloud from the start: the first chaff in flight compiles no shader


## The converted sprite (assets/converted/objects, 4× Lanczos), else the install's original; Modern IAF's own
## (Settings.effect_art); a soft dot when there is none.
static func _texture(png: String, original: String) -> Texture2D:
	var path := Settings.effect_art("objects".path_join(png))
	if Settings.original_art() and not FileAccess.file_exists(path):
		path = Settings.install("resource/3dobjects".path_join(original))
	var tex := Img.load_texture(path, true)
	return tex if tex != null else Img.soft_dot()


## The flare and chaff art decoded on worker threads ahead of the flight (terrain_preload.gd).
static func prefetch() -> void:
	for f in ["missflr.png", "chaff.png"] if Settings.original_art() else ["missflr.png"]:
		Img.prefetch(Settings.effect_art("objects".path_join(f)), true)


## Advances to sim time `now`: `decoys` = the decoys released ({type, end, r: {t0, ...}}; those ended since
## the last call still emit up to their end), `pos_at(decoy, t)` = a decoy's scene position at time t.
func update(now: float, decoys: Array, pos_at: Callable) -> void:
	var step := 1.0 / RATE
	if _smoke == null and effects != null and effects.get("gpu") != null and not Settings.original_art():
		_smoke = effects.gpu.missiles
	for dc in _flares.keys():
		if not dc in decoys or now >= dc.end:
			_flares[dc].node.queue_free()
			_flares.erase(dc)
	for dc in _chaff_next.keys():
		if not dc in decoys:
			_chaff_next.erase(dc)
	for dc in decoys:
		var stop: float = minf(now, dc.end)
		if dc.type == Stores.FLARE:
			if now >= dc.end:
				continue
			if not _flares.has(dc):
				var node: Node3D = _flare_node() if _smoke == null else _smoke.flare_head()
				if _smoke != null:
					add_child(node)
				_flares[dc] = {"node": node, "next": dc.r.t0}
			var f: Dictionary = _flares[dc]
			var p: Vector3 = pos_at.call(dc, now)
			f.node.position = p
			var ribbon := trails != null and not Settings.original_art()
			if _smoke != null:
				_smoke.point(dc, p, true)
				continue
			if ribbon:
				trails.emit(dc, p, trails.FLARE)
			while f.next <= stop:
				var w := FLARE_W * (0.8 + (_rng.randi() % 41) * 0.01)
				f.node.scale = Vector3(w, w, w)
				if effects != null and not ribbon:
					effects.smoke_puff(pos_at.call(dc, f.next), true, FLARE_SMOKE_LIFE, FLARE_SMOKE_W)
				f.next += step
		elif not Settings.original_art():
			if not _clouds.has(dc):
				_clouds[dc] = _cloud(float(dc.r.t0))
			var at: Vector3 = pos_at.call(dc, stop)
			_clouds[dc].position = at
			_clouds[dc].set_instance_shader_parameter("path", pos_at.call(dc, float(dc.r.t0)) - at)
		else:
			if not _chaff_next.has(dc):
				_chaff_next[dc] = dc.r.t0
			while _chaff_next[dc] <= stop:
				_burst(_chaff_next[dc], pos_at.call(dc, _chaff_next[dc]))
				_chaff_next[dc] += step
	while not bursts.is_empty() and bursts[0][0] + CHAFF_MAX_DELAY + CHAFF_LIFE < now:
		bursts.pop_front()
	for dc in _clouds.keys():
		if now > float(dc.r.t0) + CLOUD_LIFE:
			_clouds[dc].queue_free()
			_clouds.erase(dc)
	var lit = _smoke.get("_smoke_mat") if _smoke != null and not _clouds.is_empty() else null
	if lit != null:  # the missile smoke's daylight
		for k in ["sun_dir", "sun_col", "ambient", "day", "px_m"]:
			_mat.set_shader_parameter(k, lit.get_shader_parameter(k))
	_mat.set_shader_parameter("now", now)
	_mat.set_shader_parameter("wind", GpuFx.wind)


## The scene frame's origin moved by `s` (terrain_view.gd `_move_origin`): the live chaff bursts' pieces less `s`
## (the flares are placed each frame).
func move_origin(s: Vector3) -> void:
	for c in _clouds.values():
		c.position -= s
	for b in bursts:
		b[1] -= s
	for k in mini(bursts.size() * CHAFF_PIECES, CAP):
		var i := posmod(_cursor - 1 - k, CAP)
		var t := _mm.get_instance_transform(i)
		t.origin -= s
		_mm.set_instance_transform(i, t)


## Modern IAF: the cloud of a chaff decoy released at `t0`.
func _cloud(t0: float) -> MultiMeshInstance3D:
	var c := MultiMeshInstance3D.new()
	c.multimesh = _mm
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The strips move in the shader: the box holds the way flown, the spread and the wind's drift.
	c.custom_aabb = AABB(Vector3.ONE * -400.0, Vector3.ONE * 800.0)
	c.set_instance_shader_parameter("born", t0)
	c.set_instance_shader_parameter("turn", _rng.randf() * TAU)
	add_child(c)
	return c


## One chaff event 0x10004 (scale 2) at scene position `p`, time `t`.
func _burst(t: float, p: Vector3) -> void:
	bursts.append([t, p])
	for k in CHAFF_PIECES:
		var v := Vector3(_rng.randi() % 15 - 7, _rng.randi() % 15 - 7, _rng.randi() % 15 - 7) * CHAFF_SPEED
		var spin := Vector3(_rng.randi() % 65 - 32, _rng.randi() % 65 - 32, _rng.randi() % 65 - 32) * 0.1
		var delay := (_rng.randi() % 30) * 0.01
		_mm.set_instance_transform(_cursor, Transform3D(Basis.IDENTITY, p))
		_mm.set_instance_custom_data(_cursor, Color(v.x, v.y, v.z, t + delay))
		_mm.set_instance_color(_cursor, Color(spin.x, spin.y, spin.z, _rng.randf() * TAU))
		_cursor = (_cursor + 1) % CAP
		_mm.visible_instance_count = maxi(_mm.visible_instance_count, _cursor if _cursor > 0 else CAP)


func _flare_node() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mi.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = _flare_tex
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Live counts, for tests: flares drawn, chaff pieces drawn at `now`.
func counts(now: float) -> Dictionary:
	var pieces := _clouds.size() * STRIPS
	for b in bursts:
		if now >= b[0] and now <= b[0] + CHAFF_MAX_DELAY + CHAFF_LIFE:
			pieces += CHAFF_PIECES
	return {"flares": _flares.size(), "chaff": pieces}
