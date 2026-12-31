# Controls — the original key table

Jane's IAF sends every keyboard and joystick command through one table of **117 records** in `iafjets.exe`. This page
covers the table layout (§1), how a key becomes a command in flight (§2), every key (§3), the hidden and cheat
commands (§4) and the joystick (§5). iaf-reborn converts the table (`iaf-convert keys` →
`assets/converted/keys.json`), shows it on the Preferences Controls page (docs/front-end.md §12.7) and looks up every
in-flight key in it (`shared/controls/key_table.gd`, `shared/terrain/terrain_view.gd`).

Addresses are `IAFJets.exe` **v1.1**; [v1.1.md](v1.1.md) maps them to v1.0.

Terms used on this page:
* **TSD**: Tactical Situation Display, the map screen. **MFD**: multi-function display, a cockpit screen.
* **HUD**: head-up display. **EO**: electro-optical (the TV weapons and the FLIR camera). **FLIR**: forward-looking
  infrared. **RWR**: radar warning receiver. **ECM**: electronic countermeasures (the jammer).
* **NAV / AA / AG**: the navigation, air-to-air and air-to-ground master modes. **AB**: afterburner.
* **FM**: flight model. **SP / MP**: single player / multiplayer. **GEV n**: game event n, the command id sent as
  `WM 0x532`. **p1, p2**: a command's two parameters.

## 1. The table

* **Default table** `0x64c3c8` (`.data`): 117 records × 36 bytes.
  * The prefs constructor `FUN_004f0750` copies it (`rep movs 0x41d` dwords) into the working table `0x83b99c`
    (prefs object `0x83b810 + 0x18c`).
  * The prefs loader `FUN_004f08f0` copies it the same way before it reads `prefs.dat`.
  * DEFAULT on the Controls page copies it again (@511ca5).
* Record layout (9 dwords):

  | offset | field |
  |---|---|
  | +0x00 | press command id |
  | +0x04, +0x08 | press p1, p2 |
  | +0x0c | release command id (0 = none) |
  | +0x10, +0x14 | release p1, p2 |
  | +0x18 | key: DirectInput scancode (ushort) \| modifier << 16 (0 = none) |
  | +0x1c | joystick button, 0-based (−1 = none) |
  | +0x20 | listed on the Controls page (≠ 0) |

* **Record i ↔ `txt/keys.trx` line i (0-based)**, so line 0 "TSD and cockpit toggle" is record 0 (Esc, command 122):
  * `FUN_004e3c70` loads the 117 lines of keys.trx into `0x833900 + 100·i` (loop to `0x8366b4` = 117 × 100).
  * The dispatcher `FUN_004e0b80` traces `"pressed %s"` / `"released %s"` with `0x833900 + 100·i` for the record i
    it just matched.
  * The Controls row painter `FUN_00512080` draws label i next to record i's key.
  * `FUN_00511cf0` fills the list from the listed flags (`0x64c3e8 .. 0x64d45c`, stride 36; `0x64c3e8` is record
    0's +0x20). Record k's key is at `0x64c3e0 + k·0x24`.
* **Modifiers** (one per key): 0x11 Ctrl, 0x22 Shift, 0x44 Alt, 0x88 Win. `FUN_004e08c0` maps the left / right
  keys: Ctrl 0x1d/0x9d, Shift 0x2a/0x36, Alt 0x38/0xb8, Win 0xdb/0xdc. A key matches only with exactly its
  modifier: `FUN_004e0b80` compares the scancode and the modifier byte. So W and Shift+W are different keys.
* **Key names** (`FUN_005121e0` → `FUN_005122b0`): a prefix "Ctrl + ", "Shift + ", "Alt + " or "Win + " (the first
  bit set, in that order), then the scancode's name. The names come from a switch of 121 names ("Esc", "1",
  "Backspace", "Numpad 7", "Up", "SysRQ", …). A code without a case has no name. The converter reads the strings
  from the exe at the addresses of that switch (`keys.json` `key_names`).
* **Joystick button names** (`FUN_00512a90`): `"Button %d"` with button + 1. No button = an empty name.

## 2. Dispatch (in flight)

* **Keyboard** (`FUN_004e0b80`): `FUN_004e0a60` calls it for each DirectInput key event.
  1. It finds the **first** record whose key equals scancode | modifier.
  2. A press sends the record's press command. A release sends its release command (id 0 = nothing).
  3. The command goes out as `WM 0x532` (wParam = id, lParam = p2 << 16 | p1 & 0xffff).
* **Joystick buttons** (`FUN_004e0dc0`) do the same through the +0x1c field.
* **Rewrites before sending**:
  * Ids 2 (roll) and 3 (pitch) become id 1 (stick). The other axis comes from the last keyboard value
    (`DAT_008338f0` x, `DAT_008338f4` y).
  * Ids 0x8b / 0x8c (EO pan) become 0x8a the same way.
* **Dropped commands** (keys only, not buttons):
  * Ids 2 / 3 while `+0x24 && +0x18`, ids 5 / 6 / 9 while `+0x28 && +0x1c`, id 10 while `+0x2c && +0x20`.
    `+0x18 / 0x1c / 0x20` = the joystick has a stick / throttle (lZ) / rudder (slider 0 or lRz) axis
    (`FUN_004e0f90`); `+0x24 / 0x28 / 0x2c` = the Devices page's choices (`FUN_004df4e0`). So a drop needs both the
    Devices choice and a device with that axis; without a joystick the axis flags are 0 (`FUN_004e0230`) and the
    Devices page has no effect.
  * Every id except 0x84 while `this+0x10 < 1` (UNCERTAIN: not in flight).
* **Held commands** are the records with a release command: pitch / roll / rudder, EO pan, view pan and zoom.
  Every other command is one-shot.
* **Ours, the 6-DoF** (Physics "Flight model" 6-DoF, and Modern IAF): a rudder key moves the pedals from centre to
  full over 1 s (`terrain_view.gd` `PEDAL_RAMP_S`) and springs back to centre over 0.25 s when released
  (`PEDAL_CENTRE_S`), so a tap gives a little rudder and nose-wheel steering; a joystick
  rudder axis stays direct. The original model keeps the original's jump to ±100 (modern-iaf/docs/flight-model.md
  §9.8).
* **v1.1 changes**: the key table (all 117 records byte-identical, `0x64c3c8`; v1.0 `0x647ff8`), this dispatch and
  the mute key are as in v1.0. One handler changed: **Z "Full screen weapon MFD"** (event 0x1f in `FUN_004cd630`)
  works only in v1.1 (docs/mfd.md §3 "Full-screen weapon MFD"; built).

### iaf-reborn

* **Scancode**: the port turns the Godot key into the scancode by its **physical** position (`physical_keycode`,
  the US layout, like DirectInput). The tests send plain keycodes; the port uses them when there is no physical
  code. It adds one modifier, checked in this order: Ctrl, Shift, Alt, Meta (= Win).
* **Two modifiers (Modern IAF).** Modern IAF's key table (`modern-iaf/data/keys.json`, compiled by `iaf-sim own`)
  gives a key up to two modifiers, written in the order Ctrl, Shift, Alt: `Ctrl + Shift + X`, `Ctrl + Alt + X`,
  `Shift + Alt + X`. Their bits are or'ed (Ctrl + Shift is 0x33). The sim sets `KeyTable.combos`: every modifier held
  counts, and a key runs only with exactly its own modifiers, so Ctrl + Shift + W is not Ctrl + W. The Keys screen's
  rebind takes the two as well; three modifiers, or Win with another, are no key there and it waits for another
  (`KeyTable.combo_ok`). Two held keys with different modifiers no longer run together: with Shift + Up (lean) held,
  Ctrl added runs neither record until one is let go. The 1998 game keeps one modifier per key. `iaf-sim own` refuses
  three modifiers, Win with another, an order other than Ctrl, Shift, Alt, and the combinations the systems keep
  (`RESERVED_KEYS`; the systems take these before the sim sees them, so the rebind never gets them): Ctrl + Alt + Delete,
  Ctrl + Shift + Esc, Ctrl + Alt + an F-key or an arrow, Ctrl + Alt + T / L, and on a Mac (Ctrl is Cmd, Alt is
  Option) Cmd + Shift + 3 / 4 / 5 / Q and Cmd + Option + Esc / D / H / M / W.
* **Two-modifier convention (Modern IAF).** The single-modifier keys stay where they are. A new command takes a
  single-modifier key only while one is free; then a two-modifier one, by the part of the cockpit it works:
  - **Ctrl + Shift: the stick and throttle (HOTAS)** of one jet that the shared keys do not cover. The letter is the
    one of the nearest function on a single key, so a switch's positions sit together (for example, a third position
    of the switch on V / Shift + V would take Ctrl + Shift + V).
  - **Shift + Alt: the up-front controls, the displays and the radios** (the UFC's and ICP's buttons and knobs, the
    displays' rockers, the radio panels). The letter follows the F-16's ICP keys where the function is the same.
  - **Ctrl + Alt: the consoles' and panels' switches** used in flight (fuel, electrical, lights, the EW panels).
    Start-up-only and rare switches stay click-only in the 3D cockpit (the F-16's guarded ENG CONT among them).
  - The same function on two jets takes the same key, with the jet in the label ("(F-15I: …)"), as the DMS keys
    are the F-15I's castle switch. Each new key goes in the laptop check (`every_listed_command_has_a_key_on_a_mac_laptop`):
    no Insert, Delete, Home, End, Page Up / Down or numpad.
  The grouping is ours (inferred), after the table's own: one function family on one letter, its rarer switches with
  more modifiers.
* **macOS: Cmd is Ctrl.** macOS keeps Ctrl + arrows and Ctrl + F-keys for its desktops (Mission Control), so on a
  Mac Cmd counts as Ctrl: for the table's keys, the held keys and our own Ctrl + F1 / F2 / F12. Ctrl still works.
  The Controls page and the Preferences labels say "Cmd" there (`key_table.gd` `cmd_is_ctrl`). The Win modifier
  has no Mac key. Modern IAF sets `KeyTable.mac_symbols`: its key names say "⌘" for Cmd and "Option" for Alt.
  The names of Ctrl + Q, Ctrl + M and Ctrl + H keep "Ctrl" in both games (since 2026-11-18): macOS takes Cmd + Q
  (quit), Cmd + M (minimise) and Cmd + H (hide) before the game sees them, and Ctrl works (`MACOS_TAKES_CMD`).
* **macOS: F11 is Show Desktop.** macOS keeps F11 for Show Desktop, so the weapon view (record 84, F11) never reaches
  the game on a Mac with that shortcut on. Two ways: on Preferences → Controls select the "Weapon view" row and press
  another key (the page stores it as any rebind); or turn the shortcut off in System Settings → Keyboard → Keyboard
  Shortcuts → Mission Control → Show Desktop. Fn + F11 does not help: with the top row as media keys, Fn + F11 is the
  F11 that Show Desktop takes. Modern IAF's table has the weapon view on F2 (modern-iaf/docs/front-end.md §9.1).
* **One-shot commands** run on the key press.
* **Held commands** (ids 2, 3, 10): the port polls them every frame for press / release edges (the record's key and
  exactly its modifier down).
  * A press sets the axis **at once** to the press value (±1). A release sets it to the release value (0). The
    last event wins.
  * As the original: the path to `S+0x2e4/0x2e8` has no ramp, curve or spring; the only smoothing is the flight
    model's lift ramp (docs/flight-model.md §8 "Keyboard stick").
  * So Up held + Down pressed = full pull. Releasing either key centres the stick.
  * Original y +100 (Up arrow, "Pitch up") is the stick **forward** (nose down; `S+0x2e4 = −y`, docs/flight-model.md
    §8). The keys.trx wording is the original's.
* **Own keys**: these keys are ours. Each sits on a key with no table record, or on an original key whose command
  we do not implement yet. Ours runs only when the table gives no implemented command for that key:

  | key | ours | the original's command on that key |
  |---|---|---|
  | Ctrl+F1 | quit-mission box (msg 8); in Modern IAF a key-table record (219, command 134) | — |
  | Ctrl+F2 | cockpit ↔ external; in Modern IAF a key-table record (220, command 272) | — |
  | Ctrl+F12 | flight-info line on / off; in Modern IAF a key-table record (221, command 273) | — |
  | F1 | cockpit | Cockpit / HUD view (28,1) — the same, runs through the table |
  | V | the 1998 game only: the whole panel, or from there none; held (≥ 0.3 s), its release returns the panel (a glance down) | — |
  | PgUp / PgDn | the 1998 game only: slide the panel | — |
  | Shift+N | night-vision goggles on / off, with Graphics → MORE "Night vision" = Goggles (rendering.md §8); in Modern IAF a key-table record (255, command 303): the F-16s' goggles flipped down / up (modern-iaf/docs/cockpit.md §5.5) | — |
  | Alt + Left / Right | roll trim left / right while held (§5.2 "Throttle rocker") | — |
  | Alt + M (held), Alt + S | Modern IAF's 6-DoF: the MANUAL PITCH override, the STORES CONFIG switch CAT I / CAT III (modern-iaf/docs/flight-model.md §9.11); nothing on the original model. A switch key does nothing in a jet whose cockpit lacks the switch (`terrain_view.gd` `SWITCH_KEYS`): these two, MASTER FUEL and ENG FEED in the F-15s and the F-35I; the flaps, FUEL QTY SEL, RET DEPR, the backup UHF and the voice silence in the F-35I | — |
  | K | the selected GPS bomb's mode PRE ↔ VIS (weapons.md §13.2) | — |
  | Shift+K | the next PRE target of the selected GPS bomb: the stored targets (picked on the briefing: reborn's TSD, Modern IAF's PRE targets panel, modern-iaf/docs/front-end.md §10.2, mouse only), then the steerpoints (weapons.md §13.2). A jet without a targeting pod (Modern IAF's F-15C Baz) sets its GPS bombs' points this way only | — |
  | = / − / Numpad + / − | cockpit art zoom (cockpit views); Modern IAF's 3D cockpit zooms out past its opening 85° to 100° across the screen (views.md §4.4) | Zoom in / out (20 / 21): the orbit distance in the external views (views.md §4) |

  Modern IAF's key table holds the roll trim, MANUAL PITCH, STORES CONFIG and the GPS bomb's two keys as records
  (202–207, commands 230–234, since 2026-11-18), with the same default keys: its Keys screen lists and rebinds them,
  and with them in the table the flight scene reads only the table (`terrain_view.gd` `_own_keys_in_table`; the held
  ones are polled as the stick keys). The same table gives the speed brakes their own switch (records 200 / 201,
  command 206, on B / Shift + B there; modern-iaf/docs/flight-model.md §9.11); in
  the 1998 game the brake key stays the speed brakes too. In Modern IAF B opens the speed brakes
  fully or closes them at each press in the air; on the ground a short press does, and B held brakes the wheels as W
  does; a joystick button bound to record 200 is the real switch, open while held. Modern IAF's Wheel brakes (hold) is on W and brakes while
  it is held (command 17 with p1 1 on, its release -1 off; the 1998 game's p1 0 flips them); its Next waypoint is on
  Shift + W and its Previous waypoint on Shift + Q (the user, 2026-11-18). The 1998 game's keys stay as the table
  below lists them.

  If the player binds one of these keys to a command we implement, the command wins. No record of the original table
  uses Ctrl + F-keys. Moving our functions to Ctrl + F-keys once the original commands on their keys are built is a
  user decision.
* **Modern IAF's F-35I display keys** (its `data/keys.json` records 241–250, commands 300–301; [f35i.md](f35i.md)
  §4.3): Home the MENU grid on the cursor's portal, Ctrl + F9 / Ctrl + F10 its cursor back / on, End select, Ctrl +
  Home the next window into the portal, Ctrl + End widen, Shift + Home enlarge, Shift + End the function bar's SWAP
  (its halves trade places; the portals stay), Alt + `,` the next preset, Ctrl + Delete the bay doors. The laptop map
  (no Home / End / Delete): modern-iaf/docs/front-end.md §9.1. Records 251–254 (command 302): Alt + F9 / Alt + F10 the throttle's FLC
  turned (the cursor portal's previous / next format), Alt + F8 the FLC pushed (the TSD's next layers), Alt + F7 the
  helmet's picture (night camera, DAS, off). Record 255 (command 303), Shift + N: the F-16s' night-vision goggles
  flipped down / up; the F-35I has none (a notice). Record 258 (command 302 p1 4), Alt + F6: the throttle's Lights
  Master, the F-35I's navigation lights and strobe on / off (modern-iaf/docs/cockpit.md §5.5). Records 259 / 260
  (commands 296 / 297), Shift + F1 / Shift + F2: air refuelling's door, open / close (the F-16's AIR REFUEL switch,
  the F-35I's door), and the stick's A/R disconnect (modern-iaf/docs/research/air-refuelling.md §8.2). Record 261
  (command 304), Shift + F4: the training fight's "knock it off" (the player's call; [ai.md](ai.md) §26). Records 262 / 263 (command 271 p1 5 / 6), Shift + F10 / Shift + F12: the F-16s' left / right MFD SYM, the
  symbols' level a step down (from the bottom round to the top), which the MFD RESET MENU's SBC entries keep and give
  back (modern-iaf/docs/cockpit.md §5.8, [mfd.md](mfd.md) §9). DMS left / right (records 149 / 150, Ctrl + `[` / `]`) move the cursor between its
  portals; DMS up / down give the sensor of interest to the helmet and back. The F-16's ICP keys (records 152–172)
  work the CNI; record 173 is the EHSI mode, 174 the backup UHF channel.
  Records 268–273 are the F-15I's HUD control panel ([f15i.md](f15i.md) §4.1): Ctrl + Alt + I its INST master mode
  button, Ctrl + Alt + Z the DAY / AUTO / NIGHT switch, Ctrl + Alt + J the SYM switch (REJ / NORM), Ctrl + Alt + N VID
  CONT, Ctrl + Alt + U VID BRT, Ctrl + Alt + 0 the test button (held). In the 3D cockpit the same switches, knobs and
  buttons take clicks, and the A/A, A/G and NAV master mode buttons too.
  Records 274–276 are the F-15I's SELECT JETT knob ([f15i.md](f15i.md) §4.2): Ctrl + Alt + 5 turns it clockwise,
  Ctrl + Alt + 6 back, Ctrl + Alt + 7 presses its JETT button.
  Records 277–279 are the F-15I's ([f15i.md](f15i.md) §4.8): Ctrl + Alt + 8 countermeasure program 1 (the trim
  switch pressed, the pinky switch down), Ctrl + Alt + 9 program 2 (the pinky switch up), Ctrl + Shift + T the gun
  trigger's first detent, held.
  The F-15I's castle switch is the DMS records (147–150): forward the HUD, aft the MPCD, left and right the MPDs,
  each display stepping through its programmed formats. Record 264 (command 240 p1 4), Alt + F5, presses the castle
  switch; a move within 2 s then takes command of that display's format ([f15i.md](f15i.md) §4.2).
  The F-15I's HOTAS switches take the keys of the same functions, their labels naming the F-15 switch: V / Shift + V
  the weapon mode select switch's SRM / MRM and record 265 (command 305 p1 2), Alt + F1, its GUN, and record 266 (command 305 p1 3), Alt + F2, the auto acquisition switch forward (HDR in TWS, RAM in RWS, SS / BST in ACM), and record 267 (command 305 p1 4), Alt + F3, the COOLIE switch inboard (NCTR and EWWS on or off, each when its wall switch is enabled; on the A/G radar's PVU page the TDC's full action, `/`, accepts the update); ] BOAT forward,
  Shift + / BOAT aft; the cursor keys and / the TDC; Alt + Up / Down the thumbwheel; Shift + W, `\` and O the COOLIE
  up, down and outboard; Shift + M the nosewheel steering button ([f15i.md](f15i.md) §4.3). L is the laser fire button: with the HUD commanded
  in NAV it cages / uncages the HUD's velocity vector, or stops a firing laser ([real-hud.md](real-hud.md) "F-15E").
  Ctrl + G (record 226) is the F-15I's auto acquisition switch aft in the A/G HUD (CDIP, AUTO, DIRECT), and Ctrl + V /
  Alt + V (records 229 / 230) step its HUD RET ([f15i.md](f15i.md) §4.5 "A/G delivery modes").
  The F-15I's two engines (records 298–303, command 320: p1 0–3, 17 and 18 the switch, p2 -1 the next position;
  [f15i.md](f15i.md) §4.1): Ctrl + Shift + 1 / 2 the left / right throttle alone between OFF and IDLE (its finger
  lift; the throttle keys and axis move both levers together above IDLE), Ctrl + Alt + 3 / 4 the left / right throttle
  held apart at mid-range, pressed again at IDLE (the airstart, TO p. 3-14; the lever rejoins the throttle control
  once the control comes to it), Ctrl + Alt + 1 / 2 the L / R ENG MASTER switch. Its other engine and power switches
  (ENG CONTR, GEN, EMER GEN, EXT PWR and the seven GND PWR switches; command 320 p1 4–16) are click-only in the 3D
  cockpit.
  The F-15I's up-front controls take the ICP's records (command 250, [f15i.md](f15i.md) §4.5): Ctrl + 0–9 the digits,
  Alt + Backspace CLR, Alt + L MENU, Alt + Home DATA, Alt + Page Up MARK, Alt + [ / ] UHF 1 / UHF 2 (PB5 / PB6), Alt +
  = / - the left channel knob, and Alt + Return then a digit within 2 s the option button of that number (0 is PB10):
  Alt + [ then Alt + Return, Ctrl + 2 turns UHF 1's ADF on or off ([f15i.md](f15i.md) §4.4).
  The rest of the UFC has the F-15I's keys: record 174 (command 254), Alt + U, and record 282 (command 254 p1 -1),
  Shift + Alt + U, turn UHF 2's channel knob up / down; record 191, Alt + K, is I/P and record 18, A, the A/P key;
  records 283–287 (command 250) are SHF (Shift + Alt + S), the point (Shift + Alt + .), EMIS LMT (Shift + Alt + E)
  and GREC C/M of UHF 1 / UHF 2 (Shift + Alt + [ / ]). Records 280 / 281 (command 306 p1 0 / 1), Ctrl + Shift + [ /
  ], are the throttle's microphone switch forward / aft: UHF 1 / UHF 2 transmits, and the radio menu opens. Record
  288 (command 307), Ctrl + Alt + Q, is the intercom panel's voice warning silence, a minute
  ([f15i.md](f15i.md) §4.5, §6). Records 266–279 are empty slots. The VOL and BRT knobs are clicked in the 3D
  cockpit. Shift + N (record 255) flips its night-vision goggles too.
  The F-15C Baz's up-front control display ([f15baz.md](../modern-iaf/docs/research/f15baz.md) §11.4) takes the same
  records: the digits, CLR, MENU, DATA, MARK, SHF (its LNG key), UHF 1 / UHF 2 (that radio's page, or with a number typed
  its channel or frequency), the option buttons and the channel knobs. Its own keys (MSN, COM, ENT, the cursor, the minus,
  the tabs) and its radar, radio, IFF, TACAN and ILS panels are clicked; the radar, the master modes and the
  countermeasures keep the F-15I's keys.
  The F-15I's console switches used in flight (command 326, `terrain_view.gd JET_SWITCHES`, [f15i.md](f15i.md) §4.1)
  take Ctrl + Alt keys, records 306–318: F the fuel dump, C the CFT emergency transfer's next position, B / V the
  bingo index 100 lb up / down (the sim's one bingo setting, `Settings.bingo_lbs`, as the F-16's DED BINGO), K the
  anti-skid's next position, E the emergency brake / steering handle (pull / reset), G the arresting hook, P / R / Y
  the pitch, roll and yaw CAS (OFF / ON: ON is the RESET), O the oxygen regulator's 100 %, X its emergency lever's next position (EMERGENCY, NORMAL, TEST MASK; O and X work on the F-16s too), S the
  compass's PUSH TO SYNC (held). Shift + U (record 211, FUEL QTY SEL) turns its fuel quantity selector; Shift + M
  (record 224) on the ground is its nose gear steering button (the manoeuvring range, again: the normal one). The
  other F-15I console switches are start-up or rare ones and are clicked, as are its lights' knobs, the emergency vent
  handle and the canopy jettison handle. So are the F-16s' supply lever, AIR SOURCE, TEMP, DEFOG and CANOPY JETTISON and
  the F-35I's CABIN PRESSURE and DEFOG ([modern-iaf/docs/cockpit.md](../modern-iaf/docs/cockpit.md) §5.14). With the TSD commanded, or the HUD in an A/G master mode, the cursor keys move
  its designated ground point.
  The F-15C's CAS panel and gear panel take Ctrl + Shift keys, records 320–322 (command 326; no Ctrl + Alt letter is left): H ATT HOLD, L ALT HOLD
  and W the gear warning's tone silence (the F-15I's too). Records 323–326 are both
  F-15s' as well: Ctrl + Shift + Up / Down the trim switch's nose down / up (command 230 p2 -1 / 1, held; the F-16s and
  the F-35I take it too), Ctrl + Shift + E the seat's safety lever LOCKED / ARMED (command 326), and Ctrl + Shift + A,
  held, the standby attitude's knob pulled, which cages it.
  Ctrl + Alt + A (record 319, command 327) is MASTER CAUTION, held: the lamp goes out until the next caution, and on
  the F-15I a castle switch move (the DMS keys) while it is held moves the MPD / MPCD cautions to that display
  ([f15i.md](f15i.md) §4.2).
* **Modern IAF's four-ship orders** (the formations, rejoin, RTB, the split into pairs and the regroup, engage my
  target, sort, weapons free, cover me, low level and back to altitude: `IafAi.command` / `IafAi.split` /
  `IafAi.engage` / `IafAi.attack` / `IafAi.sort` / `IafAi.weapons_free`, [ai.md](ai.md) §8.8–§8.11, §20): the radio
  menu's flight pages carry them (record 47, modern-iaf/docs/ai-plan.md F5, F12, F15, K17); with a tanker on the
  flight also "Refuel" (ai.md §25), and the first page a Tanker line whose one call is "Request refuelling"
  (modern-iaf/docs/research/air-refuelling.md §8.3). Five have keys (command
  108, `radio.gd FLIGHT_KEYS`): record 99 (Alt + E, "Wingman: attack my target") engage my target to Kidon 1-2, record
  98 (Alt + W) sort, record 101 (Alt + P) cover me to Kidon 1-2, and Modern IAF's own record 256 (`Alt + \`, p1 7)
  weapons free to the flight round the SPI and record 257 (`Ctrl + \`, p1 8) the flight low level (300 ft) or back to
  altitude, in turn.
  Without an IafAi flight records 98, 99 and 101 reach the wingman's brain as in the 1998 game. Engage my target with
  no aircraft locked attacks the player's ground target. The AI jets' reactions to locks, launches, attackers and
  AWACS calls need no input. The AWACS's requests (picture, bogey dope, declare, the vectors) are the radio menu's
  third page, no key of their own (docs/ai.md §24.5).
* Joystick buttons, axes and the hat: §5.
* **Rebinds**: `Settings.key_bindings` = {record: [key, button]} for the records that differ from the default.
  They are saved in the `[keys]` section of `user://settings.cfg` as `r<index> = [key, button]`. A config without
  that section loads the defaults.

## 3. Full original key list

How to read the table:
* "Listed" = shown on the Controls page (92 of 117).
* Our Extras option **"All keys on the Keyboard page"** (`show_all_keys`, off = the original list) adds every
  unlisted record that has a label (115 of 117), in table order, so the player can rebind them. These are the
  stick, rudder, RPM ± 5, view / EO pans, the cheats and screen capture. The two unlabelled records 115 / 116 stay
  hidden. Example use: the numpad rudder on a keyboard without a numpad. The port stores them in `[keys]` like the
  others, and the flight looks up every key through the table. Rebinding a cheat only stores its key (the cheats
  are not built).
* "iaf-reborn" = what the command does here. "—" = not implemented yet: the port ignores the key unless one of
  our own keys (§2) is on it.
* Command ids are the original's `WM 0x532` wParam; p1 / p2 are as stored.

| # | Function (keys.trx) | Default key | Joy | Press (id, p1, p2) | Release | Listed | iaf-reborn |
|---|---|---|---|---|---|---|---|
| 0 | TSD and cockpit toggle | Esc |  | (122, 0, 0) |  | yes | unpause / close the menu / FlyTSD and back (views.md §1) |
| 1 | Quit mission | Ctrl + Q |  | (134, 3, 0) |  | yes | quit-mission box (msg 8); in Modern IAF the pause menu |
| 2 | Pause mission | Ctrl + P |  | (132, 0, 0) |  | yes | pause (views.md §1) |
| 3 | On-The-Fly menu | Ctrl + O |  | (133, 0, 0) |  | yes | On-The-Fly menu (views.md §1); in Modern IAF an empty slot (its pause menu on Esc) |
| 4 | Mute sound toggle | Ctrl + M |  | (135, 0, 0) |  | yes | Mute on / off |
| 5 | Time compress toggle x2 x4 x1 | C |  | (119, 0, 0) |  | yes | time rate 1 → 2 → 4 → 1 (views.md §2) |
| 6 | Normal time | Ctrl + C |  | (120, 0, 0) |  | yes | time rate 1 |
| 7 | Idle thrust | 1 |  | (9, 0, 0) |  | yes | throttle = p1 · 0.01 |
| 8 | 65% thrust | 2 |  | (9, 10, 0) |  | yes | throttle = p1 · 0.01 |
| 9 | 70% thrust | 3 |  | (9, 19, 0) |  | yes | throttle = p1 · 0.01 |
| 10 | 80% thrust | 4 |  | (9, 38, 0) |  | yes | throttle = p1 · 0.01 |
| 11 | 90% thrust | 5 |  | (9, 56, 0) |  | yes | throttle = p1 · 0.01 |
| 12 | Military thrust | 6 |  | (9, 74, 0) |  | yes | throttle = p1 · 0.01 |
| 13 | 100 + AB1 | 7 |  | (9, 78, 0) |  | yes | throttle = p1 · 0.01 |
| 14 | 100 + AB2 | 8 |  | (9, 100, 0) |  | yes | throttle = p1 · 0.01 |
| 15 | RPM - 5 | 9 |  | (6, 0, 0) |  | no | throttle −0.0925 |
| 16 | RPM + 5 | 0 |  | (5, 0, 0) |  | no | throttle +0.0925 |
| 17 | Eject (x3) | E |  | (18, 0, 0) |  | yes | eject |
| 18 | Autopilot level/navigation/off | A |  | (16, 0, 0) |  | yes | autopilot off → level → NAV → off (docs/autopilot.md); in NAV the throttle keys are dropped |
| 19 | Flaps up/down | F |  | (12, 0, 0) |  | yes | flaps |
| 20 | Landing gear up/down | G |  | (14, 0, 0) |  | yes | gear |
| 21 | Fire extinguisher | X |  | (73, 0, 0) |  | yes | fire extinguisher: one charge, puts out an engine fire (damage.md §5.3) |
| 22 | Brakes in/out | B |  | (17, 0, 0) |  | yes | brakes |
| 23 | Landing parachute | Shift + B |  | (19, 0, 0) |  | yes | drag chute: armed in the air, deployed on the ground / at touchdown, again = jettison (visual only in the original; with Flight data = Real it brakes, docs/real-aircraft.md §2.2) |
| 24 | Pitch up | Up |  | (3, 0, 100) | (3, 0, 0) | no | stick pitch (held) |
| 25 | Pitch down | Down |  | (3, 0, -100) | (3, 0, 0) | no | stick pitch (held) |
| 26 | Roll left | Left |  | (2, -100, 0) | (2, 0, 0) | no | stick roll (held) |
| 27 | Roll right | Right |  | (2, 100, 0) | (2, 0, 0) | no | stick roll (held) |
| 28 | Snap view 135 left | Numpad 1 |  | (22, 225, 1) | (22, -1, -1) | yes | snap view while held (views.md §4) |
| 29 | Snap view back | Numpad 2 |  | (22, 180, 2) | (22, -1, -2) | yes | snap view while held (views.md §4) |
| 30 | Snap view 135 right | Numpad 3 |  | (22, 135, 3) | (22, -1, -3) | yes | snap view while held (views.md §4) |
| 31 | Snap view 90 left | Numpad 4 |  | (22, 270, 4) | (22, -1, -4) | yes | snap view while held (views.md §4) |
| 32 | Straight ahead view | Numpad 5 |  | (28, 1, 0) |  | yes | cockpit ↔ HUD only |
| 33 | Snap view 90 right | Numpad 6 |  | (22, 90, 6) | (22, -1, -6) | yes | snap view while held (views.md §4) |
| 34 | Snap view 45 left | Numpad 7 |  | (22, 315, 7) | (22, -1, -7) | yes | snap view while held (views.md §4) |
| 35 | Snap view up 30 | Numpad 8 |  | (22, 0, 8) | (22, -1, -8) | yes | snap view while held (views.md §4) |
| 36 | Snap view 45 right | Numpad 9 |  | (22, 45, 9) | (22, -1, -9) | yes | snap view while held (views.md §4) |
| 37 | Rudder left | Numpad 0 |  | (10, -100, 0) | (10, 0, 0) | no | rudder (held) |
| 38 | Rudder right | Decimal |  | (10, 100, 0) | (10, 0, 0) | no | rudder (held) |
| 39 | Next waypoint | W |  | (101, 0, 0) |  | yes | next waypoint (NAV re-targets it) |
| 40 | Previous waypoint | Shift + W |  | (102, 0, 0) |  | yes | previous waypoint (NAV re-targets it) |
| 41 | FLIR on/off | I |  | (90, 6, 0) |  | yes | MFD: FLIR page + FLIR on, with a FLIR pod (not a toggle; mfd.md) |
| 42 | Damage report | D |  | (90, 4, 0) |  | yes | MFD: damage |
| 43 | ECM Jammer on/off | J |  | (70, 0, 0) |  | yes | ECM on / off, light 6 (weapons.md §10). Modern IAF: the jet's jammer from its definition (the Sufa's, the Adir's) holds the enemy radars to its burn-through, the threat display's chevrons; no break-lock of the missiles in flight (ai.md §15.6); the Barak lights the lamp only |
| 44 | Laser on/off | L |  | (106, 0, 0) |  | yes | laser flag (FLIR pod only); with it on the laser bombs fly to the FLIR camera's centre point (weapons.md §9.8) |
| 45 | NAV mode on | N |  | (98, 0, 0) |  | yes | master mode NAV (weapons.md §4) |
| 46 | Change HUD color | H |  | (123, 0, 0) |  | yes | HUD colour |
| 47 | Contact tower | Ctrl + T |  | (107, 0, 0) |  | yes | the tower: in the air near an Israeli base "proceed to runway" and the landing calls; near no tower / an Arab base a radio click; on the ground nothing (the tower talks by itself; docs/radio.md §2). Modern IAF ("Call the tower"): the radio menu, the tower's calls (on the ground the start-up to the take-off, in the air the landing and the overhead pattern's calls; modern-iaf/docs/training.md §8) and in a four-ship the wingmen's pages: the flight, the element, each wingman; formation (its Spacing page: close up, spread out, [ai.md](ai.md) §8.7), rejoin, split, engage my target (an aircraft locked: the engage; else the ground attack, [ai.md](ai.md) §8.10), sort, weapons free ([ai.md](ai.md) §8.11), cover me, RTB, check in, ops check; the number keys pick (a page of more than nine: its first eight and 9 More, the rest), 0 back, a click picks too (modern-iaf/docs/ai-plan.md F5, F15) |
| 48 | Pan EO weapon/FLIR up | Ctrl + Up |  | (140, 0, 100) | (140, 0, 0) | no | EO camera slew / lock on release (mfd.md) |
| 49 | Pan EO weapon/FLIR left | Ctrl + Left |  | (139, -100, 0) | (139, 0, 0) | no | EO camera slew / lock on release (mfd.md) |
| 50 | Pan EO weapon/FLIR right | Ctrl + Right |  | (139, 100, 0) | (139, 0, 0) | no | EO camera slew / lock on release (mfd.md) |
| 51 | Pan EO weapon/FLIR down | Ctrl + Down |  | (140, 0, -100) | (140, 0, 0) | no | EO camera slew / lock on release (mfd.md) |
| 52 | Full screen weapon MFD | Z |  | (31, 0, 0) |  | yes | full-screen weapon MFD on / off (mfd.md §3) |
| 53 | Activate TSD on MFD | T |  | (90, 3, 0) |  | yes | MFD: TSD |
| 54 | Master modes | M |  | (99, 0, 0) |  | yes | master mode cycle NAV / AA / AG + button click |
| 55 | Deselect target | Backspace |  | (49, 0, 0) |  | yes | radar: drop the lock (radar.md) |
| 56 | Radar modes | Q |  | (36, 0, 0) |  | yes | radar mode cycle |
| 57 | Radar on/AA/AG | R |  | (43, 0, 0) |  | yes | radar A-A / A-G |
| 58 | Select next target | Return | Button 3 | (38, 0, 0) |  | yes | radar: next target (radar.md) |
| 59 | Select previous target | Shift + Return |  | (39, 0, 0) |  | yes | radar: previous target (radar.md) |
| 60 | Radar standby | S |  | (44, 0, 0) |  | yes | radar standby |
| 61 | Boresight mode on | \ |  | (45, 0, 0) | (46, 0, 0) | yes | radar boresight while held (radar.md) |
| 62 | Increase radar range | . |  | (33, 0, 0) |  | yes | radar range + |
| 63 | Decrease radar range | , |  | (34, 0, 0) |  | yes | radar range − |
| 64 | Fire gun | Tab | Button 1 | (66, 0, 0) | (67, 0, 0) | yes | gun: fire while held (gear down only with Safety off) |
| 65 | Select next AG weapon | [ |  | (60, 0, 0) |  | yes | next AG store |
| 66 | Select next AA weapon | ] |  | (62, 0, 0) |  | yes | next AA store |
| 67 | Back toggle AG weapons | Shift + [ |  | (60, 0, 0) |  | yes | next AG store (the same event: forward, as the original) |
| 68 | Back toggle AA weapons | Shift + ] |  | (62, 0, 0) |  | yes | next AA store (the same event) |
| 69 | Fire selected weapon | Space | Button 2 | (64, 0, 0) | (65, 0, 0) | yes | release the selected store (gun, IR / radar missiles, HARM, TV weapons, bombs, rockets; HUD mode 1..8; weapons.md) |
| 70 | Chaff | Insert |  | (68, 0, 0) |  | yes | chaff (weapons.md §10) |
| 71 | Flare | Delete | Button 4 | (69, 0, 0) |  | yes | flare (weapons.md §10) |
| 72 | Jettison fuel tanks/bombs | Shift + C |  | (72, 0, 0) |  | yes | jettison the tanks (1st press), then the bombs (2nd) |
| 73 | Cockpit/HUD view | F1 |  | (28, 1, 0) |  | yes | cockpit ↔ HUD only (views.md §4) |
| 74 | Back view | F2 |  | (22, 180, 0) | (22, -1, 0) | yes | back view while held |
| 75 | Padlock view | F3 |  | (28, 22, 0) |  | yes | padlock (radar target) |
| 76 | Visual lock on target close | Shift + F3 |  | (103, 0, 0) |  | yes | padlock the object nearest the screen centre |
| 77 | Radar target view | F4 |  | (28, 9, 0) |  | yes | radar-target view |
| 78 | Threat view | F5 |  | (28, 23, 0) |  | yes | threat view (the RWR's nearest emitter; views.md §4) |
| 79 | Player-wingman view | F6 |  | (28, 24, 0) |  | yes | player-wingman view |
| 80 | Player to target view | F7 |  | (28, 25, 0) |  | yes | player-to-target view |
| 81 | Target-player view | F8 |  | (28, 26, 0) |  | yes | target-player view |
| 82 | Fly-by view | F9 |  | (28, 19, 0) |  | yes | fly-by view |
| 83 | Chase view | F10 |  | (28, 6, 0) |  | yes | chase view |
| 84 | Weapon view | F11 |  | (28, 27, 0) |  | yes | weapon view (homing missiles, falling bombs; views.md §4.4) |
| 85 | I-mode | F12 |  | (124, 0, 0) |  | yes | I-mode on / off (docs/cockpit.md "I-mode") |
| 86 | Pan up | Shift + Numpad 8 |  | (26, 1, 0) | (26, 0, 0) | yes | cockpit free look / orbit turn |
| 87 | Pan down | Shift + Numpad 2 |  | (27, -1, 0) | (27, 0, 0) | yes | cockpit free look / orbit turn |
| 88 | Pan left | Shift + Numpad 4 |  | (24, -1, 0) | (24, 0, 0) | yes | cockpit free look / orbit turn |
| 89 | Pan right | Shift + Numpad 6 |  | (23, 1, 0) | (23, 0, 0) | yes | cockpit free look / orbit turn |
| 90 | Pan up | Shift + Up |  | (26, 1, 0) | (26, 0, 0) | no | cockpit free look / orbit turn |
| 91 | Pan down | Shift + Down |  | (27, -1, 0) | (27, 0, 0) | no | cockpit free look / orbit turn |
| 92 | Pan left | Shift + Right |  | (23, 1, 0) | (23, 0, 0) | no | cockpit free look / orbit turn |
| 93 | Pan right | Shift + Left |  | (24, -1, 0) | (24, 0, 0) | no | cockpit free look / orbit turn |
| 94 | Zoom out | Numpad - |  | (21, -1, 0) | (21, 0, 0) | yes | orbit distance (external); cockpit art zoom, one step (ours); the release zooms the EO camera |
| 95 | Zoom in | Numpad + |  | (20, -1, 0) | (20, 0, 0) | yes | orbit distance (external); cockpit art zoom, one step (ours); the release zooms the EO camera |
| 96 | Zoom out | - |  | (21, -1, 0) | (21, 0, 0) | yes | orbit distance (external); cockpit art zoom, one step (ours); the release zooms the EO camera |
| 97 | Zoom in | = |  | (20, -1, 0) | (20, 0, 0) | yes | orbit distance (external); cockpit art zoom, one step (ours); the release zooms the EO camera |
| 98 | Engage other target | Alt + W |  | (108, 4, 0) |  | yes | wingman command 4 → the wingman's brain, negative reply if it cannot (docs/radio.md §3). Modern IAF ("Flight: sort"): the four-ship's sort ([ai.md](ai.md) §8.11) |
| 99 | Engage my target | Alt + E |  | (108, 3, 0) |  | yes | wingman command 3 → the wingman's brain, negative reply if it cannot (docs/radio.md §3). Modern IAF ("Wingman: attack my target"): the radio menu's engage my target to Kidon 1-2 (an aircraft locked: the engage; else the ground attack on the player's ground target, [ai.md](ai.md) §8.10) |
| 100 | Tactical formation | Alt + T |  | (108, 5, 0) |  | yes | wingman command 5 → the wingman's brain, negative reply if it cannot (docs/radio.md §3) |
| 101 | Protect me | Alt + P |  | (108, 1, 0) |  | yes | wingman command 1 → the wingman's brain, negative reply if it cannot (docs/radio.md §3). Modern IAF ("Wingman: cover me"): cover me to Kidon 1-2, which then fights a bandit that attacks the lead ([ai.md](ai.md) §8.9) |
| 102 | Close formation | Alt + C |  | (108, 6, 0) |  | yes | wingman command 6 → the wingman's brain, negative reply if it cannot (docs/radio.md §3) |
| 103 | Go home | Alt + B |  | (108, 2, 0) |  | yes | wingman command 2 → the wingman's brain, negative reply if it cannot (docs/radio.md §3) |
| 104 | Chat: Compose message to all players | ~ |  | (137, 0, 0) |  | yes | — |
| 105 | Chat: Compose message to friends | Alt + ~ |  | (137, 1, 0) |  | yes | — |
| 106 | Chat: Compose message to foes | Shift + ~ |  | (137, 2, 0) |  | yes | — |
| 107 | Chat: Compose message to last target | Ctrl + ~ |  | (137, 3, 0) |  | yes | — |
| 108 | Cheat: reload weapons | Ctrl + W |  | (110, 26, 0) |  | no | — |
| 109 | Cheat: dump flight model data | Shift + D |  | (110, 28, 0) |  | no | — |
| 110 | Cheat: stop dump flight model data | Ctrl + Return |  | (51, 0, 0) |  | no | HARM / Shrike: the next target (controller case 0x33; `player_weapons.gd` `harm_next`) |
| 111 | Cheat: explosion effect | Shift + S |  | (110, 27, 0) |  | no | — |
| 112 | Cheat: flight model hover | Shift + R |  | (110, 4, 0) |  | no | — |
| 113 | Cheat: toggle target cheat view | U |  | (90, 7, 0) |  | no | — |
| 114 | Capture screen image | Shift + T |  | (110, 25, 0) |  | no | — |
| 115 |  | Shift + F |  | (110, 12, 0) |  | no | — |
| 116 |  | SysRQ |  | (136, 0, 0) |  | no | screen capture: a PNG in the screenshots folder (deviations.md) |

Notes on the list:
* **Throttle presets** (records 7–14) send command 9 with p1 = 0, 10, 19, 38, 56, 74, 78, 100; the controller sets
  throttle = p1 · 0.01 (docs/flight-model.md §8).
* **Snap views** (28–36) send command 22 with (angle, n) and release with (22, −1, −n). The padlock / external
  views (73–84) are command 28 with the view id.
* **View pan** (86–93): Shift + Numpad 8/2/4/6 (listed) and Shift + arrows (unlisted).
* **Wingman commands** (98–103) use Alt (command 108, p1 = the command; docs/radio.md §3). The chat keys
  (104–107) use `~` with modifiers.
* **Cheats and capture** (108–116) are unlisted (§4).

## 4. Unlabelled and cheat commands

Traced in v1.1 (objdump; v1.0 has the same handlers).

Key facts:
* **The keys.trx labels of 108–114 do not match what the exe does.** The strings the handlers print are the
  reliable names.
* Records 115 / 116 are hidden and unlabelled, and they work.
* There is **no debug flag or build switch**: every handler below is live in the retail exe.

**Common path.**
* The dispatcher (`FUN_004e0b80`) ignores the "shown" flag. A hidden record fires like any other (first matching
  key; in flight only, `this+0x10 ≥ 1`).
* Commands 0x6e (110), 0x33 (51) and 0x5a (90) go through `FUN_004cd3b0` to `FUN_004cd630`. `FUN_004cd3b0` queues
  them while the sim clock runs and drops them while the game is paused or in the menu.
* Case 0x6e → `FUN_004d19d0`, a switch on p1 (jump table 0x4d1a8c / bytes 0x4d1ab4):

| p1 | handler |
|---|---|
| 4, 12, 25, 27, 28 | `FUN_00450780(p)` on the player controller `DAT_00699308` |
| 26 | `FUN_0055fa00` (this = 0x8415a8) |
| 13 | `FUN_004d1ad0`; 19 → `FUN_004081a0` (empty); 20 / 21 → FM `+0xca8` = 1 / 0 (no key uses 13, 19–21) |

`FUN_00450780` (jump table 0x450a20 / bytes 0x450a38) acts only when all of these hold:
* `DAT_00699320` ≠ 0.
* The controller's unit is that unit (the four id words at `+0x30` +8..+0x14 match).
* The control mode (status `+0x14`) is 3 (the player flies).

"Local" below = `!netgame(DAT_0082f398) || unit local`. Messages go to the console line (`FUN_0044a060`).

| # | key | keys.trx label | what it really does | gate in retail v1.1 |
|---|---|---|---|---|
| 108 | Ctrl+W | Cheat: reload weapons | Re-reads the weapon-motion table: clears the `0x8415a8` map (`FUN_0055fba0`) and re-parses `<[Weapons] weaponsPath of iaf.ibx = WeaponsMotion>\Weapons.ibx` (`FUN_0055f420`, `WEAPON_%03d` sections). A developer hot-reload; with the shipped file it changes nothing. No message. | **Live**, SP and MP. Built as a no-op (`terrain_view.gd` `_cheat`). |
| 109 | Shift+D | Cheat: dump flight model data | Toggles `DAT_0062f064` (starts 1): "Cheat: Text messages on" / "Cheat: Text messages off". Off = every console message skipped (`FUN_0044a060` tests it; the 3 s ticker does not), so "off" is printed before the switch and "on" after. | **Live**; only when local. Built (`terrain_view.gd` `text_messages`). |
| 110 | Ctrl+Return | Cheat: stop dump flight model data | Controller case 0x33: only in HUD mode 8 (`ctl+0x5c`, set by `FUN_00449810` for master mode 4 with the HARM, weapon 0x24e): if the object from `ctl+0x44c` vfunc +0x20 has `+0x348` > 1, calls `ctl+0x44c` vfunc +0x2c(1): the HARM sensor (ctl+0x44c, vtable 0x601190; +0x2c = `FUN_0045b930` → `FUN_004aefd0(1)`) steps to its **next target** (docs/mfd.md "HARM (10)"). Command 0x34 (no key) calls +0x2c(0), the previous. | **Live**. Built (`player_weapons.gd` `harm_next`). |
| 111 | Shift+S | Cheat: explosion effect | Toggles `ctl+0x970`, the weapons-safety override: "Safety Off" / "Safety On" (v1.1 texts from `[DamageLocalization] SafetyOff / SafetyOn`, defaults as shown). While `ind[9]` ≠ 0 (gear handle down) "Fire gun" (0x42) and "Fire selected weapon" (0x40) are refused unless it is set. The shipped iaf.ibx has no `[DamageLocalization]`, so the defaults show. | **Live**; the toggle always, the message only when local. Built (`player_weapons.gd` `safety_off`). |
| 112 | Shift+R | Cheat: flight model hover | Prints "Cheat: Reload Weapons" after `FUN_00456ce0` on the stores (`ctl+0xf0`): every station back to its initial count (`FUN_0053bed0`), weight and drag again (`FUN_00454010`), state 5; skipped after a jettison (`+0xb8` tanks / `+0xbc` bombs, weapons.md §9.5–9.6), the message shows anyway. | **Single player only** (`[DAT_00699350+4]` = 0), and only with the gear handle up (`ind[9]` = 0), the speed brakes out (`ind[5]`, LIGHT005), the radar in STBY (`ctl+0xb4` = 1) and HUD mode 4 (AG gun, `ctl+0x5c`). Built (`player_weapons.gd` `cheat_reload`). |
| 113 | U | Cheat: toggle target cheat view | Command 0x5a(7) = SET_MFD_SCREEN(7): puts the RWR page on an MFD (the same event as T / I / D; ignored if it already shows). Not a cheat. | **Live**. Built (`terrain_view.gd` event 90). |
| 114 | Shift+T | Capture screen image | p1 25 → `FUN_004081a0`, which is a bare `ret` (v1.0 `FUN_004d5560` is empty too): **does nothing**. | Dead (the handler was compiled out). |
| 115 | Shift+F | (none) | **"Cheat: Refuel internal tank"** (`FUN_0044e250`): if the unit's FM vfunc +0x6c = 0x1e (controlled aircraft) and `FUN_0045ee10(unit, now)` = 0 (the release permission fails: a negative load factor or more than 90° of roll, weapons.md §9.2; so the refuel works only inverted or pushing), and fuel (`veh+0x568`+0x1c) < internal capacity (FM `+0xc4c`→`+0xc0`) × 2.2046 (kg→lb, 0x600b28), sends the unit motion input 0x18 with value = capacity (refill). The message shows even when already full. | **Live**, SP and MP (no local test). Built (`terrain_view.gd` `_cheat_refuel`). |
| 116 | SysRQ | (none) | **The real screen capture**: command 0x88, handled by the flight window (`FUN_004dc280` → `FUN_004dc8d0`). GetDC on the primary / back surface, DIB of its bitmap + palette, written with `OpenFile(OF_CREATE)` to **`IafJets%03d.bmp`** in the working directory; the counter `DAT_008338d8` starts at 0 each run, so old captures are overwritten. No message. | **Live**, SP and MP. Built (`terrain_view.gd` `screenshot`): a PNG `IafJets-<date>_<time>.png` in the user folder's `screenshots` (docs/deviations.md). |

So the retail cheats are:
* refuel (Shift+F);
* stores reload (Shift+R, SP only);
* weapons safety off (Shift+S);
* text messages on/off (Shift+D);
* the SysRQ screenshot.

Ctrl+W re-reads weapons.ibx, Ctrl+Return is a HARM-mode function (HARM: the anti-radiation missile) and U shows the
RWR page. The retail exe has none of the labels' "flight model dump / hover", "explosion effect" or "target cheat
view" functions.

## 5. Joystick (DirectInput)

The original supports one DirectInput joystick. `FUN_004df560` polls it every idle frame (in the menus too), called
from the app's idle handler `FUN_004e1df0`. All joystick code is in these functions. Addresses are v1.1 (v1.0 has
the same code).

### 5.1 The original

* **Setup** (`FUN_004df3c0`, at startup only):
  1. `DirectInputCreateA` (version 0x500), then the keyboard.
  2. `EnumDevices(DIDEVTYPE_JOYSTICK, FUN_004e0f90, attached only)` (`FUN_004e01b0`).
  3. The callback keeps the **first joystick it can open**: it returns DIENUM_STOP after it and CONTINUE on a
     failure. It sets `c_dfDIJoystick2` (`0x57c690`, `DIJOYSTATE2`), cooperative level 5 (exclusive |
     foreground) and buffer size 1024.
  4. It sets `this+0x18 = 1` (a stick).

  The device list is fixed at startup: a device plugged in later stays unseen, and a lost one only logs errors.
* **Axes** (`FUN_004e0f90` @4e10fb..4e1352; it reads DIPROP_RANGE with GetProperty and sets DIPROP_DEADZONE):

  | role | DirectInput axis | range kept at | dead zone | "has the axis" flag |
  |---|---|---|---|---|
  | stick x | lX (ofs 0) | +0x154 / +0x164 | 2500 | (+0x18) |
  | stick y | lY (ofs 4) | +0x158 / +0x168 | 2500 | (+0x18) |
  | throttle | lZ (ofs 8) | +0x15c / +0x16c | none | +0x1c when lZ has a range |
  | rudder | **range and dead zone of slider 0 (ofs 0x18), else lRz (0x14)** | +0x160 / +0x170 | 2500 | +0x20 when either exists |

  The poller always **reads lRz** for the rudder. So a stick with a slider and no Rz axis reads 0 there (full
  left rudder with the PEDALS choice). This is an original quirk, kept in spirit (§5.2: Godot cannot tell axes
  apart anyway). DIPROP_DEADZONE 2500 means DirectInput reports the centre within 25 % of the half range and
  scales the rest over the full range. This is DirectInput's behaviour, outside the exe (UNCERTAIN detail of the
  scaling).
* **Calibration**: the exe has no calibration, curves or centring of its own. The ranges are DirectInput's
  (Windows' joystick calibration). "Calibrate joystick" (msg 23) is in msgs.trx, but nothing shows it
  (docs/front-end.md §16). The formulas ignore the range minimum (`MulDiv(v, ±scale, max − min)`), so they assume
  DirectInput's default 0..65535.
* **The poller** (`FUN_004df560`, only while acquired, `this+0xc`):
  1. It reads the keyboard state and buffered keys.
  2. It calls `Poll` + `GetDeviceState` on the joystick (0x110 bytes).
  3. It sends each value below **only when its integer value changed** (`WM 0x532`, the key table's message):

  | when | value | event |
  |---|---|---|
  | `+0x24` (FLIGHT CONTROLS joystick) | x = `MulDiv(lX, 200, range) − 100` (log "X_AXIS : movement") | GEV 1 (x, last y) |
  | `+0x24` | y = `MulDiv(lY, −200, range) + 100` (pushed = +100) | GEV 1 (last x, y) |
  | `+0x28` (THROTTLE joystick) | t = `MulDiv(lZ, −100, range) + 100` (lever forward = 100) | GEV 9 (t, ·) |
  | `+0x2c` (RUDDER pedals) | r = `MulDiv(lRz, 200, range) − 100` ("Z_AXIS : rotation") | GEV 10 (r, ·) |
  | `+0x24` and POV 0 changed | see below | GEV 22 |

  GEV 1 / 9 / 10 are the same events as the stick, throttle-preset and rudder keys (docs/flight-model.md §8).
  So the axes drive these exactly like the keys, linear, with no curve:
  * `S+0x2e4 / 0x2e8` (stick, `−y·0.01`, `x·0.01`);
  * the throttle (`t·0.01`, with the AB delay of motion 2);
  * the rudder (`r·0.01`).

  The keyboard's pitch / roll rewrite is skipped (the joystick sends GEV 1 itself). The autopilot's ±51 rule
  (case 1 / 0xa) and the NAV throttle drop (case 9) apply as to the keys. The stored values (+0x144 x, +0x148 y,
  +0x14c throttle, +0x150 rudder) live as long as the program. So a lever that has not moved since the last
  flight sends nothing at the next start.
* **POV hat** (point-of-view hat; rgdwPOV[0], `DAT_0064ace0`, compared with the last value `DAT_0064acdc`, both
  0xffff at start). Each hat value sends (p1, p2):
  0 → (0, 8), 4500 → (45, 9), 9000 → (90, 6), 13500 → (135, 3), 18000 → (180, 2), 22500 → (225, 1),
  27000 → (270, 4), 31500 → (315, 7), 0xffff → (−1, 5). Other values send nothing.
  * Before each new value, the poller sends the previous one's release (−1, −digit) (`DAT_008338e0 / e4`;
    `DAT_008338ec` = something was sent).
  * These are the numpad snap-view keys' own (p1, p2) (records 28–36). So the hat **is** the snap views, and it
    turns the orbit in the external views (docs/views.md §4.2).
* **Buttons** (buffered data, offsets 0x30..0xaf = buttons 0..127, merged with the key events by sequence number):
  * A press (data & 0x80) goes into the held list, and `FUN_004e0dc0(data, button)` runs.
  * A release runs it only if that button is in the held list, and removes it.
  * An event equal to a held one is skipped.
  * `FUN_004e0dc0` posts msg 0x555 (the Keyboard page's capture, `FUN_00511fb0`, docs/front-end.md §12.7). Then it
    sends the press / release command of the **first record whose +0x1c is that button**, as stored. Buttons skip
    the drops, the "not in flight" gate and the roll / pitch rewrite. So a button on Roll / Pitch sends GEV 2 / 3,
    which the controller `FUN_0044a240` has no case for: nothing happens. A button on Rudder sends GEV 10, which
    works.
* **Key drops** while an axis is in use: §2.
* **Flush** (`FUN_004e0a60(1)`: pause, On-The-Fly menu, losing focus): every held key and button sends its
  release, then GEV 22 (−1, −5). The last POV becomes 0xffff, so a held hat direction is sent again.
* **Getters**:
  * `FUN_004e0f00 / 0f20` = stick x / y while used (else 0).
  * `FUN_004e0f40` = throttle (0..100) while used (else −1).
  * `FUN_005a29d0` (autopilot leaving NAV) posts motion 2 with `throttle · 0.01`, or 0.74 without an axis
    (docs/autopilot.md).
  * `FUN_005a28c0` (taking over a jet, from `4a8e70` / `4a9100`) also posts the stick at (x · −0.01, y · 0.01).
    Ported with Fly (docs/views.md §1): the stick and throttle stay the player's (`terrain_view.gd` `_take_over`).
* **menu/joy/*.joy** button presets (`FUN_004e1590`). The callback calls it with the device's product name
  (`DIDEVICEINSTANCE.tszProductName`).
  1. It reads each `<install>\Joy\*.JOY` in directory order. Line 1 is a name.
  2. If the name is **contained in** the product name (`strstr`), it sets the **default** table's button column
     (`0x64c3e4`, stride 36) to −1 for all 117 records.
  3. Then line k (k = 0 for the line after the name) = n puts button k on record n − 1 (n in 1..117; 0 or junk =
     no record).
  4. The first matching file wins.

  Shipped files: CH F-16 Combat Stick, CH ForceFx, SideWinder Force Feedback Pro, SideWinder Precision Pro,
  Logitech WingMan Extreme. The working table comes from prefs.dat when that file exists. So a .joy file changes
  the buttons only on a first run and through DEFAULT on the Keyboard page.
* **Force feedback** (`+0x30`, `iaforce.ifr`, the SideWinder FF check): not ported (no hardware; docs/status.md).

### 5.2 iaf-reborn

* **The poller** is `shared/controls/joystick.gd` (autoload `Joystick`). It uses **Godot's joypad API** (SDL3 since
  Godot 4.5; SDL: Simple DirectMedia Layer).
  * Device: the **first connected joypad** (lowest id); one device only. Modern IAF can put a role's axis and buttons
    on a second device and gives a known stick its own defaults (`role_names`, `button_devices`; device maps,
    modern-iaf/docs/front-end.md §9.2–§9.3).
  * Hot-plug works: Godot reports it, the next poll uses the new device, and the last values are kept.
  * On macOS `./iafjets` sets `SDL_JOYSTICK_MFI=0`: SDL's GameController backend lists no stick that is not a
    gamepad (seen on the T.Flight Hotas X), while IOKit HID sees it. Run Godot by hand with the same variable.
  * When a device connects, the log prints its name, GUID (the device's unique id) and the axis numbers.
* **Axis mapping**: the Godot axis numbers are in `Settings.joy_axes` (settings.cfg `[devices] joy_axes`, default
  `[0, 1, 2, 3]`): 0 → lX (stick x), 1 → lY (stick y), 2 → lZ (throttle), 3 → lRz (rudder).
  * Godot gives −1..1. The port maps it to DirectInput's 0..65535 and runs the original formulas (MulDiv
    rounding).
  * Dead zone: 25 % on x, y and the rudder; none on the throttle. Ours "Soft centre" (below) makes it 5 %.
  * `Joystick.shaped(d, r)` is the one place a role's axis gets its invert and dead zone; the poller, the rocker and
    the Modern IAF Joystick screen's bars read it. Godot reads a stick or lever pushed forward as −1; the original's
    MulDiv turns that into y = +100 and throttle = 100. `SENSE` holds that sense per role and `role_value` applies it,
    so a bar fills the way the jet responds (the Mac finding of 2026-11-11: the sim's throttle bar was empty at full
    power).
  * Godot / SDL give the axes numbers only, no names. A stick that SDL knows as a gamepad uses the gamepad layout
    (2 = right stick x, 3 = right stick y). Other sticks use the device's own axis order. If the throttle or the
    rudder sit on other numbers, edit `joy_axes`.
* **"Has the axis"** (+0x1c / +0x20): Godot cannot report it, so a connected device counts as having all four axes.
* **Hat**: Godot reports it as the D-pad buttons 11–14 (up, down, left, right). Two at once = a diagonal.
  * Modern IAF reads the hat with the same code: its eight directions are the snap views there too.
  * On a stick SDL does not know as a gamepad, raw buttons 12–15 share those numbers. Seen on the T.Flight Hotas
    X: button 12 and POV up were the same event, and each fired the other's binding.
  * So an **unknown stick gets a mapping** at connect (`Joystick._connected`, `Input.add_joy_mapping`):
    * buttons 1–11 keep their numbers;
    * buttons 12–17 move to Godot 15–20 (misc1, paddles 1–4, touchpad);
    * the hat stays on 11–14;
    * axes 0–3 are unchanged; 4 / 5 become triggers (Godot 0..1, read back as −1..1, `Joystick.axis`).
  * Buttons from the 18th on are lost (Godot has 21 gamepad buttons).
  * `Joystick.physical_button` turns an event back into the stick's own number and drops the hat. D-pad 11–14 are
    the POV, as in DirectInput. The flight and the Keyboard page use it.
  * `tools/joyprobe/probe.gd` prints what Godot reports for a stick: name, GUID, known gamepad, each button index
    pressed and each axis' range (`REMAP=1` = with our mapping). Run: `godot --path tools/joyprobe -s probe.gd`.
  * `tools/joyprobe/measure.swift` (macOS only) measures the stick itself, in its own raw steps before Godot scales
    them: jitter and centre offset at rest, range, smallest step and a suggested dead zone per axis. It only listens.
    Run: `swift tools/joyprobe/measure.swift`.
* **Menus**: a joypad axis never moves the keyboard focus in a menu (front end, Preferences, the pause menu, the setup
  wizards, the mission editor; both projects). Godot's built-in `ui_*` actions carry the left stick (axes 0 / 1),
  so a flight stick resting off centre or a noisy one walked the focus from control to control. `Joystick._ready`
  removes every joypad-axis event from the `ui_*` actions. The keyboard, the D-pad / hat (a deliberate push: it
  moves the focus one step) and the gamepad buttons keep their `ui_*` events. Ours: the original's menus read no
  joystick.
* **Buttons**: an `InputEventJoypadButton` from the device goes to the flight scene
  (`terrain_view.gd _joy_button`).
  * It sends the press / release command of the first record with that button, as the original: no drops, Roll /
    Pitch do nothing, Rudder moves the rudder.
  * A release counts only after its press. Pause and the menu release the held buttons.
  * Godot button n = DirectInput button n ("Button n+1" on the Keyboard page).
* **Keyboard page**: with the list focused, a joystick button binds the selected function. If the button is
  taken, msg 37 asks; Yes clears it from the other function (−1). Buttons are stored with the keys
  (`[keys] r<i> = [key, button]`).
* **`menu/joy/*.joy`**: the port reads them when a device connects, in file-name order. It matches each against
  Godot's device name (SDL's name, which may differ from the DirectInput product name). A file changes the
  **defaults**. Our rebinds are stored as differences from the defaults, so un-rebound records follow the file.
* **Without a device** nothing changes: no event, no key dropped. The Devices page still stores its choices.
* **Not ported**: force feedback.
* **Ours: Devices page "Detent = MIL"** (under THROTTLE; off = the original's linear lever). It maps the lever so
  its detent gives military thrust (`Joystick.detent_map`):
  1. Put the lever in its detent and press "Set at lever". The port stores that raw value d (`Joystick.detent_choice`,
     which Modern IAF's Preferences → Devices "Afterburner detent" calls too).
  2. Lever t ≤ d → 74·t/d.
  3. d < t ≤ d + 3 → 74. A lever resting in its detent reads a point or two over, and 75 already lights AB 1.
     74 is dry military on both flight models (the 6-DoF's too, `tests/godot/test_detent.gd`).
  4. t > d + 3 → 78 + 22·(t − d − 3)/(100 − d − 3): AB 1 (the "7" key) to 100.
* **Ours: Devices page "Stick response"** (under FLIGHT CONTROLS; settings.cfg `[devices] stick_response`). It
  shapes the joystick only; the keys stay digital ±100.
  * **Linear** (the default) is the original: the 25 % dead zone, then linear to ±100.
  * **Soft centre** gives finer control near the centre (`Joystick.stick_curve`):
    1. Stick x and y and the rudder get a 5 % dead zone instead of 25 %. The rest is stretched over the full range,
       as DirectInput does.
    2. Stick x and y then go through an expo curve: out = 0.4·in + 0.6·in³. The rudder stays linear.
    3. Full deflection still gives ±100, the sign is kept and the curve is monotonic.
  * Effect: near the centre one point of stick travel moves the command by about a third of what Linear moves it past
    its dead zone. Stick x = 0.45 gives 21 instead of 27; full deflection is unchanged.
  * The smaller dead zone is part of Soft centre, not a separate choice: the curve's flat start does the dead zone's
    job (inferred). A worn stick that does not centre within 5 % drifts slightly; use Linear then.
  * Why: the flight model turns stick y into commanded g and stick x into a share of the maximum roll rate
    (docs/flight-model.md), so a small linear deflection already commands a lot (inferred).
* **Ours: Devices page "Throttle rocker"** (under RUDDER; settings.cfg `[devices] rocker_trim`). It gives a spring-
  centred 5th axis the roll trim (`Joystick.rocker`, `Aircraft::trim_roll`).
  * **Off** (the default) is the original: four axes. The original has no trim.
  * **Roll trim**: while the rocker is held, the trim moves at up to 0.1 stick per second at full rocker (2 s for
    the 0.2 stick a 2000 lb bomb on one wing needs). The rocker's response is squared: half rocker trims at a
    quarter of the rate, for fine balancing. Tried and dropped (2026-10-26): 0.2 stick per second, linear, too
    coarse to balance the jet; 0.04, steps too small. Released, the trim stays. A 10 % dead zone holds a wobbling rest.
    The trim stops at the jet's real trim authority where it is known: the F-16 and the F-16I at 22 % of the stick,
    the F-15 at 25 %; the other jets at full stick (flight-model.md §10 "Asymmetric stores").
  * The row shows only with a joystick that has a 5th axis. The count comes from the device's USB HID report
    descriptor (`IafHid.axis_count`, `iaf_formats::hid::input_axes`: the Generic Desktop X, Y, Z, Rx, Ry, Rz,
    Slider, Dial, Wheel and the Simulation rudder / throttle / accelerator / brake inputs). macOS lists the
    descriptor in the I/O Registry (`ioreg`), Linux in sysfs (`/sys/class/hidraw/*/device/report_descriptor`), so the
    device is never opened. Elsewhere the count is unknown and the row shows. The log prints the count when a
    joystick connects. The T.Flight Hotas X reports 5 (X, Y, Z, Rz, Slider).
  * The axis: Godot axis 4, or `joy_axes[4]` when settings.cfg gives a 5th number. On the T.Flight Hotas X, the mode
    button selects it: in 4-axis mode the stick twist and the rocker are both the rudder (axis 3); in 5-axis mode
    the twist stays the rudder and the rocker is axis 4. Its descriptor lists 5 axes in both modes.
  * When the rocker does not trim, check in this order: the log's `joystick:` line says 5 axes; the Devices row
    "Throttle rocker" is Roll trim (Off by default); the stick is in 5-axis mode; `REMAP=1 godot --path
    tools/joyprobe -s probe.gd` shows the rocker moving axis 4. The flight-info line (Ctrl + F12) shows "TRIM"
    while the trim is off centre.
  * The keys **Alt + Left / Right** trim the same way at the full rate, with or without a stick (§2 "Own keys").
    There is no reset, as in the real jets: trim until the jet flies hands-off.
  * While the autopilot flies, it ignores the trim (it holds the heavy wing itself, autopilot.md §2.5), and the
    rocker and keys don't move it, so nothing builds up unseen; the trim works again when it lets go.
  * Godot reads an axis as 0 until the device's first event for it, which our trigger mapping turns into −1, full
    left (seen on the Mac: the jet rolled from the start). So the rocker counts only once its reading has changed
    from the flight's first one. The trim itself starts at 0 each flight.
  * The trim shows on the flight-info line (Ctrl + F12) while it is off centre, e.g. "TRIM L 2.4%" (2.4 % of full
    stick, left wing down), and on the external model: the ailerons follow the roll command (stick + trim; flight
    state `roll_stick`).
  * The flight model adds the trim to the stick in the airborne roll command, `p_cmd = MaxRollRate · clamp(stick +
    trim, −1, 1)`, scaled by the stick's damage factor (flight-model.md §8). It holds a heavy wing with Better physics
    "Asymmetric stores". The trim starts at 0 each flight.
  * Events are still sent only when the value changes (whole numbers; Modern IAF's roll and pitch: below).
* **Ours, Modern IAF only: roll and pitch are not rounded** (`Joystick._stick_value`). The flight model gets stick x and
  y as they are after the invert, the dead zone and the curve, and an event goes out on every change. The 1998 game
  keeps the original's whole numbers.
  * Why: a 10-bit stick (the T.Flight Hotas X, 0..1023) has about 4 steps for each whole number with Linear, and
    about 12 near the centre with Soft centre.
  * Throttle, rudder and hat are the same in both games. The autopilot's ±51 rule reads the unrounded value:
    the stick takes over just past 51, where the 1998 game's whole numbers wait for 52 (at most 2 raw steps later on a
    10-bit stick).
  * On the 6-DoF flight model the first 5 to 7 % of the command moves nothing: the real F-16's control laws ignore
    that little stick force (`fcs.rs` `PITCH_GRADIENT`, `ROLL_GRADIENT`). The finer steps count from there on.
  * Tests: `modern-iaf/tests/test_joy_hotplug.gd` (unrounded), `tests/godot/test_joystick.gd` (whole numbers).
