# The weapon database (docs/weapons.md §1): the bdb Weapons table of the mission's object database
# (CDMEWeaponsItem, read by FUN_004c37c2) joined with the motion parameters of
# resource/weaponsmotion/weapons.ibx ([WEAPONnnn] sections by `type` = generation·1000 + sub type,
# [DEBUGDATA]). Weapon data "real" (Extras) overlays public real-world numbers (real_weapons.gd,
# docs/real-weapons.md) on the same records; the original stays the default.
extends RefCounted

const IBX := "resource/weaponsmotion/weapons.ibx"

## bdb id -> weapon record (see _record).
var weapons := {}
## weapons.ibx: type code (e.g. 3570) -> {field: float}; "DEBUGDATA" -> {_debugParamNNN: float}.
var motion := {}
var debug := {}
var real := false


## Loads the weapons of `bdb` (a converted .bdb JSON) and weapons.ibx; `real` = Weapon data: Real.
static func create(bdb: Dictionary, real_data := false) -> RefCounted:
	var db = load("res://shared/weapons/weapon_db.gd").new()
	db.real = real_data
	db._load_ibx(Settings.own_dir().path_join(IBX))
	var models: Dictionary = Settings.load_json(Settings.converted("objects/objects.json"))
	var paths: Dictionary = models.get(
		String(bdb.get("_file", "default6_1.bdb")).to_lower(), models.get("default6_1.bdb", {})
	)
	# Present record 0x65e: the model's uniform scale (as for every mission model, terrain_view.gd).
	var scales := {}
	for pr in bdb.get("present", {}).get("items", []):
		scales[int(pr.get("0x1e", -1))] = float(pr.get("0x65e", 10.0))
	for w in bdb.get("weapons", {}).get("items", []):
		var r := _record(w, paths)
		r["scale"] = Settings.model_scale(float(scales.get(r.model, 1.0)))  # true size in Real 1:1
		db.weapons[r.id] = r
	if real_data:  # with the real blast radii (docs/world-scale.md §4.1)
		preload("res://shared/weapons/real_weapons.gd").apply(db)
	# The F-16I Sufa's weapons (ours): real data with either Weapon data; only the Sufa's stations take them.
	preload("res://shared/weapons/modern_weapons.gd").add_to(db)
	return db


static func _record(w: Dictionary, paths: Dictionary) -> Dictionary:
	var model := int(w.get("0x730", 0))
	return {
		"id": int(w.get("0x1e", -1)),
		"name": String(w.get("0x708", "")).strip_edges(),
		"kind": String(w.get("0x712", "")).strip_edges(),
		"type": int(w.get("0x780", 0)),
		"generation": int(float(w.get("0x762", 0))),
		"power": float(w.get("0x744", 0)),
		"radius": float(w.get("0x74e", 0)),
		"weight_lb": float(w.get("0x758", 0)),
		"empty_lb": float(w.get("empty_lb", 0)),  # a tank's own weight (ours, Modern IAF's data)
		# Ours, Modern IAF's data: what the store needs from another and gives (stores.rs unmet; a laser bomb, the pod).
		"needs": PackedStringArray(w.get("needs", [])),
		"gives": PackedStringArray(w.get("gives", [])),
		"pod": bool(w.get("pod", false)),  # ours, Modern IAF's data: a pod (sim.rs), kept by the Real jettison
		"jettison": bool(w.get("jettison", false)),  # ours: an A-A missile the Real jettison ejects (the AIM-7M)
		"drag": float(w.get("0x73a", 0)),
		"model": model,
		"model_path": String(paths.get(str(model), "")),
		# Models: Detailed (Gltf.STORES): the Hawk SAM shares the AGM-88's model and keeps the original.
		"detailed": String(w.get("0x708", "")).strip_edges() != "Hawk",
	}


## weapons.ibx: every section's values as floats (a trailing "f" dropped), keyed by its `type`.
func _load_ibx(path: String) -> void:
	var ibx := Settings.load_ibx(path)
	for section in ibx:
		var cur := {}
		for key in ibx[section]:
			var val: String = ibx[section][key].trim_suffix("f")
			if key == "type":
				motion[int(val)] = cur
			cur[key] = float(val)
		if section == "DEBUGDATA":
			debug = cur


## The weapons.ibx section of sub type `type` and generation `gen` (type code gen·1000 + type), else
## the default section of the sub type (generation 0); {} when neither exists.
func motion_for(type: int, gen: int) -> Dictionary:
	return motion.get(gen * 1000 + type, motion.get(type, {}))


func debug_param(i: int, default := 0.0) -> float:
	return float(debug.get("_debugParam%03d" % i, default))


func by_id(id: int) -> Dictionary:
	return weapons.get(id, {})
