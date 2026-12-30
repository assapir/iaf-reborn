# Devices plugged in and out during a flight, and a second device (modern-iaf/docs/front-end.md §9.2, the gaps list's
# row 16 of 2026-11-25). The Barak's take-off mission, the jet put in the air, fake devices (Joystick.fake_devices):
# - a stick plugged in mid-flight flies the jet from the next frame, with its device map's buttons (the Hotas X's);
# - roll and pitch movements under 1 % reach the flight model (the 1998 game rounds them: tests/godot/test_joystick.gd),
#   and the autopilot keeps the stick within ±51 % and lets go beyond;
# - rudder pedals as a second device: the rudder role on their axis 3 moves the rudder, the stick's twist does not;
#   the stick's throttle lever still drives the throttle;
# - a button on the pedals bound to the gear lever raises the gear; the stick's button of the same number stays its own;
#   the same on pedals with no SDL mapping (ours: their buttons 12+ off the hat's indices);
# - the pedals pulled out: the rudder centres and its keys work again; the stick pulled out: the stick centres.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_joy_hotplug.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const STICK := "Thrustmaster T.Flight Hotas X"
const PEDALS := "Saitek Pro Flight Rudder Pedals"
const GUN := 64  # the Hotas X map's button 1
const GEAR := 20


func run() -> void:
	await require_data()
	var s := settings()
	var js: Node = root.get_node("Joystick")
	s.devices_path = OS.get_temp_dir().path_join("iaf2026-test-hotplug-%d.json" % OS.get_process_id())
	DirAccess.remove_absolute(s.devices_path)
	js.fake_names = {0: STICK, 1: PEDALS}
	var id := sim_mission("ramat_david_takeoff")
	check(load("res://flight/fly.gd").prepare(id), "the Barak's take-off mission prepared (%d)" % id)
	var tv: Node = await start_mission(id)
	s.mission_files_override = []
	tv.addon.result = {"pass": true}  # unscored: the flight goes on
	var st0: Dictionary = tv.flight.state()
	var g = tv.terrain.height_at(st0.position)
	var pos: Vector3 = st0.position + Vector3(0, 3000.0 + float(g if g != null else 0.0) - st0.position.y, 0)
	tv.rig.position = pos
	tv.flight.start(
		s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, st0.heading), st0.forward * 200.0, airborne_flags()
	)
	tv.gear_down = false
	s.flight_controls = 1
	s.throttle = 1
	s.rudder = 1
	s.stick_response = "linear"
	s.apply_devices()
	await frames(10)
	check(js.device() == -1 and tv.stick == Vector2.ZERO, "no device: the keys fly (%s)" % tv.stick)
	# The stick plugged in mid-flight.
	axis(0, 0.85)
	axis(2, 0.0)
	js.fake_devices = [0]
	await frames(5)
	check(js.device() == 0 and tv.stick.x > 0.7, "a stick plugged in: it rolls the jet at once (%s)" % tv.stick)
	await fine(tv, js)
	var gun: int = tv.keys.find_joystick(0, s.key_bindings)
	check(gun == GUN, "its map's buttons at once: button 1 the gun (record %d)" % gun)
	# Rudder pedals: the rudder on their axis 3, set as the Joystick screen sets it.
	var choice := {"axis": 2, "invert": false, "dead": 0.05, "device": PEDALS, "main": STICK}
	check(IafDevices.set_axis(s.devices_file(), s.devices_map(), "rudder", choice, false), "the rudder on the pedals")
	s.apply_devices()
	check(
		js.role_names[3] == PEDALS and s.joy_axes[3] == 2, "the rudder's device (%s %s)" % [js.role_names, s.joy_axes]
	)
	check(not js.rudder_used(), "the pedals not plugged in yet: the rudder keys work")
	axis(2, 0.9, 1)
	axis(3, -1.0)  # the stick's twist: no role any more
	js.fake_devices = [0, 1]
	await frames(5)
	check(
		js.rudder_used() and tv.rudder > 0.8, "the pedals plugged in: their axis 3 moves the rudder (%.2f)" % tv.rudder
	)
	axis(2, -1.0)  # the stick's lever forward, its own axis 3
	await frames(5)
	check(js.last_throttle == 100, "the stick's throttle lever still drives the throttle (%d)" % js.last_throttle)
	# A pedals' button on the gear lever, as the Joystick screen binds it (slot 1 · 1000 + button 3).
	var v: int = s.button_slot(PEDALS) * 1000 + 2
	tv.keys.set_column(s.key_bindings, GEAR, "button", v)
	check(js.button_of(button(2, 1)) == 1002 and js.button_of(button(2, 0)) == 2, "the pedals' button 3 is 1002")
	tv.gear_down = true
	root.push_input(button(2, 1))
	root.push_input(button(2, 1, false))
	await frames(2)
	check(not tv.gear_down and tv._held_buttons.is_empty(), "the pedals' button 3 raised the gear")
	# The pedals with no SDL mapping, given ours (Joystick._map_unknown, by GUID; a fake device gets it here): their
	# button 12 comes as Godot's MISC1 and is bound as 1011; their D-pad indices are the hat, no button.
	var guid := Input.get_joy_guid(1)
	var had: bool = js._mapped.has(guid)
	js._mapped[guid] = true
	tv.keys.set_column(s.key_bindings, GEAR, "button", s.button_slot(PEDALS) * 1000 + 11)
	check(
		js.button_of(button(JOY_BUTTON_MISC1, 1)) == 1011 and js.button_of(button(JOY_BUTTON_DPAD_UP, 1)) == -1,
		"the unmapped pedals' button 12 is 1011, their hat no button"
	)
	tv.gear_down = true
	root.push_input(button(JOY_BUTTON_MISC1, 1))
	root.push_input(button(JOY_BUTTON_MISC1, 1, false))
	await frames(2)
	check(not tv.gear_down and tv._held_buttons.is_empty(), "the unmapped pedals' button 12 raised the gear")
	js._mapped.erase(guid)  # the same index without our mapping
	check(js.button_of(button(JOY_BUTTON_MISC1, 1)) == 1015, "with an SDL mapping the same index is their button 16")
	if had:
		js._mapped[guid] = true
	tv.keys.set_column(s.key_bindings, GEAR, "button", tv.keys.default_joystick(GEAR))
	# Pulled out again.
	js.fake_devices = [0]
	await frames(5)
	check(not js.rudder_used() and tv.rudder == 0.0, "the pedals pulled out: the rudder centred (%.2f)" % tv.rudder)
	check(not js.drops_key(10), "and its keys work again")
	js.fake_devices = []
	await frames(5)
	check(tv.stick.x == 0.0 and not js.stick_used(), "the stick pulled out: the stick centred (%s)" % tv.stick)
	for a in 4:
		axis(a, 0.0)
		axis(a, 0.0, 1)
	js.fake_names = {}
	DirAccess.remove_absolute(s.devices_path)
	s.devices_path = ""
	s.apply_devices()


## The stick unrounded, read back from the flight model (linear, the 25 % dead zone: 0.4 → 0.2, 0.403 → 0.204).
func fine(tv: Node, js: Node) -> void:
	for a in 2:
		var got := []
		for v in [0.4, 0.403]:
			axis(a, v)
			await frames(3)
			got.append(float(tv.flight.state()["stick_x" if a == 0 else "stick_y"]))
		var ok := absf(got[0] - 0.2) < 1e-4 and absf(got[1] - 0.204) < 1e-4
		check(ok, "axis %d: a movement under 1 %% reaches the flight model %s" % [a, got])
	check(js.poll().is_empty(), "an unchanged stick sends nothing")
	axis(1, 0.0)
	await frames(3)
	check(tv.flight.state().stick_y == 0.0, "inside the dead zone: exactly 0")
	tv.autopilot._engage(1)
	axis(0, 0.632)  # 50.93
	await frames(3)
	check(tv.autopilot.mode == 1, "the stick at 50.9 %: the autopilot keeps it")
	axis(0, 0.634)  # 51.2
	await frames(3)
	check(tv.autopilot.mode == 0 and absf(tv.stick.x - 0.512) < 1e-4, "at 51.2 %%: it lets go (%s)" % tv.stick)
	axis(0, 0.85)
	await frames(3)


func button(b: int, device: int, pressed := true) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = b
	e.pressed = pressed
	return e
