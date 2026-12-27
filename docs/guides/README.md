# Pilot guides

Player guides for each jet as it flies in this game with the realistic options on (Flight data, Weapon data, Real
HUD, World scale, the Physics switches). The game shows them in the Reference screen's **PILOT GUIDE** view
(docs/front-end.md §14). Setup prints each one as a PDF (`assets/converted/guides/<jet>.pdf`).

## Section order

Every guide follows the same order, for the sections its jet has:

1. What's different in this jet: the 1998 game against the realistic options, the original HUD's picture, the voice
   and HUD warnings.
2. Settings: the Preferences rows to set.
3. The HUD or sight in flight (NAV): the instruments you fly by and how to reach the steerpoint.
4. Flying the jet: the flight-model numbers, how it handles, the Physics switches that change it, the take-off and
   landing numbers.
5. Radar and self-protection (the F-35I: the panoramic display and the bays): the radar keys, chaff, flares, ECM,
   the AWACS calls and the flight reports.
6. The helmet or look-aside display, where the jet has one (DASH, the F-35I's head set).
7. The weapons: IR missiles, radar missiles, the A-A gun, the A-G gun, bombs and rockets, then laser / TV / HARM or
   Shrike.
8. Landing: the gear-down HUD (the HUD jets).
9. Better cockpit: everything Extras → Better cockpit changes in that jet.
10. 3D cockpit, where the jet has one (the F-16 and the Sufa): Extras → Cockpit = 3D, the view and what works.
11. Night vision: the goggles (Shift+N) at night, without and with.
12. Key card and abbreviations.

Each mode section gives when to use it, the keys, an annotated picture with its legend, and a worked example from
the shot's own values.

## The guides

- [F-16](f16.md): the F-16C HUD (NAV, gear down, EEGS, SRM, MRM with the DLZ, STRF, CCIP), the DASH helmet, laser /
  TV / HARM weapons, the deep stall, the real MFD formats (MFDs Real, green), the 3D cockpit.
- [F-16I Sufa](f16i.md): our F-16I (Extras → F-16 version = Sufa): what differs from the F-16 (the CFTs' weight and
  fuel, the APG-68(V)9, the colour MFD formats, the 3D cockpit's wide-angle HUD), the AIM-9X / Python 5 off boresight and lock-on after launch, the JDAMs and GBU-39. It points
  to the F-16 guide for the rest; with the switch on, the Reference screen's F-16 record shows it in place of the
  F-16's.
- [F-15](f15.md): the F-15C Baz: the TO 1F-15A-1 HUD, the DASH helmet, the APG-63, Sparrows.
- [F-15I Ra'am](f15i.md): our F-15I (Extras → F-15 version = Ra'am), a standalone guide: the F-15E HUD (NAV, SRM,
  MRM, the gun, CDIP, the GPS bombs' LAR, gear down), the CFTs' weight and fuel, the -229 engines, the APG-70I, the
  DASH with the Python 5, the GBU-31 / BLU109 JDAMs, GBU-39, SPICE1 and GBU-28, its Arming screen. With the switch on,
  the Reference screen's F-15 record shows it.
- [Lavi](lavi.md): the two-seat Lavi of the game's model: its wide-angle HUD (a reconstruction), the EL/M-2035 radar.
- [Mirage](mirage.md): the Mirage IIICJ Shahak: the CSF 95 gyro gunsight, the Cyrano radar, Shafrir 2 / AIM-9D.
- [F-35I](f35i.md): our F-35I Adir (Extras → F-35I replaces): the helmet's virtual HUD, the APG-81, the weapon bays,
  the built-in EOTS. It sits outside the Reference records, so the game shows it only as the PDF (the Lavi guide
  points to it).
- [F-4E](f4.md): the F-4E Kurnass: the AN/ASG-26 lead-computing sight, the APQ-120, the drag chute.
- [Kurnass 2000](f42000.md): the F-4E Phantom 2000 upgrade: its HUD reconstruction, the APG-76, laser / TV / HARM.
- [Kfir](cfir.md): the Kfir C7: the Elbit HUD reconstruction, the ranging radar, DEFA guns.
- [MiG-23ML](mig23.md): flown from the Mission Creator: the АСП-17МЛ sight (a reconstruction), the metric dials, the
  SPO-15 lamps, the R-60s.
- [MiG-29](mig29.md): flown from the Mission Creator: the ИЛС-31 HUD in km/h and metres, the Щель-3УМ helmet sight, the
  radar altimeter and AoA / g meter.

The file names follow the Reference screen's record folders (`f4`, `f42000`, `cfir`, `mig23`, `mig29`); `f16i`,
`f15i` and `f35i` are ours.

## Markdown

The guides use the Markdown subset of `iaf-reborn/menu/guide_md.gd`, which the PDF maker (`crates/iaf-tools/src/guide_pdf.rs`) reads too: `#` / `##` /
`###` headings, paragraphs, bold / italic / code, one-level lists, pipe tables, `---`, footnotes (`[^name]` in the
text, `[^name]: source` at the end, shown as `[name]`) and pictures on a line of
their own, `![caption](shots/<jet>/<name>.png)`. A numbered list right under a picture is its legend: one item per
numbered callout, in order.

## Pictures and PDFs

Setup's last step makes both (it needs a display, nothing else: a release bundle makes them with its own executable
on Linux, Windows and macOS). They show the original game's art, so they stay under `assets/converted/guides/` and
are never committed. From the checkout, by hand: `target/release/iaf-setup guides [jet …] [--only name,…] [--force]
[--assets DIR]` (the pictures with the `godot` on the PATH, then the PDFs).

1. The pictures: the game started with `-- --guide-shots` runs `iaf-reborn/setup/guide_shots.gd` in place of its
   menu (`menu/startup.gd`; Godot's export templates run no `-s` script; the header holds the entries' schema) for each
   entry of `<jet>.shots.json` (`crates/iaf-setup/src/guides.rs` starts the processes) into `shots/<jet>/<name>.png`,
   in a 3840×2160 frame whatever the screen's size. No window reaches the screen: on macOS the game runs as a hidden
   app (`open -g -j`); on Linux inside a private headless GNOME compositor (`mutter --headless`, on its Xwayland,
   Vulkan on the GPU), or where `mutter` is missing under `xvfb-run` with Mesa's software present path (slower;
   [rendering.md](../rendering.md) §1.5); Linux with neither fails the step and says to install one. The guides render
   on macOS; Windows opens the game's windows on the desktop and is not tested.
   - An entry sets the settings, the mission (`mc` builds a Mission Creator mission, 666: the MiGs fly only there),
     the start (mission, airborne, dive, final approach, the briefing TSD with its GPS targets panel, or the Arming screen), a placed
     target, actions (a radar lock, a store, the MFDs' pages, a camera on the target, a radar-designated point, the GPS bombs' PRE
     target on it), an outside camera pinned beside the jet
     (`camera`) and the crop: the whole frame, `hud`, `dash` (the helmet display), an MFD (`mfd_left`, `mfd_right`),
     both MFDs (`mfds`), `compass` (the panel compass dial), `panel` (a box around `crop_at`, [x, y] panel px of the
     1920-px strip) or `box` (`crop_box`, [x0, y0, x1, y1] fractions of the frame). `hud` and `compass`
     take `crop_w` (the box's width as a fraction of the frame; smaller zooms in) and `crop_dy` (the box moved down
     by that fraction of the frame's height).
   - `annotations` draw numbered yellow callouts with arrows: to a symbol found in the Real HUD's own output (a
     `text:` regex ends on the box the HUD draws that text in, `hud.gd` `prim_text_box`) or to a point of the crop.
     A reading that moves by a few feet between renders takes a pattern, such as `text:^[89]\d\d$`, and the guide
     says "about". A symbol not found fails the shot.
   - Each Godot process takes up to 4 shots, each from the default settings and a fresh mission; `GUIDE_JOBS` processes run at once (default half the cores, at most one per 2 GB of free memory). Thirteen
     shots take about 2.5 minutes on an 8-core laptop.
   - A picture whose stamp (`<name>.stamp`: its entry, the shot script, Godot's version, the frame size, the paths and
     sizes of the data a shot can show: `guides.rs` `shown`) still matches is kept. Left out are the scenery, roads and
     detailed models, and what other steps, a flight or Modern IAF's setup add later (compressed tiles, towns' names,
     marks). A picture by day with a stamp of the form before 25 December 2026 is kept and its
     stamp rewritten.
     A shot by night has `hour` in its entry and shows the city lights, so its stamp also holds the scenery's
     manifests. Setup makes the pictures by day in the step `guide-shots`, and those by night with the PDFs in
     `guides`, after the scenery.
     `--force` renders every one. Other game code is not in the stamp, so a game update keeps the pictures (in a
     release bundle the shot script is inside the game too); the wizard's redo renders them again, in a release bundle as
     in a checkout (`IafSetup.start`: a redo sets `force`): on "pilot guides: pictures by night, PDFs" (`guides`) all of
     them, on "pilot guides: pictures by day" (`guide-shots`) those by day. A FAIL line, a crash or a process stuck past
     `GUIDE_TIMEOUT` s per shot (default 600) fails the step. After a failed picture by day, `guides` still makes the
     pictures by night and the PDFs, which leave the missing picture out.
   - The Godot logs go to `assets/logs/guide-shots-<seconds>-<pid>/`, kept only when something failed. Each
     failure line ends with its process's log file, and the step's error lists the failed processes' logs.
2. The PDFs: each guide as an A4 PDF, drawn in Rust with no browser: a title page with the Reference screen's
   picture of the jet (a guide outside the records: its own `external` shot, if it has one), contents with links,
   the pictures with their legends kept on the same page. The text is set in
   Modern IAF's Heebo (the user, 25 Nov 2026: "Use heebo for guides also."):
   - The fonts, built into the program ([credits.md](../credits.md#the-pilot-guides-fonts)): Heebo for all text,
     Hebrew included, slanted for italic (Heebo has no italic); Noto Sans Mono for code; DejaVu Sans's arrows, maths
     signs and Cyrillic, which Heebo lacks. Text is shaped by rustybuzz (kerning, ligatures), Hebrew put in
     right-to-left order by unicode-bidi, and the PDF written by krilla with subsets of the fonts embedded, so its
     text can be searched and copied.
   - Line breaks at Unicode's line-break opportunities (UAX #14, unicode-linebreak): at spaces, after a hyphen or a
     slash before a letter (`F-16`, `1/2` stay whole), around dashes. A break inside a code span keeps room for the
     span's end padding.
   - Line heights: each inline box (bold, italic, code, a superscript raised 0.34 em, a fallback font) is its
     line height split around its font's ascent and descent rounded to 0.5 pt; a line is as tall as its boxes reach.
   - Borders print 0.5 pt (1 px) and 1.5 pt (2.5 px); table columns are CSS's automatic widths, header cells centred
     vertically; a picture keeps its ratio inside its border.
   - Page breaks: a line, a table row or a figure that does not fit starts the next page; a heading and a table's
     header row go to the next page with what follows them; a table's header row repeats; a break inside a
     paragraph, list item or table leaves at least two of its lines or rows on each page.
   It warns when a legend's length differs from the picture's callouts. A PDF newer than its Markdown, shots list
   and pictures, and made by the current layout (its producer's version, `PRODUCER` in guide_pdf.rs: an older PDF is
   made again), is kept unless `--force` (the wizard's "redo" on the step `guides`, and `iaf-setup --redo-all`,
   force the pictures and the PDFs).
