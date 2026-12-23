# Telemetry's screens (modern-iaf/docs/telemetry-plan.md §4): on a scratch telemetry folder (IafTelemetry.open), with
# the first-run question forced though this is a test run (Settings.telemetry_force_ask):
# setup's first page asks both questions, Next waits for both answers and stores them; the Hangar's question
# (consent_modal) the same; Settings → General's five rows (Usage data, Crash reports, Show what is sent, Delete my
# data, Privacy) in English and Hebrew; Show what is sent shows the spool's JSON and the install id; Delete my data
# asks, then makes a new id. Each place's Privacy holds the privacy page in the game's language (checked by its URL,
# never pressed: that opens the browser). Nothing is sent: a test run never sends.
#   IAF_DEFAULT_SETTINGS=1 godot --headless --audio-driver Dummy --path modern-iaf \
#     -s ../modern-iaf/tests/test_telemetry.gd --log-file <temp>
extends "res://../tests/godot/base.gd"

const URL_EN := "https://moderniaf.fly/privacy/"
const URL_HE := "https://moderniaf.fly/privacy/he.html"


func run() -> void:
	var s := get_root().get_node("Settings")
	var dir := OS.get_cache_dir().path_join("iaf-test-telemetry-%d" % OS.get_process_id())
	IafTelemetry.open(dir, "dev")
	check(s.telemetry_usage == "" and s.telemetry_crash == "", "a new folder: nothing answered")
	check(not s.telemetry_ask(), "a test run asks nothing")
	s.telemetry_force_ask = true
	check(s.telemetry_ask(), "forced: asked")
	# Setup's first page.
	change_scene_to_file("res://setup/wizard.tscn")
	await frames(5)
	var w: Control = current_scene
	check(w.at() == "consent" and "welcome" in w.ids, "setup: the question first (%s)" % [w.ids])
	check(w.next_button.disabled, "setup: Next waits for the answers")
	(w.consent_box.find_child("usage_send", true, false) as Button).pressed.emit()
	check(w.next_button.disabled and s.telemetry_usage == "send", "setup: one answer stored, Next still waits")
	(w.consent_box.find_child("crash_dont", true, false) as Button).pressed.emit()
	check(not w.next_button.disabled and s.telemetry_crash == "dont", "setup: both answered, Next on")
	check(_privacy(w, "Privacy") == URL_EN, "setup: the Privacy link, English page")
	check(
		w.consent_box.find_child("usage_send", true, false).theme_type_variation == "Primary", "setup: the pick filled"
	)
	w.set_language("he")
	await frames(2)
	check(w.at() == "consent" and w.layout_direction == Control.LAYOUT_DIRECTION_RTL, "setup: Hebrew, mirrored")
	check(_has(w, "לשלוח נתוני שימוש, ללא פרטים אישיים, לשיפור המשחק?"), "setup: the Hebrew question")
	check(_privacy(w, "מדיניות פרטיות") == URL_HE, "setup: the Privacy link, Hebrew page")
	w.set_language("en")
	check(IafTelemetry.id().length() == 36, "a Send made the install id")
	# The front end: the Hangar's question, then the General rows.
	IafTelemetry.set_consent("usage", false)
	change_scene_to_file("res://main.tscn")
	await frames(3)
	var fe: Control = current_scene
	fe.close_modal()
	IafTelemetry.open(dir.path_join("fresh"), "dev")
	fe.consent_modal()
	await frames(1)
	var ok: Button = fe.find_child("ModalOk", true, false)
	check(ok != null and ok.disabled, "hangar: the question, Done waits")
	check(_privacy(fe, "Privacy") == URL_EN, "hangar: the Privacy button")
	for g in ["usage", "crash"]:
		(fe.find_child("Consent_" + g, true, false).find_child("Choice_send", true, false) as Button).pressed.emit()
	check(not ok.disabled and s.telemetry_usage == "send" and s.telemetry_crash == "send", "hangar: both stored")
	ok.pressed.emit()
	await frames(1)
	check(fe.find_child("Modal", true, false) == null, "hangar: Done closes it")
	for lang in ["en", "he"]:
		s.language = lang
		fe.pref_group = "general"
		fe.show_page("prefs")
		await frames(2)
		for k in ["telemetry_usage", "telemetry_crash", "telemetry_screen", "telemetry_delete", "telemetry_privacy"]:
			check(fe.find_child("Pref_" + k, true, false) != null, "%s: General has %s" % [lang, k])
		var row: Control = fe.find_child("Pref_telemetry_privacy", true, false).find_child("Control", true, false)
		check(row.tooltip_text == (URL_HE if lang == "he" else URL_EN), "%s: General's Privacy, its page" % lang)
		fe.show_page("telemetry")
		await frames(1)
		var footer := _privacy(fe, "מדיניות פרטיות" if lang == "he" else "Privacy")
		check(footer == (URL_HE if lang == "he" else URL_EN), "%s: Show what is sent's Privacy" % lang)
		fe.back()
	s.language = "en"
	var usage: Control = fe.find_child("Pref_telemetry_usage", true, false)
	(usage.find_child("Choice_dont", true, false) as Button).pressed.emit()
	check(s.telemetry_usage == "dont", "General: Don't send stored")
	IafTelemetry.record({"t": "crash", "kind": "unclean", "minutes_in": 0})
	var id := IafTelemetry.id()
	fe.show_page("telemetry")
	await frames(2)
	var json: TextEdit = fe.find_child("Json", true, false)
	check(json != null and '"unclean"' in json.text and '"to_send"' in json.text, "Show what is sent: the spool")
	check(_has(fe, id), "Show what is sent: the install id")
	fe.back()
	await frames(1)
	check(fe.page == "prefs", "Show what is sent: Back to Settings")
	fe._act_telemetry_delete()
	await frames(1)
	(fe.find_child("ModalOk", true, false) as Button).pressed.emit()
	check(IafTelemetry.id() != id and IafTelemetry.id().length() == 36, "Delete my data: a new id")
	check('"to_send": []' in IafTelemetry.preview(), "Delete my data: nothing of the old id waits")
	s.telemetry_force_ask = false
	_rm(dir)


## The tooltip (its URL) of node Privacy under `n`, checked to read `text`; "" when missing. Never pressed: that opens
## the browser.
func _privacy(n: Node, text: String) -> String:
	var b := n.find_child("Privacy", true, false) as BaseButton
	return b.tooltip_text if b != null and b.get("text") == text else ""


func _has(n: Node, text: String) -> bool:
	if (n is Label or n is Button) and text in n.text:
		return true
	return n.get_children().any(func(c): return _has(c, text))


func _rm(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		_rm(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
