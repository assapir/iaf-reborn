# Modern IAF: sounds, voices and keys

**Terms:** AB = afterburner; Betty = the cockpit's recorded voice warnings; IPA = the International Phonetic Alphabet;
particle = one word file of a radio phrase (docs/radio.md §1); TTS = text to speech; VMS = the F-16's Voice Message
System; vrms = the RMS of the samples above 2 % of the peak (the pauses left out), in dB of full scale.

The sim plays its own sounds and voices and reads its own key table. All three are
authored in `modern-iaf/data/` and compiled by `iaf-sim own` into the files and shapes the shared readers already read
(`sound_table.gd`, `radio.gd`, `key_table.gd`). Nothing comes from the original game: every clip is an openly
licensed recording, a tone we computed or our TTS. The readers take these files under `Settings.own_dir()` and
`Settings.keys_file()`, which the sim's settings point at `converted/own/` (item A1).

| what | authored in | made by | compiled to (under `assets/`) |
|---|---|---|---|
| sound effects | `data/sounds/*.ogg`, `soundprop.json` | `tools/modern-iaf/sounds.py` | `converted/own/resource/soundfiles/soundprop.trx` + clips |
| voices, radio phrases | `data/sounds/voices.json` | `iaf-sim voices` (Kokoro, §5) | the same folder: `phrasetemplates.trx`, `phraseparticalsdata.trx` + clips |
| keys | `data/keys.json` | by hand | `converted/own/keys.json` |

```sh
cargo run --release -p iaf-setup --bin iaf-sim -- own        # or: all
VENV/bin/python -I tools/modern-iaf/sounds.py DL      # remakes the effects from the downloads in DL
IAF_KOKORO_PYTHON=VENV/bin/python cargo run --release -p iaf-setup --bin iaf-sim -- voices   # remakes the voices (§5)
```
`sounds.py`'s header gives its setup (a venv with numpy and scipy; ffmpeg with libvorbis); `tools/modern-iaf/kokoro_tts.py`'s
header gives Kokoro's (§5.3). A `voices` run makes only the clips whose input changed or that are missing (§5.5;
`--force` every clip, `--only` the clips it names; the six computed clips, `kch2`, `twr_pause`, `key_on`,
`key_off`, `radio_gap` and `wso_gap`, when `--only` names them, they are missing or their recipe changed). A clip is written
bit-exact and only when its bytes change. Kokoro's output may differ slightly between machines and versions (inferred).

## 1. The sound set
One clip per sound code the shared flight code plays (docs/sound.md §3–§5): 31 recordings from freesound[^fs] (CC0, the F-15s' three CC BY 4.0), nine
clips made from them (the afterburner's light-off, §1.2; the launches, bursts and chaff, §1.15) and 8 computed tones (with the JFS whine, §1.4). Each clip's source, author, licence and cut: [SOURCES.md](../data/sounds/SOURCES.md).
- **Format:** 22050 Hz mono Ogg Vorbis, quality 4 (about 45 kbit/s), named by code
  (`sfx_weapon_exploded_ost_bomb.ogg`); since 3 November 2026 (item E1c), before that 16-bit WAV. `sound_table.gd`
  opens a clip by its extension, and a name "x.wav" the code opens by name (`KCH2.WAV`, `EndWorld.wav`,
  `cock_g_02.wav`) falls back to "x.ogg". `iaf-sim own` refuses a clip in any other format. The scripts write the
  ogg directly; no WAV is kept in the repository.
- **Processing** (`sounds.py`): the cut; for a one-shot recording the lead-in cut to 10 ms before its onset; 5 ms fade
  in and 50 ms fade out, or for a loop the last 0.25 s cross-faded into the start (equal power); the tail below −50 dB
  of the peak cut; the level set as vrms; a soft limit at −1 dBFS.
  The recordings are freesound's HQ previews (Ogg Vorbis, 44.1 / 48 kHz): the original files need a login.
- **Onset:** the game plays a clip from its start, so a one-shot is heard with its picture only when its sound starts
  at the file's start (the explosion with the fireball, the flare's pop with the flare). The onset is where the clip's
  5 ms RMS envelope first reaches −12 dB of its peak (`sounds.py onset`). `tests/test_sound_onsets.py` fails a clip of
  a `once` row whose onset is more than 20 ms into the file. Two kinds of `once` clip are left out: `sfx_ab_light`,
  a swell that rises over 0.3 s by design (§1.2), and the speech clips, whose radio chain opens with its key click
  (the radio calls `voc_*` 0.1–0.3 s, Betty's `voc_bbetty_*` 19–34 ms).
- **Rows** (`soundprop.json`): the columns of docs/sound.md §1 by name (`category` engine / effect /
  speech, `play` loop / once, `3d`, `min_m` / `max_m`, `volume_in` / `volume_out`, `channel`). The launches,
  the bursts and the chaff have sub codes of their own (§1.15), the F-15s' engine loops the sub `F15` (§1.16). The 1998
  weapon sub codes (`OST_…`) share clips by kind; the original game's "Extra sounds" plays those rows. `SFX_DRY_THRUST` and `SFX_AFTERBURNER_THRUST` (AB stages 1 and 2) share the AB loop, which the sim plays at
  its own pitch (§1.2); `SFX_AB_LIGHT` is the sim's own row for the light-off, `SFX_JFS` for the JFS whine (§1.4). Our values (inferred): the engine at 0.6
  in the cockpit, the gear and flaps at 0.75, explosions heard to 3 km.
- **By name** (`soundprop.json` `by_name`): the files the shared code opens by name, not by code: `cock_g_02.wav`
  (the G strain, `g_effects.gd`), `endworld.wav` (the map edge, `terrain_view.gd`), `kch2.wav` (the radio click,
  `radio.gd`), `key_on.ogg` and `key_off.ogg` (the keyed quiet around a radio call, §5.2), `radio_gap.ogg` (0.6 s before the
  tower's reply, §5.2) and `wso_gap.ogg` (0.5 s after each call of the F-15I's WSO, `wso.gd`, §3.2). `g_effects.gd`'s `cock_bty_over.wav` is left out: the VMS has no Over-G voice, so it stays silent.
- **Silent on purpose:** a code with no row plays nothing (`flight_sounds.gd play`): Betty's missile, Over-G and
  spin calls (§3).
- `SFX_WIND` (§1.6) and `SFX_DOOR_CLOSE` (§1.7) play in the sim since 9 November 2026; `SFX_DOOR_OPEN` since 13
  November 2026, when the canopy switch goes back off ([cockpit.md](cockpit.md) §5.2 "Both ways").

### 1.1 Listening notes
Measured, not heard: a human listening pass at game volume is still open. Every clip below has no clipped sample,
less than 0.4 s of near-silence at its ends, and (loops) no seam as Godot plays it (§1.10). The
original's clips of the same codes were measured for level only: ours are mostly within 3 dB.

| clip | s | vrms dB | peak dB | listen for |
|---|---|---|---|---|
| `cock_g_02` | 3.18 | -22.0 | -11.6 | a man's effort grunts for the G strain; check it does not sound comic |
| `sfx_ab_light` | 1.20 | -19.0 | -8.1 | the light-off thump under the rising burner (§1.2) |
| `sfx_afterburner_thrust` | 3.00 | -8.3 | -1.0 | two RNLAF F-16s taking off, equalised and flattened (§1.2) |
| `sfx_aircraft_exploded` | 2.07 | -11.3 | -1.0 | a DoD video blast |
| `sfx_aircraft_fired_weapon_ost_bomb` | 0.38 | -14.4 | -1.3 | a metal clonk as the rack release |
| `sfx_aircraft_fired_weapon_ost_flare` | 0.72 | -14.0 | -4.5 | a vintage flare gun; the shells falling to the floor may be in the cut |
| `sfx_aircraft_fired_weapon_ost_gunbullet` | 1.09 | -12.0 | -2.9 | M61A2 burst loop at 100 rounds a second (§1.5): check for a rhythm break at the seam |
| `sfx_aircraft_fired_weapon_ost_heatmissile` | 3.00 | -13.3 | -1.1 | a ground anti-tank launch (§1.15) |
| `sfx_button` | 0.26 | -20.0 | -2.5 | a guitar-pedal toggle; longer than the original's 30 ms click |
| `sfx_door_close` | 4.25 | -18.0 | -2.7 | cut by the loudness envelope only; check the lock thump is in it |
| `sfx_door_open` | 3.71 | -18.0 | -4.2 | the canopy motor's second run (§1.7; USC vintage optical recording, noisy) |
| `sfx_door_close_f15` | 9.84 | -19.7 | -1.2 | the F-15I's hydraulic canopy closing (§1.7): check the repeats of the run are not heard as a rhythm |
| `sfx_door_open_f15` | 9.85 | -19.7 | -1.2 | the F-15I's canopy unlocking and opening (§1.7) |
| `sfx_entity_fired_weapon_ost_gunbullet` | 1.25 | -14.0 | -8.8 | Phalanx burst as the AI's gun and AAA |
| `sfx_fire_extinguisher` | 1.19 | -17.2 | -1.2 | one burst of a real extinguisher |
| `sfx_flaps` | 2.50 | -14.0 | -2.2 | 3 dB quieter than the original's; a steady motor, cut at 2.5 s with a fade |
| `sfx_jfs` | 1.00 | -20.0 | -9.0 | our JFS whine (§1.4): check it does not sound like an organ |
| `sfx_afterburner_thrust_f15` | 3.00 | -8.9 | 0.0 | the F-15s' burner (§1.16): check the highs are not harsh from outside |
| `sfx_start_engine_f15` | 6.00 | -13.8 | -3.3 | F-15s' idle (§1.16): check no ramp hum is left, and its pitch at 1.3 |
| `sfx_jfs_f15` | 3.00 | -20.0 | -7.9 | an F-15's JFS running free on the ramp (§1.4), looped |
| `sfx_ir_lock` | 1.00 | -16.0 | -14.5 | our lock tone |
| `sfx_ir_seek` | 1.00 | -18.0 | -15.4 | our growl; compare with a real AIM-9 tone |
| `sfx_landing` | 0.10 | – | – | silence (engine off) |
| `sfx_landing_gear` | 4.00 | -10.1 | -1.1 | 3 dB quieter than the original's; recorded for a flight sim (Aces High II) by its author |
| `sfx_object_specific_ost_bomb` | 3.00 | -24.0 | -13.7 | a falling whistle looped: may sound odd when it repeats |
| `sfx_object_specific_ost_heatmissile` | 3.00 | -20.0 | -10.8 | rocket roar loop for every missile's flight |
| `sfx_screech` | 2.65 | -16.7 | -1.0 | a metal sheet scrape for a belly landing |
| `sfx_speed_breakes` | 1.29 | -18.3 | -1.1 | a forklift's hydraulics: check it reads as an air brake |
| `sfx_speed_breakes_loop` | 6.00 | -20.0 | -8.8 | KC-135 camera wind (also SFX_WIND): check it is not too hissy in the cockpit |
| `sfx_splash` | 2.17 | -13.0 | -1.0 | a mix of CC0 splashes |
| `sfx_start_engine` | 3.00 | -14.0 | -2.4 | a parked F-16's idle; check it still sounds right pitched up to 1.375 at full dry power |
| `sfx_touchdown` | 0.45 | -13.0 | -2.4 | an airplane tyre skid with a 60 Hz thump (§1.8) |
| `sfx_warning_wrn_aoa` | 1.00 | -24.0 | -20.9 | our beeps, 7 dB louder than the original's quiet tone |
| `sfx_warning_wrn_master` | 0.45 | -20.0 | -16.9 | ours; the original had no file |
| `sfx_warning_wrn_missile_launch` | 1.00 | -20.0 | -17.0 | our warble |
| `sfx_warning_wrn_new_guy` | 0.35 | -24.0 | -20.8 | our three beeps, much louder than the original's (-38 dB) |
| `sfx_weapon_exploded_ost_bomb` | 1.68 | -10.3 | -1.1 | 1.7 s, shorter than the original's 5.5 s: may need a longer rumble |
| `sfx_weapon_exploded_ost_gunbullet` | 0.44 | -12.5 | -1.1 | coins on a music stand pitched down (bullet hits) |
| `sfx_weapon_exploded_ost_rocket` | 0.85 | -14.9 | -1.0 | a firework bang for rocket, chaff and flare bursts |
| `sfx_weapon_hit_target` | 3.60 | -14.9 | -1.0 | a debris crash |

### 1.2 The afterburner against a real F-16
9 November 2026 (the Mac play test's finding 27: "is the AB start really sound like that?"). Measured with ffmpeg and
numpy / scipy, not heard: spectrograms, 50 ms level envelopes and the time to 10 % and 90 % of each step, on three
references:
- an F-16 engine run with the afterburner in a hush house[^hush]: three light-offs and four cuts at close range (the
  camera's microphone clips 14 % of the burner's samples, so its steps are a lower bound);
- an F-16's afterburner take-off at Oshkosh 2021[^osh];
- two RNLAF F-16s taking off at Leeuwarden, two CC0 recordings[^rr1][^rr2].

The engine model behind the references is open (the F-16 flies the F100 or the F110). The two videos are references
only: nothing of them ships, and their audio was deleted after the measurements. FlightGear's F-16 sounds were not
compared (open).

**When the sound changes.** The shared code swaps the engine loop when the flight model's afterburner stage changes
(docs/sound.md §3): stage 1 (minimum burner) at the AB detent, stage 2 above 87.5 % throttle. The sim's 6-DoF
engine ([flight-model.md](flight-model.md) §9.7) reports stage 1 once its power passes military and stage 2 at 75 %
power, about 0.1 s later with the throttle at maximum, so the burner sounds as soon as the core is at military. The
real engine's light-off delay after the detent is open: no reference shows the throttle.

**What differed** (before = the sim until this change, after = now; `measure.py` in the review folder, below):

| | references | before | after |
|---|---|---|---|
| light-off: the level's rise, onset to 90 % | 1.2–2.4 s (hush house) | 0.2 s | 1.3 s |
| light-off: the rise | 11–15 dB (hush house), 14 dB (Oshkosh) | 3 dB | 6 dB |
| light-off: the swell below 150 Hz over the steady burner | 1–3 dB, at 0.3–1 s | none (the loop's own 3 dB wobble) | 3.7 dB |
| cut: the level's fall, onset to 90 % | 0.8–1.0 s | at once | 0.7 s |
| cut: the fall | 12–15 dB | 2 dB | 6 dB |
| the burner's power below 150 Hz / 150–1500 Hz / above 1.5 kHz | −13 / −1 / −9 dB (hush house), −17 / 0 / −16 dB (Leeuwarden), −2 / −6 / −10 dB (Oshkosh) | −2 / −5 / −13 dB | −10.5 / −1 / −11 dB |
| the burner's spectral centroid | 700–800 Hz (Oshkosh 470 Hz) | 380 Hz | 510 Hz |
| the loop | steady | a pulse every 2.1 s (a 2.5 s cut of a fading recording played at 1.2) | steady |

- **The thump.** At light-off the hush house shows the burner rising over one to two seconds, with the band below
  150 Hz swelling 1–3 dB over its steady level, not a sharp bang (inferred: the zones fill one after the other,
  [flight-model.md](../../docs/flight-model.md) §10.2). The sim swapped loops in one frame with no swell.
- **The rumble.** The old loop (a turbojet afterburner of unnamed type, played 3 semitones up) put most of its power
  below 150 Hz: a boom. Two of the three references put it at 150–1500 Hz: a tearing roar. The Oshkosh video's power
  below 150 Hz is likely wind on its microphone (inferred).
- **The level against the dry engine.** Outside, the references jump 11–15 dB at light-off; the sim's burner was 2 dB
  over its dry loop. The level in the cockpit is open (no recording).
- **The cut's tail.** The references fall over about a second; the sim cut at once, with the old loop restarted.

**What the sim does now** (`Settings.ab_sound_real()`, true in the sim, false in the original game, whose rule and
clips are unchanged; `flight_sounds.gd`):
- the burner loop is a cut of the Leeuwarden take-off[^rr1] at its closest pass, 16.5–19.5 s, the band below 150 Hz
  down 12 dB and above 1.5 kHz up 16 dB (the recording was made far down the runway, where the air takes the highs
  and the ground adds rumble: inferred), then flattened over 0.5 s so it does not pulse; played at its own pitch for
  both stages, with no restart from stage 1 to stage 2;
- at light-off the burner rises from 12 dB under its level over 1.5 s (smoothstep) while the dry loop fades out over
  the same time, and `sfx_ab_light` plays: the burner's band below 150 Hz under a swell that peaks at 0.3 s and ends
  at 1.2 s;
- at the cut the dry loop starts at once and the burner fades out over 1.3 s (raised cosine) on a second player,
  from the level it had (a cut during the rise fades from that lower level); lit again while that tail fades, the
  burner goes on from the tail's place in the loop and rises from the tail's level;
- the burner loop is set 6 dB over the dry loop (−8 and −14 dB vrms; the dry loop 2 dB quieter than before), a step
  between the references' outside jump and no change (inferred, open for the cockpit).

Before / after renders of the same throttle moves (dry at military, the burner at 3 s, the cut at 9 s), their
spectrograms, the references beside them and the spectra are in the review folder
(`~/.claude/iaf-2026-pages/sound/`, notes.md lists the files). Checks: `test_mvp.gd` (the sim's rule), the original's
`test_sounds.gd` (its rule, no thump, no tail).

### 1.3 The core sounds against real references (Approvals item A12)
9 November 2026. The same method as §1.2: each sound the sim plays, its clip, the code that plays it and its timing,
measured against references with ffmpeg and numpy / scipy, not heard. The YouTube references are for comparison only:
nothing of them ships, and their audio was deleted after the measurements. The fixes are the sim's alone: the shared
code takes them through `Settings.core_sound_real()` (true in the sim, false in the original game, whose rule and
clips are unchanged; `test_sounds.gd` checks that). Before / after renders, their spectrograms and the reference
figures are in the review folder (`~/.claude/iaf-2026-pages/sound/core/`, notes.md lists the files).

| sound | what differed (before) | the reference | now |
|---|---|---|---|
| the dry engine (§1.3) | the idle recording played 4.2 semitones up at idle (pitch 1.275) and 1.375 at military: 8 % from idle to military, at one level | an F-16's spool tone at 2.8 kHz at idle rises past 6 kHz on the run-up[^hush]: at least 2× | its own pitch at idle, 1.3 at military; 6 dB quieter at idle |
| the start (§1.4) | from the first crank the idle loop at pitch 1.13–1.18, at full level; no JFS, no light-off | the JFS whine: partials at 2126, 3252, 4247, 5259, 6401 Hz, 20–30 dB over the broadband, rising from half that pitch over about 15 s[^start] | the JFS whine, the engine's pitch and level by its RPM, a light-off thump, the JFS winding down at the generators |
| the gun (§1.5) | 48 rounds a second (the recording's own rate) | 105 rounds a second, two F-16 firing videos[^gun1][^gun2]; the M61A1 fires 6,000 a minute | 100 rounds a second |
| the wind (§1.6) | silent (no caller) | open: the cockpit videos' sound is the intercom | the KC-135 wind loop, its amplitude as the dynamic pressure |
| the canopy (§1.7) | silent (no caller); the opening clip was the library's spoken slate | the F-15: TO 1F-15E-1 p. 1-155, a hydraulic actuator and sill latches | the closing plays at the checklist's canopy step (the F-16s: as the canopy starts down, [cockpit.md](cockpit.md) §5.6); the opening clip is the motor; the F-15I has its own hydraulic run and latch |
| the touchdown (§1.8) | a bicycle brake's squeal: two tones at 1.6 and 3.3 kHz, 0.55 s | an airplane tyre skid (CC0[^skid]): broadband 0.2–4 kHz, 0.35 s | that skid with a 60 Hz thump under it, 0.45 s |
| gear and flaps | the gear clip (a flight-sim recording) runs 3.5 s against the sim's 3 s gear travel; the flaps clip is a steady motor whine, its centroid at 3.8 kHz | open: no usable recording | unchanged (open) |
| the tower's key clicks | none: a call's particles played alone | a tower frequency on a scanner[^mco] | the radio's keyed quiet, §5.2 |

**The dry engine.** `flight_sounds.gd` plays `sfx_start_engine.ogg` (a parked F-16's idle) below the burner. The
original's rule pitches it as (RPM + 0.5) × 0.25 + 1 (FUN_004c3e00), so the sim's idle (60 % RPM) played at 1.275
and military at 1.375. Now: pitch 1 at idle, rising linearly to 1.3 at military; the level 6 dB under the row's at
idle, rising linearly in dB to the row's at military, so the burner's step over military (§1.2) stays 6 dB. The
real spool tones rise at least 2× from idle (hush house[^hush]); a broadband loop pitched that far sounds like a
cartoon, so 1.3 is a middle (inferred). The idle-to-military level step in the cockpit is open; 6 dB is inferred.

### 1.4 The start
The sim's start by keys (training.md §7.1): the JFS cranks the engine 0 → 20 % RPM in 15 s, the throttle to idle,
the light-off 5 s later, 20 → 60 % in 15 s, the main generator at 52 %. Before, the engine loop started with the
crank at pitch 1.13 and full level. Two F-16 start videos[^start][^kf16] show the JFS whine first: a set of
partials, the strongest at 2126 Hz and 3252 Hz, rising from about half their pitch over 8–15 s, then steady while the
engine spools. Now:
- **The JFS:** `sfx_jfs.ogg`, computed (`sounds.py` `jfs`): those five partials (and a weak 1063 Hz) at their
  measured levels, wandering 0.3 % in speed, on 1/f noise above 300 Hz. It spools from half pitch over 10 s (between
  the references' 8 and 15 s) while the start runs, and winds down over 3 s (the reference's fall takes 3–4 s[^start])
  once the RPM reaches 52 %, the main generator on line[^f16net]: the generators coming on line are heard as the JFS
  winding down (inferred). The F-35I's IPP plays the same whine (inferred).
- **The engine:** below idle the loop's pitch is RPM / 60 % (at least 0.3) and its level falls as (RPM / 60 %)^1.5:
  14 dB under idle at 20 % (inferred).
- **The shutdown** (the throttle to OFF, training.md §7.2): no sound of its own. The RPM's run-down drives the same
  loop: its pitch falls with the RPM to 0.3 at 18 % and its level as (RPM / 60 %)^1.5, so the engine pitches down and
  fades over about 20 s and goes silent at the stop (inferred). A restart plays the JFS whine again.
- **The light-off:** `SFX_AB_LIGHT` (the burner's low thump, §1.2) 6 dB down as the engine lights (inferred: the
  references' level rises about 6 dB over several seconds there, with no sharp bang).
- **The F-15I:** one JFS starts both engines in turn (TO 1F-15E-1 p. 1-9, 2-7). Its sound is `sfx_jfs_f15.ogg`, an
  F-15's JFS running free on the ramp (daveincamas, freesound 221664, CC BY 4.0: 2-5 s, the steadiest stretch of its
  1648 Hz tone). It plays while the JFS runs, from the first start until both engines run or its switch goes OFF (`IafFlightSounds.jfs_twin`): its
  pitch dips 12 % over 0.8 s as the clutch takes each engine, stays 8 % higher while it turns an engine, and returns
  to its free pitch between the two starts (inferred). Each engine has its own loop by its own RPM (the flight's
  `twin_rpm`) and afterburner stage (`twin_ab`), each 3 dB down so the pair at the same RPM is as loud as one loop, and
  its own light-off thump; the burner's own light-off and cut tail are the right loop's.

### 1.5 The gun
`player_weapons.gd` loops `SFX_AIRCRAFT_FIRED_WEAPON` / `OST_GUNBULLET` from the first round to the trigger's
release. The clip (Seidhepriest's M61A2 recording) repeats 48.4 times a second: half the M61A1's 6,000 rounds a
minute. Two F-16 firing videos[^gun1][^gun2] buzz at 105 rounds a second. `sounds.py` `gun_rate` now finds each shot
on the recording's envelope and lays it down every 220 samples (100.2 a second) under a Hann window two periods long
(pitch-synchronous overlap-add): the shot keeps its sound, only the rate changes. The loop's cross-fade starts on a
shot. Its centroid moved from 716 to 848 Hz (the references: 311–675 Hz). Open: the barrels' spin-up (about 0.4 s)
and wind-down; the AI's gun (a Phalanx at 79 a second) is unchanged.

### 1.6 The wind
`SFX_WIND` had a row and no caller. Now, from 30 kt, the sim loops it (the KC-135 recording the air brake also uses)
with its amplitude as the dynamic pressure, (KCAS / 450 kt)²: 12 dB under its row's level at 225 kt (inferred: the
pressure under a turbulent boundary layer grows with the dynamic pressure). Since 9 November 2026 (A13) the amplitude
stops at the row's level from 450 kt: without the cap it was 8 dB over at 700 kt. Open: the cockpit's own wind
spectrum, and the air brake's loop over it. The cockpit's level: §1.9.

### 1.7 The canopy
`SFX_DOOR_CLOSE` (craigsmith's USC recording of a jet's canopy closing, its 4 s motor run to the lock) now plays at
the start-up checklist's canopy step (`sim_flight.gd`). `sfx_door_open.ogg` was the recording's first 4 s, the
library's spoken slate (speech formants every 0.3 s); it is now the motor's second run (21.25–25 s), still with no
caller. On the F-16s each run of the canopy plays one door sound; the sound stops when the run stops or turns, so
short taps of the canopy switch never stack it (§5.6 of [cockpit.md](cockpit.md)). Open: a real F-16 canopy's run time (the references could not separate it from the ground power).

The F-15I's clamshell canopy moves on a hydraulic actuator and locks on latches along the sill (TO 1F-15E-1
p. 1-155). Its door sounds are the rows `SFX_DOOR_CLOSE` / `SFX_DOOR_OPEN` with sub `F15` (the airframe's
`canopy_sound`): nuckan's hydraulic run (freesound 212941, CC0) repeated over the canopy's 10 s travel, the closing
ending on a latch with a 60 Hz sill thump, the opening starting on the unlock (inferred). Each move of the canopy
handle plays one; a move before the run ends stops the last one.

### 1.8 The touchdown
`flight_sounds.gd` plays `SFX_TOUCHDOWN` when the wheels touch with the gear down. The clip was a bicycle tyre's
squeal: two steady tones at 1.6 and 3.3 kHz for 0.55 s. Now it is craigsmith's USC airplane tyre skid[^skid]
(0.15–0.6 s): broadband 0.2–4 kHz, 0.35 s, with a 60 Hz thump falling over 0.12 s under it, the struts (inferred).

### 1.9 The cockpit sound model (Approvals item A13)
9 November 2026 (the user, after A12: the gun sounded too loud for inside the canopy). A pilot in a closed F-16
cockpit hears two kinds of sound. The radio, Betty and the cockpit's tones come through the helmet's earphones. Every
other sound comes from outside. It passes through the canopy and the helmet's ear cups, and those take away more of
the highs than of the lows. The sim plays it that way when `Settings.cockpit_sound_model()` is true (in the sim; false
in the original game, whose buses and volumes are unchanged; `test_sounds.gd` checks that).

**What the sources say.**
- Fighter cockpits are loud: 97–106 dB(A) in the cockpit and 83–100 dB(A) at the ear canal in flight, with the
  helmets taking 10–21 dB(A) in flight as in the lab (Finnish Air Force pilots)[^kuronen]; 110 dB(A) in another
  fighter cockpit[^cn]. The airflow over the canopy (its boundary layer) is a main source, which at high speed can
  matter more than the engine[^kus]. Above 88 dB(A) noise interferes with speech in a cockpit[^ac20].
- The HGU-55/P's ear cups (passive, the lab mean, ANSI S12.6 Method A)[^gentex]:

| octave | 125 | 250 | 500 | 1k | 2k | 4k | 8k Hz |
|---|---|---|---|---|---|---|---|
| attenuation, dB | 17.8 | 18.9 | 25.1 | 37.5 | 42.2 | 53.0 | 52.2 |

- The F-16A's canopy is one piece of polycarbonate about 0.75 in (19 mm) thick[^canopy]. No measured transmission loss
  of it was found (open). Ours is the field-incidence mass law, 20·log10(f·m) − 47 dB with m = 22.9 kg/m², capped at
  35 dB (inferred: above that the frame and the structure carry the sound around the glass): 22, 28, 34, 35, 35,
  35 dB from 125 Hz to 4 kHz.

**The model** (`iaf_flight::cockpit_sound`, its bridge `IafCockpitSound`, `sound_buses.gd`):
- **The loss.** Canopy plus ear cups: 40, 47, 59, 73, 77, 88 dB from 125 Hz to 4 kHz. Its overall size does not
  matter in a game's mix, only its shape: one low-pass, 12 dB per octave at 166 Hz with Q 0.5, fits the shape within
  2.9 dB RMS from 125 Hz to 4 kHz (`lowpass_fit`; the clips are 22050 Hz, little energy above that). Godot plays it
  as `AudioEffectLowPassFilter` with `db` = FILTER_6DB (Godot's one-biquad setting, 12 dB per octave) and resonance
  0.5 (its Q).
- **The classes.** Each sound code is in one class (`class_of`; unknown codes are world):

| class | sounds | level from the cockpit | set by |
|---|---|---|---|
| inside | Betty, the radio and its key clicks, the warning and seeker tones, the switches, the G strain | unchanged | — |
| engine | the engine loops, the burner and its light-off, the JFS | +6.9 dB | the dry loop at military 6 LU under the radio (−19 LUFS; inferred: speech over the noise) |
| airframe | the wind, the air brake, the gear, the flaps, the canopy's motor, the touchdown, the screech, hits on the jet, the extinguisher | +10.4 dB | the wind at 450 kt as loud as the engine at military (inferred) |
| weapons | the own gun, launches, releases, flares | −2.5 dB through a 700 Hz low-pass | the gun 5 dB over the engine and the wind at 450 kt (the reference below) |
| world | explosions, the AI's guns and engines, the missiles in flight | +6.9 dB | the engine's path (the clips' outside levels are balanced already) |

- **The weapons' path.** The M61 sits in the fuselage under and left of the pilot, so its sound comes mostly through
  the structure, not the canopy. The weapons play through the same filter at 700 Hz (inferred), which keeps the gun's
  buzz.

  The levels are over 0 dB because the low-pass takes most of a clip's loudness. They were set by measuring the
  clips through the low-pass with ffmpeg's EBU R128 (`render.py` in the review folder).
- **The buses.** An outside sound plays on `IafCanopy_<class>_<category bus>`, made on first use: the low-pass, the
  class's level (an amplify effect) and a hard limiter after it (an own hit or explosion through +7–10 dB would
  clip; a bus's own volume comes after its effects, so the level is an effect), sent on to its category bus,
  so the Settings' volumes still apply. An outside row plays at its outside volume (`volume_out`) both ways: the
  bus gives the cockpit's level, so the rows' inside volumes (the engine's 0.6) are not used.
- **The view.** `flight_sounds.gd` tells `SoundBuses.set_view()` the view every frame. From an external view (chase,
  F10, the outside cameras; `terrain_view.in_cockpit` false) the canopy buses bypass their effects at 0 dB: every
  sound at its row's outside volume, unmuffled.

**The gun against a cockpit recording.** The F-16 videos found carry the intercom (HUD tapes) or the outside (ground
films). An F-15D back-seat video[^f15d] has the cockpit's own sound: two bursts of about 1 s at 101–102 rounds a
second (the M61A1). Each rises over the 2 s before it by +4.8 and +3.1 dB broadband (RMS), +7.1 and +3.8 dB below
600 Hz, +1.9 dB from 500 Hz to 4 kHz: the gun is a low buzz just over the noise. The sim's burst over the engine at
military and the wind at 450 kt rose +5.7 dB, at full brightness. The first A13 render put the gun on the canopy's
166 Hz curve at +1.1 dB: +4.1 dB broadband, but +0.7 dB from 300 Hz to 2 kHz and no 100 Hz line in the envelope. The
broadband rise was the low rumble, and the user's verdict was "the gun can't be heard at all". Now, through 700 Hz at
−2.5 dB, the burst rises +4.8 dB broadband (the reference's upper burst) and +4.3 dB from 100 Hz to 2 kHz (4th-order
band-pass, where its buzz lives), with its 100 Hz line back. The F-15's gun is in the
right wing root, the F-16's in the left strake behind the cockpit, so the F-16's may be louder (open). The video was
used for measurement only; its audio was deleted after.

**Before and after** (the review folder `~/.claude/iaf-2026-pages/sound/cockpit/`, notes.md lists the files):

| render | before | after |
|---|---|---|
| the engine at idle / military | −23.5 / −18.5 LUFS | −28.1 / −25.0 LUFS, low-passed |
| the gun over the engine and the wind at 450 kt, broadband / 100 Hz–2 kHz | +5.7 / +5.4 dB | +4.8 / +4.3 dB (first A13 render: +4.1 / +2.7, inaudible) |
| the wind at 300 / 600 kt | −27.1 / −15.1 LUFS | −32.1 / −25.0 LUFS (capped) |
| a radio call (−19.1 LUFS) over the engine at military and the wind at 300 kt | the noise 1.2 LU over the call | the call 5.2 LU over the noise |

Open: the canopy's real transmission loss; the helmet in flight (the lab figures and the shape only); the cockpit's
air-conditioning hiss (not played); the engine and wind levels by ear (the user's listening, A13).

### 1.10 The loop seams
11 November 2026. Every clip the sound table plays as a loop (12 clips: the dry engine, the burner, the JFS, the
air brake's and the wind's airflow, both guns, the missile's and the bomb's flight, the two IR tones, the AoA and the
launch warnings) was played through Godot's own Ogg decoder (`AudioStreamPlayback.mix_audio`, the mix rate at the
clips' 22050 Hz) for three turns and measured at the loop point against the rest of the clip: the sample step, the
step of the slope, the energy above 5 kHz in 3 ms windows (a click), the level of the 50 ms on each side and the
spectrum of the 23 ms on each side. Measured, not heard.
- **Godot loops at the Ogg's end granule.** `flight_sounds.gd _looped` sets `loop = true` (no loop offset); Godot
  plays each turn at exactly the clip's length (the last page's granule) and repeats it sample for sample, so
  Vorbis's block padding never plays. ffmpeg, by contrast, drops the last 256 samples of a clip held in a single audio
  page (`sfx_warning_wrn_missile_launch`, `sfx_landing`): a measurement through ffmpeg shows a seam Godot does not play.
- **The recorded loops** (`sounds.py finish`): the cut ends where the cross-fade's tail begins, so the loop point
  is the recording's own continuous signal; their steps at the loop point lie inside the clip's own spread. The
  M61's buzz keeps its 10 ms shot grid through the cross-fade (its peaks jitter by a few ms mid-fade, where two shots'
  waveforms sum).
- **`sfx_warning_wrn_aoa` clicked:** its first beep began at half level, the 4 ms ramp's first half cut off at the
  clip's start, so the energy above 5 kHz at the loop point was 6.3 times the clip's largest elsewhere (its other
  beep onsets). `sounds.py beeps(loop=True)` now wraps the ramp around the clip's end: 0.93 times, like the other
  onsets; the level and the beeps are unchanged.
- **The engine's changes** (§1.2, §1.9) do not click: the dry loop's pitch and gain are continuous in the RPM, the
  burner's rise and the tail's fade are per-frame volume steps Godot ramps across each mix, and a swapped loop goes
  on in the tail player from its own place.

The review folder `~/.claude/iaf-2026-pages/sound/loops/` holds the plot and `before_` / `after_` clips. While at it:
`sounds.py ogg()` clipped the 16-bit samples `finish` hands it to ±1, which would have written every clip as a
square wave on the next run; it now writes them as they are (the committed tones remake bit for bit).

### 1.11 The switch clicks
Every panel switch, knob and button the pilot works plays `SFX_BUTTON`, the game's one click (the game has no
separate toggle, knob or push-button clip), once a move:
- a key or a joystick button (`terrain_view.gd` `_hand_press`; a held switch, MPO, on its press);
- a click in the 3D cockpit (`cockpit3d_controls.gd` `put` for the panel's switches, the JFS switch and the canopy
  among them; `_send` for the controls that only send a command: the INS knob, the AVIONIC POWER and SNSR PWR
  toggles, HUD_MODE, the F-35I's IPP).

Which commands click is one rule in Rust, `iaf_flight::cockpit_sound::switch_sound` (bridge
`IafCockpitSound.switch_sound`): the start-up card's switches (commands 210–215, 219; 212 is the F-35I's ENG switch,
the F-16's throttle step plays none), the fuel and brake switches (270), the HUD and display panels, the CMDS's knobs,
the autopilot's switches and the rest of the panels. The stick's and the throttle's switches (SPD BRK, the TMS, the
trim, the paddle, DGFT), the continuous wheels (SYM, MFD BRT) and the gear handle (its own sound) play none. A command
that plays its own click (the ICP's keys) plays only that one. The 1998 game's commands play none here: it keeps the
original exe's clicks.
`modern-iaf/tests/test_one_click.gd` checks a start-up key (Ctrl + B) and the INS knob sound once.

### 1.12 The music
The sim has its own music, approved by the user (Approvals A152 and A299): a main theme and a short sting,
both in `modern-iaf/data/music/`.
- **The theme** (`theme.ogg`, 3:44, Ogg Vorbis 48 kHz stereo) loops in the front end on every screen: the Hangar,
  the missions, the briefing, Arming, Preferences, the Debrief, the Pilot log. The file is a seamless loop, its seam
  at its start and end, so Godot repeats it with no gap (`AudioStreamOggVorbis.loop`).
- **The sting** (`sting.ogg`, 12 s) plays once at the start, as the splash gives way to the Hangar
  ([front-end.md](front-end.md), the intro); the theme follows when it ends; Fly during the sting fades it out. A `--mission` start plays neither.
- **Fly** fades the music out over 6 s and stops it, as the 1998 game fades its menu music when a mission loads
  (FUN_004edec0, `shared/audio/menu_music.gd`). Back in the front end, the theme starts again from its start.
  The pause menu over a frozen flight plays no music.
- **Level:** the music plays on the Master bus at the music volume (`Settings.music_volume`, 1.0 by default), silent
  with Mute. The Sound page's Music slider (its first row, as on the 1998 Sound page) sets that volume and saves it;
  the playing music follows the slider and the Mute switch at once (`music.gd` `apply()`), a fade running keeps on.
  The level is the player's own (`shared/audio/menu_music.gd` `volume_db`, the 1998 front end's music level), not a
  bus: the fade at Fly moves the same player volume.
- **Code:** `modern-iaf/menu/music.gd` (the player sits on the tree's root, so the fade outlives the front end) over
  `shared/audio/menu_music.gd`, which the 1998 game's front end and credits roll use for the same level and fade.
- **Made by** `tools/modern-iaf/music/theme.py` from our own MIDI (`theme.mid`, `sting.mid` beside it), rendered with
  FluidSynth and the FluidR3_GM SoundFont (Frank Wen, MIT), with synthesised booms, risers and a sub pulse, a
  convolution hall, mastered to −14 LUFS with a look-ahead limiter. Key D minor, 135 BPM, 126 bars; its header gives the form and the
  setup. The research behind it (other flight games' menu themes, how ours differs): [research/theme-music.md](research/theme-music.md). `python3 -I theme.py OUT [sting]` remakes both (or the sting only, bit for bit); `measure.sh` gives their
  loudness and waveform pictures, and fails if the limiter's gain jumps.
- **Measured** (the `.ogg` files):

  | | Theme | Sting |
  |---|---|---|
  | Loudness | −14.0 LUFS | −14.3 LUFS |
  | True peak | −2.0 dBFS | −2.2 dBFS |
  | Samples at full scale | 0 | 0 |
  | Limiter's largest gain step from one sample to the next | 0.005 dB | 0.002 dB |

  The low pulse is a pure sine, and each note fades to silence. At the loop point the step from the last sample to
  the first (0.006) is smaller than the largest step within the last half second (0.012).
- **Licence:** our own work, CC BY-SA 4.0 (`modern-iaf/data/music/LICENCE.txt`). The game ships the rendered audio,
  not the SoundFont.

### 1.13 The stations' identification
The headset has the localizer's and the TACAN's Morse letters (`iaf_avionics::ident`, played by `flight_sounds.gd`
`_nav_tones`): the localizer on 1020 Hz, the TACAN on 1350 Hz, sent once for each three of the localizer's[^aim-ident].
The localizer repeats every 10 s and the TACAN every 30 s, at about seven words a minute (inferred, inside the 30 s and
40 s that a national regulation allows at most[^caab-ident]). The letters are inferred: the bases' real ones are not
public, so a TACAN sends two letters from the base's ICAO indicator and a localizer an I before them.

- **The localizer** is heard within 18 NM of the runway to 10° of its course and within 10 NM to 35° (inferred): in the
  F-15s with an ILS steer mode selected ("during ILS operation", TO 1F-15E-1 p. 1-132), in the F-16s with their ILS
  knob on.
- **The TACAN** is the station tuned, in its reach.
- **The levels** are the ILS and TACAN volume knobs'; the Baz's panel has no TACAN volume, so it stays at full.
- **The mode 4 reply tone** (the F-15s' reply switch at AUDIO, TO 1F-15E-1 p. 1-121) is 1,000 Hz (inferred).

Tests: `ident.rs`, `airbase.rs` `the_localizer_reaches_18_miles_on_its_course_and_10_beside_it`,
`modern-iaf/tests/test_station_tones.gd`.

### 1.14 When the sound device goes away
Headphones switched, a Bluetooth headset out of reach or a screen with speakers that sleeps takes the sound device away,
in the menus, while a flight loads or in the air. The game goes on, and the sound is back with the device.

- **Godot's part.** Its driver closes the lost device and tries to open the default one again until it can[^wasapi]. It
  mixes nothing meanwhile, so the loops, the music and every clip stand still and then go on from there. On Windows
  Godot 4.7.2 logs the loss as an error (`WASAPI: GetBufferSize error`, or `Release buffer error` when it falls inside a
  write); Godot 4.8 logs a warning in the first case[^wasapi-fix] and still an error in the second.
- **The loading.** The crash page's guard leaves the sound driver's errors in the log
  (`shared/util/timed_log.gd` `from_sound_driver`; [front-end.md](front-end.md) §11).
- **The clips.** Without a mix a clip never ends, and the radio's queue, its subtitles and the instructor would wait for
  it. `shared/audio/sound_device.gd` sees that nothing has been mixed for 0.5 s and ends each clip when its length has
  passed. The calls keep the flight's time, and the old ones do not play in a pile at the return. The loops and the music
  wait for the device.
- **The log** has `sound device: away, the game goes on without sound` and `sound device: back after 1.6 s`, beside
  Godot's own lines, and `sound driver: WASAPI` at the start.

Both games do this. Two limits are Godot's, in 4.7.2 and 4.8, and a script cannot lift them:

- **No device at the start.** Godot picks its driver once, at the start, and takes the silent one
  (`sound driver: Dummy`)[^driver-pick]. The game plays without sound; a device connected later sounds from the next
  start.
- **A Windows write refused for a reason other than a lost device** (`WASAPI: Get buffer error`). It ends the driver's
  thread[^wasapi-end]: silence until the next start.

Setting `AudioServer.output_device` opens no device in either case: the silent driver ignores it, and on Windows only
the driver's thread, which has ended, reads it.

Test: `modern-iaf/tests/test_sound_device.gd` raises the driver's errors during a loading and stops the mix;
`test_start_watch.gd` raises one in a flight's real loading.

### 1.15 The launches, the bursts and the chaff
Each kind of launch and burst has its own clip. The rule that picks it is `iaf_flight::sound_rules` (`launch`, `burst`);
`player_weapons.gd` (`launch_sound`, `_burst_sound`) plays it for every jet, site and team. The clips are made by
`sounds.py` (`rail`, `ejector`, `cold`, `shoulder`, `large`, `small`, `shell`, `chaff`) from recordings the sim already
has and computed parts (thumps, noise). They are measured, not heard.

| clip | played for | what is in it | s | vrms dB |
|---|---|---|---|---|
| `sfx_launch_rail` | a missile off a rail; a site's hot launch (Tamir, the Arrows, Stunner) | the motor's crack, its roar and hiss tearing away | 1.80 | -14.0 |
| `sfx_launch_eject` | a radar missile off a station in the jet's `ejector_stations`: the F-15s' fuselage, the F-35I's bays | the ejector's knock, the motor 0.45 s later | 2.30 | -14.8 |
| `sfx_launch_cold` | the S-300's 48N6E2, the Tor's 9M331 | the catapult's thump and gas, the motor 1 s later | 6.00 | -12.9 |
| `sfx_launch_shoulder` | a shoulder-fired team's missile | the tube's pop, the motor 0.35 s later | 2.20 | -15.2 |
| `sfx_burst_large` | a bomb of the 1,000 lb class and up (the record's `power` 8,000 or more) | two blasts played lower and longer, the ground's rumble | 5.00 | -10.0 |
| `sfx_burst_small` | a smaller bomb, a missile | a hard crack on a short blast | 1.06 | -12.7 |
| `sfx_burst_shell` | a cannon or anti-aircraft round | a snap on metal | 0.34 | -14.0 |
| `sfx_chaff` | a chaff cartridge | a dull knock and a rush of air | 0.41 | -18.2 |

- **The sources.** The cold launch's order (thrown out, then lit) is sourced in
  [real-weapons.md](../../docs/real-weapons.md) §2.7; every time and level is inferred. A missile's flight loop starts
  when its motor lights.
- **The AIM-120 on the F-16s** leaves a wing rail, so it sounds as a rail launch; so does the MiG-29's R-27R (inferred).
- **The own jet's launch** is heard at its row's level through the weapons' path (§1.9) and stays with the jet.
- **Distance.** Every other launch, every burst, hit and destroyed unit is played by `flight_sounds.gd` `heard`: later by
  the sound's way at 343 m/s, at full level to the row's `min_m` and 6 dB fainter for each doubling after it, duller with
  the distance (`iaf_avionics::fx::heard`, the far boom's rule); nothing below −60 dB. Its level is the one at the
  moment of the event.
- **An anti-tank missile** keeps the recording of an anti-tank launch (`sfx_aircraft_fired_weapon_ost_heatmissile`,
  sub codes `OST_…`); nothing in Modern IAF fires one.
- The original game plays none of this (`Settings.original_art()`).

Tests: `sound_rules.rs` `launches_and_bursts_have_their_own_sounds`, `fx.rs`, `tests/test_sound_onsets.py`,
`modern-iaf/tests/test_launch_sounds.gd`.

### 1.16 The F-15s' engines, and the F-35I's
The F-15I and the F-15C play engine loops of F-15 recordings: the rows' sub `F15`, chosen by the airframe's
`engine_sound`. Every other jet plays the F-16's.
- **The dry loop** (`sfx_start_engine_f15`): F-15s idling on the ramp[^f15idle], 290–296 s. The recording has the engines'
  2,740 Hz whine and a 118 Hz hum (a ground machine's, inferred). `ramp_idle` cuts below 150 Hz and lifts 150 Hz to 1 kHz
  by 12 dB, so the loop is as loud as the F-16's through the cockpit's low-pass (−26.8 against −28.1 dB at idle, −29.7
  against −31.1 dB at military).
- **The burner** (`sfx_afterburner_thrust_f15`): an F-15 closing on its take-off with the burner lit[^f15ab], 27.6–30.6 s,
  flattened. Its power below 150 Hz / 150–1500 Hz / above 1.5 kHz is about −11 / −2 / −8 dB, near the hush house's
  −13 / −1 / −9 dB (§1.2). Through the cockpit's low-pass it is about 2 dB under the F-16's.
- **Which engine:** the recordist names the jets (F-15s of an Air National Guard base), not the engine; every F-15A to D
  has the F100 (inferred for these jets). The F-15I's F100-PW-229 is a later version of it.
- **The F-35I is open.** Searched on 30 December 2026: freesound ("F-35", "F35 jet", "F-15 jet", "F15 engine", "F100 engine
  jet"), Wikimedia Commons (no sound file; its video search gave no result) and the web (F135 runs in a hush house: photos
  and articles only). Openly licensed F-35 recordings exist, none fit for a loop: an F-35A's low
  flyby[^f35fly] and a four-ship's flyover[^f35four] (power setting unnamed, the pitch falling through the pass), jets
  high up[^f35high], and an F-35B's vertical landing[^f35b] (the lift fan is heard, 1.8 % of its samples clipped). None
  has the idle.

## 2. Earlier voice chains (2–8 November 2026, replaced)
E1b (2 November) and E1c (3–8 November) made the voices with Piper text to speech and its `radio_voice.py`
(removed on 9 November; in the history). The user's verdict of 3 November on them: Betty was not intense like the real
one, the speech did not flow between words, the voices sounded British, and the clips were WAV. What was tried, the
result, and why it was dropped:
- E1b: Piper `en_US-kristin-medium` for Betty, "Pull up. Pull up." in one pass: 160–180 Hz, the pause between the
  repeats left to Piper (0.15 s). Kristin stays at 160–200 Hz however far it is shifted.
- E1c: Piper `en_US-ljspeech-high`, +3 semitones (rubberband), a presence and a nasal peak, 8:1 compression, each word
  said twice 0.4 s apart; 253 Hz, −16 LUFS. Dropped for Kokoro (§5): a less synthetic voice, and its pace and
  pause measured against the real calls (§5.1) are shorter.
- E1c: Piper's en_US male voices `john` and `norman` for the tower and the pilot (`joe`, `mike`, `bryce`, `ryan`,
  `hfc_male` and `libritts_r` dropped for their licence lineage). What sounded British in them is the LibriVox
  readers' book narration, which Piper copies (inferred).
- E1c: the tower's calls as whole sentences, heads and runways cut at the pause of a ";" found by its loudness (a
  third of the runways cut wrong when the last pause was used: a stop's closure in "six" is a pause too). Kokoro gives
  each word's time, so §5.2 cuts there.

## 3. The voices
Seven Kokoro voices[^kokoro], all American English (Kokoro's `a` language); §5 gives the model, the chains and the
licence:

| role | Kokoro voice, speed | speaks |
|---|---|---|
| Betty | `af_heart`, 1.3, +3 semitones | the VMS calls |
| tower | `am_michael`, 1.1 | the tower's phrases, the friendly-fire call, the map edge |
| pilot | `am_puck`, 1.1 | the player's radio-menu calls (helmet chain, §5.2; the requests to the AWACS, "Eitam, Kidon 1, picture"), "Roger", the ejection; a woman's voice `af_sarah` for a pilot who picked it (§3.2) |
| AWACS | `am_fenrir`, 1.1 | the contact calls `ACFT_FCTRL_LONG` / `_SHORT` ([ews.md](ews.md) §7); Scramble's task call `AWX_TASK` ([../../docs/ai.md](../../docs/ai.md) §23); the controller's answers to the radio menu's requests and the Eitam's call for help (`AWX_*`, [../../docs/ai.md](../../docs/ai.md) §24) |
| wingman | `am_eric`, 1.1 | the four-ship's wingmen Kidon 1-2 to 1-4: their answers and calls (`WNG_*`, `radio.gd flight_call`; the words in [research/radio-terms.md](research/radio-terms.md)); the friendly-fire calls of the unit hit and of the shooter's wingman; the player's commands to them (`CMD_*`) are the pilot's; an AI lead's orders to the player's flight (`LEAD_CALL`: `WNG_KIDON1` and a `WNG_L_*` order, "Kidon 1, tac right", [training.md](training.md) §16.8) |
| instructor | `af_aoede`, 1.0 | the training instructor's calls ([training.md](training.md) §17): the helmet chain on the F-16s' intercom (no key clicks), the radio chain from the F-35I's second jet; in English, picked by the user on 28 November 2026 from three voices no other role uses (in Hebrew BlueTTS's `tamar`, §3.1) |
| WSO (the F-15I's back seat) | `am_liam`, 1.2, +2 semitones | the weapon systems officer on the intercom (helmet chain, no key clicks; [research/f15i.md](research/f15i.md) §3.3): `WSO_*`, the particles of "Contact, two o'clock.", "Spike! three o'clock.", "Mud!", "Missile! four o'clock. Break right!", "Thirty seconds.", "Ten seconds.", "In range.", "Bombs away." (`modern-iaf/flight/wso.gd`, the rule `calls.rs` `Wso`); a woman's voice `af_nova` (VOICES.md's C, on disk) where the cast gives the WSO a woman; in Hebrew BlueTTS's `michael` or `noa`, voices no other role takes (on disk, CC BY 4.0) |
| boom (the tanker's boom operator) | `am_onyx`, 1.1 | the tanker's boom operator: its clearances and calls (`TNK_*`, `radio.gd tanker_call`; the words in [research/air-refuelling.md](research/air-refuelling.md) §8.4); the player's request (`REQ_REFUEL`, its address `GIDEON_P` / `REEM_P`) and the command "Refuel" (`CMD_REFUEL`) are the pilot's. Its Hebrew voice in each cast is the tower's (the tower is far below at the tanker's height; 25 November 2026); in English a woman's voice `af_kore` (VOICES.md's C+, on disk) when the cast gives it a woman (§3.2) |

**Choice** (9 November 2026; the user on 3 November: "less British", American or neutral voices). Kokoro's
American voices graded best by its own VOICES.md[^kokoro]: `af_heart` (A) and `af_bella` (A−) among the women,
`am_michael`, `am_puck` and `am_fenrir` (C+, the best men's grade) among the men. For Betty eleven female voices said
"Pull up! Pull up!"; `af_heart` and `af_sarah` had the highest pitch (232 and 226 Hz), `af_heart` the higher grade.
The tower and the pilot are two different men so a call and its answer are told apart; the AWACS a third; the wingmen a fourth (`am_eric`, 19 November 2026: the remaining best-graded American man not yet used, D in VOICES.md; one voice for Kidon 1-2 to 1-4, inferred).

**The AWACS is a man or a woman** in English too (25 November 2026; the user's rule of 20 November: "The
tower/AWACS/wingman might be a male or female", asked again for the AWACS: "both male and female as we did before").
Its other voice is `af_bella` at 1.1 (A− in VOICES.md, the best-graded woman after Betty's `af_heart`, already on disk:
no download): `voices.json` `voices.awacs.other`. `iaf-sim voices` says every AWACS clip in it as well, into
`en/af_bella/<file>`; `iaf-sim own` deploys them under `en/` and names them in `voices_he.json` (`en`, with each
Hebrew voice's gender, `genders`). A flight hears the AWACS of its cast (§3.1): where the cast's Hebrew AWACS is a woman
(`yael`), the English AWACS is `af_bella`, else `am_fenrir` (`sound_table.gd english`), so one flight has one AWACS
voice in either language, half of the casts a woman's.

**Betty** follows the F-16 VMS, as [real-betty.md](../../docs/real-betty.md) §5 proposes for all three jets (the
Sufa and the Barak are F-16s; the F-35I's set is open, so it takes the same):

| sub code | says | why |
|---|---|---|
| `BTY_ALT`, `BTY_PULL_UP`, `BTY_CAUTION` | "Altitude. Altitude." / "Pull up. Pull up." / "Caution. Caution." | VMS |
| `BTY_FIRE`, `BTY_ENGINE` | "Warning. Warning." | the VMS says WARNING for a fire or an engine failure |
| `BTY_FUEL`, `BTY_BINGO` | "Bingo. Bingo." | the VMS's fuel call |
| `BTY_MISS`, `BTY_OVER_G`, `BTY_SPIN` | nothing (no row) | not in the VMS list; the launch has the RWR tone |
| `BTY_CHAFF_FLARE`, `BTY_LOW`, `BTY_OUT`, `BTY_COUNTER` | the word | VMS; the CMDS's calls ([ews.md](ews.md) §4) |
| `BTY_LOCK`, `BTY_JAMMER`, `BTY_DATA`, `BTY_IFF` | the word | VMS; our sub codes, no caller yet |

Each warning is said twice, as in both reference recordings (§5.1). Betty is about 4 dB louder than the other speech
(§8; the original's Betty is about −17 dB vrms).

**The tower** speaks through the original's phrase engine (docs/radio.md §1): `iaf-sim own` writes
`phrasetemplates.trx` and `phraseparticalsdata.trx` from `voices.json` (`templates`, `particles`), with our own
wording. The templates are the ones `radio.gd` calls (`ACFT_TAXI_TO_RUNWAY`, `ACFT_CLEAR_TO_LINEUP` / `_NW`,
`ACFT_HOLD_POS`, `ACFT_CLEAR_TO_TAKEOFF`, `ACFT_PROCEED_TO_RUNWAY`, `ACFT_CLEAR_TO_LAND` / `_NW`,
`ACFT_GO_AROUND_RUNWAY`, `ACFT_TAXI_TO_PARK`, `ACFT_GEARS_NOT_OPEN`, `ACFT_ROGER`) plus `ACFT_CLEAR_TO_START` for
the radio menu's start-up request, the four calls of a phase without clearance (`ACFT_NO_START_CLEARANCE` "Kidon 1,
engine start without clearance", `ACFT_NO_TAXI_CLEARANCE`, `ACFT_NO_RUNWAY_CLEARANCE`, `ACFT_NO_TAKEOFF_CLEARANCE`;
each a particle and a joined clip per callsign) and `ACFT_WRONG_RUNWAY` (`%S1 , ON_RWY %D1 , CLEARED_RWY %D2`: "Kidon 1,
you are on runway 7 left, the assigned runway is 25 right"; [training.md](training.md) §3.3), `ACFT_NEGATIVE` (`%S1 ,
NEGATIVE_HOLD , %S2`: "Kidon 1, negative, hold position, request line-up first", a call out of order, training.md §8);
the pilot's
`REQ_LINEUP` ("request line-up", whole per base for Kidon 1) for the menu's line-up call (item E3b, [training.md](training.md) §8: the menu's three requests use
`ACFT_CLEAR_TO_START`, `ACFT_TAXI_TO_RUNWAY`, `ACFT_CLEAR_TO_LINEUP` / `_NW`, `ACFT_HOLD_POS`, `ACFT_CLEAR_TO_TAKEOFF`). Example: `ACFT_TAXI_TO_RUNWAY` = `%S1 , %S2 , TAXI_RWY %D1` → "Kidon 1, good morning, taxi
to runway 25 right". The radio check (since 2026-11-28, [training.md](training.md) §8): the pilot's `REQ_RADIO_CHECK`
("radio check", `plt_req_radio_check.ogg`) and the tower's `ACFT_RADIO_CHECK` = `%S1 , READ_FIVE` ("Kidon 1, read you
five", `twr_read_five.ogg`; Hebrew "שומע אותך חמש"). The overhead pattern's calls (since 2026-11-29,
[training.md](training.md) §8): the pilot's `REQ_INITIAL`, `REQ_BREAK`, `REQ_DOWNWIND`, `REQ_FINAL_STOP`,
`REQ_FINAL_TOUCH_GO`, `REQ_FINAL_LOW` (`plt_req_initial.ogg` …) and `REQ_GO_AROUND` (the readback's
`plt_rb_go_around.ogg`, "Going around"); the tower's `ACFT_INITIAL` / `_NW` = `%S1 , RWY %D1 , %S3 %S2 , REPORT_BREAK`
("Kidon 1, runway 25 right, wind calm, report the break"), `ACFT_REPORT_GEAR` ("report gear down"),
`ACFT_REPORT_FINAL` ("report final"), `ACFT_CLEAR_TOUCH_GO` / `_NW` = `%S1 , RWY %D1 , TOUCH_GO , %S3 %S2`,
`ACFT_CLEAR_LOW_APPROACH` / `_NW` = `%S1 , LOW_APPROACH_RWY %D1 , %S3 %S2` and `ACFT_TOWER_ROGER` (`TWR_ROGER`, the
tower's "roger" to a pilot's go-around; `twr_roger.ogg`), each particle with its Hebrew line. The particles cover the callsigns Kidon 1–8, the greetings, the winds 10 / 15 / 20 kt, every
runway number 1–36 (spoken digit by digit, "two five") and the letters `RWY_L` / `RWY_R` / `RWY_C`.

**The wind** (24 November 2026) is said as the standard says it, its direction in 10° steps (360 for north) and its
speed: "wind 270 degrees, 10 knots"[^amc69]. Modern IAF's line-up, landing and take-off templates hold `%S3 %S2`:
`%S3` the direction (`WDIR010` … `WDIR360`, "wind two seven zero degrees", `twr_wdir270.ogg`; Hebrew "רוח שתיים שבע
אפס מעלות", ours) and `%S2` the speed (`WI_KNOTS10` / `15` / `20`, now "one zero knots" alone; "עשרה קשר"); a calm
wind is `WIND_CALM` alone. `radio.gd` `_speak` rounds the mission's `wind_from` to the 10° step. The original's
templates hold only `%S2`, its own "wind 10 knots", so its calls are unchanged.

**The take-off clearance** carries the wind and the runway: `ACFT_CLEAR_TO_TAKEOFF` = `%S1 , %S3 %S2 , RWY %D1 ,
TAKEOFF` → "Kidon 1, wind 270 degrees, 10 knots, runway 25 right, cleared for take-off" ("Kidon 1, wind calm, runway
25 right, cleared for take-off"), the order of the UAE's radiotelephony standard, which follows ICAO's: the callsign,
the surface wind, the runway, "cleared for take-off"[^amc69]. The original's template for code 4 uses only the
callsign, so its call is unchanged. The clips: `RWY` ("runway", `twr_to_rwy.ogg`, cut before the number), Kidon 1's
calm head in English (`ALPHA_T+,+WIND_CALM+,+RWY`, "Kidon 1, wind calm, runway", `twr_to_kidon1_calm_rwy.ogg`) and
the same words without the callsign in Hebrew (`he_only`, `twr_to_calm_rwy.ogg`); then the tower's runway clip, the
pause and `TAKEOFF`.

**The readback** (24 November 2026; the user, 17 November 2026: "also "ramon tower, this is... request start" the
readback and not only "roger""). The player reads each clearance back in the player's own voice, the callsign last,
as the standard asks for every runway, taxi and hold clearance ("a full readback followed by the aircraft
callsign"[^amc69]). `radio.gd` `readback(template)` says `RB_<template>` where the phrase table has one, else the
original's "Roger" (the original game's table has none, so its answer stays "Roger"):

| the tower | the player | template |
|---|---|---|
| "Kidon 1, cleared to start" | "Cleared to start, Kidon 1" | `RB_ACFT_CLEAR_TO_START` |
| "Kidon 1, good morning, taxi to runway 25 right" | "Taxi to runway 25 right, Kidon 1" | `RB_ACFT_TAXI_TO_RUNWAY` |
| "Kidon 1, line up runway 25 right, wind calm" | "Line up runway 25 right, Kidon 1" | `RB_ACFT_CLEAR_TO_LINEUP` |
| "Kidon 1, hold position"; "negative, hold position, request … first" | "Holding, Kidon 1" | `RB_ACFT_HOLD_POS` |
| "Kidon 1, wind calm, runway 25 right, cleared for take-off" | "Cleared for take-off runway 25 right, Kidon 1" | `RB_ACFT_CLEAR_TO_TAKEOFF` |
| "Kidon 1, proceed to runway 25 right" | "Proceed to runway 25 right, Kidon 1" | `RB_ACFT_PROCEED_TO_RUNWAY` |
| "Kidon 1, cleared to land runway 25 right, wind calm" | "Cleared to land runway 25 right, Kidon 1" | `RB_ACFT_CLEAR_TO_LAND` |
| "Kidon 1, go around, runway not clear" | "Going around, Kidon 1" | `RB_ACFT_GO_AROUND_RUNWAY` |
| "Kidon 1, runway 25 right, cleared touch-and-go, wind calm" | "Cleared touch-and-go, Kidon 1" | `RB_ACFT_CLEAR_TOUCH_GO` |
| "Kidon 1, cleared low approach runway 25 right, wind calm" | "Cleared low approach, Kidon 1" | `RB_ACFT_CLEAR_LOW_APPROACH` |
| "Kidon 1, runway 25 right, wind calm, report the break"; "report gear down"; "report final" | "Roger" | none: an instruction to report, not a clearance |
| "Kidon 1, welcome back, taxi to parking" | "Taxi to parking, Kidon 1" | `RB_ACFT_TAXI_TO_PARK` |
| "Kidon 1, check gear down" | "Roger" | none: an advisory, not a clearance |

A readback repeats the clearance and its runway, without the wind (the standard's list of readback items holds no
surface wind)[^amc69]; "holding" and "going around" are the
standard's replies to a hold and a go-around[^amc69]. The Hebrew lines repeat the tower's own words ("הסעה למסלול 25
ימין, כידון 1", "המתנה במקום, כידון 1"): no Hebrew readback phraseology was found (ours, the form of
[research/radio-terms.md](research/radio-terms.md)'s tower row). The wingmen keep answering the tower's landing calls
with their callsign. The clips (`plt_rb_*`, the pilot's voice through the helmet chain, §5.2): each readback with the
runway ends of the five towers' main runways (25R / 07L, 27 / 09, 33L / 15R, 28L / 10R, 26L / 08R) and Kidon 1 as one
English clip ("Taxi to runway two five right, Kidon one."), the same without the callsign as one Hebrew clip
(`he_only`), and each readback's head alone in both languages for another callsign or runway. The go-around is
"הליכה סביב" in the tower's Hebrew line and the readback alike, the game manual's term (`text/he/terms.yaml`). The
touch-and-go and low-approach readbacks name no runway, where the standard's name it (training.md §8): the pilot's
voice says a runway only inside its joined clips, which those two do not have.

**The callsigns** are kidon style (the user, 20 November 2026: "Use kidon style, where kidon 1 is the first formation
the second is kidon 2 etc"; [research/radio-terms.md](research/radio-terms.md)): the flight is "Kidon 1" ("כידון 1"),
its jets "Kidon 1-1" to "Kidon 1-4", spoken "Kidon one-two" ("כידון אחד-שתיים"). The particle keys stay the exe's
formation names in the order of `radio.gd` `KIDONS` (`ALPHA_T` is Kidon 1, `DELTA_T` Kidon 4, `ECHO_T` and
`FOXTROT_T` Kidon 5 and 6, `HOTEL_T` and `INDIA_T`, the exe's kinds 9 and 10, Kidon 7 and 8: `radio.gd` `kidon`, two
four-ships of flights); the files are named `*_kidon<N>*`. The
wingmen's own calls say the jet's callsign ("Kidon 1-2, unable": `WNG_ONE`..`WNG_FOUR`); the tower's landing calls to
a wingman say it in the tower's voice ("Kidon 1-2, cleared to land runway 25 right": `WNG_TWO_T`..`WNG_FOUR_T`,
`twr_kidon1_2.ogg`..`twr_kidon1_4.ogg`; [../../docs/ai.md](../../docs/ai.md) §8.7). Kokoro reads a bare "Kidon"
as KID-ahn, so `say` carries its reading as a misaki link, `[Kidon](/kidˈOn/)` (kee-DOHN, the Hebrew stress).

**Fluent phrases** (3 November 2026, item E1c; the user: the TTS is "not fluent between words"). A run of particles
can be one clip, said in one breath: a joined particle, its key the parts' keys joined by "+"
(`ALPHA_T+,+MORNING+,+TAXI_RWY`). `radio.gd` `joined_wavs()` plays the longest run of a call's
keys that has a joined clip (docs/radio.md §5); the original game's particle files have none. Every combination as
one clip would be 8 callsigns × 24 spoken runways (the 22 real ends of the four bases plus Ramon's 24 and Ramat
David's 26, which RunwayNumber / 10 gives) × 12 runway calls (taxi × 3 greetings, line up and land × calm and 3 winds,
proceed) + 104 calls without a runway = 2408 clips (about 300 MB as WAV). The set holds 220 joined or re-said
tower clips instead (8.6 MB for every English sim clip as ogg):

| clips | count | said as |
|---|---|---|
| whole calls the training missions make | 12 | "Kidon 1, good morning, taxi to runway two five right." and "Kidon 1, line up runway two five right, wind calm." for the runway each mission's tower says (24, 25, 25R, 26, 26L, 27) |
| calls without a runway | 40 | "Kidon 1, hold position.": 8 callsigns × start, hold, go around, taxi to parking, gear |
| calls out of order and without clearance | 64 | "Kidon 2, negative, hold position, request taxi first.": 8 callsigns × negative, its three "request … first", four "… without clearance" |
| the head of a runway call | 56 | "Kidon 1, good morning, taxi to runway": 8 callsigns × taxi × 3 greetings, line up, proceed, land, "you are on runway" |
| a runway | 48 | "two five" / "two six left": numbers 1–36 and the 12 lettered ends |

A head is cut from the sentence "Kidon 1, good morning, taxi to runway; two seven." before the number, so it ends with
the voice still rising; a runway from "Taxi to runway; two six left." after the ";". The cut is at Kokoro's own word
timing (`kokoro_tts.py` reports the end of the word before the ";" and the start of the word after it; `sim_voices.rs`
`cut()` keeps 30 ms past each). Any other call (a wind, another runway) plays a head, a runway and the wind's
particles: two joins in place of six. In the sim every call is framed by `key_on.ogg` and `key_off.ogg` (§5.2).

### 3.1 The Hebrew voices
With the game's language set to Hebrew, every radio line speaks Hebrew: the tower, the AWACS, the wingmen and the
player's own calls (the user, 20 November 2026, after the BlueTTS samples on the Approvals page, item A73: "Voices you
created are awesome. Pick some male some female and have both. The tower/AWACS/wingman might be a male or female").
Betty speaks English in both languages. In English the clips of §3 play.

**The voices**: BlueTTS BlueV3[^blue] (§5.4), seven of its fifteen voices. The six radio voices are the three men and
the three women whose speech keeps the most energy inside the radio's band (300–3000 Hz, the share of each 40 ms frame
of a sample call, measured on the A73 samples, 20 November 2026), with the pitches spread apart so the voices of one
flight are told apart:

| voice | gender | median pitch | energy in the radio's band | speaks |
|---|---|---|---|---|
| `david` | man | 107 Hz | 46 % | the tower (A73's tower sample), a wingman |
| `ariel` | man | 130 Hz | 54 % | the player's own calls (A73's wingman), a wingman |
| `jonathan` | man | 158 Hz | 66 % | the AWACS, a wingman |
| `yael` | woman | 181 Hz | 62 % | the AWACS, a wingman |
| `lily` | woman | 198 Hz | 63 % | the tower, a wingman |
| `shira` | woman | 213 Hz | 62 % | the player's own calls, a wingman |
| `tamar` | woman | 200 Hz | 56 % | the instructor, in no cast (`he.instructor`; the user, 20 November 2026: "Always the same voice, female"; Hebrew since 3 December 2026, the user: "so lets do it") |

**The casts** (`voices.json` `he.casts`): eight, each giving the tower, the AWACS, the player's calls (`pilot`) and
the wingmen Kidon 1-2, 1-3 and 1-4 one voice each, three men and three women in every cast. Which cast a mission flies
is §3.2's rule. The tower is
`david` or `lily`, the AWACS `jonathan` or `yael`, the player `ariel` or `shira`; the wingmen take the other three. The
casts are data: `iaf-sim own` checks that every cast names known voices, has men and women, leaves out the
instructor's voice and gives a voice to every role that has Hebrew clips (`sim.rs` `compile_voices_he`).

**The lines** (`voices.json`, each clip's `say_he`): the particles' Hebrew subtitles (`text_he`) as spoken words:
the callsigns כידון אחד to כידון ארבע, a jet's as "כידון אחד שתיים" (the two numbers apart: across a hyphen the G2P
drops the second number's stress); runway numbers and bearings digit by digit, a runway's side as the noun ("שתיים
חמש ימין", the user, 20 November 2026: "it should be 25 ימין. Not 25 ימני"; "אזימוט אפס
אחת אפס"); the winds and ranges as numbers ("רוח עשרה קשר", "עשרים מייל"); the wingmen's words from
[research/radio-terms.md](research/radio-terms.md) (the formations by Hebrew Wikipedia's names). The five whole
calls of the sound table (the ejection, the friendly-fire calls, the edge of the map) are ours: "נטישה, נטישה,
נטישה!", "חדל אש, חדל אש, ירי על כוחותינו!", "מוביל, חדל אש, זה היה כוח שלנו!", "חדל אש, חדל אש, יש פגיעה
בכוחותינו.", "אזהרה, יציאה מאזור האימון, יש לפנות חזרה.". Every line is gender-neutral, since any role may be a man
or a woman.

**The readings.** BlueTTS reads unvocalised Hebrew through its RenikudPlus G2P, which ignores nikud. Every word of
every line was checked in the G2P's transcription (IPA, 20 November 2026); ten read wrong, and `he.ipa` gives
their reading: מגדל (miɡdˈal; the G2P also said meɡadˈel), המראה (hamʁaʔˈa), במקום
(bamakˈom, not bimkˈom "instead"), אזימוט (ʔazimˈut), כן נסע (kˈan nˈesa, the gear; not kˈen "yes"), קודם
(kˈodem), אלכסון (ʔalaχsˈon, not ʔaleχsˈon), מייל (mˈajl, the mile; the G2P said mˈejl, "male": the user, 20
November 2026, "it say male, not mile"; nikud does not help, the G2P ignores it). The other loanwords read right:
בינגו (bˈinɡo), ג'וקר (dʒˈokeʁ), רוג'ר (ʁˈodʒeʁ), כידון (kidˈon). The digits keep the G2P's formal
stress (χamˈeʃ, ʃalˈoʃ).

A word the G2P reads right in some lines and wrong in others is written with nikud in the wrong lines only, and
`he.ipa` gives that spelling's reading, so the other lines' clips stay as they are: גֹּבַהּ (ɡˈova), שֶׁבַע (ʃˈeva),
בַּקָּשַׁת (bakaʃˈat). A lesson's words keep their plain spelling on the screen; a `he.terms` row swaps them for the
voice ("הלילה נפיל", נַפִּיל, napˈil). A hard or soft פ, ב or כ is decided by the word's meaning in its sentence:
נפיל and ונפיל, "shoot down", have a hard p.

**The clips**: `iaf-sim voices --he` says each line in every voice its role takes across the casts, through the
English clip's own chain (§5.2: `radio`, `phrase` or `helmet`), into `modern-iaf/data/sounds/he/<voice>/<file>`, the
English clip's file name. A head or a runway that the English cuts from a sentence (§3) is said on its own in Hebrew:
BlueTTS gives no word times, so a head ends falling rather than rising (inferred). A call plays the same keys in both
languages, and a joined particle plays only where its clip exists in the language spoken (`radio.gd` `joined_wavs`,
`sound_table.gd` `has_clip`). In Hebrew the callsign is always its own clip: the joined particles that hold a callsign
(the tower's "ALPHA_T+,+HOLD_POS", the player's "RAMON_TWR+,+ALPHA_P+,+REQ_STARTUP") have no `say_he`, and 18
Hebrew-only joined particles (`he_only`, "MORNING+,+TAXI_RWY") hold a tower call's words after the callsign. So
"כידון אחד" then "בוקר טוב, הסעה למסלול" plays, the same way in every seat, and a new callsign changes only the
callsign particles (Kidon 5–8's, כידון חמש to כידון שמונה, for the tower, the player and the AWACS since 25 November
2026). A clip's
Hebrew role is its `voice`, or its `role_he` where the two differ (none since 25 November 2026: the friendly-fire calls
are the wingman's in both languages, and "Eject, eject, eject!", which plays when the player is hit, is the player's).
1456 clips (the tower's and the boom operator's 167 lines × 2 voices, the AWACS's 222 × 2, the player's calls,
readbacks, requests to the AWACS and the ejection 134 × 2, the WSO's 22 × 2, the wingmen's 60 × 6, a lost jet's 3 × 2),
as Ogg Vorbis, committed: the setup only copies them.

**The instructor** (since 3 December 2026; the user asked "how complictaed it to generate the instractor also in
hebrew?" and, after the plan, "so lets do it"): with the game in Hebrew the instructor's calls
([training.md](training.md) §17) speak Hebrew in `tamar`'s voice, the same in every mission and cast; in English they
stay `af_aoede`'s. Each line is its lesson file's `he` line as said (`sim.rs` `instructor_he`): the runway digit by
digit with its leading zero ("שתיים חמש ימין", "אפס שבע שמאל", the tower's way, and the subtitle shows the zero too, "07 שמאל": `calls.rs`
`RUNWAY_ZERO_HE`), "°" as "מעלות", ":" and ";" as a comma's pause, and every English term and figure read as
`he.terms` gives it, one reading per term in every clip (whole words, the longest first). `iaf-sim own` refuses a line
with a Latin letter, a digit or a symbol left over. The readings (inferred where no source is named):
- the initials spelled in English letters, the way Hebrew speakers say them: INS "איי-אן-אס", IPP "איי-פי-פי", EPU
  "אי-פי-יו", GPS "ג'י-פי-אס", BFM "בי-אף-אם", CCIP "סי-סי-איי-פי", EOTS "אי-או-טי-אס", A-G
  "איי-ג'י", B "בי", IN RNG "אין-ריינג'"; the displays' and panels' labels stay in Latin in the subtitle (the
  manuals' rule, `text/he/terms.yaml`);
- the words said as words: MASTER ARM "מאסטר ארם", ON / OFF "און" / "אוף", HUD "האד", TACAN "טאקאן", Localizer
  "לוקלייזר", Glideslope "גלייד-סלופ", MiG-29 "מיג עשרים ותשע", 1 G "ג'י אחד";
- Judy "ג'ודי", the radio menu's request of that name;
- the figures written out, their gender by their noun: altitudes and distances as numbers ("חמישה עשר אלף",
  "ארבעת אלפים וחמש מאות רגל", "שלוש מאות קשר"), degrees in the feminine ("שתים עשרה מעלות"), a steerpoint or a
  point by its number in the feminine ("נקודת ציון שתיים", "נקודה אחת"), a callsign as the radio's ("אדום אחד",
  "כידון שתיים"), a clock bearing as the hour ("בשעה שלוש").
The readings the user decides (3 December 2026) are each one `he.terms` row: A-G, EOTS, "1 G" and IN RNG, with their
`he.ipa` rows where they have one (איי-ג'י, האי-או-טי-אס, אין-ריינג').
CDIP is read letter by letter, as CCIP is (inferred: no source found for how Hebrew-speaking F-15 crews say it).
The G2P's transcription of every instructor line was read word by word, each word in every line it is in (3 December 2026); `he.ipa` holds the
spelled initials and the words it misread, among them ארם (ʔˈaʁm, not "Aram"), נכבה (neχabˈe), כיוון (kivˈun),
הופל (hupˈal), ימינה (jamˈina), הקפה (hakafˈa, not "the coffee"), בלם (bˈelem), חזרה (χazaʁˈa), סרק (sʁˈak, the idle), מצערת (matsʔˈeʁet), הכן (hakˈan, the gear), נוריות
(nuʁijˈot), נראה (niʁʔˈe) and נטוס (natˈus). A word the G2P reads two ways by its sense (נפנה: "nefane" the
runway, "nifne" to turn) has no fixed reading; the one line it misread says "נפנה מיד".
**The wording** (3 December 2026; the user: "make sure it sound natural", "no one say נזין חשמל. try to find how real
people talk", "not יש לנו מצבר but המצבר עובד. don't do hebrish"). Each line is written from its meaning as an Israeli
instructor says it, not translated clause by clause: "המצבר עובד", "נדליק חשמל", "לא נתניע היום", "קח את המטוס". Its
terms are the game's own, the ones its screens and radio already use (`text/he/terms.yaml`, [research/radio-terms.md](research/radio-terms.md)):
the tower's "כניסה למסלול" for the line-up ("ניכנס למסלול"), "המטרה נפלה" for a kill, "סיום קרב", "מבנה טור",
"עיטם" for the AWACS, the radio menu's "Judy" and its page "המבנה", "כן" for the gear, "אמר"ל" for the goggles.
Two IAF pilots' accounts give the spoken forms: the tower's "רשאי לעם הרוח" and "הליכה סביב", "התיישרנו על המסלול",
"מוריד גלגלים", "שנפנה את המסלול"[^pereg-fouga]; "יש חשמל, יש רדיו" and the instructor taking the controls, "אני
לוקח"[^pereg-a4]. Aircrew say a radar "נעל עלינו" (N12, [research/radio-terms.md](research/radio-terms.md)). The rest
is ours (inferred, no source found): the brevity calls without a Hebrew call written out by their meaning ("Fight's
on" "הקרב התחיל", "נדליק חשמל", crank "נסטה הצידה, ונשאיר אותו נעול", lag and lead "נישאר קצת מאחוריו… ניתן הקדמה לירי"), "קח
את המטוס" for the hand-back, "האופק המלאכותי", "קצה המעטפת", "עודף דחף".

**The panels' labels** (Approvals A224, 22 December 2026: lessons 1.1 and 1.2 name each switch and its panel) are read
as words where aircrew say words and as letters where they say letters: in Hebrew a `he.terms` row each (MAIN PWR
"מיין פאוור", ELEC "אלק", ICAWS "איי-קוז", FIRE & OHEAT DETECT "פייר אנד אוברהיט דיטקט", JFS "ג'יי-אף-אס"), in English
the `terms` of the role `instructor` (`voices.json`; `sim.rs` `read_terms`: "MAIN PWR" said "main power", "GEN L"
said "gen left", spelled "jen" for Kokoro, ICAWS and ELEC as Kokoro phonemes). The subtitle keeps the label. The
readings are ours (inferred).

**The address** (the user, 3 December 2026: "as singular, but can we have female/male as they checked in their
profile?"): the instructor tells the pilot in the singular, in the gender of the voice picked on the Pilot screen
(`Settings.radio_voice()`), and speaks of herself in the feminine ("אני לוקחת", "אני מובילה"). A line that addresses
the pilot has a `he_f` beside its `he` (to a man): "קח את המטוס." / "קחי את המטוס."; a line said alike to both has
`he` only, one clip. A woman's line is said again into `he/tamar/f/<file>` (`sim.rs` `instructor_files_he`), its
words that are written alike and said otherwise (איתך, תורך) read as `he.ipa_f` gives them.

The clips are `he/tamar/ins_*.ogg` and `he/tamar/insr_*.ogg`, the English clips' names, through the
English clip's chain (the helmet's on the intercom, the radio's on the F-35I's radio); `voices_he.json` names them
with the role `instructor` and the voice `instructor`, which `sound_table.gd` `cast_voice` gives in every cast. The
subtitle is the line's `he` text (its `he_f` to a woman), shown while its clip plays, so its time and the pass's pause follow the Hebrew
clip's length.

**In the game**: `iaf-sim own` copies them to `converted/own/resource/soundfiles/he/` with `voices_he.json` (the casts
and each Hebrew clip's role). `sound_table.gd` `hebrew()` swaps a clip for its Hebrew one when the language is Hebrew:
the voice is the cast's for the clip's role, and for a wingman's call the voice of the wingman saying it
(§3.2). The subtitles are unchanged (§5.4).

### 3.2 The cast: who speaks in which voice
The user, 25 November 2026: "We need to make sure that for each mission, the voices not switched in the middle. For
ourselves, in the pilot preference, one should be picked male or female voice, for other, like AWACS and tower it's ok
to be change (multiple operators) but things like boom operator or wingperson it should stay the same for the entire
mission, ok to change between".

One function holds the rule for every radio voice in both languages: `sound_table.gd` `cast_voice(role, who)`, the
voice of `role` said by member `who` in this flight's cast (`cast()`):
- **The player's own voice** is the pilot's pick on the Pilot screen, "Gender" (מגדר): a man's or a woman's
  (stored in the pilot's record, `IafPilotLog.set_voice`, `Settings.radio_voice()`; a man's for a pilot who never
  picked, the voice the game had before). In Hebrew `ariel` or `shira`; in English `am_puck` or `af_sarah` (VOICES.md's
  C+, among the women graded best after Betty's `af_heart` and the AWACS's `af_bella`; on disk, no download).
- **The cast** is drawn once per mission, among the casts whose player's voice has the gender picked (four of the
  eight each): the mission id mod their count. Every call of the mission resolves through the same cast, so no
  speaker changes voice inside a mission; another mission may draw another cast. Since the casts give the player's
  voice to no one else, no wingman ever speaks in the player's voice.
- **The wingmen** Kidon 1-2 to 1-4 take the cast's `wingman` entries 1 to 3 (`radio.gd` `flight_call` sets the
  speaker). **Another flight's member** (a friendly-fire call by the unit hit, or by the shooter's element mate)
  takes the entry of its number, (number − 2) mod 3: Kidon 1-2 to 1-4 by their number, any other unit 5 and up by
  its key (`ai_flights.gd` `member_number`), so each keeps one voice for the mission. In English every wingman is
  `am_eric`.
- **The tower and the AWACS** are the cast's, a man or a woman (§3, §3.1): one voice each for the mission. The rule
  lets them change between calls (several operators); they keep one, which also holds it.
- **The tanker's boom operator** is the key `boom` in every cast (`he.casts`, the tower's voice) and the role of the
  `TNK_*` clips; its calls resolve through `cast_voice` like the others, so it keeps one voice for the mission. Its
  English woman's voice is `voices.boom.other` (`af_kore`). A new role that speaks is added the same way.
- **The F-15I's WSO** is the key `wso` in every cast: `michael` (a man) in casts 1, 3, 5 and 7, `noa` (a woman) in
  the others, two voices no other role takes, so the WSO never sounds like the player or the radio; in English
  `am_liam`, or `af_nova` (`voices.wso.other`) where the cast's WSO is a woman. The WSO speaks in a jet whose definition
  has `"wso": true`, outside the training lessons (the instructor sits in the back seat there), with
  `Settings.wso_voice` on (on since the user approved the voice, A202, 21 December 2026).
- **The WSO's calls** (`calls.rs` `Wso`, read every 0.2 s by `modern-iaf/flight/wso.gd`; inferred timings): the
  radar's first contact after 20 s with none; a new air radar locking the jet ("Spike") or a ground one ("Mud"), again
  after 5 s; each new missile launched at the jet with the break toward it ("Missile, four o'clock, break right"), ahead
  of the lines waiting; 30 s and 10 s to the release point (the release computer's) or into the GPS bomb's range (its
  time to max range); "In range" as the GPS bomb's aim comes in range; "Bombs away" on a release (again after 3 s
  at the soonest, so a ripple is one call). A timing call that cannot start at once is dropped. The WSO presses,
  locks and releases nothing.
- **The WSO's delivery** (the user, 21 December 2026: "should have 0.5 sec of silence when finished speaking, and with
  more urgency"). Each call ends in 0.5 s of quiet: `wso.gd` queues `wso_gap.ogg` (computed by `iaf-sim voices`,
  `WSO_GAP`) on the phrase channel after the call's last particle, in the same line, so the next WSO call, a missile
  call included, and any other speech wait for it; a timing call that comes in the quiet is dropped like one that comes
  while the WSO speaks. The words stay the same; the voice is said higher and faster: every WSO voice (`voices.wso`,
  its `other`, `he.voices` `michael` and `noa`) carries `"semitones": 2.0` (Kokoro's or BlueTTS's speech raised two
  semitones with its formants kept, as Betty's) and speaks at 1.2 in English, 1.1 in Hebrew. A raised pitch is the
  sign of stress that studies of pilots' speech report most often; for the speaking rate the studies disagree[^stress],
  so the pace rises less (inferred). A voice without `semitones` is made as before (its clips' keys unchanged).

`modern-iaf/tests/test_voice_cast.gd` plays a mission's calls interleaved (the tower, the player, the wingmen, the
AWACS, another flight's friendly-fire call, the ejection) in both languages for both picks and checks that each
speaker keeps one voice, that the player's has the gender picked and that no wingman takes it.

### 3.3 The 1998 radio reports
The 1998 radio reports five events in phrases the sim has no words for (docs/radio.md §1). Each is covered another way:

| event | in the sim |
|---|---|
| a jet passes a waypoint | no words: the wingmen fly the lead's route in formation, so a report would come from every jet at every point |
| a jet airborne | no words: the player says "airborne" in a Scramble, the wingmen say "in position" |
| a jet landed | the tower: "cleared to land", then "welcome back, taxi to parking" |
| a jet crashed or shot down | "Kidon 1-3, I'm hit!", its own pilot: the flight's call `down_3` |
| the player ejected | "Eject, eject, eject!" before it; the ejection ends the sortie and its radio |

**A jet of the flight lost** (`iaf_ai::flight` `call_losses`): its own pilot says it once, as the jet is lost, ahead
of the routine calls waiting. The call waits while the player has a lock or a missile on the jet, and is dropped after
15 s. A lost lead is told by the new lead's "has the lead". Hebrew: "כידון 1-3, הופלתי!"
([radio-terms.md](research/radio-terms.md)).
- **One clip a jet** (`flt_wng_down_2` to `_4`): the callsign and the words, clipped and cold, said once (the user's pick
  of two deliveries, 30 December 2026). No alarm, no breath, no cut transmission.
- **The voices.** English: `am_eric`, every wingman's voice. Hebrew: `david` or `jonathan`, the two voices the user heard
  and picked the delivery in. A cast's `lost` row names the voice for each wingman: the wingman's own where it is one of
  the two; else `david`, or `jonathan` in a flight where `david` flies as another wingman. So a woman's or `ariel`'s
  call of being hit is said in another voice than the wingman's others; the callsign tells who it is.
- **The takes** (`voices.json` `takes`, by voice): the callsign and "הופלתי" are two takes in Hebrew, one in English. Each
  has its `seed` (the same speech every time), its engine `speed`, where it ends (`end`, seconds), its `stretch` and its
  `semitones`, the formants kept. The numbers bring the callsign to about 0.8 of the voice's routine callsign's length and
  the pitch to about a semitone over the voice's normal one or less.
- **The mode `hit`** (`CLIPPED`, `HIT`): the pauses and closures cut to 0.05 s (0.07 s between the English words), the takes
  0.075 s apart, the syllables brought near one loudness, the consonants' attacks raised; then the radio chain (§5.2)
  overdriven and 2 dB louder. Inferred values.
- **Tested and dropped** (30 December 2026, the user: "all sound like they are crying"): the pitch 4 to 14 semitones
  higher, vowels drawn to 0.3 s, a rise and fall drawn into each word, a rasp, breaths, a cockpit alarm, the
  transmission cut off.
- **The quiet after it.** The radio's closing key ends in 1 s of quiet (§5.2), over the WSO's 0.5 s.

Tests: `crates/iaf-ai/tests/four_ship.rs`, `modern-iaf/tests/test_radio_calls.gd` (a clip in both languages, in the
cast's voice), `sim_voices.rs` `a_lost_jets_call_has_its_takes_and_voices`, `a_clipped_call_has_short_pauses`.

## 4. Keys
`data/keys.json` holds 289 records (indices 0–288): the 117 of docs/controls.md §3 and our own after them, each
with our own English and Hebrew labels, the default key as text ("Ctrl + Q"), the laptop map's key (`laptop`), the
joystick button, the press / release commands, `shown` and the Keys screen's `group`. The file's `about` lists our
records by number and command; the keys themselves are in [docs/controls.md](../../docs/controls.md). `iaf-sim own` compiles it to
the shape of `iaf-convert keys`' output (records with `dik` / `modifiers` / `label` / `label_he`, `key_names`,
`modifiers`, `button_format`), and the laptop map into `keys_laptop.json`. It refuses:
- a key name outside our scancode table, which holds exactly the keys `key_table.gd` can press (a test reads the
  reader's `DIK_TO_KEY`);
- two records on one key and modifier;
- a shown record without a label. Records 115 and 116 have none, so the "All keys on the Keyboard page" list leaves
  them out, as the original's does.

Records 108–114 (the original's cheats) are labelled by what they do (docs/controls.md §4). Records 74 and 86–93
(the 1998 game's rear view and free look) are empty slots: the mouse looks around ([front-end.md](front-end.md) §9.1).

## 5. The voices: Kokoro, Betty's chain and the radio chain
9 November 2026 (item A5). `iaf-sim voices` (`crates/iaf-tools/src/sim_voices.rs`) makes every speech clip:
1. Kokoro-82M v1.0[^kokoro] says each `voices.json` line in one pass (`tools/modern-iaf/kokoro_tts.py`, the only
   Python step: Kokoro is a PyTorch model), in the role's voice and speed, as 24 kHz float;
2. Rust trims it and runs Betty's chain (§5.1) or the radio chain (§5.2);
3. ffmpeg writes it as 22050 Hz mono Ogg Vorbis, quality 4, into `modern-iaf/data/sounds/`, which ships the clips;
4. `sim::own_sounds` compiles the sound folder into `assets/converted/own/resource/soundfiles/`, as `iaf-sim own`
   (the wizard's "sounds, voices, keys and effects art" step) does.
The folder holds (counted 29 December 2026) 1,049 clips of the voices and the computed ones (`kch2`, `key_on`,
`key_off`, `twr_pause`, `radio_gap`, `wso_gap`), the other English voices' 604 under `en/` (`af_sarah` 347, `af_bella` 222, `af_nova` 22,
`af_kore` 13) and the instructor's 2,411 (`ins_*` on the intercom, `insr_*` on the radio), each again in Hebrew under
`he/tamar/` (§3.1).
`iaf-sim voices --only <name part>[,<name part>…]` limits the run to the clips whose file name holds one of the parts
(`--only awx` the AWACS's); of those it makes the ones that are due (§5.5), and with `--force` all of them. A line
new in both languages needs both runs (`voices` and `voices --he`, in either order): the first run leaves the deploy
(`sim::own_sounds`) to the second and says how many clips are still to make; with the model and voice packs in the cache, `HF_HUB_OFFLINE=1` and `IAF_KOKORO_PYTHON` set to the venv's Python, the step
runs without the network. Both runs come before `iaf-sim own`, which stops on a clip `voices.json` names that is
not made yet. A run without `--only` also writes the computed clips again, and their Ogg files then differ byte by byte
with the same sound (the encoder's stream serial): a new line's run takes `--only <its file>`. `iaf-sim voices --say <role>
<mode> <text> <out.ogg>` makes one line (the approval samples).

### 5.1 Betty
The user on 3 November: Betty must be intense, like the real one. The F-16's voice is Erica Lane's[^wiki]. The real calls are a clipped, firm female voice,
each warning said twice with a short gap. Two public recordings were measured (used for comparison only, never
shipped; F0 by autocorrelation of the voiced 30 ms frames, words and gaps from 10 ms frames over 10 % of the
loudest):
- Boeing's 2016 video on the F/A-18's voice, Leslie Shook[^boeing]: "Pull up, pull up", "Roll right", "Bingo".
- An upload of the F-16's VMS calls[^vms] (its source is not stated; "Altitude", "Pull up", "Warning", "Bingo").

| call | measure | F/A-18 (Boeing) | F-16 VMS upload | ours |
|---|---|---|---|---|
| Pull up | one word / gap between the two | about 0.45 s / 0.10–0.17 s | 0.36–0.46 s / 0.08 s | 0.45 s / 0.22 s |
| Pull up | F0 median | 350 Hz | 269 Hz | 269 Hz |
| Altitude | one word | – | about 0.5 s | 0.53 s |
| Warning, Bingo | F0 median | 262 Hz (Bingo) | 235, 223 Hz | 251, 256 Hz |
| all | crest factor (peak over RMS) | 12–14 dB | 10–12 dB | 8–10 dB |

Both recordings sit within about 230–1800 Hz (5–95 % of the energy; they are video soundtracks, so their band
says little about the cockpit's). Our band is 250–4000 Hz, which keeps the words clear in engine noise (inferred).
The chain (`BETTY`): Kokoro `af_heart` at speed 1.3 says the word once ("Pull up!"); ffmpeg rubberband raises it
3 semitones with the formants kept; high-pass 250 Hz and low-pass 4 kHz (4th-order Butterworth); a presence peak
+5 dB at 2.5 kHz; an 8:1 compressor above −26 dB (2 ms attack, 60 ms release); the voiced RMS to −13 dB with a soft
limit at −2 dBFS; the low-pass again on the limiter's harmonics; the word twice, 0.2 s apart. The trim keeps 80 ms after the last sample over 2 % of the peak, the last 40 ms a fade, so a word's decay is never cut (the user on A217, 22 December 2026: "make sure the end isn't cut"). Kokoro's raw voice
is 220–230 Hz, under both references, hence the 3 semitones. The 0.2 s gap lies between the F-16 upload's
0.08 s ("Pull up") and 0.23–0.27 s ("Bingo"); the user's ear decides (§7). Before (E1c, §2) and after, "Pull up" twice, 0–6 kHz:

![E1c's Piper Betty above and Kokoro's below, "Pull up" twice: the Kokoro calls are shorter, 0.2 s apart instead of 0.4 s, with stronger harmonics up to 4 kHz](img/betty_spectrogram.png)

### 5.2 The radio chain
The tower, the pilot and the AWACS (`RADIO`): pre-emphasis (x[n] − 0.9 x[n−1], a headset microphone's lift);
light drive (30 % through tanh(2.5 x)); band-pass 300–3000 Hz (4th-order Butterworth each side); a 4:1 compressor
above −24 dB (5 ms attack, 80 ms release); the voiced RMS to −17.9 dB (the level of `shared/extra/tower_numbers`,
which match the original speech) with a soft limit at −2 dBFS; the band-pass again on the limiter's harmonics (8th
order in all); band-passed hiss at −42 dB under the whole clip.

**The player's own calls** (item A21, approved by the user 2026-11-12: "we should hear our voice also asking, not
only the tower response") use the same chain heard from an oxygen-mask microphone inside the helmet (`HELMET` in
`sim_voices.rs`, mode `helmet` in `voices.json`; inferred values): pre-emphasis 0.75 instead of 0.9 and the band's top
at 2600 Hz instead of 3000 Hz (less air), +4 dB at 500 Hz, Q 0.9 (more low-mid). `sim_flight.gd` `pick()` says the
call (`PILOT_CALL` = `%S1 , %S2 , %S3`: the tower's address `<BASE>_TWR`, the callsign `<NAME>_P`, `REQ_<ID>`) framed
by the key clicks, then `radio_gap.ogg` (0.6 s of silence, `RADIO_GAP`: the controller's reply, inferred; after the
key-off's 1 s of quiet, so the answer starts about 1.7 s after the call), then the tower's answer, then the player's
readback (§3). Each base × callsign (Kidon 1–8, every seat the player can fly) × the five requests (start-up, taxi,
line-up, take-off, landing) is one joined clip ("Ramon tower, Kidon 3, request start-up.": 160 clips, since 25
November 2026; before, only Kidon 1's were whole and Kidon 2–4 played the address, the callsign and the request
apart). The parts (4 towers, Kidon 1–8, 5 requests) stay for a call to no tower.

A transmission plays like a receiver's squelch (9 November 2026; the user: "missing a bit of a quiet before / after
like a real radio"). Measured on a scanner recording of Orlando's tower frequency[^mco] (minutes 5–10, 77 openings,
70 with a voice; the squelch open where the voice band rises from the closed level, about 12 dB, to the carrier's,
about 41 dB; a word is 30 ms or more 12 dB over the carrier, so the 10–20 ms key click is not a word):

| | median | quartiles | 10–90 % |
|---|---|---|---|
| squelch open → voice | 60 ms | 10–120 ms | 10–150 ms |
| voice → squelch closed | 150 ms | 95–230 ms | 70–300 ms |

The keys (`KEY` in `sim_voices.rs`), each a computed, seeded clip:
- `key_on.ogg`: 0.1 s of quiet, the press-to-talk click (2 ms of noise under a Hann window), 0.15 s of carrier hiss
  at the clip's hiss level (the upper quartile's lead: a scanner's recording loses some of it, inferred);
- `key_off.ogg`: 0.15 s of carrier hiss (the median tail), an 80 ms squelch burst falling away, the click, 1 s of
  quiet (since 25 November 2026, the user: "after the radio voices there should be a sec of silence, otherwise it
  sound like it is cat in the end", that is cut; 0.2 s before). Every keyed call ends with it: the tower, the AWACS,
  the wingmen, the tanker and the player, in both languages, so the next call starts about 1.1 s after the last one's
  click (1.07 s measured in the encoded clips).

A `radio` clip (eject, the friendly-fire calls, the map edge) carries both. A tower call is several clips back to
back, so they carry only the hiss and `radio.gd` `say()` plays `key_on.ogg` before them and `key_off.ogg` after them
when `Settings.radio_key_clicks()` is true: in the sim; the original game plays its particles alone. `kch2.ogg` (the
click when no tower answers) is the key-off; `twr_pause.ogg` (the "," particle) 0.2 s of hiss. All noise is
computed and seeded: a voice clip's hiss from its key (§5.5), so a clip made again from the same input has the same
hiss.

### 5.3 Setup and licences
Kokoro runs only where the clips are made, never at the player's setup: the clips ship in the repository.
- **Setup** (once, outside the repo): `python3 -m venv --system-site-packages VENV`, then `VENV/bin/pip install
  "kokoro>=0.9.4" scipy num2words spacy phonemizer-fork espeakng-loader`, the system packages `espeak-ng` and ffmpeg
  with libvorbis and rubberband, and the `rubberband` command (version 3 or later, for the clips with `takes`, §3.3). The model and voice packs download from Hugging Face into its cache on the first run
  (about 330 MB); spaCy downloads `en_core_web_sm`.
- **Licences**, checked on the model card and repository[^kokoro] on 9 November 2026: the model is Apache-2.0; the
  voice packs (`voices/*.pt`) are files of the same repository, which declares Apache-2.0 and gives them no other
  licence; the training data is public-domain, permissively licensed (Apache, MIT) and synthetic speech, plus two
  CC BY sets the card names: Koniwa `tnc` (CC BY 3.0) and SIWIS (CC BY 4.0). The `kokoro` and `misaki` Python packages
  are Apache-2.0; espeak-ng (GPL-3.0) runs only while the clips are made and is not shipped. The credit lines: §6.

### 5.4 Hebrew: BlueTTS
The Hebrew clips (§3.1) are BlueTTS BlueV3[^blue]: the code and weights MIT, the RenikudPlus G2P Apache-2.0, the
voices CC BY 4.0 (made from LibriTTS-R speakers), the vocoder OpenRAIL-M ([research/hebrew-voices.md](research/hebrew-voices.md)
§4 and §6 list each file, its licence and size). Like Kokoro it runs only where the clips are made, never at the
player's setup or in the game: the clips ship in the repository and `iaf-sim own` deploys them.
- **Setup** (once, outside the repo; `tools/modern-iaf/blue_tts.py`'s header): a folder (named by `IAF_BLUE_DIR`)
  with the BlueTTS code (git 91b1789), the BlueV3 ONNX files with the int8 vector estimator and the voices, and the
  RenikudPlus model; a Python with onnxruntime, numpy, soundfile and renikud-plus (`IAF_BLUE_PYTHON`); ffmpeg. Run:
  `IAF_BLUE_DIR=DIR IAF_BLUE_PYTHON=VENV/bin/python nice target/release/iaf-sim voices --he [--only <part of a file
  name>]`: about 0.5 s a clip on a laptop's CPU, each line from the same seed.
- **Speed and delivery.** BlueTTS has no style control (its guidance scale and step count change the voice's
  grain, not its pace); each voice speaks at speed 1.0 (`he.voices`; the instructor's too, the user, 3 December
  2026: "1.0 should be used"), the WSO's `michael` and `noa` at 1.1 and two semitones higher (§3.2). `IAF_BLUE_SPEED` says a run at another speed (an approval sample's other pace).
- **The instructor's ending.** An instructor's clip on the intercom ends in 1 s of silence (`KEY.quiet_after`), as a
  radio call does after its key-off (the user, 3 December 2026: "in the end, it missing a second of silence"). The
  English intercom clips end on their last word; `instructor_calls.gd` queues `wso_gap.ogg` (0.5 s) after each.

**Earlier: Piper and SASPEECH (2–3 November 2026, not used).** Piper's only Hebrew voice is `he_IL-saspeech-medium`. It is trained on SASPEECH[^saspeech], whose licence is custom
and non-commercial: the recordings belong to the Israeli Public Broadcasting Corporation (Kan), the speaker is the
journalist Shaul Amsterdamski, and broadcast use and anything that suggests Kan's endorsement are not allowed. That
is not an open licence like the rest of the sim's data. The options were: ship SASPEECH clips under its
non-commercial terms, English only for now, or record Hebrew ourselves; the user chose English only for now
(2026-11-03, plan.md); BlueTTS, an open model, replaced the question on 20 November 2026. Kokoro has no Hebrew voice. Tested 2026-11-02: Piper's Hebrew phonemizer (Nakdimon diacritics, then rule-based
IPA) puts the stress on the last syllable of almost every word ("mˈigdal" for migdˈal, "ʁuχˈa" for ʁˈuaχ), with or
without diacritics in the text; hand-written IPA fixes it, so every Hebrew line carries its IPA. A sample tower call
was made with it for the user's approval (not in the repo).


The subtitles: every tower particle has its Hebrew text (`text_he`, gender-neutral: "אישור המראה",
"הסעה למסלול", "המתנה במקום"), compiled by `iaf-sim own` into `phraseparticles_he.trx`. In Hebrew `radio.gd` prints
the phrase from those while it plays the Hebrew clips ([training.md](training.md) §8). Each printed line is kept
in both languages (`radio.gd subtitles`), so the flight's band re-prints it after a language change
([front-end.md](front-end.md) §8).

### 5.5 Which clips a run makes
A run (`voices` or `voices --he`) makes a clip only when it is due. `modern-iaf/data/voices.lock.json`, committed with
the clips, records each clip's file (under `modern-iaf/data/sounds/`) and its key. The key is a hash of everything
that shapes the clip:
- the line said: the English text, or the Hebrew text with the IPA of its words (`he.ipa`, `he.ipa_f`);
- the voice, its speed and its `semitones`, or the clip's `takes` in that voice (§3.3);
- the chain (`mode`) with its settings (`BETTY`, `RADIO`, `HELMET`, `CLIPPED` with `HIT`, or `KEY`), the limit, the Ogg quality and the
  sample rate; `cut` and `repeat`;
- the silence after the clip (an instructor's intercom call: 1 s);
- the speech engine and its model (`KOKORO_MODEL`, `BLUE_MODEL`) and the chain code's revision (`CHAIN`), all in
  `sim_voices.rs`.

A clip is due when its file is missing, when the lock has no entry for it, or when its key differs from the lock's.
The run says only the due lines (no speech step at all when none is due), writes each clip and then its lock entry;
the lock is saved also when a clip fails. The other clips stay untouched: the speech engines do not say a line
byte for byte the same twice, so remaking an unchanged clip would change its file.
- **The computed clips** (`kch2`, `twr_pause`, `key_on`, `key_off`, `radio_gap`, `wso_gap`) are in the lock too, keyed
  by their recipe: the file name, `CHAIN`, `RADIO`, `KEY`, the seed, `RADIO_GAP` (`wso_gap`'s also `WSO_GAP`), the Ogg quality and the sample rate. One is
  due when its file is missing, its key differs from the lock's, or `--only` names it; `--force` leaves them as they
  are. Another ffmpeg or libvorbis can encode the same samples into other bytes, so a run on another machine leaves
  them untouched unless their recipe changed. A change to their code (the noise, the click, their lengths) raises
  `CHAIN`.
- **`--force`** makes every clip the run covers (with `--only`, every clip it names).
- **A new model or chain code.** Change `KOKORO_MODEL` or `BLUE_MODEL` for a new model or engine version, `CHAIN`
  for a change to the chain code that should remake every clip.
- **A clip made outside a run** (by hand, or the clips made before the lock, 7 December 2026): `cargo test -p
  iaf-tools adopt_committed_clips -- --ignored` records every clip on disk as made from today's input.

The lock lies beside the sound folder, not in it: the folder is an input of `iaf-sim own`'s stamp, so a run that makes
no clip leaves the player's setup as it is (`stamp::tests::the_voices_lock_is_no_sim_input`).

## 6. Credits the sim's wizard and credits roll need
The credits the sim shows are the `sim` records of `shared/credits.json` (freesound.org, Kokoro, BlueTTS, Modern IAF
music, FluidR3_GM); their human copy is [docs/credits.md](../../docs/credits.md) "Modern IAF data".

## 7. Open
- A human listening pass at game volume (§1.1), and the user's verdict on the Kokoro voices and Betty's pace, pitch
  and gap (§5.1; the clips on the approval page, item A5).
- Loops as Ogg Vorbis: a looped ogg may click at its seam where the WAV did not (listen to the engine, the gun and the
  air-brake wind).
- The 1998 waypoint and flight reports (`radio.gd`'s other templates) are silent on purpose: §3.3.
  The wingman commands and the flight's calls are voiced ([ai-plan.md](ai-plan.md) F5), and so are the
  AWACS's contact calls ([ews.md](ews.md) §7).
- The cockpit sound model (§1.9): the canopy's real transmission loss, the helmet in flight, the air-conditioning
  hiss, and the user's listening.
- The core sounds (§1.3–§1.8): the cockpit's idle-to-military step, the wind's real spectrum, the gun's spin-up, a
  real canopy's run time, the gear and flaps clips against a real F-16, the F-35I's own IPP.
- The F-35I's engine loops are the F-16's: no usable F135 recording was found (§1.16).
- The launches, bursts, chaff and F-15 loops (§1.15, §1.16) by ear, and the calls of a lost Kidon 1-2 and 1-4 (§3.3;
  the user heard 1-3's): measured, not heard.
- The afterburner (§1.2): the light-off delay after the detent, the level in the cockpit, a comparison with
  FlightGear's F-16 sounds.

## 8. Checks
- `cargo test -p iaf-tools --lib sim::`: every row's clip and every particle's clip exists and is a 22050 Hz mono
  Ogg Vorbis file; every joined particle names particles, and the training missions' calls have their joined clips;
  every code the shared code plays has a row and every file it opens by name exists; the templates `radio.gd`
  calls exist and name only particles; a stale file is removed; the key table has 289 records, labels where shown, no
  key bound twice, and only keys the reader can press.
- `cargo test -p iaf-flight --lib cockpit_sound`: the classes, the mass law and the low-pass's fit, the levels.
- `modern-iaf/tests/test_mvp.gd`: the classes' buses, the low-pass and the engine's level from the cockpit, unmuffled
  from outside and muffled again back in the cockpit; the wind capped at 700 kt. The original's `test_sounds.gd`: the
  model off, the category buses only.
- `modern-iaf/tests/test_m0_boot.gd`: every row's clip and every particle's clip of the compiled tables opens in Godot
  as Ogg Vorbis, and `KCH2.WAV`, `EndWorld.wav`, `cock_g_02.wav` open their ogg (2026-11-03).
- `modern-iaf/tests/test_music.gd`: the sting on the start, then the theme looped on the Master bus from the root's
  player; the other screens keep it on; Fly fades it out and the flight has it stopped; back in the front end it plays
  again (2026-12-03).
- `modern-iaf/tests/test_radio_calls.gd`: the pilot's start-up call in one clip, framed by the keys, the gap, then
  the tower; the band's two lines in that order; the taxi greeting by the sim's table at 04, 08, 14, 16, 20 and
  23 h (2026-11-12).
- `cargo test -p iaf-tools --lib sim_voices`: the band-pass passes 1 kHz and cuts 100 Hz and 6 kHz by over 20 dB;
  the compressor's ratio; Betty's level, peak and repeat; a radio clip is a phrase plus both keys; the keys' quiet, lead and tail.
- Measured with ffmpeg's EBU R128 (a clip padded with 0.5 s of silence), 9 November 2026; no clip reaches full scale:

| clips | count | integrated loudness | true peak |
|---|---|---|---|
| Betty | 13 | −16.7 … −14.3 LUFS | ≤ −2.8 dBTP |
| whole calls and joined runs (phrase) | 36 | −19.6 … −18.6 LUFS | ≤ −1.7 dBTP |
| heads of runway calls | 24 | −19.5 … −18.6 LUFS | ≤ −2.4 dBTP |
| runways | 48 | −20.9 … −17.3 LUFS | ≤ −2.2 dBTP |
| particles | 25 | −21.0 … −18.0 LUFS | ≤ −2.6 dBTP |
| radio (eject, friendly fire, map edge) | 5 | −20.3 … −18.6 LUFS | ≤ −1.8 dBTP |

[^fs]: Freesound, each sound's page linked in SOURCES.md; CC0 1.0: https://creativecommons.org/publicdomain/zero/1.0/
[^f15idle]: daveincamas, "PracticeScramble.WAV", freesound, CC BY 4.0: https://freesound.org/people/daveincamas/sounds/221667/
[^f15ab]: daveincamas, "AnotherPairOfF-15s-SecondWithAfterburner.WAV" ("The second one was using his afterburner which he shut off when he was right in front of us"), freesound, CC BY 4.0: https://freesound.org/people/daveincamas/sounds/221666/
[^f35fly]: johnnythesalesman, "F35 Jet Low-Flyby.mp3", freesound, CC BY 3.0 (measured only): https://freesound.org/people/johnnythesalesman/sounds/431473/
[^f35four]: dwightsabeast, "Slow-Jet-Flover.wav", freesound, CC BY 3.0 (measured only): https://freesound.org/people/dwightsabeast/sounds/515947/
[^f35high]: klankbeeld, "high altitude Lockheed Martin F35 fighter jets", freesound, CC BY 4.0 (measured only): https://freesound.org/people/klankbeeld/sounds/860170/
[^f35b]: qubodup, "F-35B Jet Vertical Landing.flac", freesound, CC0 1.0 (measured only): https://freesound.org/people/qubodup/sounds/162439/
[^hush]: "F-16 Engine run with afterburner in hush house", YouTube (reference only): https://www.youtube.com/watch?v=IYQT__FP5_w
[^osh]: "F-16 Fighting Falcon Afterburner Takeoff at Oshkosh 2021", YouTube (reference only): https://www.youtube.com/watch?v=itiPxCPupiA
[^rr1]: Rudmer_Rotteveel, "2 Royal Dutch Airforce F-16 Fighting Falcons flyby", freesound, CC0 1.0: https://freesound.org/people/Rudmer_Rotteveel/sounds/343746/
[^rr2]: Rudmer_Rotteveel, "2 RNLAF F-16 Fighting Falcons flyby (noisy/with birds)", freesound, CC0 1.0: https://freesound.org/people/Rudmer_Rotteveel/sounds/343747/
[^start]: "F16 Engine Start Sequence", YouTube (reference only): https://www.youtube.com/watch?v=dRa-Hm9D9bg
[^kf16]: "Engine starting ROKAF KF-16C", YouTube (reference only): https://www.youtube.com/watch?v=FRoIYw2rMa0
[^f16net]: F-16.net forum, "JFS and avionics question" (the flight manual: "As the engine accelerates through 50 % rpm, a sensor causes the JFS to shut down automatically"), https://www.f-16.net/forum/viewtopic.php?p=13518
[^gun1]: "F-16 Fighting Falcon Firing 20 mm M61A1 six-barrel Gatling gun", YouTube (reference only): https://www.youtube.com/watch?v=kcBfNBZ1i-4
[^gun2]: "F-16 Firing M61A1 Vulcan cannon", YouTube (reference only): https://www.youtube.com/watch?v=armF8r9fW9k
[^skid]: craigsmith, "R02-24-Airplane Tire Skid.wav", freesound, CC0 1.0: https://freesound.org/people/craigsmith/sounds/479498/
[^wiki]: Wikipedia, "Voice warning system" (Erica Lane, the F-16's voice; Edworthy et al. on pitch and urgency):
    https://en.wikipedia.org/wiki/Voice_warning_system
[^kokoro]: Kokoro-82M, model card (licence, training data, the CC BY sets) and VOICES.md (the voices' grades): https://huggingface.co/hexgrad/Kokoro-82M
[^boeing]: Boeing, "“Bitchin’ Betty” Says Farewell: Beloved Voice Behind Boeing’s F/A-18 Super Hornet Retires", YouTube, 7 March 2016 (reference only): https://www.youtube.com/watch?v=yx7-yvXf6f8
[^amc69]: General Civil Aviation Authority of the UAE, "AMC-69 UAE Radiotelephony Standards", issue 03 (1 February
    2021): §2.10.4 (the readback items, "a full readback followed by the aircraft callsign"), §3.6 (the take-off
    clearance: "ETIHAD 115 SURFACE WIND 310 DEGREES 07 KNOTS RUNWAY 31 CLEARED FOR TAKE-OFF", read back "CLEARED FOR
    TAKE-OFF RUNWAY 31"), §3.14 ("GOING AROUND"), the cancelled take-off's "HOLDING":
    https://www.gcaa.gov.ae/en/epublication/EPublications/Standalone%20AMC/AMC%20-%2069%20-%20UAE%20RADIOTELEPHONY%20STANDARDS%20-%20ISSUE%2003.pdf
[^mco]: The Radio Bunker, "Orlando International Airport Air Traffic Control (ATC) Recording 9/4/23", YouTube, 4 September 2023, an unedited scanner recording (reference only): https://www.youtube.com/watch?v=fN27WatToP8
[^vms]: Recep Yünce, "F-16 Voice Warning System & Alarms", YouTube, 18 June 2021 (reference only; the source of the recording is not stated): https://www.youtube.com/watch?v=LtyxrdLwVsU
[^saspeech]: OpenSLR, "SASPEECH" (SLR134), licence summary: https://www.openslr.org/134/
[^gentex]: Gentex Corporation, "ANR Technology for HGU-55/P" data sheet, rev. 2022-06-13 (passive attenuation mean and
    standard deviation by octave, ANSI S12.6-2016 Method A): https://shop.gentexcorp.com/content/ANR_Technology_55P_Gentex_Data_Sheet.pdf
[^kuronen]: P. Kuronen, "Military aviation noise: noise-induced hearing impairment and noise protection", University of
    Oulu, 2004 (abstract): https://urn.fi/URN:ISBN:9514274261
[^cn]: "Effect of fighter cockpit noise on pilot hearing" (Chinese), PubMed 11541270 (abstract: 110 dB(A) in the
    cockpit): https://pubmed.ncbi.nlm.nih.gov/11541270/
[^kus]: Kuş and Zafer, ICCFD12 (2024) paper 2-B-01, the boundary-layer noise of a Falcon-type canopy:
    https://www.iccfd.org/iccfd12/assets/pdf/papers/ICCFD12_Paper_2-B-01.pdf
[^ac20]: FAA, Advisory Circular AC 20-133, "Cockpit Noise and Speech Interference Between Crewmembers":
    https://www.faa.gov/documentLibrary/media/Advisory_Circular/AC_20-133.pdf
[^canopy]: DTIC ADA239984 (the F-16A's canopy: monolithic polycarbonate about three quarters of an inch thick):
    https://apps.dtic.mil/sti/pdfs/ADA239984.pdf
[^f15d]: Matt Dunn, "F 15D Incentive Flight Strafing 20MM", YouTube, 19 December 2015 (reference only; the bursts at
    11:21 and 12:48): https://www.youtube.com/watch?v=5OxjiD3uaE8
[^stress]: Second-hand, from a search engine's summary of these papers (the first site refuses automated access): R. Ruiz,
    E. Absil, B. Harmegnies, C. Legros, D. Poch, "Time- and spectrum-related variabilities in stressed speech under
    laboratory and real conditions", Speech Communication 20 (1996), real cockpit voice recorder speech:
    https://blogs.univ-tlse2.fr/robert-ruiz/files/2012/02/Ruiz-speech-com-96.pdf; a NASA Ames study of pilots'
    read-backs (no link between workload and F0 or rate; it cites Brenner and Shipp 1987, heart rate linked to both):
    https://ntrs.nasa.gov/citations/20130013791.
[^blue]: BlueTTS, GitHub repository at 91b1789 (19 November 2026), its model card and LICENSES.md: https://github.com/maxmelichov/BlueTTS
[^pereg-fouga]: Alon Pereg, "לקראת ראשוני – סולו פוגה" (his IAF flight course on the Fouga, 1978), read
    3 December 2026, https://alonpereg.co.il/ראשוני-סולו-פוגה
[^pereg-a4]: Alon Pereg (IAF lieutenant colonel, reserve), "סולו ראשון במטוס עיט", Markia Shchakim, 10 June 2022,
    read 3 December 2026, https://sky-high.co.il/2022/06/10/סולו-ראשון-במטוס-עיט/
[^aim-ident]: FAA, *Aeronautical Information Manual*, chapter 1, section 1, the DME's identification (second-hand,
    from a search engine's quote): https://www.faa.gov/air_traffic/publications/atpubs/aip_html/chap1_section_1.html
[^caab-ident]: Civil Aviation Authority of Botswana, *Civil Aviation (Radio Navigation Aids) Regulations*, 2022
    (second-hand, from a search engine's quote):
    https://www.caab.co.bw/wp-content/uploads/CIVIL-AVIATION-RADIO-NAVIGATION-AIDS-REGULATIONS-2022.pdf

[^wasapi]: Godot 4.7.2, `thread_func` in [drivers/wasapi/audio_driver_wasapi.cpp](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/wasapi/audio_driver_wasapi.cpp).

[^wasapi-fix]: Godot pull request 104839, [Suppress error when device is invalidated after `IAudioClient::GetBufferSize`](https://github.com/godotengine/godot/pull/104839),
    merged for 4.8.

[^driver-pick]: Godot 4.7.2, `AudioDriverManager::initialize` in [servers/audio/audio_server.cpp, line 227](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/audio/audio_server.cpp#L227);
    the empty `set_output_device` the silent driver inherits is in [audio_server.h, line 109](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/audio/audio_server.h#L109).

[^wasapi-end]: Godot 4.7.2, [audio_driver_wasapi.cpp, lines 837–838](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/wasapi/audio_driver_wasapi.cpp#L837-L838)
    (`exit_thread.set()`; 4.8: lines 833–834). The thread starts only in `init` (line 602) and reads the chosen device at line 869.
