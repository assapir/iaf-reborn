# The drawn aircraft's ramps and part poses in Rust (IafModelPose, iaf-flight model_pose.rs) against the old GDScript
# rules (ai_oracle.gd OldModel, FUN_005a09c0): every type code's branches, every part id, random lever and stick
# sequences with keys given or not, the player's input and an AI jet's (its keys only), the crew's states; the ramps
# and the poses must be equal to the last bit.
extends "res://../tests/godot/base.gd"

const TYPES := [100, 110, 120, 130, 140, 150, 160, 170, 180, 190, 200, 210, 220, -1]
## The part ids: 1..19, the crew, rotors, chute, bay doors, LdgDrUp and one unknown.
const MORE_IDS := [0x14, 0x15, 0x16, 0x17, 0x1d, 0x1e, 0x1f, 0x20, 0x27, 0x90, 0x91, 0x92, 0x93, 0x94, 0x99]
const FRAMES := 300


func run() -> void:
	# (Loaded here, not preloaded: it preloads combat.gd, which needs the autoloads.)
	var oracle: GDScript = load("res://../tests/godot/ai_oracle.gd")
	seed(1998)
	var bad := 0
	var n := 0
	for type in TYPES:
		for on_ground in [false, true]:
			for ai in [false, true]:
				var names := []
				var ids := PackedInt32Array()
				var signs := PackedFloat64Array()
				var shown := PackedInt32Array()
				var rules := {}
				for id in range(1, 20) + MORE_IDS:
					names.append("p%d" % id)
					ids.append(id)
					# A few parts with the descriptor's part_rules.
					var s: float = -1.0 if id % 7 == 0 else 1.0
					var v: int = (id % 11) % 3 - 1 if id % 5 == 0 else -1
					signs.append(s)
					shown.append(v)
					if s != 1.0 or v >= 0:
						rules[names[-1]] = {"sign": s}
						if v >= 0:
							rules[names[-1]].visible = v == 1
				var pose = ClassDB.instantiate("IafModelPose")
				pose.setup(type, on_ground, ids, signs, shown)
				var old = oracle.OldModel.new(type, on_ground)
				for f in FRAMES:
					var input := _input()
					var delta := randf_range(0.0, 0.1) if f % 50 else 0.0
					pose.update(input, delta, ai)
					var inp := input
					if ai:
						inp = {}
						for k in oracle.OldModel.AI_KEYS:
							if input.has(k):
								inp[k] = input[k]
					old.update(inp, delta)
					if f == FRAMES / 2:
						pose.settle()
						old.settle()
					old.crew_visible = randf() < 0.8
					old.ejected = randf() < 0.2
					old.canopy_gone = randf() < 0.5
					old.canopy_angle = randf()
					old.chute_angle = randf_range(-0.1, 0.1)
					old.chute_state = randi_range(0, 3)
					pose.set_crew(
						old.crew_visible,
						old.ejected,
						old.canopy_gone,
						old.canopy_angle,
						old.chute_angle,
						old.chute_state
					)
					var got: PackedFloat64Array = pose.poses()
					var want: PackedFloat64Array = old.poses(names, Array(ids), rules)
					n += 1
					if pose.ramps() != old.ramps or got != want:
						bad += 1
						if bad <= 5:
							print("type %d ground %s ai %s frame %d: %s / %s" % [type, on_ground, ai, f, got, want])
	check(n == TYPES.size() * 4 * FRAMES and bad == 0, "ramps and poses equal (%d frames, %d differ)" % [n, bad])
	_sounds(oracle)


## The flight sounds' rules (IafFlightSounds) against the old GDScript (oracle_sound.gd) over random frames: engine
## stages and RPM with both Extras switches, the players' states, the levers, the Betty timers, the fuel, the JFS.
func _sounds(oracle: GDScript) -> void:
	var old_of: GDScript = load("res://../tests/godot/oracle_sound.gd")
	oracle.OldModel.counts.erase("sound")
	for run in 40:
		var rs = ClassDB.instantiate("IafFlightSounds")
		var old = old_of.new()
		var betty := run % 3 != 0
		rs.set_betty(betty)
		old.betty = betty
		var core := run % 2 == 0
		var real := run % 4 < 2
		var now := 0.0
		var rpm := 0.0
		var fuel := 1500.0
		for f in 400:
			var dt := randf_range(0.0, 0.1)
			now += dt
			rpm = clampf(rpm + randf_range(-0.05, 0.08), 0.0, 1.0) if randf() < 0.9 else rpm
			var stage := randi_range(0, 2) if randf() < 0.1 else (0 if rpm < 0.9 else 1)
			var playing := randi_range(0, 3)
			old_of.same(
				"engine",
				rs.engine(stage, rpm, core, real, playing, dt),
				old.engine(stage, rpm, core, real, playing, dt)
			)
			old_of.same("code", rs.code(), old.engine_code)
			old_of.same("pitch", rs.pitch(), old.engine_pitch)
			old_of.same("gain", rs.gain(), old._gain)
			old_of.same("tail_level", rs.tail_level(), old._tail_level())
			if randf() < 0.5:
				old_of.same("tail", rs.tail(dt), old.tail(dt))
			var phase: String = ["", "starter", "crank", "light-off", "accel", "done"][randi() % 6]
			old_of.same("jfs_light", rs.jfs_light(phase), old.jfs_light(phase))
			old_of.same("jfs", rs.jfs(phase, rpm, dt), old.jfs(phase, rpm, dt))
			var kcas := randf_range(0.0, 700.0)
			old_of.same("wind", IafFlightSounds.wind(kcas), old_of.wind(kcas))
			var gear_down := randf() < 0.5
			var flaps: float = [0.0, 0.5, 1.0][randi() % 3]
			var fs := randi_range(0, 2)
			var brakes := randf() < 0.5
			var air := randf() < 0.7
			old_of.same(
				"levers", rs.levers(gear_down, flaps, fs, brakes, air), old.levers(gear_down, flaps, fs, brakes, air)
			)
			var dx := randf_range(0.0, 1.0)
			old_of.same("aoa", IafFlightSounds.aoa(dx, air), old_of.aoa(dx, air))
			var g := randf_range(0.0, 2e-5) if randf() < 0.5 else 1.0
			old_of.same("touchdown", IafFlightSounds.touchdown(g, brakes), old_of.touchdown(g, brakes))
			var h := randf_range(0.0, 3000.0)
			var pitch := randf_range(-60.0, 20.0)
			var mode := randi_range(0, 7)
			old_of.same(
				"pull_up", IafFlightSounds.pull_up(h, gear_down, pitch, mode), old_of.pull_up(h, gear_down, pitch, mode)
			)
			if run % 2 == 0:
				var low := randf() < 0.3
				old_of.same(
					"altitude",
					rs.altitude(low, h, gear_down, now, pitch, mode),
					old.altitude(low, h, gear_down, now, pitch, mode)
				)
			else:
				var alow := randf() < 0.4
				var gaaf := randf() < 0.3
				old_of.same("real_warning", rs.real_warning(alow, gaaf, now), old.real_warning(alow, gaaf, now))
			if randf() < 0.02:
				rs.warn_reset()
				old.warn_reset()
			fuel -= randf_range(0.0, 5.0)
			old_of.same("fuel", rs.fuel(fuel), old.fuel(fuel))
			if randf() < 0.005:
				rs.crash()
				old.crash()
	var c: Array = oracle.OldModel.counts.get("sound", [0, 0])
	check(c[0] > 100000 and c[1] == 0, "flight sounds' rules equal (%d compared, %d differ)" % [c[0], c[1]])


## A frame's input: each key given or not, levers moved now and then.
func _input() -> Dictionary:
	var i := {}
	var put := func(k: String, v):
		if randf() < 0.7:
			i[k] = v
	put.call("stick_x", randf_range(-1.0, 1.0))
	put.call("stick_y", randf_range(-1.0, 1.0))
	put.call("rudder", randf_range(-1.0, 1.0))
	put.call("flaps", [0.0, 0.5, 1.0][randi() % 3])
	put.call("gear_down", randf() < 0.5)
	put.call("brakes", randf() < 0.5)
	put.call("on_ground", randf() < 0.3)
	put.call("hook", randf() < 0.3)
	put.call("bay_open", randf() < 0.5)
	if randf() < 0.2:
		i["gear"] = randf_range(0.0, 1.569)
	if randf() < 0.2:
		i["tef"] = randf_range(0.0, 20.0)
	if randf() < 0.2:
		i["speed_brake_open"] = randf_range(-0.5, 1.5)
	return i
