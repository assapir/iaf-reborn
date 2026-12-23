# Ours (docs/f15i.md §4.4): the F-15I's HSI format, after TO 1F-15E-1 figs. 1-29, 1-34 and 1-35: the compass card
# heading up round the stationary aircraft, the lubber line, the command heading marker (HDG on PB2, set by PB1 / PB3),
# the course selected (CRS on PB14, set by PB15 / PB13) with its deviation bar, the TACAN's bearing pointer (a
# triangle) and the steerpoint's (a box), the TACAN station and the NAV position symbol at the range scale, the ADF
# symbol while ADF is on, the range scale (RNG on the top row, PB18 down / PB17 up), the TACAN data block lower left
# and the steerpoint's lower right, A/P under the card while the autopilot is coupled to NAV, the steering modes along
# the bottom (TCN, ILST, GT, ILSN, NAV; the one selected boxed).
extends RefCounted

const C := Vector2(66.0, 62.0)
const R := 38.0
const MODES := ["TCN", "ILST", "GT", "ILSN", "NAV"]
const RANGES := [5, 10, 20, 40, 80, 160]

var cmd_hdg := 0.0
var rng := 2


func draw(d) -> void:
	var ink: Color = d.ink()
	var c: Control = d.cockpit
	var mode: int = c.hsi_mode
	var crs: float = c.hsi_crs
	var hdg: float = c.true_deg(c.ahrs_hdg if c.att_ahrs else float(c.state.get("heading", 0.0)))
	# The card: ticks every 5°, longer every 10°, the numbers every 30° (N, E, S, W at the cardinals).
	for deg in range(0, 360, 5):
		var u := Vector2.from_angle(deg_to_rad(deg - hdg - 90.0))
		d.line(C + u * R, C + u * (R - (3.0 if deg % 10 == 0 else 1.5)), ink, d.THIN)
		if deg % 30 == 0:
			var lab: String = {0: "N", 90: "E", 180: "S", 270: "W"}.get(deg, str(deg / 10))
			d.text(C + u * (R - 7.0) + Vector2(-d.text_width(lab, 4.5) / 2.0, 1.6), lab, 4.5, ink)
	d.line(C + Vector2(0, -R - 4.0), C + Vector2(0, -R + 1.0), ink, d.BOLD)  # the lubber line
	# The stationary aircraft.
	d.line(C + Vector2(0, -4), C + Vector2(0, 4), ink, d.BOLD)
	d.line(C + Vector2(-3.5, -0.5), C + Vector2(3.5, -0.5), ink, d.BOLD)
	d.line(C + Vector2(-1.5, 3.5), C + Vector2(1.5, 3.5), ink, d.LINE)
	# The command heading marker on the card.
	var hu := Vector2.from_angle(deg_to_rad(cmd_hdg - hdg - 90.0))
	d.poly(
		PackedVector2Array(
			[C + hu * R, C + hu * (R + 3.0) + hu.orthogonal() * 2.0, C + hu * (R + 3.0) - hu.orthogonal() * 2.0]
		),
		ink,
		d.LINE,
		true
	)
	# The course arrow and its deviation bar (the steerpoint's or the TACAN's bearing against the course, 1.2 px a degree
	# to 10°; inferred scale: the TO shows none).
	var cu := Vector2.from_angle(deg_to_rad(crs - hdg - 90.0))
	# The jet's navigation for IafUfc once a draw: the TACAN (TCN, ILST) or the steerpoint (ILSN, NAV, GT) the target.
	var nav: Dictionary = c.ufc_nav() if c.ufc != null else {}
	var tcn: Dictionary = c.ufc.tacan(nav) if c.ufc != null else {}
	var stp := _steer(d)
	var target := tcn if mode <= 1 else stp
	d.line(C - cu * (R - 4.0), C - cu * 14.0, ink, d.LINE)
	d.line(C + cu * 14.0, C + cu * (R - 4.0), ink, d.LINE)
	d.poly(
		PackedVector2Array(
			[C + cu * (R - 4.0), C + cu * (R - 8.0) + cu.orthogonal() * 2.0, C + cu * (R - 8.0) - cu.orthogonal() * 2.0]
		),
		ink,
		d.LINE,
		true
	)
	var ils: bool = mode in [1, 3] and c.state.has("ils")  # ILST / ILSN: the CDI on the localizer
	if ils:
		var off2 := cu.orthogonal() * clampf(float(c.state.ils.x) / 1.25, -2.0, 2.0) * 6.0
		d.line(C + off2 - cu * 12.0, C + off2 + cu * 12.0, ink, d.BOLD)
		for k in [-2, -1, 1, 2]:
			d.circle(C + cu.orthogonal() * k * 6.0, 0.9, ink, d.THIN)
	if not target.is_empty() and not ils:
		var dev := clampf(wrapf(float(target.bearing) - crs, -180.0, 180.0), -10.0, 10.0) * 1.2
		var off := cu.orthogonal() * dev
		d.line(C + off - cu * 12.0, C + off + cu * 12.0, ink, d.BOLD)
	# The bearing pointers across the card's rim (fig. 1-34): the TACAN's a triangle pointing in, the NAV (INS) one's
	# to the steerpoint a small box, each shown while its source has a bearing.
	if not tcn.is_empty():
		var tu := Vector2.from_angle(deg_to_rad(float(tcn.bearing) - hdg - 90.0))
		var tn := tu.orthogonal() * 2.2
		d.poly(
			PackedVector2Array([C + tu * (R - 4.0), C + tu * (R + 2.0) + tn, C + tu * (R + 2.0) - tn]),
			ink,
			d.LINE,
			true
		)
	# The TACAN station (a small triangle) and the steerpoint (the NAV position symbol, a dot) where they lie at the
	# range scale (RNG: the card's radius), shown inside the card.
	for p in [[tcn, true], [stp, false]]:
		var t: Dictionary = p[0]
		# (none for a TACAN without range: REC)
		if t.is_empty() or float(t.range_m) <= 0.0 or float(t.range_m) / 1852.0 >= RANGES[rng] * 0.95:
			continue
		var pu := Vector2.from_angle(deg_to_rad(float(t.bearing) - hdg - 90.0))
		var at: Vector2 = C + pu * float(t.range_m) / 1852.0 / RANGES[rng] * R
		if p[1]:
			d.poly(
				PackedVector2Array([at + Vector2(-1.6, -1.2), at + Vector2(1.6, -1.2), at + Vector2(0, 1.4)]),
				ink,
				d.LINE,
				true
			)
		else:
			d.circle(at, 0.9, ink, d.LINE)
	if not stp.is_empty():
		var su := Vector2.from_angle(deg_to_rad(float(stp.bearing) - hdg - 90.0))
		var sn := su.orthogonal() * 1.3
		var a0 := C + su * (R - 3.5)
		var a1 := C + su * (R + 2.0)
		d.poly(PackedVector2Array([a0 + sn, a1 + sn, a1 - sn, a0 - sn]), ink, d.LINE, true)
	# The ADF symbol (fig. 1-34, "displayed if ADF is on"): a small lollypop on the card's rim at the bearing of the
	# UHF 1 transmitter (IafUfc.adf; none with ADF off or nothing in reach): a stem across the ticks, a ring outside.
	var adf: Dictionary = c.ufc.adf(nav) if c.ufc != null else {}
	if not adf.is_empty():
		var au := Vector2.from_angle(deg_to_rad(float(adf.bearing) - hdg - 90.0))
		d.line(C + au * (R - 4.0), C + au * R, ink, d.LINE)
		d.circle(C + au * (R + 1.2), 1.2, ink, d.LINE)
	# The legends.
	d.legend_pb(2, "HDG")
	d.text(Vector2(3.0, 36.0), "%03d" % int(posmod(roundi(cmd_hdg), 360)), 4.5, ink)
	d.legend_pb(1, "▲")
	d.legend_pb(3, "▼")
	d.legend_pb(14, "CRS")
	d.text(Vector2(118.0, 74.0), "%03d" % int(posmod(roundi(crs), 360)), 4.5, ink)
	d.legend_pb(15, "▲")
	d.legend_pb(13, "▼")
	d.legend_pb(18, "▼ RNG")
	d.legend_pb(17, "▲ %d" % RANGES[rng])
	for i in MODES.size():
		d.legend_pb(6 + i, MODES[i], i == mode)
	if int(c.state.get("ap_mode", 0)) == 2:  # fig. 1-34: "A/P shown here if selected"
		d.text(Vector2(66.0 - d.text_width("A/P", 4.5) / 2.0, 104.0), "A/P", 4.5, ink)
	# Ours: the INS alignment's titling as the HUD's window 16 (cockpit.gd ins15; TO p. 1-126 shows it on the HUD and
	# the PVU display), under the card between the data blocks.
	var title := String(c.ins15.get("title", ""))
	if title != "":
		d.text(Vector2(66.0 - d.text_width(title, 4.5) / 2.0, 110.0), title, 4.5, ink)
	# The data blocks: the TACAN's lower left, the steerpoint's lower right (fig. 1-29: "TCN 105X / 305 / 16.0 /
	# 0:02:20", "STR 14B / 105 / 12.0 / 0:01:48"). With the MPD cautions on this display they take that space: fig. 1-11
	# draws the HSI with the cautions and without the data blocks (inferred; the text gives no rule).
	if not Array(d.st().get("cautions", [])).is_empty():
		return
	if not tcn.is_empty():
		_block(d, Vector2(4.0, 106.0), "TCN %s" % String(tcn.name).left(6), tcn.bearing, float(tcn.range_m), ink)
	if not stp.is_empty():
		_block(d, Vector2(94.0, 106.0), "STR %d" % stp.number, stp.bearing, float(stp.range_m), ink)


func _block(d, at: Vector2, title: String, brg: float, range_m: float, ink: Color) -> void:
	var gs := maxf(float(d.cockpit.state.get("ground_kt", 0.0)), 1.0)
	var nm := range_m / 1852.0
	var t := int(nm / gs * 3600.0)
	d.text(at, title, 4.2, ink)
	if range_m <= 0.0:  # a TACAN at REC: its bearing only
		d.text(at + Vector2(0, 5.0), "%03d" % posmod(roundi(brg), 360), 4.2, ink)
		return
	d.text(at + Vector2(0, 5.0), "%03d / %.1f" % [posmod(roundi(brg), 360), nm], 4.2, ink)
	d.text(at + Vector2(0, 10.0), "%02d:%02d:%02d" % [t / 3600, t / 60 % 60, t % 60], 4.2, ink)


## The selected steerpoint: {number, bearing (true), range_m}; {} none.
func _steer(d) -> Dictionary:
	var c: Control = d.cockpit
	var r: Array = c.steer_points() if c.ins_nav() else []  # as the HUD: no steerpoint before the INS navigates
	var i: int = c.steer_index()
	if i < 0 or i >= r.size():
		return {}
	var w: Dictionary = r[i]
	var v: Vector2 = w.world - c.state.world
	return {
		"number": int(w.get("number", i + 1)), "bearing": c.true_deg(rad_to_deg(atan2(v.x, v.y))), "range_m": v.length()
	}


func press(d, pb: int) -> void:
	match pb:
		1, 3:
			cmd_hdg = fposmod(cmd_hdg + (1.0 if pb == 1 else -1.0), 360.0)
		15, 13:
			d.cockpit.hsi_crs = fposmod(d.cockpit.hsi_crs + (1.0 if pb == 15 else -1.0), 360.0)
		17, 18:
			rng = clampi(rng + (1 if pb == 17 else -1), 0, RANGES.size() - 1)
		6, 7, 8, 9, 10:
			d.cockpit.hsi_mode = pb - 6
