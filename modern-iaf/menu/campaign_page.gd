# Modern IAF's campaign screens (modern-iaf/docs/campaign-plan.md §11, Approvals A165 and A168): the Campaign screen
# (the Missions screen's Campaign card opens it: a card per campaign with the campaign's panel under them), the day
# (its ATO: the packages and their flights, the side panel on the focused flight, Briefing and Fly on the picked one)
# and the day's results. The war and every rule are IafCampaign's (crates/iaf-campaign); these screens draw what it
# answers. A flight flies through one hook (mission_for): the prologue's mission file, or the picked flight's mission
# the campaign writes from the war (IafCampaign.mission, campaign-plan.md §9.3); the flight's end resolves the day
# (flight/campaign_day.gd) and its return opens the debrief, then the day's results (returned).
extends RefCounted

const Look := preload("res://menu/look.gd")
const BriefingPage := preload("res://menu/briefing_page.gd")
const GOALS := ["air_defence", "launchers", "command", "production"]
const STOCKS := ["arrow", "davids_sling", "iron_dome"]
## The Campaign screen's columns (the Missions screen's four): a card per record from the first, the rest left clear.
const COLUMNS := 4

## The campaign open (its record id).
static var id := "epic_fury"
## The flight the briefing opened for: "prologue" or "day" (flying: Settings.campaign_flight).
static var pending := ""
## The day's row to focus after a pick (the flight's index).
static var focus_i := -1
## The flight whose mission could not be written (IafCampaign.mission: its error logged), -1 none.
static var no_mission_i := -1


static func _db() -> String:
	return Settings.records_db()


## The converted terrain folder the map rule looks in (IafCampaign: <id>/meta.json); a test's or a picture's own
## folder when `terrain_dir` is set (the map missing on a machine that has it).
static var terrain_dir := ""


static func _terrain() -> String:
	return terrain_dir if terrain_dir != "" else Settings.converted("terrain/israel").get_base_dir()


static func _json(t: String):
	return JSON.parse_string(t) if t != "" else null


static func campaigns() -> Array:
	var v = _json(IafCampaign.campaigns(_db(), Settings.pilot(), _terrain()))
	return v if v is Array else []


static func card_of(cid: String) -> Dictionary:
	for c in campaigns():
		if c.id == cid:
			return c
	return {}


## The campaign's title in the screen's language.
static func title(fe: Control) -> String:
	return fe.tr_label(card_of(id).get("title", {}))


## A Hebrew day in running text as its ordinal word (the user, 6 Dec 2026: "נראה ביום השלישי"); English the number.
static func day_word(fe: Control, n: int) -> String:
	var ords: Array = fe.strings.get("day_ordinals", [])
	return str(ords[n - 1]) if fe.he() and n >= 1 and n <= ords.size() else str(n)


## `n` as a word up to ten ("num_words"), else its digits.
static func num_word(fe: Control, n: int) -> String:
	var w: Array = fe.strings.get("num_words", [])
	return str(w[n]) if n >= 0 and n < w.size() else str(n)


static func hhmm(m) -> String:
	return "%02d:%02d" % [int(m) / 60, int(m) % 60] if m != null else ""


static func pct(x: float) -> String:
	return "%d%%" % roundi(x * 100.0)


## A jet's name on the day ("F-16I Sufa"): the Hangar's name, else the record's code.
static func jet_name(fe: Control, unit: String, code: String) -> String:
	for j in fe.JETS:
		if j.unit == unit:
			return fe.full_name(j)
	return code


static func callsign(fe: Control, day: Dictionary, f: Dictionary) -> String:
	return "%s %d" % [fe.tr_label(day.callsigns.get(f.kind, {})), int(f.n)]


# --- the hook: a flight's mission ------------------------------------------------------------------------------------


## The mission a flight flies: the prologue's mission file `name`, else ("") the day's picked flight's mission, which
## the campaign writes from the war and compiles into Settings.campaign_dir() (IafCampaign.mission, campaign-plan.md
## §9.3); {} when it cannot be written.
static func mission_for(fe: Control, name: String) -> Dictionary:
	if name != "":
		return fe.mission_by_name(name)
	var data: String = Settings.disk_path("res://data")
	var path: String = IafCampaign.mission(_db(), Settings.pilot(), id, data, _terrain(), Settings.campaign_dir())
	return fe.mission_by_name(Settings.CAMPAIGN_DAY) if path != "" else {}


## The day's mission for the logbook (front_end mission_by_id): every day flies one menu id, so its title is the
## campaign's.
static func day_mission(fe: Control) -> Dictionary:
	var m: Dictionary = fe.mission_by_name(Settings.CAMPAIGN_DAY)
	var c := card_of(str(m.get("campaign", {}).get("id", id)))
	if not m.is_empty() and c.has("title"):
		m.title = c.title
	return m


## Opens the briefing of flight `what` ("prologue", "day") in mission `m`, its jet picked; `fly`: flies at once.
static func brief(fe: Control, m: Dictionary, what: String, fly := false) -> void:
	if m.is_empty():
		return
	var j: Dictionary = fe.jet_of(m)
	if not j.is_empty() and j.unit != Settings.sim_jet:
		fe._pick_jet_quiet(j)
	pending = what
	fe.section = "campaign"
	fe.missions = [m]
	fe.mission_i = 0
	if fly:
		fe.fly_mission(m)
	else:
		fe.show_page("mission")


## Fly from a campaign briefing (front_end fly_mission): the flight is the campaign's until it returns.
static func flying() -> void:
	Settings.campaign_flight = {"id": id, "what": pending}


## A campaign flight came back (front_end _ready): the prologue flown to its end (its sortie logged: landed or lost,
## raid.gd) marks day 1 next and opens its debrief, whose Back opens the Campaign screen; a day's flight flown to its
## end (campaign_day.gd resolved the day and logged the sortie) opens its debrief, whose Back opens the day's results.
## A flight left from the pause menu is not flown (campaign-plan.md §7.4): the Campaign screen, or the day, still open.
## False when the last flight was not the campaign's.
static func returned(fe: Control) -> bool:
	var cf: Dictionary = Settings.campaign_flight
	if cf.is_empty():
		return false
	Settings.campaign_flight = {}
	id = str(cf.get("id", id))
	if cf.get("what") == "prologue":
		var sortie := Settings.flown_sortie
		Settings.flown_sortie = 0
		if sortie > 0:
			IafCampaign.prologue_flown(_db(), Settings.pilot(), id)
			if fe.open_debrief(sortie):
				return true
		fe.show_page("campaign")
	else:
		var sortie := Settings.flown_sortie
		Settings.flown_sortie = 0
		if sortie > 0 and fe.open_debrief(sortie):
			return true
		fe.show_page("campaign_results" if sortie > 0 else "campaign_day")
	return true


# --- the Campaign screen (§11.1) -------------------------------------------------------------------------------------


static func page(fe: Control) -> void:
	var j: Dictionary = fe.jet()
	fe._header(["hangar", fe.full_name(j), "missions", "sec_campaign"])
	var v: VBoxContainer = fe._vbox(fe._body(96, 112, 130), 32)
	fe._title(v, fe.s("sec_campaign"), fe.s("cmp_sub"))
	var row: HBoxContainer = fe._hbox(v, 28)
	row.name = "Campaigns"
	var cards: Array = campaigns()
	var focus: Button = null
	var cur := {}
	for i in cards.size():
		var c: Dictionary = cards[i]
		var st = c.get("state")
		var on: bool = bool(c.get("content", false))
		var foot := ""
		var progress := []
		if on and st is Dictionary:
			if st.status == "in_progress":
				foot = fe.s("cmp_day_of") % [int(st.day), int(c.days)]
				progress = [int(st.day) - 1, int(c.days)]
			else:
				foot = fe.s("cmp_" + str(st.status))
		var b: Button = fe._section_card(row, i + 1, fe.tr_label(c.get("title", {})), progress, foot)
		b.name = "Campaign_" + str(c.id)
		b.custom_minimum_size.y = 300
		var cv: VBoxContainer = b.get_child(0).get_child(0)
		var kind: String = fe.s("cmp_type_" + str(c.get("type", ""))) if c.has("type") else ""
		if c.get("theatre") is Dictionary:
			kind = "%s · %s" % [fe.tr_label(c.theatre), kind]
		if kind != "":
			var l: Label = fe._label(cv, kind, "Small")
			l.name = "Theatre"
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cv.move_child(l, 2)
		if not on:
			# Not built: greyed, "Coming soon", no click and no focus (the Missions screen's pattern).
			fe._chip(fe._hbox(cv, 0), fe.s("coming_soon"), false).name = "ComingSoon"
			b.disabled = true
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))
			b.modulate = Color(1, 1, 1, 0.6)
			continue
		if not c.map_missing.is_empty() and not (st is Dictionary and st.status != "in_progress"):
			var chip: Label = fe._chip(fe._hbox(cv, 0), fe.s("cmp_map_needed"), false)
			chip.name = "MapNeeded"
			chip.add_theme_color_override("font_color", Look.AMBER)
			chip.add_theme_stylebox_override("normal", Look.box(Color(0, 0, 0, 0), Look.AMBER, 1, 18, Vector2(16, 3)))
		b.pressed.connect(_primary.bind(fe, c))
		if c.id == id or focus == null:
			focus = b
			cur = c
	for i in range(cards.size(), COLUMNS):
		var clear := Control.new()  # keeps the cards at a column's width
		clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(clear)
	if cur.is_empty():
		var back: Button = fe.back_button()
		fe._footer("", [], false, [back])
		fe._focus = back
		return
	id = cur.id
	_panel(fe, v, cur)
	var actions := _actions(fe, cur)
	var back: Button = fe.back_button()
	fe._footer("", actions, false, [back])
	fe._chain([focus] + actions + [back])
	fe._focus = focus


## The campaign's panel under the cards: the day and the date (not started: its length) with the description; the
## goals and the losses (§11.1), or the map's one line when the map is missing (§11.7).
static func _panel(fe: Control, v: VBoxContainer, c: Dictionary) -> void:
	var panel := PanelContainer.new()
	panel.name = "CampaignPanel"
	panel.add_theme_stylebox_override("panel", Look.box(Look.PANEL, Look.LINE, 1, 6, Vector2(32, 30)))
	panel.custom_minimum_size.y = 330
	v.add_child(panel)
	var cols: HBoxContainer = fe._hbox(panel, 56)
	var st = c.get("state")
	var started: bool = st is Dictionary
	var a: VBoxContainer = fe._vbox(cols, 10)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.size_flags_stretch_ratio = 1.5
	if started:
		BriefingPage._heading(fe, a, fe.s("cmp_day_date") % [int(st.day), fe.day_text(str(st.date), true)])
		var stat: String = fe.s("cmp_day_of") % [int(st.day), int(c.days)]
		if st.status != "in_progress":
			stat = fe.s("cmp_" + str(st.status))
		fe._label(a, stat, "Stat").name = "PanelStat"
	else:
		BriefingPage._heading(fe, a, fe.s("cmp_not_started"))
		fe._label(a, fe.s("cmp_days") % int(c.days), "Stat").name = "PanelStat"
	var d: Label = fe._text(a, fe.tr_label(c.get("description", {})), "Muted")
	d.name = "Description"
	var missing: bool = not c.map_missing.is_empty()
	if missing and (not started or st.status == "in_progress"):
		a.size_flags_stretch_ratio = 1.0  # the mock's two halves
		var m: VBoxContainer = fe._vbox(cols, 10)
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		BriefingPage._heading(fe, m, fe.s("cmp_map"))
		var key := "cmp_map_note" if not started or not bool(st.prologue_flown) else "cmp_refuse_map"
		var note: Label = fe._text(m, fe.s(key) % title(fe), "")
		note.name = "MapNote"
		note.add_theme_color_override("font_color", Look.AMBER)
		return
	if not started:
		return
	var g: VBoxContainer = fe._vbox(cols, 15)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	BriefingPage._heading(fe, g, fe.s("cmp_goals"))
	var shares := {}
	for x in st.goals:
		shares[x.set] = float(x.share)
	for k in GOALS:
		_bar_row(fe, g, fe.s("goal_" + k), shares.get(k, 0.0), Look.ACCENT, 190).name = "Goal_" + k
	var l: VBoxContainer = fe._vbox(cols, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	BriefingPage._heading(fe, l, fe.s("cmp_losses"))
	fe._spacer_px(l, 8)
	_loss_row(fe, l, fe.s("cmp_jets_lost"), int(st.jets_lost))
	_loss_row(fe, l, fe.s("cmp_aircrew"), int(st.aircrew_missing))
	fe._spacer_px(l, 18)
	_bar_row(fe, l, fe.s("cmp_home"), float(st.home_front), Look.AMBER, 190).name = "HomeFront"


## The footer's buttons at the inline end for campaign `c` (§11.1, §11.7): Start over (a war in progress or ended),
## Open Setup (the map missing), and the primary: Start (the prologue) or Continue: Day N.
static func _actions(fe: Control, c: Dictionary) -> Array:
	var st = c.get("state")
	var started: bool = st is Dictionary
	var out := []
	if started:
		var again: Button = fe._action(fe.s("cmp_start_over"), "Secondary", _start_over.bind(fe, c))
		again.name = "StartOver"
		out.append(again)
		if st.status != "in_progress":
			return out
	var missing: bool = not c.map_missing.is_empty()
	if missing:
		var setup: Button = fe._action(fe.s("cmp_open_setup"), "Secondary", _open_setup.bind(fe, c))
		setup.name = "OpenSetup"
		out.append(setup)
	var go_on: bool = started and bool(st.prologue_flown)
	var t: String = fe.s("cmp_continue") % int(st.day) if go_on else fe.s("fc_start")
	var go: Button = fe._action(t, "Primary", _primary.bind(fe, c))
	go.name = "Continue"
	# The map rule (§11.7): a day needs the map; the prologue flies without it.
	go.disabled = go_on and missing
	out.append(go)
	return out


## The card's Enter and the footer's primary: the prologue's briefing (a new war first), else the day.
static func _primary(fe: Control, c: Dictionary) -> void:
	id = c.id
	var st = c.get("state")
	if st is Dictionary and st.status != "in_progress":
		return
	if not st is Dictionary:
		IafCampaign.start(_db(), Settings.pilot(), id)
	elif bool(st.prologue_flown):
		if c.map_missing.is_empty():
			focus_i = -1
			fe.show_page("campaign_day")
		return
	# The prologue: the F-35I's four-ship from Nevatim (campaign-plan.md §1, "F-35I, Nevatim scramble").
	brief(fe, mission_for(fe, str(c.get("prologue", ""))), "prologue")


## Start over (§11.1): asks first when a war is in progress (the Reset log modal), then deletes it.
static func _start_over(fe: Control, c: Dictionary) -> void:
	var st: Dictionary = c.state
	var go := func():
		IafCampaign.forget(_db(), Settings.pilot(), str(c.id))
		fe.show_page("campaign")
	if st.status != "in_progress":
		go.call()
		return
	fe.modal(
		fe.s("cmp_start_over_q"),
		fe.s("cmp_start_over_text") % [fe.tr_label(c.title), int(st.day)],
		fe.s("cmp_start_over"),
		go
	)


## Open Setup (§11.7): the setup wizard with the rows of campaign `c`'s missing maps ticked.
static func _open_setup(fe: Control, c: Dictionary) -> void:
	var assets := Settings.assets_dir()
	var ex := Array(IafSetup.sim_excluded(assets))
	for t in c.map_missing:
		ex.erase("sim-terrain-" + str(t))
	IafSetup.sim_save_excluded(assets, PackedStringArray(ex))
	fe.get_tree().change_scene_to_file("res://setup/wizard.tscn")


## A label, a bar of `share` (0..1) in `color` and its percent, one row; the label `w` px wide.
static func _bar_row(fe: Control, parent: Control, label: String, share: float, color: Color, w: int) -> HBoxContainer:
	var h: HBoxContainer = fe._hbox(parent, 14)
	var k: Label = fe._label(h, label, "")
	k.custom_minimum_size.x = w
	k.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	k.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 8
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = clampf(share, 0.0, 1.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", Look.box(color, color, 0, 4, Vector2.ZERO))
	h.add_child(bar)
	var p: Label = fe._label(h, pct(share), "Small")
	p.custom_minimum_size.x = 58
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return h


## A loss count, its row ruled under (§11.1).
static func _loss_row(fe: Control, parent: Control, label: String, n: int) -> void:
	var h: HBoxContainer = fe._hbox(parent, 10)
	h.custom_minimum_size.y = 48
	fe._label(h, label, "").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fe._spacer(h)
	var v: Label = fe._label(h, str(n), "Strong")
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fe._rule(parent, Look.LINE)


# --- the day (§11.2, §11.3) ------------------------------------------------------------------------------------------


static func _day_crumbs(fe: Control, last: String) -> Array:
	return [
		"hangar",
		[fe.full_name(fe.jet()), "missions"],
		[fe.s("sec_campaign"), "campaign"],
		[title(fe), "campaign"],
		last
	]


## The pilot's initials, the top bar's avatar at `px` (§11.3: the player's flight's mark).
static func _me(fe: Control, parent: Control, px: int) -> void:
	var av := PanelContainer.new()
	av.name = "Me"
	av.add_theme_stylebox_override("panel", Look.box(Look.ACCENT, Look.ACCENT, 0, px / 2, Vector2.ZERO))
	av.custom_minimum_size = Vector2(px, px)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(av)
	var l: Label = fe._label(av, fe.initials(fe.pilot_name()), "Avatar")
	l.add_theme_font_size_override("font_size", 15 if px < 40 else 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## A package's header row: its task and area, its TOT (or window) at the end.
static func _package_head(fe: Control, list: Control, p: Dictionary) -> void:
	var m: MarginContainer = fe._margin(list, 24, 0)
	m.add_theme_constant_override("margin_top", 12)
	m.add_theme_constant_override("margin_bottom", 6)
	var h: HBoxContainer = fe._hbox(m, 10)
	h.name = "Package"
	BriefingPage._heading(fe, h, "%s · %s" % [fe.s("cmp_task_" + str(p.task)), fe.tr_label(p.label)])
	fe._spacer(h)
	var t := ""
	if p.tot_min != null:
		t = fe.s("cmp_tot") % hhmm(p.tot_min)
	elif p.window != null:
		t = fe._ltr("%s–%s" % [hhmm(p.window[0]), hhmm(p.window[1])])  # a range reads left to right in Hebrew too
	BriefingPage._heading(fe, h, t).text_direction = (
		Control.TEXT_DIRECTION_LTR if not fe.he() else Control.TEXT_DIRECTION_RTL
	)


static func _cell(fe: Control, h: Control, t: String, w: int, kind := "", muted := false) -> Label:
	var l: Label = fe._label(h, t, kind)
	l.custom_minimum_size.x = w
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.clip_text = true
	if muted:
		l.add_theme_color_override("font_color", Look.MUTED)
	return l


static func day_page(fe: Control) -> void:
	var d = _json(IafCampaign.day(_db(), Settings.pilot(), id, Settings.sim_jet, _terrain()))
	if not d is Dictionary or d.has("refusal"):
		fe.show_page("campaign")
		return
	fe._header(_day_crumbs(fe, fe.s("cmp_day") % int(d.day)))
	var frame: Array = fe._list_frame(fe.s("cmp_day_date") % [int(d.day), fe.day_text(str(d.date), true)], "", 0)
	var list: VBoxContainer = frame[0]
	var side: PanelContainer = frame[1]
	# The Sub line: the weather, the flights, the player's flight with its mark (§11.3).
	var tv: VBoxContainer = list.get_parent().get_parent().get_child(0)
	var sub: HBoxContainer = fe._hbox(tv, 10)
	sub.name = "Sub"
	var flights := []
	for p in d.packages:
		flights.append_array(p.flights)
	var picked: Dictionary = flights[int(d.pick)]
	fe._label(sub, "%s · %s ·" % [fe.s("weather_" + str(d.weather)), fe.s("cmp_flights") % int(d.flights)], "Sub")
	_me(fe, sub, 34)
	fe._label(sub, callsign(fe, d, picked), "Sub")
	var rows := []
	var by_i := {}
	for p in d.packages:
		_package_head(fe, list, p)
		for f in p.flights:
			var b := Button.new()
			b.name = "Flight%d" % int(f.i)
			b.theme_type_variation = "JetRow"
			b.custom_minimum_size.y = 58
			list.add_child(b)
			var h: HBoxContainer = fe._hbox(fe._margin(b, 24, 0), 18)
			h.get_parent().set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			var cs: HBoxContainer = fe._hbox(h, 12)
			cs.custom_minimum_size.x = 150
			var cl: Label = fe._label(cs, callsign(fe, d, f), "Row")
			cl.add_theme_font_size_override("font_size", 24)
			cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if bool(f.picked):
				_me(fe, cs, 34)
			_cell(fe, h, "%s · %d" % [jet_name(fe, f.unit, f.code), int(f.count)], 300)
			_cell(fe, h, fe.s("base_" + str(f.base)), 200, "", true)
			_cell(fe, h, fe.s("cmp_to") % hhmm(f.takeoff_min), 170, "", true)
			var stl := _cell(fe, h, fe.s("cmp_ready") if f.refusal == null else "", 0, "", true)
			stl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			stl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT  # the inline end: Godot mirrors it in Hebrew
			stl.name = "Status"
			for c in b.find_children("*", "Control", true, false):
				c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if not bool(f.pickable):
				# Only a four-ship of a jet the sim flies is led (§11.3): dimmed, no click, no focus.
				b.disabled = true
				b.focus_mode = Control.FOCUS_NONE
				b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
				b.modulate = Color(1, 1, 1, 0.4)
				continue
			b.toggle_mode = true
			b.button_pressed = bool(f.picked)
			b.pressed.connect(_pick.bind(fe, int(f.i)))
			b.focus_entered.connect(_side.bind(fe, side, d, f))
			b.mouse_entered.connect(_side.bind(fe, side, d, f))
			rows.append(b)
			by_i[int(f.i)] = b
	var fly_ok: bool = picked.refusal == null
	var brief_b: Button = fe._action(fe.s("lo_briefing"), "Secondary", _go.bind(fe, picked, false))
	brief_b.name = "Briefing"
	var fly_b: Button = fe._action(fe.s("fly"), "Primary", _go.bind(fe, picked, true))
	fly_b.name = "Fly"
	brief_b.disabled = not fly_ok
	fly_b.disabled = not fly_ok
	var back: Button = fe.back_button()
	fe._footer("", [brief_b, fly_b], false, [back])
	fe._chain(rows + [brief_b, fly_b, back])
	for b in rows:
		fe._nb(b, {"left": b, "right": b})
	var first: Button = by_i.get(focus_i, by_i.get(int(d.pick), rows[0] if not rows.is_empty() else back))
	fe._focus = first
	_side(fe, side, d, flights[int(first.name.trim_prefix("Flight"))] if first != back else picked)


## Enter or a click on a row: picks that flight (renumbered Kidon 1, §11.3), the refusal's line when it cannot.
static func _pick(fe: Control, i: int) -> void:
	focus_i = i
	IafCampaign.pick(_db(), Settings.pilot(), id, i)
	fe.show_page("campaign_day")


## Briefing and Fly on the picked flight: its mission through the hook, the briefing's Fly (§11.2).
static func _go(fe: Control, f: Dictionary, fly: bool) -> void:
	if f.refusal != null:
		return
	var m := mission_for(fe, "")
	no_mission_i = -1 if not m.is_empty() else int(f.i)
	if m.is_empty():
		focus_i = int(f.i)
		fe.show_page("campaign_day")  # the side panel's one line says it could not be written
		return
	brief(fe, m, "day", fly)


## The side panel on flight `f` (§11.2): its callsign and task, its target, the route sketch, the facts, the refusal.
static func _side(fe: Control, side: PanelContainer, d: Dictionary, f: Dictionary) -> void:
	if side.has_meta("flight") and int(side.get_meta("flight")) == int(f.i):
		return
	side.set_meta("flight", int(f.i))
	for c in side.get_children():
		side.remove_child(c)
		c.queue_free()
	var v: VBoxContainer = fe._vbox(side, 10)
	v.name = "SideBox"
	var task := "strike" if f.task == "sead" else str(f.task)
	fe._label(v, "%s · %s" % [callsign(fe, d, f), fe.s("cmp_task_" + task)], "Small")
	var t: Label = fe._text(v, fe.tr_label(f.target), "H2")
	t.name = "SideTitle"
	var sk := Sketch.new()
	sk.name = "Route"
	sk.custom_minimum_size = Vector2(0, 230)
	sk.from = Vector2(f.from[1], f.from[0])
	sk.to = Vector2(f.to[1], f.to[0]) if f.to != null else sk.from
	sk.tanker = bool(f.tanker)
	for th in f.threats:
		sk.sites.append(Vector3(th.lon, th.lat, th.range_km))
	v.add_child(sk)
	var load := []
	for x in f.load if f.load != null else []:
		if x[0] == "tank":
			load.append(fe.s("cmp_tank") if int(x[1]) == 1 else fe.s("cmp_tanks") % int(x[1]))
		else:
			load.append("%d × %s" % [int(x[1]), x[0]])
	var threats := []
	for th in f.threats:
		var seen: String = (
			" (%s)" % (fe.s("cmp_last_seen") % day_word(fe, int(th.last_seen))) if int(th.last_seen) > 0 else ""
		)
		if not str(th.site) + seen in threats:
			threats.append(str(th.site) + seen)
	var tk := "—"
	if bool(f.tanker) and d.tanker_n != null:
		var tn := "%s %d" % [fe.tr_label(d.callsigns.get("tanker", {})), int(d.tanker_n)]
		tk = fe.s("cmp_tanker_line") % [tn, fe.tr_label(_tanker_area(d))]
	var km := "—"
	if float(f.route_km) > 0:
		km = fe.s("cmp_route_km") % _thousands(snappedi(int(f.route_km), 50))
	var facts := [
		["cmp_load", _list(fe, load)],
		["cmp_route", km],
		["cmp_tanker", tk],
		["cmp_threats", _list(fe, threats)],
		["cmp_jets", fe.s("cmp_jets_ready") % int(f.jets_ready)],
	]
	for x in facts:
		fe._rule(v, Look.LINE)
		var h: HBoxContainer = fe._hbox(v, 16)
		h.custom_minimum_size.y = 42
		var k: Label = fe._label(h, fe.s(x[0]), "Muted")
		k.custom_minimum_size.x = 150
		var val: Label = fe._text(h, x[1], "")
		val.name = "Side_" + x[0]
		val.text_direction = Control.TEXT_DIRECTION_INHERITED  # the screen's direction, not the first letter's
	var why = f.refusal if f.refusal != null else ("cmp_no_mission" if int(f.i) == no_mission_i else null)
	if why != null:
		var r: Label = fe._text(v, fe.s(str(why)), "")
		r.name = "Refusal"
		r.add_theme_color_override("font_color", Look.AMBER)


## A list in running text, "—" when empty. In Hebrew each part is isolated like the mock's <bdi>: a part without
## Hebrew left to right ("2 × GBU-31"), the others by their first letter; the parts then run right to left.
static func _list(fe: Control, parts: Array) -> String:
	if parts.is_empty():
		return "—"
	if not fe.he():
		return ", ".join(parts)
	var heb := RegEx.create_from_string("[\u05d0-\u05ea]")
	return ", ".join(parts.map(func(p): return ("\u2068%s\u2069" if heb.search(p) else "\u2066%s\u2069") % p))


static func _tanker_area(d: Dictionary) -> Dictionary:
	for p in d.packages:
		if p.task == "tanker":
			return p.label
	return {}


## 1250 -> "1,250".
static func _thousands(n: int) -> String:
	var t := str(n)
	return t if n < 1000 else "%s,%s" % [t.left(t.length() - 3), t.right(3)]


# --- the day's results (§11.4) ----------------------------------------------------------------------------------------


static func results_page(fe: Control) -> void:
	var r = _json(IafCampaign.results(_db(), Settings.pilot(), id))
	if not r is Dictionary:
		fe.show_page("campaign")
		return
	fe._header(_day_crumbs(fe, fe.s("cmp_day") % int(r.day)))
	var frame: Array = fe._list_frame(fe.s("cmp_results") % int(r.day), _headline(fe, r), 0)
	var list: VBoxContainer = frame[0]
	var side: PanelContainer = frame[1]
	for p in r.packages:
		_package_head(fe, list, p)
		for x in p.rows:
			var row := PanelContainer.new()
			row.name = "Result"
			var on: bool = bool(x.picked)
			var fill := Color(Look.ACCENT, 0.10) if on else Color(0, 0, 0, 0)
			row.add_theme_stylebox_override(
				"panel", Look.box(fill, Look.ACCENT if on else Color(0, 0, 0, 0), 2, 6, Vector2(22, 0))
			)
			row.custom_minimum_size.y = 50
			list.add_child(row)
			var h: HBoxContainer = fe._hbox(row, 18)
			var cs: HBoxContainer = fe._hbox(h, 12)
			cs.custom_minimum_size.x = 150
			var ns: Array = x.n
			var nums: String = (
				"%d" % int(ns[0]) if ns.size() == 1 else fe._ltr("%d–%d" % [int(ns.min()), int(ns.max())])
			)
			var cl: Label = fe._label(cs, "%s %s" % [fe.tr_label(r.callsigns.get("fighter", {})), nums], "Row")
			cl.add_theme_font_size_override("font_size", 24)
			cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if on:
				_me(fe, cs, 34)
			_cell(fe, h, fe.tr_label(x.name), 420)
			var det := ""
			if x.detail is Dictionary and x.detail.has("of"):
				det = fe.s("cmp_of") % [int(x.detail.of[0]), int(x.detail.of[1])] if int(x.detail.of[1]) > 1 else ""
			elif x.detail is Dictionary and x.detail.has("moved"):
				det = fe.s("cmp_moved")
			_cell(fe, h, det, 300, "", true)
			fe._spacer(h)
			_result_chip(fe, h, str(x.result))
	# The enemy's day (§11.4): one block under the list.
	var e: Dictionary = r.enemy
	var box := PanelContainer.new()
	box.name = "EnemyDay"
	box.add_theme_stylebox_override("panel", Look.box(Look.PANEL, Look.LINE, 1, 6, Vector2(28, 16)))
	list.get_parent().get_parent().add_child(box)
	var ev: VBoxContainer = fe._vbox(box, 0)
	BriefingPage._heading(fe, ev, fe.s("cmp_enemy_day"))
	var salvos := "—"
	if int(e.launched) > 0:
		var n: String = num_word(fe, int(e.salvos)) if fe.he() else str(int(e.salvos))
		salvos = fe.s("cmp_salvo_line") % [n, int(e.launched), int(e.intercepted), int(e.landed)]
	var repairs := []
	for x in e.repairs:
		repairs.append(fe.s("cmp_repair_line") % [fe.tr_label(x.name), day_word(fe, int(x.hit_day))])
	var moves := []
	for x in e.moves:
		var key := "cmp_move_line" if x.kind == "launchers" else "cmp_move_line_one"
		moves.append(fe.s(key) % fe.tr_label(x.name))
	for f in [["cmp_salvos", salvos], ["cmp_repairs", "; ".join(repairs)], ["cmp_moves", "; ".join(moves)]]:
		if f[0] != "cmp_salvos":
			fe._rule(ev, Look.LINE)
		else:
			fe._spacer_px(ev, 6)
		var h: HBoxContainer = fe._hbox(ev, 16)
		h.custom_minimum_size.y = 44
		var k: Label = fe._label(h, fe.s(f[0]), "Muted")
		k.custom_minimum_size.x = 150
		var val: Label = fe._text(h, f[1] if f[1] != "" else "—", "")
		val.name = "Enemy_" + f[0]
	_results_side(fe, side, r)
	var back: Button = fe.back_button()
	var actions := []
	if str(r.status) == "in_progress":
		var go: Button = fe._action(fe.s("cmp_continue") % (int(r.day) + 1), "Primary", _next_day.bind(fe))
		go.name = "Continue"
		actions.append(go)
	fe._footer("", actions, false, [back])
	fe._chain(actions + [back])
	fe._focus = actions[0] if not actions.is_empty() else back


static func _next_day(fe: Control) -> void:
	focus_i = -1
	fe.show_page("campaign_day")


## The results' Sub line (§11.4): the picked flight's package hit or missed; the salvos at Israel and how many got
## through. An ended campaign: its outcome.
static func _headline(fe: Control, r: Dictionary) -> String:
	if str(r.status) != "in_progress":
		return fe.s("cmp_end_" + str(r.status))
	var hd: Dictionary = r.headline
	var parts := []
	if hd.label is Dictionary:
		parts.append(fe.s("cmp_head_hit" if bool(hd.hit) else "cmp_head_miss") % fe.tr_label(hd.label))
	var sw: Array = fe.strings.get("salvo_words", [])
	var n := int(hd.salvos)
	if n == 0:
		parts.append(fe.s("cmp_head_none"))
	else:
		var salvos: String = sw[n] if n < sw.size() else str(n)
		var landed := int(hd.landed)
		if landed < 2:  # none and one take the verb's singular in Hebrew: a sentence of their own
			parts.append(fe.s("cmp_head_salvos_%d" % landed) % salvos)
		else:
			parts.append(fe.s("cmp_head_salvos") % [salvos, num_word(fe, landed)])
	return "; ".join(parts)


static func _result_chip(fe: Control, h: Control, res: String) -> void:
	var c: Label = fe._chip(h, fe.s("res_" + res), res == "destroyed")
	c.name = "Result_" + res
	if res == "damaged":
		c.add_theme_color_override("font_color", Look.AMBER)
		c.add_theme_stylebox_override("normal", Look.box(Color(0, 0, 0, 0), Look.AMBER, 1, 18, Vector2(16, 3)))
	elif res == "missed":
		c.add_theme_stylebox_override("normal", Look.box(Color(0, 0, 0, 0), Look.DIM, 1, 18, Vector2(16, 3)))


## The results' side panel: the date, the day's targets on a small map (hit, missed), our losses, the home front and
## the intercept stocks (§11.4).
static func _results_side(fe: Control, side: PanelContainer, r: Dictionary) -> void:
	var v: VBoxContainer = fe._vbox(side, 10)
	v.name = "SideBox"
	fe._label(v, fe.s("cmp_day_date") % [int(r.day), fe.day_text(str(r.date), true)], "Small")
	fe._spacer_px(v, 4)
	BriefingPage._heading(fe, v, fe.s("cmp_targets"))
	var sk := Sketch.new()
	sk.name = "Targets"
	sk.results = true
	sk.custom_minimum_size = Vector2(0, 180)
	sk.from = Vector2(r.home[1], r.home[0])
	sk.from_name = fe.tr_label(r.home_name)
	for p in r.points:
		sk.points.append([Vector2(p.lon, p.lat), bool(p.hit)])
	for a in r.areas:
		sk.labels.append([Vector2(a.lon, a.lat), fe.tr_label(a.name)])
	v.add_child(sk)
	var leg: HBoxContainer = fe._hbox(v, 22)
	fe._label(leg, "● " + fe.s("cmp_hit"), "Small").add_theme_color_override("font_color", Look.MUTED)
	fe._label(leg, "○ " + fe.s("cmp_miss"), "Small")
	fe._spacer_px(v, 6)
	BriefingPage._heading(fe, v, fe.s("cmp_our_losses"))
	_loss_row(fe, v, fe.s("cmp_jets_lost"), int(r.losses.jets))
	_loss_row(fe, v, fe.s("cmp_aircrew"), int(r.losses.aircrew))
	fe._spacer_px(v, 4)
	_bar_row(fe, v, fe.s("cmp_home"), float(r.home_front), Look.AMBER, 170).name = "HomeFront"
	fe._spacer_px(v, 14)
	BriefingPage._heading(fe, v, fe.s("cmp_stock"))
	for k in STOCKS:
		_bar_row(fe, v, fe.s("ad_" + k), float(r.stocks.get(k, 0.0)), Look.ACCENT, 170).name = "Stock_" + k


## The day's route sketch and the results' targets map (§11.2, §11.4): west on the left in both languages (a map is
## not mirrored), the points by longitude and latitude in a box round them.
class Sketch:
	extends Control
	var from := Vector2.ZERO
	var from_name := ""
	var to := Vector2.ZERO
	var tanker := false
	## Each threat: (lon, lat, range km).
	var sites: Array[Vector3] = []
	var results := false
	## [Vector2 lon/lat, hit].
	var points := []
	## [Vector2 lon/lat, name].
	var labels := []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _box() -> Rect2:
		var r := Rect2(from, Vector2.ZERO)
		if not results:  # the results draw no route: `to` is unset there
			r = r.expand(to)
		for p in points:
			r = r.expand(p[0])
		return r.grow(0.01)

	func _at(ll: Vector2) -> Vector2:
		var b := _box()
		var pad := Vector2(40, 46 if results else 40)
		var room := size - pad * 2
		var t := (ll - b.position) / b.size
		var y := 0.5 if b.size.y < 0.5 else 1.0 - t.y
		return pad + Vector2(t.x * room.x, clampf(y, 0.0, 1.0) * room.y)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Look.FIELD)
		var font := get_theme_default_font()
		var a := _at(from)
		if results:
			for p in points:
				draw_dashed_line(a, _at(p[0]), Look.DIM, 2.0, 6.0)
			draw_circle(a, 7, Look.TEXT)
			for p in points:
				var c: Color = Look.ACCENT if p[1] else Look.MUTED
				draw_circle(_at(p[0]), 7, c, p[1], -1.0 if p[1] else 3.0)
			if from_name != "":
				draw_string(font, a + Vector2(-30, 30), from_name, HORIZONTAL_ALIGNMENT_CENTER, 60, 17, Look.MUTED)
			for l in labels:
				var at := _at(l[0])
				at.x = clampf(at.x, 60.0, size.x - 60.0)  # the name inside the box
				draw_string(font, at + Vector2(-60, 38), l[1], HORIZONTAL_ALIGNMENT_CENTER, 120, 17, Look.MUTED)
			return
		var b := _at(to)
		var mid := (a + b) / 2.0 + Vector2(0, -0.25 * a.distance_to(b))
		var pts := PackedVector2Array()
		for i in 33:
			var t := i / 32.0
			pts.append(a.lerp(mid, t).lerp(mid.lerp(b, t), t))
		draw_polyline(pts, Look.ACCENT, 3.0, true)
		# A site's reach to scale (km over the box's width), at least a ring the eye finds.
		var km_px := size.x / maxf(_box().size.x * 92.0, 1.0)
		for s in sites:
			var r := maxf(s.z * km_px, 30.0)
			draw_circle(_at(Vector2(s.x, s.y)), r, Color(Look.WARN, 0.10))
			draw_arc(_at(Vector2(s.x, s.y)), r, 0, TAU, 48, Look.WARN, 1.0, true)
		draw_circle(a, 7, Look.TEXT)
		draw_circle(b, 9, Look.WARN, false, 3.0)
		if tanker:
			draw_circle(pts[16], 6, Look.AMBER)
