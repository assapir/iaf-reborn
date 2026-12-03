# Modern IAF's music (docs/sound.md §1.12): the sting once at the start, then the main theme looped in the front end.
# A flight's start fades it out over 6 s, as the 1998 game's menu music (shared/audio/menu_music.gd); the front end
# starts it again. The player sits on the tree's root, so the fade outlives the front end's scene.
extends RefCounted

const MenuMusic := preload("res://shared/audio/menu_music.gd")
const THEME := "res://data/music/theme.ogg"
const STING := "res://data/music/sting.ogg"
## The player's node name under the root.
const NODE := "MenuMusic"


## The music's player (made on first use, on the root).
static func player() -> AudioStreamPlayer:
	var root := (Engine.get_main_loop() as SceneTree).root
	var p := root.get_node_or_null(NODE) as AudioStreamPlayer
	if p == null:
		p = AudioStreamPlayer.new()
		p.name = NODE
		root.add_child(p)
		p.finished.connect(_after_sting)
	return p


## The sting, once (the start's splash); the theme follows when it ends.
static func sting() -> void:
	_play(STING, false)


## The theme, looped with no gap at its seam. Keeps on when it (or the sting before it) already plays; a fade still
## running is called off and the theme starts again.
static func theme() -> void:
	var p := player()
	if _fading(p):
		p.get_meta("fade").kill()
	elif p.playing:
		return
	p.remove_meta("fade")
	_play(THEME, true)


## The flight's start: the music fades out (FADE_S) and stops.
static func fade() -> void:
	var p := player()
	if p.playing and not _fading(p):
		p.set_meta("fade", MenuMusic.fade_out(p))


## The music volume and Mute changed (the Sound page): the playing music follows, a fade keeps on.
static func apply() -> void:
	var p := player()
	if not _fading(p):
		p.volume_db = MenuMusic.volume_db(Settings.music_volume, Settings.mute)


## The sting's end: the theme follows, unless Fly faded the sting out (a looped stream never finishes).
static func _after_sting() -> void:
	if not _fading(player()):
		theme()


static func _fading(p: AudioStreamPlayer) -> bool:
	return p.has_meta("fade") and (p.get_meta("fade") as Tween).is_valid()


static func _play(path: String, loop: bool) -> void:
	var s := AudioStreamOggVorbis.load_from_file(Settings.disk_path(path))
	if s == null:
		return
	s.loop = loop
	var p := player()
	p.stream = s
	p.volume_db = MenuMusic.volume_db(Settings.music_volume, Settings.mute)
	p.play()
