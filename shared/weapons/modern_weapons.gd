# The modern weapons (ours; docs/weapons.md §13, values and sources docs/real-weapons.md §1.6, the jets that carried
# them §1.7): records the 1998 data has no counterpart for, built from public real data whatever Weapon data says. Each
# takes its blast, drag and model from an original record ("base" / "model_of", read from the mission's bdb at run
# time) and overrides what the sources give. The modern jets, the F-16I Sufa, the F-15I Ra'am and the F-35I (their
# aircraft definitions), always load theirs; another jet loads a weapon only with Extras "Weapons" on Modern
# (`Settings.modern_weapons`) and when a source shows the jet carrying it (`LOADS`).
#
# - AIM-9X Block II and Python 5 (type 570): the helmet-cued, high off-boresight IR missiles. Their seeker cone is the
#   helmet / radar slaving limit (docs/weapons.md §5.4); "_offBoresight" lets them turn to a target beside or behind
#   the beam (missile.rs); "loal": launched without a lock they fly toward the cued line and lock on after launch.
# - The JDAMs (GBU-31, GBU-31(V)3 with the BLU-109, GBU-32, GBU-38) and the GBU-39 SDB (type 650 with a "gps" kit):
#   no seeker, they fly to a point fixed at the release (gps.rs).
# - The SPICE 1000 and 2000 (type 650 with a "gps" kit): GPS / INS to the stored target, its scene-matching seeker
#   ending on that point (docs/weapons.md §13.2); the SPICE 1000's wings give the long glide.
# - The Delilah (Modern IAF only, on its own record): a turbojet cruise missile flown as the GPS class, its cruise taken
#   as a long glide (DELILAH).
# - The GBU-28 (the F-15I's 4,700 lb penetrator, docs/real-weapons.md §1.6): a laser bomb (type 650 without a kit),
#   the original's laser rules (docs/weapons.md §9.8).
extends RefCounted

const LB_PER_KG := 1.0 / 0.45359
const MACH_M_S := 340.3
## The Mk 84's tritonal fill (kg): a record with "fill_kg" scales its base's power by fill / this and its radius by the
## cube root (inferred). "penetration_m": a penetrator's reach through reinforced concrete (docs/real-weapons.md §1.6):
## on a hardened target it bursts inside (iaf_ai::damage::hard_share).
const MK84_FILL_KG := 429.0
## The JDAM tail kit and the SDB's wings (docs/real-weapons.md §1.6; inferred from the published ranges). `cep` (m):
## the published circular error probable, a random miss with Weapon data Real (JDAM 5 m, GBU-39 1 m, SPICE 3 m).
const JDAM := {"glide": 1.6, "min_speed": 150.0, "max_speed": 300.0, "max_g": 3.0, "cep": 5.0}
const SDB := {"glide": 7.6, "min_speed": 150.0, "max_speed": 300.0, "max_g": 3.0, "cep": 1.0}
## The SPICE 1000's kit, its wings out: glide ratio 6.8 for Rafael's 100 km from 40,000 ft at Mach 0.9 (inferred
## conditions, as the JDAM's; docs/real-weapons.md §1.6).
const SPICE := {"glide": 6.8, "min_speed": 150.0, "max_speed": 300.0, "max_g": 3.0, "cep": 3.0}
## The SPICE 2000's kit, no wings: glide ratio 4.1 for its 60 km from the same release (inferred, as the SPICE 1000's).
const SPICE2 := {"glide": 4.1, "min_speed": 150.0, "max_speed": 300.0, "max_g": 3.0, "cep": 3.0}
## The Delilah (docs/real-weapons.md §1.6): Mach 0.3 to 0.7 in cruise, Mach 0.85 in the dive, 250 km. Its turbojet is
## taken as a glide of ratio 23, which reaches the 250 km from its 8,500 m flight altitude at Mach 0.7 at sea level's
## speed of sound (gps.rs reach: 23 · (8500 + (238² − 102²) / 2g) = 250 km; about 236 km at 8,500 m's 213 m/s;
## inferred); the JDAM's 3 g turn (inferred).
const DELILAH := {"glide": 23.0, "min_speed": 0.3 * MACH_M_S, "max_speed": 0.85 * MACH_M_S, "max_g": 3.0}
## The high off-boresight missiles' motion (inferred): jet-vane / thrust-vector control turns them from the rail.
const AGILE := {"_absAcceleration": 600.0, "_timeConstOrientation": 0.05, "_offBoresight": 1.0, "_timeRelease": 0.0}
## The physical missiles' motor, body and guidance (missile.rs Physics; values and sources docs/real-weapons.md §2.1).
## The AIM-9X keeps the AIM-9M's Mk 36 motor and adds jet-vane steering (thrust-vector control) for 60 g; its range is
## the AIM-9M's (the flight time fitted for 17.7 km). The Python 5: its motor unpublished, the propellant set for its
## Mach 4, the flight time for its 20 km (inferred). The decoy rejection (Modern IAF's, ecm.rs decoy_chance; read only
## with Settings.modern_ew): both imaging seekers 0.85 (inferred: the AIM-9X's imaging seeker and reprogrammable IRCCM,
## the Python 5's dual electro-optical and imaging IR seeker; docs/real-weapons.md §2.3).
const AIM9X_PHYS := {
	"_motorThrust": 12810.0,
	"_motorBurn": 5.0,
	"_launchKg": 85.0,
	"_propellantKg": 27.2,
	"_diameterM": 0.127,
	"_dragScale": 1.217,
	"_maxTime": 24.7,
	"_maxG": 60.0,
	"_navConstant": 4.0,
	"_thrustVector": 1.0,
	"_decoyReject": 0.85
}
const PYTHON5_PHYS := {
	"_motorThrust": 16671.0,
	"_motorBurn": 5.0,
	"_launchKg": 105.0,
	"_propellantKg": 34.0,
	"_diameterM": 0.16,
	"_dragScale": 1.217,
	"_maxTime": 31.1,
	"_maxG": 60.0,
	"_navConstant": 4.0,
	"_thrustVector": 0.0,
	"_decoyReject": 0.85
}

## id (above every bdb's), name (as the Arming screen shows it: 6 characters at most, as the original's weapon names,
## so a station box's "%dx%s" fits its 8 characters; arming.gd `_key_text`), type, generation, base (blast,
## drag), model_of (the original model standing in), model_path (ours, util/gltf.gd STAND_INS), kg, icon (ours,
## shared/extra/weapons/arm/<icon>.png; none: the install's icon of the model), or_base (the base where the
## database has no "base": Modern IAF's own record of the weapon, the sim having no Python 4), and per kind: the
## missiles' mach, range_km, cone_deg, rear_km / front_km / front_ab_km (lock ranges), max_g; the bombs' gps kit,
## fill_kg, penetration_m, scale.
const RECORDS := [
	{
		"id": 1001,
		"name": "AIM-9X",
		"type": 570,
		"generation": 4,
		"base": "AIM-9M",
		"model_of": "AIM-9M",
		"model_path": "weapons/sufa/aim9x_m.gltf",
		"kg": 85.0,
		"icon": "aim9x",
		"mach": 2.5,
		"range_km": 17.7,
		"cone_deg": 90.0,
		"rear_km": 16.0,
		"front_km": 4.5,
		"front_ab_km": 12.7,
		"max_g": 60.0,
		"loal": true,
		"phys": AIM9X_PHYS
	},
	{
		"id": 1002,
		"name": "PYTH-5",
		"type": 570,
		"generation": 4,
		"base": "PYTH-4",
		"or_base": "PYTH-5",
		"model_of": "PYTH-4",
		"model_path": "weapons/sufa/pyth5_m.gltf",
		"kg": 105.0,
		"icon": "pyth5",
		"mach": 4.0,
		"range_km": 20.0,
		"cone_deg": 100.0,
		"rear_km": 20.0,
		"front_km": 6.0,
		"front_ab_km": 16.0,
		"loal": true,
		"phys": PYTHON5_PHYS
	},
	{
		"id": 1003,
		"name": "GBU-31",
		"type": 650,
		"base": "MK-84",
		"model_of": "MK-84L",
		"model_path": "weapons/sufa/gbu31_m.gltf",
		"kg": 946.0,
		"icon": "gbu31",
		"gps": JDAM
	},
	{
		"id": 1004,
		"name": "BLU109",
		"type": 650,
		"base": "MK-84",
		"model_of": "MK-84L",
		"model_path": "weapons/sufa/gbu31v3_m.gltf",
		"kg": 981.0,
		"icon": "gbu31v3",
		"gps": JDAM,
		"fill_kg": 250.0,
		"penetration_m": 1.22
	},
	{
		"id": 1005,
		"name": "GBU-32",
		"type": 650,
		"base": "MK-83",
		"model_of": "MK-83L",
		"model_path": "weapons/sufa/gbu32_m.gltf",
		"kg": 468.0,
		"icon": "gbu32",
		"gps": JDAM
	},
	{
		"id": 1006,
		"name": "GBU-38",
		"type": 650,
		"base": "MK-82",
		"model_of": "MK-82L",
		"model_path": "weapons/sufa/gbu38_m.gltf",
		"kg": 253.0,
		"icon": "gbu38",
		"gps": JDAM
	},
	{
		"id": 1007,
		"name": "GBU-39",
		"type": 650,
		"base": "MK-84",
		"model_of": "MK-82",
		"model_path": "weapons/sufa/gbu39_m.gltf",
		"kg": 129.0,
		"icon": "gbu39",
		"gps": SDB,
		"fill_kg": 16.0,
		"scale": 0.8
	},
	{
		"id": 1009,
		"name": "SPICE1",
		"type": 650,
		"base": "MK-83",
		"model_of": "MK-83L",
		"model_path": "weapons/sufa/spice1000_m.gltf",
		"kg": 453.0,
		"icon": "spice1000",
		"gps": SPICE
	},
	{
		"id": 1011,
		"name": "SPICE2",
		"type": 650,
		"base": "MK-84",
		"model_of": "MK-84L",
		"model_path": "weapons/sufa/spice2000_m.gltf",
		"kg": 907.0,
		"gps": SPICE2
	},
	{"id": 1012, "name": "DELILA", "type": 650, "base": "DELILA", "kg": 187.0, "gps": DELILAH},
	{
		"id": 1010,
		"name": "GBU-28",
		"type": 650,
		"base": "MK-84",
		"model_of": "MK-84L",
		"model_path": "weapons/sufa/gbu28_m.gltf",
		"kg": 2130.0,
		"icon": "gbu28",
		"fill_kg": 286.0,
		"penetration_m": 6.7
	},
]
## The jets that may load each record: id -> {jet: [count, stations A..I]}, a jet by its bdb type code. A jet with an
## aircraft definition loads its weapons.loads ({"<record id>": [count, stations]}) instead, always with its
## weapons.modern "always" (the Sufa, the Ra'am, the F-35I); every other jet only with Extras "Weapons" on Modern.
## Which jet carried what: docs/real-weapons.md §1.7; the stations: docs/weapons.md §13.
## The Sufa (docs/f16i.md §5): the IR missiles on the wingtip rails and the outer pylons (1–3, 7–9, as the F-16's
## AIM-9L), the JDAMs on the heavy wing stations 3, 4, 6, 7, four GBU-39s on a BRU-61 rack there. The Barak (100): the
## IR missiles as the AIM-9L, the JDAMs on 3, 4, 6, 7 (the IAF's F-16s), the GBU-39s on 3 / 7. The F-15 (110): the
## AIM-9X two to a wing pylon as its AIM-9L, the GBU-31 on the wing pylons and the centreline as its MK-84. The F-35I
## (1000, docs/f35i.md §3.1): the AIM-9X on the outboard pylons A / I, the JDAMs in the bays C / G and on the heavy
## pylons B / H, four GBU-39s in each bay. The SPICE 1000 on the F-15's wing pylons B / H (a pair, as on the Baz).
const LOADS := {
	1001: {100: [1, "ABCGHI"], 110: [2, "AI"]},
	1002: {100: [1, "ABCGHI"]},
	1003: {100: [1, "CDFG"], 110: [1, "BEH"]},
	1006: {100: [1, "CDFG"]},
	1007: {100: [4, "CG"]},
	1009: {110: [1, "BH"]},
}
## The AIM-9X and Python 5 only with Weapon data on Real (the user, 2026-10-29): high off-boresight missiles are a real-
## world addition, so the original weapon set keeps the original's IR missiles.
const REAL_ONLY := [1001, 1002]


## The new records added to a weapon database `db` (weapon_db.gd) whose bdb has their base records.
static func add_to(db: RefCounted) -> void:
	var by_name := {}
	for r in db.weapons.values():
		by_name[r.name] = r
	for spec in RECORDS:
		var base: Dictionary = by_name.get(spec.base, by_name.get(spec.get("or_base", ""), {}))
		var look: Dictionary = by_name.get(spec.get("model_of", ""), base)
		if base.is_empty():
			continue
		var w := base.duplicate(true)
		for k in ["model", "model_path", "scale", "detailed"]:
			w[k] = look.get(k, w.get(k))
		# Our own model (util/gltf.gd STAND_INS / STORES: the FlightGear store with Models: Detailed, else model_of's).
		w.model_path = spec.get("model_path", w.model_path)
		w.erase("real")
		w.erase("motion")
		w.id = spec.id
		w.name = spec.name
		w.type = spec.type
		w.generation = int(spec.get("generation", 0))
		w.weight_lb = roundf(float(spec.kg) * LB_PER_KG)  # whole pounds, as the bdb (0x758)
		if spec.has("icon"):
			w.icon = spec.icon  # ours; else the install's icon of the model (mission_weapons.gd)
		w.modern = true
		w.scale = float(w.get("scale", 1.0)) * float(spec.get("scale", 1.0))
		if spec.has("fill_kg"):
			var k := float(spec.fill_kg) / MK84_FILL_KG
			w.power = float(base.power) * k
			w.radius = float(base.radius) * pow(k, 1.0 / 3.0)
		# A penetrator's reach through reinforced concrete (m), which a hardened target's damage reads (area_damage).
		w.penetration_m = float(spec.get("penetration_m", 0.0))
		# A record of the same name in the database (Modern IAF's own, data/db/weapons) gives its carriage drag index.
		w.drag = float(by_name.get(spec.name, base).get("drag", w.get("drag", 0.0)))
		if spec.has("gps"):
			w.gps = spec.gps
		elif spec.has("mach"):
			_missile(db, w, spec)
		db.weapons[w.id] = w


## A missile's motion and seeker from its real data (as real_weapons.gd apply): β = a / top speed, the burn that flies
## the range from 250 m/s, the cone and lock ranges, the turn limit; with "phys" its motor, body and guidance.
static func _missile(db: RefCounted, w: Dictionary, spec: Dictionary) -> void:
	var m: Dictionary = db.motion_for(int(w.type), int(w.generation)).duplicate()
	m.merge(AGILE, true)
	var a := float(m._absAcceleration)
	m["_spiralAccelBeta"] = a / (float(spec.mach) * MACH_M_S)
	var mo := AGILE.duplicate()
	mo["_spiralAccelBeta"] = m._spiralAccelBeta
	mo["burn"] = ClassDB.class_call_static("IafMissile", "real_burn", m, float(spec.range_km) * 1000.0)
	mo.merge(spec.get("phys", {}), true)  # the physical missile in place of the chase motion
	w.motion = mo
	for k in ["max_g", "cone_deg", "rear_km", "front_km", "front_ab_km"]:
		if spec.has(k):
			w["real_" + k] = spec[k]
	w.loal = bool(spec.get("loal", false))


## The modern load items (CDMEWeaponLoadItem: 0x910 id, 0x906 count, raw = 9 int32 station flags) for a jet of bdb
## type `type` (its aircraft definition's weapons.loads, else LOADS); none for a jet that carried none or, but with
## weapons.modern "always" (the Sufa, the F-35I), with Weapons on Original;
## the AIM-9X and Python 5 only with Weapon data on Real (REAL_ONLY).
static func loads(type: int) -> Array:
	var settings: Node = Engine.get_main_loop().root.get_node("Settings")
	var w: Dictionary = settings.airframe(type).get("weapons", {})
	var own = w.get("loads")  # {"<record id>": [count, stations]}, else LOADS' column
	var out := []
	if w.get("modern", "") != "always" and not settings.modern_weapons:
		return out
	for id in LOADS.keys() if own == null else own.keys().map(func(k): return int(k)):
		var l = LOADS[id].get(type) if own == null else own[str(id)]
		if l == null or (id in REAL_ONLY and not settings.real_weapons()):
			continue
		var raw := PackedByteArray()
		raw.resize(36)
		for k in 9:
			raw.encode_s32(k * 4, 1 if "ABCDEFGHI"[k] in l[1] else 0)
		out.append({"0x910": id, "0x906": l[0], "raw": raw.hex_encode(), "_class": "CDMEWeaponLoadItem"})
	return out
