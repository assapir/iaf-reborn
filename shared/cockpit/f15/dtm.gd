# Ours (docs/f15i.md §4.2): the F-15I's DTM format on the display frame (f15_mpd.gd), 132 x 132 MFD px. The data
# transfer module's read loads the mission data (sequence points, TACAN, the loading, radar and radio programming; TO
# 1F-15E-1 p. 1-44), its write keeps the flight's data, and the crew clears the central computer's buffer from this
# format after taxi (p. 1-44A note). The format itself is in TO 1F-15E-34-1-1 (not public): the layout is inferred,
# as the Sufa's DTE page (f16_mfd.gd dte): PB1 LOAD (LOAD IN PROG for its time, then LOAD COMPLETE), PB5 CLR the
# buffer (BUFFER CLEAR).
extends RefCounted

const F16Mfd := preload("res://shared/cockpit/f16_mfd.gd")

const SIZE := 6.0

## The load's start (s, the engine clock; -1 none) and the buffer cleared.
var _load_t := -1.0
var _cleared := false


func draw(d) -> void:
	var ink: Color = d.ink()
	d.legend_pb(1, "LOAD", _busy())
	d.legend_pb(5, "CLR")
	_centred(d, 30.0, "DATA TRANSFER", ink)
	if _load_t >= 0.0:
		_centred(d, 62.0, "LOAD IN PROG" if _busy() else "LOAD COMPLETE", ink)
	if _cleared:
		_centred(d, 74.0, "BUFFER CLEAR", ink)
	d.shown.dtm = {"busy": _busy(), "cleared": _cleared}


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _busy() -> bool:
	return _load_t >= 0.0 and _now() - _load_t < F16Mfd.DTE_LOAD_S


func _centred(d, y: float, t: String, ink: Color) -> void:
	d.text(Vector2(66.0 - d.text_width(t, SIZE) / 2.0, y), t, SIZE, ink)


func press(_d, pb: int) -> void:
	if pb == 1 and not _busy():
		_load_t = _now()
	elif pb == 5:
		_cleared = true
