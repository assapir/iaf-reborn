# Real-render pictures of the Loadout screen (modern-iaf/docs/front-end.md §10), the Sufa's take-off at Ramon and the
# Adir's at Nevatim, in English and Hebrew:
#   tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=/tmp/lo -- --log-file /tmp/lo.log --path modern-iaf \
#     -s ../modern-iaf/tests/_loadout_shot.gd
# Writes SHOT_DIR/<jet>_<lang>_inventory.png (the mission's loadout, a saved one on the list), _drag.png (a bomb dragged
# over its station: the callouts that take it framed, the others dimmed), _refused_hover.png (a store held over a
# station that does not take it), _refused_shake.png (that drop refused: the callout mid-shake), _over.png (a heavy
# loadout against a maximum lowered for the picture: no sourced loadout reaches the real one; the take-off weight red,
# Fly off), _one_side.png (one station edited, Mirror off: the wings' balance off centre), _rack.png (racks, every
# store drawn: two GBU-38 on a BRU-57/A on the Sufa's 3 / 7 and three Mk 82 on a TER-9/A on 4 / 6, four GBU-39 on a
# BRU-61 in the Adir's bays 4 / 8, each callout's "×n" badge), at SHOT_SIZE (default 1920x1080; the file names then
# end _<width>). First f16i_<lang>_need.png and _need_briefing.png (two GBU-12 and no pod: the line saying what to
# add, Fly off), then <jet>_<lang>_pods.png (the Sufa and the Barak with both chin pods, the Baz with
# the EL/L-8222 and Python 4s) and _tanks.png (both pods, the 600 US gal tanks on 4 / 6 and the 300 US gal tank on the
# centreline, shown as 5); SHOT_ONLY=need stops there.
extends "res://../tests/godot/base.gd"

## jet → [the store dragged, its station, a store its target refuses, that station, the heavy loadout, the lowered
## maximum (kg)].
const CASES := {
	"f16i": ["mk-84", "3", "tank-370", "2", [[3, "mk-84"], [2, "aim-120"]], 17000, [[3, "gbu-38"], [4, "mk-82"]]],
	"f35i": ["gbu-31", "4", "gbu-31", "5", [[4, "gbu-31"], [3, "gbu-31"]], 24000, [[4, "gbu-39"], [1, "aim-9x"]]],
	"f15i":
	[
		"gbu-31v3",
		"4",
		"tank-610",
		"3",
		[[4, "gbu-31v3"], [3, "gbu-31v3"], [2, "tank-610"], [1, "python-5"]],
		30000,
		[[4, "gbu-39"], [5, "gbu-39"], [1, "aim-120"]]
	],
}

var vp: SubViewport
var fe: Control
var dir := ""
var suffix := ""


func run() -> void:
	dir = OS.get_environment("SHOT_DIR")
	check(dir != "", "SHOT_DIR is set")
	DirAccess.make_dir_recursive_absolute(dir)
	var s := settings()
	load("res://tests/test_front_end.gd").fixture(s)
	vp = SubViewport.new()
	var want := OS.get_environment("SHOT_SIZE").split("x")
	vp.size = Vector2i(int(want[0]), int(want[1])) if want.size() == 2 else Vector2i(1920, 1080)
	suffix = "" if vp.size.x == 1920 else "_%d" % vp.size.x
	# The front end lays out on its 1920×1080 canvas, scaled to the picture as the window scales it.
	vp.size_2d_override = Vector2i(1920, 1080)
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	fe = load("res://main.tscn").instantiate()
	vp.add_child(fe)
	await frames(5)
	var db: String = s.records_db()
	for lang in ["en", "he"]:
		s.language = lang
		s.pilot_name = "נועה גולן" if lang == "he" else "Noa Golan"
		if OS.get_environment("SHOT_JET") != "":
			await _cases(db, lang)
			continue
		# A laser bomb with no targeting pod (weapons.md §7.1): the Loadout screen's line and Fly off, the briefing's line.
		IafPilotLog.set_loadout(db, s.pilot(), "f16i", JSON.stringify({"3": "gbu-12", "7": "gbu-12"}))
		await _open("f16i")
		await _save("f16i_%s_need" % lang)
		fe.show_page("mission")
		await frames(10)
		await _save("f16i_%s_need_briefing" % lang)
		# The chin stations (weapons.md §7.3): the Litening on 5R, the jet's navigation pod on 5L, the GBU-12s on 3 / 7.
		for jet in [["f16i", "lantirn-nav"], ["f16d", "pathfinder"]]:
			var u := ProjectSettings.globalize_path("res://data/db/units/%s.json" % jet[0])
			var pods: String = IafBriefing.put(u, IafBriefing.put(u, "", 5, "litening", false), 10, jet[1], false)
			IafPilotLog.set_loadout(db, s.pilot(), jet[0], IafBriefing.put(u, pods, 3, "gbu-12", true))
			await _open(jet[0])
			await _save("%s_%s_pods" % [jet[0], lang])
			var tanks: String = IafBriefing.put(u, IafBriefing.put(u, pods, 4, "tank-600", true), 11, "tank-300", false)
			IafPilotLog.set_loadout(db, s.pilot(), jet[0], tanks)
			await _open(jet[0])
			await _save("%s_%s_tanks" % [jet[0], lang])
			IafPilotLog.set_loadout(db, s.pilot(), jet[0], "")
		IafPilotLog.set_loadout(db, s.pilot(), "f16i", "")
		# The Baz's own stores: the Python 4 on 1 / 9, the EL/L-8222 on 4 under the conformal tank.
		var baz := ProjectSettings.globalize_path("res://data/db/units/f15c.json")
		var own: String = IafBriefing.put(baz, IafBriefing.put(baz, "", 0, "cft", false), 4, "ell-8222", false)
		IafPilotLog.set_loadout(db, s.pilot(), "f15c", IafBriefing.put(baz, own, 1, "python-4", true))
		await _open("f15c")
		await _save("f15c_%s_pods" % lang)
		IafPilotLog.set_loadout(db, s.pilot(), "f15c", "")
		if OS.get_environment("SHOT_ONLY") == "need":
			continue
		await _cases(db, lang)
	s.language = "en"
	s.pilot_name = ""


## Each jet's cases (CASES; SHOT_JET only that jet's) in language `lang`.
func _cases(db: String, lang: String) -> void:
	var s := settings()
	for jet in CASES:
		if OS.get_environment("SHOT_JET") not in ["", jet]:
			continue
		var c: Array = CASES[jet]
		IafPilotLog.set_loadout(db, s.pilot(), jet, "")
		# A saved loadout on the list: the heavy one, under a name of the pilot's.
		var rec_path := ProjectSettings.globalize_path("res://data/db/units/%s.json" % jet)
		var heavy := ""
		for p in c[4]:
			heavy = IafBriefing.put(rec_path, heavy, p[0], p[1], true)
		var title := "תקיפה" if lang == "he" else "Strike"
		var kept: int = IafPilotLog.save_loadout(db, s.pilot(), jet, title, heavy)
		await _open(jet)
		await _save("%s_%s_inventory" % [jet, lang])
		# A drag in progress: the store from the inventory over its station.
		await _drag(c[0], c[1])
		await _save("%s_%s_drag" % [jet, lang])
		await _drop()
		# A refused drop: held over a station that does not take it, then let go there.
		await _drag(c[2], c[3])
		await _save("%s_%s_refused_hover" % [jet, lang])
		await _drop()
		_live("Stage").dropped({"store": c[2], "from": ""}, c[3])
		await frames(3)
		await _save("%s_%s_refused_shake" % [jet, lang])
		await create_timer(0.5).timeout
		# Over a lowered maximum.
		var u := ProjectSettings.globalize_path("res://data/db/units/%s.json" % jet)
		var lo := ""
		for p in c[4]:
			lo = IafBriefing.put(u, lo, p[0], p[1], true)
		IafPilotLog.set_loadout(db, s.pilot(), jet, lo)
		var tmp := OS.get_temp_dir().path_join("modern-iaf-shot-units")
		DirAccess.make_dir_recursive_absolute(tmp)
		var rec: Dictionary = s.load_json(u)
		rec["max_takeoff_kg"] = c[5]
		FileAccess.open(tmp.path_join(jet + ".json"), FileAccess.WRITE).store_string(JSON.stringify(rec))
		fe.units_dir = tmp
		await _open(jet)
		await _save("%s_%s_over" % [jet, lang])
		fe.units_dir = "res://data/db/units"
		# One station edited (Mirror off): the store on the dragged one's station alone, the wings uneven.
		IafPilotLog.set_loadout(db, s.pilot(), jet, IafBriefing.put(u, "", int(c[1]), c[0], false))
		await _open(jet)
		await _save("%s_%s_one_side" % [jet, lang])
		# Racks.
		lo = ""
		for p in c[6]:
			lo = IafBriefing.put(u, lo, p[0], p[1], true)
		IafPilotLog.set_loadout(db, s.pilot(), jet, lo)
		await _open(jet)
		await _save("%s_%s_rack" % [jet, lang])
		IafPilotLog.set_loadout(db, s.pilot(), jet, "")
		IafPilotLog.delete_saved_loadout(db, s.pilot(), kept)


## The jet's take-off on the Loadout screen.
func _open(jet: String) -> void:
	var s := settings()
	s.sim_jet = jet
	# The take-off; the F-15s have none: their Scramble start (the Scramble screen's Loadout).
	fe.show_page("free" if jet in ["f15i", "f15c"] else "mission")
	fe.mission_i = fe.missions.map(func(x): return str(x.get("id", "")).ends_with("_takeoff")).find(true)
	fe.mission_i = maxi(fe.mission_i, 0)
	await frames(2)  # the briefing's deferred map aim runs before its screen goes
	fe.show_page("arming")
	await frames(10)


## Store `id` dragged (from the inventory) and held over station `to`: the drawing's state for that pointer
## (show_drag; a SubViewport's pushed pointer moves reach it late and out of order).
func _drag(id: String, to: String) -> void:
	var drawing: Control = _live("Stage")
	drawing.show_drag(id, drawing.slots[to].get_global_rect().get_center() + Vector2(10, 4))
	await frames(4)


## The drag over.
func _drop() -> void:
	_live("Stage").show_drag("", Vector2.ZERO)
	await frames(2)


## The node named `name` on the page shown (not one of a page being freed).
func _live(name: String) -> Node:
	for n in fe.find_children(name, "", true, false):
		if not n.is_queued_for_deletion():
			return n
	return null


func _save(what: String) -> void:
	await frames(2)
	var path := dir.path_join(what + suffix + ".png")
	check(vp.get_texture().get_image().save_png(path) == OK, "saved " + path)
