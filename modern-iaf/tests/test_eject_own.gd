# Modern IAF's ejection (docs/f15i.md §4.7, docs/ai.md §30): the first seat leaves its seat's published time after the
# pull, a two-seat jet's front seat 0.4 s after the rear (its definition's front_seat_delay); each is the jet's own crew
# figure, and the parachuter it becomes hangs under the canopy of its seat, the survival kit on its line. The F-35I's
# canopy stays, its glass broken; the others' is thrown off.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --fixed-fps 60 --path modern-iaf \
#     -s ../modern-iaf/tests/test_eject_own.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

## When the parachutes are checked (s after the pull): the kits are down.
const CHECK_AT := 6.5
## Each jet's Scramble mission and its base.
const SCRAMBLE := {
	"f15i": ["hatzerim_free", "Hatzerim"],
	"f16i": ["ramon_free", "Ramon"],
	"f16d": ["ramat_david_free", "David"],
	"f35i": ["nevatim_free", "Nevatim"],
}
## Each jet's crew parts in the order they leave, with their times after the pull (s; the Vipers' first by speed).
const ORDER := {
	"f15i": {"pilotB": [0.25, 0.3], "pilot": [0.65, 0.7]},
	"f16i": {"pilotB": [0.46, 0.9], "pilot": [0.86, 1.3]},
	"f16d": {"pilotB": [0.46, 0.9], "pilot": [0.86, 1.3]},
	"f35i": {"pilot": [0.1, 0.1]},
}


func run() -> void:
	await require_data()
	for jet: String in ORDER:
		var tv: Node = await air_start(self, jet)
		tv._eject()
		var t0: float = tv._sim_time
		var left := {}
		while tv._sim_time - t0 < CHECK_AT:
			await process_frame
			for part: String in tv._seats_thrown:
				if not left.has(part) and tv.aircraft.part_node(part) != null:
					left[part] = tv._sim_time - t0
		var want: Dictionary = ORDER[jet]
		check(left.keys() == want.keys(), "%s: the crew leaves in order %s" % [jet, left.keys()])
		for part: String in want:
			var at: float = left.get(part, -1.0)
			check(at >= want[part][0] - 0.001 and at < want[part][1] + 0.05, "%s: %s left at %.2f s" % [jet, part, at])
		check(tv._parachuters.size() == want.size(), "%s: %d parachutes" % [jet, tv._parachuters.size()])
		check(tv.aircraft.canopy_gone == (jet != "f35i"), "%s: its canopy" % jet)
		check(tv._chute != null, "%s: the view has the player's parachute" % jet)
		for pc: Dictionary in tv._parachuters:
			var canopy := "igq6000" if jet == "f35i" else "c9"
			var seen: Array = pc.node.find_children("*", "MeshInstance3D", true, false).filter(
				func(m): return m.is_visible_in_tree()
			)
			var names := seen.map(func(m): return String(m.name))
			names.sort()
			var want_seen := [canopy, canopy + "_lines", "kit_line", "pilot", "pilot_head", "survival_kit"]
			want_seen.sort()
			check(names == want_seen, "%s: the pilot under the seat's own canopy %s" % [jet, names])
			var kit: Node3D = pc.node.find_child("survival_kit", true, false)
			check(kit != null and kit.position.y < -1.0, "%s: the survival kit on its line" % jet)


## `jet` in the air over the Negev (`test`: the running test); `hold`: its flight held open after an ejection.
static func air_start(test: SceneTree, jet: String, hold := true) -> Node:
	var s: Node = test.settings()
	s.invulnerable = true
	var id: int = test.sim_mission(SCRAMBLE[jet][0])
	var fc := {
		"flight": 1,
		"area": "desert",
		"home": SCRAMBLE[jet][1],
		"seed": 7,
		"start_min": 600,
		"year": 2026,
		"start_day": 300,
		"start": "air"
	}
	test.check(load("res://flight/fly.gd").prepare_free(id, fc), "%s: the Scramble air start" % jet)
	s.free_combat = fc
	var tv: Node = await test.start_mission(id)
	s.mission_files_override = []
	tv.addon.rules = {}
	tv.addon.result = {"pass": true}
	tv.runtime._all_dead = hold  # rule 1 counts as run: it would end the flight once the parachute was seen
	await test.frames(60)
	test.check(s.airframe_id(tv.player.type) == ("f16" if jet == "f16d" else jet), "%s: the jet flown" % jet)
	test.check(not tv.flight.state().on_ground, "%s: in the air" % jet)
	return tv
