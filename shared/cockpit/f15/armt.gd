# Ours (modern-iaf/docs/weapons.md §10): the F-15I's ARMT format on the display frame (f15_mpd.gd), 132 x 132 MFD px.
# Its layout is inferred from the armament displays TO 1F-15E-1 shows (the real format is in the non-public
# TO 1F-15E-34): figs. 1-55 and 1-57 put the jet's stations on the top row's push buttons, left to right as the pilot
# sits (fig. 1-55: PB20 station 2, PB18 the centreline, PB16 station 8), each its store and count under it ("MK 82 /
# 4", a tank "FUEL / 1"); fig. 1-51 puts the wing pylons' missiles at the upper sides; sheet 2's note 11 lists the
# CFTs' loading "in L/R CFT columns". Ours: each CFT's column at its side, its front and rear stations (LCT-3 / LCT-1,
# their missile stations 3C / 4C) by PB3 / PB4 and PB13 / PB12; the selected weapon's station boxed; in the middle the
# master mode, the selected weapon with its count and its status (RDY with the master arm on, as the F-16's SMS), and
# the gun's rounds and the countermeasures at the foot. A store's push button selects its station. A hung store's
# station shows HUNG in its count's place (the status word: TO p. 1-146; its place on this format inferred).
#
# The selective jettison (TO 1F-15E-1 figs. 1-55 to 1-57; jettison.rs holds its logic): CBT JETT on PB5 (inferred: the
# figure's PB4 is the left CFT's here) and TRNG, the PACS training mode, on PB10 (inferred). The SELECT JETT knob at
# A/A or A/G shows its jettison page instead. CBT JETT and A/G JETTISON put five stations on the top row (wing, CFT,
# centreline, CFT, wing), RACK / STORE / PYLON on PB2 to PB4; A/A JETTISON the CFTs' missiles and the wing pylons.
extends RefCounted

## jettison.rs's pages.
const MAIN := 0
const CBT := 1
const AA_PAGE := 2
const AG_PAGE := 3
## The top row's five stations (PB20 to PB16): the engine indexes whose store names them, and the CFTs' empty names.
const JETT_TOP := [[1], [3, 2], [4], [5, 6], [7]]
const CFT_NAME := {1: "LCFT", 3: "RCFT"}
## RACK / STORE / PYLON by PB, with jettison.rs's level.
const SUSP := {2: [1, "RACK"], 3: [0, "STORE"], 4: [2, "PYLON"]}
## The A/A page's items: push button, engine index (the status and inventory lines), and its place in `aa`.
const AA_MRM := {1: [3, 0], 5: [2, 1], 15: [5, 2], 12: [6, 3]}
const AA_PYLON := {2: ["LEFT", 4], 14: ["RIGHT", 5]}
## The missiles' short names (the TO's "7M").
const SHORT := {"AIM-7M": "7M", "AIM-7F": "7F", "AIM-120": "120"}

## The engine's station indexes under each push button: the top row's (the wing pylons, the centreline), the wing
## pylons' rails at PB1 / PB15, each CFT's front and rear stations at PB3 / PB4 (left) and PB13 / PB12 (right).
const TOP := {20: 1, 18: 4, 16: 7}
const SIDE := {1: 0, 15: 8, 3: 3, 4: 2, 13: 5, 12: 6}
## The CFT columns' headers: their place (MFD px) and name.
const CFT_HEAD := [[Vector2(3.0, 56.0), "LCFT"], [Vector2(112.0, 56.0), "RCFT"]]
## The F-15C's names of its five stations (TO 1F-15A-1's MPCD armament page: L station 2, C station 5, R station 8 and
## the conformal tanks LC and RC): the top row's by push button, and the tanks'.
const F15C_TOP := {20: "L", 18: "C", 16: "R"}
const F15C_CFT := ["LC", "RC"]
## The air-to-air missiles' types (player_weapons.gd AA_TYPES' kinds).
const AAM := [570, 580, 590, 600]
const SIZE := 6.0


func draw(d) -> void:
	var wp: Dictionary = d.cockpit.weapons
	var ink: Color = d.ink()
	if wp.is_empty() or not wp.has("stations"):
		d.legend_pb(18, "STBY")
		return
	var j: Dictionary = d.cockpit.mpd.jett_state(wp.get("jett_facts", PackedInt32Array()))
	match int(j.page):
		CBT:
			_stations_page(d, wp, j, ink)
			return
		AG_PAGE:
			_stations_page(d, wp, j, ink)
			return
		AA_PAGE:
			_aa_page(d, wp, j, ink)
			return
	d.legend_pb(5, "CBT JETT")
	var f15e: bool = d.cockpit.f15e()
	if f15e:
		d.legend_pb(10, "TRNG", bool(j.trng))
	else:
		for pb in F15C_TOP:
			_centred(d, d.pb_centre(pb).x, 27.0, F15C_TOP[pb], ink)
	var sel := int(wp.selected)
	for pb in TOP:
		_top(d, wp, pb, TOP[pb], sel, ink)
	for pb in SIDE:
		_side(d, wp, pb, SIDE[pb], sel)
	for k in 2:
		d.text(CFT_HEAD[k][0], CFT_HEAD[k][1] if f15e else F15C_CFT[k], SIZE, ink)
	var t := int(wp.get("type", 0))
	var mode := "GUN" if sel == 9 else ("A/A" if t in AAM else "A/G")
	_centred(d, 66.0, 50.0, mode, ink)
	if sel >= 0 and sel != 9:
		_centred(d, 66.0, 62.0, "%d %s" % [int(wp.get("total", 0)), String(wp.get("name", ""))], ink)
	_centred(d, 66.0, 74.0, _status(wp), ink)
	_centred(d, 66.0, 104.0, "GUN %d" % int(wp.get("gun", 0)), ink)
	_centred(d, 66.0, 113.0, "CHAFF %d  FLARE %d" % [int(wp.get("chaff", 0)), int(wp.get("flares", 0))], ink)


## CBT JETT (fig. 1-55) and A/G JETTISON (fig. 1-57).
func _stations_page(d, wp: Dictionary, j: Dictionary, ink: Color) -> void:
	var cbt := int(j.page) == CBT
	for k in 5:
		var name := ""
		var n := 0
		var hung: bool = int(wp.get("hung", -1)) in JETT_TOP[k]
		for i in JETT_TOP[k]:
			var st: Dictionary = wp.stations[i] if i < wp.stations.size() else {}
			if int(st.get("count", 0)) > 0:
				name = String(st.name)
				n += int(st.count)
		var boxed := bool(int(j.groups) & (1 << k))
		var x: float = d.pb_centre(20 - k).x
		# Every other one a row lower: names as long as AIM-120 run into the next button's.
		var y := 3.0 + SIZE * 0.8 + SIZE * 2.6 * (k % 2)
		var label: String = CFT_NAME.get(k, "PYLON")
		if n > 0:
			label = "FUEL" if "LB" in name else name
			_centred(d, x, y + SIZE * 1.3, "HUNG" if hung else str(n), ink)
		_centred(d, x, y, label, ink)
		if boxed:
			var w: float = d.text_width(label, SIZE)
			d.box(Rect2(x - w / 2.0 - 1.0, y - SIZE * 0.85, w + 2.0, SIZE * 1.1), ink, d.THIN)
	for pb in SUSP:
		# STORE only with a store aboard (fig. 1-57's note).
		if pb != 3 or bool(j.store):
			d.legend_pb(pb, SUSP[pb][1], int(j.susp) == SUSP[pb][0])
	if not cbt:
		_centred(d, 66.0, 56.0, "A/G JETTISON", ink)
		return
	for k in 2:
		var line := String(j.programs[k])
		var y := 70.0 + 9.0 * k
		_centred(d, 66.0, y, line, ink)
		# With the knob at COMBAT both programs are boxed (p. 1-164).
		if int(j.knob) == 1:
			var w: float = d.text_width(line, SIZE)
			d.box(Rect2(66.0 - w / 2.0 - 1.0, y - SIZE * 0.85, w + 2.0, SIZE * 1.1), ink, d.THIN)
		d.legend_pb(6 + k, str(k + 1), int(j.edit) == k)
	d.legend_pb(10, "ENTER")
	d.legend_pb(5, "CBT JETT", true)


## A/A JETTISON (fig. 1-56): each CFT missile's status over its type by its button, a line between them, and the wing
## pylons; nothing where nothing hangs. One pick at a time.
func _aa_page(d, wp: Dictionary, j: Dictionary, ink: Color) -> void:
	_centred(d, 66.0, 56.0, "A/A JETTISON", ink)
	for pb in AA_MRM:
		var i: int = AA_MRM[pb][0]
		var k: int = AA_MRM[pb][1]
		if not bool(j.aa[k]):
			continue
		var name := String(wp.stations[i].name)
		var at: Vector2 = d.pb_centre(pb)
		var left: bool = pb <= 5
		var x := 34.0 if left else 98.0
		var status := "MRM"
		if not wp.get("ready", true):
			status = "FAIL"
		elif not wp.get("stores_power", true):
			status = "STBY"
		elif wp.get("armed", true) and int(wp.selected) == i:
			status = "RDY"
		_centred(d, x, at.y - 1.0, status, ink)
		_centred(d, x, at.y + SIZE, SHORT.get(name, name), ink)
		d.line(Vector2(3.0 if left else 129.0, at.y), Vector2(x - 10.0 if left else x + 10.0, at.y), ink, d.THIN)
		if int(j.aa_sel) == k:
			var w: float = maxf(d.text_width(status, SIZE), d.text_width(SHORT.get(name, name), SIZE))
			d.box(Rect2(x - w / 2.0 - 1.0, at.y - 1.0 - SIZE * 0.85, w + 2.0, SIZE * 2.3), ink, d.THIN)
	for pb in AA_PYLON:
		var k: int = AA_PYLON[pb][1]
		if bool(j.aa[k]):
			d.legend_pb(pb, AA_PYLON[pb][0] + " PYLON", int(j.aa_sel) == k)


## A top push button's station: its store's name (a tank's FUEL) and under it the count; boxed when selected.
func _top(d, wp: Dictionary, pb: int, i: int, sel: int, ink: Color) -> void:
	var st: Dictionary = wp.stations[i] if i < wp.stations.size() else {}
	if int(st.get("count", 0)) <= 0:
		return
	d.legend_pb(pb, "FUEL" if "LB" in String(st.name) else String(st.name), sel == i)
	var c: Vector2 = d.pb_centre(pb)
	var under := "HUNG" if int(wp.get("hung", -1)) == i else str(int(st.count))
	_centred(d, c.x, 3.0 + SIZE * 0.8 + SIZE * 1.3, under, ink)


## A side push button's station: its store's name, and its count past one; boxed when selected.
func _side(d, wp: Dictionary, pb: int, i: int, sel: int) -> void:
	var st: Dictionary = wp.stations[i] if i < wp.stations.size() else {}
	var n := int(st.get("count", 0))
	if n > 0:
		var after := " HUNG" if int(wp.get("hung", -1)) == i else ("" if n < 2 else " %d" % n)
		d.legend_pb(pb, String(st.name) + after, sel == i)


## RDY / MAL / blank: as the F-16's SMS (f16_mfd.gd _status), the release needing the master arm and a store.
func _status(wp: Dictionary) -> String:
	if not wp.get("ready", true):
		return "MAL"
	if String(wp.get("need_legend", "")) != "":
		return String(wp.need_legend)
	if not wp.get("armed", true) or not wp.get("stores_power", true):
		return ""
	return "RDY" if int(wp.get("total", 0)) > 0 else ""


func _centred(d, x: float, y: float, t: String, col: Color) -> void:
	d.text(Vector2(x - d.text_width(t, SIZE) / 2.0, y), t, SIZE, col)


## A store's push button selects its station.
func press(d, pb: int) -> void:
	var wp: Dictionary = d.cockpit.weapons
	if pb == 10 and not d.cockpit.f15e() and int(d.cockpit.mpd.jett_state(PackedInt32Array()).page) == MAIN:
		return  # no training mode
	if d.cockpit.mpd.jett_press(pb, wp.get("jett_facts", PackedInt32Array())):
		return
	var i: int = TOP.get(pb, SIDE.get(pb, -1))
	if i < 0 or wp.is_empty() or not wp.has("stations") or not d.cockpit.on_station_select.is_valid():
		return
	if i < wp.stations.size() and int(wp.stations[i].count) > 0:
		d.cockpit.on_station_select.call(i)
