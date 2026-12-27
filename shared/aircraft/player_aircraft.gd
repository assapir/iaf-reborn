# The player's aircraft per bdb type code (docs/aircraft.md §5): everything the flight scene needs to fly a
# type, from the original's data — the plane folder whose descriptor lists the type (aircraft.json `types`),
# its flight-model section (descriptor `fm_section`), the cockpit (FUN_00447e70: type -> cockpits.ibx index ->
# folder) and the twin-engine flag (logic+0x24, docs/mfd.md §7). A type flies once it is in FLYABLE (its
# cockpit and flight checked); others fly as the F-16.
extends RefCounted

const AircraftModel := preload("res://shared/aircraft/aircraft_model.gd")

## Types the player can fly: the Jet list's seven (F-15, F-16, F-4E, F-4 Kurnass 2000, Lavi, Kfir, Mirage), the
## MiG-23 / MiG-29 (160 / 180: the exe's flyable list FUN_00505730 and their cockpits mig23 / mig29; a Mission Creator
## mission puts the player in one). Ours fly by their aircraft definition's `flyable` (Settings.airframe): the F-35I
## (docs/f35i.md) on the Jet list slot the Extras page gives it.
const FLYABLE := [110, 100, 120, 200, 140, 130, 190, 160, 180]
## The F-35I Adir: not in the original (docs/adding-a-plane.md).
const F35I := 1000
const FALLBACK := 100
## bdb type code -> cockpit index (FUN_00447e70; also the radar tables' index, radar.gd).
const COCKPIT := {110: 0, 100: 1, 200: 2, 140: 3, 130: 4, 120: 5, 190: 6, 180: 7, 160: 8}
## FUN_00447e70 logic+0x24: the twin-engine jets (F-15, F-4E, F-4 2000, MiG-29): the damage page's right engine.
const TWIN := [110, 120, 200, 180]
## Jet list aircraft id (FUN_00509d60, front_end.gd JET_IDS) -> bdb type code.
const JET_TYPES := {0: 110, 1: 100, 2: 120, 3: 200, 4: 140, 5: 130, 6: 190}


static func flyable(type: int) -> bool:
	return type in FLYABLE or bool(Settings.airframe(type).get("flyable", false))


## The type a Jet list id flies: JET_TYPES, except the slot the F-35I replaces (Settings.f35i_slot, -1 = none).
static func jet_type(id: int) -> int:
	if id >= 0 and id == int(Settings.f35i_slot):
		return F35I
	return JET_TYPES.get(id, -1)


## The bdb jet object (class 0x1c) of `type`: the mission's object database first, then default6_1 (`fallback`); the
## F-35I is built from the F-16's (f35i_object), with its own row's gun where the database has one (Modern IAF's 25 MM,
## data/db/units/f35i.json). {} when none.
static func object_for(type: int, bdb: Dictionary, fallback := true) -> Dictionary:
	var dbs := [bdb]
	if fallback:
		dbs.append(Settings.load_json(Settings.converted("missions/%s.json" % Settings.default_bdb())))
	for want in [type] if type != F35I else [FALLBACK]:
		for db in dbs:
			for o in db.get("objects", {}).get("items", []):
				if int(o.get("0x5b4", -1)) == want and int(o.get("0x5aa", -1)) == 0x1c:
					return o if type != F35I else _own_gun(f35i_object(o), db)
	return {}


## `o`, the F-35I's object, with the gun and rounds (station 9) of the F-35I's row in `db`, if it has an armed one.
static func _own_gun(o: Dictionary, db: Dictionary) -> Dictionary:
	for row in db.get("objects", {}).get("items", []):
		var hard: Array = row.get("armament", {}).get("hardpoints", []) if int(row.get("0x5b4", -1)) == F35I else []
		if hard.size() > 19 and int(hard[19]) > 0:
			o.armament.hardpoints[18] = hard[18]
			o.armament.hardpoints[19] = hard[19]
			break
	return o


## The F-35I's object (weapons, stores; no original bdb has one): the F-16's with the F-35I's type and loads. Stations
## (descriptor; the real F-35A's numbers, docs/f35i.md §3): A / I the outboard wing pylons (1 / 11: the AIM-9X's),
## B / H the inboard heavy pylons (3 / 9), C / G the bays' air-to-ground (4 / 8) and D / F their air-to-air stations
## (5 / 7; hidden behind their doors, descriptor internal_stations), E the centreline (6: no store on the F-35A). The
## modern weapons (AIM-9X, JDAMs, GBU-39) come from modern_weapons.gd LOADS. Default: internal only, an AMRAAM inboard
## and a GBU-31 (modern_weapons.gd id 1003) outboard in each bay; 180 rounds of the gun record (GAU-22/A: 180 rounds).
static func f35i_object(f16: Dictionary) -> Dictionary:
	var o: Dictionary = f16.duplicate(true)
	o["0x5b4"] = F35I
	o["0x514"] = "f35i"
	o["0x528"] = "F35I"
	o["armament"]["hardpoints"] = [0, 0, 0, 0, 1003, 1, 8, 1, 0, 0, 8, 1, 1003, 1, 0, 0, 0, 0, 25, 180, 33, 60, 34, 60]
	# [weapon id, max count, stations A..I allowed]: the original records it carries.
	var loads := [[8, 1, "BCDFGH"], [19, 1, "BCGH"], [17, 1, "BCGH"], [53, 1, "BH"]]
	var items := []
	for l in loads:
		var raw := PackedByteArray()
		raw.resize(36)
		for k in 9:
			raw.encode_s32(k * 4, 1 if "ABCDEFGHI"[k] in l[2] else 0)
		items.append({"0x910": l[0], "0x906": l[1], "raw": raw.hex_encode(), "_class": "CDMEWeaponLoadItem"})
	o["loads"] = {"_class": f16.get("loads", {}).get("_class", ""), "items": items}
	return o


## {type, plane, fm_section, cockpit_dir, twin} for a flyable type; the F-16's for any other.
static func profile(type: int) -> Dictionary:
	if not flyable(type):
		type = FALLBACK
	var plane := plane_for(type)
	var fm := Settings.fm_section(type)
	if fm == "":
		fm = String(AircraftModel.load_descriptor(plane).get("fm_section", "F-16"))
	var airframe: Dictionary = Settings.airframe(type)
	return {
		"type": type,
		"plane": plane,
		"fm_section": fm,
		# Ours (in the repo): the aircraft definition's; the others the converted cockpits.ibx ones.
		"cockpit_dir": airframe.cockpit if airframe.has("cockpit") else "converted/cockpits/" + cockpit_folder(type),
		"twin": type in TWIN
	}


## The converted plane folder whose descriptor lists `type` (f42000 serves both F-4E 120 and F-4 2000 200); a jet whose
## aircraft definition names its own plane folder (`plane`, an extra plane's: Modern IAF's F-15I, its
## data/planes/f15i.json) flies that one. `airframe`: the definition by its id, for a jet whose unit names it (an AI
## F-15C beside the player's F-15I: both are type 110).
static func plane_for(type: int, airframe := "") -> String:
	# The unit's own definition first, then the type's (a Baz whose model setup has not made yet is an F-15I).
	for def: Dictionary in [Settings.airframe_def(airframe) if airframe != "" else {}, Settings.airframe(type)]:
		var own := String(def.get("plane", ""))
		if own != "" and not AircraftModel.load_descriptor(own).is_empty():
			return own
	var idx := AircraftModel.index()
	for plane in idx:
		var e = idx[plane]
		if not e is Dictionary:
			continue
		# JSON numbers are floats: compare as ints.
		for t in AircraftModel.load_descriptor(plane).get("types", [e.get("type", -1)]):
			if int(t) == type:
				return plane
	return "f16"


## cockpits.ibx `Cockpit00k = <dir>` for the type's index, lower-cased as converted.
static func cockpit_folder(type: int) -> String:
	var k: int = COCKPIT.get(type, 1)
	var ibx := Settings.load_ibx(Settings.install("resource/cockpits/cockpits.ibx"))
	for section in ibx.values():
		for key in section:
			if key.to_lower() == "cockpit%03d" % k:
				return section[key].to_lower()
	return "f16"
