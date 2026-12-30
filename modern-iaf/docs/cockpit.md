# Modern IAF cockpit

**Terms:** ADI = attitude director indicator (the attitude ball); GM = the radar's ground-map mode; HSD = the F-16's
horizontal situation display; MFD = multi-function display; ODbL = the Open Database Licence (OpenStreetMap's);
OSM = OpenStreetMap; PCD = the F-35I's panoramic cockpit display; RWR = radar warning receiver; TSD = tactical
situation display; "inferred" = our own reasoning; "open" = no source found.

The sim has only the 3D cockpit (plan.md "cockpits"). This page describes what its screens draw and the data they
draw from.

## 1. What each jet draws
| jet | 3D cockpit | HUD | head-down displays |
|---|---|---|---|
| F-16I Sufa (`f16i`) | the F-16's (FlightGear's Block 50/52 panel sheet) | the wide-angle HUD, the Real HUD symbology | both MFDs in the real formats, in colour; the RWR scope, EHSI, DED and fault list on their screens |
| F-16D Barak (`f16`) | the F-16's (the Block 40 panel sheet) | its own HUD: the F-16C/D's combiner, two slender grey posts joined by an arched bar, untinted ([avionics-plan.md](avionics-plan.md) B9), the Real HUD symbology in a field narrowed to it (§4) | both MFDs in the real formats, in colour (B2); the same small screens |
| F-35I Adir (`f35i`) | ours (`f35i.glb`) | the helmet display over the whole view | the panoramic display with its four portals and the standby display |
| F-15I Ra'am (`f15i`) | ours (`f15i.glb`, the front seat: the FO-3 panel and the consoles) in the FlightGear F-15's tub, seat and canopy made by setup (`cockpit_fg.glb`; [../../docs/f15i.md](../../docs/f15i.md) §4.1) | the F-15E's Real HUD on its combiner | two MPDs, the MPCD, the UFC's LCD and the engine monitor display with both engines' readouts |
| F-15C Baz (`f15c`) | ours (`f15c.glb`, the upgraded cockpit) in its own setup-made shell; [research/f15baz.md](research/f15baz.md) §3.3 | the F-15I's symbols on the F-15A's two-pane combiner | the up-front display, the radar scope, the round warning scope and one MFD, with the F-15I's nearest formats; the F-15C's round instruments |

The model the 3D cockpit hangs in is ours, never the original's cockpit-view model: the detailed F-16's cut model (`shared/extra/models/f16/f16d.glb`)
for the F-16s and the F-35I's cockpit-view model (`shared/extra/planes/f35i/f35i_bc.gltf`, ours). They draw the seat,
the canopy frame and the wings seen from the seat.

Day and night are the 3D cockpit's own lighting (docs/cockpit.md "3D cockpit": the sun's fill by day, the flood
lights and the lit labels at night); the panel's night art is not used.

## 2. The views
- **Ahead:** the 3D cockpit's wide view (85° across the screen, the head 12° down: the whole front panel in view), zoomed in by + / − and the mouse wheel.
- **Zoom out (2026-12-03):** − and the wheel down go 4 steps past the wide view, to 100° across the screen (67.7°
  up and down on 16:9), and stop there; + steps back. The opening view stays 85°
  (`Settings.cockpit_widest_deg()`, `cockpit.gd` `zoom_floor`; docs/views.md §4.4 has the sources, the HUD and the
  frame-time checks). `modern-iaf/tests/test_cockpit_view.gd`.
- **Zoom:** + / − and the mouse wheel step from the wide view to the true size (the screen as a window 0.6 m from the
  eye), then on to a narrow view 20° across the screen, where the MFD pages read from the seat. 16 wheel notches
  span the range (`cockpit.gd` `view_3d_focal`, `VIEW_3D_NARROW_DEG`). Each step narrows the view: the true size is
  kept between the wide and the narrow view. The trackpad zooms as the wheel, in the system's scroll direction. One
  scroll zooms one way: a step against the last one taken under 250 ms before is dropped (`Settings.zoom_steps`; macOS
  sends events of the other sign at a scroll's end and in its momentum), and a knob that comes under the pointer during
  the scroll leaves
  the wheel to the zoom; a switch under the pointer leaves it too (only a knob or lever with a turn takes the wheel).
  The wheel zooms toward the pointer (2026-11-15, the user: "can't zoom in to see things under the throttle"): the
  point under the pointer stays under it while the view narrows, the head turning toward it (`terrain_view.gd`
  `_zoom_cockpit`: the head's bearing and elevation solved so the pointer's ray at the new focal length looks where the
  old one did); + / − zoom about the view's centre. Every jet opens at the wide view with the head straight ahead
  (`modern-iaf/tests/test_cockpit_view.gd`).
- **Hide pilot's body:** Alt + H and Alt + G (records 192 / 193 of `data/keys.json`, command 205) hide the pilot's
  body when it is switched on (§5.3). It is off, so the Keys screen lists neither.
- **Lean (2026-11-15; one hold control, approved 2026-11-18):** hold Shift + Left / Right to lean the head 6 cm
  left / right, Shift + Up 10 cm forward, Shift + Down 10 cm back, Shift + Page Up / Page Down (the laptop map: Shift +
  = / Shift + -) 10 cm up / 15 cm down;
  the head eases there in about 0.2 s and back to the seat on the release (records 126–131 of `data/keys.json`,
  command 204; the Keys screen's Views group rebinds them; `views.gd` `lean`). Forward held longer than 0.8 s goes on
  at 0.3 m/s to 30 cm: with the head down, the F-16's MAX POWER switch behind the throttle's grip. The F-35I's
  forward lean is 2 cm, where its display's bottom edge stays on the screen (`f35i.json` `lean_forward`). The cockpit
  and the HUD glass move against the eye; the HUD's symbols stay on the world, as a collimated HUD's do. From the
  lean toward an F-16's MFD every one of its push buttons and rockers is seen and clicked ("The MFDs from the seat",
  §5.2). The head keeps 13 cm (past the camera's 10 cm near plane) from every surface of the cockpit in 14
  directions, nor passes through one (`cockpit3d.gd` `lean_clear`: the move tested against the cockpit's meshes
  within 60 cm of the eye, the answer kept while the head holds still). With the pilot's body switched on (it is off), it hides while
  the head is off the seat: it does not move with the head, and from the seat its left glove covers the ELEC panel's MAIN PWR and the
  legs the lower pedestal. Tried and dropped (2026-11-18): a second set of hold keys (Shift + Q / E / K) beside these
  (the user: "Why need lean in arrows and also in other keys?"). Pictures: `modern-iaf/tests/_lean_shot.gd`,
  `_mfd_view_shot.gd`.
- **Full MFD view (2026-11-18, approved):** Shift + , shows the left MFD close up, Shift + . the right one (the caps
  marked < and >: left and right; records 198 / 199, command 207, `terrain_view.gd` `_own_key`); in the F-35I either key shows the panoramic
  display. The eye goes 40 cm out on the display's normal
  and the view narrows until the display with its push buttons fills nine tenths of the screen's height (the F-35I's:
  of its width), in a quarter of a second; every button is clicked with the mouse there. The same key or Esc goes
  back to the seat's view; the other display's key cuts to that display. The HUD's look-down readout and the
  helmet's symbols are left out of the close-up: they lay over the display's push buttons. The jet flies on and every
  other key works
  as from the seat; a view that leaves the cockpit ends it (`terrain_view.gd` `mfd_view_key`, `_mfd_step`;
  `cockpit3d.gd` `display_frame`). Pictures: `modern-iaf/tests/_mfd_view_shot.gd`.
- **Mouse look (2026-11-11, the Mac play test's finding 9):** hold the right mouse button and move the mouse to turn
  the head; it stays where the mouse leaves it. A double right-click turns the head back to straight ahead at 45°/s.
  The pointer turns the head twice its angle on the screen (`terrain_view.gd` `MOUSE_LOOK_GAIN`): one screen's width
  of drag turns it about 170°. The left button stays on the cockpit's switches and knobs (§5.1, §5.2). The mouse
  moves the head's angle only: the head does not lean with the mouse (it bends forward on its own looking down, §5.3).
  The pointer hides while the button is held and shows again where it was on release (2026-11-13, the user's Mac: the
  pointer stayed hidden after a look). A release the view does not see (a control under the pointer took it, the
  window lost the focus) and a pause or menu end the look too (`terrain_view.gd` `_look`).
  `Settings.cockpit_mouse_look()`: true in the sim; in the original game the right drag turns the external views only.
- **Free look:** the hat and the mouse turn the head, down to 60° (the panel and consoles) and at most 155° to each
  side: as far as a strapped pilot's neck, eyes and torso twist reach (the user, 2026-12-03: "why I can do 360
  with my head via the mouse?"; `Settings.head_yaw_max()`, docs/views.md §4.4). The padlock stops there too.
- **The F-key and Numpad snap views** (Numpad 1–9, Alt + 1–9 in the laptop map of front-end.md §9.1; docs/views.md §4.2) are head poses: the head turns to the
  snap's yaw and pitch while the key is held, and the 3D cockpit turns with it. No 2D panel pans.

## 3. The profile
`modern-iaf/sim_settings.gd` (the sim's `Settings` autoload, README.md):
- `PROFILE` holds `cockpit_3d` = `"3d"`, `hud_style` = `"real"` (the Real HUD) and `real_mfds` = `"real"`, set at
  start and again over any settings file. The sim has no row for them (plan.md "options", "physics").
- `airframe_def(id)` gives each of the sim's planes (the Sufa `f16i`, the Barak `f16`, the F-35I `f35i`) its cockpit
  dir as its `cockpit` (§4). The flight scene's first cockpit is the F-16's from the same key (`cockpit.gd`
  `default_dir`), so the original's F-16 cockpit is never loaded.
- The F-35I's panoramic display is on whenever its cockpit dir's `cockpit.json` has its `[PCD]` section.

## 4. The cockpit dirs
`iaf-sim own` compiles each jet's display data from `modern-iaf/data/planes/_shared/cockpit/` (every jet's) and
`modern-iaf/data/planes/<unit>/cockpit/` (its own) into its cockpit dir `<unit>` under `assets/` (`sim_settings.gd`
`own_cockpits`). The sim reads the link from the planes' definitions (`sim_settings.gd` `_planes`): the unit
`modern-iaf/data/db/units/<unit>.json` names its aircraft definition (`"airframe"`), and a unit with a cockpit folder is
a plane the sim flies:

| jet | unit | aircraft definition | family | cockpit dir |
|---|---|---|---|---|
| Sufa | `f16i` | `f16i` | `f16` | `converted/own/cockpits/f16i` |
| Barak | `f16d` | `f16` | `f16` | `converted/own/cockpits/f16d` |
| F-35I | `f35i` | `f35i` | `f35i` | `converted/own/cockpits/f35i` |
| F-15I | `f15i` | `f15i` | `f15` | `converted/own/cockpits/f15i` |

The shared cockpit tables (the HUD's, the real MFD formats, the 3D cockpit's F-16 check, the gauges) key a cockpit on
`Settings.cockpit_folder(dir)`: in the original game the dir's name (`f16`, `phantom` …). The sim's
`cockpit_folder` answers the plane's family: its aircraft definition's `base` (`shared/extra/planes/<id>/airframe.json`),
else its id. The Sufa (base `f16`) and the Barak (the `f16` definition itself) answer `f16`, so they draw as the
F-16's.
Each dir holds, in the shapes `shared/cockpit/cockpit.gd` reads (docs/cockpit.md), only our own files:
- `cockpit.json`: the layout the 3D cockpit reads (below);
- `rwrsymb.png` (the RWR symbols), `map.json` (the TSD map in the EMF-JSON shape `IafEmf` fills), `isr.png` (the
  ground-map picture), `adi.png` (the ADI ball, which the F-16s' layout reads), `mfds.png` (the MFD atlas and its 5 × 5
  font): §8.

The cockpit loads with any display file missing: the display that needs it draws without it.

### The layout (`cockpit.json`)
Ours, written for the 3D cockpit; none of the original's numbers. `"image_scale": 4` (the art's), no `"Shared"` key,
no panel art: no `FileName`, no `[PANEL]`, lamps, tapes or gauges (the 3D model draws those). `iaf-sim own` refuses a
layout that borrows (`"Shared"`) or names art. The units:
- **The layout's px:** the original 640 × 480 screen's, whose focal length is 686.2 px (docs/cockpit.md "3D view"),
  so N px from the view's centre line is atan(N / 686.2). The 3D cockpit scales them with its own focal length.
- **Rows** count up from the panel's top. With no panel it sits 50 px over the view's centre (the projection's centre
  row 240 less `MainOffsetY`'s default 190).

`[HUD]` (`hud.gd`, `cockpit.gd`):

| key | F-16s | F-35I | what it is |
|---|---|---|---|
| `BorePositionY` | 16 | 16 | the boresight: the nose, which the 3D camera sees 5.5° over the view's centre (`VIEW_LOOK_DOWN_DEG`): 686.2 · tan 5.5° = 66 px, less the 50; the 3D cockpit looks 12° down (`VIEW_3D_LOOK_DOWN_DEG`), so `view_shift` puts the HUD on the nose |
| `GunRetPositionY` | 11 | 11 | the gun cross, 5 px (0.4°) under the boresight (inferred, as the F-35I's 2D cockpit) |
| `GunElevationDeg` | −0.414 | −0.414 | the gun line, degrees above the nose: on the gun cross (atan(61 / 686.2) − atan(66 / 686.2)); the rounds leave along it (`player_weapons.gd` `shot_line`; without the key, the original's 1° up). Moving the cross moves this too: modern-iaf/tests/test_gun_aim.gd checks they agree |
| `CenterY` | −26 | 16 | the HUD's centre: the F-16s' 3.5° (42 px) under the boresight, the middle of their field; the F-35I's on the boresight |
| `LeftBorder`, `RightBorder` | 72 (the Barak 58) | 250 | the field's half width: the Sufa's ±6.0°, the Barak's ±4.8°, the F-35I's ±20° (its helmet's 40° field) |
| `TopBorder`, `BottomBorder` | 66, 67 (the Barak 61, 67) | 184, 184 | the F-16s' field from 2° (the Barak's 1.6°) over the boresight to 9° under it; the F-35I's ±15° (the helmet's 30°) |
| `DataColumns` | 66 (the Barak 47) | — | the Real HUD's data columns' inner edges this many px either side of the HUD centre, symmetric as the dash-34 draws them (2026-11-20, docs/real-hud.md "Data windows"): as far out as the glass holds the widest rows; without it the left column sits at the airspeed scale and the right one starts at the altitude scale and grows outward (the original game's) |
| `Dash` | 1 | 1 | the helmet display once the combiner glass is off the screen (the DASH, the F-35I's helmet); while any of the glass shows, the HUD stays on it (2026-11-11, the Mac play test's finding 10: looking down-left at the dash the HUD jumped off its glass to the DASH) |

The F-16s' field is what fits their combiners from the eye with the Real HUD's data blocks beside it (docs/cockpit.md
"The HUD on its glass": the Sufa's plate reaches +2.6° to −12.8°). The Barak's arched combiner (2026-11-19,
[avionics-plan.md](avionics-plan.md) B9) is narrower toward its top: from the eye ±7.4° at its foot, ±7.9° at its top
corners (+0.9°), its bar +2.1° over the eye's level in the middle. Each field is moved in from the original's 72 px by
the least that holds every symbol with every readout at its widest (the rule of docs/real-hud.md "What ours draws": the
scales and their blocks in together, nothing rearranged): the Sufa's none, the Barak's 14 px off each side and 5 px off
the top, where the field's top corners met the bar. `_hud_scale_shot.gd` `SHOT_FIT=1` finds them (headless: the widest
side border, from 72 down, that holds at the wide view and zoomed in, in the project's window).

The right side sets the sides' inset. The widest thing on the right is the altitude scale's index box ("49,990")
beside the A-A layout's DLZ (inferred from the layout). The data columns do not follow the field: `DataColumns` puts
them symmetric about the HUD centre, as far out as the glass holds the right column's widest row ("AL 10000") with
1 px to spare, and they stay in place when the DLZ or a GPS bomb's cues move the altitude scale (2026-11-20). The left-hand column grows outward, but its texts
have five characters at most, and the airspeed box has a fixed width. The glass is centred on the field to 1.2 px
(0.1°, left of the centre), so both sides take the same inset.

The first fit of the Barak's field (14 px off, 2026-11-19) and the Sufa's 72 px held the short values the checks saw
("R 660"). Those checks ran in a headless window of 64 × 64 px, where the HUD's font is rounded to 0 to 2 px: they
measured no text at the wide view and too narrow a text zoomed in. `test_sim_mfd.gd` (NAV and A-G, each also with every
readout at its widest in each master mode: `tests/godot/base.gd` `widest_real_hud_points`) sizes the window as the
project's 1,920 × 1,080 first (`project_window`). With `test_sim_missiles.gd` (A-A at SHOOT) it checks that the field's
corners and every Real HUD symbol lie inside the glass seen from the eye, and `test_sim_mfd.gd` that DED DATA's
characters keep the text's own spacing there (`base.gd` `ded_packed`): the Barak's glass leaves less room between the
data columns than the DED's 24 characters need, so its block is drawn smaller as a whole; the Sufa's is full size
([ufc.md](ufc.md) §4). The real F-16 HUD shows
20° × 13.5° (`real_hud/mod.rs` `fov_deg`) to the two eyes; the 3D combiners are smaller from the camera, one eye
(inferred). The text has the real angular size, while the real scales stand ±7.9° out against ours ±4.8° and ±3.7°
([../../docs/real-hud.md](../../docs/real-hud.md) "Text and symbol sizes", 2026-11-20). The F-35I's helmet
draws its own layout (`real_hud/f35.rs`); its field bounds only the ILS and steerpoint cues.

`[MFD]`: the F-16s' `LeftActive` / `RightActive` 1, `MiddleActive` 0, the offsets 0 (the screens are the model's,
each its 512 px SubViewport). The F-35I's `Portals`: four, `[x, y, scale, page]`, x every 142 px, y under the
display's strip, scale 142 / 132 (an MFD page across its portal), pages TSD, radar, stores, RWR.

`[PCD]` (the F-35I, `pcd.gd`, `cockpit3d.gd`), in the display's px, 28.4 per inch of its glass (the strip's 15 px are
0.53 in, `FAB_H`):

| key | value | what it is |
|---|---|---|
| `Rect` | 0, 0, 568, 227 | the glass, 20 × 8 in (`tools/f35i/cockpit3d.py` `PCD`): a 1,704 × 681 px SubViewport at `PCD_PX` 3, the glass's own shape |
| `Esis` | written by `cockpit3d.py` | the standby display, 62 × 49 mm, its centre 44 mm right of the glass's (`cockpit3d.py` `ESIS`): a SubViewport of its size × `PCD_PX` |

`[PANELRWR]` `Active` 1 (the F-16s): the jet has an RWR scope (the 3D model's), so the right MFD starts on the TSD
(`cockpit.gd` `_create_mfds`).

## 5. The HUD and display fonts
`Settings.hud_font_path(name)` and `Settings.display_font(style)` pick the fonts (shared code:
[docs/cockpit.md](../../docs/cockpit.md) "The HUD and display fonts"); the sim adds the style `ui`, its own screens.

The sim's fonts (the user's decision, 2026-11-03):
- **UI text: Heebo** (Oded Ezer, SIL Open Font License 1.1[^heebo]), version 3.100, the variable font
  (weights 100–900) from Google Fonts' repository: `modern-iaf/data/fonts/Heebo-VariableFont_wght.ttf` (122,012 bytes)
  with its licence `OFL.txt`. Heebo has Hebrew and Latin letters. The sim's Settings make it the default font of every
  Control (`ThemeDB`'s default theme), so the sim's screens use it unless they set their own.
- **HUD, MFD and PCD text: Hershey Simplex** (the user's choice, Approvals A9: our own stroke font if easy, else
  Hershey's; Hershey's was the shorter way). The Roman Simplex stroke font Dr. A. V. Hershey drew at the U. S.
  National Bureau of Standards (1967), from Kamal Mostafa's `futural.jhf`[^hershey] (`tools/modern-iaf/fonts/`), is
  stroked into outlines by `python3 -I tools/modern-iaf/hershey_font.py`: each segment a bar and each vertex a round
  dot, 2 units wide (about a tenth of the capitals' 21), into `modern-iaf/data/fonts/HersheySimplex.ttf` (95 glyphs,
  ASCII 32–126, 45 KB). `sim_settings.gd` `HUD_FONT` names it; `hud_font_path` returns it for every name and
  `display_font` for every style but `ui`: the HUD's strokes thin, the displays' emboldened (as the original's bold
  system fonts). A one-stroke-width line of even weight, as a real HUD's cursive writing (inferred from HUD photos).
  The original game keeps its converted `.fnt`.

![Hershey Simplex: the HUD's characters](img/hershey_simplex.png)

The credit lines the sim's setup wizard (Attributions) and its credits roll show: "Heebo font by Oded Ezer, © 2014 The
Heebo Project Authors, SIL Open Font License 1.1"; for Hershey, the two acknowledgements its terms ask for
(`modern-iaf/data/fonts/HERSHEY.txt`, [docs/credits.md](../../docs/credits.md) "Modern IAF's font").

**The text's cost.** Godot shapes a string once and keeps it in the font's cache, 64 strings by default. Two rules keep
the displays' text cheap:
- `display_font` keeps `Settings.FONT_STRINGS` (1,024) strings. The Ra'am's three displays draw about 100 texts a frame
  and measure them too, more than 64 different ones: the default cache shapes each again in every frame.
- Hershey Simplex has ASCII only. For a symbol it lacks (°, α, ▲) Godot asks the system for a font each time it shapes
  the string: 5 to 25 ms on Linux, against 0.01 ms for a string without one, and the HUD's angle of attack is a new
  string at each tenth of a degree. `display_font` gives the displays' and the HUD's fonts the system's fonts for these
  symbols as fallbacks (`sim_settings.gd` `_symbol_fonts`), looked up once: the same fonts, so the same pixels.
  The screens' font ("ui") goes without: a fallback changes a font's line height, which their layout uses.

The five jets on one route (the Ra'am's lesson 3.1 on the autopilot, 1920 × 1080, the default graphics settings, vsync
off, Iris Xe, 2026-12-27, runs of 10 s: the Ra'am twice, the others once). "Scripts" is every `_process` and `_draw`:

| Jet | Scripts, ms a frame | GPU, ms | Whole frame, ms |
|---|---|---|---|
| F-15I Ra'am | 34.3–41.0 | 47.3–47.9 | 52.0–57.2 |
| F-15I Ra'am, default cache, no fallbacks | 75.6–81.8 | 37.3–38.8 | 82.7–90.2 |
| F-15C Baz | 32.6 | 46.8 | 50.8 |
| F-35I Adir | 26.0 | 44.2 | 46.8 |
| F-16I Sufa | 18.6 | 43.4 | 46.3 |
| F-16D Barak | 20.6 | 43.6 | 46.8 |

The GPU sets the frame time in every jet. `modern-iaf/tests/_jet_cost_bench.gd` measures it; `test_f15i_mpd.gd` checks
both rules.

### 5.1 The HUD's light (2026-11-09)

The user's approval (Approvals A10, proposal 7): "fix the green of the HUD, should be adjustable I think in real".
`Settings.hud_daylight()` is true in the sim ([docs/real-hud.md](../../docs/real-hud.md#modern-iafs-hud-light) has
the sources and the values):
- the HUD in the P43 green, 40 / 255 / 50, at the day level by day, falling to the night floor (136 / 255 of it) as
  the sun sets;
- the symbols drawn over the scene in the original game's thin pen, a faint one-pixel halo around each;
- the combiner glass: the Barak's untinted (`SIM_TINT` 0, 2026-11-13), the Sufa's green as the F-16I photos show it
  (its definition's `hud_tint` 1, 2026-11-18), with no separate edge line; the Sufa's plate a flat rectangle leaning
  aft between straight side plates ([docs/cockpit.md](../../docs/cockpit.md) "3D cockpit");
- the day level is the cockpit's SYM wheel (below), kept in the sim's settings file like a knob's position, with no
  Preferences row (the user, 2026-11-09: "the HUD colour should be adjustable like in the plane, not in
  Preferences!"); Shift + H ("Step HUD brightness", `data/keys.json` record 46, the laptop map the same) steps it in
  eighths in flight and turns the wheel with it.

**The SYM wheel.** On the F-16 the HUD's symbology brightness is the SYM wheel at the upper left of the ICP, under
the HUD; the DAY / AUTO BRT / NIGHT switch sits on the HUD remote control panel on the right console[^fg-hud]
[^hoggit-ip]. FlightGear's model has the wheel (`icp.xml` `sym`, a knob on `f16/avionics/hud-sym`, 240° of travel);
`tools/f16d/cockpit3d.py` `CONTROLS` makes it the node `SYM` of `f16.glb`, turning with `Settings.hud_brightness`.
In the 3D cockpit (Barak, Sufa):
- the pointer over the wheel lights it;
- the mouse wheel over it turns it 2.5 % a notch, a left drag 2.5 % per 10 px (up: brighter), as FlightGear's;
- each step is the HUD key's command `[123, ±25, 0]` (p1: thousandths) through the key path (`terrain_view.gd`
  `_press`), and the level is saved at once.

The layer is general (`shared/cockpit/cockpit3d_controls.gd`, behind `Settings.cockpit_controls()`, true in the sim,
false in the original game): a cockpit's table `<model>_controls.json` beside its model binds a node to a `click`
command (a switch) or a `turn` command (a knob: the wheel, a drag); a guarded switch names its guard's property
(`guard`): while the guard is closed a click only lifts it, the next sends the command (the F-35I's ENG switch,
docs/f35i.md §4.5); a control's hit area is its mesh's own surface: the pointer finds the control whose surface its ray
meets nearest the eye, so the area is never bigger than the part and never a neighbour's (the user, 2026-11-15:
"smaller circles … on the exact shape of the instrument"). The surfaces are kept in millimetres:
Godot's ray-triangle test takes a triangle a few millimetres across as parallel to every ray. The flight controls take
no mouse: the throttle and the stick move by the keys and the joystick's stick and
throttle axes only, and animate with them (the user, 2026-11-15: "shouldn't be able to move the throttle or stick from
the mouse"; tried and dropped: §5.2). The
pointer over a control lights its rim (`material_overlay`, the shader `RIM`): a faint cool white, thin where the part faces
the eye and thicker where its surface turns away, so its own colour and texture still show (2026-11-11; a warm
yellow fill, tried first, the user found "too yellowish" and hiding the SYM wheel's texture). The overlay is a mix of low
alpha, not an add: the cockpit's picture is composited by its alpha (`cockpit_composite.gdshader`), and an add pushed
that alpha past 1 and darkened the part (tried 2026-11-11, dropped). The pointer's moves reach the layer in `_input`,
before
the flight's full-view Controls take them, and `cockpit_origin.gd` passes them into the cockpit's own world with the
clicks. The start-up switches are on the same layer (§5.2).

**The DAY / AUTO BRT / NIGHT switch** (2026-11-11). On the F-16 this three-position switch on the HUD remote control
panel (right console, forward) picks the HUD's brightness range: DAY the day range, AUTO BRT the range following the
ambient light, NIGHT the night range[^fg-hud][^hoggit-icp]. Ours, in the Sufa's and the Barak's 3D cockpit:
- DAY: the HUD at the SYM wheel's level at any hour; AUTO: the level by day falling to the night floor as the sun
  sets (as before, the default); NIGHT: the night floor at any hour (`hud.gd` `mode_light`; inferred: no source gives
  the ranges' values);
- the lever is the node `HUD_MODE` of `f16.glb` (`tools/f16d/split_control.py` cuts it out of FlightGear's console
  body, where it has no object of its own, and adds its turn to `f16.json`: 25° forward at DAY, upright at AUTO, 25°
  aft at NIGHT);
- the pointer over it lights it; a click throws it one position down (DAY, AUTO, NIGHT, then back to DAY); the mouse
  wheel up moves it toward DAY, down toward NIGHT; each through command `[217, p1, 0]` (record 269, Ctrl + Alt + Z, steps it as a click);
- the position is kept in the sim's settings file (`Settings.hud_brt_switch`, section `graphics`, 0 DAY, 1 AUTO, 2 NIGHT),
  as a switch stays thrown, with no Settings row. The original game never reads it.

The switch sets the HUD only: the helmet displays (the F-35I's, which has no such switch, and the Sufa's DASH) follow
the sun (AUTO).

| Pointer over the switch (AUTO) | Clicked: NIGHT |
|---|---|
| ![The DAY / AUTO BRT / NIGHT switch lit under the pointer](pictures/cockpit/hud_mode_hover.jpg) | ![The switch thrown to NIGHT](pictures/cockpit/hud_mode_night.jpg) |

The F-35I: the HMD BRT rocker on the top strip of its pedestal (`f35i.glb` node `HMD_BRT`; the strip after the
research, [research/f35-cockpit.md](research/f35-cockpit.md) §2.2) is spring-loaded to its middle: a press pushes it up and steps the HUD's level up 2.5 %, a drag down while held
pushes it down a step (the same command, `[123, ±25, 0]`); let go it springs back (its spring inferred; as every switch
of three positions it leaves the wheel to the view's zoom). The helmet's symbols follow the level in the P43 green, as the HUD (§5.1). The MFD BRT
rocker at the strip's right end (`MFD_BRT`) steps the displays' brightness the same way, `Settings.mfd_brightness`
(10–100 %, saved as the HUD's level; ours, command `[216, ±25, 0]`, no key): the PCD, the standby display and the
MFDs of the 3D cockpit, the F-16s' too (their own BRT rockers are not bound).

The Sufa on Ramon's ILS final, a real render (`modern-iaf/tests/_sym_wheel_shot.gd`): the pointer over the wheel, then
the wheel turned down 24 notches (100 % to 40 %) and the pointer moved away.

| Pointer over the SYM wheel | Turned down |
|---|---|
| ![The ICP's SYM wheel lit under the pointer](pictures/cockpit/sym_wheel_hover.jpg) | ![The SYM wheel turned down](pictures/cockpit/sym_wheel_turned.jpg) |

![The HUD at full, then at 40 % after the wheel turned down](pictures/cockpit/sym_wheel_hud.jpg)

The Sufa at the look study's Shoham pose (HDG 100, 240 m), before and after, 16:58 and 22:00:

![The HUD at 16:58: before and after](pictures/cockpit/hud_light_day.jpg)
![The HUD at 22:00: before and after](pictures/cockpit/hud_light_night.jpg)

The F-35I has no HUD: its helmet display carries the symbology. It follows the same rules (2026-11-09): the P43
green at the same level, the night floor, Shift + H and the slider. No source gives the helmet display's own hue, so
it takes the F-16's P43 ([docs/real-hud.md](../../docs/real-hud.md#modern-iafs-hud-light)). The F-35I over the Negev
(`_cockpit3d_shot.gd`, C3D_SIM=1 C3D_JET=f35i, looking up 8°), by day and at 22:00:

![The F-35I's helmet display in P43, by day and at night](pictures/cockpit/hud_light_f35i.jpg)

`tests/godot/test_hud.gd` checks the colours (the P43 green by day, the floor at night, the original game's darkest
green at its start); `modern-iaf/tests/test_mvp.gd` `_hud_light` checks them in the sim's cockpit with the key's steps,
the additive blend and the glass, and `_knob` hovers, scrolls and drags the wheel (the F-35I's HMD and MFD BRT
knobs), checks the level, the knob's turn and the stored level.

### 5.2 The start-up switches (2026-11-09)

In the Sufa's and the Barak's 3D cockpit the start-up checklist ([training.md](training.md) §7.1) works with the
mouse too: each step's switch is a control of `f16_controls.json`, and a left click on it sends the same command as
its key. FlightGear models these switches as their own parts, so `tools/f16d/cockpit3d.py` `CONTROLS` makes each one a
node of `f16.glb`, turning on FlightGear's property by FlightGear's mapping (`f16.json`). A switch's table row names
that property and its two positions (`prop`, `on`, `off`); `cockpit3d_controls.gd` `set_switch` puts it there and
`cockpit3d.gd` `switches` turns the node. The sim's flight add-on (`sim_flight.gd` `_sync_switches`) shows each switch
where the flight model has it, every frame: a cold jet's off, a hot jet's on, each one on when its step is taken and
off when it goes back off ("Both ways" below); a refused step leaves its switch off. The original game keeps the
switches as FlightGear models them.

- **One click sound a click** (2026-11-17, the user: "the clicks on the panel are happens twice for every click I
  think"): a click on an ICP key entered its key once but sounded three clicks (`SFX_BUTTON` on the press, again from
  the key's command 250, again on the spring-back). A control's move sounds once: not on a push button's or a spring's
  way back to rest, and not when the command it sends played the click itself (`cockpit3d_controls.gd` `put`).
  A control that only sends a command (the INS knob, the toggles, HUD_MODE) clicks in `_send`, and a key or a
  joystick button for a cockpit switch clicks too (sound.md §1.11).
  `modern-iaf/tests/test_one_click.gd`: ICP digits through the pointer (one digit, one sound each), a toggle, MAIN
  PWR, the INS knob, the Ctrl + B key.
- **The AVIONIC POWER switches** (2026-11-11, from the user's Mac; each its own system, "One by one"
  below): each is its own `toggle` in `f16_controls.json`. A click flips that switch alone, with its click
  (`SFX_BUTTON`), and sends its own command, `[219, 1, i]` on and `[219, -1, i]` off (i: MMC 0, ST STA 1, MFD 2,
  UFC 3). Once all four are on the avionics step is done. A switch refused (before the generators) goes back off.
  Ctrl+A throws all four together: on (with the SNSR PWR panel's FCR, RDR ALT, LEFT HDPT and RIGHT HDPT) while any of
  the eight is off, off only when all eight are on.
- **FCR and RDR ALT** (2026-11-13, the switches audit's M1): FlightGear's right console has both as their own objects,
  `fcr-switch` and `rdr-alt-switch` on the SNSR PWR panel, turning on `f16/avionics/power-fcr` (OFF 0 / ON 1) and
  `f16/avionics/power-rdr-alt` (OFF 0 / STBY 1 / ON 2)[^fg-right]; `CONTROLS` makes them the nodes `FCR` and
  `RDR_ALT`. FCR is a `toggle` sending `[219, ±1, 4]`: a click moves it between OFF and ON. RDR ALT (since
  2026-11-16) is a switch of three positions sending `[219, -1 / 2 / 1, 5]` for OFF / STBY / RDR ALT (the in-between
  positions below). A cold jet has them OFF (as the model shows them unset), a hot jet
  ON; they are no checklist step.

| step | control (node) | place on the jet | command | key | on / off (FlightGear's value) |
|---|---|---|---|---|---|
| 1 | MAIN PWR switch (`MAIN_PWR`) | ELEC panel, left console, beside the throttle[^bms-ramp][^fg-left] | a key `[210, 0, 0]`; a click `[210, -1 / 2 / 1, 0]` | Ctrl+B | MAIN (2) / BATT (1) / OFF (0) |
| 2 | JFS switch (`JFS`) | ENG & JET START panel, left console, aft[^bms-ramp][^fg-left] | a key `[211, 0, 0]`; a click `[211, -1 / 2 / 1, 0]` | Ctrl+J | START 2 (1) / START 1 (-1) / OFF (0) |
| 3 | throttle (`THROTTLE`, not clickable) | the throttle, left console | its keys (Throttle up, 1) and the throttle lever | Throttle up | the throttle's own animation: out of OFF |
| 4 | MMC, ST STA, MFD, UFC switches (`AVIONICS_MMC`, `AVIONICS_ST_STA`, `AVIONICS_MFD`, `AVIONICS_UFC`) | AVIONIC POWER panel, right console[^bms-ramp][^fg-right] | a click `[219, ±1, 0..3]`, each its own; Ctrl+A `[213, 0, 0]` all four | Ctrl+A | ON (1) / OFF (0): the key all four, a click its own switch |
| 5 | INS knob (`INS`) | AVIONIC POWER panel, right console[^bms-ramp][^fg-right] | `[214, 0, 0]`; the wheel and a drag `[214, ±1, 0]` | Ctrl+N | six positions: OFF (0), STOR HDG (1), NORM (2), NAV (3), IN FLT ALIGN (4), ATT (5); the step done at STOR HDG to IN FLT ALIGN |
| 6 | canopy switch and lock lever (`CANOPY_SWITCH`, `CANOPY_SPIDER`; §5.6) | left side wall under the canopy sill, ahead of the throttle[^milavia-canopy] | the lever `[215, ±1, 0]`; the switch runs the canopy while held | Ctrl+K (the whole sequence) | the switch 22° up (OPEN) / down (CLOSE); the lever 105° up |
| take-off, landing | landing gear handle (`GEAR_LEVER`) | left auxiliary console (FlightGear's `LeftAuxConsole` `gear_lever`) | `[14, 0, 0]` | G | the handle's own animation (`controls/gear/gear-down`) |
| (sensors) | FCR, RDR ALT switches (`FCR`, `RDR_ALT`) | SNSR PWR panel, right console[^fg-right] | `[219, ±1, 4]`, `[219, -1 / 2 / 1, 5]`; Ctrl+A turns both on with the avionics | Ctrl+A (on only) | ON (1) / OFF (0); RDR ALT ON (2) / STBY (1) / OFF (0) |
| (pods) | LEFT HDPT, RIGHT HDPT switches (`l-hdpt-switch`, `r-hdpt-switch`) | SNSR PWR panel, right console[^fg-right] | `[219, ±1, 6]`, `[219, ±1, 7]`: the chin stations' power, RIGHT HDPT the targeting pod's ([weapons.md](weapons.md) §7.2); Ctrl+A turns both on with the avionics | Ctrl+A (on only) | ON (1) / OFF (0) |

- **The throttle by the mouse** (2026-11-13 to 2026-11-15, dropped at the user's word: "shouldn't be able to move
  the throttle or stick from the mouse"): a click and the wheel stepped it 5 %, a drag moved it, a drag down from idle
  went over the detent to OFF. The throttle now moves by its keys and the lever only; OFF is Throttle OFF (Shift + 1).

- **The canopy** closes with its switch and locks with its yellow lever on both F-16s (§5.6); its
  key, Ctrl+K (key record 124), does the whole sequence. The Start engine command over an open canopy runs the same
  sequence: the canopy comes down, then the lever locks it (the flight model's lever is never down over an open
  canopy). **Tried and dropped (2026-11-11 to 2026-11-18):** a canopy
  handle of our own, a grey metal rod 3 cm
  thick and 14 cm long drawn along the left canopy sill's inner face 10 cm aft of the throttle and clicked as the
  step's control (`f16_controls.json` `CANOPY_HANDLE`, a `box` row with `grip`). Its place and shape were inferred
  from a forum's line[^dcs-canopy]; the user on 2026-11-18: "remove the f16 cockpit handle. It isn't right for sure".
  The rod, its click area, the `box` rows' code and the briefing's two canopy pictures went with it.
- **The INS knob** (the user, 2026-11-15: "Ins prod can't move to all places") turns through FlightGear's six
  positions, 0–5 (its knob animation's range; its HUD shows ALIGN at 2 and 4, NAV at 3)[^fg-right]: OFF, STOR HDG,
  NORM, NAV, IN FLT ALIGN, ATT. The names of 1, 4 and 5 are inferred from the real knob's order (FlightGear names
  only 2 and 3; the real knob's CNTL position has no place in its six). The wheel up and a drag up turn it a position
  on, the wheel down and a drag down a position back, stopping at OFF and ATT; a click and its key (Ctrl+N) turn it
  a position on, ATT going round to OFF. Each turn is command 214 with p1 1 (on), −1 (back) or 0 (the key's round);
  the flight model holds the position (`start.rs` `Start::turn_ins`, `IafFlight.ins_knob`) and the 3D knob shows it.
  The checklist's INS step is done with the knob at an aligning position (not OFF or ATT); a hot jet's stands at
  NAV. Turning into STOR HDG or NORM before the alignment is done starts it again with that mode's length.
- **The JFS switch** springs back to OFF when the engine sustains itself (52 %), as the real JFS cuts out at 50–54
  %[^jfs50]; the starter step stays done.

The F-35I's start-up works the same way on its own panels (`f35i_controls.json`). Its controls are our model's
(`tools/f35i/cockpit3d.py` `controls()`, after [research/f35-cockpit.md](research/f35-cockpit.md) §2), each turning on
a property of ours (`f35i/...`) by `f35i.json`'s mapping. The real start is three switch selections, battery, IPP and
engine[^ayton]. Their panels sit where IndiaFoxtEcho's F-35 puts them (a simulator, weak: the only source for the left
console aft of the throttle, research §2.5); the labels are its, the rest inferred.

| step | control (node) | place in our cockpit | command | key | positions |
|---|---|---|---|---|---|
| 1 | BATT switch (`BATT`) | start panel, left console aft of the throttle, centre | `[210, ±1, 0]` as it moves to or from ON | Ctrl+B | ON forward (1) / OFF (0) / RESET aft (-1) |
| 2 | IPP switch (`IPP`) | start panel, left column, top | `[211, 0, 0]` | Ctrl+J | ON forward (1) / OFF/RESET aft (0) |
| 3 | ENGINE switch (`ENG`, under a red guard) | ENGINE panel, left console just aft of the throttle | `[212, ±1, 0]` as it moves to or from NORM | none | NORM forward (2) / MOTOR (1) / OFF aft (0) |
| 3 | IPP knob (`START`) | start panel, bottom right | `[212, 1, 0]` at START | none | OFF / AUTO / START: START springs back to AUTO, OFF latches |
| 3 | throttle (`throttle`, not clickable) | the throttle, left console | its keys and the throttle lever (as the F-16's) | Throttle up | the throttle's own animation |
| 4 | canopy lever (`CANOPY`) | left wall just above the console, aft of the throttle's track[^ife-canopy] | `[215, 0, 0]` | Ctrl+K | forward (1, shut) / 40° aft (0, open) |
| take-off, landing | landing gear handle (`gear_handle`) | left forward panel under the display's left end, inboard | `[14, 0, 0]` | G | the handle's own animation |

- **The canopy lever** is a flat arm with a T-grip striped yellow and black, on a black quadrant plate on the left wall
  (CANOPY, CLOSE forward, OPEN aft),
  where IndiaFoxtEcho's F-35 has its "canopy control lever"[^ife-canopy] (a simulator, weak; no manual or photo of
  the real jet's left wall was found, open). Its shape and travel are inferred.
- **The engine step** is the ENGINE switch as on the jet (command 212, which no key sends: the step's key stays the
  throttle up from OFF, [training.md](training.md) §7.1); the throttle stays where it is, and the engine runs to idle
  by itself. Moving the throttle up from OFF, or the IPP knob to START, takes the same step.
- **MOTOR and RESET** (research §2.5): the ENGINE switch has its MOTOR position between OFF and NORM and the BATT
  switch its RESET aft of OFF (round 2 of 2026-11-16; `f35i_controls.json` `system` `eng` and `batt`,
  `cockpit3d_controls.gd` `_system_put`). The start model has no dry motoring and no battery reset: MOTOR and RESET
  move the switch and count as off (ENGINE at MOTOR shuts a running engine down, inferred). The IPP switches' legend
  is OFF/RESET, one position. Each switch shows the start model's state: a key moves it too.
- **The IPP knob's spring:** only START springs back to AUTO; OFF latches (the control's `spring` list, `[2]`).

#### Both ways (2026-11-13, the switches audit's M2)

Every start-up switch goes back off by its key or a click and on again, at any time, on all three jets; the user's
words: mistakes "out of scenario" must be possible. The flight model holds each switch's position, the one source
(`iaf-flight` `sixdof/start.rs`: `Start::press` on, `Start::release` off, `Start::on` the position; `IafFlight`
`start_switch`, `start_on`). A command's p1 says which way: 1 on, −1 off, 0 (the keys, and a click on a switch of its
own) the other way from where it is. The checklist's steps done (`sim_flight.gd` `done`, the card, the notebook)
are the switches on, read each frame: a switch back off undoes its step. The recording gets each change (a
`checklist` event with `"on": false` for one back off), and the debrief counts a step done when its last change is
on (`iaf-tools` `training.rs`).

| switch | off | back on |
|---|---|---|
| MAIN PWR, BATT | no power: the displays, the HUD and the lamps dark; a crank stops; the engine lit runs on (inferred) | the displays after their 3 s warm-up; the INS aligns again |
| JFS, IPP | a crank stops and the engine winds down; once lit, nothing (the engine sustains itself, inferred) | the starter turns the engine again below 20 % |
| throttle (F-16), ENG (F-35I) | the fuel cut: the engine winds down ([training.md](training.md) §7.2) | the start again from the starter |
| AVIONIC POWER (the step) | the four switches off: each one's system down ("One by one" below) | each system after its 3 s warm-up |
| INS knob | OFF: the alignment lost; ATT (attitude only): lost too | STOR HDG: the stored-heading alignment, 90 s; NORM: the gyrocompass alignment, 8 min; NAV and IN FLT ALIGN go on with the alignment and keep it once done; on main power (inferred) |
| canopy | open (the door sound, `SFX_DOOR_OPEN`) | closed and locked (`SFX_DOOR_CLOSE`); the F-16s' sounds play as the canopy starts to move (§5.6) |

- **The INS** needs main power only (the INS knob refused before it, `ins_no_power`): it aligns on the battery with
  the engine stopped, and a shutdown keeps its alignment; main power off loses it (inferred). The Start engine
  command flies the whole checklist with the INS aligned.
- **Open:** the real F-16's MAIN PWR OFF with the engine running (which loads stay up on the engine's own
  generator); the F-35I's BATT and IPP likewise. The INS kept on the aircraft battery through a short power loss.
- **The lamps on battery (2026-11-17, the lights audit):** MAIN PWR on lights ENGINE, HYD / OIL PRESS, CANOPY (until
  shut), the ELEC panel's MAIN GEN, STBY GEN, FLCS PMG and FLCS RLY, ELEC SYS and MASTER CAUTION; the JFS lights JFS
  RUN and ACFT BATT TO FLCS below 44 %; on the generators they go out (the lamp table:
  [../../docs/cockpit.md](../../docs/cockpit.md) "3D cockpit", Lamps). Next: the INS's ALIGN / RDY and the IPP's ready
  cue.
- **The in-between positions (2026-11-16, finish list C3):** MAIN PWR, the JFS and RDR ALT each have three positions
  in the flight model (`start.rs` `Start::position`, the one source the 3D cockpit shows: `f16_controls.json`
  `system`). MAIN PWR at BATT: the battery's power only (the lamps, the engine gauges, the INS's alignment); the
  generators
  stay off the buses, so the displays wait for MAIN PWR, and the checklist's main power step waits for it too
  (inferred). The JFS at START 1 starts the engine as START 2 does (one
  accumulator against two; the same timing, inferred); either springs back to OFF once the engine sustains itself.
  RDR ALT at STBY: powered and warmed up, no radar altitude until RDR ALT. A click takes a switch to its next
  position, round from the last to the first; a drag a position either way. The commands 210, 211 and 219 take p1 2
  for the in-between position (`sim_flight.gd` `IN_BETWEEN`); the keys still go OFF / on. The recording's checklist
  event carries the switch's `position` when it changes. Each switch is one value in the flight model (`start.rs`
  `MainPwr`, `Jfs`, and RDR ALT's `Sys::Stby` beside its time on; the state machines audit's #10), so
  no switch can stand at two positions, such as BATT with MAIN PWR off.

#### One by one (2026-11-13, the switches audit's M2b)

The user: "why moving one button on the avionics/power board move them all?" and "I can't do mistake and switch off
things out of scenario". On the Sufa and the Barak the generators give the displays' power (the flight model's
`power` 2, after a 3 s warm-up); each AVIONIC POWER and SNSR PWR switch then powers its own system, with its own 3 s
warm-up when switched on (`iaf-flight` `start.rs` `Start::system`, the list `SYSTEMS`; `IafFlight` state
`systems`; `cockpit.gd` `up`). The command is 219 for all eight, p1 the way (1 on, −1 off, 0 the other way), p2 the
switch (`sim_flight.gd` `SYSTEMS`); no key sends it, Ctrl+A throws the four AVIONIC POWER switches. Ctrl+A also
turns the SNSR PWR panel's FCR and RDR ALT on (Ctrl+A off leaves them on; `start.rs` `press("avionics")`), so a start
by the keys has the radar and the Real HUD's radar altitude (`test_sim_radar.gd`): the key turns all eight on while any
is off (`sim_flight.gd` `start_step`). Every start-up and power switch keeps working after a lesson's pass
(`test_radar_cold.gd`: each jet's take-off lesson by clicks, then the radar radiates). The avionics step is done while all four are on; one off undoes it, and the debrief
reads that change as the step's.

| switch | its system off | where | source |
|---|---|---|---|
| MMC | no HUD symbology (the HUD layer, the DASH's included, dark): the mission computer draws it | `cockpit.gd` `hud.visible` | the switch: [^fg-right]; the consequence inferred from the switch's name (modular mission computer) |
| ST STA | no store leaves the jet on Space, and a ripple under way stops; the gun fires and the jettison works (inferred) | `player_weapons.gd` `fire_selected` | the switch: [^fg-right]; the consequence inferred (stores stations); the gun's power open |
| MFD | both MFDs dark | `cockpit.gd`, `cockpit3d.gd` `_lighting` | the switch: [^fg-right]; inferred |
| UFC | the DED dark | `cockpit3d.gd` `_lighting` | the switch: [^fg-right]; inferred; the ICP's keys without the UFC open |
| FCR | the radar held off: no picture, no contacts, no lock, its keys do nothing; back on, it waits at OFF for its mode key | `player_weapons.gd` `update` (the radar's damage hold, `IafRadar.set_damaged`) | the switch: [^fg-right]; inferred; the real radar's mode after its power returns open |
| RDR ALT | no radar altitude for the HUD: the Real HUD's `R` and `AL` rows, the GAAF and break-away cues that read it | `hud.gd` `real_hud` | the switch: [^fg-right]; the CARA feeds the ALOW cue[^dash34alow]; the rest inferred; the CARA ALOW and GAAF voices still speak (open) |
| INS knob | (its own: "Both ways" above) needs main power only | `start.rs` | inferred |

- **The F-35I** has no per-system switches: its avionics come with the IPP's and the engine's power, and every
  system is up with the displays (`Start::system` for a jet with a self test). No source names an F-35 switch per
  system; a sourced one would need the F-35's power-up page of the PCD or a flight manual's electrical chapter.
- **The warm-up** of each switch is the displays' 3 s (inferred).
- **A power loss** (main power off, the generators off line) takes every system down with it: the radar too goes to
  OFF and drops its lock, and waits for its mode key once the power is back.

#### Every control (2026-11-15)

The user: "just make all knobs in all planes act as they should". Every control of the F-16s' model is its own part
that moves, keeps its position and goes through all of its positions both ways, by one rule
(`cockpit3d_controls.gd`, the model's `controls` in `f16.json`; the F-35I's in `f35i.json`, below):

- **Where the positions come from.** The F-16's from FlightGear's own bindings of each `pick` / `knob` / `slider`
  object of the panels the build includes (`tools/f16d/cockpit3d.py` `control_of`: the property, its range, its step,
  a push button's pressed and rest values), about 200 parts; its turn or slide is FlightGear's own animation on that
  property[^fg-left][^fg-right]: 160 controls.
- **The rule.** A switch or a knob of steps: a click the next position, the last going round to the first; a drag a
  step on or back, stopping at the ends; the wheel too on a rotary of four positions or more (on a switch the wheel
  stays the view's zoom). A continuous knob (lighting, volume, brightness): the wheel and a
  drag in steps of 5 %; the HSI's heading and course knobs go round. A push button: down while held, up when let go.
  A spring-loaded switch (MPO, the TEST and RESET positions: inferred from their labels) returns to rest when let go;
  a control with a `spring` list returns to rest only from those positions and latches in the others (the F-35I's
  IPP knob).
  A guarded switch (the EPU): shut, a click lifts the cover first; shutting the cover puts the switch back to NORM.
  MASTER ARM has no cover: the model draws none.
- **Where the position is kept.** The start-up switches' in the flight model (`start.rs`, above); every other one in
  `cockpit3d.gd` `switches`, from the position the model shows it at.
- **Left out:** the trim wheels and knob and the TRIM / AP DISC switch (trim stays as it is), the throttle and the
  stick (keys, joystick and throttle hardware only), the MFDs' push buttons (their own press path). The gear lever is
  the node `GEAR_LEVER`.
- Most of these controls move with no system behind them yet ("moves; system not modelled").

The controls of a system the game has work it (2026-11-16; `f16_controls.json` `system`, `cockpit3d_controls.gd`
`_system_put`). Each switch shows its system's state every frame, so its key moves the switch too:

| control | consequence | its key |
|---|---|---|
| MASTER ARM (SIMULATE / OFF / MASTER ARM) | MASTER ARM arms; OFF and SIMULATE are safe (SIMULATE's training mode is not modelled) | Shift+A |
| LASER ARM (OFF / ARM) | ARM lets the targeting pod's laser fire; it starts OFF ([../../docs/mfd.md](../../docs/mfd.md) §9 "Modern MFDs") | Shift+L |
| EMER JETT | the emergency jettison (`player_weapons.gd` `jettison`) | Shift+C |
| ICP A-A / A-G | the air-to-air / air-to-ground master mode; the button of the mode in use returns to NAV ([../../docs/real-mfd.md](../../docs/real-mfd.md) "Master modes") | - (`]` / `[` step the stores, N is NAV) |
| MFD BRT (each MFD) | the displays' brightness, at least 10 %: one setting, so the two rockers move together | - |
| ALT FLAPS (NORM / EXTEND) | EXTEND lowers the trailing-edge flaps with the gear handle up, on the same speed schedule ([flight-model.md](flight-model.md) §9.16); it starts at NORM | F |
| STORES CONFIG (CAT I / CAT III) | the 6-DoF's CAT III limits (flight-model.md §9.11) | Alt+S (record 205) |
| MANUAL PITCH (MPO, held) | the 6-DoF's manual pitch override | Alt+M held (record 204) |
| HMCS SYM INT | at OFF the helmet display (looking off the HUD) is dark | - |
| MAL & IND LTS (held; a spring, inferred) | every lamp of the cockpit lit while there is power | - |
| MASTER CAUTION | the lamp out until the next caution | - |
| Threat warning MODE / UNKNOWN / TGT SEP (held) | the threat display's PRI / OPEN, unknowns, wider separation ([ews.md](ews.md) §2) | Alt+I / Alt+O / Alt+J |
| CMDS MODE (OFF / STBY / MAN / SEMI / AUTO / BYP) | the countermeasures' mode ([ews.md](ews.md) §4) | Shift+Y |
| CMDS PRGM (1-4; §5.13) | the manual program the CMS runs ([ews.md](ews.md) §4) | Ctrl+Y |
| CMDS CH, FL, O1, O2, RWR, JMR, MWS, JETT | the dispensers' power, the inputs that start SEMI / AUTO, JETT's flares ([ews.md](ews.md) §4) | - |
| DL (AVIONIC POWER) | the data link's tracks on the HSD and the FCR ([ews.md](ews.md) §6) | - |
| THREAT / MSL volume | the new-threat and launch tones' volume | - |

The F-35I (2026-11-16, finish list C1b): its model carries the real jet's physical controls as the research found them
([research/f35-cockpit.md](research/f35-cockpit.md) §2), 45 parts on the same rule, their positions in `f35i.json`
`controls` (`tools/f35i/cockpit3d.py` `controls()`). The 21 console switches of our own invention (lights, fuel,
oxygen, countermeasures, IFF; on the real jet these are the PCD's pages) are gone, and so are the standby display's
eight side buttons. Its systems:

| control (node) | consequence | its key |
|---|---|---|
| MASTER ARM (`MASTER_ARM`, SAFE / ARM; the labels inferred) | MASTER ARM arms | Shift+A |
| JETTISON push (`EMER_JETT`, the jettison knob's striped cap; the push inferred) | the emergency jettison | Shift+C |
| HMD rotary (`HMD_MODE`, OFF / NIGHT / AUTO / DAY) | at OFF the helmet display is dark (NIGHT / AUTO / DAY not modelled) | - |
| HMD BRT, MFD BRT rockers | the HUD's and the displays' level, 2.5 % a push (above) | - |
| ALT GEAR EXTENSION (`ALT_GEAR`, under a red guard) | the gear down when it is up | - |
| IPP knob (`START`) at START | the engine start (above) | - |
| MASTER CAUTION push-light | the lamp out until the next caution (no source shows the lamp on the real jet: kept for the game's cautions) | - |

The PARKING BRAKE switch is the flight model's (§5.7). The rest move and keep their position with no system behind
them: JETTISON's ALL / EXT / SEL, LAND/TAXI LIGHTS, HOOK, the VIDEO BRT and CONT rockers, the MFD NIGHT / DAY knob, the three radio knobs, the standby
display's knob, ALIGN and BRT, PEDAL ADJ, AUTO RECOVERY, the BYPASS / NORM / ZEROIZE knob, FCS/ENG RESET, VS BIT, the
throttle's friction and THROTTLE ACTIVE, ICC1, ICC2, CABIN PRESSURE, IPP EMER OFF (guarded), STICK ACTIVE, DEFOG, the
seat's firing handle (pulled while held; it ejects as the key does, §5.12), SAFE /
ARM / MOH and height switch, the canopy's MDC handle, ENG FIRE. The rudder trim switch is drawn but takes no mouse
(trim stays the keys'). Places and labels whose confidence is low in the research are inferred
([../../docs/f35i.md](../../docs/f35i.md) §4.2).

`modern-iaf/tests/test_controls_all.gd` takes every one of these controls in each jet: the pointer finds it, and it
goes through every position both ways, kept and shown.

Every control is seen to move (2026-11-16, finish list C4). Some of FlightGear's parts have no animation that shows
their position: its push buttons that only light, the MFDs' rockers (factor 0), the PBG TEST button (0.5 mm). The
cockpit gives each such part a move of its own about the face the eye sees (`cockpit3d.gd` `_still_controls`;
inferred): a push button, or a button latched in, goes 2 mm in; a rocker tilts 12° either way of its middle. A
stepping button shows its value by the part it sets: the ASI's bug knob (0 to 850 kt) moves the bug on the dial. Data
fixes in `f16_controls.json`: the right MFD's GAIN rocker has its own property (FlightGear's gives it the left one's),
and the EHSI's M button is a push button. The proof: `modern-iaf/tests/_controls_shot.gd` (a real render) takes
each F-16's every control through its positions and crops the part with what it moves; it prints a control whose
crops are all alike as `STILL`.

Finish list C4b (2026-11-17), the parts that proof still found alike:
- A row's own property (`f16_controls.json` `prop`, laid over the model's) is read from the store as the model's are
  (`cockpit3d.gd` `controls_props`): the M button and the right MFD's GAIN rocker are the two rows whose property is
  not the model's.
- The MFDs' inboard rockers (the left MFD's CON, the right MFD's GAIN and BRT) sit on their bezels as the outboard
  ones do. The throttle's grip stands over MAX POWER from the eye. The MFDs' inboard buttons: "The MFDs from the seat"
  below.

**The MFDs from the seat (2026-11-17).** Until then the centre pedestal between the MFDs hid each MFD's inboard column
of push buttons and its inboard rockers from the seat's eye; they were seen only with the head leaned 10 to 15 cm.
Measured: the cockpit rendered with a camera fitted to a seat-level photo of an F-16C's front cockpit[^f16c-photo]
(`tools/f16d/fit_photo.py`: the camera's place, aim and field of view solved from 30 buttons of both MFDs, the ICP's
six round buttons, the ASI's, altimeter's and ADI's hubs and the DED; residuals 2.0 px rms on the MFDs and 1.6 px on
the ICP of the photo's 360, 4 to 6 px on the dials and the DED). The photo's camera sits 13 cm aft of and 5 cm above
the seat's eye; the MFDs and the ICP stand where the model has them, to about 2 px (5 mm). Off: FlightGear's ICP
housing (`center_console`) stands 1 cm out past the ICP's face on each side and the instruments' hood under it
(`object.002`) 2 cm; on the photo the ICP's outline ends at its thumbwheels and, under the ICP's face, the housing's
and the hood's edges lie 5 px (9 mm) inside it. `tools/f16d/cockpit3d.py` `narrow_pedestal` brings both in to the
photo's: ±7.0 cm beside the ICP's face, ±6.1 cm under it down to the hood's lip over the ASI and the altimeter (the
hood's sides below frame the dials as drawn). Not changed: the seat's eye (the HUD's fit, §4), the MFDs'
and the ICP's places, the AoA indexers.

From the seat's eye, in the view the flight opens with, every push button and rocker of both MFDs is seen and
clicked but for five: the top two inboard buttons of each MFD (the left MFD's OSBs 6 and 7, the right MFD's 20 and 19)
and the right MFD's GAIN rocker beside them (and the left MFD's SYM rocker, drawn, not a control) stand behind the
ICP's lower corners and its CONT wheel. The photo shows the same: from its camera, further back, the inboard column
shows there only as a thin lit strip beside the ICP's corner. Bringing them into view from the seat would mean lowering the MFDs 2 to 3.5 cm, cutting the ICP's corners, which the
photo does not show, or lowering the eye, which cuts the HUD's picture (tested and dropped, 2026-11-18). The user,
2026-11-18: "Ok hud is more important. So have a lean button + full MFD view". Each of the five is seen and clicked
from the lean toward its MFD (Shift + Left / Shift + Right held, the head 6 cm aside) and from the full MFD view
(Shift + , / Shift + .), both in §2.

The push buttons' functions on keys: the FCR's (mode, range, EXP, submode, OVRD, scan, FZ / SP / CZ / STP), the
formats in turn by DMS left / right, the next station by `[` / `]`, LASR by L. Mouse only: SWAP, DCLT and S-J, the
format menu, the FCR's and HSD's CNTL, the HSD's range and options, the SMS's INV, stations, SGL / PAIR, interval,
pulses, PROF and PRE / VIS, the WPN's and TGP's zoom and WIDE / NARO, the TGP's STBY and CZ, RESET, DTE LOAD and FLCS
BIT.

Test: `modern-iaf/tests/test_mfd_buttons_seen.gd` (both jets: each button and rocker the first surface toward it from
the eye, and pressed by the pointer there: from the seat all but exactly the five, from the lean and from the
full MFD view every one of that MFD's; the full view's return by its key and by Esc; the F-35I's full view). Pictures and the photo overlay:
`modern-iaf/tests/_mfd_osb_shot.gd`.
- The ASI's bug, the M button and MASTER CAUTION move a few pixels at the proof's zoom: the proof compares its crops
  at full size.
- The EHSI's HDG and CRS knobs are plain round knobs: their turn shows on the EHSI, which draws the heading bug and
  the course arrow where they set them (`cockpit3d_display.gd`; 0° until turned, the jet's setting at a cold start is
  open; the shapes inferred).
- The ADV MODE button and its STBY / ACTIVE legends stand where FlightGear's Block 15 MISC panel face would cover
  them: a FlightGear `select` on a group hides the meshes in it, and the build hides the whole group, the Block 15
  face and its switch levers (`tools/f16d/cockpit3d.py`). The button
  goes 3.5 mm in and stays in while selected (FlightGear's), and STBY lights: FlightGear's sheet paints each legend lit
  beside its unlit one, and the cockpit shows the lit one (`f16_controls.json` `lamp`, `lit_uv`; `cockpit3d.gd`
  `_setup_legend_lamps`). With the Sufa's LANTIRN navigation pod, ACTIVE lights instead while automatic TF flies the jet
  ([weapons.md](weapons.md) §7.4). MAL & IND LTS lights both.
- The clock's two knobs set its time a minute a click (FlightGear's `offset-sec`, added to the time of day; the proof
  had seen only its seconds hand run).
- The proof starts each jet first (MAIN PWR, the JFS, idle): the lamps and the EHSI powered.

`modern-iaf/tests/test_switches_both_ways.gd` runs each jet's switches off and on after the Start engine command
and checks the position, the consequence, the steps done and the switch shown; on the F-16s it switches each of the
eight alone and checks its system down with its consequence, the other seven up, and the system back after the warm-up.

The pilot's notebook names each switch and its place under the step's line, and no key
([training.md](training.md) §11; the mission's `training.checklist[].where`, [data-formats.md](data-formats.md) §5).

- **The INS knob** sits on the right console aft of the eye, and from FlightGear's eye the right sill hides most of
  it; the hit test still finds it (the pointer at its place lights and clicks it). Leaning the head over the console:
  open.

The Sufa parked cold at Ramon, a real render (`modern-iaf/tests/_switch_shot.gd`, the view zoomed in, the middle of
the screen): the head turned to the switch, the pointer over it (a warm glow on the lever), then the switch clicked
and the pointer moved away. The MAIN PWR lever goes from OFF over BATT to MAIN PWR; the JFS lever from OFF to
START 2.

| | Pointer over it | Clicked |
|---|---|---|
| MAIN PWR | ![The MAIN PWR switch at OFF, lit under the pointer](pictures/cockpit/main_pwr_hover.jpg) | ![The MAIN PWR switch at MAIN PWR](pictures/cockpit/main_pwr_on.jpg) |
| JFS | ![The JFS switch at OFF, lit under the pointer](pictures/cockpit/jfs_hover.jpg) | ![The JFS switch at START 2](pictures/cockpit/jfs_on.jpg) |

`modern-iaf/tests/test_mvp.gd` runs the Sufa's and the F-35I's start-up by the mouse (`_click_control`: the head
turned to each control, the pointer's move and click pushed into the window; each control lit, each switch turned,
the card's places shown) and the Barak's by the keys' commands; `_knob` hovers, scrolls and drags the SYM wheel and
the F-35I's HMD and MFD knobs. All pass.

The F-35I parked cold at Nevatim, a real render (`modern-iaf/tests/_switch_shot.gd` with `SHOT_MISSION=2031 SHOT_SWITCHES=BATT,MFD_BRT`): the start
panel's BATT switch and the MFD BRT knob under the pointer.

| BATT switch, pointer over it | MFD BRT knob, pointer over it |
|---|---|
| ![The F-35I's BATT switch lit under the pointer](pictures/cockpit/f35i_batt_hover.jpg) | ![The F-35I's MFD BRT knob lit under the pointer](pictures/cockpit/f35i_mfd_brt_hover.jpg) |

### 5.3 The pilot's body

The user (2026-11-09): "one can look on his own belly or something". A real fighter pilot looking down sees the
chest and harness, the legs on the rudder pedals, the right hand on the side-stick and the left on the throttle.

**The body is off in every jet** (the user, 2026-12-24: "turn the pilot body off in all jets"): no 3D cockpit loads or
draws it, looking down shows the seat, the floor, the stick and the consoles. The pilot figure seen from outside stays.
`sim_settings.gd` `pilot_body` (false) is the one setting; true brings back the body described here, with its models,
its Hide keys and its cover of switches. The original game shows none either way.

The F-16s' seat, pedals, throttle and floor as they show with the body off: §5.15.

- **The body** is a MakeHuman body made with MPFB 2 (the MakeHuman system assets, CC0 1.0) in a coverall by
  Elvaerwyn (MakeHuman's Suits03 pack, CC BY) as the flight suit, with our own G-suit, harness, gloves, boots and
  kneeboard over it (`shared/extra/models/cockpit3d/SOURCES.md`). It has no head: the view is from the eye.
  `tools/f16d/pilot.py` (Blender 5.2 LTS with MPFB 2.0.18) builds it and poses it per jet: `f16_pilot.glb` for the
  Sufa and the Barak, `f35i_pilot.glb` for the F-35I, `f15i_pilot.glb` for the Ra'am, `f15c_pilot.glb` for the Baz,
  each beside a woman's (`_pilot_female.glb`: MakeHuman's female body, the same suit refitted, the same gear and pose).
  Both bodies have a lean build (MakeHuman weight 0.4).
- **Which body**: the active pilot's Gender on the Pilot screen (Man / Woman, `Settings.radio_voice()`, the pilot
  record's `voice`; the user, 2026-12-03: "It should follow the female/male in the pilot record"). Woman
  shows the woman's body, any other the man's. `Settings.cockpit_pilot_body_file` makes that choice for every
  cockpit and for the flight's preload; the body's node is named after its file.
- **The suit** reads as an IAF fighter pilot's flight suit after the IDF Spokesperson's photos of IAF crews (the
  references below): grey-green sage (about #6B7563 in daylight, inferred), the coverall's seams kept and its printed
  patches flattened away; cloth over it, ours (2026-12-04, the user: "It is rendering but like a smooth without any
  fabric"): long thin creases 3 to 8 cm apart, darkening the sheet and bent into its normal map (the coverall's own
  normal map is flat but for its badges), and a faint heather on the sheet; the material matte (roughness 0.95) and
  opaque; its own centre zip dark; a plain velcro name field on the left chest; on the upper left sleeve a zipped pen
  pocket and the flag's plain patch (no insignia). Over it the CSU-13B/P G-suit in a lighter grey-
  green: the belly's bladder and each leg from the hip to above the ankle, the knees open, a flapped pocket on the
  outer front of each thigh (the right one further out, clear of the kneeboard). The harness in pale blue-grey: the
  shoulder straps down the chest to the Koch fittings, the lap belt and its buckle, a loop round each thigh. The
  gloves grey-green Nomex (inferred: not seen in the photos), the boots black.
- **Clean edges**: every gear outline is a set of planes (a band across a limb, a wedge round it, a strap's sides and
  mitred corners). The suit is split along each plane before the faces are picked by their centres, so the edges are
  straight. MakeHuman's coverall comes in pieces (its zip, collar and pockets apart), welded where they meet; it is
  not decimated (a collapse opened tears along the zip) and keeps every face: the eye leans and turns too widely to
  cut any safely. The neck's opening is closed by a cap sunk 6 cm inside the collar, its cloth a blank part
  of the coverall's sheet at the suit's own scale. A body has about 44,000 triangles; the F-16's and F-35I's files are
  about 2.5 MB, the F-15s' 4.2 MB.
- **The pose**: MPFB's game-engine skeleton, the torso reclined as the seat (the F-16's ACES II 30°, the F-35I's US16E
  18°, the F-15I's ACES II 10°: the setup-made shell's seat, its pan 10° up at the front and its back 7° back), the neck and the head bent forward half the recline each so the head is upright, the eye on the cockpit's eye (9
  cm ahead of the head joint and 7.5 cm over it). The ankles are on the pedals and the knees out of the hip-ankle line
  by `JETS` `knee_out` (F-16 7 cm, F-35I 8 cm, F-15I 7 cm), either side of the centre pedestal and under the panel's
  lower edge. The F-15I's ankles are 1.0 m under the eye and 0.74 m ahead of it, the boots' toes about 8 cm short of the
  shell's pedals: the eye is our own (the seat's reference point + 0.795 m) and the shell's pedals lie further ahead
  than a seated pilot of this build reaches (inferred: the pedals adjusted aft); the knees sit under the lower
  panel's edge, the shins hidden in the dark footwell.
  **Clear of the cockpit** (2026-12-04, the user: "the body are passing through the central console"): `pilot.py` loads
  the jet's cockpit model and tests the body's faces against it. Each leg takes the least change that cuts nothing: the
  foot up to 6 cm across its pedal or up to 8 cm back (the pedals adjusted toward a shorter pilot), the knee in or out,
  and the leg narrowed across from the knee down, eased in over the thigh's lower two thirds (the knee well beside the
  F-16's centre pedestal is 16 cm wide; MakeHuman's coverall with the G-suit over it measured 15 to 19 cm there). Both
  legs take the narrower of the two answers. Each elbow is moved the same way; the left arm on its own at the throttle's
  rest and at each end of its travel (each a shape key), its hand also turned up to 16° on the grip, the throttle's
  lever left out away from its rest (the game moves it with the grip). The bodies are also checked half-way between (the
  game blends the keys). The hands (the gloves and the cuffs over them) and the feet within 12 cm of an ankle (the boots
  on the pedals) may touch. In every jet neither body cuts the cockpit at any of the throttle's places (the F-35I's knee
  wells and seat height: [../../docs/f35i.md](../../docs/f35i.md) §4.1 "Knee wells" and "Eye position"). The palms sit
  on the stick's and the throttle's grips (each arm solved as a two-bone chain, the hand turned
  to the grip, the fingers closed round it). Two shape keys (`throttle_idle`, `throttle_full`) hold the left arm
  re-posed onto the throttle's grip at idle and full: a turn about its pivot in the F-16s, a slide in the F-35I
  and the F-15I (`cockpit3d.gd` `_pilot_throttle`; the F-15I's levers go on aft of idle to OFF, and the idle key's
  weight goes above 1 with them). The legs never move with them. The F-15I's centre stick turns 9°
  each way in pitch and roll (about 7 cm at the grip): four more keys (`stick_0_pos` / `_neg` pitch, `stick_1_pos` /
  `_neg` roll) hold the right arm re-posed onto the grip turned that far, the hand turned with it, and the game weights
  each by the stick's turn (`_pilot_stick`); the shoulder comes forward to reach the grip between the knees (the IK
  chain from the collarbone). The F-15s' left palm lies over both throttles' heads. The Baz's
  throttles stand 14 cm further ahead than the Ra'am's and its stick 6 cm, so its pilot's shoulders are rolled forward
  (`JETS` `reach`: 15° at the collarbones, the woman's 36°, her upper back bent 15° too, as her arms are shorter) and
  roll on where a grip's travel needs it. The elbows stay out and down beside the trunk, clear of the lap and the belt.
  The palms are on the grips over the whole travel; the woman's is 1 cm short with the stick full forward. The F-35I's body is scaled to the cockpit's half
  size about the eye (`f35i.json` `scale`), the F-15I's likewise (`f15i.json` `scale`). In the F-15I the body is
  also tested against the setup-made shell (`f15i.json` `shell`, its seat, tub and pedals) when the shell lies beside
  the build's output. Its seat back lies 3 to 5 cm behind the eye, nearer than the posed torso is deep, so `pilot.py`
  `seated` clears it from the shoulders to the ribs (`JETS` `back`, the seat's face): a shoulder comes forward until its
  joint is 3.5 cm ahead of the face, the upper arm turning about its elbow, the forearm and the hand in place; the back
  is pressed flat ahead of the face and the collar's points down to 14 cm under the eye. Looking back, the seat stands
  whole behind the shoulders. The hips and the lower back sink into the cushions, out of the eye's sight.
- **The kneeboard** is strapped on the right thigh at the knee (2026-12-04, the user: "The board isn't on the knee"): a
  black plate the size of the checklist card, its centre 8 cm above the knee joint, its lower half over the knee, with a
  strap round the thigh. It is part of the body and goes with it: the checklist notebook itself is out of the cockpit
  until its key raises it ([training.md](training.md) §11).
- **The head bends forward looking down** (`terrain_view.gd` `LOOK_DOWN_LEAN`): from 25° to 60° of head pitch the eye
  moves up to 0.2 m forward, toward the head's yaw (aside, never aft: looking back and down it would undo
  `LOOK_BACK_LEAN`), and 0.06 m down, as a neck bends; the F-35I's is scaled by its cockpit's `scale`. Turned about
  the eye alone, at 60° down the eye stood over the neck opening and looked into the torso. In a cockpit with a `scale`
  the camera's near plane is 0.05 m times it, so surfaces a few centimetres from the eye stay whole. The bend and the near
  plane are the same with the body off (`Settings.cockpit_neck_bend`).
- **Where**: `cockpit3d.gd` hangs the body beside the model when `Settings.cockpit_pilot_body()` is true (Modern IAF's
  `pilot_body`; always false in the original game, docs/cockpit.md "Looking down at the pilot"). The body takes the footwell's dim fill (`UNLIT` `pilot_`), casts no shadow and hides with the head off
  the seat and on Alt + H / Alt + G. The cut model leaves the rear cockpit's footwell out of the front seat's well
  (docs/aircraft-models.md §1.4).
- **Checks**: `test_cockpit_view.gd` in each jet: by default no body and no checklist board; switched
  on, the man's body and the woman's with the Gender Woman;
  on each body the right glove on the stick's grip and the left palm on the throttle's head (the F-35I and the F-15I:
  each glove within 1.5 cm of its grip, 3 cm real; the F-15I's stick keys each move the right arm; the F-15I's left glove moves as far as the levers at OFF, idle and
  full), and the throttle's keys moving the arm only (`_legs_still`). `pilot.py`
  prints, per body, what it cuts at the throttle's rest and ends (`PILOT clear of the cockpit`).
- **Cost** on the Iris Xe (1920 × 1080, `modern-iaf/tests/_fov_shot.gd` in the F-35I, the frame's CPU + GPU time,
  60 frames each, with the body and with `SHOT_BODY=0`): ahead 17.8 / 17.5 ms at 85° and 18.3 / 17.9 ms at 100°;
  45° down 12.5 / 12.2 ms and 13.1 / 13.1 ms: at most 0.4 ms. It draws only in the cockpit view.
  Looking back (yaw −155° and 175°, 60° down, 1600 × 900, frames alternating with and without), the body with every
  face costs 0.4 ms on average over the F-35I, the F-15I and the F-16I, 0.06 ms more than one with its unseen faces cut
  away (0.2 ms at most in one view; single frames vary by more than 1 ms).
- **References** for the gear (seen in each, the colours inferred from daylight photos): IDF Spokesperson's Unit (Ori
  Shifrin), "Landing and Take-Off Exercise" (CC BY-SA 3.0, 8 Aug 2012), two IAF pilots in full gear from the front and
  the side[^iafgear]: the grey-green sage suit, the centre zip, the zipped upper-left sleeve pocket, the flag patch,
  the olive velcro chest field, the lighter G-suit with flapped thigh pockets, the pale blue-grey harness with steel
  fittings; IDF, "First Female Pilot to Fly F-16I (Sufa) Aircraft" (CC BY 2.0, 3 Feb 2010), the harness from
  behind[^iafsufa]. For the knees: the F-16 heritage flight's GoPro behind the pilot's right shoulder[^gopro] (the
  right knee, a kneeboard strapped on the thigh, ending just under the right MFD's lower edge) and the F-35 full
  mission simulator from behind the pilot[^f35sim] (the knees under the display's lower edge either side of the
  centre pedestal).

- **Over the switches (2026-11-17, the user: "I am unable to click the main power on the second traininig"):** from
  the eye turned to the ELEC panel the left glove and sleeve cover MAIN PWR on the F-16s. The body takes no click
  or hover: the click test meets the controls only (`cockpit3d_controls.gd` `at`), so a click there reaches MAIN
  PWR; the player saw no switch to click. The first lesson rings its current switch and the body is hidden while it
  covers that switch from the eye (`kneeboard.gd` `_covered`, `cockpit3d.gd` `body_covers`, `body_cue`: the body as
  posed, the left glove where the throttle's shape keys hold it); every
  cold-start lesson rings its switches, and Alt + H / Alt + G hide it there (§2). Pictures:
  `modern-iaf/tests/_body_shot.gd`; check: `modern-iaf/tests/test_lesson_clicks.gd`.

The head 45° down at the opening 85° view, the man's body on the left, the woman's on the right. A real render,
`modern-iaf/tests/_fov_shot.gd` with `SHOT_DOWN=45` (`SHOT_VOICE=1` for the woman's).

![The Sufa looking 45° down at 85°: the man's body and the woman's](pictures/cockpit/lookdown_sufa.jpg)
![The Adir looking 45° down at 85°: the man's body and the woman's](pictures/cockpit/lookdown_adir.jpg)

### 5.5 Lighting (2026-11-17, the lights audit part B; approved 17 Nov)

The F-16s' lighting controls work (`cockpit3d.gd` `_lighting`, `_update_instruments`, `ext_lights`;
`aircraft_model.gd` `_panel_lights`; FlightGear's f16.nas and F-16.xml as the source). At each control's rest, as the
model draws it, the cockpit looks as before: by day unchanged, at night the flood and the backlit labels at their
earlier level.

**The lighting panel** (right console). Each knob is continuous: OFF none, its rest as before, its full turn 2.5 times
that (linear either side; inferred).

| Control | What it does |
|---|---|
| PRIMARY CONSOLES / INST PNL | the backlit labels of the consoles / of the instrument panel and its auxiliary consoles |
| FLOOD CONSOLES / INST PNL | the warm flood on the consoles / on the instrument panel |
| DATA ENTRY DISPLAY | the DED's and the pilot fault list's brightness |
| MAL & IND LTS | BRT / DIM, sprung to its middle: every lamp but the indexers dim (half) or bright; the level stays. DIM takes only with PRIMARY INST PNL on; PRIMARY INST PNL off, FLOOD CONSOLES at full or the power off make them bright (T.O. 1F-16A-1 p. 1-155 through FlightGear) |
| NVIS / NORMAL | NVIS holds the lamps dim (inferred) and lights the flood and the backlit labels NVIS Green A, the goggle-compatible colour (below); NORMAL the warm flood and the yellow-green labels. With the night-vision goggles down: NVIS keeps the cockpit's own light out of the tubes, NORMAL lets it glare (below) |
| INDV LTG CONT | dims the AoA indexer and the AR / NWS light, BRT to a quarter at DIM (inferred) |

The cockpit's own light (the flood and the labels) shows at the cockpit's night (`cockpit.night`); by day the sun's fill
outshines it, so the knobs change nothing by day. The DED, the lamps and the HUD follow their controls by day and at
night. The interior lights work without electrical power (ours: a cold cockpit stays readable at night).

**The ICP's BRT wheel** sets the HUD's brightness (its alpha; FlightGear's hud-brt). The SYM wheel and the MFDs' BRT
rockers work as before (§5.2).

**The exterior lights panel** (left console) and the gear panel's **LANDING / TAXI** switch show on the jet's model.
MASTER feeds every light but the landing and taxi light, and the lights need the generators (FlightGear's AC buses).

| Control | What it does |
|---|---|
| WING / TAIL | the red and green wingtip and inlet lights and the white tail light; BRT, OFF, DIM (a fifth) |
| FLASH / STEADY | the position lights blink (1 s, on half of it; inferred) or stay lit |
| ANTI-COLL | the white strobe on the fin |
| FUSELAGE | the white lights on the aft fuselage; BRT, OFF, DIM (0.4) |
| FORM | the pale green formation strips (forward and aft fuselage, fin) at the knob's level; with WING / TAIL off the wingtips glow as formation lights |
| AR | the air refuelling receptacle's light at the knob's level, with the AIR REFUEL door open |
| LANDING / TAXI | with the gear down: the lamp under the nose and a SpotLight3D that lights the ground ahead (LANDING 7.5° wide, 10° below the jet's axis, 250 m; TAXI 30°, 5° below, 100 m; FlightGear's cones); no shadow |

The extra lights sit at FlightGear's spots on our F-16s (the same frame), the formation strips and the receptacle's light
at our own (inferred from photographs). They are drawn 0.3 m nearer than they are (the other jets' lights 2 m), so the
jet's own skin hides those on its far side. Only the player's jet with the 3D cockpit's controls uses the panel; every
other jet, the AI's F-16s too, keeps its navigation lights and strobe always on. The panel's rest is MASTER off: a jet
starts dark until the pilot sets the lights.

**The F-35I's exterior lights** (2026-11-25, the user on Approvals A90: "with everything off, why there are wings
lights?"). The real jet has no exterior lights panel: its light modes are set on the PCD and the throttle carries a
Lights Master button ([research/f35-cockpit.md](research/f35-cockpit.md) §2.8, §2.9 T11). The sim has the button as a
key: **Lights Master** (Alt + F6, record 258, command 302 p1 4; `cockpit3d.gd` `lights_master`) turns the wingtips'
red and green, the tail's white, the green formation strips (two on each side behind the intake's lip, one on each
fin's outer face; [docs/f35i.md](../../docs/f35i.md) §5.1) and the strobe on or off together, on the generators as the F-16's MASTER; it rests
off, so the jet starts dark. The PCD's light modes are not modelled. LAND/TAXI LIGHTS lights the lamp at the top of the
nose gear's strut, facing ahead ([docs/f35i.md](../../docs/f35i.md) §4 row 2; the descriptor's `landing_light`).

The LE FLAPS switch rests at AUTO; at LOCK its caution lights.

**The night-vision goggles** (2026-11-19, the user on Approvals A66: "night googles: as suggested"; the options O1–O4
of [research/nvg.md](research/nvg.md) §7). The Sufa and the Barak (their definitions' `nvg`, `data/planes/*.json`)
carry goggles on the pilot's helmet:

- **Down and up.** Shift + N (record 255, command 303; `terrain_view.gd` `_goggles_key`) flips them down before the
  eyes and up again, at any height. A flight starts with them up. The state is Rust's (`iaf_avionics::nvg::Goggles`,
  `IafGoggles`, held by `cockpit.gd` `goggles`). The US practice takes off unaided and flips the goggles down above
  about
  2,000 ft (research §3, second-hand); the sim leaves it to the pilot.
- **What the pilot sees** (the user's "fix", 19 November 2026). Down, the tubes' picture fills a round field 40° across
  (`iaf_avionics::nvg::FIELD_DEG`, the AN/AVS-9 class's; research §4), fixed to the head: its centre is the head's
  forward line, which the 3D cockpit's eye looks 12° below (`cockpit.gd` `VIEW_3D_LOOK_DOWN_DEG`), so the field sits in
  the view's upper part, over the HUD and the canopy, and turns with every head move (`terrain_view.gd`
  `_goggles_frame`). Below and around it the pilot sees with the naked eye: the panel in its own night lighting, as a
  pilot looks under the tubes at the instruments (research §3). Where the field overlaps the panel's top, the panel
  shows
  through the tubes. The picture is the night-vision shader of [../../docs/rendering.md](../../docs/rendering.md) §8
  with
  the late Gen III tube of today's missions, its gain set by what the field sees. It is drawn in the pilot's own view
  only (the cockpit, free look, padlock and HUD-only views; `Goggles::drawn`); an outside view shows the naked-eye
  night.
- **NVIS / NORMAL.** Down, the switch decides the cockpit's glare in the tubes (`Goggles::glare`, set every frame):
  at NVIS none, the lighting the goggles suit; at NORMAL the shader's `glare` (0.15), which lowers the tubes' gain and
  washes out the field's lower part, as one light the goggles do not suit degrades their picture (research §3). The
  glare is the same whatever the lighting panel's dimmers and the power (inferred: one level for the cockpit's light).
  The
  switch's place is the model's (the lighting panel, right console; FlightGear's F-16); NVIS also holds the lamps dim.
- **NVIS green.** At NVIS the cockpit's flood and backlit labels light NVIS Green A (`cockpit3d.gd` `NVIS_FLOOD`,
  `NVIS_BACKLIGHT`; Modern IAF's F-16s only): the colour the US goggle-lighting standard sets for the primary and
  secondary lighting, u' 0.088, v' 0.543 (research §3). It lies outside an sRGB screen's colours, so the sim shows its
  hue at the screen's edge, a blue-green (sRGB 0, 255, 166 at full level), at each light's earlier brightness. The
  lamps keep their own colours; at NORMAL the cockpit is lit as before.
- **The helmet display.** While they are down it shows no symbols (`real_hud::Input::goggles_down`): the first JHMCS
  gives the pilot the helmet display or the goggles, never both (research §2.2; inferred for the DASH). The HUD on its
  glass stays, in the tubes' green. The HMCS SYM INT knob at OFF darkens the helmet display the same way.
- **The F-35I** has none: its helmet shows the night camera instead (Alt + F7, [../../docs/f35i.md](../../docs/f35i.md)
  §4.3). Shift + N there says so in the band.

Not started (the user's pick): the exterior lights' covert mode (with the AI wingmen), white phosphor tubes and
ejection with goggles on (O5, O6, O8).

Test: `modern-iaf/tests/test_cockpit_lights.gd` (both jets: the field, NVIS green). Pictures:
`modern-iaf/tests/_lights_shot.gd`; the goggles `modern-iaf/tests/_nvg_shot.gd` (up, down ahead, down at the panel at
NVIS and NORMAL, a lit runway's halos; with the GPU time) and
`modern-iaf/tests/_nvg_final_shot.gd` (final by night at 3 nm, 1 nm and over the threshold).

#### Light through the canopy

By day a cockpit gets three lights: the sun with its shadows, the sky's ambient light, and the day fill, an emission
of 0.9 (or the jet's `day_fill`) of the full sun on every face, which keeps the panel readable in shade.

**Measured on 24 December 2026** at 08:00, looking ahead, each light rendered alone: the fill and the ambient light,
which have no direction, give 78 to 85 % of a cockpit's light in all four jets (the fill alone 48 to 57 %), and a
face in the sun is only about 1.9 times as bright as one in shade. So a knob's side is as light as its top and the
sun's patches barely show.

**What a jet can set** in its `<model>.json` (`shared/cockpit/cockpit3d.gd`; only with the cockpit in its own world,
§6.2, so the 1998 game's cockpits have none of it):

| key | what it does |
|---|---|
| `canopy_light`: [share, fill] | that share of the fill comes as a light from above and behind the pilot, on the cockpit's parts only, without a shadow map. The parts' fill is less by the same share, so a face turned to the pilot keeps its brightness and one turned away darkens. Out at the cockpit's night |
| `baked_fill`: a material's name | that material's fill is a picture of its own, its paint times the sky's light as Blender computes it inside the jet's shell. The hood shades the panel, the sills shade the consoles |
| `shell_cut`: [from, to, …] | the shell's triangles whose centres lie in one of these boxes (a pair of corners each, m, the jet's frame) are left out, where the jet's own parts open the shell: the F-15I's seat pan round its stick, both F-15s' still safety lever on the seat |
| a material named `gauge_glass` | a round instrument's glass: it adds what it reflects and draws nothing else |
| `glass_edge`: [width, darkness] | the bezel's shadow round a display's glass, over its picture; the width is a share of the glass |
| a node named `…_flat` | printed words, screw heads and glasses: too thin to shade anything, so they cast no shadow and the sun's shadow map draws fewer triangles |
| `pixel_lit`: [material names] | the large faces, lit per pixel; every other material, the shell's too, is lit per vertex (the knobs, switches, words and dials have more corners than they need). The F-15I lists its shell too: lit per vertex, the seat's few large faces lose the sun. Without it the Baz's cockpit takes about 1.6 ms more looking ahead and 0.9 ms more to the left on the Iris Xe |

The Baz sets all of them ([research/f15baz.md](research/f15baz.md) §3.3); the F-15I sets all but
`glass_edge` ([../../docs/f15i.md](../../docs/f15i.md) §4.1 "The finish").
The F-35I sets `canopy_light`, `baked_fill`, `pixel_lit` and the `…_flat` node, for its whole cockpit
([../../docs/f35i.md](../../docs/f35i.md) §4.6).

**Tested without a baked fill, 24 December 2026:** `canopy_light` at 0.45 to 0.5 on the F-15I, the F-16I and the F-35I.
The pictures before and after differ little: flat plates of one atlas, which the light does not shape by itself. The
F-16I's own file sets none.

**The daylight look** ([../../docs/rendering.md](../../docs/rendering.md) §1.11) gives the F-16s a `canopy_light` of
[0.45, 1.6], black footwells and display glass that mirrors less of the sky.

Test: `modern-iaf/tests/test_canopy_light.gd`.

### 5.6 The F-16s' canopy switch and lock lever (2026-11-18)

The user, 18 Nov 2026: "what about the fix of the canopy handle (bring it back with the right switch and yellow
thingy?)". Both F-16s' 3D cockpit has the canopy switch and the yellow canopy lock lever (the "spider") on the left
side wall under the canopy sill, just aft of the left auxiliary console and above the throttle's forward travel. They
are our own geometry, made by the model builder (`tools/f16d/cockpit3d.py` `canopy_controls`: the nodes
`CANOPY_SWITCH` and `CANOPY_SPIDER` of `f16.glb`, their fittings in the body); FlightGear's cockpit has neither.

**What the pictures show.** Pictures looked at on 2026-11-18; none is in the repo.

| picture | what it is | what it gives |
|---|---|---|
| a Portuguese F-16A, the left auxiliary console seen from inside over the left sill[^milavia-canopy] | the real jet | the lever's place (under the sill's inner edge, outboard of the gear panel's aft corner), its yellow colour, its parts: a block at the hinge, a bar down to a foot, a finger paddle aft of the block, a long leg aft to a T end; grey fittings on the sill. The lever lies down there with the canopy open (a parked display jet) |
| the same jet's throttle from above[^milavia-canopy] | the real jet | the lever's footprint beside the throttle |
| a home cockpit with the lever up, and the part on a bench[^ravico-canopy] | a builder's replica | the lever up stands level into the cockpit over the throttle's forward travel; a toggle switch under it on the wall |
| a printed replica down, half up and up[^dcs-spider] | a builder's replica | the outline seen square on; the toggle stands between the paddle's arm and the long leg, so the lever down holds it centred |

No picture shows a marking on the switch or the lever, so ours carry none. The canopy jettison T-handle is
in none of the pictures; it stands on the left side panel (§5.14). No picture of a two-seater's front cockpit wall was found; the Sufa's and the
Barak's are taken to be the single-seater's (inferred, open). The switch's positions (OPEN up, CLOSE down, sprung to
the centre) and the lever's work (down: the canopy locked and sealed, the CANOPY light out) are the builders' and a
maintainer forum's account[^f16net-canopy], second-hand; the real switch may latch at OPEN (the same builder).

**Fitted to the photo.** `modern-iaf/tests/_canopy_spider_shot.gd` renders the cockpit from the photo's own camera:
`tools/f16d/fit_photo.py <its output> <jet> canopy` solves the camera's place and turn from eleven points of the gear
and MISC panels that both the F-16A and our Block 50 panel have, with the lens known from the picture's data (18 mm
on an APS-C camera: 44.7° high); the points agree within 4.9 px rms on a picture 900 px wide. The lever's station,
its drop under the sill and its size were then fitted to the photo's lever. FlightGear's tub differs from the real one
here: its wall falls away outboard under the sill's lip, out of the seat's sight, and stands nearer the photo's camera
than the real wall. So the lever hangs from under the lip, 15° off the vertical toward the wall, where the seat's eye
sees it, and is 9 cm long with a bar and foot of 8 cm (the replicas suggest about 14 cm; inferred, ±2 cm).

**How it works** (`crates/iaf-flight` `start.rs` `Canopy`: `Up`, `Closing`, `Down`, `Locked`, `Opening`, with the
travel; `cockpit3d_controls.gd` systems `canopy_switch`, `canopy_lock`; `modern-iaf/flight/sim_flight.gd` `_canopy`
draws the travel and plays the door sounds):

| control | by the mouse | what happens |
|---|---|---|
| canopy switch | hold the click: CLOSE; press and drag up: OPEN; let go: back to the centre | the canopy runs while the switch is held (10 s for the whole travel) and stops when it is let go |
| lock lever | one click: down, the next: up | down only over a canopy fully down (else it stays up): the flight model's canopy step is done and the CANOPY light goes out. Up: unlocked, the light on |
| the lever down over the switch | a click on the switch | lifts the lever first, as a guard |
| Canopy key (Ctrl+K) | | the whole sequence, the other way from now: the canopy down, then the lever down; or the lever up, then the canopy up. A hand on the switch or a click on the lever ends it; a canopy stopped part open closes |

In the air the lever stays down, by the mouse and by the key; on the ground it lifts at any time, a hot start
included (the after-landing card opens the canopy). The door sounds play each time the canopy starts to move, whole
(4 s), so short taps of the switch overlap them; the lever makes the switches' click. The manuals and the checklist
card call the lever the canopy handle, the real jet's name for it.

The CANOPY light (`cockpit3d.gd` lamp `canopy`) is on while the canopy is off its seat or the lever is up. The Start
engine command takes every step at once: the canopy comes down, then the lever locks it. The F-35I keeps its one CANOPY
switch: closed and locked at once, the canopy coming down after it. The 1998 game's optional 3D F-16 cockpit (Extras
"Cockpit": 3D) shares the model and shows the lever down and the switch; it loads no controls, and its CANOPY light is
as before.

#### The canopy's glass by the viewer's side

The user, 3 Dec 2026: "it looks clear from inside and the tint from
outside". On all three jets, from the seat the canopy is clear in every state (shut, moving, open); from outside (the
external views, and other jets' canopies seen from the cockpit) its glass shows its tint. The seat camera draws the
cockpit's own model, and that model has no canopy glass: the F-16s' cut model leaves it out
(`aircraft_model.gd` `detailed_cockpit`), and the F-35I's lid copy keeps only the frame (`sim_flight.gd`
`_canopy_lid`). The outside model keeps its tinted glass. `test_canopy_spider.gd` checks both sides with the canopy up,
moving and shut.

The flight model (`start.rs`) holds the canopy's travel, the switch, the lever's interlock and the key's sequence
(the state machines audit's #11, 2026-11-25). The game times the travel by its own frames (`IafFlight.canopy_tick`),
so the canopy moves while the flight is frozen, stopped or crashed. A hand other than the canopy's controls that puts
the drawn canopy somewhere (a test, a picture's helper) hands that travel to the flight model
(`IafFlight.set_canopy_open`). A hot start's F-35I keeps its canopy shut when its switch goes to open (`canopy_hot`), a cold F-35I's canopy runs back up
when put shut, and the Start engine command over an open canopy records the lever up, then the lock.

Test: `modern-iaf/tests/test_canopy_spider.gd` (both F-16s by the mouse and the key; the F-35I unchanged). Pictures:
`_canopy_spider_shot.gd` (the photo's camera, the seat's view, lever up and down).

### 5.7 The fuel and brake switches (2026-11-18)

These four switches of the F-16s' 3D cockpit work. Their state is the flight model's (`crates/iaf-flight`
`sixdof/flight.rs` `SixDof::set_switch` / `switch`; the tanks in `sixdof/fuel.rs`); a click and a key both send command 270 (p1 the
switch, p2 its position, -1 the next one round; `terrain_view.gd`), and each frame the switch shows the flight model's
state (`cockpit3d_controls.gd` `FUEL_SWITCHES`).

| Switch (node) | Key | What it does |
| --- | --- | --- |
| PARKING BRAKE / ANTI-SKID (`SW_PARKING_BRAKE`; the F-35I's `PARK_BRAKE`) | Shift + G | At PARKING BRAKE the wheel brakes are held on the ground with no brake key held, as with the pedals[^fm-brakes]. A ground start begins with it set (the brake key free); the checklist card's BEFORE TAXI releases it. The autopilot releases it when it takes over (inferred). The real jet has no lamp for it: the switch shows it. |
| MASTER FUEL (`SW_MASTER_FUEL`, its guard `anim048` following it) | Ctrl + F | OFF closes the engine's fuel shut-off valve[^fm-fuel]: the engine flames out and winds down as on an empty tank (its generators off line). The throttle's idle step is refused while it is OFF (fault `no_fuel`). The Start engine command sets it to MASTER. |
| ENG FEED (`SW_KNOB_ENG_FEED`: OFF, NORM, AFT, FWD) | Shift + E (next position) | NORM: the fuel flow proportioner takes half the engine's fuel from each system[^fm-transfer]. AFT / FWD: that system's pumps feed the engine and pump fuel into the other system ("CG moves forward" / "aft")[^fm-feed], here 4,300 lb/h into its reservoir and fuselage tanks (inferred from the timings of the manual's blown-tire landing: FWD empties the forward system in about 9 minutes on the D at 4,000 lb/h from 3,000 lb remaining, leaving about 2,400 lb in the aft[^fm-fwd]; these tanks do it in 9.0 minutes with 2,400 lb left at that rate). OFF: the electric pumps stop and the proportioner still feeds the engine[^fm-feed], so the engine runs on as at NORM. A system that runs dry leaves the rest of the flow to the other (inferred). |
| FUEL QTY SEL (`FQS_sel-knob`: TEST, NORM, RSVR, INT WING, EXT WING, EXT CTR) | Shift + U (next position) | The FUEL QTY gauge's AL and FR pointers and totalizer at the selected tanks[^fm-fqs]: NORM the aft and forward fuselage fuel with their reservoirs; RSVR the reservoirs; INT WING the wing tanks (with the Sufa's conformal tanks: the "INT WING & CFT" position); EXT WING the external wing tanks; EXT CTR the centreline tank on FR (the F-16s' 300 gal tank), AL at zero; TEST 2,000 lb on each pointer, 6,000 lb on the totalizer and both FUEL LOW lights on. The totalizer shows all the fuel at every position but TEST. NORM also runs the automatic forward fuel transfer[^fm-transfer]; the knob starts at NORM. The knob is the flight model's switch `fuel_qty_sel` (command 270 p1 3), as the other three. |

**The tanks** (`sixdof/fuel.rs` `Tanks`, every 6-DoF jet). Two systems, aft (left) and forward (right), each a chain
from the engine out: the reservoir (480 lb), the fuselage tanks (A-1: 2,330 lb; F-1 / F-2: 1,410 lb), the internal
wing tank (the jet's internal fuel past the fuselage's 4,700 lb, half each: the Barak's 550 lb, the Sufa's 2,075 lb
with its conformal tank) and the external wing tank (half the wing tanks' fuel; `set_fuel_capacity`)[^fm-tanks]. Fuel
moves down each chain toward its reservoir, so a chain empties from its far end, the reservoir last[^fm-transfer]. The
centreline tank (the F-16s' 300 gal tank; its fuel `set_fuel_capacity`'s second figure, stores.gd `tank_fuel_centre`)
feeds both systems and empties before the wing tanks, as EXT FUEL TRANS at NORM (inferred: simulator forums say so,
read only through a search engine's quotes, second-hand[^dcs-extfuel]); the switch's WING FIRST position is not
started. With one wing tank and the centreline tank, the wing tank's rolling moment is scaled by all the external fuel
left, so it lightens while the centreline tank burns (an inferred simplification of `tank_share`). The
F-16D's automatic forward transfer, at NORM: on with the forward fuselage fuel under 1,500 lb and the aft heavier by
more than 900 lb, off at 750 lb[^fm-transfer]. The FWD and AFT FUEL LOW lights: the reservoir under 250 and 400 lb (the
D's figures)[^fm-low], or the knob at TEST. The tank jettison (`jettison_tanks`) takes the dropped tanks' own fuel: the
internal tanks and a tank still aboard keep their capacity and fuel. Bingo stays on the total: the real jet's NORM counts the fuselage fuel, the same here since the
fuselage tanks empty last. The original game's model keeps its one tank: the gauge at NORM shows half its internal fuel
on each pointer, FWD FUEL LOW below 800 lb and AFT below 500 lb in all (`fm.rs` `fuel_gauge`, `fuel_low`).

**The STORES CONFIG caution light** (`iaf-avionics` `cockpit3d.rs`, `caution_stores_config`) lights while the STORES CONFIG
switch is off the load's category: the light shows "STORES CONFIG switch is in incorrect position or loading category
in SMS software disagrees with actual GP/STORE/LINE loading category"[^fm-stores]. The category is the stores', as the
stores management set counts them (`crates/iaf-avionics` `stores.rs` `Stores::loading_category`): CAT III with an
air-to-ground store or a 600 gal tank on a pylon, else CAT I, and it follows the stores as they are released or
jettisoned. The real list is in the -1-2 stores supplement, which is not public; the flight manual counts air-to-air
missiles and 370 gal tanks with their pylons as category I[^fm-cat]; the rest is inferred. The light, as the other
cautions, lights MASTER CAUTION. Modern IAF's F-16s only: the 1998 game's 3D F-16 cockpit keeps it dark.

The original game's optional 3D F-16 cockpit shares the table: its flight model has none of these switches, so they
move only, as before.

Test: `modern-iaf/tests/test_fuel_brake_switches.gd` (the Barak: the parking brake holds and releases, ENG FEED OFF
keeps the engine running and FWD moves fuel aft, MASTER FUEL flames the engine out, the gauge's readings at NORM, RSVR,
INT WING, TEST and EXT CTR, the FUEL LOW lights, the STORES CONFIG light), `test_switches_click.gd` (the clicks'
commands), `crates/iaf-flight/tests/sixdof.rs` (`the_parking_brake_holds_the_jet`, `master_fuel_off_flames_the_engine_out`,
`eng_feed_and_the_fuel_quantity_selector_work_over_the_tanks`), `sixdof/fuel.rs`'s own tests and `crates/iaf-avionics`
`stores.rs` `the_loading_category_follows_the_air_to_ground_stores`.

### 5.8 DRIFT C/O and the display knobs (2026-11-18)

The ICP's DRIFT C/O switch, its CONT wheel and the two MFDs' CON, GAIN and SYM rockers of the F-16s' 3D cockpit work.

| Control (node) | Key | What it does |
| --- | --- | --- |
| DRIFT C/O switch (`drift`: WARN RESET, NORM, DRIFT C/O) | Shift + J (DRIFT C/O and NORM), Ctrl + R (WARN RESET) | DRIFT C/O centres the HUD's flight path marker laterally on the boresight, and the pitch ladder and the cues drawn on the marker with it; NORM shows the marker where the jet goes, drift included[^fm-drift]. WARN RESET puts out the HUD's flashing FUEL cue (the fuel under the bingo) and silences the repeating "Altitude" voice warning[^fm-warn]; each comes back when its condition ends and comes again (the fuel above the bingo and under it again, the jet above ALOW and under it again; inferred). WARN RESET springs back to NORM, and a DRIFT C/O switch moved to WARN RESET passes NORM. The switch starts at NORM. |
| CONT wheel (`cont`) | Ctrl + H (a step down, round from the bottom to the top) | Turned down, the glow round the HUD's symbols rises toward the symbols' own level (0.22 to 0.6 of it): the symbols' edges wash out. Full (its rest) the HUD as before. On the real jet the wheel sets the contrast of the HUD's infrared picture[^fm-icp], which the sim does not draw: this is a stand-in on the symbols (status: partly). |
| CON rockers (`MFD1_MFDButtonCon` left, `MFD2_MFDButtonCon` right) | Shift + 7 (left), Shift + 8 (right) | That display's contrast on the 3D cockpit's screen (the full-MFD view shows the page as drawn): full at rest; turned down, the display's black lifts toward grey (up to a quarter of white added under the page, at the display's brightness; inferred), the other display unchanged. |
| GAIN rockers (`MFD1_MFDButtonGain` left, `MFD2_MFDButtonGain` right) | Shift + 9 (left), Shift + 0 (right) | That display's sensor picture: the radar's ground map (the FCR's A-G picture) and the pod's or the weapon's video, at the rocker's position over its rest (FlightGear's range 1 to 2.5, rest 1.5: the picture as before; inferred), the other display unchanged. |
| SYM rockers (no node: the model has none; the real MFD's is at the top right, dash-34 fig. 1-26) | Shift + F10 (left), Shift + F12 (right) | That display's symbols (the real formats' lines and legends) at the rocker's level: full at rest, a step a quarter down; the sensor pictures under them unchanged. The MFD RESET MENU's SBC entries keep and give back SYM with BRT and CON ([../../docs/mfd.md](../../docs/mfd.md) §9). |

A click moves the 3D control; the DRIFT C/O switch sends command 252 (p1 6, p2 the position), and its key the same
(p2 -1 flips NORM and DRIFT C/O, 0 WARN RESET). The knobs' keys send command 271 (p1 0 CONT, 1 / 2 the left / right
CON, 3 / 4 the left / right GAIN, 5 / 6 the left / right SYM; p2 0 a step down, round from the bottom to the top, 1 / -1 a step up / down;
`terrain_view.gd`), which steps the knob in the cockpit's one store of positions (`cockpit3d.gd` `DISPLAY_KNOBS`,
`step_knob`). The marker and the FUEL cue are the Real HUD's (`crates/iaf-avionics` `real_hud` `Panel::drift_co`,
`RealHud::warn_reset`; the voice in `flight_sounds.gd` `warn_reset`). The original game's optional 3D F-16 cockpit moves
these controls only; its WARN RESET springs back to NORM as on the real switch.

Test: `modern-iaf/tests/test_display_knobs.gd` (the Barak: DRIFT C/O by its key, WARN RESET puts the FUEL cue out, CONT,
the left CON and GAIN, each display its own), `test_switches_click.gd` (the DRIFT C/O switch's click),
`crates/iaf-avionics` `real_hud::f16` (`drift_cut_out_centres_the_marker`, `warn_reset_puts_the_fuel_cue_out`).

The directions of these controls and of §5.7's four were checked from the pilot's eye (`_controls_shot.gd`, 18 Nov):
PARKING BRAKE up at 1, MASTER FUEL up at MASTER, ENG FEED and FUEL QTY SEL turning clockwise through their labels in
order, DRIFT C/O up at DRIFT C/O and down at WARN RESET, the rockers pressed at their arrow's end as they rise. None
was reversed.

### 5.9 The controls that moved only (2026-11-19)

The user, 18 November 2026: "How much of our controls actually controls?" and "Prefer finishing things before moving
to new things". The status data (`f16_status.json`) listed 47 F-16 controls that moved and did nothing. These work
the system the sim has behind them; each is a click on the 3D control (no new keys). `cockpit3d.gd` `_systems` reads
the switches each frame; F-ACK and ALT GEAR are table rows with a `system` (`f16_controls.json`).

| control (node) | what it does |
|---|---|
| OXY QTY test (`SW_TEST_OXY`, held) | the LIQUID OXYGEN pointer runs toward 0 (2 L a second, inferred); below 0.5 L OXY LOW and MASTER CAUTION light; let go, the pointer returns and the light goes out[^fm-oxy] |
| EPU (`SW_EPU`, OFF / NORM / ON) and its guard (`SW_EPU_COVER`) | ON runs the EPU; NORM, and OFF in flight once it was at NORM since take-off, runs it when the main and standby generators are off line in flight (the engine stopped, or both generators failed); the guard shut puts the switch at NORM[^fm-epu]. Running: EPU run lit; AIR lit while it is commanded; HYDRAZN lit while the engine is below 80 % rpm (inferred from the EPU check[^fm-epu-check]), and EPU FUEL falls from 100 % over 10 minutes; with no hydrazine left it runs only on bleed air. EPU GEN and EPU PMG light while it is commanded and not running (inferred). "Off line" is the engine below the generators' 52 % (the 6-DoF; the original model keeps the battery's power as the test). In the air the running EPU keeps the displays and the avionics up with the generators off line (since 2026-11-25, `IafFlight.set_epu`, [training.md](training.md) §7.2); its pressure is not a separate source: the jet keeps its hydraulics as before |
| HORN SILENCER (`horn_silencer`) | the LG warning horn sounds with TO/LDG CONFIG's gear condition (below 10,000 ft and 190 kt, descending faster than 250 ft a minute, a leg not down and locked); the button silences it until that condition ends[^fm-horn]. The horn is our own tone (800 Hz, a quarter second on and off; inferred), `flight_sounds.gd` `gear_horn` |
| ALT GEAR handle (`alt-gear`) | pulled, the gear comes down when it is up (command 14, as the F-35I's ALT GEAR)[^fm-horn] |
| GND JETT ENABLE (`SW_GND_JETT`) | at ENABLE the emergency and selective jettisons work on the ground too (`player_weapons.gd` `gnd_jett`)[^fm-wow] |
| VOICE MESSAGE (`voice-msg-switch`) | INHIBIT silences every Betty call (`flight_sounds.gd` `vms_inhibit`)[^fm-vms] |
| F-ACK (`f-ack`) | acknowledges the pilot fault list's page: its messages leave the PFLD and their FLCS FAULT, ENGINE FAULT or AVIONICS FAULT light and MASTER CAUTION go out; the system codes stay while the fault does. Pressed with nothing left to acknowledge, it recalls every active fault to the list, their lights staying out; a fault no longer reported is forgotten[^fm-pfld] (`cockpit.gd` `pfl_acked`) |
| COMM 1 knob (`COMM1_KNOB`) | the radio calls' volume, nothing at OFF[^fm-audio]; at the position the model shows it at, the game's level (inferred) |
| ILS knob (`ils-vol-knob`) | at OFF the ILS receiver is off: no ILS on the HUD or the ADI[^fm-audio]; turned up, the localizer's Morse identification ([sound.md](sound.md) §1.13) |
| TACAN knob (`tacan-vol-knob`) | at OFF the TACAN is off: no TCN bearing or range on the EHSI[^fm-audio]; turned up, the station's Morse identification ([sound.md](sound.md) §1.13) |
| INTERCOM knob (`intercom-knob`) | the threat warning tones' level, over their own THREAT and MSL knobs[^fm-audio] (partly: the AIM-9's tone keeps its own) |
| MAX POWER (`SW_MAX_POWER`) | nothing: the switch is inoperative on the real jet too[^fm-maxpwr] |
| ALT REL (`alt-rel-button`) | the alternate to the stick's WPN REL button[^d34-altrel]: its press and release are the release key's (commands 64 and 65), so it releases the selected weapon, and in selective jettison the selected store |
| threat display's BRT (`IFF_button`, FlightGear's `f16/ews/rwr-int`, 0.2 to 2) | the azimuth display's light times its position (FlightGear's contrast on its display; inferred); it starts at FlightGear's 1, the light as before |
| IFF IDENT (`EYEBROW_LEFT_iff`, the left eyebrow) | its release sends command 255, Alt + K's: the transponder replies with IDENT for 18 s and the DED's CNI page shows `I` ([ews.md](ews.md) §8) |

The lamps and gauges they drive work too: EPU run, AIR, HYDRAZN, EPU GEN, EPU PMG, OXY LOW, EPU FUEL and LIQUID
OXYGEN.

These stay "moves only", each with its reason in the status data: AB RESET / ENG DATA, PBG test, TANK INERTING, COMM
2, the clock's elapsed-time button, LEFT HDPT, ENGINE ANTI-ICE, the two ANT SEL switches, the KY-58's four knobs and PLAIN / CIPHER, the nuclear consent switch and its cover, the
ICP's WX and FLIR rocker, EXT FUEL TRANS, and the CMDS's JMR, O1 and O2 (parked, or no system behind them);
the HUD's TEST switch (ON the first of four test patterns, STEP the others, OFF the normal symbology[^d34-hudtest]: no
picture of the patterns is public, so none is drawn) and GPS power (the GPS corrects the INS's errors[^fm-gps]; the
sim's INS has none, and the GPS bombs take their own fix). The RF switch works: QUIET keeps the TFR in LPI, SILENT
stops it ([weapons.md](weapons.md) TFR). The autopilot's PITCH and ROLL
switches work (§5.10).

Test: `modern-iaf/tests/test_move_only_wired.gd` (the Barak on the ground: OXY QTY, the EPU at ON, GND JETT, VOICE
MESSAGE, COMM 1, INTERCOM and ILS at OFF, F-ACK and recall, the horn's loop, ALT REL's release, the threat display's
BRT).

### 5.10 The autopilot's switches (2026-11-19)

The user, 18 November 2026: "yes but I guess the real autopilot will need an investigation and impl like real thing?".
The F-16's own autopilot is modelled from its flight manual ([research/f16-autopilot.md](research/f16-autopilot.md)):
the PITCH switch (ALT HOLD / A/P OFF / ATT HOLD) engages it, the ROLL switch (HDG SEL / ATT HOLD / STRG SEL) picks the
roll mode, and the PITCH switch springs back to A/P OFF, with no line over the flight, when a condition holds it off. The
model's node `roll-hold-switch` is PITCH and `pitch-hold-switch` is ROLL (FlightGear's names, the other way round; its
properties are right). Both are rows with a `system` (`f16_controls.json`: `ap_pitch`, `ap_roll`), so a key moves the
switch too. The EHSI's heading marker is HDG SEL's heading; the EHSI's steerpoint is STRG SEL's; AIR REFUEL at OPEN
holds the autopilot off.

| key | control |
|---|---|
| Shift + 2 / Shift + 3 | PITCH a step up (toward ALT HOLD) / down (toward ATT HOLD) |
| Shift + 4 / Shift + 5 | ROLL a step up (toward HDG SEL) / down (toward STRG SEL) |
| Shift + I (held) | the stick's paddle switch: the autopilot interrupted, a TF fly-up held off |
| Shift + 6 | TRIM/AP DISC, NORM / DISC; the MANUAL TRIM panel's switch moves with it |
| Ctrl + L | FLCS RESET; the FLT CONTROL panel's switch |
| Shift + F1 | AIR REFUEL, OPEN / CLOSE (the F-35I: its refuelling door, shown on the PCD's FUEL portal) |
| Shift + F2 | the stick's NWS A/R DISC MSL STEP button as A/R DISC: the boom disconnects |

**What the pilot sees** (the user, 2026-11-25: no line over the flight for the autopilot, [front-end.md](front-end.md)
§8). Each change shows on the jet's own cue, as the flight manual gives it:

| event | the real jet's cue | in the sim |
|---|---|---|
| the autopilot drops out or will not engage | the PITCH switch springs to A/P OFF; the manual gives no light or tone for it (inferred from its silence[^fm-135]) | the switch springs back |
| TRIM/AP DISC at DISC | the switch's own position on the MANUAL TRIM panel; no light (inferred from its silence[^fm-131]) | `SW_TRIM_DISC_50`, clickable, follows the key |
| A/P FAIL | FLCS FAULT and MASTER CAUTION, FLCS A/P FAIL on the fault list[^fm-3112] | as the real jet |
| FLCS RESET acted | spring-loaded to OFF; RESET puts the FLCS warning, FLCS FAULT and MASTER CAUTION lights out and clears the fault list if the fault has gone[^fm-134] | `SW_FLCS-RESET`, clickable, springs back; the fault list's A/P line goes |

The two switches were part of the console's body (FlightGear leaves TRIM/AP DISC to its trim script and FLCS RESET
unanimated): `tools/f16d/split_control.py` cuts them out (its header has the commands), turning across the console as
their FlightGear neighbours do. The F-35I has no autopilot of its own in the sim (the A key's only), so none of these
apply to it.

FLCS A/P FAIL and FLCS A/P DEGR are lines of the pilot fault list (`iaf-avionics` `cockpit3d.rs` `FAULTS`, flags 32 and 33 after
the damage flags: `cockpit.gd` `pfl_flags`), so they light FLCS FAULT and MASTER CAUTION and F-ACK acknowledges them.

Test: `modern-iaf/tests/test_f16_autopilot.gd`.

### 5.11 DED DATA and DEPR RET (2026-11-19)

The HUD remote control panel on the right console has eight switches in two rows: VV/VAH, ATT/FPM, DED DATA and DEPR
RET on top; VELOCITY, ALT, DAY / AUTO BRT / NIGHT and TEST below. FlightGear's console models all eight in those places,
but it turns DED DATA by a script and DEPR RET not at all, so `tools/f16d/cockpit3d.py` leaves both in the console's
body. After a build `tools/f16d/split_control.py` (its header has
the commands) cuts each lever out of the body, as the DAY / AUTO BRT / NIGHT switch (`HUD_MODE`): the nodes
`deddata-switch` and `depr-ret-switch` of `f16.glb`, each turning 35° a step about its base like its neighbours, the
top position forward. Their records (property, three positions, modelled at the middle) are in `f16.json` `controls`
beside their neighbours'; `split_control.py` writes only the turn, so a rebuild needs both records added again.

| Control (node) | Key | What it does |
| --- | --- | --- |
| DED DATA (`deddata-switch`: DED, PFL, OFF) | Alt + D (the next position, round) | DED repeats the DED's five lines low in the HUD, PFL the pilot fault list's, OFF neither ([ufc.md](ufc.md) §4) |
| DEPR RET (`depr-ret-switch`: STBY, PRI, OFF) | Alt + R (the next position, round) | STBY shows the standby reticle, PRI the manual bombing mode's primary reticle, each lowered by the RET DEPR wheel ([weapons.md](weapons.md) §9) |

Both are rows of `f16_controls.json` with a `system` (`hud_ded`, `hud_depr`): a click sends command 252 as the key does
(p1 4 or 5, p2 the position), and each frame the switch shows `cockpit.gd` `hud_panel`, so a key moves the switch too.
They start where `hud_panel` starts: DED DATA at OFF, DEPR RET at PRI. The original game's optional 3D F-16 cockpit
shows them on the same model; there, as its other HUD panel switches, they stay as modelled (no clickable controls,
and command 252 needs the UFC).

Test: `modern-iaf/tests/test_radar_cold.gd` `_hud_panel` (a click on each moves its setting and changes the HUD).

### 5.12 The controls and lamps that moved only, round two (2026-11-25)

The user, 18 November 2026: "How much of our controls actually controls?" and "Prefer finishing things before moving
to new things". The controls and lamps below had a system in the sim behind them and work it. Each is a click on
the 3D control (no new keys); the F-35I's are rows of `f35i_controls.json` with a `system`
(`cockpit3d_controls.gd` `_system_put` / `_system_state`), the F-16's lamps `iaf-avionics` `cockpit3d.rs`.

| jet | control or lamp (node) | what it does |
|---|---|---|
| F-35I | firing handle (`EJECT_HANDLE`) | with the seat at ARM each pull is one of the E key's three presses (within a second of the one before: a stray click never fires the seat); at SAFE or MOH it moves only[^mb-seat] (the key ejects at any position) |
| F-35I | SAFE / ARM / MOH (`SEAT_SAFE`) | ARM lets the handle fire the seat; SAFE on a cold jet (parked, engine off: the table row's `cold`), ARM on a hot or airborne start; the card's SEAT – ARM and SEAT – SAFE tick from it |
| F-35I | LAND/TAXI LIGHTS (`LAND_TAXI`, OFF / TAXI / LAND) | the taxi or the landing light, as the F-16 panel's (`cockpit3d.gd` `ext_lights` with `land_only`: the F-16's other panel lights stay hidden on this jet): the lamp on the nose gear's strut and its cone on the ground, with the gear down at night and on the generators; the navigation lights and the strobe follow the Lights Master key (§5.5 "The F-35I's exterior lights") |
| F-35I | JETTISON (`JETT_SEL`, ALL / EXT / SEL) | what EMER JETT drops (`player_weapons.gd` `jett_select`; the knob starts at ALL): ALL every station but the A-A missiles, EXT the external stations (the bays' stay), SEL the selected store's stations, as the F-16's selective jettison |
| F-35I | COM A (`COM_A`) | the radio calls' volume, none at its stop, the game's level where the model shows it (0.5; inferred, as the F-16's COMM 1) |
| F-35I | AUTO RECOVERY (`AUTO_RECOVERY`) | OFF silences the "Pull up" call (`flight_sounds.gd` `gcas_off`; the call is the automatic recovery's lineage, inferred); partly: the automatic fly-up is not modelled |
| F-35I | IPP EMER OFF (`IPP_EMER_OFF`, guard `IPP_EMER_OFF_GUARD`) | the first click lifts the guard; the press shuts the IPP down (command 211 off, as the IPP switch at OFF) |
| F-35I | ENG FIRE push-light (`lamp_eng_fire_0`) | the push fires the extinguisher (command 73, the X key; inferred: no photo shows the light) |
| F-35I | VIDEO BRT, VIDEO CONT (`VIDEO_BRT`, `VIDEO_CONT`) | each push a step of the helmet's picture, the night camera's and the DAS video's (`terrain_view.gd` `helmet_video_adjust`): brightness the level its gain aims at (0.55 ± 0.05 a step), contrast its curve (× 1.2 a step), five steps each way (inferred) |
| F-35I | the guards of ALT GEAR, ENGINE and IPP EMER OFF | status works: a guard's real job is to gate its switch |
| F-16 | ANTI SKID caution | lit with the brakes failed (damage 5, BRAKES FAIL): "a malfunction affecting braking performance"[^fm-antiskid] |
| F-16 | STBY GAINS (the FLCS panel's four lights) | lit with the air data failed (damage 11): the FLCS on its standby gains, the fault list's STBY GAIN, "dual air data failure"[^fm-stbygain] |
| F-16 | AR RDY | lit with AIR REFUEL at OPEN and hydraulic system B up: "the AR slipway door is open and the system is ready"[^fm-arrdy] (the door's hydraulics inferred); out while the tanker's boom is latched and while DISC is lit |
| F-16 | AR/NWS | lit on the ground (the nose wheel steering) and while the tanker's boom is latched in the receptacle (2026-11-25; [research/air-refuelling.md](research/air-refuelling.md) §5) |
| F-16 | AR DISC | lit for 3 s after the boom's disconnect, then RDY again (2026-11-25; research/air-refuelling.md §5) |
| F-16 | AIR REFUEL switch | a row with a `system` (`air_refuel`): OPEN opens the door (`terrain_view.gd` `refuel_door`, command 296 on Shift + F1), and the external tanks hold their fuel while it is open (the 6-DoF's `Tanks::ext_hold`) |

A lesson's failures ([training.md](training.md) §15) light the same lamps (`cockpit.gd` `failure_flags`, read by
`iaf-avionics` `cockpit3d.rs`): the fire ENG FIRE and OVERHEAT, a failed engine ENGINE, a hydraulic system HYD/OIL PRESS
and its gauge at zero, the generators MAIN GEN and STBY GEN (so ELEC SYS), the standby gains STBY GAINS and the FLCS
light; their fault list lines light FLCS FAULT, ENGINE FAULT and AVIONICS as any other. The EPU's automatic start
(`_epu`) also sees both generators failed, and the `gen_epu` failure takes the automatic start away: only the switch
at ON runs it. ALT GEAR also tells the flight model the handle is pulled (`IafFlight.set_alt_gear`), the one way down
with hydraulic system B lost. On the F-35I the fire lights its ENG FIRE light and the ICAWS's ENG FIRE, its generator
ELEC FAIL, the standby gains FCS DEGD (`pcd_formats.gd` `DAMAGE_CAUTIONS`).

The F-16's checklist card checks its speed brakes too: "Speedbrakes – cycle, then closed" ticks once they were seen
open and are closed again, "Speedbrakes – closed" after landing once closed (`card.gd` `speedbrake`).

These stay as they are, each with its reason in the status data:

- F-35I, moves: COM B and C/BUR (the radio calls are on COM A), the SFD's knob, ALIGN and BRT (true altitude, no
  drift, no brightness of its own), PEDAL ADJ, HOOK (no hook in the sim and no source for its cockpit indication),
  ZEROIZE, FCS RESET (the sim's flight control faults are battle damage), VS BIT, the throttle's friction and THROTTLE
  ACTIVE, STICK ACTIVE (the keys' and the joystick's), ICC1, ICC2, MDC, SEAT HEIGHT (the eye's
  height is the lean keys'), MFD NIGHT / DAY (the sim dims the display at night by itself). Partly: the HMD knob's
  NIGHT / AUTO / DAY act alike, ENGINE's MOTOR and BATT's RESET move the switch only.
- F-16, lamps lit in the lamp test only: RADAR ALT (the radar altimeter does not fail; the flight manual gives the
  light no condition), NWS FAIL (the steering does not fail), SEAT NOT ARMED (the cockpit model has no ejection safety
  lever; the seat is the outside model's one mesh, with no handle either: the E key ejects), IFF (no mode 4), the ECM
  panel's eleven (its programs are not modelled, and the model lights them only all together), FLCS FAIL A-D (the
  battery does not fail), the marker beacon (no beacons), HANDOFF, AFT NOT ENGAGED, BUC, EEC,
  FUEL/OIL HOT, INLET ICING, NUCLEAR and the blank legends.
- The F-16's card: Oxygen (the regulator starts at ON, §5.14), IFF, trim (the sim has the roll trim only) and the ejection safety lever stay read and
  acknowledged.
- The mouse (status.md, the notebook's open line): the throttle's OFF stays the keys' (Shift + 1, the user, 15 Nov:
  "shouldn't be able to move the throttle or stick from the mouse"); the toe brakes are the keys' and the joystick's
  as the stick, and PARKING BRAKE is a click on both jets.

Test: `modern-iaf/tests/test_gap_controls.gd`.

### 5.12.1 ENG CONT, MANUAL TF FLYUP, HANDOFF, SYS TEST and the lamps' legends (2026-12-27)

FlightGear draws these four in its panels' bodies or as lamps. `tools/f16d/split_control.py` cuts the two switches and
the guard out as parts of their own; the two buttons take the click on their lamps' faces.

| control | the real jet | in the sim |
|---|---|---|
| MANUAL TF FLYUP (FLT CONTROL panel) | DISABLE: no fly-up protection in manual terrain following; ENABLE: protection, for a detected failure too[^to-flyup] | the Sufa: the navigation pod's manual fly-up (`nav_pod.gd` `man_flyup`), as Shift + F9; the Barak's pod has no TFR, so the switch moves only |
| ENG CONT (ENG & JET START panel, guarded) | PRI; SEC: the secondary engine control, the SEC caution on, the afterburner inhibited, 70 to 80 % of military thrust, the nozzle closed[^to-sec] | as the real jet: three quarters of military thrust (`jets.rs` `F16_SEC_THRUST`, the middle of the range), and the SEC caution with MASTER CAUTION (`cockpit3d.rs` `Lamp::Sec`); PRI brings the afterburner back. With the gear handle down or the wheels on the ground the idle thrust is twice the normal one[^to-sec] (`Jet::sec_idle`) |
| HANDOFF (threat warning) | open; the function is inferred ([ews.md](ews.md) §1): the dash-34's panel has no HANDOFF[^d34-rwr] | a click moves the diamond to the next threat, as Alt + Y; when its light comes on in flight is open (the F-16 MLU pilot's guides, tapes M1 to M3, do not say[^mlu-ho]) |
| SYS TEST (threat warning) | open; the receiver's self test is inferred ([ews.md](ews.md) §1) from the dash-34's panel, whose button is BIT[^d34-rwr] | a click shows the test pattern, as Ctrl + I; lit meanwhile |

**The legends.** The words on the warning, caution and indicator lamps are drawn as type at 10 px a millimetre
(`f16_legends.webp`, made by `tools/f16d/legends.py`), in the places, words and colours of FlightGear's sheets.
`cockpit3d.gd` `_sharp_legends` lays them on the lamps in Modern IAF; the 1998 game's 3D cockpit keeps FlightGear's.

**The Barak's panel sheet** (`barak_panels.webp`: the gear, CMDS, threat warning, MISC, FUEL QTY SEL and INSTR MODE
panels) is turned to linear values at load in Modern IAF (`_materials`), as the model's other sheets hold them, so
these panels have the tone of the ones around them, as in the Sufa.

Tests: `modern-iaf/tests/test_controls_systems.gd`, `test_sim_nav_pod.gd`.

### 5.13 The CMDS panel's PRGM knob (2026-11-25)

The real CMDS panel has two rotary knobs side by side under its switches: PRGM (BIT, 1, 2, 3, 4) and MODE (OFF, STBY,
MAN, SEMI, AUTO, BYP) (FlightGear's panel art; inferred to follow the real panel). The PRGM knob selects the program, 1 to 4, that MAN, SEMI and AUTO run[^cms-guide]. FlightGear's
Block 50 panel paints both knobs on its sheet, but models only the MODE knob; its MODE knob also turned 60° a step
over marks 30° apart, so it pointed one mark off and stopped at MAN. After a build `tools/f16d/cmds_knobs.py` (its
header has the command and the measurements) fixes both:

- PRGM: the node `PRGM_50_knob` of `f16.glb`, the MODE knob's mesh placed over the painted PRGM knob. It turns to the
  painted marks 1 to 4 (`f16.json` `animations`, a table), and it shows program 1 when no program is set.
- MODE: 30° a step, all six positions.

| Control (node) | Key | What it does |
| --- | --- | --- |
| PRGM (`PRGM_50_knob`: 1, 2, 3, 4) | Ctrl + Y (the next program, round) | the program that MAN, SEMI and AUTO run ([ews.md](ews.md) §4) |
| MODE (`MODE_50_knob`: OFF … BYP) | Shift + Y (the next position, round) | the dispenser's mode ([ews.md](ews.md) §4) |

Both are rows of `f16_controls.json` with a `system` (`cmds_prgm`, `cmds_mode`): a click turns the knob a position on
(4 goes round to 1), the wheel and a drag a position either way, and each frame the knob shows the CMDS's state, so
the key turns it too. Its stops are 1 to 4; BIT is a painted mark, as the sim's CMDS has no built-in test.
The original game's optional 3D F-16 cockpit shows the PRGM knob at 1 and the MODE knob at its modelled position.

Test: `modern-iaf/tests/test_sim_ews.gd` `_cmds` (the knob shows the key's program; turned to 4 and back, the program
follows).

### 5.14 The cabin's air, oxygen, fog and the canopy jettison (2026-12-23)

The user, 23 December 2026, on the F-15I's cabin systems: "2 also need to be done for F16s/F35?". The F-16s, the F-35I
and the F-15I share one system, `crates/iaf-flight/src/sixdof/ecs.rs` `Ecs`; what differs per jet is the `ecs` record of
its `airframe.json` ([docs/adding-a-plane.md](../../docs/adding-a-plane.md)). The common rules (the cabin's schedule,
hypoxia, the fog, the temperature) are in [docs/f15i.md](../../docs/f15i.md) §4.1 "ECS and oxygen". A control is a row of
the cockpit's control table with the system `sys:<switch>`; `IafFlight.cabin()` gives the gauges, lamps and the view what
they show. Only a jet the player flies has the system: an AI jet's crew never lacks oxygen.

**The F-16s** (T.O. GR1F-16CJ-1[^fm-ecs])

| Control (node) | What it does |
|---|---|
| AIR SOURCE (`AirSource_knob`: OFF, NORM, DUMP, RAM) | NORM keeps the cabin on its schedule; DUMP lets the pressure out and keeps the conditioned air; OFF and RAM have no bleed air: no pressure, and no air on the canopy; RAM also clears smoke (flight-model.md §9.29) |
| TEMP (`TEMP_knob`: TEMP OFF, AUTO) | AUTO holds 18 °C, the middle of the manual's 10 to 26.7 °C; TEMP OFF gives air of 1.7 °C. FlightGear's knob has two positions, so MAN is not modelled |
| DEFOG (`DEFOG`, a slide) | under a quarter of its travel the canopy can fog (in a descent, the glass still cold from height); above, it clears in 30 s, from three quarters on in 8 s (inferred) |
| supply lever (`PBG`: PBG, ON, OFF) | OFF shuts the oxygen; PBG acts as ON |
| diluter (`O2`: NORM, 100 %), emergency lever (`EM-NO-TE`: EMER, NORM, TEST MASK) | how fast the crew draw the liquid oxygen |
| OXY QTY (`SW_TEST_OXY`, held) | the pointer runs to 0 and OXY LOW lights below 0.5 l |
| CANOPY JETTISON (`CANOPY_JETT`) | the canopy flies off, both seats stay; the CANOPY light comes on, the cabin has the jet's altitude. The F-15I's handle works only with the canopy closed and locked (its definition's `ecs.jett_locked`) |

- The converter holds 5 l and two crew draw on it, by the hours of the manual's figure 1-72; under pressure the figure
  gives no hours, so ours are 0.56 of the 100 % ones (inferred, the F-100D table's share). The regulator's pressure gauge
  shows 75 psi, and 0 with the converter empty.
- OXY LOW lights below 0.5 l, CABIN PRESS above a 27,000 ft cabin. The voice has no call for either.
- Both F-16s carry liquid oxygen, as their shared cockpit's LIQUID OXYGEN gauge. The real Sufa's system is open: the
  Block 50/52+ list names an on-board oxygen generating system as an option[^w-f16var].
- DEFOG and CANOPY JETTISON stand outboard of the left console, where the manual's figure 1-3 (sheet 2, items 13 and 17)
  draws them. FlightGear's cockpit has neither; `tools/f16d/side_controls.py` adds them to `f16.glb` after each build
  (its header has the command). Their sizes and the handle's stripes are read off the drawing (inferred).

**The F-35I.** Open sources give these facts, and the sim has no more than them:

- The power and thermal management system cools and pressurises the cockpit, supplies the pilot's oxygen and helps to
  defog the canopy[^ie-ptms]; in an emergency ram air cools the cockpit[^hon-ptms].
- The oxygen comes from an on-board generator that the integrated power package (IPP) powers, with a backup supply[^w-f35].
  Losing the IPP "means loss of OBOGS, cabin pressurization, cooling functions"[^usaf-ipp].
- The seat's maker lists no canopy jettison ([research/f35-cockpit.md](research/f35-cockpit.md) §2.7), so there is none.

| Control (node) | What it does |
|---|---|
| CABIN PRESSURE (`CABIN_PRESS`: DUMP, NORM, ALTN) | DUMP lets the pressure out and clears smoke (flight-model.md §9.29; inferred); NORM and ALTN hold the schedule (ALTN's meaning and the schedule inferred) |
| DEFOG (`DEFOG`, a slide) | as the F-16s' (inferred) |
| IPP EMER OFF (`IPP_EMER_OFF`), or the IPP switch at OFF | shuts the IPP down: no cabin pressure, no air on the canopy, the backup oxygen; the IPP switch at ON brings them back |

The backup oxygen takes over by itself and does not run out: its duration is open. The jet shows no oxygen or cabin
message: the real ones' wording is open. The electro-hydrostatic flight controls have no central hydraulic circuit to
fail, so the F-15I's level sensing has no counterpart.

**A normal flight is never punished.** Every start (cold, hot, in the air, a lesson) finds the switches where the
start-up checklist leaves them: oxygen ON and NORM, AIR SOURCE or CABIN PRESSURE at NORM, TEMP at AUTO, DEFOG at
mid-range. An engine failure alone never fogs the canopy of a jet with a DEFOG lever;
the cabin of any jet then climbs and cools to the outside air's, and a line says "The cockpit is cold".

Not started: AIR SOURCE's effect on the external tanks' transfer, the canopy's seal, the g-suit's air, the wind and drag
without a canopy, the emergency oxygen bottle, DEFOG MAX's three minutes of full heat.

Tests: `modern-iaf/tests/test_jets_cabin.gd`, `ecs.rs`. Pictures: `modern-iaf/tests/_jets_cabin_shot.gd`.

### 5.15 The F-16s' seat, pedals, throttle and floor (2026-12-24)

With the pilot's body off (§5.3) the front seat and the footwells are in view. `tools/f16d/seat.py` puts them into
`f16.glb` after each `tools/f16d/cockpit3d.py` build (its header has the command); the Barak and the Sufa share them, as
they share the cockpit. The 1998 game's 3D cockpit (Extras) uses the same file and shows them too.

- **The seat** (`SEAT`) is FlightGear's ACES II, whole, with the lap belts and the shoulder harness laid on it, ours.
  Colours after photographs of F-16 cockpits[^seat-tw][^seat-efka][^seat-ohj]: black wool on the pan, a sage-green
  back cushion, grey metal, grey-blue webbing. The cut exterior model leaves its own front seat
  out (`aircraft_model.gd` `detailed_cockpit`). FlightGear's side plates stand 4 cm lower here, clear of the gear handle
  when it is down, as the Twenthe photograph shows it.
- **The cost** on the Iris Xe is 0.2 ms ± 0.1 over the exterior's own seat: the mean of both jets looking ahead, down
  and back at 1920 × 1080, a single view −0.1 to 0.4 ± 0.25. The seat has 7,000 triangles; with 16,000 a look down or
  back cost 0.4 to 0.8 ms.
- **The sheet** (`seat_sheet`, 2048²) is in the file as BC7 blocks (`tools/plane/glb_ktx2.py --bc7`, 5.6 MB). The other
  sheets become BC1 at the parse, whose steps are 12 % apart at this sheet's dark greys: plain paint came out in blotches.
- **The ejection handle** (`EJECT_HANDLE`), yellow and black between the legs, is clickable: three pulls within a second
  eject, as the E key.
- **The safety lever** on the seat's left stands down, at ARMED, as in flight[^fm-lever]. It does not move, and SEAT NOT
  ARMED lights in the lamp test only.
- **The rudder pedals** (`PEDALS`) are FlightGear's, with a grooved foot bar as the Twenthe photograph shows it. They do
  not move: the real ones sense force[^fm-lever], and the PEDAL ADJ knob is a fixed part of the panel.
- **The throttle**: grey grooved buttons on a satin black grip, on a grey arm.
- **The floor** is plain grey painted metal with a row of rivets along each side.

The photographs show European and US jets, one of them a trainer. Open, because no open photograph shows it: an Israeli
F-16's seat cloth and belts, and the pedals from close by.

[^seat-tw]: "Last 3 F-16's Twenthe Airbase 4th june 07 (7079147223)", Wikimedia Commons, CC BY 2.0,
    https://commons.wikimedia.org/wiki/File:Last_3_F-16%27s_Twenthe_Airbase_4th_june_07_(7079147223).jpg
[^seat-efka]: "F-16D cockpit at EFKA", Wikimedia Commons, CC BY-SA 2.0,
    https://commons.wikimedia.org/wiki/File:F-16D_cockpit_at_EFKA.jpg
[^seat-ohj]: "F16 ohjaamo", Wikimedia Commons, CC BY 3.0,
    https://commons.wikimedia.org/wiki/File:F16_ohjaamo.jpg
[^fm-lever]: T.O. GR1F-16CJ-1, pages 1-161 and 1-162 (the seat); section I, "Rudder Pedals": "The rudder
    pedals are force-sensing units".

### 5.16 The F-16s' small details (2026-12-30, on its branch until the user approves it)

The Sufa's and the Barak's front cockpit has screws, worn edges, plates of different greys, glass that mirrors, fittings
on the right wall and folds in the seat. `tools/f16d/details.py` makes them beside `f16.glb` (its header has the command) and
`shared/cockpit/cockpit3d_details.gd` adds them to the finished cockpit. Every place, size, label and clickable area
is `f16.glb`'s own. `f16.glb` itself is not written, and the 1998 game's cockpit does not load the details.

| Detail | What it is | Photographs |
|---|---|---|
| Screws | Heads with worn slots at the plates' corners, over the sheets' painted ones | [^seat-tw][^det-fc] |
| Plate edges | A worn line on each outer edge, a thin shade where plates meet | [^seat-tw] |
| Greys | Each plate its own grey (`PLATES`), read from the photograph beside the caution panel's | [^seat-tw] |
| Dust and scuffs | Dust in the corners and on the consoles, fine scuffs in the paint, never on a label, a dial or a display | [^seat-tw] |
| Glareshield | The edge rubbed to its yellowish primer, a cable bundle with a clip behind each eyebrow panel | [^det-nm][^det-fc] |
| Glass | The dials' covers and the displays mirror the canopy frame, the sky and the pilot, by day only | [^det-nm] |
| Right wall | Wrist rest and its bracket, arm rest on its strut, a lug and a turnbuckle on the sill, the utility light on its green hose | [^seat-efka][^seat-ohj] |
| Seat | Folds in the cloth and across the belts | [^seat-tw][^seat-efka][^det-nm] |

- **The plates' wear** is one sheet (`f16_wear.ktx2`, 2048², BC7) on the model's baked-light coordinates, drawn in the
  baked light's own pass (`cockpit3d_light.gdshader` `worn`), so it adds no draw. It changes dark paint only: light and
  coloured parts, and so every label, keep their colour. A control keeps its own grey and
  has no dust, only half of the wear on its edges.
- **The screws** multiply the lit paint below, so they take its light, shade and night.
- **The seat's folds** are in a sheet of their own (`f16_seat_folds.ktx2`), which takes the place of the model's.
- **The mirror picture** (`f16_glass.png`) is rendered from this cockpit and its pilot. It fades with the daylight and is
  off at night.
- **The cost** on the Iris Xe at 1920 × 1080, 4× MSAA, the world not drawn, is 0.35 ms as measured, looking ahead and
  looking down (the GPU at 67 to 70 % of its full clock); at the full clock, 1.35 GHz, 0.21 and 0.24 ms. The glass is
  about half of it. The textures and meshes take some 13 MB of graphics memory (computed from their sizes).
- **To switch it off** for a fault search: `IAF_SAFE=details` (front-end.md, the safe names).

Left out: the loose leads and the bag of the Twenthe photograph and the loose wiring of the Asian Aerospace one, which are
a parked or opened jet's. Open: no open photograph shows an Israeli front seat this close, so the wear is that of the
European and US jets above.

The manuals' pictures that show this cockpit, to be taken again once the look is approved: in
`modern-iaf/manuals/pictures/f16` and `f16d` every picture without a `d_` name, and `d_hud_lock`; in `game` and
`game-he` `flight_band`, `flight_mfd_view`, `flight_pause`, `flight_accomplished`, `notebook_radio`, `notebook_raised`
and `notebook_training`.

Tests: `modern-iaf/tests/test_cockpit_details.gd`. Pictures and the GPU time: `modern-iaf/tests/_cockpit_details_shot.gd`.

[^det-fc]: "Fighter cockpit", GeertBoogaard, Wikimedia Commons, public domain,
    https://commons.wikimedia.org/wiki/File:Fighter_cockpit.jpg
[^det-nm]: "General Dynamics F-16A Fighting Falcon Cockpit FrontPanel Wide Cold War NMUSAF 26Sep09 (14620247703)",
    Valder137, Wikimedia Commons, CC BY 2.0,
    https://commons.wikimedia.org/wiki/File:General_Dynamics_F-16A_Fighting_Falcon_Cockpit_FrontPanel_Wide_Cold_War_NMUSAF_26Sep09_(14620247703).jpg

### 5.4 The AoA probe (2026-11-11, from the user's Mac)

On the ground the AoA gauge and the indexer jumped about: the 6-DoF's α is the angle of the body's velocity, which
is near zero and turns every way at a standstill. The jet's probe reads nothing useful there: the F-16's flight
manual, as quoted on a forum, bases every AoA indication on 0° with the nose gear's weight on wheels, the
transmitters being unreliable at slow speed[^dcs-wow]. The 6-DoF's indicated AoA (`sixdof/flight.rs` `probe_aoa`)
rests at 0° below 60 kt calibrated (`PROBE_MIN_KT`, inferred: the source gives the weight-on-wheels rule, no
airspeed) and follows the flow above it through a 0.25 s lag (`PROBE_TAU`, inferred), so the needle holds at taxi
speed. The flight state's `aoa` (the 3D cockpit's tape, the indexer, the HUD, the recording) is that value; `alpha`
stays the true angle.

Modern IAF only, by the flight model rather than a Settings switch: the original model's α is a smoothed state of
its own that does not jump on the ground, so the original game is unchanged. `test_mvp.gd` `_roll` checks 0° below
30 kt and a moving AoA within 1° of the true one from 150 kt.

## 6. Tests and pictures
- `modern-iaf/tests/test_cockpit_no_panel.gd`: the profile on the sim's own cockpit dirs (`iaf-sim own`'s), the Sufa, the
  Barak and the F-35I: no panel art loaded, every display file from the sim's dir, the 3D cockpit in the jet's own
  model, the MFDs or PCD drawing into their screens, the HUD and the RWR scope drawn, an F-key snap turning the head,
  Hershey Simplex (`HUD_FONT`) on the HUD's texts and the screens.
- `tests/godot/_cockpit3d_shot.gd` with `C3D_SIM=1`, run with `--path modern-iaf`: the same in a real render, a free
  flight 1,500 m over the Negev west of Beersheba heading 060° (ahead, left, right, down, back and more;
  `C3D_HOUR=22` the night; `C3D_JET=f35i` the F-35I).

### 6.1 The pictures (taken 2026-12-01, the F-35I's 2026-12-27)

Each picture: ahead, left (80° left, 30° down), right; back, down (25° down; the F-35I's 20°), and the F-35I's back over the left shoulder.

![The Sufa by day](pictures/cockpit/sufa_day.jpg)
![The Sufa at 22:00](pictures/cockpit/sufa_night.jpg)
![The Barak by day](pictures/cockpit/barak_day.jpg)
![The Barak at 22:00](pictures/cockpit/barak_night.jpg)
![The F-35I by day](pictures/cockpit/f35i_day.jpg)
![The F-35I at 22:00](pictures/cockpit/f35i_night.jpg)

What each view shows, against the cockpit photos the docs use (docs/f16i.md, docs/f35i.md, docs/cockpit.md
"3D cockpit"):
- **Ahead (the F-16s):** the HUD's symbology in Hershey Simplex on the combiner, both MFDs live, the ICP, the DED and
  the RWR scope; no 2D art. As the photos: the frame, the ICP over the two MFDs. The HUD's light (§5.1) shows: by day
  the P43 green at the day level; at night the night level, with the flood light and backlit labels on.
- **Left and right (the F-16s):** the side consoles under the canopy sill, with the side-stick on the right console. As the photos' consoles; the panels are FlightGear's flat sheet (no depth
  in the knobs).
- **Back (the F-15s):** past the headrest, which starts 4 to 14 cm behind the eye: the head leans 15 cm toward the
  side looked to, 10 cm up and 10 cm forward (inferred; `f15i.json` and `f15c.json` `look_back`), blended in from 90°
  to 150° of head yaw as the F-16s' `LOOK_BACK_LEAN`; the camera's near plane is 5 cm there, so the headrest is whole.
- **Back (the F-16s):** the seat's headrest, the rear cockpit's helmet, the clean wing (the free flight carries no
  stores), the canopy frame.
- **Down (the F-16s):** the whole front panel, the gear panel left of the centre pedestal
  and the side-stick on the right console. The standby ADI ball is the model's.
- **The F-35I:** the panoramic display (TSD, radar and TFLIR portals over four windows), the helmet's symbology
  over the whole view (its thin green over bright sand is faint, as a real helmet display by day), the side consoles
  with the stick and throttle, the standby display. The back view shows the seat's headrest and straps.

The displays' maps and the RWR glyphs against their references (the RWR sheet beside the 1998 one, docs/rwr.md §4;
the TSD map's reference picture in §8):

![The Sufa's colour HSD with the OSM map (the Dead Sea ahead), the Barak's green HSD as it was before slice 6 (today's Barak draws the Sufa's colour HSD, [avionics-plan.md](avionics-plan.md) B3), the F-35I's TSD (the coast and borders as lines)](pictures/cockpit/maps.jpg)
![The RWR glyphs: the 1998 sheet and ours, slot by slot](pictures/cockpit/rwr_glyphs.png)

### 6.2 The cockpit at the origin (2026-11-09, the Mac play test's finding 25)

The flight's world is in 32-bit floats about the flight's start (`terrain_view.gd` `world_origin`), so far from the
start every vertex of the cockpit rounds to the step of the jet's position, which the eye 0.5–1 m away sees: the whole
cockpit jumped against the eye ("the entire cockpit shakes", the user on the Mac). The sim draws the cockpit-view
model (with the 3D cockpit, the HUD glass, the stores and the lights on it) in its own world about the origin
(`shared/cockpit/cockpit_origin.gd`, `Settings.cockpit_at_origin()`; the original game keeps it in the flight's world):
- a SubViewport the size of the screen draws that world through a camera that copies the flight camera's place and
  turn in the rig (the head look, the ground clamp), its projection (`cockpit.gd`'s frustum with its offset) and the
  rig's attitude, so the world's directions are the same in both and the sun needs no turning;
- that world's sun copies the flight's direction, colour and energy every frame (one shadow map over 8 m: the canopy
  frame, the HUD and the seat on the panel); its environment copies the flight's once a second (the sky's ambient
  light) without fog, tonemap or glow;
- its picture, linear and untonemapped with its alpha, is laid over the flight's 3D view by a full-screen quad drawn
  last in that view (`cockpit_composite.gdshader`), so the flight's auto exposure, tonemap and anti-aliasing apply to
  the cockpit as before, and the clouds, rain and effects stay outside the canopy; the picture itself is drawn at
  full size with MSAA 4× and no FXAA whenever the flight uses TAA or an upscaler (FSR 1, FSR 2, MetalFX): their
  output loses the alpha, and an opaque cockpit picture lays black over the world (seen on Linux with TAA alone, FSR 1
  alone and FSR 2,
  2026-11-12; on the Mac with MetalFX, 2026-11-11); the frame rate with the player's settings stayed within the
  run-to-run noise (32–42 fps either way on the Iris Xe); the 2D layers (the HUD symbology,
  the night vision goggles) lie over both as before; the quad is on the clouds' layer, which the EO sensor's camera
  leaves out, so the TV picture on the MFD shows no cockpit;
- a second quad hides the flight's world where that picture is opaque (`cockpit_mask.gdshader`), so the ground behind
  the panel is not shaded: 6–8 ms of the Iris Xe's frame, the picture the same
  ([rendering.md](../../docs/rendering.md) §1.10);
- the HUD's clip and the screens' clicks project through that world's camera (`cockpit3d.gd` `camera`), the wingtip
  vapour takes the cockpit's place in the flight's world (`terrain_view.gd` `vapour_state`).

The lights of the flight's world (flares, the muzzle flash, airbase lamps) do not reach the cockpit (inferred: the
cockpit is lit by the sun, the sky and its own flood and panel lights).

Measured by `modern-iaf/tests/_cockpit_shake_probe.gd` (a real render of mission 2012 at 1920 × 1080 on the Iris Xe,
the flight model stopped, the rig moved 0.5 mm a frame D km from the start, 40 frames; the pixel change is the mean
grey-level change between successive frames):

| D | camera ↔ cockpit moved, before / after | panel pixel change per frame, median / max, before | after |
|---|---|---|---|
| 0 | 0.25 mm / 0 | 0.47 / 1.99 | 0 / 0.49 |
| 15 km | 1.1 mm / 0 | 1.14 / 6.8 | 0 / 0.004 |
| 30 km | 3.1 mm / 0 | 0 / 10.5 | 0 / 0.004 |
| 60 km | 4.4 mm / 0 | 0 / 15.5 | 0 / 0.011 |

The worst frame-to-frame change 60 km out, 8× brighter (left: in the flight's world, the cockpit jumps as one piece;
right: in its own world, the cockpit black; what changes there is a terrain tile loading and the info line), and the
view there in both (the same frame):

![The worst frame step 60 km out, before and after](pictures/cockpit/origin_step_60km.jpg)
![The view 60 km out, before and after](pictures/cockpit/origin_view_60km.jpg)

**Cost** (the same probe, the GPU time each viewport takes, 120 frames at the start): before, the flight's viewport
18.8–19.4 ms; after, the flight's 14.3–15.9 ms and the cockpit's 7.7–8.9 ms, so about +4 to +5 ms a frame on the
Iris Xe. Of the cockpit's, MSAA 4× (as the flight's) is about 3.2 ms, its shadow 1.5 ms, the sky's ambient 1 ms
(each measured off once). Kept: MSAA for the panel's printed labels.

- Tried and dropped (2026-11-11, look batch 1 item 3): FXAA in place of MSAA 4× in the cockpit's viewport.
  `modern-iaf/tests/_cockpit_aa_probe.gd` (the Sufa on Ramon's runway, 1920 × 1080, Iris Xe, two interleaved rounds)
  measured the cockpit's viewport at 6.85 / 7.02 ms with MSAA 4× and 4.47 / 4.47 ms with FXAA: 2.4–2.6 ms saved, the
  flight's viewport unchanged (13.2–13.4 ms). The rule was to keep it only within one grey level of today on the HUD
  and the panel's text. The panel's text missed it: the ICP's keys differ by 6.2 levels on average (33 % of their
  pixels by more than one, 12 % by more than eight), the gauges by 3.1 levels (29 %, 7 %); the HUD glass 0.8 levels
  (4 %). Zoomed, FXAA leaves the keys' outlines stair-stepped and blurs their small labels.

### 6.3 The cockpit sharp with Upscaling (2026-11-17, the Mac play test of 15 Nov; the steady grey 2026-11-18)

With Upscaling Quality or Balanced the flight's 3D view renders at 0.77 / 0.67 of the window and is scaled up; the
composite (§6.2) lays the cockpit inside that view, so its labels, displays and lamps came out as soft as the world.
While the view is upscaled, `cockpit_origin.gd` lays the cockpit's picture a second time, at the window's
resolution, on a canvas layer under every other one (`cockpit_sharp.gdshader`, layer −2: the rain on the canopy, the
cloud whiteout and the goggles at −1 stay over it):
- the composite stays as it is: the flight's auto exposure still counts the cockpit, and at the cockpit's outline
  the layer blends by the picture's alpha over the upscaled view, so the world seen past the canopy frame, the HUD
  glass and the seat is the view's own;
- the layer tone maps the picture itself: a minimal AgX taken as gamma 2.2 and encoded as sRGB, with the flight's
  adjustments (brightness, contrast, saturation), fitted to 400 cockpit pixels of a day render at 0.015 rms;
- the flight's exposure of each frame is measured: a grey of known light (0.18) stands in the view's top left 8 × 8
  pixels, and the layer reads its middle back and looks its exposure up in a table (`exposure_lut`, the tone map
  inverted for that grey); the layer fills that corner (16 pixels of the window) with the view's colour next to it;
- the grey is solid geometry at the near plane that holds still on the screen (`cockpit_probe.gdshader`), so it
  writes the corner's depth and motion vectors and a temporal upscaler keeps the corner's own history; the composite
  draws the same grey over it as the view's last thing. Drawn by the composite's transparent quad alone (17 Nov) the
  grey had the motion of the world behind it: MetalFX temporal mixed the sky into it while the head turned, and the
  cockpit flashed white (docs/rendering.md §3.2). The layer appears 4 frames after the grey (`SETTLE`: on a switch
  into the cockpit the corner's history is the grey's by then);
- Upscaling off draws neither the layer nor the grey: the view is as before. The original game's 3D cockpit (Extras
  "Cockpit": 3D) is drawn in its own world too while Upscaling is on (`terrain_view.gd` `_spawn_cockpit`), so it gets
  the same layer.

The backlit labels' pass (`cockpit3d_backlight.gdshader`) adds its light as a premultiplied colour of no cover
(alpha 0), so the picture's alpha stays whole and the panels at night cover the ground in the composite, with
Upscaling off too.

Measured with `modern-iaf/tests/_cockpit_sharp_shot.gd` (the Sufa on Ramon's final, 1920 × 994, Upscaling Quality,
Iris Xe, 20 s each, two interleaved rounds): the flight's viewport 19.37 / 19.09 ms GPU without the layer and
19.59 / 19.29 ms with it (+0.2 ms), the frame 27.72 / 27.35 ms and 27.95 / 27.52 ms.

Measured with `modern-iaf/tests/_cockpit_flash_shot.gd` on the user's Mac (M4 Pro, 2026-11-18, a real window of
1920 × 1080, the Sufa, a 15 s head pan from the lesson's start, then the layer taken away for 20 frames and back): the largest change of the cockpit's mean brightness
from one frame to the next, and the frames over 0.04.

| lesson | Quality, MetalFX temporal | Quality, MetalFX spatial | Upscaling off |
|---|---|---|---|
| 1 (`ramon_startup`) | 0.0136, 0 | 0.0151, 0 | 0.0128, 0 |
| 2 (`ramon_takeoff`) | 0.0149, 0 | 0.0175, 0 | 0.0136, 0 |

With the transparent grey of 17 Nov the first lesson under MetalFX temporal gave 0.158 and 7 frames; the grey as the
window showed it ran from 0.38 to 0.78 then and runs from 0.42 to 0.51 now (the auto exposure's own travel). Frame
cost: the Mac holds its 60 Hz with and without the layer (the hidden window is capped there, so a difference under
the cap is not measured); the Iris Xe at Quality, 10 s each, two interleaved rounds: 15.67 / 14.21 ms GPU without the
layer, 14.29 / 14.17 ms with it.

- Tried and dropped (2026-11-17): the picture's detail carried onto the upscaled view by the ratio of the two over a
  small box (no exposure needed). By day it matched; at night the box's mix of bright labels and black panel gave the
  labels a halo and a washed panel, and its 9 + 9 taps cost +3 ms. A bisection for the exposure in every pixel cost
  +4.7 ms; the table does it once.

## 7. Open
- The F-16s' HUD field (§4) is sized to fit the 3D combiners, smaller than the real HUDs' 20° × 13.5°.
- The gun cross's place under the boresight (inferred).

## 8. Display data

Each jet's cockpit dir holds only what the 3D cockpit's screens draw. Nothing in it comes from the original game's
cockpit folders: the map is OpenStreetMap data, the art is our own drawing. The data lives in
`modern-iaf/data/planes/_shared/cockpit/` (the map and the art, the same for every jet) and
`modern-iaf/data/planes/<jet>/cockpit/` (the jet's layout); `iaf-sim own` compiles both into
`converted/own/cockpits/<jet>/`, the folder the shared readers take as the cockpit dir
([data-formats.md](data-formats.md) §14). The layout has no `"Shared"` key, so every file is read from that folder.

| file (compiled) | read by | what it is | jets | size |
|---|---|---|---|---|
| `rwrsymb.png` | `cockpit.gd draw_rwr_symbols` (the RWR scope) | the RWR glyph sheet: 17 slots of 10 × 10 at scale 4 (40 × 680), green on transparent | the F-16s' RWR scope; the F-35I's copy is not read (its threat display, `pcd_formats.gd` TWD, writes the same codes as text in the display font) | 3 KB |
| `adi.png` | `cockpit.gd _draw_adi`, `lens_adi.gdshader` ([LENHORIZON]) | the attitude ball, 128 × 128 at scale 4 (512 × 512) | all three (the F-35I's layout has no [LENHORIZON], so it never reads it) | 8 KB |
| `map.json` | `cockpit.gd _load_tsd_map` → `IafMapClip` (Rust, `map_clip.rs`: moved, culled, cut to the window and triangulated in one call a draw; the PCD's outlines moved and culled) → the HSD (`f16_mfd.gd`), the TSD page (`mfd.gd`), the PCD's TSD (`pcd_formats.gd`) | the TSD map's polygons (EMF-JSON) in the sim's UTM frame | all three | 186 KB |
| `isr.png` | `mfd.gd _isr` (the GM picture under the radar's MAP mode) | land lit, water black, 640 × 832 at 640 m a pixel; its frame is the layout's `MAPFRAME`, which `iaf-sim own` adds | all three | 7 KB |
| `mfds.png` | `mfd.gd _blit` (the 1998 pages' tiles, range and compass sprites), `hud.gd` (the 5 × 5 font, the gun pipper) | the MFD atlas, 264 × 924 at scale 4 (1056 × 3696) | all three | 50 KB |
| `cockpit.json` | `cockpit.gd load_cockpit` | the layout (§4) | all three | 1 KB |

The real formats (the F-16's MFDs, the F-35I's PCD) draw their own vector symbology on a black screen; they take no
background picture from the cockpit dir. The MFD atlas serves the 1998 pages and HUD, which the sim does not show; it
is there so a page or HUD that reaches for it finds our own art.

### MFD atlas

The original `mfds.bmp`'s layout (docs/mfd.md §1), so every source rect the readers cut maps the same: 13 tiles of
132 × 132 (the blank page, RWR, stores, A-A radar, TSD, MAP, FLIR, GMT, TV and four unused) and the sprites in the
corner (the gun pipper, the NAV list's arrows, the 5 × 5 font, the range numbers, the compass letters). Ours: black
screens with rounded corners, the marks in the MFD green (0, 255, 0), labels in our own pixel font (4 × 5 glyphs and a
blank column: A–Z, 0–9 and `. : + - %`; the range numbers 3 × 5, the compass letters 5 × 7). The ground map's fan and
the sensor pages' video box are transparent, so the picture under them shows, as through the original's colour key.
Source: `tools/modern-iaf/cockpit/mfds.svg`.

### RWR glyph sheet

The slots keep the original sheet's order (docs/rwr.md §4, docs/mfd.md "RWR"), so `RWR_GLYPH` maps a type code to the
same slot. The symbols follow the F-16's AN/ALR-56M: a threat shows as its number or letters, an airborne emitter
under an inverted V (the "hat")[^uoaf]; the US tables may differ from the IAF's F-16s[^uoaf]. Which symbol each
type shows:

| slot (y) | type codes | ours | 1998 |
|---|---|---|---|
| 0–40 | 290, 300, 310, 320, 330 (SA-2, -3, -5, -6, -8) | 2, 3, 5, 6, 8 | the number in an octagon |
| 50 | 340 (Hawk) | HK (inferred) | H in an octagon |
| 60 | 360, 380, 390 (gun-dish radar, ships) | A (inferred) | two chevrons |
| 70 | 350 (AAA) | A (inferred) | A |
| 80–110 | 150, 160, 180, 170 (MiG-21, -23, -29, -25) | 21, 23, 29, 25 under the hat | the same |
| 120 | 120, 200 (F-4) | F4 under the hat (inferred) | 4 |
| 130, 140 | 110, 100 (F-15, F-16) | 15, 16 under the hat | the same |
| 150 | 130, 190 (Kfir, Mirage) | M2 under the hat (inferred) | C |
| 160 | 140 (Lavi) | U, an unknown airborne radar, under the hat (inferred) | L |

The glyphs are strokes of a 4 × 6 grid font in the ALR-56M display's green (inferred). The F-35I takes the same sheet:
its threat display's symbols are open. Source: `tools/modern-iaf/cockpit/rwrsymb.svg`.

### ADI ball

The texture `lens_adi.gdshader` samples: columns 64 the centre, the 128 rows 360° of pitch, the horizon at row 62,
nose up toward row 0. Ours: grey sky over black ground with a white horizon, a pitch line every 10°, longer and
numbered (3, 6) every 30°, a ring at the zenith and a crossed ring at the nadir; the lines black on the sky and
white on the ground (the F-16 ADI's grey over black, inferred from cockpit photos). The sim's 3D cockpit draws its
own ADI ball in the model; this file serves a cockpit layout with a [LENHORIZON] section. Source:
`tools/modern-iaf/cockpit/adi.svg`.

### TSD map

The original's map shows the sea and lakes navy, Israel light grey and every other land dark grey. Ours keeps those
colours and adds two greys for the West Bank and Gaza, with OpenStreetMap's geography[^osm]. The data covers both
theatres: the sim's (the UTM 36N box `sim_terrain::BOX`, [terrain.md](terrain.md) §2; 33.08–36.84° E, 29.38–34.04° N)
and the 1998 game's map frame (29.65–38.35° E, 26.99–36.62° N through the georeference), cut at 29.5–38.5° E,
26.85–36.75° N; and the Epic Fury map east and north of that box, to 56.0° E and 41.2° N ([terrain.md](terrain.md)
§18; 10 December 2026): its land from the same land polygons and its lakes from the Geofabrik extracts setup keeps
(Iran, Iraq, Syria, Jordan; the same tags and sizes), each cut at its part of the box, so the theatre's part stays as
it was, ring for ring. Lakes in countries with no extract on disk (Lake Van in Turkey, Sevan in Armenia) are land. In
the sim each point is in UTM 36N, the sim's world X / Y, and each outline is cut at the theatre's and the Epic Fury
map's boxes together (`compile_map`, `Frame::sim`), so the map ends with its background where the ground ends. The
GM picture keeps the theatre's frame: east of it the GM page shows no ground. The original game takes the same map as an
Extras option (Briefing map on Modern, docs/front-end.md §8 "Modern map"): setup's `extras` step compiles it into the
1998 frame (`sim_cockpit::extras`, `Frame::original`), and copies the RWR sheet and the ADI ball for its F-16's real
MFDs (docs/mfd.md §9). Its GM picture takes the terrain from the original's `isr.bmp` (the same 640 × 832 frame): each
land pixel of ours the original's green, the channel the GM page shows; each water pixel dark.

![The TSD map: the original's, ours before the West Bank layers, ours now; the lower row over Israel](img/tsd_map.jpg)

The picture shows each map in longitude / latitude over the theatre (the original's through its frame's corners, so
its edges are approximate); the lower row is Israel, the West Bank and the Golan.

The layers, in paint order:

| layer | colour (RGB) | what it is (OSM) |
|---|---|---|
| `land` | dark grey 137, 136, 135 (the original's) | every land: OSM's simplified land polygons (made from OSM's coastline)[^osmdata] |
| `israel` | light grey 200, 199, 199 (the original's) | Israel: relation 1473946 (boundary=administrative, admin_level=2) |
| `area_c` | light grey 186, 185, 184 | the West Bank's Area C, under Israeli control: relation 3791785 ("Exclusive Israeli control.") |
| `pa` | mid grey 157, 156, 154 | the Palestinian areas outside Israel's control: Area A 3791783 ("Exclusive control of the Palestinian Authority."), Area B 3791784 ("Palestinian civil control and Israeli military control."), Hebron's H1 7391021, and the Gaza Strip 1473938 |
| `lakes` | navy 34, 34, 91 (the original's) | `natural=water` lakes, lagoons and reservoirs of 15 km² or more |

**The user's decision (2026-11-03):** "follow osm, just make sure the west bank you can see what under PA and what
not, golan has updated borders". So:
- **Israel follows OSM.** Its relation holds East Jerusalem and the Golan, and leaves out the rest of the West Bank and
  Gaza. Each boundary layer is its relation's outer rings within the land polygons, so its outline follows the coast.
- **The West Bank** shows who governs each part, from OSM's Oslo II area relations (admin_level=6, source
  geomolg.ps, each with its control in its `description`). Area C's outer ring is the whole West Bank but East
  Jerusalem; the PA's areas are painted over it, in the place of its holes. Hebron's H2 (Israeli control) is a hole in
  Area C that no PA relation covers, so it stays Area C's colour. The colour rule: OSM draws Area C outside Israel's
  border, so it has its own colour, one step darker than Israel's (Israeli control); the PA's areas take the mid grey
  between Area C and the neighbours, so the PA's patches stand out from the land around them.
- **Gaza** takes the PA's colour. OSM maps it as a region (admin_level=4) of the Palestinian Territories (relation
  1703814, with the West Bank), outside Israel, with no tag on who governs it. The user's decision (2026-11-03):
  Gaza keeps the PA's colour, with the other Palestinian areas outside Israel's control.
- **The Golan** is inside Israel's colour up to the 1974 disengagement line. On Israel's relation, every way of the
  border with Syria is tagged `border_type=disengagement line`, `alt_name=A-Line`, `disputed=yes`, `claimed_by=IL`,
  `disputed_by=SY` (UN resolution 497, UNDOF; edited 2025-11-17). The UNDOF buffer zone east of it (old Quneitra) and
  the Syrian side of Mount Hermon are a neighbour's colour.

Every ring is simplified to about 150 m (under one MFD pixel at the HSD's shortest range, inferred). Islands and lakes
under 2 km² are left out, and the PA's patches under 0.3 km² (about 4 HSD pixels across at its shortest range,
inferred; 59 patches, 8 km² in all). The result: land 70 rings (8465 points; the theatre's part 29), Israel 1 (724),
Area C 1 (417), the PA's areas 164 (2766), lakes 111 (16,665; the theatre's 17); the data file 575 KB. The GM picture (`isr.png`) is the same polygons:
every land at 150 of 255 (the PA's areas too), water 0.

Made by `python3 -I tools/modern-iaf/cockpit_displays.py map [--refetch]` (a generic user agent; the boundary
relations from the OSM API's `relation/<id>/full`, the theatre's lakes from the Overpass API, the Epic Fury map's
from `assets/source/roads/*.osm.pbf`; the downloads go to their own folder, `assets/source/osm/tsd_map/`; GDAL's `ogr2ogr` cuts and simplifies). The relations' versions and the fetch
date are in the file's `source`. The RWR sheet and the ADI are rendered by `cockpit_displays.py art`
(`rsvg-convert`).

### Credits the sim's wizard and credits roll need

"TSD map © OpenStreetMap contributors, available under the Open Database Licence (ODbL) 1.0:
openstreetmap.org/copyright" (also in [docs/credits.md](../../docs/credits.md)).

### Open

- `mfd.gd crisp_sprite` reads the RWR glyphs from the install's `rwrsymb.bmp` (Better cockpit "crisp MFD", the 1998
  pages only); the sim does not use it.
- Rivers are not drawn; the Suez Canal shows only where the land polygons leave it open (a thin line).

## 9. Other monitors

Preferences → Monitors, a section of its own beside Graphics (the user, 13 Dec 2026: "lets move to it's own settings
maybe? I am worry where it becomes big"), sets each monitor other than the game's (built 2026-12-13; the
user, 13 Dec 2026: "so maybe "second" isn't a good term, so we will need to suppport any number of monitors, and if
possible, also just streching the main view (not strechine, just showing bigger angle?"). On top, the monitors'
layout: a box per monitor in its place on the desktop; a click or Enter on a box picks it, and under the layout the
picked monitor's row, "Monitor N (width × height)", offers Off, MFDs, Map, Side view and Main view. MFDs, Map and Side
view open a borderless window on that monitor; Main view spreads the game's own window over it. With MFDs, Map and
Side view the main view
stays on the game's monitor, unchanged: its cockpit, HUD and projection are the same with or without the other
windows. With one monitor the row is greyed ("Needs another monitor.") and no window
is made.

| choice | the monitor shows |
|---|---|
| Off (default) | nothing: no window |
| MFDs | the Sufa's and the Barak's two MFDs side by side, left and right as in the cockpit, each square and as large as the monitor allows; the F-35I's panoramic display whole, across the monitor's width |
| Map | the display that shows the moving map now, filling the monitor's height: the MFD on the HSD (the F-16s), the portal on the TSD (the F-35I). With none on it, one line: "No display shows the map: select the HSD or the TSD on a display." |
| Side view | the main view carried on beyond its edge, from the same eye: the cockpit (the canopy frame, the sills, the consoles) and the world outside, turned so the two views join at the monitors' edge: a wider angle of view, not a stretched picture |
| Main view | a part of the main view itself: the game's window covers the game's monitor and every monitor set to Main view, so the view (the HUD with it) is centred across them and is wider by their width |

What it is (`modern-iaf/flight/monitor_window.gd`, `cockpit3d.gd exported_displays`):

- **Any number of monitors, each with its own choice.** Two monitors can show the MFDs and the map, or two outside
  views, or any mix. The setting is `Settings.monitor_views` ({monitor: choice}); each row is the setting
  `monitor_<n>`.
- **The same display pictures, drawn once.** Each 3D screen already draws its display into a SubViewport (§6,
  `cockpit3d.gd _screen_viewport`). An MFDs or Map window shows those textures; the F-35I's map is the TSD portal's
  part of the panoramic display's texture. Several windows show the same textures; nothing is drawn a second time.
- **The same brightness.** Each picture is shown at its screen's own level: dark on a cold jet, at the MFD
  brightness when powered, turned down at night (§5.5).
- **Clicks work the displays.** A left click on an MFD presses the push button whose label is under it (the label's
  touch zone, `mfd.gd touch_osb`, as the F-35I's portals take them), since the window shows the display without its
  bezel; a click on the F-35I's panoramic display taps it as a click in the cockpit does (`pcd.gd click`), in the Map
  crop too. Both go through the cockpit's own handlers (`cockpit3d.gd exported_displays`: each display's tap, the
  MFD's `press`); a click on a page (the radar's cursor) does nothing there.
- **The side view: one camera per monitor.** Each Side view window has a camera of its own in the flight's
  world. Each frame it takes the main view's current camera (the cockpit's, or the outside view's on F2 / F10), its
  place, its height of view and its look down at the panel, and turns about the head's own vertical (the jet's up; in
  an outside view such as F2 the world's) by the monitor's yaw: a monitor right of the game's starts at the main view's right
  edge, and is turned by half its own width past it; a farther one starts at that one's edge
  (`iaf_avionics::monitors::outside`, by the monitors' places on the desktop; the widths are taken at the head's level,
  so a view that looks down
  still joins). So the views join at each monitor's edge, in a bank too, and each keeps its own undistorted
  perspective. The main view's projection
  (`terrain_view.gd`: the cockpit's frustum with its vertical offset) is read from its camera; the outside views
  take the same height of view and offset. In an outside view (F2, F10) the side views widen that view the same way. They take the main window's antialiasing and 3D scale too.
- **What a side view draws.** The same scene as the main view from the same eye: the world, the jets, the effects, the
  weather and, in the cockpit view, the cockpit. The 3D cockpit is drawn in its own world about the origin and laid
  over the main view as a picture (`cockpit_origin.gd`); each side view draws that cockpit world once more through its
  own turned camera (`cockpit_origin.gd eye`, the same place, turn and frustum as the side view's) and lays the picture
  over its view the same way, on its own layer. So the canopy frame, the sills and the consoles run on across the
  monitors, as in DCS World's side viewports (2026-12-13, the user: "if so one shouold see the cockpit ends"). The
  volumetric clouds are marched for each side view on its own (`volumetric_clouds.gd attach`, the view's own visual
  layer 11 to 18, `VIEW_LAYERS`, which every other camera leaves out), so the clouds join across the monitors; past
  eight side views the others show neither the clouds nor the cockpit. With Upscaling on, a side view's cockpit is
  scaled up with its view (the main view's sharp layer, §6.3, is not drawn there), so it is a little softer.
- **The main view across monitors.** With Main view the flight makes the game's window borderless and spreads it from
  the leftmost of those monitors' left edge to the rightmost's right edge, at the height all of them show
  (`monitor_window.gd spread`, the rectangle by `iaf_avionics::monitors::spread_rect`); it gives the window back as it
  was when the flight ends. The view keeps its height of
  view and grows sideways by the window's width, so nothing is stretched up and down; it is one flat view, so the
  sides of a wide window stretch sideways as in any wide picture. The 3D cockpit's zoom keeps the game's monitor's
  width (`cockpit.gd view_share`), so the cockpit and the HUD keep their size. With two monitors of the same size the
  view's centre, the HUD's with it, falls on the join between them. A monitor set to Main view must sit beside the
  game's monitor, directly or through another one set to Main view; one that does not is not covered, and its row
  says "Main view needs this monitor beside the game's: move it or choose another." Where the system keeps a window
  on one display (macOS with a separate Space per display, Wayland, which places windows itself), the flight finds the
  window not spread a second after its start, gives it back as it was, and says "This system keeps the game on one
  display: the main view stays on its monitor."
- **The keyboard stays with the jet.** No window takes the focus. No key of its own: the choice is a setting.
- **The monitor's place.** The rows are numbered from 1 in the order the system lists the monitors, each with its
  size. A monitor with a choice that is unplugged, or that now holds the game, opens no window; when unplugged, its
  row stays, with "Monitor N is not connected: connect it or set it to Off." under its name; set to Off, the row goes.
  One rule decides it for the rows and the flight (`iaf_avionics::monitors::plan`, through `IafMonitors`;
  `monitor_window.gd` reads the monitors and makes the windows). The earlier single "Second screen"
  setting carries over: its choice on its monitor, or on the first monitor other than the game's.
- **Its own swap chain without vsync,** so the flight never waits for another monitor's refresh.
- **When:** the flight opens the windows at its start (`sim_flight.gd`), so a change applies at the next flight; they
  close with the flight.
- **The map is one of the jet's own displays.** In the real F-16 and F-35 the moving map is a format of the MFDs (the
  HSD) or a portal of the panoramic display (the TSD); there is no separate map display. Other sims export the same
  displays the cockpit has: DCS World's monitor configuration places the left and right MFD viewports beside the main
  view[^dcs-mfcd], and Falcon BMS's RTT exports the MFDs, DED, RWR, EHSI and HUD to windows on secondary
  monitors[^bms-rtt]. So "Map" shows the display that carries the map, and does not draw a map of its own (an extra
  HSD would cost about the HSD's own 1.8 ms a frame, docs/status.md).

**The wide view: two layouts (decided 2026-12-13).** Two ways are in use:

- DCS World draws one viewport per monitor, each with its own view direction: `MonitorSetup.lua` gives each viewport
  `viewDx`, the "horizontal default viewpoint direction"[^hoggit-monitors], and the left, centre and right cameras of a
  three-monitor setup are `viewDx` -1, 0 and 1. That gives angled side monitors a natural wrap-around view, and it
  costs a scene render per camera[^fly-dcs-triple].
- Falcon BMS draws one view: a wide window across the monitors (spanned by the graphics driver) with one field of view
  for all of them, which stretches into a fisheye at the sides[^bms-multi].

Modern IAF offers both, a choice per monitor (the user, 13 Dec 2026: "lets say I have 2 monitors and want the hud in
the middle, is that possible?"):

- **Side view** (DCS's three viewports): the main view keeps its own projection, so its cockpit and HUD stay
  exactly as on one monitor, centred on the game's monitor, and each other monitor adds its own angle of view. Each
  monitor is its own flat view: at a join the views meet exactly at the head's level, and above and below it the
  scale changes a little, as between DCS's viewports. It costs a second draw of the world and the cockpit per side view.
- **Main view** (DCS's one wide viewport, BMS's spanned view): one wide view over the game's monitor and the others
  set to Main view, centred across them; with two monitors the HUD's centre falls on the join between them, under
  the monitors' frames. It costs the larger picture.

Both are opt-ins, with their cost on the row's chip.

**The monitors' layout (2026-12-13; the user: "and maybe nicer way to configure how monitors behave?").** On top of
the Monitors section, the monitors are drawn as boxes in their places and sizes on the desktop, as the operating
systems' display settings draw them ("Each display will be numbered to help you identify them"[^ms-displays]), and as
DCS sets a role per monitor in its monitor setup[^hoggit-monitors]. Each box carries its number and what it shows; the
game's box reads Game and cannot be picked. A click on another box, or Enter on it, picks it: its row shows under the
layout. A monitor with a choice that is unplugged has no box; its row shows under the picked one's. The boxes keep the
desktop's left and right in Hebrew too. A preview of each monitor's picture is not drawn: it would need a render of the
flight in the front end.

**Cost** (`modern-iaf/tests/_monitors_shot.gd`, the Iris Xe laptop, 2026-12-13: three virtual monitors in the hidden
compositor, a 3,840 × 2,160 and two 1,920 × 1,080, the game's window 1,920 × 1,080 on the first, each other window
filling its monitor; airborne in the cockpit, vsync off, 300 frames a sample, two runs (the side views with the
cockpit in them: one run each, 2026-12-13); the main view alone took 38
to 44 ms a frame there with the default settings, 47 to 50 ms with Everything on):

| on the other monitors | frame time added (default settings) | Everything on | each window's own GPU time |
|---|---|---|---|
| MFDs on one, Map on another | +2 to +5 ms | +9.5 to +13.5 ms | 0.3 ms |
| Side view on one (the cockpit in it) | +30.5 ms | +41.5 ms | 27 ms (35.5 ms) |
| Side view on two (the cockpit in them) | +67 ms | +84.5 ms | 25.5 to 27.5 ms (32 to 36 ms) |
| Main view over a second 1,920 × 1,080 monitor (the window 3,840 × 1,080) | +26 to +39 ms | | the main view's 30 to 33 → 55 to 69 ms |

The displays' windows cost little GPU time; the frame grows by their windows' own presenting, more than the
Settings' measurement noise: their chip reads "medium". A side view, or the main view over another monitor,
about doubles the time of a frame on this laptop: their chips read "high". On the Iris Xe a wide view is a choice for
a stronger computer.

Tests: `modern-iaf/tests/test_front_end.gd` (the Monitors section: a box per monitor, a box picked shows its row,
greyed with its why on one monitor, an unplugged one's notice, the old setting carried over, no window made),
`modern-iaf/tests/test_monitors.gd` (the rule; the side views' yaws; a click on each jet's displays presses or taps
through the cockpit; a side view joined to the main view's edge). Pictures: `GODOT_WINDOW_SCREENS=3 tools/godot_window.sh … -s ../modern-iaf/tests/_monitors_shot.gd`
(three monitors: the MFDs and the map on two monitors, the map's notice in both languages, the side view on two
monitors level and in a bank, the cockpit running on across them; two monitors: the main view across the pair, and
the side view beside it;
`GODOT_WINDOW_SCREENS=N` gives the hidden compositor N monitors).


[^uoaf]: UOAF codex, "RWR" (Falcon BMS community reference of the US AN/ALR-56: airborne emitters "displayed with an
    inverted V on top of them", "U" unknown and "S" search radars; "Symbology may differ on foreign F16 (IAF, EAF,
    BAF etc ...)"): https://codex.uoaf.net/oldcodex/pages/main/rwr--p746.html
[^osm]: OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright (the relations Israel 1473946 v345, Area A 3791783 v84, Area B 3791784 v105, Area C 3791785 v182, Hebron H1 7391021 v15, the Gaza Strip 1473938 v101 via the OSM API, fetched 2026-11-03; the lakes via the Overpass API, OSM data of 2026-11-02; the land polygons fetched 2026-11-03).
[^osmdata]: OpenStreetMap Data, "Land polygons" (simplified, EPSG:3857; derived from OSM, ODbL 1.0):
    https://osmdata.openstreetmap.de/data/land-polygons.html

[^hershey]: hershey-fonts, Kamal Mostafa (`futural.jhf`; the Hershey Fonts licence in `COPYING`): https://github.com/kamalmostafa/hershey-fonts
[^heebo]: Heebo, Google Fonts' repository `ofl/heebo` (version 3.100, from github.com/OdedEzer/heebo at 76c7d53; OFL.txt): https://github.com/google/fonts/tree/main/ofl/heebo
[^fg-hud]: FlightGear F-16 wiki, "HUD": the Symbology Intensity wheel at the upper left of the ICP, the other HUD
  controls on the HUD Remote Control Panel on the right console, DAY / AUTO BRT / NIGHT.
  https://github.com/NikolaiVChr/f16/wiki/HUD
[^bms-ramp]: Falcon BMS forum, "Ramp start?", wedge (post 119008): "ELEC panel (Throttle; below)", "ENG & JET START panel (back – above EXT LIGHTING)", "AVIONICS POWER panel (stick)", "INS knob – ALIGN NORM" (weak: a sim community's checklist), https://forum.falcon-bms.com/post/119133
[^jfs50]: F-16.net forum, "JFS and avionics question" (the flight manual: "As the engine accelerates through 50 % rpm, a sensor causes the JFS to shut down automatically"; about 50 % on a P&W and 54 % on a GE engine), https://www.f-16.net/forum/viewtopic.php?p=13518
[^fg-left]: FlightGear F-16 at ef4f192, `Models/Cockpit/Main/panels_mlu_left-console.xml`: `SW_MAIN_POWER` (knob on `fdm/jsbsim/elec/switches/main-pwr`, 0–2) and `SW_JET_FUEL` (knob on `f16/engine/jfs-start-switch`, −1–1; `Nasal/states_and_autostart.nas`: 1 is START 2), https://github.com/NikolaiVChr/f16
[^fg-right]: FlightGear F-16 at ef4f192, `Models/Cockpit/Main/panels_mlu_right-console.xml`: `mmc-switch`, `st-sta-switch`, `mfd-switch`, `ufc-switch` (knobs on `f16/avionics/power-*`, 0–1) and `INS_knob` (`f16/avionics/ins-knob`; `states_and_autostart.nas`: 2 ALIGN NORM, 3 NAV); `fcr-switch` (knob on `f16/avionics/power-fcr`, 0–1, line 638) and `rdr-alt-switch` (`f16/avionics/power-rdr-alt`, 0–2, line 670), https://github.com/NikolaiVChr/f16
[^dash34alow]: T.O. GR1F-16CJ-34-1-1, p. 1-316 "CARA Altitude Low (CARA ALOW)" (the ALOW cue from the combined altitude radar altimeter), https://falcon.blu3wolf.com/Docs/HAF-F16-34.pdf
[^milavia-canopy]: MILAVIA, "F-16A Walk-Around & Cockpit" (a Portuguese Air Force F-16A; photos by Filipe André Vales Chaves, 2008), pictures 30 and 31, https://milavia.net/specials/walk-around-portuguese-f-16a/
[^ravico-canopy]: Red Dog's cockpit blog, "Canopy motor and spider" (2021; a home cockpit, not the jet), http://www.ravico.com/reddog_sim/2021/01/26/canopy-motor-and-spider/
[^dcs-spider]: Eagle Dynamics forum, "Spider switch design" (a printed replica, not the jet), https://forum.dcs.world/topic/285796-spider-switch-design
[^f16net-canopy]: F-16.net forum, "Canopy switches" (maintainers on the lock hooks and the yellow handle that inflates the seal and puts the canopy light out; a forum), https://www.f-16.net/forum/viewtopic.php?t=4818
[^dcs-canopy]: Eagle Dynamics forum, "Canopy won't lock if I open it and close" (DCS F-16C: the canopy switch on the left, where the canopy handle is; weak: a forum, read through a search summary), https://forum.dcs.world/topic/333905-canopy-wont-lock-if-i-open-it-and-close
[^hoggit-icp]: Hoggit wiki, "Instrument Panel" (DCS F-16C): the HUD's DAY / AUTO / NIGHT symbology brightness
  switch. https://wiki.hoggitworld.com/view/Instrument_Panel
[^hoggit-ip]: Hoggit wiki, "Instrument Panel" (DCS F-16C): the ICP's SYM wheel sets the HUD's brightness. https://wiki.hoggitworld.com/view/Instrument_Panel
[^dcs-wow]: Eagle Dynamics forum, "AOA indicator reading during NLG WOW" (quotes the F-16 dash-1: "When NLG WOW occurs, all AOA indications are based on zero degrees"; weak: a forum quote, the manual not read), https://forum.dcs.world/topic/245600-already-reportedaoa-indicator-reading-during-nlg-wow
[^ayton]: Mark Ayton, "Blue Sky OPS", AIR International, 26 April 2012, quoted on F-16.net, "Engine start up procedure" (three switch selections: battery, IPP, engine), https://www.f-16.net/forum/viewtopic.php?p=317934
[^ife-canopy]: IndiaFoxtEcho, "F-35 Lightning II aircraft for Microsoft Flight Simulator, user manual" (the cockpit's
    left side, item 8 "Canopy control lever"),
    https://orbx-user-guides.storage.googleapis.com/indiafoxtecho-f35-msfs-user-guide-96295d.pdf
[^f16c-photo]: US Air Force, "F-16C cockpit" (the front cockpit from about the seat, public domain), Wikimedia Commons, https://commons.wikimedia.org/wiki/File:F-16C_cockpit_m02006112700032.jpg
[^fm-brakes]: T.O. GR1F-16CJ-1 (the HAF F-16C/D flight manual, public copy https://archive.org/details/haf-f-16), pages 1-110, 1-111, 1-116 and 1-117 (the wheel brakes, the ANTI-SKID switch's PARKING BRAKE position), and section II "After landing", the caution of page 2-27 (the parking brake holds the jet before a flight, with cold brakes).
[^fm-fuel]: T.O. GR1F-16CJ-1, page 1-72 (the MASTER FUEL switch opens the main fuel shut-off valve to the engine).
[^fm-feed]: T.O. GR1F-16CJ-1, figure 1-23, page 1-73 (ENG FEED: OFF "Deenergizes all electric-driven pumps. Engine supplied by FFP"; NORM "Energizes all pumps. CG maintained automatically"; AFT and FWD "Energizes pumps in aft [forward] tanks and opens crossfeed valve. Fuel is transferred from aft [forward] tanks to the engine and forward [aft] tanks").
[^fm-transfer]: T.O. GR1F-16CJ-1, page 1-61 (the forward and aft tank systems, the order of transfer, the fuel flow proportioner's equal flow from each reservoir, the automatic forward fuel transfer and its thresholds).
[^fm-fwd]: T.O. GR1F-16CJ-1, section III, "Landing with a blown nose gear tire", page 3-136 ("At 3000 pounds fuel remaining, place ENG FEED knob to FWD … Emptying forward tank system takes approximately C 15 minutes, D 9 minutes if fuel flow is 4000 pph").
[^fm-tanks]: T.O. GR1F-16CJ-1, figure 1-22, sheets 1 and 2, pages 1-70 and 1-71 (each tank's quantity and the FUEL QTY SEL position that shows it; the F-16D with JP-5/8: NORM AL 2,810 lb, FR 1,890 lb, RSVR 480 lb each, INT WING 550 lb each, 2,080 lb with the CFTs).
[^dcs-extfuel]: DCS World forum, "external tanks questions" (EXT FUEL TRANS at NORM empties the centerline tank first, WINGS FIRST the wing tanks), https://forum.dcs.world/topic/196554-external-tanks-questions/; and "burn external fuel first", https://forum.dcs.world/topic/196786-burn-external-fuel-first (both second-hand: the forum refuses automated access, read through a search engine's quotes, 2026-11-20).
[^fm-low]: T.O. GR1F-16CJ-1, page 1-74 (FWD FUEL LOW below 400 lb, D 250 lb; AFT FUEL LOW below 250 lb, D 400 lb).
[^fm-stores]: T.O. GR1F-16CJ-1, figure 3-2, sheet 6 (the caution light analysis: STORES CONFIG).
[^fm-cat]: T.O. GR1F-16CJ-1, section V, "Prohibited maneuvers", page 5-3 (symmetric category I loadings with missiles or suspension equipment at stations 3, 4, 6 or 7), and the note on the bank angle change limit before "AOA and rolling limitations", page 5-4 (category I loadings with 370-gallon tanks plus suspension equipment on stations 3 and 7).
[^fm-fqs]: T.O. GR1F-16CJ-1, figure 1-24, pages 1-75 and 1-76 (the fuel quantity indicator and FUEL QTY SEL).
[^fm-warn]: T.O. GR1F-16CJ-1, page 1-77 (the FUEL mnemonic "may be manually reset by placing the WARN RESET switch to WARN RESET"), page 1-145 (WARN RESET resets the voice warnings) and figure 3-1, sheet 5 (a flashing FUEL reset by WARN RESET on the ICP).
[^fm-drift]: Inferred from the switch's name and FlightGear's F-16 (`Nasal/HUD/HUD_main.nas`: at DRIFT C/O the marker's x is the HUD's centre); T.O. GR1F-16CJ-1 does not describe the switch (open).
[^fm-icp]: Inferred from the wheel's label and FlightGear's F-16 (`Nasal/HUD/HUD_main.nas`, the CONT and BRT wheels set the HUD's FLIR picture); T.O. GR1F-16CJ-1 does not describe the wheels (open).
[^fm-ecs]: T.O. GR1F-16CJ-1 (the HAF F-16C/D flight manual, public copy https://archive.org/details/haf-f-16), pages 1-78 to 1-82 (air conditioning, pressurisation, AIR SOURCE, TEMP, DEFOG, CABIN PRESS), 1-160 and 1-161 (CANOPY JETTISON T-handle), 1-177 to 1-180 with figures 1-71 and 1-72 (oxygen), section II "Before starting engine" (DEFOG lever at mid-range).
[^w-f16var]: Wikipedia, "General Dynamics F-16 Fighting Falcon variants", https://en.wikipedia.org/wiki/General_Dynamics_F-16_Fighting_Falcon_variants, read 23 December 2026.
[^ie-ptms]: Interesting Engineering, "40-kilowatt cooling boost for F-35", https://interestingengineering.com/military/40-kilowatt-cooling-boost-for-f-35, read 23 December 2026.
[^hon-ptms]: Honeywell, "F-35 PTMS myth-busting", https://aerospace.honeywell.com/content/dam/aerobt/en/documents/landing-pages/read-more/hon-aero-ptms-f-35-myth-busting-en.pdf, read 23 December 2026.
[^w-f35]: Wikipedia, "Lockheed Martin F-35 Lightning II", section "Cockpit", https://en.wikipedia.org/wiki/Lockheed_Martin_F-35_Lightning_II, read 23 December 2026.
[^usaf-ipp]: US Air Force, "Keeping cool over Salt Lake", https://www.af.mil/News/Commentaries/Display/Article/1941943/keeping-cool-over-salt-lake/, second-hand from a search engine's quote, 23 December 2026.
[^fm-oxy]: T.O. GR1F-16CJ-1 (https://archive.org/details/haf-f-16), figure 1-71, sheet 3, page 1-179 (OXY QTY "Drives pointer ccw toward 0. As pointer passes 0.5 liter, OXY LOW caution light comes on"; OXY LOW below 0.5 liter).
[^fm-epu]: T.O. GR1F-16CJ-1, page 1-99 (the EPU switch's OFF, NORM and ON; the guard holds it at NORM; the EPU run, HYDRAZN and AIR lights; EPU FUEL in percent of hydrazine) and section III, page 3-100 ("the EPU should provide a minimum operation of 10 minutes (HYDRAZN light on)").
[^fm-epu-check]: T.O. GR1F-16CJ-1, section II, page 2-19 (the EPU check: if the run light does not come on, "advance the throttle to idle rpm plus … 10 percent (85 percent rpm maximum)").
[^fm-horn]: T.O. GR1F-16CJ-1, page 1-106 (the ALT GEAR handle; the LG warning horn, "an intermittent fixed volume signal which sounds in the headset", and its conditions; HORN SILENCER: "If the warning condition is eliminated, the horn resets").
[^fm-wow]: T.O. GR1F-16CJ-1, figure 1-38, page 1-107 (the WOW switches: on the ground stores are emergency jettisoned only with GND JETT ENABLE in ENABLE).
[^fm-vms]: T.O. GR1F-16CJ-1, page 1-146 ("Placing the switch to INHIBIT disables all voice messages").
[^d34-altrel]: T.O. GR1F-16CJ-34-1-1 (https://falcon.blu3wolf.com/Docs/HAF-F16-34.pdf), page 1-33 ("The ALT REL button ... provides an alternate to the WPN REL button on the stick"); T.O. GR1F-16CJ-1, selective jettison, "WPN REL or ALT REL button - Depress".
[^d34-hudtest]: T.O. GR1F-16CJ-34-1-1, page 1-158 ("The TEST switch controls selection of the four HUD test patterns. The ON position selects the first test pattern, the STEP position selects the other test patterns, and the OFF position returns the HUD to normal symbology").
[^fm-gps]: T.O. GR1F-16CJ-1, page 1-200 ("The FCC uses this data to reduce inertial navigation errors and enable accurate weapon delivery solutions").
[^fm-pfld]: T.O. GR1F-16CJ-1, pages 1-146 and 1-147 (the PFLD; F-ACK acknowledges a caution level fault, clearing it from the PFLD and putting out its caution light and MASTER CAUTION; later presses recall the faults still reported).
[^fm-audio]: T.O. GR1F-16CJ-1, figure 1-79, pages 1-188 to 1-190 (COMM 1: "The OFF position removes power from the UHF radio"; ILS and TACAN: OFF removes power from the receiver, clockwise the identification's volume; INTERCOM: the volume of the AIM-9 tone and the threat warning tones).
[^fm-maxpwr]: T.O. GR1F-16CJ-1, pages 1-39 (PW 229) and 1-53 (GE 129): "The MAX POWER switch … is inoperative".
[^mb-seat]: Martin-Baker, "US16E" (https://martin-baker.com/ejection-seats/us16e/), and modern-iaf/docs/research/f35-cockpit.md §2.7 S1, S2 (the SAFE / ARM / MOH lever arms the seat).
[^fm-antiskid]: T.O. GR1F-16CJ-1 (https://archive.org/details/haf-f-16), page 1-117 (ANTI SKID caution light).
[^fm-stbygain]: T.O. GR1F-16CJ-1, the pilot fault list's table: "STBY GAIN – Dual air data failure".
[^fm-arrdy]: T.O. GR1F-16CJ-1, page 1-78 (the AR status lights: "RDY – Illuminates blue when the AR slipway door is open and the system is ready").
[^fm-131]: T.O. GR1F-16CJ-1 (the HAF F-16C/D flight manual, public copy https://archive.org/details/haf-f-16), figure 1-47, page 1-131 (the MANUAL TRIM panel: TRIM/AP DISC, NORM and DISC).
[^fm-134]: T.O. GR1F-16CJ-1, figure 1-51, sheet 2, page 1-134 (the FLT CONTROL panel's FLCS RESET switch: "spring-loaded to OFF"; RESET "Resets FLCS warning light, CADC, FLCS FAULT, and MASTER CAUTION lights and clears PFL's if fault is cleared").
[^fm-135]: T.O. GR1F-16CJ-1, page 1-135 ("AUTOPILOT": the PITCH switch's solenoid and the conditions that release it; no light or tone named).
[^fm-3112]: T.O. GR1F-16CJ-1, section III, "Autopilot Malfunctions", pages 3-112 and 3-113 (FLCS A/P FAIL: FLCS FAULT and the fault list).
[^cms-guide]: "TMS, DMS and CMS usage guide" (a flight simulator community guide, weak), chapter 5 "CMS – Countermeasures Management Switch": the program "is
    selected via the PRGM knob on the CMDS panel"; "Only Programs 1–4 are selectable"; "The PRGM knob has no effect in
    BYP or STBY", https://tms-dms-cms-usage-guide.readthedocs.io/en/latest/c5-cms/. Checked 25 November 2026.
[^gopro]: US Air Force, Senior Airman Sean Sweeney, "GoPro footage from the F-16 during the Super Bowl LII Heritage Flight flyover" (public domain; frames at 0:30 and 6:00), https://commons.wikimedia.org/wiki/File:GoPro_footage_from_the_F-16_during_the_Super_Bowl_LII_Heritage_Flight_flyover..webm
[^f35sim]: US Marine Corps, Cpl. Michael Thorn, "F-35 training system, logistic system ready for operations" (150630-M-EG514-000, public domain), https://commons.wikimedia.org/wiki/File:F-35_training_system,_logistic_system_ready_for_operations_150630-M-EG514-000.jpg
[^iafgear]: IDF Spokesperson's Unit, Ori Shifrin, "Landing and Take-Off Exercise" (CC BY-SA 3.0, 8 Aug 2012), https://commons.wikimedia.org/wiki/File:Flickr_-_Israel_Defense_Forces_-_Landing_and_Take-Off_Exercise.jpg
[^iafsufa]: IDF, "First Female Pilot to Fly F-16I (Sufa) Aircraft" (CC BY 2.0, 3 Feb 2010), https://commons.wikimedia.org/wiki/File:Flickr_-_Israel_Defense_Forces_-_First_Female_Pilot_to_Fly_F-16I_(Sufa)_Aircraft.jpg
[^dcs-mfcd]: Eagle Dynamics forum, threads on `MonitorSetup.lua` (`LEFT_MFCD` / `RIGHT_MFCD` viewports, each a rectangle on the desktop, "both MFCDs on 2nd monitor"), https://forum.dcs.world/topic/291212-both-mfcds-on-2nd-monitor (second-hand: the forum refuses automated access; read through a search engine's summary, 13 December 2026).
[^hoggit-monitors]: Hoggit wiki, "Exporting MFCD Displays" (a `MonitorSetup.lua` with its `Center` viewport: `viewDx = 0; -- Horizontal default viewpoint direction`), https://wiki.hoggitworld.com/view/Exporting_MFCD_Displays (checked 13 December 2026).
[^fly-dcs-triple]: Fly Away Simulation, "How to set up triple monitors in DCS World": "The standard viewDx values of -1, 0 and 1 select left, centre and right camera directions"; three viewports give "Angled side panels and a more natural wrap-around view", and "DCS renders three camera views, increasing GPU and scene-rendering load"; one wide viewport stretches "heavily near the outer edges", https://flyawaysimulation.com/ask/answers/set-up-triple-monitors-dcs-world/ (checked 13 December 2026).
[^bms-multi]: Falcon BMS forum, "Support for multiple monitors, maskable fields of view, etc. questions": "you will always get one fov for all projectors at the same time which results in a fisheye effect for the side projectors"; "i didn't find a way to "simulate" multi frustum rendering in bms", https://forum.falcon-bms.com/topic/9405/support-for-multiple-monitors-maskable-fields-of-view-etc-questions/17 (checked 13 December 2026).
[^ms-displays]: Microsoft Support, "How to use multiple monitors in Windows": "Each display will be numbered to help you identify them more easily"; "In Display settings, select and drag the display to where you want", https://support.microsoft.com/en-us/windows/how-to-use-multiple-monitors-in-windows-329c6962-5a4d-b481-7baa-bec9671f728a (checked 13 December 2026).
[^bms-rtt]: Invictus Cockpits, "Cockpit Displays in BMS" (AIM Cockpit Manager wiki): "configure BMS to send your MFD, DED, RWR, EHSI, and HUD views to secondary monitors on the same PC using RTTClient", each in its own window placed by `RTTClient.ini`, https://github.com/invictuscockpits/aim-cockpit-manager-releases/wiki/Cockpit-Displays-in-BMS (checked 13 December 2026).
[^to-flyup]: T.O. GR1F-16CJ-1 (F-16C/D Block 50/52+ flight manual), figure 1-51, page 1-133.
[^to-sec]: T.O. GR1F-16CJ-1, pages 1-37 (F100-PW-229), 1-42 (SEC operation) and 1-51 (F110-GE-129).
[^d34-rwr]: T.O. GR1F-16CJ-34-1-1 (1997), "RWR Primary Control Panel" and figure 1-130, pages 1-197 and 1-198 (the ALR-66(VH)I: PRIORITY, BIT and LIB SET buttons), https://falcon.blu3wolf.com/Docs/HAF-F16-34.pdf.
[^mlu-ho]: Lockheed Martin, F-16 MLU pilot's guides: tape M1 (1998), https://falcon.blu3wolf.com/Docs/MLU_M1.pdf; tape M2, https://falcon.blu3wolf.com/Docs/MLU_M2.pdf; tape M3 (2004), https://falcon.blu3wolf.com/Docs/MLU_M3.pdf. Searched for "handoff" 27 December 2026.
