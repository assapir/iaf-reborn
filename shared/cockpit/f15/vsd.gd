# Ours (docs/real-mfd.md "VSD", modern-iaf/docs/research/f15baz.md §11.1): the F-15C Baz's radar scope, the vertical
# situation display: a monochrome tube wider than high, without push buttons, its radar worked from the radar panel
# and the HOTAS. The picture is the F-15I's A/A radar format's (aa_rdr.gd: the B-scope and the F-15's symbols) over
# the whole glass, without that display's legends. The mode's name is in the middle of the foot (inferred: real-
# mfd.md's window 3).
extends "res://shared/cockpit/f15/aa_rdr.gd"


func draw(d) -> void:
	scope = Rect2(9.0, 7.0, 114.0, d.page_h - 23.0)
	super(d)


func _mode(d, legend: String) -> void:
	d.text(Vector2(66.0 - d.text_width(legend, SMALL) / 2.0, scope.end.y + 9.0), legend, SMALL, d.ink())
