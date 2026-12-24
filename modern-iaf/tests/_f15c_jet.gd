extends RefCounted
## For the tests and screenshots: the F-15C Baz as a plane to fly while the Jet list keeps it from the player
## (modern-iaf/docs/research/f15baz.md §9): its layout, which waits in tools/f15c/cockpit.json, in a cockpit folder of
## the temp directory, and the plane registered with this process's settings only.

const UNIT := 4  # the unit record f15c's number (modern-iaf/data/db/units/f15c.json)


static func register(s: Node) -> void:
	var dir := OS.get_temp_dir().path_join("modern-iaf-f15c-cockpit-dir")
	var own: String = s.converted(s.own_cockpits)
	var raam := own.path_join("f15i")
	for unit in DirAccess.get_directories_at(own):  # the other jets' beside it: the settings have one folder for all
		_copy(own.path_join(unit), dir.path_join(unit))
	_copy(raam, dir.path_join("f15c"))  # the moving map and the sprites are any jet's
	var lay: Dictionary = s.load_json(s.app_root().path_join("tools/f15c/cockpit.json")).duplicate(true)
	lay.MAPFRAME = s.load_json(raam.path_join("cockpit.json")).get("MAPFRAME", {})
	var out := FileAccess.open(dir.path_join("f15c/cockpit.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(lay))
	out.close()
	s._planes()  # read once; then the Baz beside the others
	s._sim_planes["f15c"] = {"unit": "f15c", "family": String(IafAirframe.family("f15c"))}
	s.own_cockpits = dir
	s._sim_airframes.clear()


static func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(f), to.path_join(f))


## Mission `m`'s player jet made the Baz.
static func rebadge(m: Dictionary) -> void:
	for e in m.entities.items:
		if String(e.get("0x2bc", "")) == "Player1":
			e["0x2c6"] = UNIT
