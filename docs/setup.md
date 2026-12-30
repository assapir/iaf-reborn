# Setup pipeline

Setup turns your own copy of Jane's IAF into everything the game reads under `assets/`. Three front ends run it:

- `./setup`: the setup wizard, a window that asks for the inputs and shows each step ([below](#the-wizard)). A
  release bundle opens the same wizard from the game: on its first start, from the CD launcher's INSTALL, and with
  `--setup` (its `setup` / `Setup.cmd`); its data goes to the per-user data folder, which the wizard's first page shows
  and can change ([release.md](release.md) §2).
- `tools/setup-cli.sh [--patch P] [--hebrew-iso ISO] [--imagery …] [--scenery[=buildings|trees]] ISO [Brief.zip Menu.zip]`:
  the scripted way, a wrapper over `iaf-setup` below (every option of it works). `--patch` also reads the `IAF_PATCH`
  environment variable, `--hebrew-iso` `IAF_HEBREW_ISO`. Without the ISO the last run's inputs (`assets/setup.json`)
  are used, with the options given added; steps whose stamp holds are skipped. With a display it renders the pilot
  guides too (`--guides`).
- `crates/iaf-setup`: the same steps in-process, for the setup wizard. Its small CLI is for testing:
  ```sh
  cargo run --release -p iaf-setup --bin iaf-setup -- [--assets DIR] [--patch P] [--hebrew-iso ISO] [--imagery sentinel2,mapi2015,mapi2015-bases] \
      [--guides] [--scenery] [--scenery-kinds both|buildings|trees] [--refresh-imagery] [--redo-all] ["/path/to/Jane's IAF.iso" [Brief.zip] [Menu.zip]]
  cargo run --release -p iaf-setup --bin iaf-setup -- check <file>      # what a CD image, patch or pack is
  cargo run --release -p iaf-setup --bin iaf-setup -- guides [--only name,…] [--force] [--game EXE] [jet …]   # the pilot guides
  ```

## What you give it

| Input | Needed | What it adds |
|---|---|---|
| The English CD image | yes | the install and every conversion |
| The v1.1 patch | no | the v1.1 files (docs/v1.1.md); the v1.0 originals stay in `assets/v1.0` |
| The Hebrew CD image | no | every translated briefing and menu file, the Hebrew startup splash and Graphics page |
| `Brief.zip`, `Menu.zip` | no, only without the Hebrew CD | the Hebrew briefings and menus (docs/packs.md) |
| Imagery sources | no | modern terrain imagery (docs/imagery.md) |
| Pilot guides | no | the guides' pictures and PDFs (nothing else to install, also in a release bundle; the renders run out of sight: on macOS as a hidden app, on Linux in a private headless `mutter` (GNOME), else under `xvfb-run`, one of which it then needs; on Windows game windows open briefly) |

The English CD is always the base: the Hebrew CD's `iafjets.exe` is the copy-protected build, and the English v1.1
patch does not apply to it (packs.md). The Hebrew CD adds the translations.

`check_cd` tells the CDs apart: the install script and archive make it a Jane's IAF CD, Hebrew menu strings make it
the Hebrew CD, and the English CD's `iafjets.exe` is a release the tools know.

## Steps

Each step waits only for the steps whose output it reads. Steps that wait for nothing in common run at the same time,
and each step uses every core inside.

| Step | Waits for | Writes |
|---|---|---|
| `extract` | | `assets/install` |
| `patch` | extract | `assets/v1.1`, `assets/v1.0`, the patched files in `assets/install` |
| `fonts`, `cockpits`, `reference`, `menu`, `missions`, `theatre`, `icon` | the install | `assets/converted/…` |
| `hebrew` | the install | `assets/packs/he` |
| `briefings`, `keys` | the install, hebrew | `assets/converted/briefings`, `keys.json` |
| `menu_he` | the install, hebrew | `assets/converted/menu_he` |
| `arm` | menu, menu_he, models | each menu set's `arm/jets/x_<plane>.png`: every extra plane's arming art, the F-15I's once `models` has made its front view |
| `aircraft`, `objects` | missions | `assets/converted/planes`, `objects` |
| `airbases` | theatre | `assets/converted/terrain/airbases.json`, `airbases/` |
| `launcher` | icon | the desktop launcher (`tools/install-launcher.sh`), its icon from this data folder; on Windows `assets/converted/iafjets.ico`, `setup.ico` |
| `extras` | the install | `assets/converted/extras/cockpit`: Modern IAF's TSD map and ground-map picture compiled into the 1998 frame (the picture's terrain from the install's `isr.bmp`), its RWR symbols and ADI ball, for the Extras options (docs/deviations.md §2: Briefing map Modern, MFDs (F-16) Real); no stamp, it runs each time (about a second) |
| `textures` | | `assets/source/ambientcg`: the zips; `assets/thirdparty/ambientcg`: the CC0 textures of Ground textures and Model detail (about 497 MB download; docs/rendering.md §1.4, §9) |
| `models` | aircraft | `assets/source/f15` (the FlightGear F-15's files, ≈ 20 MB download, GPL-2.0-only), `assets/converted/models/f15/f15c.glb`, the detailed F-15, and `f15i.glb`, the F-15I Ra'am (reborn's), and Modern IAF's Ra'am with its pictures in `assets/converted/own/planes/f15i/` (its front view is the Ra'am's Arming art: docs/f15i.md §7.1; docs/aircraft-models.md §6, §6.7) |
| `sentinel2`, `mapi2015-fetch`, `mapi2015` | airbases (`mapi2015-fetch` nothing) | `assets/source/imagery/ready`: the photos ready-made ([imagery-package.md](imagery-package.md)), or their sources; `assets/converted/imagery` |
| `imagery-refresh` | airbases | the imagery layers on disk that were not chosen, their units made under older rules converted again (`--refresh-imagery`, after a restore from a mirror; docs/imagery.md §2) |
| `scenery-fetch` | | `assets/source/scenery`: the sources the chosen kinds need (both 520 MB, buildings 373 MB, trees 267 MB, and for the rest of the theatre 1816, 1522 or 294 MB; docs/scenery.md §1.7); `assets/source/roads`: the other countries' road extracts (366 MB, each optional; docs/scenery.md §1.1). Ready-made (1449 MB, for both or buildings only) when that is the smaller download, else from our copies, then the sources' own servers ([imagery-package.md](imagery-package.md) §2.1) |
| `roads` | scenery-fetch, missions, airbases | `assets/converted/roads`: the theatre's road layer (docs/scenery.md §6) |
| `scenery` | mapi2015, sentinel2 (when chosen), scenery-fetch, missions, objects, airbases | `assets/converted/scenery`: the chosen kinds, buildings and trees, buildings only or trees only (docs/scenery.md §1.6) |
| `bc1` | theatre, the imagery steps | a BC1 `.dds` beside each colour tile (docs/rendering.md §1.5) |
| `guide-shots` | the conversions (`fonts`, `cockpits` and `extras` too) and the imagery | the pilot guides' pictures by day |
| `guides` | guide-shots, scenery | their pictures by night, which show the city lights, and the PDFs |

"The install" is `patch` when a patch is given, else `extract`. A failed required step stops the setup; the steps
that wait for it do not run. `launcher`, `textures`, `models`, the imagery, `bc1`, the scenery and the guides are optional: their failure stops only
the optional steps that wait for them. A required step waits for an optional one to end, not to succeed, and `guides` waits for the scenery and
`guide-shots` the same way: `arm` runs after a failed or offline `models` and leaves only the F-15I's art out, and a
failed picture by day leaves the pictures by night and the PDFs to be made.

`textures` (`iaf_tools::thirdparty`, CLI `iaf-textures`) fetches each material of `thirdparty::LISTS` with curl, from
our server ([imagery-package.md](imagery-package.md)) or else from ambientCG, into `assets/source/ambientcg` (kept under
the zip's own name), checks the zip against the pinned SHA-256 and packs its maps. A material done before is kept, so
the step is up to date without the network; new packing code packs again from the kept zips. A kept zip damaged since
its check is removed and downloaded once more. A try that is cut or stalls keeps what it brought and the next goes on
from there, for as long as each brings something. A file the server refuses is asked for again after the others, after
10, 30 and 90 seconds; when three in a row bring nothing (under 64 kB), the rest waits for the next round. If it still
does not come the step fails, the other files stay, and the next run downloads only what is missing. The CLI reads
ambientCG alone. When a file is
missing and ambientcg.com cannot be reached the step is skipped with a note, and Graphics → MORE → Ground textures and
Model detail stay Original. A checksum mismatch (the file on ambientCG changed) fails the step and leaves nothing
behind.

`models` (`iaf_tools::f15`, CLI `iaf-convert f15-detailed <assets>`) downloads the files of `f15::SOURCE` from
raw.githubusercontent.com at a pinned fg-aircraft commit, checks each against its SHA-256 (files done before are
kept), then converts them with the original F-15 into the detailed F-15C and the F-15I. When GitHub cannot be reached the step is
skipped with a note, and the F-15 stays Original with Models Detailed. The wizard's step line names the model's authors
and licence.

`bc1` (`iaf_tools::bc1`, CLI `iaf-terrain bc1 <tile-dir>…`) pre-compresses the terrain's colour tiles: for each
`L*/c_*.jpg` of the theatre and of the imagery layers the game is set to show (Graphics → imagery: the
`imagery_israel` and `imagery_outside` values in the game's `settings.cfg`; every converted layer when there is no
settings file) it writes `c_*.dds` beside it, BC1 with every mipmap
down to 1 × 1 (a 128-byte DDS header, FourCC DXT1; a 2 × 2 box filter per mip, texpresso's range fit). The game then
loads a tile without decoding or compressing it. A tile whose `.dds` is missing or older than its JPEG is written
again, so a run after new imagery picks up only the new tiles; the step is up to date when there are none. Measured on
the 8-thread i7-1185G7: 9007 tiles (the theatre and `mapi2015_modern`) in 351 s, ≈ 39 ms a tile.

A layer chosen later in the game loads through the run-time fallback (the JPEG compressed on the CPU) until the
next setup run writes its `.dds`. Each 1024-pixel tile takes 699 KB (the JPEGs ≈ 200–400 KB), so the step adds about
1.8–3.4 times the tiles' size, and only for the chosen layers: Survey of Israel and Sentinel-2, one variant each,
come to about 10.7 GB with the theatre, against about 20 GB for every variant.

| tiles | count | JPEG | `.dds` |
|---|---|---|---|
| `terrain/theatre` | 2342 | 0.59 GB | 1.64 GB (measured) |
| `imagery/mapi2015_modern` | 6665 | 2.53 GB | 4.66 GB (measured) |
| `imagery/mapi2015` | 6665 | 2.63 GB | 4.66 GB |
| `imagery/sentinel2`, `sentinel2_modern` | 6247 each | 1.27 GB, 1.37 GB | 4.37 GB each |

## Running only what changed

Each step writes a stamp next to its output (`<output>.stamp`). The stamp lists:

- the step's code: one fingerprint of the source files that decide its output (the first line, `iaf-setup <hash>`;
  see "A step's sources" below);
- every outside file the step reads (the CD image, the patch, the packs, the extra planes), with its size and CRC-32;
- the stamps of the steps it waits for.

An outside file counts by its content, not its path. The same CD image or patch at another path keeps the stamp, so
nothing reruns, and so do the extra planes in another checkout (the `launcher` step names the checkout, and runs
again there). A CD image, patch or pack that has been deleted since setup also keeps the stamp: what was made from it
is still in `assets/`.

When a step's stamp is the same as last time and its output is still there, the step is "up to date" and does not
run. A changed input therefore redoes its step and the steps after it, and nothing else. `--redo-all` runs every
step anyway.

While a step runs, `<output>.unfinished` stands beside its stamp's place; it goes when the step is done. A step that
was stopped half way keeps it, so what it left is made again. One wizard's run at a time works in an assets folder
(`setup.lock`): a second one waits until the first has ended.

Downloads are kept by their source file name under `assets/source` and are never fetched again because the code
changed. A stamp holds code, inputs and the stamps before it, never a download: a fetch is up to date when its file is there under that name and its size or pinned hash matches. New code
runs the conversion again from the kept files (`crates/iaf-setup/tests/no_refetch.rs` checks this for both games'
fetchers with a `curl` and a `gdal_translate` that fail on any call).

Running setup again is how you add or redo things. Every run of the wizard or the CLI saves its inputs in
`assets/setup.json`. The wizard fills its pages from them. The CLI uses them when no ISO is given, plus the options
given; with no `setup.json` it asks for the CD image (and `--patch`) once. A file or pack folder given on the command
line must exist.
Add an extra, for example `--imagery sentinel2`, and only its steps and the steps that wait for them run.

On each start the game offers to run the steps whose stamps no longer hold (Extras → "Updates on start"):
[release.md](release.md) §7.2.

### How long it takes

Measured on 27 December 2026 on a Windows PC with nothing else running (Core i5-6600K, 4 threads): the whole setup with
both photos, the scenery and the guides, every download already on the disk. "Before" is the setup of 25 December 2026.
Steps run side by side, so their times add up to more than the whole.
"Now" is this version's setup code in the game bundle of 25 December. That bundle's 3D cockpit does not fit the newer
library, so the four F-16 and F-16I 3D cockpit pictures were not made; the second run's half minute went on trying them
again.

| step | before, minutes | now, minutes |
|---|---|---|
| the game's own conversions | 0.8 | 0.8 |
| `theatre` | 1.3 | 1.4 |
| `airbases` | 0.6 | 0.6 |
| `models` | 0.4 | 0.4 |
| `mapi2015` | 71.5 | 62.3 |
| `sentinel2` | 28.4 | 44.5, beside `mapi2015` and `roads` |
| `roads` | in `scenery` | 5.9, beside the photos |
| `scenery` | 53.5 | 48.6 |
| `bc1` | 33.3 | 28.9 |
| `guide-shots` and `guides` | 33.3 | 19.8 and 2.8 |
| **the whole setup** | **127** | **116** |
| **setup again, nothing changed** | | **0.5** |

The results are the same files: of 114 039, 113 730 are byte for byte equal. The others are the guides' pictures and
PDFs: the clouds in the pictures are random, and the four pictures above are missing. The photos, the scenery and the compressed tiles are computing work on every core, so a
processor with more cores shortens them.

**Tested and dropped (27 December 2026)**: a faster blur in `imagery.rs` for the photos. It saved 4 % of the processor
time, and `imagery.rs` is a source of `theatre` and `airbases`, so everyone's next setup would have made both again.

### A step's sources

New code redoes only the steps whose sources changed, and the steps that wait for them. Each stamped step lists its
sources in `STEP_SOURCES` (`crates/iaf-setup/src/stamp.rs`). A source is a file, a folder (every file in it) or
`Cargo.lock:<crate>` (the crate's locked version, for a library that decides the output, such as `image` for the
pictures). `crates/iaf-setup/build.rs` fingerprints each file. A Rust file's comment lines and `mod x;` lines are
left out of its fingerprint, because they change no output. The build stops when a listed source is missing, so a
build never makes fingerprints that ignore the code. Cargo reruns `build.rs` only when a source is newer than its
last run. In a target folder shared by several worktrees (`tools/worktree.sh`), that last run can come from another
worktree. Then a build keeps that worktree's fingerprints: on 2026-11-16 the `airbases` step read "up to date" after
a `sim_bases.rs` change. Before building a worktree into a shared target, run `touch crates/iaf-setup/build.rs`. In a
single checkout, `git pull` writes the changed files after the last build, so the script reruns by itself.

| Steps | Sources (besides iaf-tools' `lib.rs`, iaf-formats' `lib.rs`, `bytes.rs`, `terrain_types.rs`) |
|---|---|
| `extract` | `extract.rs`; iso9660, esa, ssf; `explode`; `crates/iaf-setup/src/bodies.rs` |
| `patch` | `patch.rs`, `rtpatch.rs`, `exe.rs`; `bodies.rs` |
| `hebrew` | `pack.rs` and extract's sources (the Hebrew CD); `bodies.rs` |
| `fonts`, `cockpits`, `briefings`, `reference`, `menu`, `menu_he`, `keys`, `missions`, `aircraft`, `objects`, `icon` | `convert.rs` and what it reaches (`aircraft.rs`, `exe.rs`, `gltf.rs`, `mis.rs`, `plane.rs`, `sim_files.rs`, `smooth.rs`, `upscale.rs`; emf, ini, menu, model, refs, rtf, winfnt, xfile); `image` |
| `arm` | as `cockpits`, and `bodies.rs` |
| `theatre`, `airbases` | `terrain.rs`, `airbases.rs`, `georef.rs`, `imagery.rs`, `runway_fix.rs`, their two data files; ini, lzo, ptt; `image` |
| `models` | `f15.rs`, `thirdparty.rs`, `data/f15-livery`; ac3d; `image`; the Ra'am's (`raam.rs`, `raam_paint.rs`, `raster.rs`, `aircraft.rs`, `data/raam`, `f15i.tail.json`, iaf-flight's `model_pose.rs` and `params.rs`; `rayon`) |
| `launcher` | `tools/install-launcher.sh`, `tools/windows/install-launcher.ps1` |

`progress.rs` (the log, the threads) is in no step's sources. The steps whose work is in iaf-setup itself (extract,
patch, hebrew, arm) have their bodies in `crates/iaf-setup/src/bodies.rs` and list that file.
`crates/iaf-setup/src/steps.rs` (each step's call, and the steps without a stamp) is in no step's sources, so a
change to a stamped step's call there needs its step redone by hand (`--redo-all`, or the step's stamp deleted). A new step whose work is more than a
call into iaf-tools puts that work in `bodies.rs`.

To add a stamped step, give it a row in `STEP_SOURCES`: the module its run function calls and every module and data
file that module reaches. `cargo test -p iaf-setup` checks that every stamped step has a row, that every listed source
exists, and that a row holds everything its files name (`crate::…`, `iaf_formats::…`, `include_str!` /
`include_bytes!`). It does not follow calls into iaf-flight, iaf-avionics and iaf-ai: list those files by hand.

The imagery steps keep their own marks per work unit instead: a run converts only the units that are missing or
were made under older rules, and is up to date when there are none. `scenery-fetch` is up to date when every file has
its `.ok` mark, `roads` and `scenery` when their manifests' `made_from` matches (docs/scenery.md §1.5). The guides decide per
picture.

The downloads (`scenery-fetch`, `textures`, the Survey sheets) treat a transfer under 1 kB/s for 60 s as a stall
(`CURL_PATIENCE` in `crates/iaf-tools/src/thirdparty.rs`). A Survey sheet that fails (a stall, a reset connection) is
tried 5 more times. The other downloads go on from the failed file's `.part` in the same run, with 5 more tries in a row
that bring nothing (`textures` has its own pauses, above). All keep the `.part`, so the next run resumes it; a server
that cannot resume starts the file again. For every download but the Survey sheets, what an earlier run left mends
itself on the next one: a whole `.part` is checked and kept; one that ends in other bytes, or a kept file whose size is
not the pinned one, is downloaded again. An empty or short answer is a failed download ("the server sent nothing"),
asked for twice more after 3 and 15 s; a web page in place of a file (a server's maintenance notice) is one at once
("the server is unavailable"), for every source of both games; only a whole file with other bytes is reported as
changed. A file that fails does not stop the others downloading beside it: they finish, the failure is logged with the
file's name, and the rest of the theatre's scenery then tries only the failed files once more.

**Untested**: the Survey sheets through a real browser on Windows (a tab per link, data.gov.il's check page, the save
into Downloads). The unit tests of `mapi2015_fetch.rs` run that path with a fake browser and a fake site.

## Uninstall

The CD launcher's UNINSTALL button (Extras → CD launcher, docs/front-end.md §18.1) asks first, then removes what the
setup wrote under `assets/` (`iaf_setup::OUTPUTS`): `install`, `v1.0`, `v1.1`, `patch`, `converted` but Modern IAF's compiled data and stamps (`iaf_setup::SIM_CONVERTED`: `own`, `terrain/israel`,
`terrain/iran`, `modern-iaf`, `missions/sim.bdb.json` and `objects/objects.json`, which Modern IAF keeps playing from),
`packs-none`, `hebrew-cd`, `hebrew-cd-pick`, the stamps and `setup.json`. The imported packs (`packs`), the imagery
downloads (`source/imagery`), the scenery's, the roads' and the F-15's sources (`source/scenery`, `source/roads`, `source/f15`; `iaf_setup::KEPT`) and the ambientCG zips and textures
(`source/ambientcg`, `thirdparty`) stay unless the box "Also remove the imported Hebrew packs and the
downloaded imagery" is ticked: getting them back needs the pack zips and hours of downloads. With it ticked,
Modern IAF's textures (in `thirdparty`) and the downloads it shares go too; its setup fetches them again. Everything else under
`assets/` stays, and so do the pilots, settings and logs in the user folder, the repo and the built extension. The
game then quits; `./setup` installs again. The launcher's INSTALL button opens the setup wizard.

## Outside programs

- curl: `textures` (our server or ambientCG), `models` (GitHub), the ready-made photos, the Survey sheets and
  `scenery-fetch`.
- GDAL (`gdal_translate`, `gdalbuildvrt`, `gdalwarp`, `ogr2ogr` with its OSM driver): the `scenery` step, and the
  imagery when it is not made from the ready-made photos. Without it they are skipped. Windows: the scripts give winget's install (`C:\Program Files\GDAL`) its PATH,
  `GDAL_DATA` and `PROJ_LIB` (`tools/windows/gdal.ps1`, windows.md).
- A release bundle carries curl and GDAL in its `tools/` folder ([release.md](release.md) §1); the game puts them first on
  the PATH (`Settings._use_bundled_tools`).
- Firefox's data.gov.il token (optional; without it the sheets download through the browser's tabs): the Survey
  sheets (imagery.md §8), read only when the ready-made photo cannot be had.
- `tools/install-launcher.sh`: the desktop launcher (its `XDG_DATA_HOME` can be set). The game's icon is
  `converted/icon.png` of the data folder setup fills, which setup names in `IAF_ASSETS_DIR` (`assets/` without it).
  Windows:
  `tools/windows/install-launcher.ps1`, two Start Menu shortcuts (`-Menu` puts them under another folder; setup gives
  `<XDG_DATA_HOME>/Start Menu` when it has one). With `IAF_LAUNCHER_ROOT` set (the tests), both put every system's
  launchers under that folder. Both take Modern IAF's launchers too (`modern-iaf` / `-Game modern-iaf`, from its
  wizard's Done page, modern-iaf/docs/setup.md "Applications menu") and take a game's away (`--remove` /
  `-Remove`).
- The guides: nothing outside the game. The pictures are real renders by the game's own executable
  (`iaf-reborn/setup/guide_shots.gd` through `crates/iaf-setup/src/guides.rs`: a release bundle's executable, the
  checkout's Godot from the wizard or the PATH from the CLI), so the step needs a display (on Linux `mutter` or `xvfb-run`:
  the windows stay off the screen, guides/README.md); a redo of the step renders every picture again; the PDFs are drawn in Rust
  (`crates/iaf-tools/src/guide_pdf.rs`, its fonts built in). It works the same in the checkout and in every release
  bundle, on Linux, Windows and macOS ([guides/README.md](guides/README.md#pictures-and-pdfs)).

Their output goes to the step's log.

## The wizard

`./setup` (through `tools/launch-wizard.sh`, which Modern IAF's `./modern-iaf-setup` shares) checks for Rust (cargo) and
Godot 4.7 or 4.8 first. A missing one opens a dialog (zenity or kdialog on Linux,
osascript on macOS, else the terminal) with the install command. Then it builds the game's extension and opens the
wizard (`iaf-reborn/setup/wizard.tscn`). `./iafjets` starts `./setup` when there is no game data, and so does the game's
start-up when `assets/install` is missing (`assets/converted` alone may hold only Modern IAF's data). The desktop launcher "Jane's IAF (reborn) — Setup" runs it too.
Windows: `.\setup.ps1`, `.\iafjets.ps1` and `.\mission-editor.ps1` (`tools/windows/launch.ps1`) do the same; a
missing tool opens a message box. `tools\windows\setup-cli.ps1` runs the steps from a terminal through `iaf-setup`.

Both games' wizards are built on one frame, `shared/util/setup_wizard.gd`: Back / Next / Cancel, the pages scrolling
in the body, the run through IafSetup (start, poll, cancel, the log, the up-to-date preview, Redo), a step's time
left, the Attributions dialog and the Survey of Israel choice's own controls (the scope, the data.gov.il pass
guidance, "Copy a sheet's link": `_survey_controls`; Modern IAF's Imagery page shows the pass guidance and the link
alone, `_survey_pass`, as it always builds all of Israel). Each wizard adds its
own pages, look and texts. The wizard uses the original
menus' colours. Pages:

1. **Welcome**: the game's name, what is needed and what is optional, the next pages, where the data goes, the
   repository link and the licence. An **Attributions…** button opens the third-party credits in a window (the
   models, the imagery and the ambientCG textures, as in the credits roll).
2. **Requirements**: a table of the parts, why each is needed, and whether it is required: the graphics driver and
   the disk space for the game (required); the disk space for imagery, GDAL, curl and Firefox (the Survey's download
   token) (optional).
   A missing part shows its install command. "Check again", next to Next, looks once more. A release bundle that
   ships GDAL and curl leaves their rows out and counts them as there (`Settings.ships_tools`).
3. **Your CD**: the English CD image, picked with Browse and checked at once. Given the Hebrew CD here, the wizard
   says so and keeps it for the next page. "Find in a folder…" looks in a folder and its subfolders (3 levels) for
   the CD images, the v1.1 patch and the Hebrew packs (`iaf_setup::scan`, in the background), and fills the empty
   fields.
4. **Optional**: the v1.1 patch, the Hebrew CD, or without it the Hebrew packs; each with a link to where to get it.
5. **Extras**: the Survey of Israel imagery (all of Israel or around the airbases), the Scenery (buildings and
   trees, buildings only or trees only; only with the Survey imagery ticked or on disk), the Sentinel-2 imagery,
   "Bring the imagery up to date" (only with imagery on disk; it shows how many units older rules made) and the
   pilot guides. Each shows its downloads and disk use (no download times: they depend on the network), and is
   greyed with the reason when a program it needs is missing:
   - Survey of Israel: the ready-made photo's download for all of Israel and for the area around the airbases
     (`IafSetup.photo_size`, [imagery-package.md](imagery-package.md)). When setup reads the sheets instead: 79 sheets, about
     17 GB of downloads (kept in `assets/source`), about 14 GB converted; around the airbases 9 sheets, about 2 GB.
     Sheets already downloaded are not downloaded again. Under the scope there is then: how to give setup Firefox's data.gov.il pass before Install (paste a sheet's
     link into Firefox, cancel the download), what happens without it (the sheets open in the web browser, four at
     a time), and a "Copy a sheet's link" button (imagery.md §8).
   - Scenery: the download of the chosen kinds, with the rest of the theatre's and the other countries'
     OpenStreetMap extracts, from the pinned sizes: the ready-made cut, 1.45 GB
     ([imagery-package.md](imagery-package.md) §2.1), for both kinds or buildings only, and the files themselves,
     0.9 GB, for trees only (scenery.md §1.6, §1.7). Files already downloaded are kept.
   - Sentinel-2: the ready-made photo's download, else about 28 GB read over the network; about 11 GB on disk (the tiles 2.6 GB, their pre-compressed
     copies 8.7 GB). Units already converted are not read again.

   Under the extras one line gives the expected size of `assets/` for the choices, updated as they change:
   "Expected size of assets: about 24 GB (19 GB of it downloads); 6.2 GB of it is new; 120 GB free". The total is
   what is on disk now plus the new part. Each chosen part (the game, each extra) counts only what it lacks on disk
   as new; a part with 85 % or more of its size on disk counts as there ("nothing of it is new"). The part sizes are constants in `iaf-reborn/setup/wizard.gd`, measured on the developer's laptop. The line
   turns orange when the new part is larger than the free space.
6. **Summary**: the inputs, the expected size line (orange when it does not fit) and the number of steps.
7. **Install**: one row per step. Before Install each row says whether it is "up to date" or "will run"
   (`iaf_setup::preview`, checked in the background: it reads the CD images). Then its state and progress (a long
   step adds the time left at its pace so far, once it has run 30 s), the log, Cancel, "Redo everything", and a
   "redo" tick per step: a ticked step runs again although it is up to date. The steps after it stay up to date; tick them too
   to redo them. The ticks count for one run and clear when it ends, also when it fails or is cancelled.
   When a step fails, the page names the error and the log file, and says to do what the error says,
   then Back and Install again (the steps that finished are kept). An error naming a data.gov.il link (no sheet of
   the Survey arrived) adds "Copy the data.gov.il link above".
8. **Done**: "Start the game".

The pages start from the last run's inputs (`assets/setup.json`). The log names files relative to the assets
folder. Each run also writes its whole log, with full paths and every step's state, to
`assets/logs/setup-<date>-<time>.log`. The log's first line names that file, and so does the message when a step
fails. Uninstall keeps `assets/logs`.
