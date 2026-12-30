# The sim's gun (modern-iaf/docs/weapons.md): the Sufa's take-off mission headless, the burst fired 3,000 m up.
# - The rounds are the unit record's 511 (the bdb's count, no per-type table) and run out: the gun stops at 0.
# - The flight starts with the master arm safe: the trigger fires nothing (even with the gear-down safety off) until
#   the Master arm key (Shift+A, command 202) arms it.
# - The own art: the muzzle flash (with Detailed effects off its gunfire.tga, converted/own), a tracer per round slot.
# - The F-35I's own gun: its 25 MM record, 180 rounds at the GAU-22/A's rate and speed;
#   the bomb fixes and the wind on falling stores on.
# - The decoys: a flare sinks away beside the jet and burns 4 s; chaff stops in the air behind it.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_gun.gd --log-file <temp>
extends "res://../tests/godot/base.gd"


## The sim's own data (./modern-iaf-setup), not the original's install.
func _press(tv: Node, k: Key, down := true, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.shift_pressed = shift
	e.pressed = down
	tv._unhandled_input(e)


func run() -> void:
	await require_data()
	var s := settings()
	var m: Dictionary = s.load_json(s.assets_dir().path_join("converted/modern-iaf/missions/ramon_takeoff.json"))
	load("res://flight/fly.gd").set_jet(m)
	s.mission_files_override = [{"name": "ramon_takeoff", "data": m}]
	var tv: Node = await start_mission(int(m.sim.menu_id))
	s.mission_files_override = []
	var w = tv.weapons
	var gun: Dictionary = w.stores.station(9)
	check(float(gun.get("initial", 0)) == 511.0, "Sufa gun: %s rounds (the unit record's)" % gun.get("initial"))
	check(not w.master_arm, "the flight starts with the master arm safe")
	# The F-35I (type 1000) fires its own record, the GAU-22/A's.
	var pobj: Dictionary = load("res://shared/aircraft/player_aircraft.gd").object_for(
		1000, s.load_json(s.converted("missions/sim.bdb.json"))
	)
	var hard: Array = pobj.armament.hardpoints
	var adir: Dictionary = load("res://shared/weapons/real_weapons.gd").jet_gun(w.db.by_id(int(hard[18])), 1000)
	check(adir.name == "25 MM" and int(hard[19]) == 180, "F-35I gun: %s, %d rounds" % [adir.name, int(hard[19])])
	check(
		is_equal_approx(float(adir.rounds_per_tick), 11.0) and float(adir.motion._velocityJump) == 908.0,
		"F-35I gun: %s rounds a tick (3,300 rpm: 180 rounds in 3.3 s)" % adir.rounds_per_tick
	)
	# Real behaviour on (sim_settings.gd): the bomb fixes, and the mission's wind on the falling stores.
	check(w.bomb_burst_fix and w.lock_threat_fix, "the sim fixes the bomb burst and the lock threat")
	tv.radio.wind = 20
	tv.apply_wind()
	var bw: float = tv.Bombs.wind.length() * 3600.0 / 1852.0
	check(is_equal_approx(bw, 0.0 if s.no_wind else 20.0), "a 20 kt wind drifts the bombs (%.1f kt)" % bw)
	w.safety_off = true  # past the gear-down rule: only the master arm holds the gun
	_press(tv, KEY_TAB)
	await frames(10)
	_press(tv, KEY_TAB, false)
	check(w.stores.displayed(9) == 511 and not w.firing, "safe: the trigger fires nothing (%d)" % w.stores.displayed(9))
	_press(tv, KEY_A, true, true)
	check(w.master_arm, "Shift+A arms the master arm")
	check(w._round_nodes.size() > 0 and w._round_nodes[0].has_meta("tracer"), "a tracer per round slot")
	var flash: Material = w._flash.get_child(0).material_override if w._flash != null else null
	check(flash is ShaderMaterial, "the muzzle flash is Detailed effects' flame")
	s.particle_effects = false
	flash = w.muzzle_flash().get_child(0).material_override
	check(flash.albedo_texture is ImageTexture, "without them it draws the own gunfire.tga")
	s.particle_effects = true
	# The burst 3,000 m up at 230 m/s (test_gun_aim.gd's start): the rounds leave along the gun cross, under the nose
	# (modern-iaf/docs/weapons.md), so from the runway they meet the ground in about 0.3 s, before the glow ends.
	tv.addon.rules = {}  # the take-off mission's grading off: a jet put in the air would end it
	var st0: Dictionary = tv.flight.state()
	var pos: Vector3 = st0.position
	pos.y = 3000.0
	tv.rig.position = pos
	var hdg := float(st0.heading)
	var v: Vector3 = w.Terrain.dir_to_scene(Vector3(sin(deg_to_rad(hdg)), cos(deg_to_rad(hdg)), 0)) * 230.0
	tv.flight.start(s.own_dir(), tv.player.fm_section, pos, Vector3(0, 0, hdg), v, airborne_flags())
	tv.forget_flight_state()
	tv.gear_down = false
	tv.throttle = 0.9
	_press(tv, KEY_TAB)
	var t0: float = tv._sim_time
	var shown := false
	while w.firing and tv._sim_time - t0 < 15.0:
		shown = shown or w._round_nodes.any(func(n): return n.visible)
		await process_frame
	_press(tv, KEY_TAB, false)
	var took: float = tv._sim_time - t0
	check(shown, "the tracers fly")
	check(
		w.stores.displayed(9) == 0 and not w.firing and took > 4.5 and took < 6.0,
		"511 rounds empty the gun in %.1f s (6000 rpm: 5.1 s)" % took
	)
	# The glow ends TRACER_S after the muzzle while the round flies on (the user, 15 Nov: "flare of bullets stay for
	# too long and are too big").
	await fly(tv, w.TRACER_S + 0.2)
	var lit: int = range(w._round_nodes.size()).filter(func(k): return w._round_nodes[k].visible).size()
	var flying: int = w.gun.pool.filter(func(r): return r.flying).size()
	check(
		flying > 0 and lit == 0,
		"the tracers out %.1f s after the muzzle (%d flying, %d lit)" % [w.TRACER_S, flying, lit]
	)
	_press(tv, KEY_TAB)
	await frames(5)
	check(not w.firing and w.stores.displayed(9) == 0, "empty: the trigger fires nothing")
	# The decoys' flight (data/db/weapons flare.json / chaff.json motion): released at 250 m/s 3 km up, a flare sinks
	# away from the jet (about 20 m off after 1 s) and burns to the 4 s cap, so a chase view behind the jet sees it;
	# chaff stops in the air (about 75 m behind after 1 s). Until 2026-11-16 both flew 200 m aft and ended in 0.85 s.
	# The jet's own pose in the weapons' world frame (east, north, up), lifted 3 km and flying 250 m/s along its nose.
	var pose: Dictionary = w.own()
	var p0: Vector3 = pose.pos + pose.up * 3000.0
	pose.pos = p0
	pose.vel = pose.fwd * 250.0
	for d in [[550, "flare", 10.0, 40.0, 3.5], [540, "chaff", 40.0, 120.0, 3.5]]:
		check(w.release_decoy(d[0], p0, pose, "decoy-test", false, 1.0), "%s released" % d[1])
		var dc: Dictionary = w.decoys.back()
		var off: float = (w._decoy_motion[d[0]].position(dc.r, w.now + 1.0) - (p0 + pose.vel)).length()
		var life: float = dc.end - w.now
		check(
			off > d[2] and off < d[3] and life >= d[4],
			"%s: %.0f m from the jet after 1 s, burns %.1f s" % [d[1], off, life]
		)
	# The flare's own flight (player_weapons.gd decoy_at, what it is drawn at and what a decoyed missile chases): from
	# the jet's speed along its motion's line it slows as e^(-1.2 t) and falls toward 35 m/s: after 1 s about 134 m
	# along (at 250 m/s + the motion's jump) and about 4.5 m below the line.
	var fl: Dictionary = w.decoys.filter(func(x): return x.type == 550).back()
	var at: Vector3 = w.decoy_at(fl, float(fl.r.t0) + 1.0)
	var rel: Vector3 = at - fl.r.p0
	var along: float = rel.dot(fl.r.u)
	var want: float = float(fl.r.s) * (1.0 - exp(-1.2)) / 1.2
	var below: float = (fl.r.p0 + fl.r.u * along).z - at.z
	check(
		absf(along - want) < 2.0 and below > 3.5 and below < 5.5,
		"flare: %.0f m along its line after 1 s (%.0f expected), %.1f m below it" % [along, want, below]
	)
