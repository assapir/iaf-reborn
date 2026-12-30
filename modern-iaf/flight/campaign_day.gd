# A campaign day's flight (modern-iaf/docs/campaign-plan.md §7.3, §7.4): a child of sim_flight.gd on a mission with
# `sim.campaign` (the picked flight's mission, IafCampaign.mission). The range node (range.gd, `sim.range`) places
# the target's area, each unit with its campaign id. Every TICK_S this node gives Rust the flight's facts
# (IafCampaign.ended: the jet landed and stopped, or lost; a CAP day ends with its raid's flow, raid.gd); at the
# end it hands Rust what the flight did (each placed unit's parts lost, the flight's jets, a CAP day's sector), which
# resolves the day into the war (IafCampaign.flown), logs the sortie with its debrief record and ends the flight into
# the debrief. Leaving before then with the jet whole writes
# nothing: a quit is not flown, and the day stays open; with the jet lost the day is written (close).
extends Node

## The facts' step, s of the runtime's clock.
const TICK_S := 1.0

var host: Node  # terrain_view.gd
## The day (sim.campaign: id, day, task).
var spec := {}
var plane := ""
## Where the war and the sortie are kept (tests: a temporary database); "" the pilot's.
var db := ""
var sortie := 0
## IafCampaign.flown's answer once ended ({results, debrief}), {} before.
var result := {}
var _airborne := false
var _next := 0.0


func _init(h: Node, campaign_spec: Dictionary, jet: String) -> void:
	host = h
	spec = campaign_spec
	plane = jet
	name = "CampaignDay"


func _process(_delta: float) -> void:
	if not result.is_empty() or host.get("flight") == null or host.waiting_for_ground or host.get("runtime") == null:
		return
	var now: float = host.runtime.now
	if now < _next:
		return
	_next = now + TICK_S
	var raid: Node = get_parent().get_node_or_null("Raid")
	if raid != null:
		# A CAP day (campaign-plan.md §14): the day ends with the raid's flow.
		if not raid.result.is_empty():
			finish()
		return
	var st: Dictionary = host.flight.state()
	var on_ground := bool(st.get("on_ground", true))
	_airborne = _airborne or not on_ground
	var facts := {
		"airborne": _airborne,
		"on_ground": on_ground,
		"speed_kt": float(st.get("speed_kt", 0.0)),
		"lost": bool(host.crashed) or bool(host.ejected),
	}
	if IafCampaign.ended(JSON.stringify(facts)):
		finish()


## What the flight did (iaf_campaign::Live): each unit the range node placed (its campaign id, its parts, those
## destroyed, whether any was hit) and the flight's jets, the player's first.
func live() -> Dictionary:
	var rg: Node = get_parent().get_node_or_null("Range")
	var placed: Dictionary = rg.placed if rg != null else {}
	var units := []
	for e in placed.get("targets", []):
		units.append({"id": String(e.get("cid", "")), "parts": 1, "lost": int(_down(e)), "hit": _hit(e)})
	for rec in placed.get("sites", []):
		var ents: Array = rec.ents
		var id := String(rec.get("cid", ""))
		var gone: Array = range(ents.size()).filter(func(i): return _down(ents[i]))
		var u := {"id": id, "parts": ents.size(), "lost": gone.size(), "hit": ents.any(_hit)}
		u.merge({"gone": gone, "was": rec.get("was", []), "out": rec.site.out(ents.map(func(e): return not _down(e)))})
		units.append(u)
	var jets := [{"lost": host.jet_lost()}]
	var cap := {}
	var raid: Node = get_parent().get_node_or_null("Raid")
	if raid != null and not raid.result.is_empty() and not raid.result.has("error"):
		# The sector's drones flown at the flight and those that passed it (iaf_campaign::LiveCap).
		var met := 0
		for w in raid.spec.get("waves", []):
			met += int(w.get("count", 0)) if not w.get("allies", false) else 0
		cap = {"met": met, "passed": int(raid.result.get("passed", 0))}
	if host.get("ai") != null:
		for m in host.ai.flight_members():
			var e: Dictionary = m[1]
			if not e.get("player", false):
				jets.append({"lost": _down(e)})
	var out := {"units": units, "jets": jets}
	if not cap.is_empty():
		out.cap = cap
	return out


## Left before the day's end (the pause menu's quit): telemetry's "left" (telemetry-plan.md §2.5); the day stays open.
func _exit_tree() -> void:
	if result.is_empty():
		var id := String(Settings.campaign_flight.get("id", spec.get("id", "")))
		IafTelemetry.campaign(id, int(spec.get("day", 0)), "left")


func _down(e: Dictionary) -> bool:
	return int(e.get("state", 0)) >= 3


func _hit(e: Dictionary) -> bool:
	return float(e.get("damage", 0.0)) > 0.0


## The day's end: its record, then the flight ends into the debrief.
func finish() -> void:
	close()
	host.mission_over(true)


## The war resolved with what the flight did and the sortie logged with its debrief record, once.
func close() -> void:
	if not result.is_empty():
		return
	var where: String = db if db != "" else Settings.records_db()
	var id := String(Settings.campaign_flight.get("id", spec.get("id", "")))
	var d = JSON.parse_string(IafCampaign.flown(where, Settings.pilot(), id, JSON.stringify(live())))
	if not d is Dictionary or not d.get("debrief") is Dictionary:
		push_warning("campaign day: the day was not resolved")
		result = {"error": true}
		return
	result = d
	IafTelemetry.campaign(id, int(spec.get("day", 0)), "day_done" if d.debrief.get("pass", false) else "day_failed")
	var path := ""
	if host.get("_log") != null:
		host._log.flush()
		path = ProjectSettings.globalize_path(host._log.get_path_absolute())
	var rec: Dictionary = d.debrief
	(
		rec
		. merge(
			{
				"mission": "%s_%d" % [Settings.CAMPAIGN_DAY, int(spec.get("day", 0))],  # the day's own copy
				"flight": path,
				"date": Time.get_datetime_string_from_system(),
				"elapsed_s": snappedf(float(host._sim_time), 0.1),
				"plane": plane,
			}
		)
	)
	sortie = IafPilotLog.log_sortie(where, Settings.pilot(), int(host.mission_id), JSON.stringify(rec))
	Settings.flown_sortie = sortie
	print("campaign day %s: %s" % [spec.get("day", ""), "PASS" if rec.get("pass", false) else "FAIL"])
