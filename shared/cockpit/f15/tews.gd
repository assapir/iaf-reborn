# Ours (docs/f15i.md §4.3, modern-iaf/docs/ews.md §2, §3): the F-15I's threat display on the display frame (f15_mpd.gd),
# under the menus' TEWS legend (the F-15E's; mpd.rs FORMATS), 132 x 132 MFD px: the shared threat display (the F-35I's
# TWD drawing, pcd_formats.gd twd: each threat at its bearing on the ring of its lethality, its class, the top one in a
# diamond, a lock boxed, a launch in a flashing circle) and the MAW's warnings (an M at the missile's bearing, its class
# and seconds to impact), in the MPD's green on a monochrome MPD and in colour on the MPCD. The CMDS's state at the foot
# (its mode and program, the chaff and flares left): the Ra'am's dispenser panel is the rear cockpit's (TO 1F-15E-1
# p. 2-12), so the front seat sees it here (inferred). The Elisra suite's own display is open (docs/f15i.md §5): the
# layout is inferred. Push buttons: PB20 PRI / OPEN, PB18 UNK (the unknown emitters shown, boxed while on).
extends RefCounted

const AREA := Rect2(10, 14, 112, 100)
const SIZE := 6.0


func draw(d) -> void:
	var ews: Dictionary = d.cockpit.ews
	d.mono = null if d.colour() else d.ink()
	d.twd(AREA)
	d.mono = null
	var twd: Dictionary = ews.get("twd", {})
	d.legend_pb(20, "OPEN" if twd.get("open", false) else "PRI")
	d.legend_pb(18, "UNK", bool(twd.get("unknowns", false)))
	var c: Dictionary = ews.get("cmds", {})
	var ded: Dictionary = ews.get("ded", {})
	if not c.is_empty():
		var t := (
			"%s P%d  CH %d  FL %d"
			% [
				String(c.get("mode_name", "")),
				int(c.get("program", 1)),
				int(ded.get("chaff", 0)),
				int(ded.get("flares", 0))
			]
		)
		d.text(Vector2(66.0 - d.text_width(t, SIZE) / 2.0, 120.0), t, SIZE, d.ink())


func press(d, pb: int) -> void:
	if pb in [20, 18]:
		_twd(d, 1 if pb == 20 else 2)


## The threat warning's TWP key `b` (ews.gd twd_button: 1 MODE, 2 UNKNOWN), as its keys' command 264 does.
func _twd(d, b: int) -> void:
	var w = d.cockpit.on_mfd_event.get_object() if d.cockpit.on_mfd_event.is_valid() else null  # player_weapons.gd
	if w != null and w.ews != null:
		w.ews.twd_button(b)
