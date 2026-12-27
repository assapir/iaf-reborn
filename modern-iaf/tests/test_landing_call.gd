# The landing call just after the jet comes into its tower's range, headless: the radio's base is still none (radio.gd
# reads it every 4 s out of range), and the call goes to the tower in range, which answers.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_landing_call.gd --log-file <temp>
extends "res://../modern-iaf/tests/instructor_base.gd"


func run() -> void:
	if sim_mission("f16i_pattern_overhead") < 0:
		print("NEEDS DATA: this test reads the sim's compiled missions (./modern-iaf-setup)")
		return
	var tv: Node = await start_in_air("f16i_pattern_overhead", "Ramon")
	if tv == null:
		return
	var r: Node = tv.radio
	check(r.base_at(r._pos()) >= 0, "a tower in range")
	r.base = -1
	r.state = r.Tower.AIRBORNE
	var n: int = r.said.size()
	tv.addon.pick("landing")
	var said: Array = r.said.slice(n)
	check(said.size() >= 2 and "Ramon tower" in said[0].text, "the call names the tower: %s" % [said[0].text])
	check(
		r.state == r.Tower.CLEARED and said[1].text != "", "the tower answers: %s" % [said.map(func(p): return p.text)]
	)
