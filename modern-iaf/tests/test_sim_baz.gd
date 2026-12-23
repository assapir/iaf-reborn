# Modern IAF's F-15C Baz (modern-iaf/docs/flight-model.md §9.27, research/f15baz.md), headless: with the player's jet
# set to f15c, type 110 flies the definition f15c and its own 6-DoF entry, without the conformal tanks and with them
# (the start flag "cft"); with any other jet it flies the Ra'am, as every AI-flown Baz does. The Jet list does not
# offer it.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_sim_baz.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const LB := 0.45359237


func run() -> void:
	var s := settings()
	s.set_jet("f15i")
	check(s.airframe_id(110) == "f15i", "beside another jet, type 110 is the Ra'am (%s)" % s.airframe_id(110))
	s.set_jet("f15c")
	check(s.airframe_id(110) == "f15c", "the player's Baz is the definition f15c (%s)" % s.airframe_id(110))
	var d: Dictionary = s.airframe(110)
	check(d.get("plane", "") == "f15c" and d.has("exterior_lights"), "its own plane folder and exterior lights")
	check(not s._planes().has("f15c"), "no jet to pick yet: it has no cockpit (%s)" % [s._planes().keys()])
	if not FileAccess.file_exists(s.own_dir().path_join("resource/md/bd.ibx")):
		print("NEEDS DATA: the own flight data is made by setup (iaf-sim own)")
		return
	var clean := _state(false)
	var tanks := _state(true)
	if clean.is_empty() or tanks.is_empty():
		return
	check(absf(clean.mass_kg / LB - 42000.0) < 20.0, "clean: %.0f lb (TO 42,000)" % (clean.mass_kg / LB))
	check(
		absf(clean.internal_fuel_kg / LB - 13450.0) < 20.0, "fuel: %.0f lb (TO 13,450)" % (clean.internal_fuel_kg / LB)
	)
	var more: float = (tanks.mass_kg - clean.mass_kg) / LB
	check(absf(more - 11980.0) < 20.0, "the conformal tanks add %.0f lb (TO 11,980)" % more)


## The Baz just after its start on the ground, engines off, `cft` its conformal tanks.
func _state(cft: bool) -> Dictionary:
	var s := settings()
	var flight: RefCounted = ClassDB.instantiate("IafFlight")
	var flags := {"f15_variant": s.f15_variant, "sixdof_data": s.sixdof_data(), "real_data": s.real_data(), "cft": cft}
	var err: String = flight.start(s.own_dir(), s.fm_section(110), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, flags)
	check(err == "", "the F-15C starts, conformal tanks %s %s" % [cft, err])
	if err != "":
		return {}
	flight.set_ground_height(0.0)
	flight.step(1.0 / 60.0)
	return flight.state()
