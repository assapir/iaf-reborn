# Ours (docs/f15i.md §4.3): the F-15I's TSD, the plan view over the shared picture: the F-35I's TSD drawing
# (pcd_formats.gd tsd: the map's outlines, the compass rose heading-up, the route with the steerpoint, the SAM sites and
# their rings, the data link's tracks (ews.gd, the JTIDS knob) and the radar's, fused by unit) in the display's 132 px,
# in the MPD's green on a monochrome MPD and in colour on the MPCD. The F-15E's TSD is in a section the public TO lacks
# (docs/f15i.md §4): the layout is inferred. The range under PB20 steps 10, 20, 40, 80, 160 NM (the TO's five scales).
extends RefCounted

const RANGES := [10, 20, 40, 80, 160]
const AREA := Rect2(14, 12, 104, 106)

var idx := 2


func draw(d) -> void:
	d.mono = null if d.colour() else d.ink()
	d.tsd(AREA, RANGES[idx])
	# The designated ground point, which the cursor keys move with the TSD commanded (player_weapons.gd).
	var r: Dictionary = d.cockpit.radar
	if bool(r.get("designated", false)) and not d.cockpit.cc_failed:  # no cursor nor target in backup (TO p. 3-28B)
		var place: Array = d.tsd_place(AREA, RANGES[idx])
		var w: Vector3 = r.desig
		var p: Vector2 = d.to_scope(Vector2(w.x, w.y), place[0], place[2])
		if AREA.has_point(p):
			d._diamond(p, d.WHITE)
	d.mono = null
	d.legend_pb(20, "%d" % RANGES[idx])


## PB20 the next range scale, round.
func press(_d, pb: int) -> void:
	if pb == 20:
		idx = (idx + 1) % RANGES.size()
