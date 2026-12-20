# Ours (docs/f15i.md §4.3; modern-iaf/docs/weapons.md §7.4): the F-15I's TF format on the display frame
# (f15_mpd.gd), 132 x 132 MFD px: the LANTIRN navigation pod's terrain following (nav_pod.gd), as the F-16's TFR
# format (f16_mfd.gd tfr_format): the TF state at the top (OFF / STBY / NOT RDY under TF RDR; MAN TF uncoupled; ATF
# STBY coupled with the gear down; ATF ACTIVE), the E-scope of the terrain ahead with the set clearance under the jet
# (pcd_formats.gd tf_escope), the fly-up's legend with an X over the format for OBSTACLE and G-LIMIT. The F-15E's TF
# format is in the non-public TO 1F-15E-34: the layout is inferred. Push buttons: PB20 the mode (NORM / WX / LPI /
# VLC), PB19 the set clearance, PB18 the ride.
extends RefCounted

const SIZE := 6.0
## The push buttons' pod settings (nav_pod.gd osb; player_weapons.gd mfd_event -40, f16_mfd.gd NAV_EVENT).
const OSBS := {20: "mode", 19: "scp", 18: "ride"}
const NAV_EVENT := -40


func draw(d) -> void:
	var n: Dictionary = d.cockpit.nav
	var ink: Color = d.ink()
	if int(n.get("kind", 0)) != 2:
		_centred(d, 66.0, "NO TFR", ink)
		return
	d.legend_pb(20, String(n.get("mode", "NORM")))
	d.legend_pb(19, "%d" % int(n.get("scp_ft", 1000.0)) if n.get("mode", "") != "VLC" else "VLC")
	d.legend_pb(18, String(n.get("ride", "HARD")))
	# TF RDR at ON with the TFR not working yet (no pod power): NOT RDY (inferred).
	var state: String = ["OFF", "STBY", "NOT RDY"][clampi(int(n.get("tf_rdr", 0)), 0, 2)]
	if n.get("operating", false):
		state = "ATF ACTIVE" if n.get("active", false) else ("ATF STBY" if n.get("adv", false) else "MAN TF")
	_centred(d, 26.0, state, ink)
	if not n.get("man_flyup", true):
		_centred(d, 34.0, "MAN FLYUP OFF", ink)
	d.tf_escope(n, ink, ink)
	var fly := String(n.get("fly_up", ""))
	if fly != "":
		_centred(d, 112.0, fly, ink)
		if fly in ["OBSTACLE", "G-LIMIT"]:
			d.line(Vector2(10, 10), Vector2(122, 122), ink, d.LINE)
			d.line(Vector2(10, 122), Vector2(122, 10), ink, d.LINE)
	d.shown.tf = {"state": state, "fly_up": fly}


func press(d, pb: int) -> void:
	if OSBS.has(pb) and d.cockpit.on_mfd_event.is_valid():
		d.cockpit.on_mfd_event.call(NAV_EVENT, OSBS[pb])


func _centred(d, y: float, t: String, ink: Color) -> void:
	d.text(Vector2(66.0 - d.text_width(t, SIZE) / 2.0, y), t, SIZE, ink)
