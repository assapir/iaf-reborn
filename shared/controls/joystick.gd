# The joystick (autoload "Joystick"; docs/controls.md §5): the original's DirectInput poller FUN_004df560, run every
# idle frame (FUN_004e1df0), ported onto Godot's joypad API (SDL). One device: the first connected joypad (the original
# used the first DirectInput joystick its EnumDevices callback FUN_004e0f90 could open); in Modern IAF a role's axis may
# sit on a second device (role_names). Each poll turns the axes into the original's game events, sent only when the
# value changes: GEV 1 stick (x, y ±100), GEV 9 throttle (0..100), GEV 10 rudder (±100) and GEV 22 from the POV hat
# (the snap views). The values are whole numbers; in Modern IAF the stick's are not rounded (_stick_value).
# Buttons reach the key table in the scenes (FUN_004e0dc0 → record +0x1c); in Modern IAF a second device's buttons too
# (button_devices, button_of).
extends Node

## The original's DirectInput axes lX, lY, lZ, lRz as Godot axis numbers: Settings.joy_axes
## (default [0, 1, 2, 3]; ours: Godot / SDL hide the DirectInput axis names, docs/controls.md §5.2).
## DIPROP_DEADZONE 2500 (of 10000) on lX, lY and the rudder axis (@4e116f, 4e11f3, 4e12e2 / 4e1333); none on lZ
const DEAD_ZONE := 0.25
## Ours (Devices page "Stick response" = Soft centre, Settings.stick_response "soft"; docs/controls.md §5): a 5 %
## dead zone on x, y and the rudder, then on x and y an expo curve out = (1 − e)·in + e·in³ (inferred: the FM
## turns small deflections into a lot of g and roll rate). Full deflection and the sign are kept.
const SOFT_DEAD_ZONE := 0.05
const SOFT_EXPO := 0.6
## Ours (Devices page "Throttle rocker" = Roll trim, Settings.rocker_trim): the spring-centred rocker on a 5th axis
## (the T.Flight Hotas X's in its 5-axis mode: Godot axis 4; Settings.joy_axes[4] when given) trims roll while
## held. Its rest wobbles, so a 10 % dead zone. Godot reads an axis as 0 until the device's first event for it,
## which our trigger mapping turns into −1 (full left; seen on the Mac): the rocker counts only once its reading
## has changed from the flight's first one (rocker_first).
const ROCKER_AXIS := 4
const ROCKER_DEAD_ZONE := 0.1
## The rocker's first reading this flight (NAN = not read yet) and whether it has moved since.
var rocker_first := NAN
var rocker_moved := false
## The hat as Godot reports it: the D-pad buttons.
const HAT := [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT]
## POV (hundredths of a degree) → GEV 22 (p1 angle, p2 numpad digit) (@4dfa2c..4dfbae): the snap-view keys'
## own values; centred (0xffff) sends (−1, 5).
const POV := {
	0: [0, 8],
	4500: [45, 9],
	9000: [90, 6],
	13500: [135, 3],
	18000: [180, 2],
	22500: [225, 1],
	27000: [270, 4],
	31500: [315, 7],
	0xffff: [-1, 5]
}
## Ours (Modern IAF's Joystick screen, modern-iaf/docs/front-end.md §9): per axis of Settings.joy_axes (x, y, throttle,
## rudder, rocker) [invert, dead zone]; empty (the original game) = no invert and the dead zones above. A joy_axes entry
## of −1 is no axis: it reads the centre and its Devices choice does nothing.
var tune: Array = []
## Ours: an unknown stick (no SDL gamepad mapping) reports its buttons by raw index and its hat as the D-pad
## buttons 11..14, so a 12th..15th button is the same event as a hat direction. Such a stick gets a mapping:
## buttons 0..10 keep their index, 11..16 move to 15..20 (misc1, paddles, touchpad), the hat stays on 11..14;
## buttons from the 18th on are lost (Godot has 21 gamepad buttons). docs/controls.md §5.2.
const REMAP_BUTTONS := [
	"a",
	"b",
	"x",
	"y",
	"back",
	"guide",
	"start",
	"leftstick",
	"rightstick",
	"leftshoulder",
	"rightshoulder",
	"misc1",
	"paddle1",
	"paddle2",
	"paddle3",
	"paddle4",
	"touchpad"
]

## Tests: device ids to treat as connected (Godot has no script hook to plug a joypad in), and their names
## (Godot leaves fake ones unnamed).
var fake_devices: Array = []
var fake_names := {}
## Ours (Modern IAF's Joystick screen, a throttle or pedals as a second device): per role (x, y, throttle, rudder,
## rocker) the name of the device its axis is on; "" or absent = the main joystick. The roll role's device is the main
## joystick when connected (device()). The original game leaves it empty: one device, as its EnumDevices callback.
var role_names: Array = []
## Ours (Modern IAF): the devices other than the main joystick whose buttons are bound, by key (dev_key()); a button b
## on button_devices[i] is bound as (i + 1) * BUTTON_SLOT + b (button_of()). The original game leaves it empty: only
## the main joystick's buttons.
var button_devices: Array = []
const BUTTON_SLOT := 1000
## The flight scene while it takes the events; without one, poll() still runs and its events are
## dropped (the original's poller runs in the menus too).
var consumer: Node = null
## The last values sent (this+0x144 x, +0x148 y, +0x14c throttle, +0x150 rudder; kept across flights).
## The stick's are untyped: whole numbers in the 1998 game, floats in Modern IAF (_stick_value).
var last_x = 0
var last_y = 0
var last_throttle := 0
var last_rudder := 0
## POV: the last state (DAT_0064acdc, 0xffff = centred at start), whether a direction was sent
## (DAT_008338ec) and the release to send before the next one (DAT_008338e0 / e4: (−1, −digit)).
var _pov_last := 0xffff
var _pov_sent := false
var _pov_release := [-1, -5]
## The default table's button column from a matching menu/joy/*.joy (FUN_004e1590): record → button
## (records not listed: none); null = no file matched, the table's own column.
var default_buttons = null
var _device := -1
## The device's input axes from its USB HID report descriptor (IafHid, docs/controls.md §5.2); −1 = unknown
## (Windows, tests).
var axis_count := -1
## The device in use got our mapping (see REMAP_BUTTONS).
var remapped := false


## The joystick in use: the roll role's device when it names a connected one, else the first connected joypad, −1 =
## none. It flies the jet: its buttons, its hat and every role without a device of its own.
func device() -> int:
	var main := by_name(_role_name(0))
	if main >= 0:
		return main
	var ids := connected()
	return int(ids[0]) if not ids.is_empty() else -1


## The connected joypads. Tests (Settings.isolated()) see only their fake devices, never a real stick that happens to
## be plugged in.
func connected() -> Array:
	return fake_devices + ([] if Settings.isolated() else Input.get_connected_joypads())


## A device's name as Godot reports it (a fake device's from fake_names).
func joy_name(d: int) -> String:
	return str(fake_names.get(d, Input.get_joy_name(d)))


## The connected device whose key (dev_key()) is `n`, −1 = none ("" names none).
func by_name(n: String) -> int:
	if n != "":
		for d in connected():
			if dev_key(d) == n:
				return int(d)
	return -1


## Ours: device id → [its name, its key]. A device's key is its name; a second device of the same name plugged in
## while the first is connected is "<name> #2" (the lowest number free among the connected ones of that name), and
## keeps it until it is pulled out, so a pulled-out twin never hands its roles or buttons to the other one.
var _keys := {}


## The name the store keeps device d under: joy_name(), "#2".. for a twin (_keys).
func dev_key(d: int) -> String:
	var ids := connected()
	for k in _keys.keys():
		if not k in ids or _keys[k][0] != joy_name(k):
			_keys.erase(k)
	var fresh := ids.filter(func(i): return not _keys.has(i))
	fresh.sort()
	for i in fresh:
		var n := joy_name(i)
		var taken := _keys.values().filter(func(v): return v[0] == n).map(func(v): return v[1])
		var no := 1
		while (n if no == 1 else "%s #%d" % [n, no]) in taken:
			no += 1
		_keys[i] = [n, n if no == 1 else "%s #%d" % [n, no]]
	return str(_keys[d][1]) if _keys.has(d) else joy_name(d)


func _role_name(r: int) -> String:
	return str(role_names[r]) if role_names.size() > r else ""


## The device role r (x, y, throttle, rudder, rocker) reads: its own by name, else the main joystick; −1 = not
## connected. A device plugged in or pulled out mid-flight counts from the next poll.
func role_device(r: int) -> int:
	var n := _role_name(r)
	return device() if n == "" else by_name(n)


## Role r has an axis on a connected device.
func _live(r: int) -> bool:
	return _axis_no(r) >= 0 and role_device(r) >= 0


## The Devices page choices act only with a joystick (this+0x18..0x20 "device has the axis" &&
## this+0x24..0x2c the choice, FUN_004df4e0). Godot cannot tell a missing axis: a device has all four.
func stick_used() -> bool:
	return Settings.flight_controls == 1 and (_live(0) or _live(1))


## Stick axis k (0 x, 1 y) driven by the joystick; the original = stick_used().
func stick_axis_used(k: int) -> bool:
	return stick_used() and _live(k)


## Ours (Modern IAF's role None, modern-iaf/docs/front-end.md §9.2): one stick axis on the joystick, the other on its
## keys. Never in the original game (its joy_axes always name an axis).
func stick_mixed() -> bool:
	return stick_used() and not (_live(0) and _live(1))


func throttle_used() -> bool:
	return Settings.throttle == 1 and _live(2)


func rudder_used() -> bool:
	return Settings.rudder == 1 and _live(3)


## The Godot axis of Settings.joy_axes entry r (x, y, throttle, rudder, rocker), −1 = none.
func _axis_no(r: int) -> int:
	if r == 4:
		return Settings.joy_axes[4] if Settings.joy_axes.size() > 4 else ROCKER_AXIS
	return int(Settings.joy_axes[r]) if Settings.joy_axes.size() >= 4 else r


## Role r's axis on its device (−1..1), inverted when `tune` says; the centre when r has no axis or its device is not
## connected.
func _read(r: int) -> float:
	var i := _axis_no(r)
	var d := role_device(r)
	if i < 0 or d < 0:
		return 0.0
	var v := axis(d, i)
	return -v if tune.size() > r and tune[r][0] else v


## Axis r's dead zone: `tune`'s, else `dz` (the original's).
func _dz(r: int, dz: float) -> float:
	return float(tune[r][1]) if tune.size() > r else dz


## Each role's sense in the events poll() sends (x, y, throttle, rudder, rocker): Godot reads a lever or stick pushed
## forward as −1, the original turns that into y = 100 (MulDiv(lY, −200, …) + 100, @4df770) and throttle = 100
## (MulDiv(lZ, −100, …) + 100, @4df825); x, the rudder and the rocker keep Godot's sense.
const SENSE := [1.0, -1.0, -1.0, 1.0, 1.0]


## Role r (x, y, throttle, rudder, rocker) on its device after `tune`'s invert and dead zone, in Godot's sense (−1..1):
## the one shaping poll(), raw_throttle() and rocker() read.
func shaped(r: int) -> float:
	var v := _read(r)
	var soft: bool = Settings.stick_response == "soft"
	match r:
		0, 1:
			return stick_curve(v, soft, _dz(r, -1.0))
		3:
			return _dead(v, _dz(3, SOFT_DEAD_ZONE if soft else DEAD_ZONE))
		4:
			return _dead(v, _dz(4, ROCKER_DEAD_ZONE))
	return v  # the throttle: no dead zone (none on lZ)


## Role r as the game reads it (−1..1, SENSE applied): the lever forward fills the Joystick screen's throttle bar as
## it gives full power (the Mac finding of 2026-11-11: the bars showed Godot's raw sense, the throttle's reversed).
func role_value(r: int) -> float:
	return SENSE[r] * shaped(r)


## FUN_004e0f40: the throttle axis (0..100) while used, else −1 (the autopilot's re-sync, docs/autopilot.md).
func throttle_axis() -> int:
	return last_throttle if throttle_used() else -1


## The rocker −1..1 (right +) while Settings.rocker_trim is on, else 0; squared, so a light push trims slowly
## (half rocker = a quarter of the rate) and full rocker at the full rate.
func rocker() -> float:
	# On the main joystick only with a 5th axis (the Devices page's choice); on a device of its own, always.
	if not _live(4) or (role_device(4) == device() and not has_fifth_axis()):
		return 0.0
	var v := _read(4)
	if not Settings.rocker_trim:
		return 0.0
	if not rocker_moved:
		if is_nan(rocker_first):
			rocker_first = v
		if v == rocker_first:
			return 0.0
		rocker_moved = true
	var r := shaped(4)
	return r * absf(r)


## A joystick with a 5th axis is connected (or one whose axis count is unknown): the Devices page shows "Throttle
## rocker" only then.
func has_fifth_axis() -> bool:
	return device() >= 0 and (axis_count >= 5 or axis_count < 0)


## A key-table key event dropped while an axis is used (FUN_004e0b80): roll / pitch (2, 3) with the stick,
## RPM ± 5 and the throttle presets (5, 6, 9) with the throttle, the rudder keys (10) with the rudder.
func drops_key(id: int) -> bool:
	match id:
		2:
			return stick_axis_used(0)
		3:
			return stick_axis_used(1)
		5, 6, 9:
			return throttle_used()
		10:
			return rudder_used()
	return false


## A joypad button event as a binding (key_table's joystick column): the main joystick's button (physical_button()),
## a bound second device's as its slot (button_devices) · BUTTON_SLOT + its button; −1 for the hat, another device, or
## (`slot_of`, the Joystick screen while it listens: a Callable(key) → slot that adds the device) none.
func button_of(event: InputEvent, slot_of := Callable()) -> int:
	if not event is InputEventJoypadButton or device() < 0 or not event.device in connected():
		return -1
	var d: int = event.device
	var b := physical_button(int(event.button_index), d)
	if d == device() or b < 0:
		return b
	if button_devices.is_empty() and not slot_of.is_valid():
		return -1  # the original game: the main joystick only
	var s := button_devices.find(dev_key(d)) + 1
	if s == 0 and slot_of.is_valid():
		s = int(slot_of.call(dev_key(d)))
	return s * BUTTON_SLOT + b if s > 0 else -1


## Binding v's device key ("" the main joystick) and button (button_of()).
func button_split(v: int) -> Array:
	var s := int(v / float(BUTTON_SLOT))
	if s <= 0:
		return ["", v]
	var n: String = str(button_devices[s - 1]) if s <= button_devices.size() else "#%d" % s  # a hand-edited slot
	return [n, v % BUTTON_SLOT]


## A joypad event from the joystick in use.
func ours(event: InputEvent) -> bool:
	return (
		(event is InputEventJoypadButton or event is InputEventJoypadMotion)
		and event.device == device()
		and device() >= 0
	)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # the original polls in every idle frame
	# Ours (docs/controls.md §5.2 "Menus"): a joypad axis never moves the menus' focus. Godot's built-in ui_* actions
	# carry the left stick (axes 0 / 1), so a flight stick off centre or noisy walked the focus around every menu.
	# The D-pad / hat, the buttons and the keyboard keep their ui_* events.
	for a in InputMap.get_actions():
		if String(a).begins_with("ui_"):
			for e in InputMap.action_get_events(a):
				if e is InputEventJoypadMotion:
					InputMap.action_erase_event(a, e)


func _process(_delta: float) -> void:
	if not role_names.is_empty():  # Modern IAF (the 1998 game: one device)
		for i in connected():
			_map_unknown(int(i))  # every device before its first button: its 12th and later off the hat's indices
	var d := device()
	if d != _device:
		_device = d
		_connected(d)
	if consumer == null or not is_instance_valid(consumer):
		consumer = null
		poll()


## A joypad button event's button as the original numbers it (0-based), −1 for the hat (D-pad 11..14: the
## POV, not buttons, as DirectInput reports it). `d`: the device (−1 or the main joystick: `remapped`).
func physical_button(b: int, d := -1) -> int:
	if b >= JOY_BUTTON_DPAD_UP and b <= JOY_BUTTON_DPAD_RIGHT:
		return -1
	if _remapped(d) and b >= JOY_BUTTON_MISC1 and b <= JOY_BUTTON_TOUCHPAD:
		return b - 4
	return b


## Device d (−1: the main joystick) got our mapping: the main one's `remapped`, another's from _map_unknown().
func _remapped(d: int) -> bool:
	return remapped if d < 0 or d == _device else _mapped.has(Input.get_joy_guid(d))


## An axis −1..1; with our mapping (the main joystick's) axes 4 / 5 are gamepad triggers (0..1 in Godot): back to
## −1..1.
func axis(d: int, i: int) -> float:
	var v := Input.get_joy_axis(d, i)
	return v * 2.0 - 1.0 if _remapped(d) and i >= 4 else v


## One FUN_004df560 pass: the events [id, p1, p2] of the axes and the hat that changed.
## The lever as the original reads it (0 idle .. 100 forward), before our detent mapping; −1 without a device.
func raw_throttle() -> int:
	if role_device(2) < 0:
		return -1
	return 100 - _lin(shaped(2), 100)


## Ours (Extras "Throttle detent = MIL", off = −1): the lever's detent `d` maps to MIL (74, the "6" key) — the
## travel below it to 0..74; the first DETENT_HOLD points past it stay MIL (a lever resting in its detent reads a
## point or two over, and 75 already lights AB 1), then 78 (AB 1, the "7" key) .. 100. The original maps the lever
## linearly.
const DETENT_HOLD := 3


## The Devices page's detent choice, both games' one rule: Off = −1 (the linear lever), Set at lever = the lever's raw
## position now (raw_throttle; −1 without a joystick). reborn's Devices page and Modern IAF's Preferences call it.
func detent_choice(set_at_lever: bool) -> int:
	return raw_throttle() if set_at_lever else -1


static func detent_map(t: int, d: int) -> int:
	if d <= 0 or d >= 100:
		return t
	if t <= d:
		return int(round(t * 74.0 / d))
	if t <= d + DETENT_HOLD or d + DETENT_HOLD >= 100:
		return 74
	return int(round(78.0 + (t - d - DETENT_HOLD) * 22.0 / (100 - d - DETENT_HOLD)))


func poll() -> Array:
	var d := device()
	var out := _lost()
	if d < 0:
		return out
	if Settings.flight_controls == 1:
		# MulDiv(lX, 200, max − min) − 100 and MulDiv(lY, −200, max − min) + 100 (@4df6b8, 4df770).
		var x = _stick_value(shaped(0))
		if x != last_x:
			last_x = x
			out.append([1, last_x, last_y])
		var y = -_stick_value(shaped(1))
		if y != last_y:
			last_y = y
			out.append([1, last_x, last_y])
	if throttle_used():
		# MulDiv(lZ, −100, max − min) + 100 (@4df825): lever forward (axis −1) = 100.
		var t := detent_map(raw_throttle(), Settings.throttle_detent)
		if t != last_throttle:
			last_throttle = t
			out.append([9, last_throttle, 0])
	if rudder_used():
		# MulDiv(lRz, 200, max − min) − 100 (@4df8d7).
		var r := _lin(shaped(3), 200) - 100
		if r != last_rudder:
			last_rudder = r
			out.append([10, last_rudder, 0])
	if Settings.flight_controls == 1:
		var pov := _pov(d)
		if pov != _pov_last:
			if _pov_sent:
				out.append([22, _pov_release[0], _pov_release[1]])
			var v: Array = POV.get(pov, [])
			_pov_sent = not v.is_empty()
			if _pov_sent:
				out.append([22, v[0], v[1]])
				_pov_release = [-1, -int(v[1])]
			_pov_last = pov
	return out


## Stick axis v (−1..1) as ±100: the original's whole number; ours (Modern IAF, role_names set) unrounded, so the jet
## gets every step the stick reports.
func _stick_value(v: float) -> Variant:
	return _lin(v, 200) - 100 if role_names.is_empty() else clampf(v, -1.0, 1.0) * 100.0


## Ours (Modern IAF, role_names set): a stick or pedals pulled out mid-flight leave their axis centred, not held where
## they were: one event to the centre as the device goes (the keys fly on then). The original game (role_names empty)
## keeps the last values, as its poller does when a device is lost.
var _had := [false, false, false, false]


func _lost() -> Array:
	var out := []
	if role_names.is_empty():
		return out
	for r in [0, 1, 3]:
		var has := role_device(r) >= 0
		if _had[r] and not has and _axis_no(r) >= 0:
			if r == 3 and Settings.rudder == 1 and last_rudder != 0:
				last_rudder = 0
				out.append([10, 0, 0])
			elif r == 0 and Settings.flight_controls == 1 and last_x != 0:
				last_x = 0
				out.append([1, last_x, last_y])
			elif r == 1 and Settings.flight_controls == 1 and last_y != 0:
				last_y = 0
				out.append([1, last_x, last_y])
		_had[r] = has
	return out


## FUN_004e0a60 (the flush): the hat counts as centred again, so a held direction is sent anew; returns
## the GEV 22 (−1, −5) it sends.
func flush() -> Array:
	_pov_last = 0xffff
	return [22, -1, -5]


## DirectInput's dead zone: the centre within ±dz of the half range (25 %), the rest scaled to the full range.
static func _dead(v: float, dz := DEAD_ZONE) -> float:
	var a := absf(v)
	return 0.0 if a <= dz else signf(v) * (a - dz) / (1.0 - dz)


## A stick axis (−1..1) after the dead zone: the original's linear one, or ours soft (SOFT_DEAD_ZONE + expo); `dz` ≥ 0
## replaces the dead zone (the Joystick screen's, `tune`).
static func stick_curve(v: float, soft: bool, dz := -1.0) -> float:
	if not soft:
		return _dead(v, DEAD_ZONE if dz < 0 else dz)
	var u := _dead(v, SOFT_DEAD_ZONE if dz < 0 else dz)
	return (1.0 - SOFT_EXPO) * u + SOFT_EXPO * u * u * u


## MulDiv(value, scale, 65535) of the axis (−1..1 → DirectInput 0..65535), rounded as MulDiv rounds.
static func _lin(v: float, scale: int) -> int:
	return int(floor((clampf(v, -1.0, 1.0) + 1.0) * 0.5 * scale + 0.5))


## rgdwPOV[0] from the hat buttons: hundredths of a degree clockwise from up, 0xffff = centred.
func _pov(d: int) -> int:
	var u := Input.is_joy_button_pressed(d, HAT[0])
	var r := Input.is_joy_button_pressed(d, HAT[1])
	var dn := Input.is_joy_button_pressed(d, HAT[2])
	var l := Input.is_joy_button_pressed(d, HAT[3])
	if u and r:
		return 4500
	if r and dn:
		return 13500
	if dn and l:
		return 22500
	if l and u:
		return 31500
	if u:
		return 0
	if r:
		return 9000
	if dn:
		return 18000
	if l:
		return 27000
	return 0xffff


func _connected(d: int) -> void:
	default_buttons = null
	remapped = false
	axis_count = -1
	if d < 0:
		print("joystick: none")
		return
	var name := joy_name(d)
	_map_unknown(d)
	remapped = _mapped.has(Input.get_joy_guid(d))
	if remapped:
		print("joystick: unknown device, buttons 12+ moved off the hat's D-pad indices")
	if not Settings.isolated():
		axis_count = IafHid.axis_count(Input.get_joy_guid(d))
	print(
		(
			"joystick: %s (device %d, %s); %s axes on the device; x / y / throttle / rudder read from Godot axes %s"
			% [name, d, Input.get_joy_guid(d), "?" if axis_count < 0 else str(axis_count), str(Settings.joy_axes)]
		)
	)
	_load_joy_map(name)
	Settings.joystick_connected(name)


## Ours: the GUIDs of the devices that got our mapping (is_joy_known() is true after it, for every device of the GUID).
var _mapped := {}


## An unknown device (no SDL gamepad mapping) gets ours (REMAP_BUTTONS), once per GUID.
func _map_unknown(d: int) -> void:
	if Settings.isolated() or _mapped.has(Input.get_joy_guid(d)) or Input.is_joy_known(d):
		return
	var m := "%s,%s," % [Input.get_joy_guid(d), joy_name(d).replace(",", " ")]
	for i in REMAP_BUTTONS.size():
		m += "%s:b%d," % [REMAP_BUTTONS[i], i]
	m += "dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,"
	m += "leftx:a0,lefty:a1,rightx:a2,righty:a3,lefttrigger:a4,righttrigger:a5,"
	Input.add_joy_mapping(m, true)
	_mapped[Input.get_joy_guid(d)] = true


## FUN_004e1590 (`<install>\Joy\*.JOY`): the first file whose first line is part of the device's product
## name sets the default table's buttons: all none, then line k (0-based after the name) = record n − 1 (n
## in 1..117; 0 = no record) on button k.
func _load_joy_map(name: String) -> void:
	var dir := Settings.joy_maps_dir()
	if not DirAccess.dir_exists_absolute(dir):
		return
	var files := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.to_lower().ends_with(".joy"))
	files.sort()
	for f in files:
		var lines := FileAccess.get_file_as_string(dir.path_join(f)).split("\n")
		var want := lines[0].strip_edges() if lines.size() > 0 else ""
		if want == "" or not name.contains(want):
			continue
		if lines[lines.size() - 1].strip_edges() == "":
			lines.remove_at(lines.size() - 1)  # the last line's end, not a line (fgets)
		default_buttons = {}
		for k in range(1, lines.size()):
			var n := lines[k].strip_edges().to_int()  # atoi
			if n > 0 and n < 0x76:
				default_buttons[n - 1] = k - 1
		print("joystick: buttons from %s" % f)
		return
