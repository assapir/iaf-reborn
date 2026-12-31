# The B key on the ground (the user, 2026-12-31: "breaking with B doesn't stop the plane? while taxing"; the rule is
# iaf-flight's SixDof::set_speed_brake_key), in the take-off missions of the Barak and the Ra'am:
# - the engines started, rolling at idle, B held stops the jet and leaves the speed brakes closed, held and let go;
# - standing, a short press opens them, B held leaves them open, a short press closes them.
# In the air: test_switch_keys.gd.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_b_key.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const ROLL_KT := 12.0


func _hold_b(tv: Node, s: float) -> void:
	set_key(KEY_B, true)
	await fly(tv, s)
	set_key(KEY_B, false)
	await frames(2)


func _kt(tv: Node) -> float:
	return float(tv.flight.state().speed_kt)


func run() -> void:
	await require_data()
	for mission: String in ["ramat_david_takeoff", "hatzerim_takeoff"]:
		await _jet(mission)


func _jet(mission: String) -> void:
	var id := sim_mission(mission)
	check(load("res://flight/fly.gd").prepare(id), "%s prepared (%d)" % [mission, id])
	var tv: Node = await start_mission(id)
	settings().mission_files_override = []
	tv.addon.result = {"pass": true}  # unscored: the flight goes on
	tv.addon.rules = {}
	await fly(tv, 1.0)
	tv._command([200, 0, 0])  # Start engine: the missions start cold
	for i in 120:
		await fly(tv, 1.0)
		if tv.flight.state().engine_on:
			break
	check(tv.flight.state().engine_on, "%s: the engine runs" % mission)
	await fly(tv, 60.0)  # the Ra'am's other engine and its generators
	tv.flight.set_switch("parking_brake", 0)
	tv.throttle = 0.5
	for i in 40:
		await fly(tv, 0.5)
		if _kt(tv) > ROLL_KT:
			break
	tv.throttle = 0.0
	var from := _kt(tv)
	check(from > ROLL_KT, "%s: rolling (%.1f kt)" % [mission, from])
	await _hold_b(tv, 5.0)
	check(_kt(tv) < 1.0, "%s: B held stops the jet (%.1f kt)" % [mission, _kt(tv)])
	check(not tv.brakes, "%s: W's own brakes untouched" % mission)
	await fly(tv, 0.5)
	check(tv._speed_brake_deg < 0.1, "%s: the speed brakes stay closed (%.1f)" % [mission, tv._speed_brake_deg])
	tv.flight.set_switch("parking_brake", 1)
	await _hold_b(tv, 0.1)
	await fly(tv, 3.0)
	check(tv._speed_brake_deg > 40.0, "%s: a short press opens them (%.1f)" % [mission, tv._speed_brake_deg])
	await _hold_b(tv, 1.0)
	await fly(tv, 1.0)
	check(tv._speed_brake_deg > 40.0, "%s: B held leaves them open (%.1f)" % [mission, tv._speed_brake_deg])
	await _hold_b(tv, 0.1)
	await fly(tv, 3.0)
	check(tv._speed_brake_deg < 0.1, "%s: a short press closes them (%.1f)" % [mission, tv._speed_brake_deg])
