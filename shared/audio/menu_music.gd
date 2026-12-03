# The front ends' menu music, shared by both games: its level from the Sound page (the music volume and Mute) and its
# fade when a mission loads (FUN_004edec0: the 1998 menu music fades out over 6 s). The 1998 game: menu/front_end.gd
# (Menu_M.wav), menu/credits_roll.gd; Modern IAF: menu/music.gd (its theme, modern-iaf/docs/sound.md §1.12).
extends RefCounted

## The fade's length at a mission load, s (FUN_004edec0).
const FADE_S := 6.0


## The music player's volume_db for the music volume `volume` (0..1) and Mute.
static func volume_db(volume: float, mute: bool) -> float:
	return -80.0 if mute or volume <= 0.0 else linear_to_db(volume)


## Fades `player` to -60 dB over FADE_S, then stops it. The tween is the player's own, so it lives as long as the
## player does (Modern IAF's sits on the tree's root and outlives the front end).
static func fade_out(player: AudioStreamPlayer) -> Tween:
	var fade := player.create_tween()
	fade.tween_property(player, "volume_db", -60.0, FADE_S)
	fade.tween_callback(player.stop)
	return fade
