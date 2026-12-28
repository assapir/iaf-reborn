# Ours (Settings.cockpit_controls, Modern IAF; modern-iaf/docs/cockpit.md §5.1): the 3D cockpit's clickable controls. A
# cockpit's table, <model>_controls.json beside its model, binds the model's nodes to key commands:
#   {"<node>": {"click": [id, p1, p2], "turn": [id, p1, p2], "drag_px": 10, "prop": "<FlightGear property>",
#    "on": 2, "off": 0}, ...}
#   - the node: a mesh of the model (its own surface is the hit area: the pointer finds the part its ray meets first,
#     never a neighbour's);
#   - "click": sent on a left click (a switch);
#   - "prop", "on", "off": the switch's FlightGear property (its animation in <model>.json) and its two positions,
#     set by set_switch (cockpit3d.gd switches);
#   - "toggle": the switch flips its own "prop" between "on" and "off" on a click, with its click sound, and sends
#     "click" with p1 1 on, -1 off (the F-16's AVIONIC POWER and SNSR PWR switches, command 219 with each its own p2:
#     sim_flight.gd system_switch);
#   - "modelled": the position the model shows while the switch is unset ("on" when not given: a hot jet's);
#   - "guard": a guarded switch's guard property (its cover's animation): while it is 0 a click only lifts the cover
#     (sets it to 1); the next click sends the switch's command, as the real guarded switch;
#   - "turn": sent on the wheel (up as it is, down with p1 negated) and once per drag_px of a left drag (up: as it is);
#     a control with "click" too takes a left press as a drag, and its release with no turn as the click (the INS
#     knob: a click and the wheel up turn it a position on, the wheel down a position back);
# through the key path (cockpit3d.gd `command`, terrain_view.gd _press), as the keys send them.
# Every other control comes from the model's own <model>.json `controls` (tools/f16d/cockpit3d.py control_of: the
# F-16's FlightGear bindings), the table's row laid over it where both name a node:
#   {"prop": "<property>", "mode": "cycle" | "slide" | "add" | "push", "min", "max", "step", "wrap", "modelled",
#    "rest", "press", "guard", "safe"}
#   - cycle (a switch or a knob of steps): a click the next position, the last going round to the first (as the INS
#     knob); the wheel and a drag a step on or back, stopping at the ends; with "rest" it springs: held at the
#     position the press chose (the next from rest) and back to rest when let go, the wheel's step back after SPRING_S;
#     with "spring" too (a list of positions) only those spring back, the others latch (the F-35I's IPP knob: START
#     springs back to AUTO, OFF stays); with "click_to" (a table row's) the press goes to that position, not the next
#     (the F-16's canopy switch: the click holds CLOSE, a drag up OPEN);
#   - slide (a continuous knob, a wheel): the wheel and a drag a step either way, round past the ends only with "wrap";
#   - add (a button stepping a value, the ASI's bugs): a click adds its step;
#   - push (a push button): "press" while held, "rest" when let go;
#   - "guard": its cover's property (a control too): shut, a click lifts it first; shutting it puts the switch back to
#     "safe" (the F-16's EPU at NORM);
#   - "modelled": the position the model shows it at, its value until moved;
#   - "system" (a table row's, laid over the model's control): the game's system the control works (_system_put) and
#     shows (_system_state, each frame: a key moves the switch too);
#   - "guard_puts" (a table row's): its guard shut puts the switch's system to the safe position too (the F-15I's
#     FLYUP ENABLE; the others' systems are shown back at their state by the next sync);
#   - "lamp", "lit_uv" (a table row's): the part is also a lamp, lit by showing its sheet's lit legend `lit_uv` away
#     (cockpit3d.gd _setup_legend_lamps: the ADV MODE button's STBY and ACTIVE);
#   - "shows" (a table row's): the node that shows the control's setting (the EHSI's screen for its HDG and CRS knobs;
#     the proof modern-iaf/tests/_controls_shot.gd pictures it with the knob).
#   - "cold" (a table row's): its position on a cold jet (parked, engine off), instead of "modelled" (the F-35I's seat
#     at SAFE).
# The position is kept in cockpit3d.gd `switches` (the one store of the cockpit's switches; the start-up's are the
# flight model's, start.rs) and shown by the model's own mapping. Hovering a control
# lights its rim (RIM): its own texture stays as it is. The flight controls are in neither table: the throttle and the
# stick move by the keys and the joystick's stick and throttle axes only, and animate with them (the user, 2026-11-15:
# "shouldn't be able to move the throttle or stick from the mouse"; until then the throttle grip took clicks, the wheel
# and drags, a drag down from idle over the detent to OFF).
extends Node

const ShaderWarmup := preload("res://shared/util/shader_warmup.gd")

## Control `prop` put to `value` (`put`: a click, a drag, the wheel, a spring back): the checklist card hears a test
## switch's moment by it (modern-iaf/flight/card.gd).
signal moved(prop: String, value: float)

## The pixels of a drag per "turn" command, unless the control sets its own.
const DRAG_PX := 10.0
## A spring-loaded switch moved by the wheel stays this long before it springs back (s, inferred).
const SPRING_S := 0.4
## The hover's overlay: a faint cool white laid thinly over the part and thicker where its surface turns away from the
## eye, a rim light that leaves the part's own colour and texture showing (the user, 2026-11-11: the warm fill "is too
## yellowish and loses the texture of the wheel"; the colour and strengths are inferred). A mix, not an add: the
## cockpit's picture is composited by its alpha (cockpit_composite.gdshader), which an add would push past 1.
const RIM := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back, fog_disabled;
void fragment() {
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = vec3(0.8, 0.9, 1.0);
	ALPHA = 0.06 + 0.3 * pow(edge, 4.0);
}
"""

var _controls := []  # [MeshInstance3D, its record]
var _shapes := {}  # MeshInstance3D -> its surface (TriangleMesh, the mesh's frame in mm): the hit area
## The surfaces' scale (mm per m): Godot's ray-triangle test takes a triangle a few mm across as parallel to every ray
## (its fixed epsilon, Geometry3D ray_intersects_triangle), so the switches' surfaces are kept in millimetres.
const MM := 1000.0
var _hover: MeshInstance3D
var _held := {}  # the record under a left drag
var _drag := 0.0  # px dragged up since the last command
var _turned := false  # the held control turned since its press (else its release clicks)
var _light: ShaderMaterial


## The controls of `table` and of the model's own `generic` (<model>.json `controls`) found in `model`; a table row
## laid over the model's record of the same node. Their hit areas follow over calls of shapes_more().
func setup(model: Node3D, table: Dictionary, generic := {}) -> void:
	var all := generic.duplicate()
	for name in table:
		all[name] = generic.get(name, {}).merged(table[name], true)
	var sw: Dictionary = get_parent().switches
	var tv: Object = get_parent().command.get_object() if get_parent().command.is_valid() else null
	var cold: bool = tv != null and "start_engine_on" in tv and not (tv.start_engine_on or tv.start_airborne)
	for name in all:
		var r: Dictionary = all[name]
		if r.has("system") and not r.has("prop"):
			# Taken, it would fail in every sync, and the flight's loading would wait for the cockpit for ever.
			push_error('cockpit: %s has a system but no record in the model\'s "controls": left out' % name)
			continue
		if r.has("cold") and cold and not sw.has(r.prop):
			sw[r.prop] = float(r.cold)
		if r.has("modelled") and not r.has("on") and not sw.has(r.prop):
			sw[r.prop] = float(r.modelled)  # a switch the flight model does not hold starts as the model shows it
		var mi := model.find_child(name, true, false) as MeshInstance3D
		if mi != null:
			_controls.append([mi, r])
	_light = ShaderMaterial.new()
	_light.shader = ShaderWarmup.shader(RIM)


## Makes the hit areas of up to `count` more controls; true once all are made. Each reads its mesh back from the GPU:
## all 169 of the F-16's at once took 0.35 s of a loading frame on the Iris Xe laptop (docs/rendering.md section 1.6).
func shapes_more(count: int) -> bool:
	while count > 0 and _shapes.size() < _controls.size():
		var mi: MeshInstance3D = _controls[_shapes.size()][0]
		var faces := mi.mesh.get_faces()
		var xf := Transform3D.IDENTITY.scaled(Vector3.ONE * MM)
		for i in faces.size():
			faces[i] = xf * faces[i]
		var shape := TriangleMesh.new()
		shape.create_from_faces(faces)
		_shapes[mi] = shape
		count -= 1
	return _shapes.size() >= _controls.size()


## The pointer's moves, before the GUI: a control under it lights, a drag turns the held one. (The flight's full-view
## Controls take every move over them, so _unhandled_input would see none.)
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion and _live()):
		return
	if _held.is_empty():
		var hit = at(event.position)
		_highlight(hit[0] if hit != null else null)
		return
	if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_drop()  # released where this layer could not see it (a Control, the look's captured pointer)
		return
	_drag -= event.relative.y
	var px := float(_held.get("drag_px", DRAG_PX))
	while absf(_drag) >= px:
		_turn(_held, signf(_drag), true)
		_drag -= signf(_drag) * px
	get_viewport().set_input_as_handled()


## The clicks and the wheel no Control took.
func _unhandled_input(event: InputEvent) -> void:
	if not _live():
		return
	if not event is InputEventMouseButton:
		return
	if not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and not _held.is_empty():
			release()
			get_viewport().set_input_as_handled()
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and Settings.zoom_scrolling():
		return  # a zoom's scroll stays the zoom's when a knob comes under the pointer (Settings.zoom_steps)
	var hit = at(event.position)
	if hit == null:
		hit = _lit()  # the lit part: a lever turned by the wheel slides out from under a still pointer
	if hit == null:
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and not _wheeled(hit[1]):
		return  # a switch takes no wheel: the view's zoom has it
	# The part acted on is the lit one: a lever thrown by this click (the HUD's DAY / AUTO BRT / NIGHT switch) moves out
	# from under a still pointer, and the next wheel step still turns it rather than zooming the view (2026-11-16: a
	# click with no hover before it left nothing lit, and the wheel after it zoomed).
	_highlight(hit[0])
	var r: Dictionary = hit[1]
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			if r.has("guard") and float(get_parent().switches.get(r.guard, 0.0)) < 0.5:
				_lift(r.guard)  # the guard lifts; the switch moves on the next click
			elif _generic(r) or r.get("mode", "") == "push":
				press(r)
			elif r.get("toggle", false):
				_toggle(r)
			elif r.has("turn"):
				_held = r
				_drag = 0.0
				_turned = false
			elif r.has("click"):
				_send(r.click)
		MOUSE_BUTTON_WHEEL_UP:
			_turn(r, 1.0)
		MOUSE_BUTTON_WHEEL_DOWN:
			_turn(r, -1.0)
		_:
			return
	get_viewport().set_input_as_handled()


## The cockpit in view and the pointer free (not looking about: terrain_view.gd's right button); else nothing lit
## or held.
func _live() -> bool:
	var c3d := get_parent()
	if (
		c3d.camera != null
		and c3d.camera.current
		and c3d.is_visible_in_tree()
		and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
	):
		return true
	_highlight(null)
	_drop()
	return false


## The control under the viewport point `pos`: [its mesh, its record], the one whose surface the view's ray meets
## nearest the eye (the user, 2026-11-15: the hit area the part's own shape, never bigger, never a neighbour's; until
## then each part's box grown by 4 mm, the nearest centre of those crossed); null when none.
func at(pos: Vector2):
	var ray: Array = get_parent()._ray(pos)
	var best = null
	var best_d := INF
	for e in _controls:
		var mi: MeshInstance3D = e[0]
		if not mi.is_visible_in_tree():
			continue
		var inv := mi.global_transform.affine_inverse()
		var hit: Dictionary = _shapes[mi].intersect_ray(inv * ray[0] * MM, inv.basis * ray[1])
		if hit.is_empty():
			continue
		var d: float = ray[1].dot(mi.global_transform * (hit.position / MM) - ray[0])
		if d < best_d:
			best_d = d
			best = e
	return best


## The switches sending command `id` on a click put to their "on" (else "off") position, or to `value` (a knob's
## position, FlightGear's value: the INS knob's 0..5) when given; a guarded one put on has its guard lifted.
func set_switch(id: int, on: bool, p2 := -1, value := NAN) -> void:
	for e in _controls:
		var r: Dictionary = e[1]
		var click: Array = r.get("click", [-1, 0, 0])
		# A switch with a "system" shows its system's own position (sync).
		if r.has("prop") and int(click[0]) == id and (p2 < 0 or int(click[2]) == p2) and not r.has("system"):
			get_parent().switches[r.prop] = value if not is_nan(value) else float(r.on if on else r.off)
			if on and r.has("guard"):  # thrown by its key or the throttle: its guard up too, not shut over the bat
				get_parent().switches[r.guard] = 1.0


## Flips toggle `r` alone (a switch FlightGear models unset counts as on: a hot jet's) and sends its command with p1 1
## on, -1 off (the flight model may refuse it: sim_flight.gd _set_switch shows it back).
func _toggle(r: Dictionary) -> void:
	var sw: Dictionary = get_parent().switches
	var on := not _is_on(r)
	sw[r.prop] = float(r.on if on else r.off)
	if r.has("click"):
		_send([r.click[0], 1 if on else -1, r.click[2]])


## Command `cmd` sent from a control (the key path: terrain_view.gd _press) with its control's click, as a key's
## (terrain_view.gd switch_click): the INS knob, the AVIONIC POWER and SNSR PWR toggles, HUD_MODE, the F-35I's IPP
## click as put's controls do.
func _send(cmd: Array) -> void:
	var tv: Object = get_parent().command.get_object()
	var snd: Node = tv.get("sounds") if tv != null else null
	var n: int = snd.played.size() if snd != null else 0
	get_parent().command.call(cmd)
	if tv != null and tv.has_method("switch_click"):
		tv.switch_click(cmd, n)


func _is_on(r: Dictionary) -> bool:
	return float(get_parent().switches.get(r.prop, r.get("modelled", r.on))) == float(r.on)


## Turns `r` a step (`way` 1 up, −1 down) by the wheel, or by the held control's left drag (`drag`).
func _turn(r: Dictionary, way: float, drag := false) -> void:
	if drag:
		_turned = true
	if _generic(r):
		_step(r, way)
		return
	if not r.has("turn"):
		return
	var cmd: Array = r.turn.duplicate()
	cmd[1] = int(cmd[1] * way)
	if r.has("click"):
		_send(cmd)  # a knob's step (the INS's); a wheel alone (SYM's) turns without a click
	else:
		get_parent().command.call(cmd)


## A control of the model's own `controls` alone: moved here, no command (a table row's "click", "turn" or "toggle"
## sends its own).
static func _generic(r: Dictionary) -> bool:
	return r.has("mode") and (r.has("system") or not (r.has("click") or r.has("turn") or r.has("toggle")))


## Whether `r` takes the wheel: a table row's "turn", a continuous knob, a stepping button, a rotary of four positions
## or more; a switch (up to three) leaves the wheel to the view's zoom and goes both ways by its drag.
static func _wheeled(r: Dictionary) -> bool:
	if r.has("turn") or (_generic(r) and r.mode in ["slide", "add"]):
		return true
	return _generic(r) and r.mode == "cycle" and (float(r.max) - float(r.min)) / float(r.step) >= 2.5


## The left press on `r` (the pointer's, or a test's): a push button or a spring-loaded switch moves at once and is
## held; any other is held for a drag, its release with no turn its click. Under a shut cover: the cover lifts.
func press(r: Dictionary) -> void:
	if r.has("guard") and float(get_parent().switches.get(r.guard, 0.0)) < 0.5:
		_lift(r.guard)  # its cover lifts; the switch moves on the next press
		return
	_held = r
	_drag = 0.0
	_turned = false
	if r.get("mode", "") == "push":
		put(r, float(r.press))
	elif r.has("rest") and r.get("mode", "") == "cycle":
		var n := _next(r, value(r) if r.has("spring") else float(r.rest))
		if r.has("click_to"):
			n = float(r.click_to)
		if _springs(r, n):  # else a latched position: the release's click moves it
			put(r, n)


## Guard `prop` lifted (to 1): through its own control when it is one with a system (the F-16's canopy lock lever, which
## the flight model holds), else in the store.
func _lift(prop: String) -> void:
	for e in _controls:
		if e[1].get("prop", "") == prop and e[1].has("system"):
			put(e[1], 1.0)
			return
	get_parent().switches[prop] = 1.0


## Whether a control works system `name` (sim_flight.gd: a jet with a canopy lock lever).
func has_system(name: String) -> bool:
	return _controls.any(func(e): return e[1].get("system", "") == name)


## The left button let go over the held control: a push button or a spring back to rest; a press with no turn clicks.
func release() -> void:
	var r := _held
	_held = {}
	if r.is_empty():
		return
	if not _generic(r):
		if r.get("mode", "") == "push":  # a push button with a command: back up, the command on its release
			put(r, float(r.rest))
			if not _turned and r.has("click"):
				get_parent().command.call(r.click)  # its click was the press's (put): IFF IDENT
		elif not _turned and r.has("click"):
			_send(r.click)
		return
	if _springs(r, value(r)):
		put(r, float(r.rest))
	elif not _turned:
		match r.mode:
			"cycle":
				put(r, _next(r, value(r)))
			"add":
				_step(r, signf(float(r.step)))


## The held control let go unseen: a push button or a spring back to rest, no click.
func _drop() -> void:
	if _held.has("prop") and _springs(_held, value(_held)):
		put(_held, float(_held.rest))
	_held = {}


## The position of control `r` now (as modelled until moved).
func value(r: Dictionary) -> float:
	return float(get_parent().switches.get(r.prop, r.get("modelled", 0.0)))


## The position after `v` for a click: the next step, the last going round to the first.
static func _next(r: Dictionary, v: float) -> float:
	var n := v + absf(float(r.step))
	return float(r.min) if n > float(r.max) + 1e-4 else n


## `r` a step on (`way` 1) or back (−1): stopping at the ends, or round with "wrap" (not a switch's: its round is the
## click's); a spring's step held SPRING_S, then back to rest.
func _step(r: Dictionary, way: float) -> void:
	var lo := float(r.get("min", 0.0))
	var hi := float(r.get("max", 1.0))
	var st := absf(float(r.get("step", 1.0)))
	if r.get("mode", "") == "push":
		return
	if r.has("rest") and not r.has("spring"):
		put(r, clampf(float(r.rest) + way * st, lo, hi))
		get_tree().create_timer(SPRING_S).timeout.connect(_spring.bind(r))
		return
	var v := value(r) + way * st
	if r.get("wrap", false) and r.mode != "cycle":
		v = lo + fposmod(v - lo, hi - lo)
	v = clampf(snappedf(v, st * 1e-3), lo, hi)
	put(r, v)
	if _springs(r, v):
		get_tree().create_timer(SPRING_S).timeout.connect(_spring.bind(r))


## A spring's wheel or drag step back to rest, unless it is held.
func _spring(r: Dictionary) -> void:
	if _held != r and _springs(r, value(r)):
		put(r, float(r.rest))


## Whether `r` springs back to rest from position `v`: any position of a spring-loaded control, or only those of its
## "spring" list.
static func _springs(r: Dictionary, v: float) -> bool:
	if not r.has("rest"):
		return false
	if not r.has("spring"):
		return true
	return (r.spring as Array).any(func(p): return is_equal_approx(float(p), v))


## Control `r` to `v` in the store, with its click; a guard shut puts the switches under it back to their safe place.
func put(r: Dictionary, v: float) -> void:
	var sw: Dictionary = get_parent().switches
	if is_equal_approx(float(sw.get(r.prop, NAN)), v):
		return
	var was := value(r)
	sw[r.prop] = v
	moved.emit(String(r.prop), v)
	var tv: Object = get_parent().command.get_object() if get_parent().command.is_valid() else null
	var snd: Node = tv.get("sounds") if tv != null else null
	var n: int = snd.played.size() if snd != null else 0
	if r.has("system"):
		_system_put(r.system, v, was)
	# One click sound a click (the user, 17 Nov: "the clicks on the panel are happens twice for every click I think":
	# an ICP key clicked on its press, again by its key's command and on its spring-back): none when the system's
	# command played its own, none on a push button's or a spring's way back to rest.
	var back := r.has("rest") and is_equal_approx(v, float(r.rest)) and _springs(r, was)
	if snd != null and not back and not snd.played.slice(n).has("SFX_BUTTON/None"):
		snd.play("SFX_BUTTON")
	if v < 0.5:
		for e in _controls:
			if e[1].get("guard", "") == r.prop and e[1].has("safe") and _generic(e[1]):
				var was_under := value(e[1])
				sw[e[1].prop] = float(e[1].safe)
				if e[1].get("guard_puts", false):  # the switch's system to safe as well (the F-15I's FLYUP ENABLE)
					_system_put(e[1].system, float(e[1].safe), was_under)


## The RET DEPR wheel's full travel: the standby reticle's depression, mr (inferred: the dash-34's manual reticle
## range, 0 to 260 mr).
const DEPR_MAX_MR := 260.0

## The F-16's fuel and brake switches in command 270's order (p1): PARKING BRAKE, MASTER FUEL, ENG FEED, FUEL QTY SEL.
const FUEL_SWITCHES := ["parking_brake", "master_fuel", "eng_feed", "fuel_qty_sel"]
## The F-15I's engine and power switches the flight model keeps (IafFlight.set_switch, twin.rs) in command 320's order
## (p1; terrain_view.gd's TWIN_SWITCHES): the throttles' OFF / IDLE (the finger lifts), ENG MASTER, ENG CONTR, GEN,
## EMER GEN (TO 1F-15E-1 section I, "Engine"; p. 1-18A).
const TWIN_SWITCHES := [
	"throttle_l",
	"throttle_r",
	"eng_master_l",
	"eng_master_r",
	"eng_contr_l",
	"eng_contr_r",
	"gen_l",
	"gen_r",
	"emer_gen",
	"ext_pwr",
	"gnd_pwr_1",
	"gnd_pwr_2",
	"gnd_pwr_3",
	"gnd_pwr_4",
	"gnd_pwr_cc",
	"gnd_pwr_pacs",
	"gnd_pwr_mpdp",
	"throttle_mid_l",
	"throttle_mid_r",
	"jfs_switch",
]
## The F-15I's three-position ground power switches: the model's position (0 bottom, 1 centre, 2 top) of each of the
## flight model's (twin.rs GND_PWR: 0 AUTO, 1 ON, 2 the third, de-energized): AUTO at the centre, ON up, the third
## down (inferred: TO 1F-15E-1 p. 1-20 names the positions, figure 1-7 is not legible).
const GND_PWR_THREE := ["gnd_pwr_1", "gnd_pwr_cc", "gnd_pwr_pacs", "gnd_pwr_mpdp"]
const GND_PWR_NODE := [1, 2, 0]

## The start-up switches of three positions (f16_controls.json `system`) and their command [id, p2]: MAIN PWR 210,
## the JFS 211, RDR ALT 219 with its index in sim_flight.gd SYSTEMS.
const START_CMD := {"main_power": [210, 0], "starter": [211, 0], "rdr_alt": [219, 5]}
const F15C_PANELS := preload("res://shared/cockpit/f15c_panels.gd")
## The F-35I's BATT (RESET / OFF / ON) and ENGINE (OFF / MOTOR / NORM): their command and the position over which they
## are on; MOTOR and RESET move the switch only (motoring and the battery's reset are not modelled).
const F35_START := {"batt": [210, 0.5], "eng": [212, 1.5]}
## The F-35I's COM A knob at the position the model shows it at: the game's radio level there (inferred, as the F-16's
## COMM 1).
const COM_A_REST := 0.5
## The F-35I seat's SAFE / ARM / MOH lever at ARM: only then does the firing handle fire the seat.
const SEAT_ARM := "f35i/seat/safe-arm"

# The switches wired to the systems the game has (a row's "system", finish list C2; modern-iaf/docs/cockpit.md §5.2):
# a move sends the system's own command through the key path (or sets its state), and each frame the switch shows the
# system's state, so a key moves the switch too. A system the game lacks leaves its switch a moving part only.

## The controls sync() shows (rows with a system that has a state) and the jet systems' switches among them ("sys:":
## rows, their flight model switches' names, their scales and offsets); made at the first sync.
var _shown_rows := []
var _switch_rows := []
var _switch_names := PackedStringArray()


func _sort_rows() -> void:
	if _states.is_empty():
		_states = _system_states()
	for e in _controls:
		var name := String(e[1].get("system", ""))
		if name.begins_with("sys:"):  # a "!" row is a push that toggles the flight model's latch, shown at rest
			if not name.ends_with("!"):
				var f := _sys(name)
				_switch_rows.append([e[1], f[1], f[2]])
				_switch_names.append(f[0])
		elif _states.has(name) or (name.begins_with("f15c_") and not name.begins_with("f15c_key_")):
			_shown_rows.append(e[1])


## Each frame: every switch with a "system" not held shown at that system's state (_system_state).
func sync() -> void:
	var tv: Object = get_parent().command.get_object() if get_parent().command.is_valid() else null
	if tv == null or tv.get("weapons") == null:
		return
	if _shown_rows.is_empty() and _switch_rows.is_empty():
		_sort_rows()
	var sw: Dictionary = get_parent().switches
	if tv.flight != null:
		# The F-15I's bingo index is the sim's one bingo setting (Settings.bingo_lbs, also the F-16's DED BINGO).
		var bingo := int(tv.flight.switch("bingo"))
		if bingo >= 0 and bingo != int(Settings.bingo_lbs / 100.0):
			tv.flight.set_switch("bingo", int(Settings.bingo_lbs / 100.0))
		var at: PackedInt64Array = tv.flight.switches(_switch_names)
		for i in at.size():
			var row: Array = _switch_rows[i]
			if at[i] >= 0 and _held != row[0]:
				sw[row[0].prop] = (float(at[i]) - float(row[2])) / float(row[1])
	var memo := {}  # the systems' state dictionaries, read once a sync
	for r: Dictionary in _shown_rows:
		if _held != r:
			var v := _system_state(tv, r.system, float(sw.get(r.prop, r.get("modelled", 0.0))), memo)
			if not is_nan(v):
				sw[r.prop] = v


## The F-15I's IFF switches whose value 0 is the switch's top position (LOW, HOLD, UPPER): 2 - value bottom to top.
const IFF_TOP_FIRST := ["iff_crypto", "iff_master", "iff_antenna"]


## System `name`'s state as its switch's position (`now` the switch's own); NAN: the switch keeps its own. `memo` keeps
## the state dictionaries read (the autopilot's, the TWD's, the CMDS's) for the other switches of the same sync. The
## jet system's switches ("sys:") are read together (sync).
static func _system_state(tv: Object, name: String, now: float, memo := {}) -> float:
	if name.begins_with("f15c_"):
		return F15C_PANELS.state(tv, name, now)
	if _states.is_empty():
		_states = _system_states()
	if not _states.has(name):
		return NAN
	var v = _states[name].call(tv, name, now, memo)
	return NAN if v == null else float(v)


## The systems whose state a switch shows: name -> func(tv, name, now, memo), its position or null (the switch keeps
## its own). By name in a dictionary: a hundred switches a frame.
static var _states := {}


static func _system_states() -> Dictionary:
	var d := {}
	# SIMULATE / OFF / MASTER ARM (SIMULATE: player_weapons.gd master_sim)
	d["master_arm"] = func(tv, name, now, memo):
		if not tv.weapons.modern_f16:  # the others keep SIMULATE as a position only
			return 1.0 if tv.weapons.master_arm else minf(now, 0.0)
		return 1.0 if tv.weapons.master_arm else (-1.0 if tv.weapons.master_sim else 0.0)
	# OFF / ARM (the modern MFDs' LASER ARM, player_weapons.gd laser_arm)
	d["laser_arm"] = func(tv, name, now, memo): return 1.0 if tv.weapons.laser_arm else 0.0
	d["mfd_brt"] = func(tv, name, now, memo): return Settings.mfd_brightness
	# the ICP's DRIFT C/O switch (cockpit.gd hud_panel drift: 1 NORM, 2 DRIFT C/O)
	d["hud_drift"] = func(tv, name, now, memo):
		if tv.cockpit.ufc != null:
			return float(tv.cockpit.hud_panel.drift)
	# the HUD control panel (cockpit.gd hud_panel): the top
	# position is the first
	var f_hud_scales := func(tv, name, now, memo): return 2.0 - float(tv.cockpit.hud_panel[name.trim_prefix("hud_")])
	for n: String in ["hud_scales", "hud_fpm", "hud_alt", "hud_ded", "hud_depr"]:
		d[n] = f_hud_scales
	d["hud_velocity"] = func(tv, name, now, memo): return 1.0 - float(tv.cockpit.hud_panel.velocity)
	# the RET DEPR wheel: 0 to DEPR_MAX_MR
	d["depr_ret"] = func(tv, name, now, memo): return float(tv.cockpit.depr_mr) / DEPR_MAX_MR
	d["alt_flaps"] = func(tv, name, now, memo): return 1.0 if float(tv.flaps) > 0.0 else 0.0
	# the AIR REFUEL switch: the door (terrain_view.gd refuel_door, command 296)
	d["air_refuel"] = func(tv, name, now, memo): return 1.0 if tv.refuel_door else 0.0
	d["stores_config"] = func(tv, name, now, memo): return 1.0 if tv.cat3 else 0.0
	# the MANUAL TRIM panel's TRIM/AP DISC: 1 DISC (terrain_view.gd ap_disc)
	d["ap_disc"] = func(tv, name, now, memo): return 1.0 if tv.get("ap_disc") else 0.0
	d["mpo"] = func(tv, name, now, memo): return 1.0 if tv.mpo or tv.mpo_on else 0.0
	# the F-16's autopilot switches (IafFlight.ap_state; none on the original model)
	var f_ap_pitch := func(tv, name, now, memo):
		if tv.flight != null and tv.has_method("set_ap_switch"):
			if not memo.has("ap"):
				memo.ap = tv.flight.ap_state()
			var ap: Dictionary = memo.ap
			if ap.has("pitch"):
				return float(ap[name.trim_prefix("ap_")])
	for n: String in ["ap_pitch", "ap_roll"]:
		d[n] = f_ap_pitch
	# the F-15I's NAV FLIR, OFF / STBY / ON: OFF without the pod's power (start.rs l_hdpt), else as the
	# pod's FLIR is (nav_pod.gd flir_stby)
	d["nav_flir"] = func(tv, name, now, memo):
		if tv.flight != null:
			if not tv.flight.start_on("l_hdpt"):
				return 0.0
			return 1.0 if tv.weapons.nav == null or tv.weapons.nav.flir_stby else 2.0
	# the F-15I's SELECT JETT knob: OFF, COMBAT, A/A, A/G (IafMpd, jettison.rs)
	d["jett_knob"] = func(tv, name, now, memo):
		if tv.cockpit.mpd != null:
			return float(tv.cockpit.mpd.jett_position())
	# the F-15I's HUD control panel (IafMpd hud_ctl; docs/f15i.md): SYM at NORM (2), REJ 1 or REJ 2 (one
	# function: the position kept where it was put)
	d["hud_sym"] = func(tv, name, now, memo):
		if tv.cockpit.mpd != null:
			return minf(now, 1.0) if tv.cockpit.mpd.hud_ctl().rej else 2.0
	# its VID BRT and VID CONT knobs' steps
	var f_hud_vid_brt := func(tv, name, now, memo):
		if tv.cockpit.mpd != null:
			return float(tv.cockpit.mpd.hud_ctl()[name.trim_prefix("hud_vid_") + "_at"])
	for n: String in ["hud_vid_brt", "hud_vid_cont"]:
		d[n] = f_hud_vid_brt
	# the F-15I's RDR ALT: ON while the radar altimeter's switch is on (start.rs Start::position, as
	# "rdr_alt": it follows the click at once); off, OVERRIDE if the switch was put there
	d["rdr_alt15"] = func(tv, name, now, memo):
		if tv.flight != null:
			if float(tv.flight.start_position("rdr_alt")) > 0.5:
				return 1.0
			var c3 = tv.get("cockpit_3d")
			return 2.0 if c3 != null and float(c3.switches.get("f15i/sensor/rdr_alt", 0.0)) > 1.5 else 0.0
	# the flight model's (start.rs Start::position)
	var f_main_power := func(tv, name, now, memo):
		return float(tv.flight.start_position(name)) if tv.flight != null else NAN
	for n: String in ["main_power", "starter", "rdr_alt"]:
		d[n] = f_main_power
	# the F-35I's BATT RESET (-1) / OFF / ON: off keeps RESET or OFF
	d["batt"] = func(tv, name, now, memo):
		if tv.flight != null:
			return 1.0 if tv.flight.start_on("main_power") else minf(now, 0.0)
	# the F-15s' radar power knob: OFF 0, STBY 0.5, OPR (ON) 1 (start.rs Start::position "fcr")
	d["radar15"] = func(tv, name, now, memo):
		if tv.flight != null:
			return float(tv.flight.start_position("fcr")) * 0.5
	# the F-15I's display power rockers, one system (MFD): OFF without it; with it, as set, or all ON when it
	# came by the avionics key or a hot start
	d["mpd"] = func(tv, name, now, memo):
		if tv.flight != null:
			if not tv.flight.start_on("mfd"):
				return 0.0
			if not memo.has(name):  # counted once a sync, before any of its switches is shown
				memo[name] = tv.cockpit_3d.clickable.gens_on(name)
			return NAN if memo[name] > 0 else 1.0
	# the threat warning prime panel's MODE, UNKNOWN, TGT SEP (ews.gd)
	var f_twd_open := func(tv, name, now, memo):
		if tv.weapons.ews != null:
			return 1.0 if bool(_ews(tv, memo, "twd")[name.trim_prefix("twd_")]) else 0.0
	for n: String in ["twd_open", "twd_unknowns", "twd_sep"]:
		d[n] = f_twd_open
	# OFF … BYP (tools/f16d/cmds_knobs.py)
	d["cmds_mode"] = func(tv, name, now, memo):
		if tv.weapons.ews != null:
			return float(_ews(tv, memo, "cmds").mode)
	# the PRGM knob: the program, 1-4
	d["cmds_prgm"] = func(tv, name, now, memo):
		if tv.weapons.ews != null:
			return float(_ews(tv, memo, "cmds").program)
	var f_cmds_ch := func(tv, name, now, memo):
		if tv.weapons.ews != null:
			return 1.0 if bool(_ews(tv, memo, "cmds")[name.trim_prefix("cmds_")]) else 0.0
	for n: String in ["cmds_ch", "cmds_fl", "cmds_o1", "cmds_o2", "cmds_rwr", "cmds_jmr", "cmds_mws", "cmds_jett"]:
		d[n] = f_cmds_ch
	d["dl"] = func(tv, name, now, memo):
		if tv.weapons.ews != null:
			return 1.0 if tv.weapons.ews.link_on() else 0.0
	# the F-15I's JTIDS knob (OFF, POLL, NORM, SIL, HOLD): the data link on at any but OFF (inferred); the
	# knob kept where it is set, NORM when the DL key turned the link on with the knob at OFF
	d["jtids"] = func(tv, name, now, memo):
		if tv.weapons.ews != null:
			return (NAN if now > 0.5 else 2.0) if tv.weapons.ews.link_on() else 0.0
	# the F-15I's intercom panel's volumes
	var f_ics_vol := func(tv, name, now, memo):
		if tv.cockpit.ufc != null and tv.cockpit.mpd != null:  # (IafUfc.comms_state; docs/f15i.md §4.5)
			return float(tv.cockpit.ufc.comms_state()[name.trim_suffix("_vol")])
	for n: String in ["ics_vol", "wpn_vol", "tacan_vol", "ils_vol", "uhf1_vol", "uhf2_vol"]:
		d[n] = f_ics_vol
	# the F-15I's KY-58 cipher text selector: 0 NORM, 1 ONLY (TO 1F-15E-1 p. 1-120)
	d["cipher_text"] = func(tv, name, now, memo):
		if tv.cockpit.ufc != null and tv.cockpit.mpd != null:
			return 1.0 if tv.cockpit.ufc.comms_state().only else 0.0
	# the F-15I's MIC switch: 0 OFF, 1 ON, 2 RAD ORIDE (TO 1F-15E-1 p. 1-118)
	d["mic"] = func(tv, name, now, memo):
		if tv.cockpit.ufc != null and tv.cockpit.mpd != null:
			return float(tv.cockpit.ufc.comms_state().mic)
	var f_iff_m4 := func(tv, name, now, memo):
		if tv.cockpit.ufc != null and tv.cockpit.mpd != null:
			var at := int(tv.cockpit.ufc.f15_iff_state(name.trim_prefix("iff_")))
			return float(2 - at if name in IFF_TOP_FIRST else at)
	for n: String in ["iff_m4", "iff_crypto", "iff_master", "iff_reply", "iff_antenna"]:
		d[n] = f_iff_m4
	# the F-15I's slipway switch: 0 CLOSE, 1 OPEN, 2 ORIDE (TO 1F-15E-1 p. 1-16)
	d["slipway"] = func(tv, name, now, memo):
		if tv.flight != null and int(tv.flight.switch("ar_oride")) >= 0:
			return 2.0 if int(tv.flight.switch("ar_oride")) == 1 else float(bool(tv.refuel_door))
	# the F-15I's VTRS record switch: 0 UNTHREAD, 1 ENABLE
	d["vtrs_enable"] = func(tv, name, now, memo):
		if tv.cockpit.mpd != null:
			return 1.0 if tv.cockpit.mpd.vtrs_enabled() else 0.0
	# the RWR's tones (rwr.gd), on the modern F-16s
	var f_threat_vol := func(tv, name, now, memo):
		if tv.weapons.ews != null:
			return tv.weapons.rwr.threat_volume if name == "threat_vol" else tv.weapons.rwr.launch_volume
	for n: String in ["threat_vol", "msl_vol"]:
		d[n] = f_threat_vol
	# the flight model's (IafFlight.switch; -1: none)
	var f_parking_brake := func(tv, name, now, memo):
		if tv.flight != null and tv.get("_own_keys_in_table") and int(tv.flight.switch(name)) >= 0:
			return float(tv.flight.switch(name))
	for n: String in ["parking_brake", "master_fuel", "eng_feed", "fuel_qty_sel"]:
		d[n] = f_parking_brake
	# the F-15s'
	var f_eng_master_l := func(tv, name, now, memo):
		if tv.flight != null and int(tv.flight.switch(name)) >= 0:
			return float(tv.flight.switch(name))
	for n: String in [
		"eng_master_l",
		"eng_master_r",
		"eng_contr_l",
		"eng_contr_r",
		"emer_gen",
		"ext_pwr",
		"gen_l",
		"gen_r",
		"jfs_switch"
	]:
		d[n] = f_eng_master_l
	var f_gnd_pwr_1 := func(tv, name, now, memo):
		if tv.flight != null and int(tv.flight.switch(name)) >= 0:
			var p := int(tv.flight.switch(name))
			return float(GND_PWR_NODE[p] if name in GND_PWR_THREE else p)
	for n: String in ["gnd_pwr_1", "gnd_pwr_2", "gnd_pwr_3", "gnd_pwr_4", "gnd_pwr_cc", "gnd_pwr_pacs", "gnd_pwr_mpdp"]:
		d[n] = f_gnd_pwr_1
	# the F-16's lock lever: 0 down, the canopy closed and locked (the flight model's step); 1 up
	d["canopy_lock"] = func(tv, name, now, memo):
		if tv.flight != null:
			return 0.0 if tv.flight.start_on("canopy") else 1.0
	# the F-35I's ENGINE OFF / MOTOR / NORM: not running keeps MOTOR or OFF
	d["eng"] = func(tv, name, now, memo):
		if tv.flight != null:
			return 2.0 if tv.flight.start_on("engine") else (1.0 if is_equal_approx(now, 1.0) else 0.0)
	# the F-15I's flyup enable switch: the TF's manual flyup (nav_pod.gd man_flyup, command 242 p1 1)
	d["man_flyup"] = func(tv, name, now, memo):
		if tv.weapons.nav != null:
			return 1.0 if tv.weapons.nav.man_flyup else 0.0
	# the F-15I's NCTR enable switch (radar.rs nctr_enable)
	d["nctr_enable"] = func(tv, name, now, memo):
		return 1.0 if bool(tv.weapons.radar.real.get("apg70", {}).get("nctr_enable", false)) else 0.0
	# its EWWS enable switch, under its guard (ews.rs Ewws)
	d["ewws_enable"] = func(tv, name, now, memo):
		if tv.weapons.ews != null:
			return 1.0 if bool(tv.weapons.ews.ewws_state().enable) else 0.0
	# the F-15I's armament safety switch: OVERRIDE is the gear handle's interlock bypassed
	# (player_weapons.gd safety_off, Shift + S), solenoid held only with the gear handle down and power on
	d["armt_oride"] = func(tv, name, now, memo):
		var powered: bool = tv.flight == null or tv.cockpit.power >= 1
		var held: bool = ClassDB.class_call_static(
			"IafRelease", "armt_override_held", tv.weapons.safety_off, tv.gear_down, powered
		)
		tv.weapons.safety_off = held
		return 1.0 if held else 0.0
	# The F-35I's controls whose system reads the switch (modern-iaf/docs/cockpit.md §5.12): the switch's own position
	# handed to the system each frame (its start the model's), the switch kept as it is.
	# JETTISON: ALL / EXT / SEL, what EMER JETT drops (player_weapons.gd jett_select)
	d["jett_sel"] = func(tv, name, now, memo): tv.weapons.jett_select = roundi(now)
	# COM A: the radio calls' volume, the game's level at the model's position (0.5)
	d["com_a"] = func(tv, name, now, memo):
		if tv.get("sounds") != null:
			tv.sounds.radio_gain = now / COM_A_REST
	# AUTO RECOVERY off: no "Pull up" (flight_sounds.gd gcas_off)
	d["auto_recovery"] = func(tv, name, now, memo):
		if tv.get("sounds") != null:
			tv.sounds.gcas_off = now < 0.5
	return d


## The EWS's "twd" or "cmds" state (ews.gd twd_state / cmds_state), read once into `memo`.
static func _ews(tv: Object, memo: Dictionary, which: String) -> Dictionary:
	if not memo.has(which):
		memo[which] = tv.weapons.ews.twd_state() if which == "twd" else tv.weapons.ews.cmds_state()
	return memo[which]


## The position of the control of system `name` (held or not; NAN: no such control).
func system_value(name: String) -> float:
	for e in _controls:
		if e[1].get("system", "") == name:
			return value(e[1])
	return NAN


## A jet system row's flight model switch, scale and offset: "sys:<switch>[/<scale>[/<offset>]][!]" (the switch's
## position is the control's × scale + offset: a slide's 0…1, the F-16's oxygen levers' -1…1).
static func _sys(name: String) -> Array:
	var parts := name.trim_prefix("sys:").trim_suffix("!").split("/")
	return [
		parts[0],
		float(parts[1]) if parts.size() > 1 else 1.0,
		float(parts[2]) if parts.size() > 2 else 0.0,
	]


## The F-15I's switches of a system beginning `system` set ON (the display power rockers' "mpd"; the store's
## positions).
func gens_on(system: String) -> int:
	var sw: Dictionary = get_parent().switches
	var n := 0
	for e in _controls:
		if String(e[1].get("system", "")).begins_with(system) and float(sw.get(e[1].prop, 0.0)) > 0.5:
			n += 1
	return n


## Switch of system `name` moved to `v` from `was`: the system's command (terrain_view.gd _press, as the key sends it)
## or state.
func _system_put(name: String, v: float, was := NAN) -> void:
	var cmd: Callable = get_parent().command
	if name.begins_with("f15c_"):
		if cmd.is_valid():
			F15C_PANELS.put(cmd.get_object(), name, v)
		return
	if name in TWIN_SWITCHES:  # command 320: p1 the switch, p2 its position
		var pos := roundi(v)
		if name in GND_PWR_THREE:
			pos = GND_PWR_NODE.find(pos)
		var tv2: Object = cmd.get_object() if cmd.is_valid() and name.begins_with("gen_") else null
		var gen: bool = tv2 != null and tv2.get("flight") != null and tv2.flight.start_on("main_power")
		cmd.call([320, TWIN_SWITCHES.find(name), pos])
		if tv2 != null and tv2.get("flight") != null and tv2.flight.start_on("main_power") != gen:
			if tv2.get("addon") != null and tv2.addon.has_method("log_step"):
				tv2.addon.log_step("main_power", not gen)  # the checklist's generators step
		return
	if name == "radar15":  # OFF, STBY, OPR (ON): command 219's p1 -1, 2, 1
		cmd.call([219, [-1, 2, 1][clampi(roundi(v * 2.0), 0, 2)], 4])
		return
	if name == "rdr_alt15":  # the F-15I's RDR ALT: OFF, ON, OVERRIDE (TO Fig 1-44); the radar altimeter on at ON only
		if is_nan(was) or (roundi(v) == 1) != (roundi(was) == 1):
			cmd.call([219, 1 if roundi(v) == 1 else -1, 5])
		return
	if name == "mpd":  # the F-15I's display power rockers, one system (MFD, command 219's p2 2): on with any ON
		if is_nan(was) or (v > 0.5) != (was > 0.5):
			cmd.call([219, 1 if gens_on("mpd") > 0 else -1, 2])
		return
	if name == "nav_flir":  # OFF cuts the pod's power (command 219, p2 6), STBY and ON power it and set the FLIR
		if is_nan(was) or (v > 0.5) != (was > 0.5):
			cmd.call([219, 1 if v > 0.5 else -1, 6])
		var tv0: Object = cmd.get_object() if cmd.is_valid() else null
		if tv0 != null and tv0.get("weapons") != null and tv0.weapons.nav != null:
			tv0.weapons.nav.flir_stby = v < 1.5
		return
	if name in F35_START:  # a command as the switch moves into or out of its on position: p1 1 on, -1 off
		var at: float = F35_START[name][1]
		if is_nan(was) or (v > at) != (was > at):
			cmd.call([F35_START[name][0], 1 if v > at else -1, 0])
		return
	if name in START_CMD:  # the start-up switches of three positions: p1 -1 OFF, 2 the in-between position, 1 on
		var p := roundi(v)
		var mid := -1 if name == "starter" else 1  # START 1, BATT, STBY
		cmd.call([START_CMD[name][0], -1 if p == 0 else (2 if p == mid else 1), START_CMD[name][1]])
		return
	if name.begins_with("sys:"):  # a jet system's switch: command 326 (terrain_view.gd JET_SWITCHES), p2 the position;
		# a "!" row toggles on its press
		var f := _sys(name)
		var tv1: Object = cmd.get_object() if cmd.is_valid() else null
		var i: int = tv1.JET_SWITCHES.map(func(e): return e[0]).find(f[0]) if tv1 != null else -1
		if i >= 0 and not name.ends_with("!"):
			cmd.call([326, i, roundi(v * float(f[1]) + float(f[2]))])
		elif i >= 0 and v > 0.5 and not was > 0.5:
			cmd.call([326, i, -1])
		return
	if name in FUEL_SWITCHES:  # command 270: p1 the switch, p2 its position
		cmd.call([270, FUEL_SWITCHES.find(name), roundi(v)])
		return
	# The ICP's DRIFT C/O switch: command 252 p1 6 (cockpit.gd HUD_PANEL's drift), p2 the position: 0 WARN RESET
	# (springing back to NORM), 1 NORM, 2 DRIFT C/O.
	if name == "hud_drift":
		cmd.call([252, 6, roundi(v)])
		return
	if name == "canopy_lock":  # the F-16's lock lever down (p1 1) or up (-1): command 215; a canopy still up refuses it
		cmd.call([215, -1 if v > 0.5 else 1, 0])
		return
	var tv: Object = cmd.get_object() if cmd.is_valid() else null
	if tv == null or tv.get("weapons") == null:
		return
	var on := v > 0.5
	match name:
		"canopy_switch":  # held at OPEN (1) or CLOSE (-1): the canopy runs while it is (sim_flight.gd)
			if tv.get("addon") != null and tv.addon.has_method("canopy_switch"):
				tv.addon.canopy_switch(v)
		"master_arm":  # command 202 flips it (and clears SIMULATE); down (-1) is SIMULATE: safe, the HUD's SIM
			if on != tv.weapons.master_arm:
				tv._press([202, 0, 0])
			tv.weapons.master_sim = v < -0.5 and tv.weapons.modern_f16
		"laser_arm":  # command 241 flips it
			if on != tv.weapons.laser_arm:
				tv._press([241, 0, 0])
		"ap_disc":  # command 294 flips it
			if on != bool(tv.get("ap_disc")):
				tv._press([294, 0, 0])
		"flcs_reset":  # the FLT CONTROL panel's FLCS RESET, spring-loaded to OFF: command 295 at RESET
			if on:
				tv._press([295, 0, 0])
		"jett_knob":
			if tv.cockpit.mpd != null:
				tv.cockpit.mpd.jett_knob(roundi(v))
		"hud_sym":  # the F-15I's HUD control panel, its keys' commands: 305 p1 6 SYM between NORM and REJ
			if tv.cockpit.mpd != null and (v < 1.5) != bool(tv.cockpit.mpd.hud_ctl().rej):
				tv._press([305, 6, 0])
		"hud_vid_cont", "hud_vid_brt":  # p1 7 / 8 with p2 the knob's step from 1
			tv._press([305, 7 if name == "hud_vid_cont" else 8, roundi(v) + 1])
		"hud_test":  # p1 9 the test button held, 10 let go
			tv._press([305, 9 if on else 10, 0])
		"hud_aa", "hud_ag", "hud_nav", "hud_inst":  # the master mode buttons: the ']' / '[' keys' (which in the mode
			# itself step its weapons: not sent then), the N key's and p1 5
			var mode := ["hud_nav", "hud_aa", "hud_ag", "hud_inst"].find(name)
			if on and tv.cockpit.mpd != null and int(tv.cockpit.mpd.state(0).master) != mode:
				tv._press([[98, 0, 0], [62, 0, 0], [60, 0, 0], [305, 5, 0]][mode])
		"emer_jett":  # the push: command 72
			if on:
				tv._press([72, 0, 0])
		"alt_rel":  # the F-16's ALT REL push, the alternate to the stick's WPN REL (T.O. GR1F-16CJ-34-1-1 p. 1-33):
			# its press and release commands, 64 and 65
			if on:
				tv._press([64, 0, 0])
			elif not is_nan(was) and was > 0.5:
				tv._release_command([65, 0, 0])
		"hud_scales", "hud_fpm", "hud_alt", "hud_velocity", "hud_ded", "hud_depr":  # the HUD control panel: command 252
			var k := name.trim_prefix("hud_")
			var top := 1.0 if k == "velocity" else 2.0
			tv._press([252, tv.cockpit.HUD_PANEL.find(k), roundi(top - v)])
		"depr_ret":
			tv.cockpit.depr_mr = v * DEPR_MAX_MR
		"ehsi_mode":  # the EHSI's M button: command 253
			if on:
				tv._press([253, 0, 0])
		"a_a", "a_g":  # the ICP's A-A / A-G: the master mode, pressed again NAV
			if on:
				tv.weapons.icp_master(name == "a_a")
		"dcs_ud", "dcs_rs":  # the ICP's DCS rocker: up / down (16 / 17), RTN / SEQ (18 / 19) on one property each
			if absf(v) > 0.5:
				tv._press([250, (16 if v > 0.0 else 17) if name == "dcs_ud" else (19 if v > 0.0 else 18), 0])
		_ when name.begins_with("icp_"):  # an ICP key: command 250 with its number (IafUfc.press)
			if on:
				tv._press([250, int(name.trim_prefix("icp_")), 0])
		"mfd_brt":  # command 216: thousandths up or down
			tv._press([216, roundi((v - Settings.mfd_brightness) * 1000.0), 0])
		"hmd_brt", "mfd_step":  # the F-35I's spring-loaded BRT rockers: a step (2.5 %) up or down as they are pushed
			if absf(v) > 0.5:
				tv._press([123 if name == "hmd_brt" else 216, 25 * int(signf(v)), 0])
		"ipp_start":  # the F-35I's IPP knob turned to START (its last position): the engine start, as the key's
			if v > 1.5:
				tv._press([212, 1, 0])
		"alt_gear":  # the F-35I's ALT GEAR EXTENSION, the F-16's ALT GEAR handle: the gear down when it is up (command 14
			# moves the lever; T.O. GR1F-16CJ-1 p. 1-106)
			if on and not tv.gear_down:
				tv._press([14, 0, 0])
			if tv.get("flight") != null and tv.flight.has_method("set_alt_gear"):
				tv.flight.set_alt_gear(on)  # the gear's stored air with hydraulic system B lost (failures.rs)
		"man_flyup":
			if tv.weapons.nav != null:
				tv.weapons.nav.man_flyup = on
		"nctr_enable":
			tv.weapons.radar.nctr_enable(on)
		"ewws_enable":
			if tv.weapons.ews != null:
				tv.weapons.ews.ewws_enable(on)
				tv.weapons.ewws_jammer_sync()
		"armt_oride":  # OVERRIDE holds only with the gear handle down and power on (the next sync drops it otherwise)
			tv.weapons.safety_off = on
		"alt_flaps":  # command 12 flips the flaps lever
			if on != (float(tv.flaps) > 0.0):
				tv._press([12, 0, 0])
		"air_refuel":  # command 296: p1 1 open, -1 close (modern-iaf/docs/research/air-refuelling.md §8.2)
			if on != bool(tv.refuel_door):
				tv._press([296, 1 if on else -1, 0])
		"twd_open":
			if tv.weapons.ews != null:
				tv.weapons.ews.set_open(on)
		"twd_unknowns":
			if tv.weapons.ews != null:
				tv.weapons.ews.set_unknowns(on)
		"twd_sep":  # the push: held
			if tv.weapons.ews != null:
				tv.weapons.ews.twd_button(3, on)
		"cmds_mode":
			if tv.weapons.ews != null:
				tv.weapons.ews.cmds_mode(roundi(v))
		"cmds_prgm":
			if tv.weapons.ews != null:
				tv.weapons.ews.cmds_set_program(roundi(v))
		"cmds_ch", "cmds_fl", "cmds_o1", "cmds_o2", "cmds_rwr", "cmds_jmr", "cmds_mws", "cmds_jett":
			if tv.weapons.ews != null:
				tv.weapons.ews.cmds_switch(name.trim_prefix("cmds_"), on)
		"dl":
			if tv.weapons.ews != null:
				tv.weapons.ews.link_power(on)
		"jtids":  # POLL, NORM, SIL, HOLD their own modes (datalink.rs Mode)
			if tv.weapons.ews != null:
				tv.weapons.ews.link_mode(roundi(v))
		"iff_m4", "iff_crypto", "iff_master", "iff_reply", "iff_antenna":  # the F-15I's remote intercom panel's IFF
			if tv.get("cockpit") != null and tv.cockpit.ufc != null and tv.cockpit.mpd != null:  # (IafUfc.f15_iff_switch)
				var at := roundi(v)
				tv.cockpit.ufc.f15_iff_switch(name.trim_prefix("iff_"), 2 - at if name in IFF_TOP_FIRST else at)
		"slipway":
			if tv.flight != null:
				tv.flight.set_switch("ar_oride", 1 if roundi(v) == 2 else 0)
				if on != bool(tv.refuel_door):
					tv._press([296, 1 if on else -1, 0])
		"vtrs_enable":
			if tv.cockpit.mpd != null:
				tv.cockpit.mpd.vtrs_enable(on)
		"vtrs_reset":  # held or clicked: the minutes remaining counter back to a full tape
			if on and tv.cockpit.mpd != null:
				tv.cockpit.mpd.vtrs_reset()
		"nav_flir_gain":  # the F-15I's NAV FLIR GAIN knob (the knob keeps its own turn): the FLIR's gain step over it
			if tv.weapons.nav != null:
				tv.weapons.nav.gain_i = roundi(v * (tv.weapons.nav.GAINS.size() - 1))
		"ics_vol", "wpn_vol", "tacan_vol", "ils_vol", "uhf1_vol", "uhf2_vol", "cipher_text", "mic":
			# The F-15I's intercom panel (docs/f15i.md §4.5): its volumes, MIC, the KY-58's cipher text selector.
			if tv.cockpit.ufc != null and tv.cockpit.mpd != null:
				tv.cockpit.ufc.set_level("only" if name == "cipher_text" else name.trim_suffix("_vol"), v)
		"vw_silence":  # the F-15I's voice warning silence pushbutton (the key Ctrl + Alt + Q's, command 307)
			if on:
				cmd.call([307, 0, 0])
		"threat_vol":
			if tv.weapons.ews != null:
				tv.weapons.rwr.threat_volume = v
		"msl_vol":
			if tv.weapons.ews != null:
				tv.weapons.rwr.launch_volume = v
		"stores_config":
			tv.cat3 = on
		"mpo":
			tv.mpo = on
		"ap_pitch", "ap_roll":  # the PITCH switch drops back to A/P OFF when the autopilot will not engage
			if tv.has_method("set_ap_switch"):
				tv.set_ap_switch(0 if name == "ap_pitch" else 1, roundi(v))
		"hmcs":  # the HMCS SYM INT knob: OFF takes the helmet display's power
			tv.cockpit.helmet_power = v > 0.0
		"lamp_test":  # MAL & IND LTS: every lamp lit while held
			tv.cockpit_3d.lamp_test = on
		"master_caution":  # the push-light: the MASTER CAUTION lamp out until the next caution
			if tv.cockpit.mpd != null:  # the F-15I: held, the castle switch moves the MPD cautions (IafMpd)
				tv.cockpit.mpd.set_mc_held(on)
			if on:
				tv.cockpit.indicators[0] = false
				tv.cockpit_3d.acknowledge()
		"f_ack":  # the F-16's F-ACK push: the pilot fault list's next page acknowledged, or a fault recall
			if on:
				tv.cockpit_3d.fault_ack()
		"elec_reset":  # the ELEC panel's CAUTION RESET: ELEC SYS's part of MASTER CAUTION out (FlightGear's)
			if on:
				tv.cockpit_3d.acknowledge(true)
		"eject":  # the F-35I's seat firing handle: each pull one of the E key's three presses (within a second of the one
			# before: a stray click never fires the seat), the seat at ARM only
			if on and is_equal_approx(float(get_parent().switches.get(SEAT_ARM, 1.0)), 1.0):
				tv._eject_key()
		"ipp_off":  # the F-35I's IPP EMER OFF: the IPP shut down (command 211 off, as the IPP switch at OFF)
			if on:
				tv._press([211, -1, 0])
		"fire_push":  # the F-35I's ENG FIRE push-light: the fire extinguisher (command 73, the X key; inferred)
			if on:
				tv._press([73, 0, 0])
			# The F-15I's FIRE EXT into TEST (-1): the fire voice warning with the fire lights (IafCockpit3d eng_fire;
			# TO 1F-15E-1 p. 2-7, engine start item 3), on power
			elif v < -0.5 and not (was < -0.5) and tv.cockpit.power >= 1:
				tv.damage_sound("VOC_BBETTY", "BTY_FIRE")
		"video_brt", "video_cont":  # the F-35I's VIDEO BRT / CONT rockers: the helmet's picture a step (terrain_view.gd)
			if absf(v) > 0.5:
				tv.helmet_video_adjust(name == "video_cont", int(signf(v)))


## The control lit under the pointer ([its mesh, its record]), null when none: it keeps the clicks and the wheel until
## the pointer moves off it, so a lever moved by its own click or wheel step (the HUD's DAY / AUTO BRT / NIGHT switch)
## still takes the next one.
func _lit():
	for e in _controls:
		if e[0] == _hover and is_instance_valid(_hover) and _hover.is_visible_in_tree():
			return e
	return null


func _highlight(mi: MeshInstance3D) -> void:
	if mi == _hover:
		return
	if is_instance_valid(_hover):
		_overlay(_hover, null)
	_hover = mi
	if mi != null:
		_overlay(mi, _light)


## Lays `m` over `mi`.
static func _overlay(mi: MeshInstance3D, m: Material) -> void:
	mi.material_overlay = m
