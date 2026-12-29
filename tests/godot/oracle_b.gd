# IAF_AI_CHECK=1: the rules of row 14 (the cold rules, docs/ai.md §27.5) as they were in GDScript before their move to
# Rust, run beside the Rust ones on the same inputs; counted through ai_oracle.gd's OldModel.count
# ("AICHECK MISMATCH <rule>: …"; "AICHECK <rule> <n> compared, <m> mismatches" at the AI's end, or the sweep's).
#   - card: modern-iaf/flight/card.gd's card (the sections, the update, the phases, holds) against IafCard;
#   - phrase: radio.gd's phrase tables and expand / joined_wavs against IafPhrases;
#   - tower: radio.gd's base, zone, hangar and message rules against IafPhrases' tower functions;
#   - notebook: notebook.gd's page cutting and kneeboard.gd's blocks against IafNotebook.
extends RefCounted

const AiOracle := preload("ai_oracle.gd")

const NB_HEADING := "[font_size=16]"


static func count(rule: String, ok: bool, what := "") -> void:
	AiOracle.OldModel.count(rule, ok, what)


## The old notebook.gd `_paginate` on notebook `nb`.
static func old_paginate(nb, s: Dictionary) -> Array:
	var pages := []
	var first := 0
	var y := 0.0
	var blocks: Array = s.blocks
	var sep := float(nb._body.get_theme_constant("paragraph_separation"))
	for i in blocks.size():
		var h: float = nb._height(blocks[i]) + sep
		# A page of headings alone keeps the block they head, cut off at the page's foot if it is taller.
		var only_heads := range(first, i).all(func(k): return str(blocks[k]).begins_with(NB_HEADING))
		if i > first and y + h > nb.body_height() and not only_heads:
			# A heading at the page's foot moves to the next page with its first block.
			var cut := i
			while cut - 1 > first and str(blocks[cut - 1]).begins_with(NB_HEADING):
				cut -= 1  # headings in a row move together
			pages.append([first, cut])
			y = 0.0
			for k in range(cut, i):
				y += nb._height(blocks[k]) + sep
			first = cut
		y += h
	pages.append([first, blocks.size()])
	return pages


## The old card.gd: its own state, updated beside the live card each frame (no recording).
class OldCard:
	extends RefCounted

	const DIR := "res://data/checklists"

	var flight: Node  # sim_flight.gd
	## The card: {jets, sections: [{id, en, he, when?, starts?, items: [{id, en, he, where?, how?, check?, control?}]}],
	## refuel: [the air refuelling sections, the same form]}.
	var data := {}
	var sections: Array = []
	## Every item in card order, each with its section's index ("section").
	var flat: Array = []
	## The items ticked (id -> true) and the current section's index (sections.size() when all are done).
	var done := {}
	var section := -1
	var _seen := {}  # "prop=value": a position a control was put to (a test switch's moment)
	var _flown := false
	var _ground_lesson := false  # a course lesson flown on the ground: its "landed" sections open on its spot
	var _spot = null  # the rig's first place (Vector3), a ground lesson's spot
	var _taxis := false  # a ground lesson with a runway: it taxis out and back
	var _left := false  # the jet has been farther than _spot_m from its spot
	## A ground lesson's spot: within _spot_m of where the jet started (IafTraining.parked_m, the scorer's `parked`),
	## stopped below STOPPED_KT (inferred: brake creep).
	var _spot_m: float = ClassDB.class_call_static("IafTraining", "parked_m")
	const STOPPED_KT := 1.0
	var _brakes_out := false  # the speed brakes seen open since the flight began ("speedbrake": "cycled")
	var _approach := false
	## The approach (a section's "when": "approach"): airborne and descending below this height above the ground, ft
	## (inferred: about the height of a visual pattern's downwind).
	const APPROACH_FT := 3000.0
	var _nodes := {}  # a control's node name -> its record (cockpit3d_controls.gd), once the 3D cockpit is up
	var _c3d: Node

	## `key`: the file's list of sections this card runs ("sections", or "refuel": the air refuelling checklist).
	func _init(f: Node, plane: String, key := "sections") -> void:
		flight = f
		for file in DirAccess.get_files_at(Settings.readable(DIR)):
			var d := Settings.load_json(DIR.path_join(file))
			if plane in d.get("jets", []):
				data = d
		sections = data.get(key, [])
		# A course lesson's card holds the items its mission asks for (training.checklist) and its sections' read-only
		# items; a lesson that asks for no item of an airborne section is flown on the ground, and its "landed" sections
		# (the shutdown) open on the ground, stopped on the spot it started from; in a lesson with a runway (a taxi to
		# it) once the jet has left the spot and come back (modern-iaf/docs/training.md §16.2).
		var asked: Array = f.rules.get("checklist", []) if String(f.rules.get("kind", "")) == "lesson" else []
		if not asked.is_empty() and key == "sections":
			var air := false
			var kept := []
			for sec: Dictionary in sections:
				var items: Array = sec.items.filter(func(it): return it.id in asked)
				if items.is_empty():
					continue
				if String(sec.get("when", "")) in ["air", "approach"]:
					air = true
				var c := sec.duplicate()
				c.items = sec.items.filter(func(it): return it.id in asked or not it.has("check"))
				kept.append(c)
			sections = kept
			_ground_lesson = not air
			_taxis = String(f.host.radio.runway) != ""
		else:
			# Outside a lesson the card leaves out its lesson-only items (a night lesson's lighting, "lesson": true).
			var kept := []
			for sec: Dictionary in sections:
				var c := sec.duplicate()
				c.items = sec.items.filter(func(it): return not bool(it.get("lesson", false)))
				kept.append(c)
			sections = kept
		for i in sections.size():
			for it: Dictionary in sections[i].items:
				it["section"] = i
				flat.append(it)

	## The item to do now: the current section's first open item with a check; {} when none.
	func current() -> Dictionary:
		if section < 0 or section >= sections.size():
			return {}
		for it: Dictionary in sections[section].items:
			if it.has("check") and not done.has(it.id):
				return it
		return {}

	## The card from the flight's state; true when an item or the section changed.
	func update() -> bool:
		var f = flight.host.flight
		if f == null or sections.is_empty():
			return false
		var st: Dictionary = flight.host.flight_state()
		if _spot == null:
			_spot = flight.host.rig.position
		_left = _left or not _near_spot()
		record("")  # the 3D cockpit's controls known and their moves heard (a test switch's moment)
		var air := not bool(st.get("on_ground", true))
		_flown = _flown or air
		_brakes_out = _brakes_out or _speed_brake_deg() > SPEED_BRAKE_OPEN_DEG
		# The approach: airborne, descending below APPROACH_FT above the ground under the jet (the flight's state holds no
		# height above the ground); held while the jet stays below it, until the wheels touch.
		var at_y: Vector3 = flight.host.rig.position
		var ground = flight.host.terrain.height_at(at_y)
		var low: bool = ground != null and (at_y.y - float(ground)) / 0.3048 < APPROACH_FT
		_approach = air and low and (_approach or float(st.get("vs_fpm", 0.0)) < 0.0)
		var changed := false
		var was := section
		if _ground_lesson and was == sections.size():
			section -= 1  # card.rs update: a ground lesson's last section opens again
		# The flight's phase moved past an open section (an item skipped): the card goes on at the phase's first section.
		var at := _first("when", "air" if air else ("landed" if _flown else "-"))
		if at > section and at < sections.size() and section >= 0:
			section = at
			changed = true
		if section < 0:
			section = 0
			var start := "air" if flight.host.start_airborne else ("hot" if flight.host.start_engine_on else "")
			for i in sections.size():
				if start != "" and String(sections[i].get("starts", "")) == start:
					section = i
					break
			for i in section:
				for it: Dictionary in sections[i].items:
					done[it.id] = true
			changed = true
		while section < sections.size():
			var s: Dictionary = sections[section]
			var on := _phase(String(s.get("when", "")), st)
			var open := false
			for it: Dictionary in s.items:
				var now: bool = on and (it.get("keep", false) and done.has(it.id) or holds(it.get("check", {}), st))
				if now != done.has(it.id):
					_tick(String(it.id), now)
					changed = true
				open = open or not now
			if open:
				break
			section += 1
		return changed or section != was

	## The current section's phase is on ("when": airborne, landed): its controls are rung only then. True when every
	## section is done.
	func phase_ok() -> bool:
		var f = flight.host.flight
		if section < 0 or section >= sections.size() or f == null:
			return true
		return _phase(String(sections[section].get("when", "")), flight.host.flight_state())

	## The first section whose `key` is `value` (sections.size() when none).
	func _first(key: String, value: String) -> int:
		for i in sections.size():
			if String(sections[i].get(key, "")) == value:
				return i
		return sections.size()

	func _tick(id: String, on: bool) -> void:
		if on:
			done[id] = true
		else:
			done.erase(id)

	func _phase(when: String, st: Dictionary) -> bool:
		match when:
			"air":
				return not bool(st.get("on_ground", true))
			"approach":
				return _approach
			"landed":
				if _ground_lesson and _spot != null:
					var back := _near_spot() and (_left or not _taxis)
					return back and float(st.get("speed_kt", 0.0)) < STOPPED_KT and bool(st.get("on_ground", true))
				return _flown and bool(st.get("on_ground", true))
		return true

	## The jet within _spot_m of where it started.
	func _near_spot() -> bool:
		var p: Vector3 = flight.host.rig.position
		return _spot == null or Vector2(p.x - _spot.x, p.z - _spot.z).length() <= _spot_m

	## Check `c` holds: every key of it ("step": the flight model's start-up step done (sim_flight.gd done); "set": each
	## control node at its value, or within [lo, hi]; "test": each control seen at its value since the flight began (a
	## test switch's moment); "lamp_off": that cockpit lamp dark; "state": the flight state's values; "gear": the gear
	## handle "up" or "down"; "throttle_off": the throttle at OFF; "speedbrake": the speed brakes "closed", or "cycled":
	## seen open since the flight began and closed now; "ar": the air refuelling door "open" or "closed", or the boom
	## latched, "contact"; terrain_view.gd refuel_door, tanker).
	func holds(c: Dictionary, st: Dictionary) -> bool:
		for k in c:
			var ok := true
			match k:
				"step":
					ok = String(c.step) in flight.done
				"set":
					ok = c.set.keys().all(func(n): return at(n, c.set[n]))
				"test":
					ok = c.test.keys().all(func(n): return seen(n, float(c.test[n])))
				"lamp_off":
					var c3d = flight.host.get("cockpit_3d")
					ok = is_instance_valid(c3d) and not bool(c3d.lamps_lit.get(String(c.lamp_off), false))
				"state":
					ok = c.state.keys().all(func(n): return st.get(n) == c.state[n])
				"gear":
					ok = (
						flight.host.cockpit != null
						and flight.host.cockpit.gear_handle_down == (String(c.gear) == "down")
					)
				"throttle_off":
					ok = float(flight.host.throttle) <= flight.THROTTLE_OFF
				"ar":
					var h: Node = flight.host
					match String(c.ar):
						"open":
							ok = h.refuel_door
						"closed":
							ok = not h.refuel_door
						_:
							ok = h.tanker != null and h.tanker.in_contact()
				"speedbrake":
					ok = (
						_speed_brake_deg() <= SPEED_BRAKE_OPEN_DEG and (String(c.speedbrake) == "closed" or _brakes_out)
					)
			if not ok:
				return false
		return true

	## The speed brakes open past this, deg: out of their closed position (inferred).
	const SPEED_BRAKE_OPEN_DEG := 1.0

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

	## The live card `live` after its update (`changed` its result): this card updated the same frame and compared.
	func check(live, changed: bool) -> void:
		var mine := update()
		var ok: bool = mine == changed and section == live.section and done.keys() == live.done.keys()
		ok = ok and current() == live.current() and phase_ok() == live.phase_ok()
		AiOracle.OldModel.count(
			"card",
			ok,
			(
				"changed %s/%s section %d/%d done %s/%s"
				% [mine, changed, section, live.section, done.keys(), live.done.keys()]
			)
		)


## The old radio.gd's phrase tables, expand and joined_wavs (FUN_004c66a0), and its tower rules.
class OldPhrases:
	extends RefCounted

	const KIND_NAMES := {
		1: "Alpha",
		2: "Bravo",
		3: "Charlie",
		4: "Delta",
		5: "Echo",
		6: "Foxtrot",
		7: "Enemy",
		8: "Other",
		9: "Hotel",
		10: "India"
	}
	const LETTERS := {"L": "RWY_L", "R": "RWY_R", "C": "RWY_C"}
	const LETTER_PARTS := {"RWY_L": ["RwyL", "left"], "RWY_R": ["RwyR", "right"], "RWY_C": ["RwyC", "center"]}
	const LETTER_HE := {"RWY_L": "שמאל", "RWY_R": "ימין", "RWY_C": "מרכז"}
	const TOWER_RANGE := 18540.0
	const HANGAR_SEARCH := 1000.0
	const LINEUP_NEAR := 400.0
	const LINEUP_FAR := 200.0
	const ALIGN_DEG := 45.0
	const TAXI_SPEED := 20.0
	const RUNWAY_ZONE := [1500.0, 30]
	const LINEUP_ZONE := [100.0, 4]
	const ZONE_FACTOR := 3.0

	var radio
	var templates := {}
	var particles := {}
	var particles_he := {}

	## The tables from the files' text: [templates, particles], the Hebrew, the sim's [templates, particles] or [].
	func _init(r, text: Array, he: String, sim: Array) -> void:
		radio = r
		_load_templates(text[0])
		_load_particles(text[1])
		for line in he.split("\n"):
			var cols := line.split("\t")
			if cols.size() == 2 and not line.begins_with(";"):
				particles_he[cols[0].to_upper()] = cols[1].strip_edges()
		if not particles_he.is_empty():
			for k in LETTER_HE:
				if not particles_he.has(k):
					particles_he[k] = LETTER_HE[k]
		if not sim.is_empty():
			_load_templates(sim[0])
			var own := particles.duplicate()
			_load_particles(sim[1])
			for k in particles.keys():
				if Array(k.split("+")).any(func(x): return _is_callsign(x)):
					if own.has(k):
						particles[k] = own[k]
					else:
						particles.erase(k)

	func count(rule: String, ok: bool, what := "") -> void:
		AiOracle.OldModel.count(rule, ok, what)

	static func _is_callsign(key: String) -> bool:
		var cut := key.rfind("_")
		return cut > 0 and key.substr(cut) in ["_T", "_P", "_R"] and KIND_NAMES.values().has(key.left(cut).capitalize())

	func _load_templates(text: String) -> void:
		for line in text.split("\n"):
			var t := line.strip_edges()
			if t == "" or t.begins_with(";"):
				continue
			var tok := t.split(" ", false)
			var toks := PackedStringArray()
			for s in tok:
				for u in s.split("\t", false):
					toks.append(u)
			templates[toks[0]] = toks.slice(1)

	func _load_particles(text: String) -> void:
		for line in text.split("\n"):
			var t := line.strip_edges()
			if t == "" or t.begins_with(";"):
				continue
			var cols := t.replace("\t", " ").split(" ", false)
			if cols.size() < 2:
				continue
			var tx := " ".join(cols.slice(2)) if cols.size() > 2 else ""
			particles[cols[0].to_upper()] = [cols[1], tx]
		for k in LETTER_PARTS:
			if not particles.has(k):
				particles[k] = LETTER_PARTS[k]

	## IafPhrases' expand `p` against the old one.
	func check_expand(p: Dictionary, template: String, strings: Array, ints: Array) -> void:
		var o := expand(template, strings, ints)
		var ok: bool = true
		for k in ["text", "text_he", "shown"]:
			ok = ok and String(p[k]) == String(o[k])
		ok = ok and Array(p.wavs) == Array(o.wavs) and templates.has(template) == radio.phrases.has_template(template)
		count("phrase", ok, "%s %s %s: %s / %s" % [template, strings, ints, p, o])

	func expand(template: String, strings: Array = [], ints: Array = []) -> Dictionary:
		var text := ""
		var text_he := ""
		var n := 0
		var toks: Array = []
		for tok in templates.get(template, PackedStringArray()):
			var key: String = tok
			var letter := ""
			if tok.begins_with("%") and tok.length() >= 3:
				var i := int(tok.substr(2)) - 1
				if tok[1] == "S":
					key = String(strings[i]) if i >= 0 and i < strings.size() else ""
				elif tok[1] == "D":
					key = "%d" % int(ints[i]) if i >= 0 and i < ints.size() else ""
					if i >= 0 and i < ints.size() and ints[i] is String and String(ints[i]).right(1) in LETTERS:
						letter = LETTERS[String(ints[i]).right(1)]
			toks.append([tok, key])
			if letter != "":
				toks.append([letter, letter])
		var keys: Array[String] = []
		for tk in toks:
			var tok: String = tk[0]
			var key: String = tk[1]
			var part: Array = particles.get(key.to_upper(), [])
			if part.is_empty():
				continue
			var t: String = part[1]
			if n > 0 and tok != ",":
				text += " "
			elif t != "":
				t = t[0].to_upper() + t.substr(1)
			text += t
			if not particles_he.is_empty():
				text_he += ("" if n == 0 or tok == "," else " ") + String(particles_he.get(key.to_upper(), part[1]))
			keys.append(key.to_upper())
			n += 1
		var shown := text_he if Settings.language == "he" and text_he != "" else text
		return {"template": template, "text": text, "text_he": text_he, "wavs": joined_wavs(keys), "shown": shown}

	func joined_wavs(keys: Array[String]) -> Array[String]:
		var wavs: Array[String] = []
		var host = radio.host
		var table = host.sounds.get("table") if host != null and host.get("sounds") != null else null
		var i := 0
		while i < keys.size():
			var j := keys.size()
			while j > i + 1:
				var p: Array = particles.get("+".join(PackedStringArray(keys.slice(i, j))), [])
				if not p.is_empty() and (table == null or table.has_clip(String(p[0]))):
					break
				j -= 1
			wavs.append(String(particles["+".join(PackedStringArray(keys.slice(i, j)))][0]))
			i = j
		return wavs

	static func base_at(bases: Array, p: Vector3) -> int:
		for i in bases.size():
			var t: Vector3 = bases[i].tower
			if Vector2(p.x - t.x, p.y - t.y).length() < TOWER_RANGE:
				return i
		return -1

	static func _rwy_heading(b: Dictionary) -> float:
		var r := fmod(float(b.get("hdg", b.rwy)), 360.0)
		return r - 360.0 if r > 180.0 else r

	static func in_zone(b: Dictionary, runway: bool, p: Vector3, ro: float) -> bool:
		var zone: Array = RUNWAY_ZONE if runway else LINEUP_ZONE
		var r: float = zone[0]
		var n: int = zone[1]
		var h := deg_to_rad(_rwy_heading(b))
		var fwd := Vector3(sin(h), cos(h), 0.0)
		for j in n:
			if p.distance_squared_to(b.lineup + fwd * ((2 * j + 1) * r - n * r)) < (r + ro) * (r + ro) * ZONE_FACTOR:
				return true
		return false

	static func aligned(b: Dictionary, heading: float) -> bool:
		return absi(int(_rwy_heading(b) - wrapf(heading, -180.0, 180.0))) <= ALIGN_DEG

	static func hangar_near(b: Dictionary, p: Vector3) -> int:
		var best := -1
		var dmin := HANGAR_SEARCH
		for i in b.hangars.size():
			var d: float = Vector2(p.x, p.y).distance_to(b.hangars[i])
			if d < dmin:
				best = i
				dmin = d
		return best

	## _ground's message off the hangar, −1 none.
	static func ground_code(last: int, lined_up: bool, d: float, runway_clear: bool) -> int:
		var busy := last in [10, 6, 8]
		if not lined_up or busy:
			if d < LINEUP_NEAR and d > LINEUP_FAR and not busy:
				if runway_clear:
					return -1 if last in [1, 4] else 1
				if not last in [3, 4]:
					return 3
			return -1
		return 4 if last != 4 else -1

	## _approach: [the message said, the next state (1 GROUND, 2 AIRBORNE), the last message].
	static func approach_code(st: Dictionary, last: int, r: bool, runway_clear: bool) -> Array:
		var on_ground := bool(st.on_ground)
		if on_ground and float(st.speed) < TAXI_SPEED and last == 6:
			return [9, 1, 9]
		if not r:
			return [-1, 2 if last == 6 and not on_ground else -1, last]
		var code := 8
		if runway_clear:
			if absf(float(st.gear)) < 1e-5:
				return [6, -1, 6] if last != 6 else [-1, -1, last]
			code = 10
		return [code if last != code else -1, -1, code]

	static func request_code(kind: String, engine_on: bool, near: float, d: float, clear: bool, lined_up: bool) -> int:
		var code := 3
		match kind:
			"startup":
				code = 12
			"taxi":
				code = 0 if engine_on else 3
			"lineup":
				if near < LINEUP_NEAR and clear:
					code = 1
			"takeoff":
				if lined_up:
					code = 4
				elif d < LINEUP_NEAR and d > LINEUP_FAR and clear:
					code = 1
		return code

	static func wind_words(wind: int, wind_from: int) -> Array:
		var dir := "WDIR%03d" % (posmod(roundi(wind_from / 10.0) * 10 - 1, 360) + 1)
		return ["WI_KNOTS%02d" % wind, dir] if wind != 0 else ["WIND_CALM", ""]


## The old kneeboard.gd's pages (hint, _sections and the blocks) on kneeboard `kb`'s state.
class OldKneeboard:
	extends RefCounted

	var kb
	var flight
	var data := {}
	var _cur_block := 0
	const HEADING := "[font_size=16]"

	func _init(k) -> void:
		kb = k
		flight = k.flight
		data = k.data

	func s(key: String) -> String:
		return kb.s(key)

	func he() -> bool:
		return kb.he()

	func lang() -> String:
		return kb.lang()

	func _jet() -> String:
		return kb._jet()

	func _family() -> String:
		return kb._family()

	func _readable() -> Dictionary:
		return kb._readable()

	func _mission_of(kind: String) -> Dictionary:
		return kb._mission_of(kind)

	func checklist() -> Array:
		return kb.checklist()

	func calls() -> Array:
		return kb.calls()

	func call_pending() -> bool:
		return kb.call_pending()

	func _current() -> int:
		return kb._current()

	func lesson() -> Dictionary:
		return kb.lesson()

	func _diagram(id: String, def: Dictionary) -> Texture2D:
		return kb._diagram(id, def)

	func _base() -> String:
		return kb._base()

	func _base_name() -> String:
		return kb._base_name()

	func _start_time(fallback: String) -> String:
		return kb._start_time(fallback)

	func _sec(id: String, tab_key: String, title: String, blocks: Array) -> Dictionary:
		return kb._sec(id, tab_key, title, blocks)

	func _pattern_words() -> PackedStringArray:
		return kb._pattern_words()

	func hint() -> String:
		var f = flight.host.flight
		var it: Dictionary = flight.card.current()
		if f == null or it.is_empty():
			return ""
		match String(it.id):
			"main_power":
				if f.start_position("main_power") == 1 and flight.plane != "f35i":
					return s("nb_hint_batt")
			"engine":
				if flight.plane == "f35i":
					return ""  # the IPP cranks and lights it by itself: no 20 % to wait for
				var st: Dictionary = flight.host.flight_state()
				var lo := float(st.get("lightoff_rpm", 0.2))
				if "starter" in flight.done and float(st.get("rpm", 0.0)) < lo:
					return s("nb_hint_rpm") % [int(float(st.get("rpm", 0.0)) * 100.0), roundi(lo * 100.0)]
				if "starter" in flight.done and float(flight.host.throttle) > flight.THROTTLE_OFF:
					return s("nb_hint_throttle_off")
			"avionics":
				var off: Array = flight.AVIONIC_POWER.filter(func(n): return not f.start_on(n))
				if off.size() < flight.AVIONIC_POWER.size() and it.get("check", {}).get("step") == "avionics":
					return (
						s("nb_hint_avionics")
						% ", ".join(off.map(func(n): return String(n).to_upper().replace("_", " ")))
					)
			"ins":
				var knob: int = f.ins_knob()
				var st: Array = f.ins_status()
				if knob == 0:
					return s("nb_hint_ins_off")
				if not bool(st[2]):
					var left := int(ceil(float(st[1]) - float(st[0])))
					return s("nb_hint_ins_norm" if knob == flight.INS_NORM else "nb_hint_ins_wait") % left
				if knob != flight.INS_NAV:
					return s("nb_hint_ins_nav")
			"selftest":
				if not bool(flight.host.flight_state().get("avionics", true)):
					return s("nb_hint_selftest")
		return ""

	func _lesson_sec() -> Dictionary:
		var le := lesson()
		var l := lang()
		var blocks := []
		var tab: Array = le.get("lesson_tab", [])
		var drawn := []
		var rw := _ltr(flight.runway_in_use())  # {runway}: the runway in use
		var pw := _pattern_words()
		var fill := func(t: String) -> String:
			return t.replace("{runway}", rw).replace("{turn}", pw[0]).replace("{circuit}", pw[1])
		for i in tab.size():
			var wait: String = fill.call(_esc(str(tab[i].wait[l]))) if tab[i].has("wait") else ""
			var lines := ["[i]%s[/i]" % wait] if wait != "" else []
			blocks.append(step(i, fill.call(str(tab[i][l])), lines, "", ""))
			if tab[i].has("diagram") and not str(tab[i].diagram) in drawn:
				drawn.append(str(tab[i].diagram))
		for d in drawn:
			var def: Dictionary = le.get("diagrams", {}).get(d, {})
			if def.is_empty():
				continue
			blocks.append(_diagram(d, def))
			var rows := []
			var points: Array = kb.Diagram.legend(def, l)
			for k in points.size():
				rows.append(["[b]%d %s[/b]" % [k + 1, _esc(points[k][0])], _esc(points[k][1])])
			blocks.append(table(rows, 2))
		var rows := []
		for it in le.get("items", []):
			rows.append(["[b]%s[/b]" % _esc(str(it.label[l])), _esc(kb.Look.standard(it.standard, s))])
		if not rows.is_empty():
			blocks.append(table(rows, 2))
		var title := "%s %s · %s" % [s("nb_lesson"), le.n, _jet()]
		return _sec("lesson", "nb_lesson", title, blocks)

	func _sections() -> Array:
		var l := lang()
		var secs := []
		if not lesson().is_empty():
			secs.append(_lesson_sec())
		var runway: String = flight.runway_in_use()
		var to := _mission_of("takeoff")
		if runway == "":
			runway = String(to.get("runway", ""))
		# CHECKLIST: a start-up lesson's tower call, then the jet's card section by section
		var blocks := []
		var cur := _current() if not call_pending() else -1
		_cur_block = 0
		var n := 0  # the tower call first, the card's items numbered after it
		for c in calls():
			var lines := ["[i]%s[/i]" % _esc(String(c.wait[l]))] if c.has("wait") else []
			blocks.append(step(n, String(c[l]), lines, "cur" if call_pending() else "done", ""))
			n += 1
		var list := checklist()
		var at_section := -1
		for i in list.size():
			var c: Dictionary = list[i]
			if int(c.section) != at_section:
				at_section = int(c.section)
				var sec: Dictionary = flight.card.sections[at_section]
				blocks.append(HEADING + "[b]%s[/b][/font_size]" % _esc(String(sec[l])))
			var state := "done" if flight.card.done.has(c.id) else ("cur" if i == cur else "")
			if not c.has("check") and state != "done":
				state = "ack"
			var lines := []
			if c.has("how"):
				lines.append("[i]%s[/i]" % _esc(String(c.how[l])))
			if c.has("where"):
				lines.append(_esc(String(c.where[l])))
			if not c.has("check"):
				lines.append("[i]%s[/i]" % s("nb_ack"))
			var fault := ""
			if state == "cur" and flight._fault_shown != "" and flight.trainer != null:
				fault = String(flight.trainer.text(flight._fault_shown, l))
			var h := hint() if state == "cur" else ""
			if h != "":
				lines.append("[color=#1f4e8c][b]%s[/b][/color]" % _esc(h))
			if state == "cur":
				_cur_block = blocks.size()
			blocks.append(step(n + i, String(c[l]), lines, state, fault))
		secs.append(_sec("startup", "nb_startup", "%s · %s" % [s("nb_startup"), _jet()], blocks))
		# TAXI / T-O
		blocks = []
		var tol := str(int(to.get("training", {}).get("heading_tolerance_deg", 10)))
		var steps: Array = to.get("training", {}).get("steps", [])
		for i in steps.size():
			var st: Dictionary = steps[i]
			var lines := []
			if st.has("wait"):
				lines.append("[i]%s[/i]" % _esc(_fill(String(st.wait[l]), runway, tol)))
			blocks.append(step(i, _fill(String(st[l]), runway, tol), lines, "", ""))
		var rwy := _runway(runway)
		if not rwy.is_empty():
			blocks.append(table([[s("nb_runway"), rwy.text]], 2))
		secs.append(_sec("taxi", "nb_taxi", "%s · %s" % [s("nb_taxi"), _base_name().to_upper()], blocks))
		# RADIO
		blocks = []
		var cs: String = kb.RadioScript.kidon(
			flight.host.radio.formation_name(flight.host.radio._player_ent()) if flight.host.radio else "Alpha"
		)
		var rows := [
			[s("nb_callsign"), "[b]%s[/b]" % (kb.RadioScript.callsign_text(cs) if he() else cs.to_upper()), ""]
		]
		for f in data.get("radio", {}).get(_base(), []):
			var mhz := float(f[1])
			rows.append(["%s %s" % [_base_name(), f[0]], _ltr("%.3f" % mhz), "VHF" if mhz < 136.0 else "UHF"])
		blocks.append(table(rows, 3))
		rows = [["[b]%s[/b]" % s("nb_you_call"), "[b]%s[/b]" % s("nb_on"), "[b]%s[/b]" % s("nb_answer")]]
		for c in data.get("calls", []):
			var said := String(c[l]).replace("{cs}", kb.RadioScript.callsign_text(cs)).replace("{runway}", _ltr(runway))
			var item: Array = flight.ITEMS.filter(func(it): return it[0] == c.call)
			rows.append([String(item[0][2 if he() else 1]) if not item.is_empty() else "", c.on, said])
		blocks.append(table(rows, 3))
		secs.append(_sec("radio", "nb_radio", "%s · %s" % [s("nb_radio"), _base_name().to_upper()], blocks))
		# LANDING, EMERGENCY
		var pages: Dictionary = data.get("pages", {}).get(_family(), {})
		blocks = []
		for i in pages.get("landing", []).size():
			var st: Dictionary = pages.landing[i]
			var lines := []
			for k in ["where", "wait"]:
				if st.has(k):
					lines.append(("[i]%s[/i]" if k == "wait" else "%s") % _esc(String(st[k][l])))
			blocks.append(step(i, String(st[l]), lines, "", ""))
		secs.append(_sec("landing", "nb_landing", s("nb_landing"), blocks))
		# WEAPONS: arming, air-to-ground, air-to-air; each step its switch and place, and its key as bound (the weapons'
		# controls have no switch to click in the cockpit).
		blocks = []
		for part in pages.get("weapons", []):
			blocks.append(HEADING + "[b]%s[/b][/font_size]" % _esc(String(part.title[l])))
			for i in part.steps.size():
				var st: Dictionary = part.steps[i]
				var lines := []
				if st.has("where"):
					lines.append(_esc(String(st.where[l])))
				if st.has("key"):
					var k: String = flight.host.keys.record_key_name(int(st.key), Settings.key_bindings)
					# Left to right by an override, not an isolate: inside a Hebrew line an isolated "[" still shows mirrored.
					lines.append("%s: [b]%s[/b]" % [s("nb_key"), _esc("\u202d%s\u202c" % k if he() else k)])
				blocks.append(step(i, String(st[l]), lines, "", ""))
		secs.append(_sec("weapons", "nb_weapons", "%s · %s" % [s("nb_weapons"), _jet()], blocks))
		# AIR REFUEL: the jet's air refuelling checklist (card.gd "refuel"), only with a tanker on the flight; its items
		# tick as the CHECKLIST's do.
		var rc: Node = flight.refuel_card
		if flight.host.tanker != null and not rc.sections.is_empty():
			blocks = []
			var now: Dictionary = rc.current()
			var k := 0
			for sec: Dictionary in rc.sections:
				blocks.append(HEADING + "[b]%s[/b][/font_size]" % _esc(String(sec[l])))
				for it: Dictionary in sec.items:
					var state := "done" if rc.done.has(it.id) else ("ack" if not it.has("check") else "")
					if state == "" and it == now:
						state = "cur"
					var lines := []
					for key in ["how", "where"]:
						if it.has(key):
							lines.append(("[i]%s[/i]" if key == "how" else "%s") % _esc(String(it[key][l])))
					if not it.has("check"):
						lines.append("[i]%s[/i]" % s("nb_ack"))
					blocks.append(step(k, String(it[l]), lines, state, ""))
					k += 1
			secs.append(_sec("refuel", "nb_refuel", "%s · %s" % [s("nb_refuel"), _jet()], blocks))
		blocks = []
		for e in pages.get("emergency", []):
			blocks.append(HEADING + "[color=#a31515][b]%s[/b][/color][/font_size]" % _esc(String(e.title[l])))
			for i in e.steps.size():
				blocks.append(step(i, String(e.steps[i][l]), [], "", ""))
		var em := _sec("emergency", "nb_emergency", s("nb_emergency"), blocks)
		em["red"] = true
		secs.append(em)
		# DATA
		var m := _readable()
		rows = []
		rows.append([s("nb_mission"), _esc(String(m.get("title", {}).get(l, "")))])
		rows.append([s("nb_base"), "%s (%s)" % [_base_name(), _ltr(String(rwy.get("icao", "")))]])
		rows.append([s("nb_time"), _ltr(_start_time(String(m.get("time", ""))))])
		if kb.TimeOfDay.year > 0:  # a Scramble's date (set or drawn): "25 November 2026"
			var md: Vector2i = IafFreeCombat.month_day(kb.TimeOfDay.year, kb.TimeOfDay.day)
			rows.append([s("nb_date"), s("fc_date_fmt") % [md.y, s("month_%d" % md.x)] + " %d" % kb.TimeOfDay.year])
		var wind := int(m.get("wind_kt", 0))
		rows.append([s("nb_wind"), s("nb_calm") if wind == 0 else _ltr(kb.Look.wind(m) + " kt")])
		rows.append([s("nb_jet"), _ltr(_jet())])
		if not rwy.is_empty():
			rows.append([s("nb_runway"), rwy.text])
		var route: Array = m.get("route", [])
		if not route.is_empty():
			var p: Dictionary = route[0]
			rows.append([s("nb_route"), _ltr("%s · %d ft" % [_latlon(p.lat, p.lon), int(float(p.alt_m) / 0.3048)])])
		secs.append(_sec("data", "nb_data", s("nb_data"), [table(rows, 2)]))
		return secs

	func _runway(designator: String) -> Dictionary:
		if _base() == "":
			return {}
		for f in DirAccess.get_files_at(Settings.readable("res://data/airbases")):
			var b := Settings.load_json("res://data/airbases/" + f)
			if not String(b.get("name", {}).get("en", "")).begins_with(_base()):
				continue
			for r in b.get("runways", []):
				for e in r.get("ends", []):
					if String(e.designator) == designator:
						var length := int(r.get("length_published_m", r.get("length_m", 0)))
						var t := (
							"%s · %03d° · %s m · %s ft"
							% [
								designator,
								roundi(_grid_heading(designator, float(e.heading))),
								kb.Look.group(length),
								kb.Look.group(roundi(float(e.elevation_m) / 0.3048))
							]
						)
						return {"text": _ltr(t), "icao": String(b.get("icao", ""))}
			return {"text": "", "icao": String(b.get("icao", ""))}
		return {}

	func _grid_heading(designator: String, fallback: float) -> float:
		var h := IafBriefing.runway_heading(Settings.disk_path("res://data/airbases"), _base(), designator)
		return h if h >= 0.0 else fallback

	func _latlon(lat: float, lon: float) -> String:
		var f := func(v: float, pos: String, neg: String, w: int) -> String:
			var a := absf(v)
			return "%s%0*d°%05.2f′" % [pos if v >= 0 else neg, w, int(a), (a - int(a)) * 60.0]
		return "%s %s" % [f.call(lat, "N", "S", 2), f.call(lon, "E", "W", 3)]

	func _fill(t: String, runway: String, tol: String) -> String:
		return _esc(t).replace("{runway}", _ltr(runway)).replace("{tolerance}", tol)

	func _ltr(t: String) -> String:
		return "\u2066%s\u2069" % t if he() else t

	func _esc(t: String) -> String:
		return t.replace("[", "[lb]")

	func step(i: int, text: String, lines: Array, state: String, fault: String) -> String:
		var mark := str(i + 1)
		var ink := "#1b1b1b"
		if state == "done":
			mark = "[color=#1e7a32]✓[/color]"
			ink = "#6b675e"
		elif state == "cur":
			mark = "◀" if he() else "▶"
		elif state == "ack":  # read and acknowledge: its system is not modelled
			mark = "○"
			ink = "#4a4740"
		var under := ""
		for x in lines:
			under += "\n[font_size=%d][color=#444444]%s[/color][/font_size]" % [12, x]
		if fault != "":
			under += "\n[font_size=13][color=#b3261e][b]%s[/b][/color][/font_size]" % _esc(fault)
		var bg := " bg=#ffe27a" if state == "cur" else ""
		var head := "[table=2][cell padding=4,5,6,5%s][b]%s[/b][/cell]" % [bg, mark]
		return (
			head
			+ (
				"[cell expand=9 padding=0,5,4,5%s][color=%s][b]%s[/b]%s[/color][/cell][/table]"
				% [bg, ink, _esc(text), under]
			)
		)

	func table(rows: Array, cols: int) -> String:
		var t := "[table=%d]" % cols
		for r in rows:
			for c in cols:
				var v := String(r[c]) if c < r.size() else ""
				var expand := " expand=1" if c == cols - 1 else ""
				t += (
					"[cell padding=2,4,8,4%s][font_size=13]%s[/font_size][/cell]"
					% [expand, "[b]%s[/b]" % v if c == 0 else v]
				)
		return t + "[/table]"
