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


func draw(d) -> void:
	var col: Color = d.ink()
	var r: Dictionary = d.cockpit.radar
	var ag: Dictionary = r.get("real", {}).get("ag", {})
	var mode := int(r.get("mode", 0))
	var nm: float = Mfd.RADAR_RANGES[clampi(int(r.get("idx", 1)), 1, 6) - 1]
	d.shown["ag"] = {"mode": "", "picture": false}
	if ag.is_empty():
		d.legend_pb(6, "STBY" if mode == 1 else ("OFF" if mode == 0 else "A/A"))
		return
	var name: String = ClassDB.class_call_static("IafRadar", "f15_ag_mode", String(ag.name), String(ag.fov))
	d.shown.ag = {"mode": name, "picture": d.m._ag_tex != null}
	d.legend_pb(6, name)
	d.legend_pb(7, String(ag.fov))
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


## The ground map's picture under the symbols (mfd.gd _draw_ag_picture, green).
func under(d, ci: CanvasItem) -> void:
	var r: Dictionary = d.cockpit.radar
	var ag: Dictionary = r.get("real", {}).get("ag", {})
	if not ag.is_empty():
		d.m._draw_ag_picture(r, ag, ci)


## PB6 the next A-G mode, PB7 the field of view (NORM → EXP → DBS1 → DBS2), the top row FZ, SP, CZ, STP / TGT.
func press(d, pb: int) -> void:
	var r: Dictionary = d.cockpit.radar
	if r.get("real", {}).get("ag", {}).is_empty():
		return
	if pb == 6:
		d.m.cycle_radar_mode()
	elif pb == 7:
		d.m._radar_event(0x30)
	elif TOP.has(pb):
		d.m._radar_event(Radar.EV_AG_OSB, TOP[pb])
