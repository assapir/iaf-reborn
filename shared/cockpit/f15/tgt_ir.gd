# Ours (docs/f15i.md §4.3): the F-15I's TGT IR format on the display frame (f15_mpd.gd), 132 x 132 MFD px: the targeting
# pod's picture (the game's view from the pod, white-hot, black-hot or the television: cockpit.eo_video,
# pod_video.gdshader) with its cross, the zoom, WIDE / NARO, the laser and the range. The F-15E's TGT IR format is in
# the non-public TO 1F-15E-34; the Ra'am's pod is the Litening (modern-iaf/docs/research/pods.md P10): the layout is
# inferred. The pod's power and LASER switch are the rear cockpit's (TO 1F-15E-1 FO-7): in the front seat the pod
# comes with the displays and lases on the laser key, as the F-35I's EOTS. Push buttons: PB20 WIDE / NARO, PB19 / PB18
# the zoom in / out, PB16 LSR (boxed while it fires), PB17 WHOT / BHOT / TV (the Litening's pictures,
# IafEo.video_next), PB1 CZ (back on the steerpoint). At the top the track word (AREA, POINT, INR; none on the
# steerpoint), as on the F-16s' TGP.
extends RefCounted

## The picture's place (the 1998 FLIR page's 112 px video rect).
const VIDEO := Rect2(10, 10, 112, 112)
const SIZE := 6.0
## The push buttons' events (player_weapons.gd mfd_event, as the F-35I's TFLIR buttons; f16_mfd.gd TGP_CZ_EVENT).
const EVENTS := {20: 0x20, 19: 0x14, 18: 0x15, 17: -7, 16: 0x6a, 1: -5}


## The pod's video (cockpit.eo_video), in its picture mode.
func under(d, ci: CanvasItem) -> void:
	if d.cockpit.eo_video != null and d.cockpit.eo.get("camera", false):
		ci.draw_texture_rect(d.cockpit.eo_video, VIDEO, false)


func draw(d) -> void:
	var ink: Color = d.ink()
	var eo: Dictionary = d.cockpit.eo
	var f: Dictionary = eo.get("flir", {})
	if not eo.get("camera", false) or f.is_empty():
		_centred(d, 66.0, "NO VIDEO", ink)
		return
	var c := VIDEO.get_center()
	for v in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		d.line(c + v * 3.0, c + v * 12.0, ink, d.LINE)
	d.legend_pb(20, "NARO" if f.spot else "WIDE")
	d.legend_pb(19, "Z+")
	d.legend_pb(18, "Z-")
	d.legend_pb(17, ClassDB.class_call_static("IafEo", "video_legend", int(eo.get("video", 0))))
	d.legend_pb(16, "LSR", bool(f.laser))
	d.legend_pb(1, "CZ")
	var track := String(eo.get("track_mode", ""))
	_centred(d, 26.0, track, ink)
	d.text(Vector2(14.0, 101.0), "Z%d" % int(f.zoom), SIZE, ink)
	d.text(Vector2(14.0, 110.0), "LSR FIRE" if f.laser else "LSR SAFE", SIZE, ink)
	var rt := "%s %s" % ["L" if f.laser else "T", String(f.range)]
	d.text(Vector2(118.0 - d.text_width(rt, SIZE), 110.0), rt, SIZE, ink)
	d.shown.tgt_ir = {"zoom": int(f.zoom), "spot": bool(f.spot), "laser": bool(f.laser), "track": track}


func press(d, pb: int) -> void:
	if EVENTS.has(pb) and d.cockpit.on_mfd_event.is_valid():
		d.cockpit.on_mfd_event.call(EVENTS[pb])


func _centred(d, y: float, t: String, ink: Color) -> void:
	d.text(Vector2(66.0 - d.text_width(t, SIZE) / 2.0, y), t, SIZE, ink)
