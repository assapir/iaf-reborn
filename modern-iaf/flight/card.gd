# The jet's checklist card (modern-iaf/docs/training.md §12): one real checklist per jet, the same card in every
# mission, read from data/checklists/<file>.json (the file whose "jets" holds the flight's jet). A child of
# sim_flight.gd; the notebook's CHECKLIST page (kneeboard.gd) shows it.
# - A card file's "refuel" sections are the air refuelling checklist (training.md §11): a second card of the same
#   file (`key` "refuel"), run the same way, shown on the notebook's AIR REFUEL tab only with a tanker on the flight.
# - Each item with a "check" is ticked from the cockpit's state every frame; an item without one (its system is not
#   modelled) is ticked as its section opens (and in its phase): shown, never the current item.
# - The sections run in order. The first with an item still open is the current section; the sections before it stay
#   done. A section with "when" waits for its phase ("air": airborne; "approach": below 3,000 ft above the ground,
#   descending, 200 ft under the flight's highest point, until the jet lands or climbs above 3,000 ft; "landed": on the
#   ground after flying). Once airborne (or landed)
#   the card goes on at that phase's first section even with an earlier item left open. In a lesson on the ground the
#   last section opens again when one of its items is undone.
# - A hot start (the engine running on the ground) begins at the first section with "starts": "hot", an airborne start
#   at the first with "starts": "air".
# - Each item ticked, or unticked by a switch put back, is a `checklist` event in the recording ({"item": <its id>},
#   "on": false when unticked), which the start-up lesson's scorer reads (IafTraining).
extends Node

const DIR := "res://data/checklists"

var flight: Node  # sim_flight.gd
## The sections the card runs (IafCard.open): [{id, en, he, when?, starts?, items: [{id, en, he, where?, how?, check?,
## control?, section: its index}]}].
var sections: Array = []
## Every item in card order, each with its section's index ("section").
var flat: Array = []
## The items ticked (id -> true) and the current section's index (sections.size() when all are done).
var done := {}
var section := -1
var _seen := {}  # "prop=value": a position a control was put to (a test switch's moment)
var _nodes := {}  # a control's node name -> its record (cockpit3d_controls.gd), once the 3D cockpit is up
var _c3d: Node
## The card's rules (iaf_tools::card): the sections kept, the current section, the phases, the items ticked.
var _card: RefCounted = ClassDB.instantiate("IafCard")
## IAF_AI_CHECK=1 (tests): the old GDScript card (tests/godot/oracle_b.gd) run beside it.
var _oracle = null


## `key`: the file's list of sections this card runs ("sections", or "refuel": the air refuelling checklist).
func _init(f: Node, plane: String, key := "sections") -> void:
	flight = f
	name = "Card" if key == "sections" else "RefuelCard"
	# A course lesson's card holds the items its mission asks for (training.checklist) and its sections' read-only
	# items; a lesson that asks for no item of an airborne section is flown on the ground, and its "landed" sections
	# (the shutdown) open on the ground, stopped on the spot it started from; in a lesson with a runway (a taxi to
	# it) once the jet has left the spot and come back (modern-iaf/docs/training.md §16.2). Outside a lesson the card
	# leaves out its lesson-only items (a night lesson's lighting, "lesson": true).
	var asked: Array = f.rules.get("checklist", []) if String(f.rules.get("kind", "")) == "lesson" else []
	var taxis: bool = f.host.radio != null and String(f.host.radio.runway) != ""
	var secs = JSON.parse_string(_card.open(Settings.disk_path(DIR), plane, key, PackedStringArray(asked), taxis))
	sections = secs if secs is Array else []
	for sec: Dictionary in sections:
		for it: Dictionary in sec.items:
			it["section"] = int(it.section)
			flat.append(it)
	if OS.get_environment("IAF_AI_CHECK") == "1":
		_oracle = load("res://../tests/godot/oracle_b.gd").OldCard.new(f, plane, key)


## The item to do now: the current section's first open item with a check; {} when none.
func current() -> Dictionary:
	var at: PackedInt64Array = _card.current()
	return sections[at[0]].items[at[1]] if at.size() == 2 else {}


## This frame's facts for the card's rules (IafCard): the flight's state, the start-up steps done, the throttle, the
## speed brakes, the rig's place and the ground under it, the start.
func _facts() -> Dictionary:
	var h: Node = flight.host
	var at_y: Vector3 = h.rig.position
	return {
		"state": h.flight_state(),
		"steps": flight.done,
		"throttle": float(h.throttle),
		"throttle_off": flight.THROTTLE_OFF,
		"speed_brake_deg": _speed_brake_deg(),
		"pos": at_y,
		"y": at_y.y,
		"ground": h.terrain.height_at(at_y),
		"start": "air" if h.start_airborne else ("hot" if h.start_engine_on else ""),
	}


## The card from the flight's state; true when an item or the section changed. Each item ticked, or unticked, is a
## `checklist` event in the recording.
func update() -> bool:
	if flight.host.flight == null or sections.is_empty():
		return false
	record("")  # the 3D cockpit's controls known and their moves heard (a test switch's moment)
	var facts := _facts()
	var changed: bool = _card.update(facts, _cockpit)
	if changed:
		done.clear()
		for id in _card.done():
			done[id] = true
		section = _card.section()
		for t in _card.ticks():
			_log(String(t[0]), bool(t[1]))
	if _oracle != null:
		_oracle.check(self, changed)
	return changed


## The current section's phase is on ("when": airborne, landed): its controls are rung only then. True when every
## section is done.
func phase_ok() -> bool:
	if flight.host.flight == null:
		return true
	return _card.phase_ok(_facts())


func _log(id: String, on: bool) -> void:
	var e := {"event": "checklist", "item": id}
	if not on:
		e["on"] = false
	if flight.host.get("_log") != null:
		flight.host._log_event(flight.host._log_st, e)


## Check `c` holds: every key of it ("step": the flight model's start-up step done (sim_flight.gd done); "set": each
## control node at its value, or within [lo, hi]; "test": each control seen at its value since the flight began (a
## test switch's moment); "lamp_off": that cockpit lamp dark; "switch": the flight model's
## switch at its value (IafFlight.switch: one with no control in the cockpit model); "state": the flight state's
## values; "gear": the gear handle "up" or "down"; "throttle_off": the throttle at OFF;
## "lights_master": the F-35I's Lights Master "on" or "off" (a key: the cockpit model has no control for it);
## "speedbrake": the speed brakes "closed", or "cycled": seen open since the flight began and closed now; "ar": the air
## refuelling door "open" or "closed", or the boom latched, "contact"; terrain_view.gd refuel_door, tanker); "state"
## reads `st`.
func holds(c: Dictionary, st: Dictionary) -> bool:
	var facts := _facts()
	facts.state = st
	return _card.holds(c, facts, _cockpit)


## The cockpit's part of a check (IafCard's callback): key `k` of a check at value `v`.
func _cockpit(k: String, v: Variant) -> bool:
	var h: Node = flight.host
	match k:
		"set":
			return v.keys().all(func(n): return at(n, v[n]))
		"test":
			return v.keys().all(func(n): return seen(n, float(v[n])))
		"lamp_off":
			var c3d = h.get("cockpit_3d")
			return is_instance_valid(c3d) and not bool(c3d.lamps_lit.get(String(v), false))
		"switch":
			return h.flight != null and v.keys().all(func(n): return h.flight.switch(n) == int(v[n]))
		"gear":
			return h.cockpit != null and h.cockpit.gear_handle_down == (String(v) == "down")
		"lights_master":
			var c3d = h.get("cockpit_3d")
			return is_instance_valid(c3d) and (c3d._knob(c3d.LIGHTS_MASTER) > 0.5) == (String(v) == "on")
		"ar":
			match String(v):
				"open":
					return h.refuel_door
				"closed":
					return not h.refuel_door
				_:
					return h.tanker != null and h.tanker.in_contact()
	return true


## The speed brakes' opening, deg (terrain_view.gd's, the SPD BRK switch's).
func _speed_brake_deg() -> float:
	return float(flight.host.get("_speed_brake_deg"))


## Control `node`'s record (cockpit3d_controls.gd), {} without the 3D cockpit or that control.
func record(node: String) -> Dictionary:
	var c3d = flight.host.get("cockpit_3d")
	if not is_instance_valid(c3d) or c3d.clickable == null:
		return {}
	if c3d != _c3d:
		_c3d = c3d
		_nodes.clear()
		for e in c3d.clickable._controls:
			_nodes[String(e[0].name)] = e[1]
		c3d.clickable.moved.connect(_moved)
	return _nodes.get(node, {})


## Control `node` at `want` (a value, or [lo, hi]).
func at(node: String, want: Variant) -> bool:
	var r := record(node)
	if r.is_empty() or not r.has("prop"):
		return false
	var v: float = flight.host.cockpit_3d.clickable.value(r)
	if want is Array:
		return v >= float(want[0]) - 1e-3 and v <= float(want[1]) + 1e-3
	return is_equal_approx(v, float(want))


## Control `node` seen at `v` since the flight began.
func seen(node: String, v: float) -> bool:
	var r := record(node)
	return not r.is_empty() and _seen.has("%s=%s" % [r.get("prop", ""), v])


func _moved(prop: String, v: float) -> void:
	_seen["%s=%s" % [prop, v]] = true
