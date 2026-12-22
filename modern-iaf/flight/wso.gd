# The WSO's voice in a jet with a back seat (the aircraft definition's "wso": the F-15I;
# modern-iaf/docs/research/f15i.md §3.3, modern-iaf/docs/sound.md §3.2): IafWso (crates/iaf-tools calls.rs Wso) decides
# from the radar's contacts, the threat warning (ews.gd state) and the bomb timing which calls come now; each plays on
# the radio's speech queue as an intercom line (no key clicks) with its subtitle. It only reads the jet's state: it
# presses, locks and releases nothing.
extends Node

## The state is read this often, s.
const EVERY_S := 0.2
## The quiet after each call (sim_voices.rs WSO_GAP, 0.5 s; the user, 21 December 2026).
const GAP := "wso_gap.ogg"

var host: Node  # terrain_view.gd
var wso: RefCounted = ClassDB.instantiate("IafWso")
## Each call said, its particle keys joined by " " (tests).
var said: Array[String] = []
var _t := 0.0
var _released := 0


func _init(h: Node) -> void:
	host = h
	name = "Wso"


func _process(delta: float) -> void:
	_t += delta
	if _t >= EVERY_S:
		_t = 0.0
		poll()


## The jet's state read now and the WSO's calls said.
func poll() -> void:
	var w = host.get("weapons")
	if w == null or host.flight == null:
		return
	for c in tick(now_of(w)):
		say(c)


## IafWso.tick's input from the weapons (player_weapons.gd): the radar's contacts, the threat display's locks and
## launches, the MAW's missiles, the release computer's or the GPS bomb's time, a store released.
func now_of(w: Object) -> Dictionary:
	var contacts := PackedFloat64Array()
	if w.radar != null and not w.radar.off:
		for c in w.radar.contacts:
			contacts.append_array([String(c.key).hash(), rad_to_deg(float(c.az))])
	var spikes := PackedFloat64Array()
	var muds := PackedFloat64Array()
	var missiles := PackedFloat64Array()
	var st: Dictionary = w.ews.state if w.ews != null else {}
	for s in st.get("symbols", []):
		var b := rad_to_deg(atan2(s.at.x, s.at.y))
		if s.launch and not w.ews.maw:
			missiles.append_array([s.id, b])
		elif s.lethal and s.kind == "air":
			spikes.append_array([s.id, b])
		elif s.lethal and s.kind in ["sam", "aaa", "ship"]:
			muds.append_array([s.id, b])
	for m in st.get("maw", []):
		missiles.append_array([m.id, rad_to_deg(float(m.bearing))])
	var now := {
		"now": w.now,
		"contacts": contacts,
		"spikes": spikes,
		"muds": muds,
		"missiles": missiles,
		"in_range": bool(w.ag.get("gps", {}).get("in_range", false)),
		"released": w.ag_released > _released,
	}
	_released = w.ag_released
	var ttr = w.ag.get("delivery", {}).get("ttr")
	if ttr == null:
		ttr = w.ag.get("gps", {}).get("lar", {}).get("tmr")
	if ttr != null:
		now.to_release = float(ttr)
	return now


## The calls of `now` (IafWso.tick).
func tick(now: Dictionary) -> Array:
	return wso.tick(now)


## One call on the intercom: a bomb-timing call only when the speech channel is free (later it would be wrong), a
## missile ahead of the lines waiting.
func say(c: Dictionary) -> void:
	var snd = host.get("sounds")
	if snd != null and (snd.silenced or snd.radio_off):
		return  # the jet is down or the sortie ended: no more speech (radio.gd say)
	if c.timely and snd != null and snd.phrase_busy():
		return
	var keys := Array(c["keys"])
	said.append(" ".join(keys))
	var p: Dictionary = host.radio.expand(String(c.template), keys)
	host.radio.bilingual(p.text, p.text_he)
	if snd != null:
		snd.phrase_group(true, c.urgent)
	var players: Array = []
	for f in p.wavs:
		players.append(host.radio.play_intercom(f))
	# GAP s of quiet in the line, before anything else on the phrase channel (sound.md §3.2); not in the subtitle's.
	host.radio.play_wav(GAP)
	if snd != null:
		snd.phrase_group(false)
	host.radio.cue_subtitle(String(p.shown), players)
