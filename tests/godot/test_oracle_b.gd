# Row 14's rules in Rust against their old GDScript (tests/godot/oracle_b.gd), over many inputs: the radio's phrase
# tables and every template expanded with drawn arguments, in English and Hebrew, with and without the sim's phrases
# (IafPhrases against OldPhrases); the tower's base, zone, alignment, hangar and message rules; the notebook's page
# cutting and turning and its blocks (IafNotebook against notebook.gd / kneeboard.gd). Every result must be equal.
extends "res://../tests/godot/base.gd"

## The old rules (loaded at the run: it preloads ai_oracle.gd, which needs the autoloads).
var orc: GDScript


## A stand-in for radio.gd (OldPhrases reads its host and phrases).
class FakeRadio:
	var host = null
	var phrases: RefCounted


## A stand-in for notebook.gd: block heights by text, the body's height and its paragraph gap.
class FakeNb:
	var _body = self
	var h := {}
	var body_h := 0.0
	var sep := 0

	func get_theme_constant(_n: String) -> int:
		return sep

	func _height(b) -> float:
		return h[b]

	func body_height() -> float:
		return body_h


## A stand-in for kneeboard.gd (OldKneeboard's blocks read its language only).
class FakeKb:
	var flight = null
	var data := {}
	var hebrew := false

	func he() -> bool:
		return hebrew


func _n(rule: String) -> int:
	return orc.AiOracle.OldModel.counts.get(rule, [0, 0])[0]


func run() -> void:
	await require_data()
	orc = load("res://../tests/godot/oracle_b.gd")
	seed(14)
	_phrases()
	_tower()
	_notebook()
	var bad := 0
	for rule in ["phrase", "tower", "notebook"]:
		var c: Array = orc.AiOracle.OldModel.counts.get(rule, [0, 0])
		print("AICHECK %s %d compared, %d mismatches" % [rule, c[0], c[1]])
		check(c[0] > 0, "%s: compared" % rule)
		bad += c[1]
	check(bad == 0, "no mismatch")


func _phrases() -> void:
	var dir: String = settings().own_dir().path_join("resource/soundfiles")
	var text := [
		FileAccess.get_file_as_string(dir.path_join("phrasetemplates.trx")),
		FileAccess.get_file_as_string(dir.path_join("phraseparticalsdata.trx"))
	]
	var he := FileAccess.get_file_as_string(dir.path_join("phraseparticles_he.trx"))
	var sim_dir: String = settings().sim_sounds("phrasetemplates.trx")
	var sims := [[]]
	if sim_dir != "":
		sims.append(
			[
				FileAccess.get_file_as_string(sim_dir.path_join("phrasetemplates.trx")),
				FileAccess.get_file_as_string(sim_dir.path_join("phraseparticalsdata.trx"))
			]
		)
		he = FileAccess.get_file_as_string(sim_dir.path_join("phraseparticles_he.trx")) if he == "" else he
	check(text[0] != "" and text[1] != "", "the phrase files read")
	var was: String = settings().language
	for sim in sims:
		for hebrew in ["", he]:
			var r := FakeRadio.new()
			r.phrases = ClassDB.instantiate("IafPhrases")
			r.phrases.load_templates(text[0])
			r.phrases.load_particles(text[1])
			r.phrases.load_hebrew(hebrew)
			if not sim.is_empty():
				r.phrases.load_sim(sim[0], sim[1])
			var old = orc.OldPhrases.new(r, text, hebrew, sim)
			var keys: Array = old.particles.keys()
			for lang in ["en", "he"]:
				settings().language = lang
				for t in old.templates.keys() + ["NO_SUCH_TEMPLATE"]:
					for k in 3:
						var strings := []
						for i in 4:
							strings.append(keys.pick_random() if randf() < 0.8 else ["", "Alpha_t", "x"].pick_random())
						var ints := []
						for i in 2:
							ints.append(
								[randi() % 40, "25L", "09R", "7", "31C", "12", 3.7, -2, "", "1.5"].pick_random()
							)
						old.check_expand(r.phrases.expand(t, strings, ints, lang == "he", Callable()), t, strings, ints)
				# The joined clips: every run of keys of a joined particle.
				for k in keys.filter(func(x): return "+" in x):
					var ks: Array[String] = []
					ks.assign(Array(k.split("+")) + [keys.pick_random()])
					var mine := Array(r.phrases.joined_wavs(PackedStringArray(ks), Callable()))
					orc.count("phrase", mine == Array(old.joined_wavs(ks)), "joined %s" % [ks])
	settings().language = was
	for name in ["Alpha", "Bravo", "Hotel", "India", "Enemy", "Other", "x", ""]:
		orc.count("phrase", IafPhrases.kidon(name) == _old_kidon(name), "kidon %s" % name)
		for hebrew in [false, true]:
			var cs := IafPhrases.kidon(name) + "-2"
			var old := cs.replace("Kidon", "כידון") if hebrew else cs
			orc.count("phrase", IafPhrases.callsign_text(cs, hebrew) == old, "callsign_text %s" % cs)


static func _old_kidon(name: String) -> String:
	var k := ["Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot", "Hotel", "India"].find(name)
	return "Kidon %d" % (k + 1) if k >= 0 else name


func _tower() -> void:
	var old_t = orc.OldPhrases
	for n in 400:
		var b := {
			"rwy": [90, 270, 360, 0, 180, 315, 45][randi() % 7] + randi() % 3,
			"lineup": Vector3(randf_range(-5e4, 5e4), randf_range(-5e4, 5e4), randf_range(0, 500)),
			"tower": Vector3(randf_range(-5e4, 5e4), randf_range(-5e4, 5e4), 0),
			"hangars": [],
			"name": "b%d" % n,
		}
		if randf() < 0.5:
			b.hdg = randf_range(-400.0, 400.0)
		for i in randi() % 6:
			b.hangars.append(Vector2(b.lineup.x + randf_range(-1500, 1500), b.lineup.y + randf_range(-1500, 1500)))
		var hdg := float(b.get("hdg", b.rwy))
		for k in 20:
			var p: Vector3 = (
				b.lineup + Vector3(randf_range(-3000, 3000), randf_range(-3000, 3000), randf_range(-50, 50))
			)
			if k % 4 == 0:
				p = b.lineup + Vector3(randf_range(-150, 150), randf_range(-150, 150), randf_range(-5, 5))
			var ro := randf_range(0.0, 20.0)
			for runway in [false, true]:
				var mine: bool = IafPhrases.in_zone(hdg, b.lineup, runway, p, ro)
				orc.count("tower", mine == old_t.in_zone(b, runway, p, ro), "in_zone %s %s" % [b, p])
			var h := randf_range(-720.0, 720.0) if k > 0 else hdg + 45.0
			orc.count("tower", IafPhrases.aligned(hdg, h) == old_t.aligned(b, h), "aligned %f %f" % [hdg, h])
			var hn: int = IafPhrases.hangar_near(PackedVector2Array(b.hangars), Vector2(p.x, p.y))
			orc.count("tower", hn == old_t.hangar_near(b, p), "hangar %s" % p)
			var towers := PackedVector3Array([b.tower, b.lineup])
			var q: Vector3 = b.tower + Vector3(randf_range(-2e4, 2e4), randf_range(-2e4, 2e4), 0)
			orc.count("tower", IafPhrases.base_at(towers, q) == old_t.base_at([b, {"tower": b.lineup}], q), "base_at")
	for last in [-1, 0, 1, 3, 4, 5, 6, 8, 9, 10, 11, 12]:
		for lined in [false, true]:
			for clear in [false, true]:
				for d in [0.0, 199.9, 200.0, 250.0, 399.9, 400.0, 1000.0]:
					var mine: int = IafPhrases.ground_code(last, lined, d, clear)
					orc.count("tower", mine == old_t.ground_code(last, lined, d, clear), "ground")
					for kind in ["startup", "taxi", "lineup", "takeoff", "other"]:
						var a: int = IafPhrases.request_code(kind, lined, d, d + 100.0, clear, lined)
						orc.count("tower", a == old_t.request_code(kind, lined, d, d + 100.0, clear, lined), "request")
				for on_ground in [false, true]:
					for speed in [5.0, 19.9, 20.0, 50.0]:
						for gear in [0.0, 1e-6, 1.0]:
							var st := {"on_ground": on_ground, "speed": speed, "gear": gear}
							var a := Array(
								IafPhrases.approach_code(on_ground, speed, last, lined, clear, absf(gear) < 1e-5)
							)
							orc.count("tower", a == old_t.approach_code(st, last, lined, clear), "approach")
	for code in range(-1, 20):
		var t := IafPhrases.template_of(code)
		var old := {
			0: 1, 1: 1, 3: 1, 4: 1, 5: 1, 6: 1, 8: 1, 9: 1, 10: 1, 12: 1, 13: 1, 14: 1, 15: 1, 16: 1, 17: 1, 18: 1
		}
		orc.count("tower", (t != "") == old.has(code) and (t == "" or IafPhrases.code_of(t) == code), "code %d" % code)
	for w in [0, 1, 5, 10, 25]:
		for f in [0, 3, 4, 5, 6, 90, 355, 356, 359, 360, 270, 125, 135]:
			var mine := Array(IafPhrases.wind_words(w, f))
			orc.count("tower", mine == old_t.wind_words(w, f), "wind %d %d" % [w, f])


func _notebook() -> void:
	var nb := FakeNb.new()
	for n in 300:
		var s := {"id": "s%d" % n, "blocks": []}
		nb.h = {}
		nb.sep = randi() % 4
		nb.body_h = randf_range(80.0, 500.0)
		for i in randi() % 25:
			var b: String = ("[font_size=16]h%d" if randf() < 0.25 else "b%d") % i
			s.blocks.append(b)
			nb.h[b] = [randf_range(10.0, 150.0), 20.0, 600.0][randi() % 3] if randf() < 0.9 else 0.0
		var heights := PackedFloat64Array()
		var heads := PackedByteArray()
		for b in s.blocks:
			heights.append(nb.h[b])
			heads.append(1 if str(b).begins_with(orc.NB_HEADING) else 0)
		var pages: Array = IafNotebook.paginate(heights, heads, nb.body_h, float(nb.sep))
		orc.count("notebook", pages == orc.old_paginate(nb, s), "paginate %s" % s)
		for block in range(-1, s.blocks.size() + 1):
			var want := 0
			for p in pages.size():
				if block >= int(pages[p][0]) and block < int(pages[p][1]):
					want = p
			orc.count("notebook", IafNotebook.page_of(pages, block) == want, "page_of")
	for n in 200:
		var counts := PackedInt64Array()
		for i in 1 + randi() % 8:
			counts.append(1 + randi() % 5)
		var tab := randi() % counts.size()
		var page := randi() % counts[tab]
		for way in [-1, 1]:
			orc.count("notebook", IafNotebook.turn(counts, tab, page, way) == _old_turn(counts, tab, page, way), "turn")
	for hebrew in [false, true]:
		var kb := FakeKb.new()
		kb.hebrew = hebrew
		var old = orc.OldKneeboard.new(kb)
		for n in 200:
			var lat := randf_range(-90.0, 90.0)
			var lon := randf_range(-180.0, 180.0)
			orc.count("notebook", IafNotebook.latlon(lat, lon) == old._latlon(lat, lon), "latlon %f %f" % [lat, lon])
			var text: String = ["Taxi [to] {runway}", "MAIN PWR", 'ש"ע [x]', ""].pick_random()
			var lines := ["[i]wait[/i]", "a [b]"].slice(0, randi() % 3)
			var state: String = ["", "done", "cur", "ack"].pick_random()
			var fault: String = ["", "Fault [1]"].pick_random()
			var mine := IafNotebook.step(n, text, PackedStringArray(lines), state, fault, hebrew)
			orc.count("notebook", mine == old.step(n, text, lines, state, fault), "step")
			var rows := [["a", "b [x]"], ["c"], ["1", "2.5", "z"]].slice(0, 1 + randi() % 3)
			var cols := 1 + randi() % 3
			orc.count("notebook", IafNotebook.table(rows, cols) == old.table(rows, cols), "table")


static func _old_turn(counts: PackedInt64Array, tab: int, page: int, way: int) -> PackedInt64Array:
	var p := page + way
	var t := tab
	if p >= counts[t]:
		if t + 1 >= counts.size():
			return PackedInt64Array()
		t += 1
		p = 0
	elif p < 0:
		if t == 0:
			return PackedInt64Array()
		t -= 1
		p = counts[t] - 1
	return PackedInt64Array([t, p])
