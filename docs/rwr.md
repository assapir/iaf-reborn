# The RWR (radar warning receiver)

This doc describes the RWR of a controller (`ctl+0x5b0`, ctor `FUN_004515d0`, v1.1 addresses) and how ours follows
it. The RWR lists the radars that lock the jet and the missiles launched at it, and
lights the 'ai' / 'sam' lamps.

- **Code:** `crates/iaf-avionics/src/rwr.rs` (unit tests there). `IafRwr` runs it for `shared/weapons/rwr.gd`, which
  `player_weapons.gd` owns. `cockpit/cockpit.gd` `draw_rwr_symbols` draws it on MFD (multi-function display) page 7
  (`cockpit/mfd.gd`) and on the panel dial.
- **Frame and units:** world frame X east, Y north, Z up; metres; sim seconds.
- **Key facts:** 10 slots (§1); emitters within 37080 m (§1); refresh every 2.0 s (§1); the nearest emitter within
  370800 m is the threat (§5).

Only a **controller** has an RWR. Every aircraft has one, AI jets included (`FUN_0059c740` sets entity+0x34 =
`FUN_00447890`). Ground units have none; their brain gets the lock (§2). The port models the player's RWR. An AI jet's
list matters only to the decoy rule, which reads the missiles launched at it (docs/weapons.md §10).

## 1. The list
10 slots × 0x24 from `+0xc`: +0 the emitter unit, +4 its bdb type code, +8 its position, +0x14 the launch flag,
+0x18 missiles in flight (short), +0x1c drop pending, +0x20 active. `+0x174` the count, `+0x178` the missile list
(`{distance from the jet at the launch, missile}`, used by the decoys, docs/weapons.md §10).

- **Add** (`FUN_004518d0`): refused when count > 9 or the unit is already listed. It takes the first slot whose type
  is 0 and sets position, type and active (= the emitter test); count + 1.
- **Remove** (`FUN_004519e0`): with missiles still in flight, only the drop is marked. Otherwise the slot is cleared
  and count − 1. Slots **keep their place**: the list has gaps after a removal.
- **Emitter test** (`FUN_004521c0`): 3-D distance ≤ 37080 m (`0x600d14`). Classes 8, 9, 10, 5, 0x10 (ground) always
  pass. Any other class passes only when its relative bearing off the own nose (`FUN_0044e770`) is more than 120°
  (`0x600d18`, 2.0944 rad), that is, an aircraft in the rear sector.
- **Refresh** (`FUN_00451a70`) runs on the controller's 2.0 s timer (`DAT_0082f4a8`, object 0x600b60 →
  `FUN_0044a1a0`, the same timer as the radar scan; first at the flight start, `FUN_00448120` @44859e). It updates
  positions and sets active = the emitter test or the launch flag. An emitter in state 5 is removed. (The 0.25 s
  timer `0x82f3f8` drives `FUN_0044a180`, not the RWR.)
- **Clear** (`FUN_00451b90`): empties every slot and the missile list. Damage 14 (RWR), 19 and 21 (generators) call
  it (`FUN_0044d760` @44d8b6 / @44da17 / @44da83).
- Every RWR entry point first checks damage flag 14 (`FUN_0045cc90(0xe)`): a damaged RWR hears nothing.

## 2. Who feeds it
- **Locks** (`FUN_0044deb0` / `FUN_0044e030`, ECX = the target's controller, args (emitter, from-network)): called by
  the radar manager's on-lock / on-unlock `FUN_004b0510` / `FUN_004b04d0` when the target has a controller
  (`unit+0x34`). The radar manager is shared by the player's radar and the AI target sensors (brain+0x40; their
  override `FUN_004aca60` / `FUN_004aca80` notifies only class 0x1c targets). Types 220, 250, 270 are ignored. A new
  entry that is active lights its lamp (§3) and plays WRN_NEW_GUY (gated). An unlock removes the entry; when the list
  is then empty, its lamp goes off. In multiplayer both also send a network message (`0x600bf0`); the remote side calls
  them with from-network = 1 (`0x5c29b0`).
- A target **without a controller** (an AI unit): its brain+0x7c is set on the lock when it is 0, and cleared on the
  unlock when it matches.
  - Brain condition 38 (`FUN_005c1410`, "my target is my threat") and action 430 (`FUN_00444a60`, target =
    brain+0x7c; used by no brain) read brain+0x7c as the threat of a unit without a controller. For such a unit,
    condition 39 (`FUN_005c1490`) is 0 and condition 19 (`FUN_005c14e0`) is invalid.
  - Original bug: the value written is the locked unit itself, where the radar's owner was meant. So condition 38
    never holds and the designed reactions never fire (default6_1.bdb: 8 brains "Tail clear" / weapon + dogfight
    sub-brain when their aircraft target locks them within 2–9 km; 2 interceptors keep a target that is their
    threat).
  - Ours: Preferences → Physics "Locked enemies know who locked them" (`fix_lock_threat`) writes the player.
- **Launches** (`FUN_0044e160` ← the missile's guidance start `@4d814b`, ECX = the missile's target's controller,
  args (the launcher `missile+0xfc`, the missile)) → `FUN_00451be0`:
  1. The emitter's entry gets the launch flag, one more missile, and active. The entry is added if new. Original
     quirk: when that add fills the list, the function returns before marking it.
  2. The missile joins the missile list, unless it chases a decoy (`FUN_004d83f0`: target type 0x21c / 0x226) or is
     already listed.
  3. The WRN_MISSILE_LAUNCH loop starts if it is not running (handle `ctl+0x8c8`). With Betty (`ctl+0x964`), Betty
     "Missile" (`0x2c002000`) plays on every launch.
- **Missile ends** (`FUN_0044e1d0` ← `@4d81ff`) → `FUN_00451e30`: one missile less. At 0 the launch flag drops, and a
  pending drop removes the entry. The missile leaves the list. When no launch flag is left (`FUN_004520f0`), the loop
  stops.

## 3. Lamps and sounds (`FUN_00450bc0`, every frame)
The RWR drives panel lights 3 'ai' and 4 'sam' (docs/cockpit.md). Every frame:
1. With an empty list (`ctl+0x724` = RWR+0x174), both lights go off.
2. Else, an active entry of a ground class (8, 9, 10, 5, 0x10, `FUN_00452380`) lights 4; an active entry of another
   class (`FUN_004523c0`) lights 3.
3. A light that comes on plays SFX_WARNING WRN_NEW_GUY (`0x18002000`, `WrnSfxNewGuy.wav`) when the gate `ctl+0x860`
   passes (at most once per 1.0 s, `FUN_004d3fa0(0, 1.0, 0)` @4479fd).
4. A light without such an entry goes off.

The new-entry sound is the only lock sound. The launch tone is the WRN_MISSILE_LAUNCH loop (`WrnSfxMissile.wav`).

## 4. The displays
- Cockpit copy (`FUN_00446200` via `FUN_00451b50` when dirty): **the first `count` slots** (≤ 15) → state+0xe80..
  (stride 0x18: type, position, launch, active), count → state+0xfe8. Original bug (kept with Flight data = Original;
  Real lists every used slot): the slots keep their place after a removal, so an entry past the count is hidden while
  a freed slot is copied (it is never drawn: inactive).
- Symbols (`FUN_00531470(cx, cy, radius)`): the 10×10 rwrsymb.bmp glyph of the type (docs/mfd.md §3 "RWR"), centred
  at cx + ⌊(C·dx + S·dy)/k⌋, cy + ⌊(C·dy − S·dx)/k⌋, heading-up. Here dx = X − own X, dy = own Y − Y (the horizontal
  offset clamped to 37060 m), k = 37060 / radius m/px, and S / C = sin / cos of the heading. Only active entries are
  drawn; types without a glyph are skipped. Launch-flag entries blink (300 ms, the phase starts visible,
  `DAT_0065d560`).
- MFD page 7 (`FUN_00531290`): tile (132,0); centre (66,66), radius 56. With RWR damage (state+0x590 = damage
  flag 14) the page shows only the text "Mal" at (101,3).
- Panel dial (`FUN_00531330`, `[PANELRWR] Active`): centre `CenterX / CenterY` in panel pixels, `Radius`; blank with
  RWR damage. Per cockpit: F-16 (805,84) r 28, Kfir (1094,74) r 32, F-4E (1218,69) r 28. Every other cockpit shows the
  RWR as MFD page 7 (default Right page on F-15, Lavi, F-4-2000, MiG-29; MENU "rwr" elsewhere), docs/mfd.md §7.

## 5. The threat (`FUN_00451f70`)
The threat is the nearest listed emitter (active or not) within 370800 m (3-D), taken after a refresh. The F5 threat
view (`@4ce003`), AI action 430 and condition 38 (for a unit with a controller) use it.

## 6. Ours
- `rwr.rs` ports §1–§3 and §5; `rwr.gd` plays the sounds. `cockpit.gd` ports §4 (the 4× glyph art; the blink runs on
  the wall clock).
- Feeds:
  - the player's radar lock hook (`player_weapons._radar_lock`: the AI's brain+0x7c, §2);
  - the AI target sensors' pick (actions 400 / 410 / 420 / 440 of AI jets and ground units, `shared/ai/combat.gd`
    `_pick`: `rwr.lock(key)` / `unlock(key)`);
  - every missile launched at the player (`player_weapons.launch_homing`: `rwr.launch(key, missile)`; its end
    `rwr.missile_end(key, missile)`).
- `tests/godot/test_rwr.gd` drives these feeds with synthetic emitters.
- Better cockpit `spo15` (ours): the MiG-23 panel's SPO-15 lamps from the cockpit copy (`rwr.rs` `spo15`,
  `IafRwr.spo15`; docs/cockpit.md "MiG gauges").
- Modern IAF's F-16s (ours, [../modern-iaf/docs/ews.md](../modern-iaf/docs/ews.md)): `all_aspect` hears an
  aircraft's radar from every side (§1's emitter test without the 120° rule); `display_keyed` gives each cockpit-copy
  entry a stable id for their threat display; `rwr.gd`'s `new_guy_tone`, `threat_volume` and `launch_volume` let that
  display play the new-threat tone and the cockpit's THREAT and MSL knobs scale the tones; `radar_only` hears only a
  radar-guided missile's launch (an infrared one, kinds 570 / 580 / 620, is listed for the decoys and the MAW without
  marking its launcher or sounding the launch; the record's `weapon`, `Threat::heard`), and `maw_warning` keeps the
  launch tone running while the MAW warns. Reborn's jets keep the original rules.
- Not ported: the network messages; the restart path of the launch loop in `FUN_00448120` (@4482ee, a flight
  restored with launch flags).

## 7. Ours: Extras "RWR: Real" (search radars)
The original RWR hears a ground site only once the site locks the jet or launches at it (§2). A real RWR also hears a
search or acquisition radar that paints the jet, and loses it when terrain masks the jet. With Extras "RWR: Real"
(`Settings.rwr_search`, off by default) ours does the same:
- **Who searches:** every hostile unit that is a radar by the HARM sensor's class rule (classes 9–11, or class 8 with
  "RADAR" in its name: `harm.rs` `radar_class`) and has a SAM, AAA or ship radar type with an RWR glyph (290, 300, 310, 320,
  330, 340, 350, 360, 380, 390), alive (state < 4), within its radar's range (the AI sensor range, `combat.gd`
  `sensor_nm`: SA-3 / SA-6 10 NM, SA-2 / SA-5 / SA-8 / Hawk 20 NM, the AAA radars (350, 360) 5 NM, the ships' (380, 390) 10 NM) and in terrain line of sight of
  the jet (`radar::line_of_sight`, both ends raised 1.5 m: the sites' own check). A SAM battery's launchers carry the
  same type but are not radars, so one battery shows one symbol.
- **When:** on the RWR's 2 s refresh (§1).
- **Display:** a searching radar that is not listed (no lock, no launch) is added to the cockpit copy (§4) after the
  listed entries, up to 15 in all, as a steady symbol. A lock shows only as the lock.
- **Sound:** a new searching radar plays WRN_NEW_GUY through the same 1 s gate (§3). The 'ai' / 'sam' lights and the
  AI's view of the list (count, the nearest threat) stay the locks'.
- **SPO-15** (Better cockpit `spo15`): a searching radar lights its sector and type lamps, not the lock lamp.
- **Damage 14:** the search list is cleared and nothing is heard.
- **Modern IAF:** the search list is always on (`sim_settings.gd` PROFILE). Its air-defence sites (ai.md §15) are on
  it only while their radar radiates (the part's `radiating`; EMCON), heard to the radar's own reach (`radar_km`).
- **Code:** `rwr.rs` `Rwr::search`, `IafRwr.search`, `rwr.gd` `search`, `player_weapons.gd` `_rwr_search`; tests in
  `rwr.rs` and `tests/godot/test_rwr.gd`.
