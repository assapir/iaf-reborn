# Ours (docs/f15i.md §4.3): the F-15I's A/G radar format, on a monochrome MPD only (IafMpd FORMATS "mono", TO
# 1F-15E-1: "any format … except the air-to-ground radar format"). The map is the shared real FCR's ground map (radar.rs
# render: the real beam map, its DBS patches as the high resolution map, GMT's movers, SEA's ships, AGR, FZ, SP, CZ,
# STP / TGT; docs/radar.md §9.5) drawn green under the symbols by mfd.gd's own picture code, in the F-16's A-G window
# (the same 132 px display). The layout is inferred (the format is in the non-public TO 1F-15E-34): the mode under
# PB6 in the F-15's names (RBM, HRM; IafRadar.f15_ag_mode), the field of view under PB7, FZ / SP / CZ / STP along the
# top; the fan in NORM, the tracks, the designated point (a diamond), the steerpoint (a triangle), the X-Y cursor and
# the time to it, as the A/A format's ground speed over PB6.
extends RefCounted

const Radar := preload("res://shared/weapons/radar.gd")
const Mfd := preload("res://shared/cockpit/mfd.gd")
const SMALL := 5.0
## The top row's push buttons and the ground map's OSBs they press (radar.rs ag_press: 7 FZ, 8 SP, 9 CZ, 10 STP / TGT).
const TOP := {20: 7, 19: 8, 18: 9, 17: 10}
## PB9 BCN: the beacon mode, the ground map's picture replaced by the beacons' replies (inferred: the mode is in TO
## 1F-15E-34).
var beacon := false


func draw(d) -> void:
	var col: Color = d.ink()
	var r: Dictionary = d.cockpit.radar
	var ag: Dictionary = r.get("real", {}).get("ag", {})
	var mode := int(r.get("mode", 0))
	var nm: float = Mfd.RADAR_RANGES[clampi(int(r.get("idx", 1)), 1, 6) - 1]
	d.shown["ag"] = {"mode": "", "picture": false}
	var pvu: Dictionary = r.get("real", {}).get("apg70", {}).get("pvu", {})
	d.shown["pvu"] = bool(pvu.get("on", false))
	if bool(pvu.get("on", false)):
		_pvu(d, pvu, col)
		return
	if ag.is_empty():
		beacon = false
		d.legend_pb(6, "STBY" if mode == 1 else ("OFF" if mode == 0 else "A/A"))
		return
	var name: String = ClassDB.class_call_static("IafRadar", "f15_ag_mode", String(ag.name), String(ag.fov))
	d.shown.ag = {"mode": name, "picture": d.m._ag_tex != null}
	d.legend_pb(6, name)
	d.legend_pb(7, String(ag.fov))
	d.legend_pb(8, "PVU")
	d.legend_pb(9, "BCN", beacon)
	d.legend_pb(20, "FZ", ag.frozen)
	d.legend_pb(19, "SP", ag.snowplow)
	d.legend_pb(18, "CZ")
	d.legend_pb(17, "TGT" if ag.tgt else "STP")
	d.text(Vector2(20, 120), "G-%d" % roundi(float(d.cockpit.state.get("ground_kt", 0.0))), SMALL, col)
	var scale := "%d" % int(nm)
	d.text(Vector2(119 - d.text_width(scale, SMALL), 18), scale, SMALL, col)
	if not bool(r.get("emit", false)):
		d.text(Vector2(0, 92), "NO RAD", SMALL + 1.0, col, 1, 132.0)
	if ag.name == "AGR":
		var m_agr := float(ag.agr)
		d.text(Vector2(0, 66), "%.1f" % (m_agr / 1852.0) if m_agr >= 0.0 else "---", 7.0, col, 1, 132.0)
		return
	var wps: Array = d.cockpit.nav_waypoints()
	var i: int = d.cockpit.current_waypoint
	var sp = wps[i].world if i >= 0 and i < wps.size() else null
	# The shared A-G symbols (pcd_formats.gd ag_symbols, the F-16 FCR's) in the MPD's one ink; the jet over a frozen
	# map a small cross.
	var own := func(p: Vector2) -> void:
		d.line(p + Vector2(0, -4), p + Vector2(0, 4), col, d.LINE)
		d.line(p + Vector2(-4, -0.5), p + Vector2(4, -0.5), col, d.LINE)
	d.ag_symbols(r, ag, nm, func(_role: String) -> Color: return col, SMALL, sp, own)
	if beacon and not ag.frame.is_empty():
		# The beacons' replies (the UFC's TACAN stations; inferred): two bars each, on the map's frame.
		var on_map := Rect2(12, 12, 108, 106)
		var shown := 0
		for w: Vector2 in d.cockpit.ufc.beacons():
			var p: Vector2 = Mfd.ag_px(ag.frame, Vector3(w.x, w.y, 0.0))
			if on_map.has_point(p):
				for dy in [-1.5, 1.5]:
					d.line(p + Vector2(-3, dy), p + Vector2(3, dy), col, d.LINE)
				shown += 1
		d.shown.ag.beacons = shown


## The A/G PVU display (TO 1F-15E-1 fig. 1-45, pp. 2-25, 2-26; the layout inferred from the figure's header and
## columns): the source's (INS or the MN's) and the radar's ground speed, N/S and E/W side by side, the errors flashing
## until they settle; PB6 PVU (leaves), PB8 MN (the default), PB9 INS pick the source; the TDC's full action (TMS up)
## initiates the INS's update, and accepts the settled one.
func _pvu(d, pvu: Dictionary, col: Color) -> void:
	d.legend_pb(6, "PVU", true)
	d.legend_pb(8, "MN", bool(pvu.mn))
	d.legend_pb(9, "INS", not bool(pvu.mn))
	var src: PackedFloat32Array = pvu.src
	var rad: PackedFloat32Array = pvu.radar
	var head: String = "MN" if pvu.mn else "INS"
	var settled := bool(pvu.settled)
	d.text(Vector2(0, 22), "PVU", 7.0, col, 1, 132.0)
	d.text(Vector2(52, 38), head, SMALL, col)
	d.text(Vector2(90, 38), "RADAR", SMALL, col)
	for i in 3:
		var y := 52.0 + 14.0 * i
		d.text(Vector2(14, y), ["GS", "N/S", "E/W"][i], SMALL, col)
		if settled:
			for c in 2:
				var t := "%.1f" % [src, rad][c][i]
				d.text(Vector2(80.0 + 38.0 * c - d.text_width(t, SMALL), y), t, SMALL, col)
	if settled:
		var err := Vector2(src[1] - rad[1], src[2] - rad[2]).length()
		d.text(Vector2(0, 100), "ERR %.1f KT" % err, SMALL, col, 1, 132.0)
		d.text(Vector2(0, 110), "TDC ACCEPT", SMALL, col, 1, 132.0)
	elif not bool(pvu.started):
		d.text(Vector2(0, 100), "TDC INITIATE", SMALL, col, 1, 132.0)
	elif Time.get_ticks_msec() % 500 < 350:
		d.text(Vector2(0, 100), "WAIT", SMALL, col, 1, 132.0)
	d.text(Vector2(0, 120), "UPD %d" % int(pvu.updates), SMALL, col, 1, 132.0)


## The ground map's picture under the symbols (mfd.gd _draw_ag_picture, green).
func under(d, ci: CanvasItem) -> void:
	var r: Dictionary = d.cockpit.radar
	var ag: Dictionary = r.get("real", {}).get("ag", {})
	var pvu_on := bool(r.get("real", {}).get("apg70", {}).get("pvu", {}).get("on", false))
	if not ag.is_empty() and not pvu_on and not beacon:
		d.m._draw_ag_picture(r, ag, ci)


## PB6 the next A-G mode, PB7 the field of view (NORM → EXP → DBS1 → DBS2), the top row FZ, SP, CZ, STP / TGT.
func press(d, pb: int) -> void:
	var r: Dictionary = d.cockpit.radar
	if r.get("real", {}).get("ag", {}).is_empty():
		return
	var pvu: Dictionary = r.real.get("apg70", {}).get("pvu", {})
	if bool(pvu.get("on", false)):
		var ev = {6: "pvu", 8: "pvu_mn", 9: "pvu_ins"}.get(pb)
		if ev != null:
			d.m._radar_event(Radar.EV_APG70, ev)
		return
	if pb == 8:
		d.m._radar_event(Radar.EV_APG70, "pvu")
	elif pb == 9:
		beacon = not beacon
	elif pb == 6:
		d.m.cycle_radar_mode()
	elif pb == 7:
		d.m._radar_event(0x30)
	elif TOP.has(pb):
		d.m._radar_event(Radar.EV_AG_OSB, TOP[pb])
