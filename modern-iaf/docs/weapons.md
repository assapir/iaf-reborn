# Modern IAF's weapons

**Terms:** bdb = the object database the sim compiles (`sim.bdb`, [data-formats.md](data-formats.md) §2); tick = one
gun shot of the shared code, every 0.2 s ([../../docs/weapons.md](../../docs/weapons.md) §3); master arm = the switch
that lets a weapon fire.

The sim flies the shared weapons code of the original game ([../../docs/weapons.md](../../docs/weapons.md)) with its
own data: the gun, chaff and flares, and the stores the briefing's Arming page hangs (bombs, guided bombs, missiles,
tanks), which drop and fire in every flight (§4).

## 1. The gun's rounds
Each flyable jet's rounds are its unit record's `loadout` entry for the gun (`data/db/units/<id>.json`). `iaf-sim db`
compiles the count into the bdb as station 9's count, and the gun counts it down to empty. Weapon data Real's per-type
table (`real_weapons.gd` `GUN_ROUNDS`) is the original game's; the sim keeps the bdb's count
(`Settings.real_bdb()`).

| jet | gun | rounds | source |
|---|---|---|---|
| Sufa (`f16i`) | M61A1 20 mm | 511 | the F-16's[^gdots]; the two-seat Sufa's count is not published (inferred the same) |
| Barak (`f16d`) | M61A1 20 mm | 511 | as the Sufa |
| F-35I (`f35i`) | GAU-22/A 25 mm | 180 | the F-35A's[^w-f35][^twz-gau22]; the F-35I's count is not published (inferred the same) |

The M61A1 fires 6,000 rounds a minute[^w-m61]: 20 rounds a tick, so 511 rounds last 5.1 s. The F-35I fires its
own record, `25mm` ("25 MM" on the displays), at the GAU-22/A's 3,300 rounds a minute[^gdots-gau22][^twz-gau22]
(`real_weapons.gd` `GUNS`): 11 rounds a tick, so 180 rounds last 3.3 s.

A 2015 video of an F-35A's gun shows 181 rounds fired[^mil-181]; the sources above give 180.

The Adir's round is the PGU-48/B, the F-35A's standard one[^twz-gau22]: Rheinmetall's frangible armour-piercing
round[^rwm-pgu48], a 243 g projectile with a tungsten core that leaves at 908 m/s[^rwm-fap] (the brochure's name is
PMB352; that it is the PGU-48/B is inferred). Which round the Israeli Air Force loads is open (inferred the same). For
comparison, the PGU-47/U APEX leaves at 970 m/s with 223 g[^nammo-apex], and General Dynamics gives the gun 1,085 m/s
with training and high-explosive rounds[^gdots-gau22]. A 25 mm hit does 190 on our damage scale, the 20 mm's 100
scaled by the muzzle energy (inferred): 100 kJ against 53 kJ for the M61A1's 99 g at 1,030 m/s[^w-m61]. Two hits
destroy a fighter, the 20 mm needs three.

`iaf-sim db` refuses a unit that has an `airframe` (a flyable jet) and no gun count, so no jet flies with an empty or
endless gun.

The rounds fly the shared Weapon data Real ballistics (the sim fixes `weapon_data` "real"): the jet's velocity plus
the muzzle velocity, the M56's drag (sea-level 3,450 → 1,677 ft/s over 1,000 m, fitted to the GD-OTS chart) scaled
by the air density, and gravity. They leave along the HUD's gun cross (the cockpit's `[HUD] GunElevationDeg`), and
the HUD's EEGS funnel reads the same ballistics, so a round passes through the funnel's centre at its range. The
GAU-22/A's 25 mm round flies the M56's drag (inferred: no public drag figure for the PGU-47 / PGU-48). Figures,
sources and tests: [../../docs/real-weapons.md](../../docs/real-weapons.md) §1.4.

## 2. The gun's and the effects' art
`iaf-sim own` draws the gun's art and the effects' sprites from formulas (no source image; ours: the gun's in
`crates/iaf-tools/src/sim.rs`, the effects' in `sim_effects.rs`) into the original's resource layout,
`converted/own/resource/3dobjects/`:

| file | drawn as | look |
|---|---|---|
| `gunfire.tga` | the muzzle flash without Detailed effects: the original's two crossed quads, 0.6 m wide, 0.85–1.15 m long, while the gun fires; also at the AI jets' guns and the anti-aircraft gun's barrels | a flame white-hot at the muzzle, tapering forward to an orange tip |
| `afterburn.png` | the afterburner: two nested cones from the nozzle, added (`afterburner.gd`) | a blue-white core at the nozzle, then yellow-white and orange fading to the tip, three shock diamonds as brighter bands |
| `missflr.png` | a flare and a missile's motor glow without Detailed effects (`decoy_fx.gd`, `trails.gd`) | a white-hot point about 1 m across in a tight yellow glow, a faint warm halo, clear well inside the rim: released flares show as separate bright points |
| `chaff.png` | nothing: the chaff cloud draws its own strips ("Chaff" below) | grey foil with bright glints |
| `trail.png` | the smoke trails without Detailed effects, the wingtip trails (`trails.gd`) | white smoke, dense when young, wider and thinner with age |
| `w_splash.png`, `w_circle.png` | a hit's splash and ring on the water without Detailed effects (`damage_effects.gd`) | a spray column wide at the water; a foam ring |

`player_weapons.gd` reads the gun's two from `Settings.own_dir()`, the same path that gives the original game its install's
`gunfire.tga`. The effects read theirs through `Settings.effect_art(rel)`: the converted original sprite in the
original game, the file of the same name here.

The chaff and flare records give their decoys a flight of their own (`motion`, inferred), through the shared decoy
flight ([../../docs/weapons.md](../../docs/weapons.md) §10): the decoy leaves at the jet's speed toward an aim point
2 km ahead and a little below (`_fireEndVec` 0, 2000, -60 for a flare, -30 for chaff) and slows at `_absAcceleration`
(flare -40, chaff -150 m/s²) to 5 m/s. Chaff flies that line: it stops in the air about 75 m behind the jet after 1 s.
A flare flies as a light, draggy pellet does (`player_weapons.gd` `decoy_at`, inferred from release footage): from the
jet's speed along that line its speed falls as e^(−1.2 t) (a quarter left after 1.2 s), and it falls under gravity
toward 35 m/s, never below the ground (the two rates are tuned to the footage, not derived from one drag). At 230 m/s a flare is about 135 m along its line after 1 s (the
jet 95 m ahead of it), 5 m lower, and about 175 m along and 16 m lower after 2 s; it burns to the 4 s cap. Its smoke,
laid where it flew, arcs down behind the jet. A missile decoyed by a flare flies to that same point (`target_state`,
`decoy_position`). `test_sim_gun.gd` checks the decoy flights.

**Flares** (`decoy_fx.gd`, `missile_fx.gd` `flare_head` and `point`, ours; 2026-12-02): each burning flare is a
white-hot light, the missile motor's glow 10 m across and at least 12 px wide on screen, and trails the missiles'
smoke (below), 0.45 of its width and fading out over 6 s: white-grey, thin at the flare, widening and breaking up as
it ages. Flares have their own 32 smoke trails apart from the missiles' 24 (the oldest goes first). Without Detailed
effects the flare is `missflr.png` with a thin `trail.png` ribbon (`trails.gd` `FLARE`: 0.2 m wide, 1.2 s) in place of
the original's white puffs (3.2 → 9.6 m every 1/30 s), which around the sim's sprites read as one cloud of smoke.

**Chaff** (`decoy_fx.gd` `CLOUD_SHADER`, ours; 2026-12-30): each chaff decoy is one cloud of 900 thin foil strips
(28 × 3 cm, drawn at least about a pixel wide, a thinner one fainter instead). The cloud flies and stops with the
decoy, some strips trailing back toward the jet. It opens to about 8 m around within a second, then spreads by 0.9 m/s,
sinks by about 0.5 m/s, drifts with the wind and fades out over 9 s. Each strip tumbles and flashes as its face turns the sun
to the camera; the light is the missile smoke's, so it is dark at night. The strips are one batch from Rust
(`iaf_avionics::fx::chaff_cloud`), shared by every cloud and turned for each. The sizes and times are inferred (real
strips are hair-thin and hang for minutes).

**Tracers** (`player_weapons.gd` `tracer` and `TRACER_SHADER`, ours; 2026-12-02): the rounds of a gun record without
a model, the player's and the AI's and the anti-aircraft guns' alike, draw as one streak along the round's way. Its
length is the way the round flew over the last frame (at most 1/45 s, and never past the muzzle), as a camera's exposure
smears a real tracer. Its width is 2.4 px at 1080 lines (the same angle at any resolution), or its burning glow's
0.12 m up close if wider; seen end on, from the cockpit, it is a round point that wide. It is an orange-hot core in a red edge, brightest at the round and fading toward the tail; it covers what is behind it where it is dense (premultiplied), so it stays orange against the daylit sky rather than adding up to white.
A round's tracer shows for the first 1 s of its flight and fades out over the last 0.25 s of it (inferred; the user,
2026-11-17: "flare of bullets stay for too long and are too big").

**Missile smoke** (`missile_fx.gd`, Modern IAF's, ours; 2026-12-02; the shared smoke in
[../../docs/rendering.md](../../docs/rendering.md) §6): a smoke point is laid every 10 m of the missile's way, their
births spread over the frame by the way, rather than one a frame; seen down the trail, each round end-on puff reaches
back to the point before it, so the trail is one plume rather than a row of discs. The smoke's shadow side is as dark
as 30 % of its sunlit side, its billows' light and shade are twice as strong, it swells and narrows within 1.5 s of
leaving the motor, and from 0.4 s on it breaks up along its length into lumps and gaps, fully by 5 s. Its sunlit side
keeps the spotting brightness floor (0.95, 0.7 up close); beyond about 250 m the floor applies per pixel, as in the 1998 game's smoke.
Within about 250 m of the camera its edge thins out over the whole width, bent by billows of 2 to 6 m, with no
sub-metre noise (the shared shader's cuts the smoke into flakes there). It fades out over its last 3 m before the
ground, a jet or a building, and toward the camera from 3 m plus two widths. The end-on puffs that overlap thin each
other, and stay off where they stand further apart than the smoke is wide (just behind the motor), so they never show
as the rungs of a ladder.

**Fireballs** (`damage_effects.gd` `_fire`, `gpu_fx.gd` `fireball`, ours; 2026-12-02; inferred from air-to-air kill and
warhead test footage): every fireball and small fire of the shared explosions (a missile's burst, a hit unit's
fireball, a destroyed unit's, a gun round's strike, a burning piece, a bomblet) is sized to what burns rather than to
the 1998 sprite (256 m across for a fireball, 38 m for a small fire): 3.5 × the unit's size (half its record's radius;
a missile's burst 21 m; at most 40 m), 4 m for a small fire. A fireball is a white-hot flash, 18 ragged tongues of fire thrown out
unevenly and stretched along their way (up to 4 times as long as wide while fast), slowing and cooling from
yellow-white to dark red over 1.4 to 2.6 s, then 10 balls of dark smoke boiling out of it and lingering 6 to 10 s,
18 hot sparks and 14 dark fragments flung out and falling. A small fire is a 0.3–0.6 s flash with 5 sparks and a wisp of
smoke. The times grow with the square root of the size. The smoke puffs of the shared damage rules (a hit unit's smoke,
the broken pieces' and streamers' trails, a burst's puff) start at most 4 m wide (12 m at their end; the 1998 puff's
12.8 m, 38 m at its end, merged a falling jet's trail into one wall), laid at most 2.4 m apart along the way of a moving unit, a broken piece or a streamer, so each trail is one band.

Pictures and clips (`modern-iaf/tests/_weapon_fx_shot.gd`, before and after from the same cameras): the tracers, the
smoke, the kills and the flares against the sky and the ground, a missile kill and a gun kill.

**Bomb hits** (2026-11-25; `player_weapons.gd` `_explosion_effect`, `damage_effects.gd` `bomb_hit`, `gpu_fx.gd`
`bomb_hit`): a bomb's hit on land (a burst within 10.5 m of the ground) is the sim's own; an air burst keeps the original's flash and streamers; a hit on water has its own look ("Water hits" below), and the 1998 game keeps the
original's grey smoke domes. Its size goes with the cube root of the record's explosive (`power` / 50 kg; k = 1 for a
Mk 82's 89 kg, 1.7 for a Mk 84's 429 kg): a lens flash; a fireball about 20 m · k across, gone in about 1 s; 40
white-hot fragments; 90 dark clods of earth and stones thrown up to about 60 m · k, falling back over 3 to 6 s; a skirt
of dust rolling out and lifting along the ground; a wide stem of earth and smoke under a broad cauliflower crown about
70 m · k up and wider than high, which thins out over half a minute and drifts with the wind. The column is drawn in
the dust's brown-grey (`dust` in the smoke shader), as in the photograph (plain grey reads blue under the sky's
light). The shape was matched to a photograph of three Mk 82s on the
Grayling range (a narrow dark stem, a wide crown, a low dust skirt)[^grayling]; the sizes are inferred. It draws with
Graphics → MORE "Particle effects: Detailed" (on by default in the sim); with it off the original's look stands in.
Pictures: `_effects_shot.gd` `EFX_ONLY=bomb` (`EFX_BOMB=original`: the original's look, `EFX_BOMB_KG`: the charge).

**Muzzle flashes** (`combat.gd` `_muzzle`, ours): each round an AI jet or the ZSU-23-4 fires shows the player's muzzle
flash for 0.2 s, the time to the next round, so a burst reads as one flickering flame. A jet's stands at its gun, by
its aircraft definition; the ZSU's, 1.8 times the size for its four barrels, at the ends of its model's barrels and
along them (the model is one piece: its turret does not turn). With Graphics → MORE "Particle effects: Detailed" the
flash is a ragged flame about 1 m long that faces the camera, round where the gun points at it, torn anew in every picture
(`player_weapons.gd` `FLASH_SHADER`; its shape is inferred); with it off it is the sprite, drawn by its alpha.

**Water hits** (`damage_effects.gd` `_water_fx` and `_foam`, `gpu_fx.gd` `water_hit`, ours; inferred from photographs of
shell and bomb splashes): a hit on water throws up a column of white water that falls back by its own weight, a lower crown
leaning out round it, fine spray about its foot, and foam that spreads in a ring and breaks up. The column is
4 m high for a cannon round, 36 m for a large bomb and at most 45 m (inferred: 4 m times the square of the splash's scale in
the shared damage rules). Its light follows the sun's, dim at night. It draws with Graphics → MORE "Particle effects: Detailed" (on by
default in the sim); with it off the two sprites stand in. A large hit is 122 particles, a round's 39, from the
effects' pools. Pictures: `modern-iaf/tests/_gunfire_water_shot.gd`; test: `test_gunfire_water.gd`.

A gun record without a model (the sim's `20mm.json`) draws its rounds as tracers (above); the original's gun
record has a model and draws it.

A 1.2 s burst at Ramon, from the cockpit (top) and the chase view (bottom), the graphics options at their best
(`modern-iaf/tests/_gun_shot.gd`):

![A burst from the Sufa's cockpit and the chase view](pictures/weapons/gun_burst.webp)

### 2.1 Wrecks and craters
A destroyed ground target stays as a wreck, and a bomb leaves a crater (`shared/mission/wrecks.gd`; the rules in
`crates/iaf-avionics/src/wreck.rs` and, for a building, `ruin.rs`; `IafWreck`). The 1998 game has neither: its destroyed units vanish
([../../docs/damage.md](../../docs/damage.md) §2.2).

**What leaves a wreck.** Every ground unit from its fatal hit on (state 3, 4 or 5), and an aircraft hit on the ground.
A jet shot down in the air leaves none. The wreck is made from the unit's own model by one rule, so a new model needs
no damaged version of its own:

| unit | wreck |
|---|---|
| vehicle, launcher, radar, gun | dented and sagging, down on its rims, some wheels blown off and lying beside it; what stood high (a launcher, an antenna) fallen to one side, a mast laid over. Without wheels of its own in the model the hull lies on the ground |
| parked aircraft, an aircraft hulk of the range | down on its belly, the back broken and burnt through, one wing on the ground, the fin leaning |
| building | a ruin on its own outline: see "A ruin" below |
| a shoulder-fired missile team | only the launcher tube on scorched ground |
| strafe panel | the poles and the torn cloth flat on the ground behind the earth berm, which stays; no fire, no burnt ground (inferred) |
| anything on the water | lists, burns and goes down in 2.5 minutes |

What a unit becomes follows from what it is, never from its size: its class (an aircraft, a ship), else the `wreck`
of its unit record ([data-formats.md](data-formats.md) §3). A part of an air-defence site has no record and is a vehicle.

| `wreck` | ground targets |
|---|---|
| `vehicle` | T-72, Ural-4320, Emad launcher, early-warning radar, towed target |
| `aircraft` | F-16 hulk, MiG-29 hulk |
| `building` | command post, air force command centre, the three plants, aircraft shelter |
| `panel` | strafe panel |
| `ship` | target barge |

The paint burns to soot, brown oxide and ash (`wreck.gdshader`, one material for all). A wreck has at most 12,000
triangles near (a building 20,000), 3,500 from about 250 m and 900 from about 900 m.

**A ruin.** The rule reads the walls and the roof of the building's model and builds them again, broken, so it serves any
building. One bomb's worth of damage falls on every 4,500 m² (at most 6 places); the walls are down to their feet there
and whole away from it. The fence is gone. The shapes follow photographs of a shelled concrete office
block[^mykolaiv-block] and a burnt steel warehouse[^kvitneve-hall]; the sizes are inferred.

| the model's roof | the ruin |
|---|---|
| flat | a concrete building: walls 0.45 m thick broken in steps, window openings in storeys about 4 m high, floors and columns still up near the standing walls, bare reinforcing bars at the breaks |
| pitched or arched | a steel hall: torn wall panels, holes in the roof, posts along the walls and girders bent down into the rubble |

Both have fallen slabs, blocks and beams on heaps of rubble, inside and thrown out past the fallen walls.

**The fire.** The wreck's own smoke takes the place of the 1998 explosion's smoke column. Flames for 3.5
minutes, dying down until 5 minutes; black smoke, thinner and greyer until 10 minutes. In low light the smoke's
puffs are torn at the edges and dimmer. The infrared pictures (the pod, the DAS, the navigation pod) show the wreck white-hot while it burns; after that its heat
falls to a third every 4 minutes. In fire tests cars burn for about an hour and a half[^nist-cars]; the game's times
are shorter so that a flight sees the end (inferred).

**A wreck is no target.** From the fatal hit the unit is off the sensors' lists: no radar, seeker or threat display
takes it for a live unit, its radar is silent and it fires no more. It counts as one kill, by the unit's key. The
damage rules, the mission's scoring and the campaign's war state are the same with and without the wreck; a unit the
war state holds as destroyed on an earlier day stays absent.

**Craters** (`crater.gdshader`): a bomb that bursts on the ground leaves one, and earth thrown round it. A Mk 84's crater
is 15 m wide[^mk84-crater]; another charge's goes with the cube root of its explosive, so a Mk 82's 89 kg make one 8.9 m wide.

| ground | crater |
|---|---|
| earth | the full width; as deep as 0.3 of the width (inferred; the Mk 84's published 11 m is the deepest it reaches) |
| runway, taxiway | 0.78 of the width, a third as deep, broken slabs round it (inferred) |
| roof | soot only |
| water | none |

Guns, rockets, bomblets and bursts in the air leave none. A wreck stands on scorched ground of its own size, along
the slope; a crater under it is filled, with only its thrown earth left. The marks are drawn on the ground; the jet's wheels and the taxiing vehicles do not feel them.

**The caps.** At most 40 wrecks, 8 of them burning, and 48 craters and scorched patches; the oldest goes first, and a
fire over the cap dies down in 10 seconds. With all of them in view from 170 m (1600 x 900, 29 Dec 2026)
a frame takes about 4 ms more of an Iris Xe laptop's graphics, 0.6 ms of a desktop card's, and 0.4 to 0.7 ms of the
processor's time. With 4 ruined buildings among the 40 it takes 0.7 ms of the desktop card's; the laptop's figure with
ruins is open. Making one wreck takes 13 to 30 ms on the laptop, once; a ruin takes about as long as a truck.

Tests: `cargo test -p iaf-avionics wreck`, `cargo test -p iaf-avionics ruin`, `modern-iaf/tests/test_wrecks.gd`. Pictures and frame cost:
`modern-iaf/tests/_wrecks_shot.gd`.

## 3. Master arm
Every sim flight starts with the master arm safe (`Settings.starts_safe()`): the gun trigger (Tab) and the weapon
release (Space) fire nothing. **Master arm** (Shift+A, record 125 of `data/keys.json`, command 202) switches between
safe and armed; the MASTER ARM switch moves and the stores page shows ARM (no line in the band,
[front-end.md](front-end.md) §8). The original game has no master arm and no key sends
command 202, so its weapons stay armed. The switch is one value of three positions, SIMULATE, OFF and ARM
(`master::MasterArm` in `IafModes`; `player_weapons.gd` `master_arm` / `master_sim` read and set it), so it is never
armed and at SIMULATE at once; from SIMULATE the key arms.

The original's gear-down rule holds when armed: with the gear handle down the gun fires only with Safety off
([../../docs/weapons.md](../../docs/weapons.md) §3).

## 4. The original's fixes the sim keeps on
The sim turns on the shared fixes of the original game's weapon and damage bugs (`sim_settings.gd` `_apply_profile`;
each one's original and fixed behaviour in [../../docs/deviations.md](../../docs/deviations.md) §2):

| switch | what the sim gets |
|---|---|
| `wind` | the mission's wind drifts the falling stores (CCIP follows), moves the AI jets and turns the runways into it |
| `fix_bomb_burst` | a bomb bursts at the ground, not up to about 70 m under it |
| `fix_ghost_collision` | no collisions with hidden units or wrecks |
| `fix_lock_threat` | a radar lock makes the player the locked enemy's threat |
| `fix_fall_heading` | a falling jet keeps its heading |
| `fix_skill_damage` | enemies take the same damage at every AI level |

## 5. Dropping and firing in flight
The unguided bombs fall by gravity and their own drag (C_D 0.45 on each body's sourced diameter) through the
mission's wind, nothing steering them, and the CCIP pipper runs the same fall, so the bomb lands on the pipper
([../../docs/real-weapons.md](../../docs/real-weapons.md) §1.10).

Every sim flight carries the pilot's loadout from the briefing's Arming page (`fly.gd` `arm`, [front-end.md](front-end.md)
§10); a training mission goes on after its pass, so after the take-off the player can use them. The shared weapons code
runs them unchanged: the release, the bomb's fall, its burst on the terrain with the shared explosion, the missiles and
the gun.

| step | the Sufa / the Barak | the F-35I | key (default) | key record |
|---|---|---|---|---|
| the stores | the range lesson's own load has them; elsewhere hung on the Arming page before Fly (the record's default carries no bombs) | the same | — | — |
| power | ST STA on (with the avionics: Ctrl+A, or the start-up's four AVIONIC POWER switches) | — | Ctrl+A | 122 |
| master arm | MASTER ARM to ARM: every flight starts SAFE (§3) | the same | Shift+A | 125 |
| gear | up: nothing releases with the gear handle down | the same | G | 20 |
| bombs | A-G: the HUD's CCIP pipper (HUD mode 5; WPN REL held freezes it until the last bomb leaves or the HUD leaves the bomb modes: ours, the original keeps it frozen until Space is let go in a bomb mode, FUN_00456100) | A-G: the CCIP cue (a GPS bomb, HUD mode 6) | `[` | 65 |
| release | the pickle held: the bombs leave as a pair once the pipper reaches the aim point | held: the bay doors open, the bombs leave, the doors close | Space | 69 |
| jettison | the emergency jettison: every store and rack but the A-A missiles and the pods in one press; the SMS's S-J, then the pickle: the selected store's stations | every store but the A-A missiles and the pods, the bays' once the doors are open | Shift+C | 72 |
| missiles | A-A: the AIM-9M's seeker circle | A-A: the AIM-120 (it waits for the bay doors) | `]` | 66 |
| next target | the radar locks the next target (the Sufa: each press bugs the next target; TMS up or a click on the bug locks it) | the same | Enter | 58 |
| the Sufa's radar | the real FCR's TMS, submodes, scan width and bars, antenna elevation, OVRD and EXP ([../../docs/radar.md](../../docs/radar.md) §9.4) | — | `/`, Shift+`/`, `;`, Shift+`;`, `'`, Shift+`'`, Ctrl+`'`, Alt+Up / Down, Ctrl+`/`, Ctrl+`;`; the cursor on Ctrl+arrows | 132–142, 48–51 |
| the Sufa's ground map | GM's OSBs 7–10: FZ, SP, CZ, STP / TGT; in A-G the TMS keys designate or track and Ctrl+`;` steps EXP / DBS1 / DBS2 ([../../docs/radar.md](../../docs/radar.md) §9.7) | — | Alt+`;`, Alt+`'`, Alt+`/`, Alt+`.` | 143–146 |
| the F-35I's bays | — | DOORS on the SMS holds the doors open, again shuts them; a bay release opens them by itself | Ctrl+Delete (the laptop map: Ctrl+F5) | 250 |
| the F-16 MFDs | DMS (the SOI, each MFD's next format); LASER ARM ([../../docs/mfd.md](../../docs/mfd.md) §9 "Modern MFDs") | — | Ctrl+Page Up / Down (the laptop map: Ctrl+U / Ctrl+D), Ctrl+`[` / `]`; Shift+L | 147–151 |
| gun | the trigger held | the same | Tab | 64 |

**Every store drawn on its rack (2026-11-15).** A station that holds several stores shows each of them, on the Loadout
screen's jet, the Hangar's and in flight alike (`shared/weapons/stores.gd` `place` / `rack_layout`,
`player_weapons.gd` `hang`): the Sufa's and the Barak's three Mk 82 hang on a TER-9/A, two on its shoulders turned
45° toward it and one under it; two GBU-38 hang side by side under a BRU-57/A; the Adir's four GBU-39 sit on their
BRU-61/A. The racks are our own models (`shared/extra/models/stores/ter9.glb`, `bru57.glb`, made by
`tools/stores/build.gd`; their sizes are inferred: no published dimensions were found). The original's slots
([../../docs/weapons.md](../../docs/weapons.md) §2.2) come from the original store model's `pilon` helper, which the sim has no install for: they put
every store of a station on one point, so a full TER would show as one bomb (the user, 15 Nov: "if it includes 4 bombs
the visual show only 1"). A release takes the store of the last slot first (the TER's lower one); the others stay
drawn, and the rack stays when the last one goes. Reborn keeps the original's layout.

| the Sufa with two GBU-38 on 3 / 7 and three Mk 82 on 4 / 6 | one Mk 82 released from 4 |
|---|---|
| ![The Sufa's left wing: two GBU-38 under a BRU-57/A, three Mk 82 on a TER-9/A](pictures/weapons/racks_full.webp) | ![The same after a release: two Mk 82 on the TER](pictures/weapons/racks_released.webp) |

**The stores page.** The F-16s' SMS (the right MFD's format; [../../docs/mfd.md](../../docs/mfd.md) §9) and the
F-35I's SMS portal ([../../docs/f35i.md](../../docs/f35i.md)) are the original game's real formats on the shared
stores state: every station's store and count as hung on the Arming page, the selected weapon and its page (A-G with
CCIP, AAM, GUN) following `[`, `]` and the page's own OSBs, the counts going down with each release and the stations
emptying on a jettison. The sim adds its two switches: the F-16 SMS shows RDY only with the master arm on ARM and ST
STA powered, the F-35I's shows ARM or SAFE over the weapon (inferred).

A training mission's live check (training.md §3.0) runs only until its pass, so a release after the take-off fails
nothing; before the pass the release is blocked on the ground anyway (the gear handle down).

The checklist notebook's WEAPONS tab (key H; [training.md](training.md) §11) lists these steps per jet family, each
with its switch, its place and its key as bound (the weapons' controls have no switch to click in the cockpit).

**The SPICE 1000 on the Adir (2026-11-17, [avionics-plan.md](avionics-plan.md) §8 item 6).** The Loadout screen offers it on the bays'
air-to-ground stations 4 / 8, one each, inside: The War Zone reports it "expected to be carried internally by
F-35Is"[^twz-spice]; the stations are inferred (the bays' 2,500 lb stations, the 1,000 lb class). It names no need (it steers by
its own GPS and scene matching), so nothing blocks the load; on the other stations it is not offered. It flies the
shared SPICE record (1009) and leaves its bay as the other bay stores do, once the doors are open; the WPN-S lists it
with the GPS bombs' rows ([../../docs/f35i.md](../../docs/f35i.md) §4.3).

**The Delilah (2026-11-14).** Dropped for now (the user): no station lists it and no default carries it. It needs a
powered cruise-missile flight class the engine does not have. Its weapon record
(`data/db/weapons/delilah.json`) and the shared record (`modern_weapons.gd` 1012) stay; the original game never
offered it.

**Limits and doors.** A bomb leaves only at 600 KCAS or less and in a dive of 60° or less; the jettisoned stores fall
unarmed; the F-35I's bay doors open in 0.47 s, shut 0.5 s after the release and add 50 to the drag index while open
(sources and the inferred figures in [../../docs/real-weapons.md](../../docs/real-weapons.md) §1.11).

## 6. Tests
- `cargo test -p iaf-tools --lib sim::`: the bdb holds 511 / 511 / 180 rounds; a flyable jet without a gun count is
  refused; `iaf-sim own` writes both images (the flash opaque at the muzzle, clear at the corners).
- `modern-iaf/tests/test_weapons_flight.gd`: each jet's take-off mission set up as the front end's Fly with bombs from
  the Arming page (six Mk 82 on the F-16s, two GBU-31 in the F-35I's bays), put in the air after its pass: the master
  arm starts safe, Shift+A arms, ST STA is up, `[` selects the bombs (CCIP), Space releases, the bomb is drawn, falls
  over a kilometre and is gone at the terrain (its burst); Shift+C empties the rest; `]` and Space launch a missile
  (the F-35I's from its bay) that flies away from the jet; Tab fires the
  gun. The stores page agrees at each step: the bombs on their stations before arming, the selected weapon the HUD's,
  no RDY while safe and RDY once armed, the counts after the release, the stations empty after the jettison.
- `modern-iaf/tests/test_mvp.gd --only loadout`: three Mk 82 on a TER drawn apart, the rack on the jet; after one
  release the other two still hang.
- `modern-iaf/tests/test_sim_release.gd`: one of the Sufa's two MK-84 released (SGL) in level flight: the flight
  model's mass drops by the bomb's 925 kg, the drag index it is given drops by the bomb's on one wing, and the moment of the other bomb
  rolls the jet hands off ([flight-model.md](flight-model.md) §9.12).
- `modern-iaf/tests/test_sim_jettison.gd`: the Sufa refuses a Mk 82 release over 600 KCAS and in a 65° dive; S-J and
  Space drop six Mk 82 with their two TER-9/A (the 6-DoF's mass and drag index fall by theirs, the tanks and missiles
  stay, the bombs fall unarmed); Shift+C then drops both tanks in one press (mass −2 × 201 kg plus the fuel above the
  internal, fuel at the internal, drag index −2 × 19.1), the four AIM-9M stay. The F-35I's Shift+C opens the bay
  doors; the GBU-31s leave 0.47 s later with the doors' drag index on, and the doors are shut within 2 s.
- `modern-iaf/tests/_weapons_shot.gd` (real render): the same flown from the front end, the start-up, the tower and the
  take-off included; the pictures of the bombs leaving, the burst, the missile, the gun and the notebook tab.
- `modern-iaf/tests/test_sim_gun.gd`: the Sufa's take-off mission starts with 511 rounds and the master arm safe; the
  trigger fires nothing while safe; Shift+A arms; the tracers fly; the gun empties in 5.1 s and then fires nothing;
  the F-35I's gun record fires 11 rounds a tick at 1,040 m/s; the bomb fixes are on and a 20 kt wind reaches the
  falling stores.


## 7. The targeting pod and the laser bombs
The user's yes of 17 November 2026 ([avionics-plan.md](avionics-plan.md) §8, item 2): the Litening pod and the GBU-10, GBU-12 and GBU-16 on the
Sufa and the Barak (the F-16I carries all three and the Litening II[^sufa-at]). Their records:

| store | record | weight | stations | model |
|---|---|---|---|---|
| Litening targeting pod (SMS name `TGP`) | `data/db/weapons/litening.json`, kind `pod` (660) | 208 kg[^w-litening] | 5 (5R), the right chin | our Litening (`litening.glb`, FlightGear's AN/AAQ-28 at the real 2.20 m by 0.406 m[^w-litening]) |
| GBU-12 Paveway II | `gbu-12.json`, kind `laser_bomb` (650) | 230 kg[^w-gbu12] | 3, 4, 6, 7 | the Mk 82 with the Paveway kit (`mk82lb.glb`) |
| GBU-16 Paveway II | `gbu-16.json` | 450 kg[^w-gbu16] | 3, 4, 6, 7 | `mk83lb.glb` |
| GBU-10 Paveway II | `gbu-10.json` | 910 kg[^w-gbu10] | 3, 4, 6, 7 | `mk84lb.glb` |

- **The chin.** The real F-16 hangs its targeting pod on a chin hardpoint under the intake[^twz-litening] (the right
  one on the Sufa, inferred from photos). The sim's nine pylons are the stations 1–9; station 5, the centreline, takes
  no sim store, so the sim numbers the right chin station 5 (shown as 5R; the left one, 5L, §7.3) and hangs it under
  the right intake (`sim.rs`
  `F16_SIM_STATIONS` StationE, `F16_SIM_LUGS`): from the model's right chin pylon (`PylonChinR`, FlightGear's
  fuselage pylon, shown while the station is loaded), where FlightGear hangs its Litening, 0.69 m right of the
  centreline. The briefing's balance takes it
  on the jet's middle (its 0.69 m offset, about a third of a wingtip AIM-9M's moment, inferred as negligible).
- **The pod.** `player_weapons.gd` takes a store named TGP (or the 1998 game's FLIR) as the targeting pod: the TGP
  format ([../../docs/mfd.md](../../docs/mfd.md) §9 "Modern MFDs"), its picture, the track modes, the laser.
- **The laser bombs** fly the shared laser path ([../../docs/weapons.md](../../docs/weapons.md) §9.8): released as
  bombs on the CCIP rules, guided onto the laser spot while the laser fires (within 60° of the line to the bomb's
  point), else to the bomb's CCIP point. Their motion is the shared guided motion's defaults (`guided.rs`
  `GuidedMotion::default`; no new performance modelling, avionics-plan.md §7).
- **Across south and at the ground (Modern IAF).** The pod's angles and a guided bomb's heading error wrap both ways,
  so a point across south from the nose is tracked and steered to by the short way. A guided or GPS bomb ends where its path
  first meets the ground, a building or a tree, between the motion's updates. The pod keeps its point in the outside views.
- **The spot's height (Modern IAF).** A laser spot or a pod designation counts on anything the pod's line meets: the
  ground, a vehicle's or a parked jet's back, a roof. The original takes one at most 2 m above the terrain.
- **Ground units (Modern IAF).** The ground far from the start loads as the jet nears, so every 5 s the static ground
  units are stood on it again: a bomb's blast and the pod's line meet them at their real height.
- **The flow** on the range: A-G with a GBU selected, the radar's ground map designates a hulk, the TGP the SOI
  (DMS), TMS down slaves the pod there (or TMS up / right tracks what is under its cross), LASER ARM (Shift+L), L
  fires the laser, MASTER ARM, the pickle. Test: `modern-iaf/tests/test_sim_mfd.gd` (a GBU-12 hits Target 1).

### 7.1 A store that needs another: the laser bombs and the pod
The user, 17 November 2026: "if there are some ammunitions that can't be used without it, it should not be allowed
to use without them" ([research/pods.md](research/pods.md) §8, items P12–P14, option A).

- **The data rule.** A weapon record names what it needs, `"needs": ["laser"]` (the GBU-10, GBU-12, GBU-16), and a
  store names what it gives, `"gives": ["laser"]` (the Litening). A jet's built-in pod (its aircraft definition's
  `flir`: the F-35I's EOTS, the Ra'am's) gives the laser too. `iaf-sim db` copies both lists into the compiled
  weapon records; one Rust rule, `iaf_avionics::stores::unmet`, compares them for the loadout, the briefing and the
  flight. A later dependency is a new name in the records, with no new code. A need written `!x` works the other way
  round: unmet while a store on the jet gives x. The AIM-7M needs `!tank`, and every fuel tank gives `tank` (the
  F-15E's TO allows no AIM-7 employment with a tank aboard, §10). Its line names the tank to take off: "AIM-7M cannot
  be fired with the 610 gal tank aboard: take the tank off" (Hebrew: "לא ניתן לשגר AIM-7M עם בידון 610: יש להסיר את
  הבידון"). In flight the SMS shows TANK in RDY's place (inferred: the dash-34's legends are not public), as it shows
  NO LASER for a laser bomb with no pod.
- **The Loadout screen.** A load with an unmet need keeps Fly off (`briefing::arming`'s `blocked`; its `unmet` lists
  each such store, the store in the jet's inventory that gives the need and the first station that takes it). The
  footer shows one short warning-coloured line at the screen's notice size (16 px, as the balance warning): "GBU-12
  needs the Litening pod" (Hebrew: "ל־GBU-12 נדרש פוד לייטנינג"). It names only what is missing (the user, 17 November
  2026, of a longer sentence: "too long and big"). The front end's Hebrew says פוד for a pod (the user, 17 November 2026).
- **Presets.** Such a load is never saved as a preset: "+ Save this loadout" is off and the save stores nothing (the
  user, 17 November 2026: "don't allow to save presetting with laser that doesn't have it"). A preset saved before the
  rule loads with all its stores, shows the line, and keeps Fly and Save off until the pod is on.
- **The mission's needs.** A lesson that counts ground kills (its `training.ground_kills`, the range lessons' two)
  needs that many air-to-ground stores aboard (the inventory's group "ground": bombs, laser bombs, air-to-ground
  missiles). With fewer, `briefing::mission_arming` (the rule `IafBriefing.arming` asks with the mission's file) adds
  the unmet need `ground` and blocks the load; the line reads "The mission needs bombs: add a Mk 82 bomb" (Hebrew:
  "המשימה דורשת פצצות: יש להוסיף פצצת Mk 82"). A stored load or preset fit for one mission can be unfit for
  another, so the check runs per mission on the Loadout screen, the briefing and Fly (the user, 18 November 2026).
- **A weapon lesson's own weapons** taken off block nothing: `mission_arming` lists them in `lesson_needs` (the
  ground stores in the ground-attack and threat lessons, the air-to-air missiles in the air-to-air lessons), and the
  screen and the briefing show "The lesson needs Mk 82 bomb" (Hebrew: "לשיעור זה נדרש חימוש: …"), with Fly on (the
  user, 31 December 2026).
- **Fly.** `front_end.gd` `fly_mission`, which every Fly button calls, refuses a `blocked` load, so no screen flies one.
  A `--mission` run (`modern-iaf/flight/fly.gd` `arm`, a development path past the front end) asks the same rule and
  flies the mission's own load in place of a blocked stored one.
- **The briefing.** The Arming summary shows the same line under the stores in the small text, and its Fly is off.
- **In flight.** A selected store whose need is unmet shows `NO LASER` on the SMS in RDY's place (ours: the public
  dash-34 legend for this case was not found) and the pickle releases nothing (`player_weapons.gd` `unmet_need`).
  A jettisoned laser bomb falls unguided.
- **Buddy lasing** (a wingman's or a ground team's laser) does not exist in the sim, so the jet's own pod is the only
  designator.
- **The 1998 game** names no needs, so reborn is unchanged. Every unit's own load and every mission's own load (the range lessons') meets its needs:
  `crates/iaf-tools/src/loadout.rs` `every_default_load_can_be_employed`, `every_lesson_load_can_pass_its_lesson`.

### 7.2 The pod's cockpit steps
The Litening's cockpit procedure on the Sufa and the Barak ([research/pods.md](research/pods.md) §3.1, item P5). The
public F-16 flow comes from simulator manuals, inferred for the IAF's jets. In the two-seaters the player does the
navigator's pod work. Logic: `crates/iaf-avionics/src/eo.rs` (the section "Modern IAF: the targeting pod's cockpit
procedure", bridged by `IafEo`). Wiring: `player_weapons.gd` `_update_pod`. Drawing: `f16_mfd.gd` `tgp`.

| step | what the player does / sees | control |
|---|---|---|
| Power-up | the pod powers with the avionics (MMC) and the SNSR PWR panel's RIGHT HDPT switch (the checklist card's AFTER ENGINE START, [training.md](training.md) §12). On the F-15I it comes with the generators: its power switch, TGT FLIR, is the rear cockpit's (TO 1F-15E-1 p. 2-12A; the rear checklist sets it to STBY before taxi, p. 2-12B), the WSO's. It cools for 180 s (inferred), and the TGP page shows NOT TIMED OUT. A jet whose avionics are up from the start, or come up in the air, has a cooled pod | the avionics' and RIGHT HDPT's power |
| STBY / A-G | OSB 1 toggles STBY (the picture, no track, no laser) and A-G | TGP OSB 1 |
| Fields of view and zoom | WIDE / NARO on OSB 2; the zoom steps 1, 2, 4, 8 (the digital expand) on OSB 20 / 19 | TGP OSB 2, 20, 19 |
| Tracks | TMS up POINT (a unit under the cross) or AREA, TMS right AREA, TMS down slaved to the SPI; the legend AREA / POINT / INR (slewed). A POINT track whose unit is gone becomes an AREA track on its last point | the TMS keys |
| Cursor zero | CZ (OSB 7) zeroes the slews: the pod back on the SPI | TGP OSB 7 |
| Picture | the pod's video is monochrome (`shared/cockpit/pod_video.gdshader`, one pass every pod format draws: the F-16s' TGP, the F-15I's TGT IR, the F-35I's TFLIR). OSB 6 steps WHOT (the FLIR white-hot), BHOT (black-hot) and TV (the Litening's CCD camera, in grey); TMS left with the TGP the SOI flips WHOT and BHOT ([research/pods.md](research/pods.md) §3.5; the rule `iaf_avionics::eo::video_next`). The F-15I's TGT IR steps the three on PB17. The F-35I's EOTS shows white-hot only. The FLIR shows the surfaces' heat, by night as by day ([../../docs/rendering.md](../../docs/rendering.md) §8.4); TV needs light | TGP OSB 6, TMS left (Shift + ;) |
| The HUD's TD box | once the pod tracks or was slewed off the SPI, the HUD's target designator box sits on the pod's aim point with its slant range | — |
| Laser code | the DED's LASR page (LIST, 0 MISC, 5 LASR) sets the TGP CODE (default 1688). The page shows it bottom left, above ARM's place. The laser bombs carry code 1688, set on the ground (inferred). A bomb takes the spot only when the codes match | the ICP |
| Laser | LASER ARM (Shift + L, the 3D cockpit's switch), then L fires the laser until pressed again. It fires only with the pod in A-G and the line of sight clear; the pod leaving A-G (STBY, its power lost) ends the key's latch: L again once it works. The legend LASR is highlighted while the laser fires | Shift + L, L |
| Automatic laser | a released laser bomb's time to impact counts down bottom right (in place of the range); with LASER ARM on the laser fires by itself within LASER ST TIME (the DED's 16 s) of the impact; the L flashes while it fires. A bomb released with LASER ARM on and the line of sight clear takes the spot | — |
| Masking | a line of sight more than 2° above the belly's plane passes through the jet (inferred: the chin pod sees the lower half). The page shows MASK and the laser holds | — |

The laser is modelled only as cockpit procedure. A bomb takes its aim at its release (the shared laser path), and its
guidance is not modelled further. Test: `modern-iaf/tests/test_sim_pod.gd`.

### 7.3 The chin stations, the centreline and the navigation pods
The user, 17 November 2026: the pods "are on the side of the air intake"; the Sufa carries a Litening and a LANTIRN
navigation pod beneath its intake[^iaf-f16i], the F-16's navigation pod hangs on the left chin hardpoint,
5L[^f16net-lantirn] ([research/pods.md](research/pods.md) §1, §2.3, items P4 and P9).

| store | record | weight | drag index | station | model |
|---|---|---|---|---|---|
| LANTIRN navigation pod, AN/AAQ-13 (SMS name `NVP`, inferred) | `lantirn-nav.json`, kind `pod` | 204.6 kg[^w-lantirn] | 3.9 (0.305 m across[^w-lantirn]; the tanks' rule, inferred) | the Sufa's 10 (5L) | `lantirn.glb`: FlightGear's AN-AAQ-13 at the real 1.99 m[^w-lantirn] |
| Pathfinder, AN/AAQ-20 (SMS name `PATH`, inferred) | `pathfinder.json`, kind `pod` | 84 kg[^fi-pathfinder] | 3.9 (the AN/AAQ-13's, inferred) | the Barak's 10 (5L) | `pathfinder.glb`, ours (198 cm by 24.8 cm[^fi-pathfinder]) |

- **The station.** The engine's nine pylons A..I were all in use, so the left chin hardpoint is a 13th station:
  index 12, pylon letter J, frame `StationJ`, after the gun (9), chaff (10) and flares (11), so the 1998 game's indexes
  and its 12-pair armaments stay (`iaf_avionics::stores` `STATIONS`, `CHIN_LEFT`, `LETTERS`, `is_pylon`; GDScript
  `stores.gd` `PYLONS`, `LETTERS`). The unit records number it 10 (after the wing's nine, so 5 keeps its meaning) and
  show it as 5L, station 5 as 5R (the records' `labels`). It takes only the jet's own navigation pod; it has no mirror
  station. Where FlightGear hangs its AN-AAQ-13: the axis 0.66 m left, 1.02 m down, 1.40 m ahead of our origin, under
  the model's `PylonChinL`, shown while the station is loaded (`sim.rs` `F16_SIM_STATIONS`, `F16_SIM_LUGS`,
  `F16_SIM_PYLONS`).
- **Weight and drag.** The pod's weight loads the jet at its 0.66 m arm (the asymmetric-stores moment); its drag
  goes half to each side, as station 5's. The briefing's balance takes it on the jet's middle, as the Litening.
- **The centreline** (the user, 20 Nov 2026: "Do the center tank, and in gray, yes"). The real jet's station 5 is
  the 14th station: index 13, pylon letter K, frame `StationK` (`iaf_avionics::stores` `CENTRELINE`); the unit records
  number it 11 and show it as 5. It takes only the 300 US gal tank (`tank-300.json`: 908 kg of fuel, 163 kg empty,
  drag index 23.0), on the Sufa (a photo of one in IAF service with two 600 gal tanks and a centreline
  tank[^commons-857]) and the Barak (the F-16C's centreline tank[^f16net-300]; the Barak's own inferred). No mirror. The tank hangs under the model's centreline pylon, always fitted: its attach point under
  the pylon's middle, its body's top on the pylon's bottom (`sim.rs` `F16_SIM_STATIONS`, `F16_SIM_LUGS`). Its drag
  goes half to each side and it has no rolling moment; its fuel joins the other tanks', empties first and shows on the
  FUEL QTY gauge at EXT CTR ([cockpit.md](cockpit.md) §5.7).
- **What changes for every table keyed by station.** The loadout (`stores::loadout`, `loadout::sim_load`, 14 entries),
  the weight and drag, jettison, the release lists, the Real jettison, the Loadout screen's lines (`briefing::arming`
  `pylons`), the turntable and the flight's store models, the AI's loads (`combat.gd`, from the same load) and the
  mission report read the 14 stations. The SMS inventory page lists 5L and the centreline by OSB 3, each a line under
  5R, when they hold a store (`f16_mfd.gd` `STATION_OSB`). The 1998 game's own arming tables (`mission_weapons.gd`, the CDMEWeaponLoadItem
  flags) keep their file format's nine.
- **Jettison.** The emergency and selective jettisons keep every pod: the 1998 game's by name (FLIR, ECM) and Modern
  IAF's by its record (`kind: pod`, compiled as `"pod": true`), so the Litening, named TGP, stays.
- **The functions:** the FLIR picture on the HUD and the Sufa's terrain following, §7.4 (pods part 2).
- **Tests:** `crates/iaf-avionics/src/stores.rs` `left_chin_station_loads_weighs_and_drags_both_sides`,
  `centreline_tank_adds_fuel_and_drags_both_sides`, `crates/iaf-tools/src/loadout.rs`
  `chin_stations_take_their_own_pods`, `centreline_takes_the_300_tank`, `modern-iaf/tests/test_sim_chin_pods.gd`
  (load, draw, weight, jettison, the SMS inventory), `modern-iaf/tests/test_front_end.gd` (5R / 5L, the pod drawn).

### 7.4 The navigation pod's FLIR and terrain following

Pods part 2 (19 November 2026; [research/pods.md](research/pods.md) P7, P8). The procedure follows a Falcon BMS
community page that follows the dash-34, a secondary source[^bms-tfr]; every number it does not give is ours, inferred.
The logic is `crates/iaf-avionics/src/nav_pod.rs` through `IafNavPod`; `shared/weapons/nav_pod.gd` wires it (Modern
IAF's F-16s, a navigation pod on 5L).

**The FLIR (both F-16s: the LANTIRN AN/AAQ-13 on the Sufa, the Pathfinder on the Barak).**

| step | what happens | control |
|---|---|---|
| Power | LEFT HDPT and the MMC on: the FLIR format shows NOT TIMED OUT for 7 minutes (the shortest of the source's 7 to 15), then STBY. A jet powered in the air, or from its start, is warm. | the SNSR PWR panel |
| Format | FLIR by OSB 16 on the format menu, offered with a navigation pod (dash-34 menu as the DCS guide shows it[^dcs-f16]) | the MFD's OSBs |
| OPER | OSB 1 STBY / OPER: OPER draws the picture on the HUD | OSB 1 |
| Picture | under the HUD's symbols, in the HUD's green, inside the combiner glass (`shared/cockpit/hud_flir.gdshader`); an infrared camera's picture of the glass's part of the view ([../../docs/rendering.md](../../docs/rendering.md) §8.4, with its cost) | — |
| Polarity, gain, level | OSB 6 WHOT / BHOT; OSBs 20 / 19 GAIN+ / GAIN-, 18 / 17 LVL+ / LVL- (ours: the format's layout is not traced) | OSBs |
| Snap-look | with the HUD the SOI (DMS up), a held cursor key shifts the picture 20° aside or 10° up / down (ours); look-into-turn leans it 0.15 of the bank, at most 10° (ours); while shifted the flight path marker is dashed | the cursor keys (records 48–51) |

The ICP's FLIR rocker moves only: the format's OSBs set the gain.

**The TFR (the Sufa's LANTIRN; the Pathfinder has none).**

| item | the sim | control |
|---|---|---|
| Format | TFR by OSB 17 on the format menu; OSB 1 the mode NORM / WX / LPI / VLC, OSB 2 the SCP (1,000 / 500 / 300 / 200 ft; VLC 100 ft, ours), OSB 3 the ride HARD / SOFT / SMTH; the TF state at the top, an E-scope of the 6 km ahead with the clearance line, the fly-up's name, an X over the format for OBSTACLE and G-LIMIT (layout ours) | OSBs |
| RF switch | QUIET keeps the TFR in LPI, SILENT stops it (FlightGear's positions 0 NORM, 1 QUIET, 2 SILENT; the model rests at QUIET, the cockpit starts it at NORM). WX and LPI change nothing else: the sim has no rain, and emissions are parked (avionics-plan.md §7) | the MISC panel's switch |
| Command | the clearance under the jet closed over twice the ride's time (HARD 1.5 s, SOFT 2.5, SMOOTH 3.5: a level-off at the SCP from a 15° dive within the ride's g), then the ski toe: the climb over that path that 24 points every 250 m ahead need for their clearance (the jet levelled at the SCP over the ground under it); the g to fly it within the ride's limits (HARD 0 to 3 g, SOFT 0.5 to 2.5, SMOOTH 0.75 to 2), more in a bank (ours) | — |
| Manual TF | the HUD's TF box at the commanded flight path: the pilot flies the marker into it | — |
| Automatic TF | ADV MODE selected: STBY lit, ACTIVE while the TFR flies the pitch (gear up); the pilot keeps the roll and the speed, and his pitch adds to the TFR's | ADV MODE (Shift + F8, or the button) |
| Cues | LIMIT left of the TF box (the climb needed past the ride), NO TER right of it (terrain unknown ahead), the airspeed scale flashing outside 300–600 KCAS (ours) | — |
| Fly-ups | 2 g (the source's "about 2 g"): FLY UP below half the SCP (ours), OBSTACLE when the path needed is 10° above the jet's, G-LIMIT past the ride for 1 s (ours); over once above the SCP with nothing ahead. The name flashes on the HUD and the voice calls "Pull up" (the GAAF's call). With automatic TF always; in manual TF with MANUAL TF FLYUP at ENABLE (DISABLE at the start, ours: no fly-up after take-off) | MANUAL TF FLYUP (Shift + F9) |
| Paddle | held: no fly-up (the autopilot's paddle, one switch) | Shift + I (held) |
| TF FAIL | the TFR stops (SILENT, the power lost) under automatic TF: wings level and a 2 g pull until ADV MODE is let go; the eyebrow's TF FAIL lamp lights and `TF FAIL` flashes on the HUD, as every fly-up's name under its centre and over the heading scale in the lower position (place ours: no public source) | — |

Open (no source found): LO TF's meaning; the dash-34's FLIR and TFR format layouts. **Tests:**
`crates/iaf-avionics/src/nav_pod.rs` (the warm-up, the command, the fly-ups, TF FAIL, the stick law),
`modern-iaf/tests/test_sim_nav_pod.gd` (both jets in flight).

**The Ra'am's LANTIRN** (built in on the right intake: its sim override's `nav_pod`; [../../docs/f15i.md](../../docs/f15i.md)
§4.4) runs the same logic under the F-15E's switches: the SENSOR panel's NAV FLIR (OFF / STBY / ON: the pod's power and
the FLIR's STBY / OPER) and TF RDR (OFF / STBY / ON: the TFR radiates and works only at ON, in place of the RF switch),
and the CAS panel's TF COUPLE (automatic TF, in place of ADV MODE: its key, Shift + F8, throws it). Its TF format
(`shared/cockpit/f15/tf.gd`) shows the TFR format's content; the F-15E HUD draws the same TF cues. The SENSOR panel's
NAV FLIR GAIN knob sets the FLIR's gain over its turn (the format's six steps); the polarity stays WHOT (the F-15E
picks it on the UFC: open until the Ra'am's UFC pages). **Test:** `modern-iaf/tests/test_f15i_pods.gd`.

## 8. The air-to-air missiles

The employment flow is the same on the Sufa, the Barak and the Adir (avionics-plan.md §6 slice 8, built 18 Nov 2026):
select the missile, lock the target with the radar, uncage the IR missile's seeker, wait for SHOOT, launch, then
watch the post-launch cues until the hit. The missiles fly the physical missile (motor, drag, gravity, proportional
navigation; [../../docs/real-weapons.md](../../docs/real-weapons.md) §2.1, avionics-plan.md §7), launched through the
shared flow ([../../docs/weapons.md](../../docs/weapons.md) §5, §11). Everything here is for Modern IAF's jets only (`Settings.modern_radar()`): the 1998 game's
seeker, HUD and FCR are the original's.

| step | the Sufa / the Barak | the Adir | key (default) | key record |
|---|---|---|---|---|
| select | `]` steps the air-to-air stores: AIM-9M or Python 5 (the SRM HUD mode), AIM-120 (the MRM mode) | AIM-9X (SRM), AIM-120 (MRM) | `]` | 66 |
| arm | MASTER ARM to ARM, ST STA on (§5) | the master arm | Shift + A | 125 |
| lock | the radar on, the target bugged and locked (TMS up) | the same on SRCH | Q, Enter, `/` | 56, 58, 132 |
| SPOT / SCAN | the SMS's AAM page, OSB 2 | the SMS portal shows it beside the weapon | Ctrl + S | 225 |
| uncage | the IR missile's seeker tracks the target it hears | the same | Shift + M | 224 |
| launch | SHOOT on the HUD, then the pickle | the same; the AIM-120 leaves once its bay doors are open (the bay door logic of §5) | Space | 69 |
| after the launch | A or T and the seconds in the HUD's timer row; the FCR marks the target | the same in the helmet under the DLZ and on SRCH | — | — |

### 8.1 The seeker head: cage, uncage, SPOT and SCAN

An IR missile's seeker head (Hebrew ראש ביות) is caged until the pilot uncages it[^dcs-f16][^mlu1]:

- **Caged**, the seeker looks along its axis: toward the radar's locked target when that is inside the missile's gimbal
  cone, else along the helmet's line of sight (the free-look and padlock views), else along the nose (the boresight).
  It hears the trackable target nearest that axis: the lock tone, and the HUD's small missile diamond on the axis.
- **Uncaged** (Shift + M with the lock tone), the seeker tracks that target anywhere inside its gimbal cone while the
  existing lock rule holds (`sight.rs` `can_track`): the diamond follows the target and grows (DCS: "a large Missile
  Diamond symbol" when "uncaged and tracking"[^dcs-f16]). A second press cages it. When the target leaves the cone or
  the lock rule, the seeker cages again (inferred).
- **SPOT / SCAN** (the MLU M1's AAM page shows SPOT by OSB 2[^mlu1]): SPOT hears within the seeker's narrow field (the
  original's 6°), SCAN within the original's search circle about the axis (6.45°). Both numbers are the existing model's
  (`sight.rs` `FOV_DEG`, `CIRCLE_PX2`); the real scan pattern is open (seekers in flight: avionics-plan.md §7 next
  step 1), so the two differ little. A new flight starts in SPOT (inferred).
- A launch takes the target the seeker hears or tracks, anywhere in its cone (the original takes it only inside the HUD's
  centre circle).

The logic is `crates/iaf-avionics/src/sight.rs` `Head` / `Seeker::uncage`, `toggle_scan`, `update_head`; the keys
reach it through `player_weapons.gd` `seeker_key` (command 280). The Rust tests:
`caged_holds_the_boresight_uncaged_tracks`, `uncaged_track_lost_cages_again`,
`caged_on_the_radar_lock_and_scan_widens_the_field`.

### 8.2 The post-launch cues

After a launch the pilot sees how long each missile still flies[^dcs-f16]:

- **The time.** "A" and the seconds to the AIM-120's seeker going active, then "T" and the seconds to impact; an IR
  missile shows only "T". With several missiles in the air the one with the longest time is shown (the DCS guide's
  missile of interest). The F-16s' HUD shows it in the right column's timer row (the DCS guide puts it under the DLZ;
  ours inferred, where a GPS bomb's time goes); the Adir's helmet under its DLZ; the FCR and SRCH at the top right.
- **The target's marks on the FCR and SRCH.** From the launch a rectangular tail behind the target's symbol, flashing
  once the AIM-120's seeker is active, and an X over the symbol for the last 8 s (the DCS guide's AIM-120 target; ours
  for every air-to-air missile, inferred). The real FCR shows the target, not the missile itself.
- **Keep the lock until "A" ends.** The AIM-120 steers on the radar's track until its seeker goes active; drop the
  lock before and it flies to where the target would have been, and finds it only if the target is still inside its
  seeker's cone there ([../../docs/real-weapons.md](../../docs/real-weapons.md) §2.2).
- **The numbers come from the missile's own flight.** `missile.rs` `Missile::times`: the missile flies straight on from
  where it is at its speed now with its motor and drag (`Physics::fly_straight`, the DLZ's fly-out), while the target
  goes on at its velocity.
  The AIM-120 goes active at half its generation's seeker lock range (`sight.rs` `active_range`: 7.5 NM for the AIM-120's
  generation 4; inferred: the reach of the original's seeker without the target's afterburner).

The Rust tests: `missile.rs` `post_launch_times_count_down_to_the_real_flight`, `real_hud/f16.rs`
`after_a_launch_the_time_to_active_then_to_impact`, `the_srm_diamond_grows_when_uncaged_and_tracking`. The headless
test `modern-iaf/tests/test_sim_missiles.gd` flies each jet on its range with every missile it carries, at a drone
each, through the keys above, and sees the drone go down.

## 9. The bombs: release submodes and fuzing

The Sufa's and the Barak's unguided and laser-guided bombs (MK-82, MK-83, MK-84, GBU-10 / 12 / 16) have the real
SMS's five release submodes and its fuzing (avionics-plan.md §6 slice 9, G21, G22, G25; built 18 Nov 2026). The GPS
bombs keep PRE / VIS ([../../docs/weapons.md](../../docs/weapons.md) §13.2). The logic is
`crates/iaf-avionics/src/delivery.rs` (`IafDelivery`, wired in `player_weapons.gd`), the HUD's cues `real_hud/f16.rs`
`delivery_cues`. Every
solution runs the bomb's own fall (`bombs.rs` `real_fall` / `real_impact`, the fall the released bomb flies), so a
release at the solution lands on the target. The 1998 game and the Adir (GPS bombs only) are unchanged.

| submode | what the pilot does | what the jet does |
|---|---|---|
| CCIP | the impact point onto the target, then WPN REL (Space); off the HUD's bottom the delayed CCIP | the shared CCIP ([../../docs/weapons.md](../../docs/weapons.md) §9) |
| CCRP | selects the target: the radar's designated point, the targeting pod's track, else the steerpoint; flies the flight path marker onto the azimuth steering line; holds WPN REL | the TD box on the target, the time to release in the HUD's timer row, the solution cue down the steering line; the bomb leaves by itself when its impact reaches the target[^mlu-ag] |
| DTOS | dives with the TD box (on the flight path marker) on the target, presses WPN REL (or TMS up) to designate; keeps it held through a dive or a pull-out | the box stays on the designated ground point; CCRP's steering and automatic release[^mlu-ag]; TMS down rejects the point |
| LADD | runs in low (the guide plans 200 ft at 550 KTAS) on CCRP's steering, WPN REL held; pulls up at 4 g to a 45° climb when the cues meet the marker | over the last 10 s the pull-up anticipation cue above the marker and a bar below it; after the pull-up the bar at the 45° climb and the solution cue; the release by itself in the climb[^mlu-ag] |
| MAN | sets the RET DEPR wheel and DEPR RET to PRI, presses with the reticle on the target | the primary reticle (a 2 mr pipper, a dashed 50 mr circle in a 100 mr one) depressed from the gun cross, its depression in mr beside it; the bomb leaves at once; nothing is computed[^mlu-man] |

**The SMS.** OSB 2 opens the submode menu (CCIP CCRP DTOS LADD MAN down the left, the current one boxed); OSB 18 steps
the fuze option NSTL → NOSE → TAIL; OSB 17 (AD/BA) steps the arming delay, shown as `AD 4.80SEC` on OSB 19's
row[^mlu-ag][^dcs-bombs]. Each weapon keeps its submode, fuze and arming delay in each of its two profiles (PROF1 /
PROF2, as the guide's profiles hold them[^dcs-bombs]); a profile never set starts as the other's copy.

**Fuzing.** A bomb arms its arming delay after the release: 4.80 s at the start (the MLU's SMS figure[^mlu-ag]);
the steps 2, 3, 4.8, 6, 8 and 10 s are ours (inferred). A bomb that hits sooner is a dud: no burst, no damage ("will
not give the bomb time to arm and result in a dud"[^dcs-bombs]). The three fuze options arm alike on the sim's slick
bombs (inferred: the guide's differences are for retarded and cluster bombs the sim does not carry); the burst stays
instant on impact.

**LOW.** `LOW` beside the flight path marker while a bomb released now would hit before its fuze arms; the pull-up
anticipation cue also rises for that minimum release height (the height a bomb falls during the arming delay), as
the real cue does[^dash34-low], besides the GAAF advisory.

**Keys** (keys.json records 226–230; a click on the SMS's OSBs does the same):

| function | key | record |
|---|---|---|
| next submode, as the missile step switch: CCIP → DTOS → CCRP → CCIP (LADD and MAN from the SMS)[^mlu-ag] | Ctrl + G | 226 |
| next fuze option | Alt + Q | 227 |
| next arming delay | Alt + 0 | 228 |
| RET DEPR wheel: the reticle 5 mr down / up (0–260 mr) | Ctrl + V / Alt + V | 229 / 230 |
| designate / reject in DTOS (the HUD the SOI) | `/` / Shift + `/` (TMS up / down) | 132 / 133 |
| WPN REL, held | Space | 69 |

**Ours (inferred where the guides give no figure):** the cue scales (10 mr a second, as the delayed CCIP's), the TD box
10 mr across, LADD's release only above a 10° climb, the pull-up time from a 4 g arc of radius V² / (g·3), the
RET DEPR keys' 5 mr step, the reticle's depression readout beside it. The CCRP and LADD CNTL pages (the release angle
and LADD's pull-up range typed in) are not started: the sim computes the pull-up from the bomb's fall. RBS, ULOFT and
the AD/BA keypad entry are not started.

**The target steerpoint.** The range missions' second steerpoint, on Target 1, is the target steerpoint (`"target":
true`, [data-formats.md](data-formats.md)): CCRP aims at it when selected, and a GPS bomb's PRE takes it when no
target was set before the flight (`gps.rs` `default_target`). A PRE target per bomb set on the briefing map needs a
new panel there, a new look that waits for the user's yes (avionics-plan.md G4).

**Tests.** `cargo test -p iaf-avionics delivery`: CCRP, DTOS (a toss), LADD and MAN each land within the MK-82's
spread of the target (its blast radius, 50 m); a release at 150 ft shows LOW and is a dud; `real_hud::f16`
`release_submodes_on_the_hud`. `modern-iaf/tests/test_sim_bombs.gd`: on each F-16's range the SMS menu, the fuze and
delay OSBs and keys; CCRP, DTOS, LADD and MAN each burst within the blast radius of Target 1; MAN at 150 ft is LOW and
a dud; a GBU-12 in CCRP with the Litening slaved and LASER ARM leaves by itself and hits on the spot.

## 10. The F-15I Ra'am's stations and stores

The F-15I uses §9's release computer under the F-15E's names (CDIP, AUTO, DIRECT, MANUAL, LADD) for its laser bomb
([../../docs/f15i.md](../../docs/f15i.md) §4.5 "A/G delivery modes").

The Ra'am's stores are data on its unit record (`data/db/units/f15i.json`) over the shared stores code, as the
Sufa's ([research/f15i.md](research/f15i.md) §5, phase 5). The TO's station chart (TO 1F-15E-1 fig. 5-9 sheet
1)[^to-f15e] names the real stations; the engine's nine pylons carry them as follows (numbers from the left wing):

| no. | label | place (Loadout screen) | engine pylon | stores |
|---|---|---|---|---|
| 1 / 9 | 2A/B, 8A/B | Rails | A / I | two Python 5, or two AIM-120, on the wing pylon's two rails |
| 2 / 8 | 2, 8 | Wing | B / H | 610 US gal tank, GBU-31, GBU-31(V)3, SPICE 1000, four GBU-39 on a BRU-61/A, GBU-28 |
| 3 / 7 | LCT-1, RCT-1 | CFT rear | C / G | GBU-31, GBU-31(V)3, AIM-120 or AIM-7M (the 4C / 6C launcher) |
| 4 / 6 | LCT-3, RCT-3 | CFT front | D / F | GBU-31, GBU-31(V)3, AIM-120 or AIM-7M (3C / 7C), four GBU-39 |
| 5 | 5 | Centreline | E | 610 US gal tank, GBU-31, GBU-31(V)3, four GBU-39, GBU-28 |

- **The CFTs' tandem pair.** Each CFT's front and rear stations hold one store each, in tandem: the 2024 photos show
  two 2,000 lb JDAMs there, front and rear. The CFT's centre station and its outboard row have no station of their
  own (inferred: the engine has nine pylons).
- **The default load** (Scramble, the AI): two Python 5 on each wing pylon's rails, an AIM-120 on each CFT station,
  four and four as the USAF's F-15E. The real load "Strike, six penetrators" (Operational on the Loadout screen):
  six GBU-31(V)3 on 2, 3, 4, 6, 7, 8, as photographed on 27 September 2024.
- **The 610 US gal tank** (`tank-610`, ours, finless, 6.10 m by 0.82 m: `shared/extra/models/stores/SOURCES.md`) on the
  wing pylons and the centreline, as the TO puts the external tanks[^to-f15e]: 1,847 kg of fuel, 288 kg empty.
- **The limits.** The maximum take-off weight is the TO's 81,000 lb (36,741 kg); the balance turns amber past the TO's
  7,000 ft-lb (968 kg·m), below which the jet is spin resistant[^to-f15e], a warning only.
- **The release sequence.** The definition's `weapons.release_order` `CGEDFBH`: the CFTs' rear stations, the
  centreline, their front stations, then the wings, the TO's normal sequence (CFT air-to-ground stores before the
  wings'); Bomb release Real's pulses follow it ([../../docs/weapons.md](../../docs/weapons.md) §9.10).
- **The hanging.** Bombs and tanks hang their lugs on the pylons' and racks' bottoms (the descriptor's `lugs`); the
  two missiles of a wing pylon hang one on each rail, 2A and 2B (the descriptor's `rails`, `stores.gd` `place`).
- **The ARMT format** (`shared/cockpit/f15/armt.gd`, on the display frame,
  `Settings.mpd_frame`). Its layout is inferred from TO 1F-15E-1 figs. 1-51, 1-55 and 1-57 (the real format is in the
  non-public -34): the wing pylons and the centreline on the top row's PB20 / PB18 / PB16 (the store, its count under
  it, a tank FUEL), the rails' missiles at PB1 / PB15, a column for each CFT (LCFT, RCFT) with its front and rear
  stations at PB3 / PB4 and PB13 / PB12; the master mode, the selected weapon and RDY in the middle; GUN, CHAFF and
  FLARE at the foot. A store's push button selects its station. WPN 1 / WPN 2 are offered only with a video weapon,
  which the Ra'am does not carry.
- **The AIM-7M** (`aim-7m`, the semi-active Sparrow; the user, 21 December 2026: "if IAF has aim7 then we need to add
  it"). IAF photos of 14 April 2024 show F-15Is with AIM-7s ([../../docs/f15i.md](../../docs/f15i.md) §3). It hangs
  only on the CFTs' four LAU-106A/A launchers, 3C / 4C and 7C / 6C (TO 1F-15E-1 fig. 5-9 sheet 7, line 304)[^to-f15e].
  - *The variant.* The TO allows the AIM-7F and M, mixed; the IAF's own is open, so the record is the M (inferred).
  - *Its figures.* 230 kg, Mach 4, 70 km and a 40 kg warhead; the motor and the flight time are fitted by the threat
    missiles' rule ([../../docs/real-weapons.md](../../docs/real-weapons.md) §2.1).
  - *Guidance.* It guides only while the radar illuminates its target. A launch with a lock takes STT, and every
    change of the track ends the guidance (the 1998 game's semi-active rule, `FUN_00458130`). With FLOOD on and no
    lock, it goes for the flood beam's nearest aircraft and guides while the beam holds that aircraft (TO HUD window
    19, "Flood Launch"; the -34's procedure is not public, so the rest is inferred).
  - *No tank aboard.* The TO allows no employment with a fuel tank on the centreline or the wings (sheet 8, note 6).
    The record's `needs` `!tank` keeps the Loadout screen's Fly off and names the tank to take off (§7.1). In flight
    the release is held until the tanks are jettisoned.
  - *The emergency jettison* ejects the AIM-7s with the other stores ("all AIM-7 missiles"); it keeps the other
    air-to-air missiles. The record's `jettison` says so. The selective jettison drops them on its A/A page or with
    their wing pylon; its A/G page keeps them ([../../docs/f15i.md](../../docs/f15i.md) §4.2).
  - *The HUD* shows M for it in the missile count (window 5).
  - *The HUD's window 19* shows the MRM time to go (`35 SEC`): before the launch, steady, the predicted time of flight
    in radar track between Rmax and Rmin; after it, flashing, the time to go of the AIM-7 or AIM-120 in flight; `LOST`
    for 15 s when one can no longer reach its target (TO 1F-15E-1 "HUD Window 19"; [../../docs/real-hud.md](../../docs/real-hud.md)
    "F-15E").
- **The AIM-9 Sidewinder** (`aim-9l`, the AIM-9L: the variant the IAF photos' reader names) two on each wing pylon's rails, 2A / 2B and 8A /
  8B, as TO 1F-15E-1 fig. 5-9 sheet 7 line 303 allows the AIM-9P / L / M (carriage and employment to 700 KCAS or Mach
  2.0); one store type a station, so a pylon holds two AIM-9s or two Python 5s, not one of each as the 2024 photos show
  ([research/f15i.md](research/f15i.md) §5.2). The HUD shows L for it in the missile count (window 5).
- **Not offered:** the AIM-9X, GBU-38,
  Mk 82 and SPICE 2000 (no F-15I source).
- **The GBU-28** (`gbu-28`, the laser-guided penetrator; the sim flies `modern_weapons.gd`'s record 1010) on the wing
  pylons and the centreline: the IAF equips its F-15I squadron with it; at 2,130 kg it is too heavy for the CFT racks,
  rated 2,000 lb (stations inferred, as the original game's Ra'am). The built-in targeting pod designates for it
  ([../../docs/f15i.md](../../docs/f15i.md) §4.6).
- **Tests:** `crates/iaf-avionics/src/real_hud/f15e.rs` `mrm_time_to_go_in_window_19`, `crates/iaf-avionics/src/missile.rs`
  `physical_post_launch_times_match_the_flight` (the prelaunch time of flight);
  `crates/iaf-tools/src/loadout.rs` `raam_rails_cfts_and_racks`, `raam_aim7_on_the_cfts_and_never_with_a_tank`,
  `every_campaign_load_hangs_and_flies`,
  `heaviest_loadouts_stay_under_the_maximum`; `crates/iaf-avionics/src/stores.rs`
  `real_pulses_follow_the_jets_sequence`; `modern-iaf/tests/test_sim_raam_stores.gd` (the load in flight, the tank's fuel,
  the release sequence, the selection, the ARMT format's station select); `crates/iaf-tools/src/sim.rs`
  `threat_missiles_fly_their_published_figures` (the AIM-7M's Mach and range); `crates/iaf-avionics/src/radar.rs`
  `apg70_ep_sniff_flood_bcn_and_channel` (FLOOD's aircraft); `modern-iaf/tests/test_sim_raam_aim7.gd` (the AIM-7M's
  load, the flood launch and its lost guidance, the emergency jettison).

[^dcs-f16]: Eagle Dynamics, *DCS: F-16C Viper Early Access Guide* (EN, 2026), a simulator manual of a Block 50 M4
    tape, "AIM-9 Missile Seeker Cueing", "SRM HUD Symbology" and "MRM MFD Symbology" (pp. 571–598):
    https://www.digitalcombatsimulator.com/en/downloads/documentation/dcs-viper_early_access_manual_en/
[^mlu1]: Lockheed Martin, F-16 A/B MLU Production Tape M1 pilot's guide (16PR14341, 15 Nov 1998): the HOTAS's
    uncage switch ("cages and uncages missile seeker heads") and fig. 1-35, the Air-to-Air Missile SMS page (SPOT by
    OSB 2): https://falcon.blu3wolf.com/Docs/MLU_M1.pdf
[^gdots]: General Dynamics OTS, "F-16 20mm Gatling gun system" (511 rounds), https://www.gd-ots.com/wp-content/uploads/2017/11/F-16.pdf
[^w-f35]: Wikipedia, "Lockheed Martin F-35 Lightning II" (GAU-22/A, 180 rounds in the F-35A), https://en.wikipedia.org/wiki/Lockheed_Martin_F-35_Lightning_II
[^twz-gau22]: The War Zone, "F-35A's Beleaguered 25mm Cannon Is Finally 'Effective'" (the PGU-48/B is the standard
    operational round; 3,300 rounds a minute; at most 180 rounds in the F-35A):
    https://www.twz.com/air/f-35as-beleaguered-25mm-cannon-is-finally-effective
[^mil-181]: Military.com, "Video: F-35A Gun Spits 181 Rounds in Seconds", 20 August 2015 (the title, from a search
    result): https://www.military.com/defensetech/2015/08/20/video-f-35a-spits-181-rounds-in-seconds
[^gdots-gau22]: General Dynamics OTS, "GAU-22/A 25mm Gatling Gun", August 2024 (four barrels, up to 3,300 shots a
    minute, 1,085 m/s with TP and HEI rounds, 1,036 m/s with API):
    https://www.gdots.com/wp-content/uploads/2024/09/400001948-GAU-22-A-2024-09-V04.pdf
[^rwm-pgu48]: Stephan Kerk, Rheinmetall, NDIA Joint Armaments 2014 (the 25 mm FAP is the PGU-48/B, the first round
    qualified for the F-35A's GAU-22/A): https://ndia.dtic.mil/wp-content/uploads/2014/armaments/Wed16503Kerk.pdf
[^rwm-fap]: Rheinmetall (RWM Schweiz), "FAP 25mm x137 Ammunition / PMB352" (designed for the GAU-22/A; 243 g, 908 m/s):
    https://www.rheinmetall.com/Rheinmetall%20Group/brochure-download/Weapon-Ammmunition/D211e0721-FAP-25x137-PMB352-RWMS.pdf
[^nammo-apex]: Eva Friis and Vegard Sande, Nammo, NDIA Joint Armaments 2014 (PGU-47/U APEX: 970 m/s, 223 g):
    https://ndia.dtic.mil/wp-content/uploads/2014/armaments/Wed15439Sande.pdf
[^w-m61]: Wikipedia, "M61 Vulcan" (6,000 rounds per minute; a 3.5 oz, 99 g, projectile at 3,380 ft/s, 1,030 m/s), https://en.wikipedia.org/wiki/M61_Vulcan
[^sufa-at]: Airforce Technology, "F-16I Soufa Multirole Fighter, Israel" (GBU-10 / 12 / 16 carried, the Litening II
    pod): https://www.airforce-technology.com/projects/f-16i-soufa/
[^w-litening]: Wikipedia, "LITENING" (208 kg; the F-16I Sufa's Litening C4): https://en.wikipedia.org/wiki/LITENING
[^w-gbu12]: Wikipedia, "GBU-12 Paveway II" (230 kg): https://en.wikipedia.org/wiki/GBU-12_Paveway_II
[^w-gbu16]: Wikipedia, "GBU-16 Paveway II" (450 kg): https://en.wikipedia.org/wiki/GBU-16_Paveway_II
[^w-gbu10]: Wikipedia, "GBU-10 Paveway II" (910 kg): https://en.wikipedia.org/wiki/GBU-10_Paveway_II
[^iaf-f16i]: Israeli Air Force site, "F-16I הדור הבא" (two pods beneath the F-16I's air intake: a Litening and a
    LANTIRN navigation pod), https://www.iaf.org.il/522-19034-he/IAF.aspx (as the search engine returned it)
[^commons-857]: Wikimedia Commons, "Oferet-Yetzuka-F16I.jpg" (F-16I 857 of 107 Squadron in Operation Cast Lead,
    December 2008, with two 600 gal tanks and a centreline tank; Yosi Yaari, CC BY-SA 3.0):
    https://commons.wikimedia.org/wiki/File:Oferet-Yetzuka-F16I.jpg
[^f16net-300]: F-16.net, "Illinois guard pilot jettisons fuel tank" (April 4, 2004: an F-16C drops its 300-gallon
    centerline tank, "about 12 feet long and 2½ feet wide", 360 lb): https://www.f-16.net/f-16-news-article1050.html
[^f16net-lantirn]: F-16.net, "AN/AAQ-13 & AN/AAQ-14 LANTIRN" (the navigation pod on 5L):
    https://www.f-16.net/f-16_armament_article2.html
[^w-lantirn]: Wikipedia, "LANTIRN" (the AN/AAQ-13: 199 cm, 30 cm across, 204.6 kg; the AN/AAQ-20 Pathfinder, its
    export version without the terrain-following radar): https://en.wikipedia.org/wiki/LANTIRN
[^fi-pathfinder]: Forecast International, "Pathfinder/Sharpshooter - Archived 02/2004" (Israel's Pathfinders of 1992;
    198 cm, 84 kg): https://www.forecastinternational.com/archive/disp_pdf.cfm?DACH_RECNO=556
[^twz-litening]: The War Zone, "We talk new features on the Litening large aperture targeting pod" (a Litening on the
    usual chin station of an F-16C):
    https://www.twz.com/news-features/we-talk-new-features-on-the-litening-large-aperture-targeting-pod
[^mlu-ag]: Lockheed Martin, F-16 A/B MLU Production Tape M1 pilot's guide (16PR14341, 15 Nov 1998), "Air-to-Ground
    Page" (figs. 1-38, 1-39: the submode menu, NOSE, AD 4.80SEC) and "Air-to-Ground Submodes" pp. 169–181 (CCRP, DTOS,
    LADD: the 4 g pull-up to 45°, the run-in at 200 ft and 550 KTAS; the missile step's cycle):
    https://falcon.blu3wolf.com/Docs/MLU_M1.pdf
[^mlu-man]: the same guide, "Manual Weapon Delivery" p. 191 and fig. 6-33 (the primary reticle; the depression set
    by the RET DEPR thumbwheel and shown in the HUD): https://falcon.blu3wolf.com/Docs/MLU_M1.pdf
[^dcs-bombs]: Eagle Dynamics, *DCS: F-16C Viper Early Access Guide* (EN, 2026), a simulator manual, "Unguided bombs"
    pp. 618–630 (the profiles, the submode menu, OSB 18's NOSE / TAIL / NSTL, the pull-up anticipation cue and the
    dud below the fuze's arming height):
    https://www.digitalcombatsimulator.com/en/downloads/documentation/dcs-viper_early_access_manual_en/
[^dash34-low]: T.O. GR1F-16CJ-34-1-1 (Hellenic AF, 1997), p. 1-173 "Pullup Anticipation and Breakaway Cue (Break X)",
    https://falcon.blu3wolf.com/Docs/HAF-F16-34.pdf (PDF page 189), as docs/real-hud.md reads it
[^bms-tfr]: Falcon BMS community, the LANTIRN navigation pod's FLIR and TFR as the dash-34 gives them (a simulator community page, secondary), as cited in [research/pods.md](research/pods.md) §3.2–3.3.
[^twz-spice]: The War Zone, "Israel is bringing SPICE 1000 standoff weapon to the F-35", 16 September 2026 (quoting The
    Jerusalem Post; no stations named), https://www.twz.com/air/israel-is-bringing-spice-1000-standoff-weapon-to-the-f-35

[^mk84-crater]: Wikipedia, "Mark 84 bomb" (a crater 50 ft wide and 36 ft deep; 945 lb of tritonal):
    https://en.wikipedia.org/wiki/Mark_84_bomb
[^nist-cars]: NIST, full-scale fire tests of passenger vehicles (94 to 114 minutes from ignition to burnt out, the
    most heat after 10 to 18 minutes), second-hand, as a search engine quotes the page: https://www.nist.gov/node/1879381
[^mykolaiv-block]: State Emergency Service of Ukraine, "Mykolaiv Regional State Administration after Russian shelling",
    30 and 31 March 2022, Wikimedia Commons (CC BY 4.0), looked at only:
    https://commons.wikimedia.org/wiki/File:Mykolaiv_Regional_State_Administration_after_Russian_shelling,_31.03.2022_(02).jpg
[^kvitneve-hall]: Oleksii Samsonov, Kyiv City State Administration, "Warehouse in Kvitneve after Russian shelling",
    29 March 2022, Wikimedia Commons (CC BY 4.0), looked at only:
    https://commons.wikimedia.org/wiki/File:Warehouse_in_Kvitneve_after_Russian_shelling,_2022-03-29_(961366).jpg
[^grayling]: U.S. Air Force photo, "A-10 Thunderbolt II drops live Mk 82, 500lb bombs on the Grayling Aerial Gunnery
    Range during Exercise Northern Strike 2014", Wikimedia Commons (public domain),
    https://commons.wikimedia.org/wiki/File:A-10_Thunderbolt_II_drops_live_Mk_82,_500lb_bombs_on_the_Grayling_Aerial_Gunnery_Range_during_Exercise_Northern_Strike_2014.png
[^to-f15e]: USAF, TO 1F-15E-1, *Flight Manual F-15E*, change 2 of 15 March 1991: section I fuel system (the external
    tanks on the centerline and inboard wing stations), section V fig. 5-9 (stores stations and release sequence),
    section VI weight limits (lateral asymmetry): https://archive.org/details/f-15-e
