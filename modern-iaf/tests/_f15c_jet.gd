extends RefCounted
## For the tests and screenshots: the F-15C Baz put in another jet's mission, and a campaign day with a Baz flight.

const UNIT := 4  # the unit record f15c's number (modern-iaf/data/db/units/f15c.json)


## Epic Fury on a defensive day, found by its seed, planned for the Hangar's Baz: the pick is a CAP four-ship of its
## squadrons. Returns the day ({} none found).
static func campaign_day(s: Node, terrain: String) -> Dictionary:
	var db: String = s.records_db()
	var pilot: int = s.pilot()
	for seed in 60:
		IafCampaign.forget(db, pilot, "epic_fury")
		IafCampaign.start(db, pilot, "epic_fury")
		IafCampaign.prologue_flown(db, pilot, "epic_fury")
		var war: Dictionary = JSON.parse_string(IafCampaign.state(db, pilot, "epic_fury"))
		war.seed = seed
		war.day = 2
		IafCampaign.set_state(db, pilot, "epic_fury", JSON.stringify(war))
		var day = JSON.parse_string(IafCampaign.day(db, pilot, "epic_fury", "f15c", terrain))
		if day is Dictionary and bool(day.get("defensive", false)):
			return day
	return {}


## Mission `m`'s player jet made the Baz.
static func rebadge(m: Dictionary) -> void:
	for e in m.entities.items:
		if String(e.get("0x2bc", "")) == "Player1":
			e["0x2c6"] = UNIT
