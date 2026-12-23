# The F-15I Ra'am's selective jettison and PACS training mode (docs/f15i.md §4.2; jettison.rs) and its HUD control
# panel's keys (§4.1), headless, its Scramble in the air with tanks, pythons on the rails, GBU-31s on the left CFT and
# AIM-120s on the right: CBT JETT programmed on the ARMT format, the knob and its button by their keys, the two combat
# presses, A/A one missile, A/G a wing pylon with its rails, the gear handle's interlock, TRNG releasing nothing; then
# records 268-273, the back-up HUD and its repeater.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_f15i_jettison.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const LOAD := (
	'{"1": {"id": "python-5", "count": 2}, "9": {"id": "python-5", "count": 2}, "2": "tank-610", "8": "tank-610",'
	+ ' "3": "gbu-31v3", "4": "gbu-31v3", "6": "aim-120", "7": "aim-120"}'
)

var tv: Node


## A key with Ctrl + Alt, pressed or let go.
func _key(k: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.ctrl_pressed = true
	e.alt_pressed = true
	e.pressed = down
	tv._unhandled_input(e)


func _tap(k: Key) -> void:
	_key(k)
	_key(k, false)
	await frames(3)


## The left MPD's push button `pb` (the TO's PB, as mfd.gd numbers it).
func _pb(pb: int) -> void:
	var osb := pb if pb >= 6 and pb <= 10 else (pb + 10 if pb <= 5 else (31 - pb if pb <= 15 else 21 - pb))
	tv.cockpit.mfds[0].press(osb)
	await frames(2)


func _counts() -> Array:
	return range(9).map(func(i): return tv.weapons.stores.displayed(i))


func run() -> void:
	await require_data()
	var s := settings()
	s.language = "en"
	s.mpd_frame = true
	s.sim_jet = "f15i"
	var db: String = s.records_db()
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", LOAD)
	var fc := {"flight": 2, "area": "Ramon", "home": "Hatzerim", "seed": 7, "start": "air"}
	var id := sim_mission("hatzerim_free")
	check(load("res://flight/fly.gd").prepare_free(id, fc), "the Ra'am's Scramble")
	s.free_combat = fc
	tv = await start_mission(id)
	s.mission_files_override = []
	IafPilotLog.set_loadout(db, s.pilot(), "f15i", "")
	tv.addon.rules = {}  # unscored
	var w = tv.weapons
	var c = tv.cockpit
	tv.gear_down = false
	tv._command([200, 0, 0])  # the developer's start: the displays powered
	for k in 90:
		if c.up("mfd"):
			break
		await fly(tv, 1.0)
	c.mpd.show(0, "ARMT")
	await frames(5)
	await _jettison(w, c)
	await _training(w, c)
	await _hud_panel(c)
	s.mpd_frame = false
	tv.queue_free()
	await frames(3)


func _jettison(w, c) -> void:
	var start := _counts()
	check(
		start[0] == 2 and start[1] == 1 and start[2] == 1 and start[5] == 1 and start[8] == 2, "the load (%s)" % [start]
	)
	# CBT JETT: program 1 the wings' stores (the tanks), program 2 the left CFT, by the display and the UFC's ENTR.
	await _pb(5)
	for pb in [6, 20, 16, 10]:
		await _pb(pb)
	for pb in [7, 19]:
		await _pb(pb)
	tv._command([250, 10, 0])
	await frames(2)
	var j: Dictionary = c.mpd.jett_state(w.jett_facts())
	check(
		j.page == 1 and j.programs[0] == "CBT 1 L R STORE" and j.programs[1] == "CBT 2 LC STORE",
		"the two programs (%s)" % j.programs
	)
	await _pb(5)  # back to the ARMT format
	# Ctrl + Alt + 7 with the knob OFF does nothing.
	await _tap(KEY_7)
	check(_counts() == start, "the knob OFF: the button has no power")
	await _tap(KEY_5)
	check(c.mpd.jett_position() == 1, "Ctrl + Alt + 5: the knob at COMBAT")
	tv.gear_down = true
	await _tap(KEY_7)
	check(_counts() == start, "the gear handle down: nothing")
	tv.gear_down = false
	var master: bool = w.master_arm
	w.master_arm = false
	await _tap(KEY_7)
	await fly(tv, 0.3)
	var n := _counts()
	check(n[1] == 0 and n[7] == 0 and n[0] == 2 and n[2] == 1, "first press, master arm SAFE: the tanks (%s)" % [n])
	var st: Dictionary = tv.flight.state()
	check(float(st.fuel_lbs) <= float(st.internal_fuel_kg) * 2.2046 + 1.0, "the tanks' fuel gone with them")
	await _tap(KEY_7)
	await fly(tv, 0.3)
	n = _counts()
	check(n[2] == 0 and n[3] == 0 and n[5] == 1, "second press: the left CFT (%s)" % [n])
	w.master_arm = master
	# A/A: the right CFT's front missile alone.
	await _tap(KEY_5)
	await frames(3)
	await _pb(15)
	await _tap(KEY_7)
	await fly(tv, 0.3)
	n = _counts()
	check(n[5] == 0 and n[6] == 1, "A/A: one AIM-120 (%s)" % [n])
	# A/G: the right wing's PYLON takes its rails' missiles.
	await _tap(KEY_5)
	await frames(3)
	await _pb(16)
	await _pb(4)
	await _tap(KEY_7)
	await fly(tv, 0.3)
	n = _counts()
	check(n[8] == 0 and n[0] == 2 and n[6] == 1, "A/G PYLON: the right rails (%s)" % [n])
	await _tap(KEY_6)
	await _tap(KEY_6)
	await _tap(KEY_6)
	check(c.mpd.jett_position() == 0, "Ctrl + Alt + 6: back to OFF")


func _training(w, c) -> void:
	c.mpd.show(0, "ARMT")
	await frames(3)
	await _pb(10)
	check(c.mpd.trng() and c.hud_panel_input().get("trng", false), "TRNG: the PACS training mode, to the HUD")
	w.master_arm = true
	var before := _counts()
	var gun: int = w.stores.displayed(9)
	w.select_aa()
	await frames(3)
	w.fire_selected()
	w.gun_trigger()
	await fly(tv, 0.5)
	w.release_selected()
	check(_counts() == before and w.stores.displayed(9) == gun, "TRNG: nothing leaves the jet")
	c.mpd.show(0, "ARMT")  # A/A was selected: the display back to the ARMT format
	await frames(3)
	await _pb(10)
	check(not c.mpd.trng(), "TRNG off")
	# The same trigger now fires.
	w.gun_trigger()
	await fly(tv, 0.5)
	w.release_selected()
	w.gun_stop()
	check(w.stores.displayed(9) < gun or _counts() != before, "out of TRNG the trigger fires")


func _hud_panel(c) -> void:
	var s := settings()
	await _tap(KEY_J)
	check(c.mpd.hud_ctl().rej, "Ctrl + Alt + J: REJ")
	await _tap(KEY_J)
	var cont: float = c.mpd.hud_ctl().cont
	var brt: float = c.mpd.hud_ctl().brt
	await _tap(KEY_N)
	check(c.mpd.hud_ctl().cont != cont and c.mpd.hud_ctl().brt == brt, "Ctrl + Alt + N: VID CONT alone")
	cont = c.mpd.hud_ctl().cont
	await _tap(KEY_U)
	check(c.mpd.hud_ctl().brt != brt and c.mpd.hud_ctl().cont == cont, "Ctrl + Alt + U: VID BRT alone")
	_key(KEY_0)
	await frames(2)
	check(c.mpd.hud_ctl().test, "Ctrl + Alt + 0 held: the test pattern")
	_key(KEY_0, false)
	await frames(2)
	check(not c.mpd.hud_ctl().test, "let go")
	var day: int = s.hud_brt_switch
	await _tap(KEY_Z)
	check(s.hud_brt_switch != day, "Ctrl + Alt + Z: DAY / AUTO / NIGHT")
	await _tap(KEY_I)
	await frames(3)
	check(int(c.mpd.state(0).master) == 3, "Ctrl + Alt + I: INST (%s)" % c.mpd.state(0).master)
	tv.flight.set_switch("gnd_pwr_cc", 2)
	await fly(tv, 0.3)
	check(c.cc_failed and c.hud_panel_input().get("backup", false), "CC off: the back-up HUD")
	c.mpd.show(0, "HUD")
	c.mfds[0].queue_redraw()
	await frames(2)
	var shown: Dictionary = c.mfds[0].f15.shown.get("hud", {})
	check(shown.get("stby", false), "the HUD repeater reads STBY (%s)" % [shown])
