# Modern IAF: the setup wizard

The setup wizard builds the sim's data into `assets/`: the terrain, the airbases, the units and weapons, the jets'
flight data, the sounds and voices and the training missions. It is item [A3](plan.md#a3-the-setup-wizard). Start it from the repo root:

```sh
./modern-iaf-setup        # Windows: .\modern-iaf-setup.ps1
```

A release bundle ([docs/release.md](../../docs/release.md)) needs no Rust or Godot: the game opens this wizard itself
while the sim's data is missing, and with `--setup` (`setup` on Linux, `Setup.cmd` on Windows, `open -a "Modern IAF"
--args --setup` on macOS). Its first page then shows the data folder (per user, not `assets/` beside the game) with a
Change… button, and the Done page has no menu tick: the app is its own launcher.

`./start-modern-iaf` starts it too while the sim's data is missing (no `assets/converted/modern-iaf/missions/`, the last step's
output). Run it again at any time: a step whose inputs did not change is "up to date" and is skipped, and a run
that stopped resumes where it stopped.

Data built before 10 November 2026 sits in `assets/converted/iaf-2026` (the folder's old name). The launchers
(`./start-modern-iaf`, `./modern-iaf-setup` through the wizard, the `.ps1` twins) and `iaf-sim` move it to
`assets/converted/modern-iaf` on their first run and point the steps' stamps there at the new data path, so nothing is
built or downloaded again. A step whose code changed since its last run still runs again in the wizard, as after any
update.

## 1. What it needs

| need | why | Linux | macOS | Windows |
|---|---|---|---|---|
| Rust (cargo) | builds the extension the wizard runs in | with your distribution's package manager, or rustup.rs | `brew install rustup`, then `$(brew --prefix rustup)/bin/rustup default stable` | `winget install Rustlang.Rustup` |
| Godot 4.7 or 4.8 | runs the wizard | with your distribution's package manager, or godotengine.org | `brew install godot` | `winget install GodotEngine.GodotEngine` |
| GDAL | (the downloads carry it, docs/release.md §1) reads and reprojects the heights and the imagery; cuts the inland water and the scenery from OpenStreetMap (`ogr2ogr`) | with your distribution's package manager (GDAL's command-line tools, `ogr2ogr`) | `brew install gdal` | the GISInternals installer (`winget install GISInternals.GDAL`) |
| curl | (the downloads carry it) downloads the height tiles | with your distribution's package manager | in macOS | in Windows 10 and later |
| disk | the data (§4) | | | |

The launcher (`tools/launch-wizard.sh`, which the original game's `./setup` uses too) and `./start-modern-iaf` check Rust and
Godot 4.7 or 4.8 and say how to install a missing one (`tools/launch-checks.sh`). On macOS they add Homebrew's folders to
the PATH when `cargo` or `godot` is not on it (a start from a shell without Homebrew's setup). The wizard's first page checks GDAL, curl (in a release bundle, which ships both, it neither checks nor lists
them: `Settings.ships_tools`) and the free disk space for the
build, the Survey's sheets still to download included; Next waits until they are there, and the page
names the install command for the system it runs on. The Sentinel-2 tiles still to download (8.28 GB, the 14 tiles under the 8 m nodes, less those
already in `assets/source/imagery/sentinel2/`, `IafSetup.sim_s2_cached`) count too: when they would leave less
than 5 GB free, the page says how much of them is read online during the build instead of kept (docs/imagery.md §2),
and Next does not wait for that.

## 2. The pages

Each page in English and in Hebrew. The language is the sim's `Settings.language`, chosen on the first page and
saved; a Hebrew page is mirrored, every control included (`layout_direction` right to left). The window fills a
large screen by its UI scale (the containers stretch; nothing has a fixed page size).

Before Welcome, while either answer is missing, a page asks the first-run question of telemetry (Usage data and
Crash reports, each Send or Don't send; [telemetry-plan.md](telemetry-plan.md) §4.1, §4.7): the language picker is on
it, and Next waits for both answers, stored at once as the game's own settings. Under the questions the **Privacy**
link ("מדיניות פרטיות") opens the site's privacy page in the browser, in the page's language (`Settings.privacy_url()`:
moderniaf.fly/privacy/ or privacy/he.html). A test run never shows it.

1. **Welcome**: the language; what setup downloads and builds; the download, the disk use and the time (§4); the
   requirements; the **Attributions** button ("קרדיטים ורישיונות").
2. **Imagery**: what setup downloads for the ground's picture, with its disk use and time: the Survey of Israel 2 m
   photo over all of Israel (79 sheets, about 17 GB of downloads), with Sentinel-2 beyond it. The page offers no
   choice: Modern IAF always builds the Survey over all of Israel (`SURVEY_ID` "mapi2015" in
   `modern-iaf/setup/wizard.gd`, `SimInputs::with_survey`). Under it how to give setup Firefox's data.gov.il pass
   before Install, and "Copy a sheet's link" ([docs/imagery.md](../../docs/imagery.md) §8; `_survey_pass` in
   `shared/util/setup_wizard.gd`, the part of the original game's Survey choice without its scope). The sheets are
   kept in the data folder's `source/imagery/mapi2015/`; the page names that folder and the count when some are
   there already, and only the missing ones download. When the build does not fit the free space (with the Survey's
   sheets still to download), the page says so in Welcome's free-space line and Next waits.
3. **Install**: one row per step with its progress bar and state. The first row is
   `mapi2015-fetch`, the Survey's sheets: its row gives the download still to do (the missing sheets
   by their mean size), or "Nothing to download", read again each time the page shows. It runs before every other
   step and downloads only the missing sheets, as the original game's step of the same id does; with them all there it is up to date at once. A failure
   naming a data.gov.il link (the pass expired) shows "Copy the data.gov.il link above" under its reason.
   Before a run the rows say which steps are up to date (a background check; the Survey's download row is up to
   date with all 79 sheets on disk, and the terrain row says it runs while some are missing); during a run the page shows two estimates (see "Time left" below). Back becomes Cancel: the running steps
   stop at their next item. "Show the log" opens the log; the whole run is also in `assets/logs/modern-iaf-setup-<date>-<time>.log`.
   An optional step's row starts with its **Include** tick. A required step (`required` in `iaf_setup::sim_plan`:
   the terrain, the units and weapons, the flight data, the sounds and voices, the airbases and the missions; the sim
   cannot start or fly a mission without them) has no tick: it always runs, and its name stays in line with the
   ticked rows. A required id in the choice file (an older run's) is dropped when read, so that step runs. An
   optional step (Buildings,
   trees and roads; Ground and model textures) is on by default, and unticking it before the run leaves it out: it
   is neither downloaded nor built, its row says "left out", and the sim flies without it (Settings greys Scenery
   with "Left out in setup"). Under the terrain step's name, "Nothing to download" when its run reads only the
   caches (`sim_terrain::would_fetch` empty: every source by its name in `assets/source`, every Sentinel-2 node
   built, so a code change rebuilds the theatre with no download; the test `a_built_theatre_fetches_nothing`).
   The check only looks at files: it reads the airbases' layouts in the checkout the wizard runs from, whatever the
   working folder (`terrain_fetch_reads_the_repo_given_and_writes_nothing`).
   Under an optional step's name are its sizes: what it downloads ("Nothing to download"
   when `assets/source` already holds its files) and what it takes on disk (measured when built, else about a full
   build's size). The choice is remembered at once in `assets/converted/modern-iaf/setup.json` (`{"excluded":
   [ids]}`, `iaf_setup::sim_excluded`). Unticking a step that is already built asks **Remove its data?** with the
   space it frees: **Remove** deletes its outputs and stamp (`iaf_setup::sim_remove`), **Keep** leaves them. Its
   downloads in `assets/source` go only with the dialog's "Also its downloads" tick, and never the extracts the
   airbases' water is cut from. When another setup in this assets folder (`assets/install`) reads the same files, the
   downloads, and the textures' data, stay.
   "Redo every step" runs the steps that are up to date too; for the terrain that is a full rebuild (its finished
   units' marks are dropped). Each row's own **Run again** tick runs that step alone although it is up to date
   (ticking one after a finished run brings the Install button back). A skipped or failed step shows its reason under
   its row with **Retry** (in the page's language where the text is the wizard's own: no GDAL, offline), which runs setup again (the step keeps no stamp, so it runs); the status line counts the
   skipped steps. A step whose own check finds its outputs current (the scenery's `made_from`) is stamped like a
   step that ran, so the next preview says "up to date". Back from Install forgets the finished run, so other choices can be installed; a
   language change keeps it.
4. **Done**: whether the sim is set up, with two buttons. **Start the game** ("להתחיל לשחק") opens the sim's front
   end in the same process, as `./start-modern-iaf` starts it: the project's own window size (the wizard's 1100×720 at the
   UI scale goes), the player's full-screen choice, the joystick and keys from the files the run just built
   (`Settings.apply_devices()`), then `Settings.front_end_scene()`. The extension is built and the project imported
   already, because the wizard runs in the same project. **Close** ("סגירה") quits. Above the buttons, the tick
   **Add Modern IAF to the applications menu** ("הוספת הזרוע הארוכה לתפריט היישומים"; "the Start menu" on Windows,
   "the Applications folder" on macOS), on by default (see "Applications menu" below).

### Applications menu
The Done page adds Modern IAF to the system's own way of starting programs, with the app icon (the four-ship on the
navy tile, `modern-iaf/branding/`), so the player never opens a terminal again after the first setup. Each time the
page shows with its tick on, it writes the launchers anew (a moved repo gets new paths); unticking removes them at
once, and the choice is remembered (settings.cfg `[sim] menu_entry`, `Settings.menu_entry`). Ticking again adds them
again. When the script fails, one line under the tick says why ("The menu did not change: …").

| system | what the tick adds | the icon |
|---|---|---|
| Linux | `~/.local/share/applications/modern-iaf.desktop` ("Modern IAF", Hebrew name הזרוע הארוכה, runs `./start-modern-iaf`) and `modern-iaf-setup.desktop` ("Modern IAF — Setup", runs `./modern-iaf-setup`), Categories `Game;Simulation;` | `~/.local/share/icons/hicolor/<16…512>/apps/modern-iaf.png` and `scalable/apps/modern-iaf.svg` |
| macOS | `~/Applications/Modern IAF.app` and `Modern IAF — Setup.app`: bundles whose executable runs the launcher, so the Dock shows the icon from the start, during the build too | `icon.icns` in each bundle |
| Windows | the Start Menu folder "Modern IAF" with the shortcuts "Modern IAF" (`start-modern-iaf.ps1`) and "Modern IAF — Setup" (`modern-iaf-setup.ps1`), each a minimized PowerShell that shows the build | `modern-iaf/branding/icon.ico` |

The window matches its launcher: the game's window has the app id "Modern IAF" (`config/name`), which GNOME and KDE read
as `modern-iaf`, the `.desktop` file's name; `StartupWMClass=Modern IAF` covers X11.

The tick runs `tools/install-launcher.sh modern-iaf` (with `--remove` to take them away) or, on Windows,
`tools/windows/install-launcher.ps1 -Game modern-iaf` (`-Remove`): the scripts the original game's setup uses for its
own launchers (docs/setup.md). On Linux they follow `XDG_DATA_HOME`. `IAF_LAUNCHER_ROOT` puts every system's
launchers under one folder instead (its `applications/` and `icons/`, `Applications/`, `Start Menu/`): the tests set
it. A scripted run (`IAF_DEFAULT_SETTINGS=1`) changes the menu only under an `IAF_LAUNCHER_ROOT` it was given, never
the player's own.

The icon files are drawn by `tools/iaf-2026/logo.py`: `icon.ico` holds the 16 to 256 px PNGs, `icon.icns` the 16 to
1024 px ones, and the 48 px and larger PNGs use `icon.svg`, the smaller ones `icon_small.svg` (bigger jets). The project's
`config/icon` is `icon_256.png`; its export presets (Linux, Windows, macOS) are `modern-iaf/export_presets.cfg`
([docs/release.md](../../docs/release.md)).

### Time left
The Install page has two estimates, labelled so they are not mixed up:

- **This step** ("שלב זה"), in a running step's row: the step's own progress against the time it has run so far.
  The terrain step's bar weighs its parts by expected seconds (§3), so a slow download stretches the whole step's
  estimate. The terrain step's log line "Sentinel-2 tiles: … about 9 min left" covers the download only. The
  state column has a fixed width (300 px, the longest "about 2 h 00 min left" fits): the name, sizes and bar keep
  their place while the time left shows and changes; a longer text wraps to a second line.
- **All steps** ("כל השלבים"), under the status line: the steps still to finish, each by the seconds its last
  finished run took on this computer, times the part it still has to do. A step up to date counts 0. When a step
  still to finish never ran here, the line shows the step count instead of a guess ("All steps: step 4 of 7").
  The line is never shorter than a running step's own "about … left" (the longest one), and stays empty while
  under a second is left to measure, instead of "about 0 s".
  Each step that finishes records its seconds in `assets/converted/modern-iaf/<step>.secs`, beside its stamp
  (`iaf_setup::time_left`, `sim_expected`). The seconds are not part of the stamp, so they never decide what runs
  or downloads. Steps that run at once are added up, so the estimate can be high when two long steps overlap.

Why the Mac run (2026-11-09) showed "about 2:50 hours left" while the log said "about 9 min left": the 2:50 was
the terrain row's estimate (there was no total yet). With the Survey, the terrain bar gives the download
about 9 % of the step (13.8 MB/s assumed, `part_ends`) and the Survey's 2 m 75 minutes. The download ran at
5.3 MB/s, so the bar moved at less than half the assumed pace, and the row stretched the step's 80 minutes still to
come to about 2:50 hours (inferred from `part_ends` and the log line). The 9 minutes were the download alone.

The **Attributions** open from Welcome as a modal dialog over the page (Close or Esc closes it; it scrolls): every
source the sim is built from and every tool it is made with, with its licence lines (`shared/credits.json` `sim`, then
`made_with`; `wizard.gd` `credits`): the Copernicus DEM's two lines word for word ([terrain.md](terrain.md) §5), ESA
WorldCover's Sentinel-2 line, the Survey of Israel, OpenStreetMap (ODbL), OurAirports, the scenery's sources
(Microsoft's building footprints, GHS-BUILT-H, the Global Canopy Height), ambientCG, the freesound authors
([sound.md](sound.md) §6), Kokoro and BlueTTS, the models (the FlightGear F-16 and MiG-29, GPL; the F-35I, CC BY 4.0;
the enemy's vehicles and sites; our Eitam and tankers), NASA TP-1538, the fonts (Heebo, OFL; Hershey), the Yale Bright
Star Catalogue; then Godot, godot-rust, GDAL, PROJ and curl, Typst and DejaVu Sans Mono. The licence lines stay in
English in the Hebrew dialog.

The pages say only what the user decides or must know ([plan.md](plan.md) Rules).

| page | English | Hebrew |
|---|---|---|
| Welcome | ![Welcome](pictures/setup/welcome_en.webp) | ![Welcome, Hebrew](pictures/setup/welcome_he.webp) |
| Attributions (over Welcome) | ![Attributions](pictures/setup/attributions_en.webp) | ![Attributions, Hebrew](pictures/setup/attributions_he.webp) |
| Imagery | ![Imagery](pictures/setup/imagery_en.webp) | ![Imagery, Hebrew](pictures/setup/imagery_he.webp) |
| Install | ![Install](pictures/setup/install_en.webp) | ![Install, Hebrew](pictures/setup/install_he.webp) |
| Install, one optional step left out | ![Install, the textures left out](pictures/setup/install_left_out_en.webp) | ![Install, the textures left out, Hebrew](pictures/setup/install_left_out_he.webp) |
| Install, a built step unticked: Remove its data? | ![Remove its data?](pictures/setup/install_remove_en.webp) | ![Remove its data?, Hebrew](pictures/setup/install_remove_he.webp) |
| Install, a skipped step: its reason and Retry | ![A skipped step](pictures/setup/install_skipped_en.webp) | ![A skipped step, Hebrew](pictures/setup/install_skipped_he.webp) |
| Done | ![Done](pictures/setup/done_en.webp) | ![Done, Hebrew](pictures/setup/done_he.webp) |

### Look
The look is one file, `modern-iaf/setup/wizard_theme.gd`: Godot's default dark theme with Heebo
(`modern-iaf/data/fonts/`, SIL OFL 1.1) and the text kinds the pages ask for by name ("Heading", "Muted", "Note",
"Readout", "Card", "Primary": Done's Start the game, a white button with dark bold text). A new look replaces that file only. The strings are `modern-iaf/setup/strings_en.json` and
`strings_he.json` (formal, gender-neutral Hebrew). The page frame and the run are the one both games' wizards use,
`shared/util/setup_wizard.gd` (docs/setup.md "The wizard").

The top bar starts with the sim's logo, 52 px tall, in the wizard's language (`wizard.gd` `logo`: the horizontal
lockup, the four-ship mark beside MODERN IAF in English, beside הזרוע הארוכה in Hebrew; the user's pick of
2026-11-19, `modern-iaf/branding/`,
[front-end.md](front-end.md) §4), then "Setup". The window's icon is the project's (the four-ship on the navy tile).

## 3. The steps

The wizard runs `iaf_setup::sim_plan` through `iaf_setup::sim_run` (`crates/iaf-setup/src/sim.rs`), the same
dependency graph as the original game's setup: independent steps run at once, a failed step blocks what waits for it.

| step | does | waits for |
|---|---|---|
| `sim-terrain` | `iaf-sim terrain`: GLO-30 heights, Sentinel-2 colour, the Survey 2 m photo when chosen ([terrain.md](terrain.md)) | — |
| `sim-db` | `iaf-sim db`: the units and weapons ([data-formats.md](data-formats.md)) | — |
| `sim-fm` | `iaf-sim fm` (`crates/iaf-tools/src/sim_fm0.rs`): the jets' `bd.ibx` and envelopes ([flight-model.md](flight-model.md)) | — |
| `sim-own` | `iaf-sim own`: the sounds, the voices, the keys and the effects' art ([sound.md](sound.md)) | — |
| `sim-airbases` | `iaf-sim airbases`: the five bases (Ramon, Hatzerim, Nevatim, Ramat David, Tel Nof) on the terrain ([airbases.md](airbases.md) §9) | `sim-terrain` |
| `sim-missions` | `iaf-sim missions`: the training missions on the bases ([training.md](training.md)) | `sim-airbases`, `sim-db` |
| `sim-scenery` (optional) | `iaf-sim scenery`: the buildings, trees, roads and city lights ([scenery.md](scenery.md)); skipped without GDAL's `ogr2ogr`, or offline with a file still to download; the sim flies without it; built without some optional sources (offline, a failed fetch) it ends "skipped" with "Built, incomplete: N sources" and Retry, writes no stamp, and the next run fetches only the missing files and builds again | `sim-airbases` |
| `sim-textures` (optional) | the ambientCG CC0 materials (the original game's `textures` step, shared): the zips (about 310 MB) kept in `assets/source/ambientcg`, packed into `assets/thirdparty/ambientcg`: the Ground textures, the Model detail and the scenery trees' foliage; skipped offline, and up to date when the original game's setup already fetched them | — |
| `sim-terrain-iran` (optional, off until ticked) | `iaf-sim terrain-iran`: the Epic Fury map east of the theatre, Jordan, Iraq and Iran ([terrain.md](terrain.md) §18): about 15 GB of downloads (range reads of the overviews, the GLO-30 and GLO-90 tiles, two OpenStreetMap extracts, Microsoft's building footprints over the target areas), kept in `assets/source`, and 0.81 GB on disk (the ground and the target areas' buildings). Unticked by default: a player who never flies the campaign downloads nothing for it; the choice file (`setup.json`) lists it under "included" once ticked, and `iaf-sim terrain-iran` ticks it. A map built on another machine and copied in is up to date (terrain.md §18.5) | — |

The same steps from a terminal, from the repo root. `iaf-sim <step>` runs that step through the same graph and stamps
(the steps it waits for first, when they are not up to date), so a step built here is "up to date" in the wizard
(the user, 2026-11-13: "cli setup should have stamps always"); `--redo` runs the named steps anyway:

```sh
cargo build --release -p iaf-setup --bin iaf-sim
target/release/iaf-sim terrain
target/release/iaf-sim terrain-iran   # the Epic Fury map (optional; ticks it in the wizard)
target/release/iaf-sim all            # every step of the wizard's plan
target/release/iaf-sim adopt          # only stamp what was built without a stamp, and list each step's state
```

**Assets are built through this pipeline only** (the wizard, `iaf-sim <step>`, `iaf-setup`): agents and briefs never
call a compiler around it, and never copy a folder of `assets/converted` in by hand. `iaf-sim terrain --box … | --out …`
builds a theatre elsewhere (tests, studies): not the theatre setup reads, so not a step and not stamped.

Outputs built without a stamp (by `iaf-sim` before 13 November 2026, or by hand) are adopted before every preview
and run, the wizard's and `iaf-sim`'s (`iaf_setup::sim_adopt`): a step with no stamp file whose output is current gets
the stamp it would have written. Current means: the terrain's `meta.json` holds the `built_from` a run would compare
(its inputs and the rules of its photo, `sim_terrain::stamp`); the scenery's own stamps hold (`sim_scenery::current`);
any other step's output is newer than every file that decides it (its code in the repo, its authored data). A step waiting for a step that will run is not adopted. `iaf-sim` builds with the Survey photo from the sheets on disk and downloads none. A pull
that changed a step's code makes its files newer than the output, so that step runs (tests
`current_outputs_without_stamps_are_adopted`, `a_step_run_alone_writes_the_wizards_stamp`).

The terrain step's progress bar follows the colour branch, the longer of its two (the heights run beside it): the
Sentinel-2 tiles' download by the bytes still to fetch (at 13.8 MB/s), then the 32 m nodes, the 8 m nodes and the
Survey's 2 m when chosen, each by its expected seconds (`part_ends` in `sim_terrain.rs`), so the wizard's time left
holds steady through the step.

Each step keeps a stamp, `assets/converted/modern-iaf/<step>.stamp`: the fingerprint of the code that makes its output
(`stamp::STEP_SOURCES`), the authored data it reads (each file's size and CRC-32) and the
stamps of the steps it waits for; paths are relative to the repo, so a stamp is the same in every checkout and on every
system. The terrain's stamp holds what `iaf-sim terrain` itself compares (the box, the detail area, the Survey sheets'
names and sizes, the airbases' layouts, whose outlines mask the Survey photo, the rules of its photo). The steps after
the terrain take only its box and its height nodes' CRC-32s into their stamps (`Stamp::view`), so a change of the
terrain's colour alone (the other imagery, the photo's levelling) runs the terrain and the scenery, whose roofs and
walls take the photo's colours (its stamp holds the terrain's `built_from`), and not the airbases or the missions. A theatre built before the airbases were part of
its `built_from` (3 November 2026) runs once more: its finished units' marks make that a matter of minutes. Inside a step the terrain resumes by its own marks (`.work/`): a cancelled or failed run keeps its finished
units and DEM tiles.

Downloads are kept by their source file name under `assets/source` and are never fetched again because the code
changed. The stamps cover the compilers only: the GLO-30 tiles, the Sentinel-2 tiles and their listings, the Survey sheets and the OpenStreetMap extracts are found by name in
`assets/source/` (a whole Sentinel-2 tile there is used as it is, edge tiles too; an edge tile not on disk is cut
once into its kept 20 m extract, `<tile>_20m.tif`, [terrain.md](terrain.md) §1.1). The Sentinel-2 tiles are listed
and read only while one of the terrain's Sentinel-2 units is still to do: a built theatre rebuilt for anything else
(its photo, its code) fetches nothing (`sim_terrain::would_fetch`, the terrain row's "Nothing to download").

### After a change

On each start, `./start-modern-iaf` and the downloaded game look for steps whose stamps no longer hold (a new
version changed their code, or added a step), and for Survey of Israel sheets still missing (step `mapi2015-fetch`,
which keeps no stamp), and offer to run them: a dialog with Update / Later and the size of any new download.
Update opens the wizard on Install, runs those steps with their progress and goes on to the Hangar
([../../docs/release.md](../../docs/release.md) §7.2). Settings → General → Updates on start chooses Ask (the dialog), Always download
(the steps run without asking) or Never.

## 4. Sizes and times

Measured on the developer's Linux laptop (Intel i7-1185G7, 8 threads), 3 November 2026 ([terrain.md](terrain.md) §7); the
Sentinel-2 column 8 November 2026 (§7).

| | size or time |
|---|---|
| download, once | GLO-30: 627 MB, kept in `assets/source/dem/`; the Sentinel-2 tiles: 8.28 GB (the 14 under the 8 m nodes), kept in `assets/source/imagery/sentinel2/`, with the edge tiles' 20 m extracts (about 0.34 GB, estimated) ([terrain.md](terrain.md) §1.1); the Survey's sheets not yet there, kept in `assets/source/imagery/mapi2015/`: 17.3 GB for all 79 (data.gov.il's sizes) |
| theatre on disk | 3.57 GB |
| the other steps | about 20 MB, and the OpenStreetMap extracts the airbases' inland water is cut from: 450 MB, kept in `assets/source/scenery/` and `assets/source/roads/` (the scenery reads them too) |
| disk use in all | about 30 GB: 12.6 GB and the sheets' 17.3 GB |
| time | 1 h 42 min; of it the Sentinel-2 part of the terrain about 17 min: the tiles' download about 10 min (8.28 GB at 13.8 MB/s, inferred), Sentinel-2 at 32 m and 8 m about 2 min, the coarser levels about 1 min, the DEM's 2 min beside them; a later run a few minutes (inferred from §7 and [terrain.md](terrain.md) §7 until measured) |

The other five steps take seconds together. The first page shows these figures.

## 5. Checks

- `cargo test -p iaf-setup`: the plan's order, the Survey's download step first and only for the Survey choice,
  counting only the missing sheets and up to date with them on disk (the preview too), the stamps (a second
  run is all up to date, the Survey choice runs the terrain, the airbases and the missions again, a changed airbase outline the terrain), a terrain redo drops its
  marks, inputs relative to the repo; every sim step's source row holds every module its
  code reaches.
- `cargo test -p iaf-setup --test no_refetch`: with every source in `assets/source` (the edge tiles' 20 m extracts
  too), both games' fetchers make no `curl` or `gdal_translate` call (fakes on the PATH record any).
- `modern-iaf/tests/test_setup_wizard.gd` (headless, `IAF_ASSETS_DIR` at an empty folder): the four pages in order in
  both languages, the mirrored layout, the approved Hebrew words, the Attributions dialog (opens from Welcome,
  mirrored, the Copernicus lines word for word, every attribution, closes with Esc and with Close),
  no other game named, the Imagery page with no choice (no scope pick, the pass guidance and the sheet link), the
  free space counting the whole Survey, its download row first with the missing sheets' size, fewer with some
  sheets on disk (fake sheets, nothing downloaded), the Install rows and their preview, abandoned preview
  checks fetched, a finished run kept through a language change and forgotten by Back; Done's menu tick on by
  default, the launchers and the icon written into a scratch `IAF_LAUNCHER_ROOT` (the `.desktop` file's lines on Linux),
  removed when unticked, the choice kept, added again when ticked. `tools/test.sh` gives it a scratch folder.
- The pictures: `tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 SHOT_DIR=<dir> -- --log-file <log> --path modern-iaf
  --resolution 1100x720 -s ../modern-iaf/tests/_setup_wizard_shot.gd`.
- A real run, 3 November 2026: §6; a run from nothing, 8 November 2026: §7.

## 6. A real run

On this laptop, 3 November 2026, from an assets root with none of the sim's files but the downloads and the built
theatre's tiles (`source/dem/` and the Survey sheets linked in, the theatre's levels hard-linked: what a machine that
built the terrain before keeps), the Survey choice:

| run | what ran | time |
|---|---|---|
| first | all six steps: `sim-terrain` found its `built_from` unchanged and ended at once; the units and weapons, the flight data, the sounds and keys, the airbases and the missions were built | 16 s |
| second | none: all six up to date | 0.5 s |

The M0 probe on that root: 41 PASS, 0 FAIL, and one NEEDS DATA, the cockpit check of that day (item E1's, a PASS / FAIL
check from 2026-11-08 on). A terrain built from nothing takes the times of §4.

## 7. Fresh-root run (2026-11-08)

The path a new Mac user takes ([README](../README.md) "Run it on a Mac"), on this laptop, from a new worktree (its
first build and first import) whose `assets/` was an empty folder with only `source/dem/` linked in (the GLO-30
tiles: their 2 min download skipped), Sentinel-2 everywhere.

| step | time |
|---|---|
| `cargo build --release -p iaf-godot`, from nothing (the first part of `./modern-iaf-setup`) | 6 min 32 s |
| Godot's first import of `modern-iaf/` (`tools/godot_import.sh`) | 12 s |
| the wizard's Install, all six steps (driven headless: Next, Next, Install) | 14 min 8 s |
| … of which `sim-terrain`: heights 15 s, Sentinel-2 at 32 m 3 min 11 s, at 8 m 9 min 17 s, the coarser levels 1 min | 13 min 45 s |
| … and `sim-db`, `sim-fm`, `sim-own` (beside the terrain), then `sim-airbases`, `sim-missions` | seconds |
| the wizard again: all six up to date | 2 s |
| the same steps from a terminal (§3): the terrain up to date, the rest rebuilt | 16 s |

This run read Sentinel-2 online, tile by tile as the nodes needed it: the machine's network traffic during the
Install was 8.3 GB (the laptop's whole traffic). Setup keeps the tiles (main d7cf6757): the tiles under the 8 m nodes
are downloaded once into `assets/source/imagery/sentinel2/`, and a run with all of them there uses
no network ([terrain.md](terrain.md) §1.1). The root then held the theatre (469 MB) and the sim's own files (8 MB).

On that root:

| run | result |
|---|---|
| the M0 probe | 41 PASS, 0 FAIL, the one NEEDS DATA of item E1 (no 2D panel in flight) |
| `modern-iaf/tests/test_front_end.gd` (Home to a mission, a `--mission` flight to its debrief) | 126 PASS, `RESULT PASS` |
| `modern-iaf/tests/test_mvp.gd` (both missions for the three jets, to their debriefs) | 57 PASS, `RESULT PASS`, 3 min 39 s |
| `./start-modern-iaf` (Home) and `./start-modern-iaf -- --mission 2011` and `2012`, real render, 75 s each | the screen and both missions start; no script error |

What a fresh machine hit in that run (each handled on branch `wt/iaf-2026-freshroot`):

- The wizard's time left jumped (2 min, then 38 min) because the terrain's progress restarted at each part: one bar
  over the parts handles it, each part by its expected seconds, the tiles' download by its bytes (§3).
- The scripted way named `iaf-sim terrain` and `iaf-sim all` only; the flight data (then `fm0.py`) was a step of its own (§3). Since 9 November 2026 `iaf-sim all` writes it too (`iaf-sim fm`).
- §4 and the first page said 26 min and 450 MB for Sentinel-2 everywhere: measured 16 min (with the DEM download)
  and 469 MB.
- The first page's Download named the heights only: it names the Sentinel-2 tiles' one download too (§1),
  and the disk use counts them. In Hebrew a size in a sentence showed its unit first ("MB 627"): each size is one
  left-to-right piece.
- `./start-modern-iaf` looked for the sim's data under `assets/` only, not under `IAF_ASSETS_DIR` as the game does.
- macOS: Homebrew's rustup puts `cargo` in `opt/rustup/bin`, off the PATH; the launchers add it (§1).

Each flight on that root also logged two errors, `converted/fonts/hud.fnt` and `converted/cockpits/f16/cockpit.json`
not found: the shared HUD and 2D cockpit looked for the original game's converted files. Item
[A4](plan.md#a4-the-gate), the gate, has since closed both (the sim's own HUD font and cockpit data).
