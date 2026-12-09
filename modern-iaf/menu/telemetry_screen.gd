# Settings → General → Show what is sent (modern-iaf/docs/telemetry-plan.md §4.3): the data waiting to be sent, as
# indented JSON, exactly as the sender makes it (IafTelemetry.preview, one Rust function for both), with the last batch
# sent and its day, and the install id. In the Settings' frame, as the Keys screen.
extends RefCounted


static func page(fe: Control) -> void:
	var first = "hangar" if fe.flight == null else [fe.s("paused"), "pause"]
	fe._header([first, "preferences", "general", "telemetry_screen"])
	var f: Dictionary = fe.settings_frame(fe.s("telemetry_screen"), fe.s("telemetry_screen_sub"))
	# No section list here: the JSON takes the screen's full content width, under the title.
	f.nav.hide()
	var scroll := ScrollContainer.new()
	scroll.name = "Sent"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.h.add_child(scroll)
	var v: VBoxContainer = fe._vbox(fe._margin(scroll, 0, 0), 18)
	v.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var id := IafTelemetry.id()
	if id != "":
		var l: Label = fe._label(v, fe.s("telemetry_id") % id, "Row")
		l.name = "Id"
		l.text_direction = Control.TEXT_DIRECTION_LTR if not fe.he() else Control.TEXT_DIRECTION_RTL
	var text := IafTelemetry.preview()
	var preview = JSON.parse_string(text)
	var pending: Array = preview.get("to_send", []) if preview is Dictionary else []
	if pending.is_empty():
		fe._text(v, fe.s("telemetry_nothing"), "Muted")
	# The JSON itself, left to right in either language, selectable to copy.
	var json := TextEdit.new()
	json.name = "Json"
	json.text = text
	json.editable = false
	json.text_direction = Control.TEXT_DIRECTION_LTR
	json.layout_direction = Control.LAYOUT_DIRECTION_LTR
	json.size_flags_vertical = Control.SIZE_EXPAND_FILL
	json.custom_minimum_size.y = 640
	v.add_child(json)
	fe._focus = json
	fe._footer("", [fe.privacy_button(), fe.back_button()])
