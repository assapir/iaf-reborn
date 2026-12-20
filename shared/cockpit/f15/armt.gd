# Ours (modern-iaf/docs/weapons.md §10): the F-15I's ARMT format on the display frame (f15_mpd.gd), 132 x 132 MFD px.
# Its layout is inferred from the armament displays TO 1F-15E-1 shows (the real format is in the non-public
# TO 1F-15E-34): figs. 1-55 and 1-57 put the jet's stations on the top row's push buttons, left to right as the pilot
# sits (fig. 1-55: PB20 station 2, PB18 the centreline, PB16 station 8), each its store and count under it ("MK 82 /
# 4", a tank "FUEL / 1"); fig. 1-51 puts the wing pylons' missiles at the upper sides; sheet 2's note 11 lists the
# CFTs' loading "in L/R CFT columns". Ours: each CFT's column at its side, its front and rear stations (LCT-3 / LCT-1,
# their missile stations 3C / 4C) by PB3 / PB4 and PB13 / PB12; the selected weapon's station boxed; in the middle the
# master mode, the selected weapon with its count and its status (RDY with the master arm on, as the F-16's SMS), and
# the gun's rounds and the countermeasures at the foot. A store's push button selects its station.
extends RefCounted

## The engine's station indexes under each push button: the top row's (the wing pylons, the centreline), the wing
## pylons' rails at PB1 / PB15, each CFT's front and rear stations at PB3 / PB4 (left) and PB13 / PB12 (right).
const TOP := {20: 1, 18: 4, 16: 7}
const SIDE := {1: 0, 15: 8, 3: 3, 4: 2, 13: 5, 12: 6}
## The CFT columns' headers: their place (MFD px) and name.
const CFT_HEAD := [[Vector2(3.0, 56.0), "LCFT"], [Vector2(112.0, 56.0), "RCFT"]]
## The air-to-air missiles' types (player_weapons.gd AA_TYPES' kinds).
const AAM := [570, 580, 590, 600]
const SIZE := 6.0


func draw(d) -> void:
	var wp: Dictionary = d.cockpit.weapons
	var ink: Color = d.ink()
	if wp.is_empty() or not wp.has("stations"):
		d.legend_pb(18, "STBY")
		return
	var sel := int(wp.selected)
	for pb in TOP:
		_top(d, wp, pb, TOP[pb], sel, ink)
	for pb in SIDE:
		_side(d, wp, pb, SIDE[pb], sel)
	for h in CFT_HEAD:
		d.text(h[0], h[1], SIZE, ink)
	var t := int(wp.get("type", 0))
	var mode := "GUN" if sel == 9 else ("A/A" if t in AAM else "A/G")
	_centred(d, 66.0, 50.0, mode, ink)
	if sel >= 0 and sel != 9:
		_centred(d, 66.0, 62.0, "%d %s" % [int(wp.get("total", 0)), String(wp.get("name", ""))], ink)
	_centred(d, 66.0, 74.0, _status(wp), ink)
	_centred(d, 66.0, 104.0, "GUN %d" % int(wp.get("gun", 0)), ink)
	_centred(d, 66.0, 113.0, "CHAFF %d  FLARE %d" % [int(wp.get("chaff", 0)), int(wp.get("flares", 0))], ink)


## A top push button's station: its store's name (a tank's FUEL) and under it the count; boxed when selected.
func _top(d, wp: Dictionary, pb: int, i: int, sel: int, ink: Color) -> void:
	var st: Dictionary = wp.stations[i] if i < wp.stations.size() else {}
	if int(st.get("count", 0)) <= 0:
		return
	d.legend_pb(pb, "FUEL" if "LB" in String(st.name) else String(st.name), sel == i)
	var c: Vector2 = d.pb_centre(pb)
	_centred(d, c.x, 3.0 + SIZE * 0.8 + SIZE * 1.3, str(int(st.count)), ink)


## A side push button's station: its store's name, and its count past one; boxed when selected.
func _side(d, wp: Dictionary, pb: int, i: int, sel: int) -> void:
	var st: Dictionary = wp.stations[i] if i < wp.stations.size() else {}
	var n := int(st.get("count", 0))
	if n > 0:
		d.legend_pb(pb, String(st.name) + ("" if n < 2 else " %d" % n), sel == i)


## RDY / MAL / blank: as the F-16's SMS (f16_mfd.gd _status), the release needing the master arm and a store.
func _status(wp: Dictionary) -> String:
	if not wp.get("ready", true):
		return "MAL"
	if String(wp.get("need", "")) != "":
		return "NO " + String(wp.need).to_upper()
	if not wp.get("armed", true) or not wp.get("stores_power", true):
		return ""
	return "RDY" if int(wp.get("total", 0)) > 0 else ""


func _centred(d, x: float, y: float, t: String, col: Color) -> void:
	d.text(Vector2(x - d.text_width(t, SIZE) / 2.0, y), t, SIZE, col)


## A store's push button selects its station.
func press(d, pb: int) -> void:
	var wp: Dictionary = d.cockpit.weapons
	var i: int = TOP.get(pb, SIDE.get(pb, -1))
	if i < 0 or wp.is_empty() or not wp.has("stations") or not d.cockpit.on_station_select.is_valid():
		return
	if i < wp.stations.size() and int(wp.stations[i].count) > 0:
		d.cockpit.on_station_select.call(i)
