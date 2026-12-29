# Release bundles: the nightly

Each game has a download per system that runs without Rust, Godot or Python: unpack it, start the game, its setup
wizard builds the data, play. The bundles are built by [the Nightly workflow](../.github/workflows/nightly.yml) and
published as one pre-release, `nightly`, on the repository's Releases page. The plan is the user's (23 November 2026):
nightly builds only, both games, the Mac build unsigned.

## 1. The downloads

| game | Linux | macOS (Apple silicon) | Windows: installer | Windows: zip |
|---|---|---|---|---|
| Modern IAF | `modern-iaf-nightly-linux-x86_64.tar.gz` | `modern-iaf-nightly-macos-arm64.dmg` | `modern-iaf-nightly-windows-x86_64-setup.exe` | `modern-iaf-nightly-windows-x86_64.zip` |
| Jane's IAF reborn | `iaf-reborn-nightly-linux-x86_64.tar.gz` | `iaf-reborn-nightly-macos-arm64.dmg` | `iaf-reborn-nightly-windows-x86_64-setup.exe` | `iaf-reborn-nightly-windows-x86_64.zip` |

A bundle holds its game only: the exported Godot game (program and `.pck`), the shared library (`libiaf_godot`), the
project files that setup and the Rust side read by path (the `files=` line of `tools/release/bundle.sh`), `LICENSE` and
`credits.md`. Jane's IAF reborn's holds one folder of Modern IAF's data, `modern-iaf/data/planes/_shared/cockpit`
(0.6 MB): setup's `extras` step makes the TSD map, the RWR symbols and the ADI ball from it. The setup steps run inside the
game (`IafSetup`), so no separate setup program ships.

- **Linux**: a folder with `Modern IAF.x86_64` (or `IAF Reborn.x86_64`) and `setup`, which starts the game's wizard
  again.
- **Windows**: the zip is a folder with `Modern IAF.exe` (or `IAF Reborn.exe`) and `Setup.cmd`. The installer
  (`…-setup.exe`) holds the same folder; see "The Windows installer" below. Both are unsigned: on SmartScreen's
  "Windows protected your PC", choose More info, then Run anyway: for the installer, or for the zip's game on its
  first start.
- **macOS**: a disk image with the app (Godot's universal program, our library for Apple silicon only), a link to
  Applications and `README.txt`. The app has an ad-hoc signature only (Apple silicon runs no code without one)
  and is not notarised, so macOS stops its first start. After that refused start, System Settings → Privacy &
  Security has **Open Anyway** for the app[^apple-open]; macOS 14 also takes right-click, Open, then Open again.
  Or run once `xattr -dr com.apple.quarantine "/Applications/Modern IAF.app"`. It needs macOS 14 or later (the
  baked shaders, "Baked shaders" below). Intel Macs are not built for.

### The Windows installer

The user's choice (5 December 2026): one installer per game, built in the same workflow. It is made with Inno
Setup (`tools/release/installer.sh` and `installer.iss`; the workflow pins Inno Setup's release and checks its
SHA-256). It is in English or Hebrew, by Windows' language, with the game's icon.

- It installs for the current user, with no admin prompt, into `%LOCALAPPDATA%\Programs\Modern IAF` (or
  `…\IAF Reborn`). The folder is fixed: the update on start (§7) finds the game by its folder's name.
- It adds a Start menu shortcut and, unless its box is cleared, a desktop shortcut, both named "Modern IAF" (or
  "IAF Reborn"), and an entry in Settings → Apps with the nightly's version (§3).
- Its last page offers to start the game and to open `README.txt` (below). The game's first start opens its setup
  wizard, as from the zip.
- A newer installer over an older install upgrades it in place: the bundle's own folders are replaced whole.
- Uninstall (Settings → Apps) removes the program and its shortcuts. Its question says that the data folder,
  the settings and the pilot log stay: the data folder (§2), the per-user folder and Godot's user folder are left
  as they are. The uninstaller itself is kept in `%LOCALAPPDATA%\IAF\uninstall\<game>`, outside the game's folder,
  because the update on start replaces that folder.
- When the saved data folder is inside the game's folder (§2), the installer and the uninstaller stop with one line
  that says to move it out. They compare the path as written and as Windows resolves it (junctions and links,
  `GetFinalPathNameByHandle`); a folder that exists and cannot be resolved counts as inside, so nothing is deleted. A
  saved folder that does not exist stops nothing.
- Silent: `<installer> /VERYSILENT` installs with the defaults (both shortcuts) and starts nothing.

An installed copy updates on start like the zip's (§7.1): it downloads the zip, which `nightly.json` lists, and
puts it in place of the game's folder (`%LOCALAPPDATA%\Programs` is the player's own, so no admin prompt). The
Start menu, the desktop shortcut and the uninstaller keep working; Settings → Apps shows the version installed by the
installer until the next installer runs.

### README.txt

Each download holds `README.txt` for players, beside the game's folder and in it (in the disk image beside the app):
how to unpack or install the game, the system's warning on the first start and the buttons that pass it, the setup
wizard with its downloads, disk space and time, starting the game, uninstalling, what to do when something goes
wrong (the logs, too little disk, a failed download) and where to report a problem. English first, then Hebrew.
`bundle.sh` writes it from `tools/release/readme/`: the system's text (`linux.txt`, `macos.txt`, `windows.txt`) with
the game's setup part in it (`<game>.en.txt`, `<game>.he.txt`). Modern IAF's also holds its usage data and crash
reports disclosure, in both languages: `bundle.sh` takes it from `modern-iaf/README.md`, between the `telemetry-en`
and `telemetry-he` marks, so both files say the same, and stops when a mark is missing
([telemetry-plan.md](../modern-iaf/docs/telemetry-plan.md) §4.6). On Windows it has CRLF line ends and a UTF-8 BOM, so
Notepad shows it right. The Windows installer installs it with the game's folder, and its last page offers to open
it (unticked).

### Tested on

Both games draw with Godot 4.7's Forward+ renderer: through Vulkan on Linux, Vulkan or Direct3D 12 on Windows, and
Metal on macOS[^godot-req]. Both games run on these machines:

| system | machine | what was run |
|---|---|---|
| Windows 11 Pro | a desktop PC: Intel Core i5-6600K, 16 GB of memory, NVIDIA GeForce GTX 1070 | the Windows bundles start, and Modern IAF's setup downloads and builds its terrain; the frame times are open |
| Linux (Arch) | a laptop: Intel Core i7-1185G7 with Intel Iris Xe graphics, 32 GB of memory | both games from the checkout; the frame times below ([rendering.md](rendering.md)) |
| macOS 27 | Apple M4 Pro, 48 GB of memory | both games with every graphics option on; the frame times are open (Godot reports no GPU time on Metal) |

Frame times on the Linux laptop at 1920 × 1080: Modern IAF with its default settings draws a frame on Ramon's runway
in 22–27 ms of GPU time (Long shadows on, [rendering.md](rendering.md) §3.1), and its 3D cockpit adds 4–5 ms (§3.2):
about 30 to 40 frames a second. The big fight (seven AI jets, a missile site network) takes 15.2 ms of processor
time a frame ([ai.md](ai.md) §22). Jane's IAF reborn: GPU 10–17 ms a frame, about 60 to 95 frames a second
([rendering.md](rendering.md) §3.2). Each graphics extra (Volumetric clouds, Scenery) adds the cost given in
[rendering.md](rendering.md).

Disk space, every system:

| game | the game | its data (setup) | with every extra |
|---|---|---|---|
| Modern IAF | 0.8 GB | 6.0 GB: 4.8 GB downloaded once ([ground-package.md](../modern-iaf/docs/ground-package.md)); setup asks for 7.3 GB free. The ground built from its sources when the server does not answer: 30 GB, 27 GB of it downloaded | 6.8 GB with the Epic Fury map (0.7 GB downloaded) |
| Jane's IAF reborn | 0.3 GB | 5.8 GB, from your CD image and 0.5 GB of downloaded textures | 44 GB (the Survey of Israel, Sentinel-2, the scenery and the pilot guides; the sizes in `iaf-reborn/setup/wizard.gd`) |

Both games' bundles also hold setup's outside programs in `tools/` (below), so a player installs nothing for Modern
IAF. Jane's IAF reborn: nothing for the game and the CD. The optional imagery of the Survey of Israel needs
  Firefox, as from the checkout. The pilot guides need nothing: the bundle's own executable renders their pictures
  and its Rust draws the PDFs ([setup.md](setup.md#outside-programs)).

### The setup tools

Setup runs GDAL's command-line programs (`gdalwarp`, `gdal_translate`, `gdalbuildvrt`, `gdalinfo`, `ogr2ogr` with its
OSM driver) and curl ([setup.md](setup.md#outside-programs)). A bundle carries them: `tools/release/tools_env.sh`
installs conda-forge's builds (`libgdal-core` 3.13.3, the checkout's GDAL, with `curl` and `ca-certificates`) through
micromamba (its release pinned and its checksum checked) into one layout on every system: `bin/` (on Windows with
the DLLs, the MSVC runtime too), `lib/`, `share/gdal`, `share/proj`, `ssl/cacert.pem`, `licenses/<package>/`, each
package's own licence files (GDAL and PROJ MIT, curl's licence; GEOS LGPL-2.1, librttopo and lzo GPL-2.0, readline GPL-3.0, all compatible
with the project's GPL-3.0), and `SOURCES.txt`:
every package's exact version, build, licence and download, where its source and recipe are, and the offer of the
source. The workflow passes that folder to
`bundle.sh` in `$IAF_TOOLS`; it is copied in as `tools/` (in the macOS app under `Contents/Resources`). A bundle
built by hand without `$IAF_TOOLS` has none, and setup needs GDAL and curl installed, as the checkout does.

At start, a bundled game whose tools folder holds bin puts that first on the PATH and sets `GDAL_DATA`, `PROJ_DATA` /
`PROJ_LIB` and `CURL_CA_BUNDLE` / `SSL_CERT_FILE` to its CA file (`Settings._use_bundled_tools`, in `Settings._init`,
before any setup thread). The programs setup starts inherit them. Both wizards then neither check nor list GDAL and
curl (`Settings.ships_tools`).
Both bundles also carry `licenses/` with the licences of the fonts built into the game library (the pilot guide PDFs,
[credits.md](credits.md#the-pilot-guides-fonts)).
On Windows a program started by name is looked up in `System32` before the PATH, so setup runs Windows'
own curl there (it takes the same CA file); GDAL's programs come from the bundle. On macOS the game also clears
the download's quarantine flag on its tools folder (`xattr -dr com.apple.quarantine`), so Gatekeeper does not stop
the programs that the player's Open Anyway did not cover. The checkout is unchanged: it uses the installed GDAL and curl. The Microsoft footprints' `.csv.gz` are read
in-process (flate2), so no gzip either.

Tried and dropped (23 November 2026): GDAL's work in Rust (GeoTIFF and Cloud Optimized GeoTIFF reads over HTTP,
reprojection with GDAL's resampling kernels, OpenStreetMap's multipolygons as OGR builds them). It is weeks of work, and
its terrain and scenery would differ from the approved builds; the bundled programs give the same output as the checkout.

The launcher step (desktop entries) is skipped in a bundle: the game's folder or app is its launcher. Modern IAF's
Done page shows no menu tick there.

## 2. The data folder

In the checkout the data is `assets/` beside the projects. A bundle never writes its own folder, so an
update replaces the game and keeps the data. Its data folder is per user, shared by both games (as `assets/` is):

| system | the data folder |
|---|---|
| Linux | `~/.local/share/IAF/assets` (or `$XDG_DATA_HOME/IAF/assets`) |
| macOS | `~/Library/Application Support/IAF/assets` |
| Windows | `%LOCALAPPDATA%\IAF\assets` |

The wizard's first page shows it with a Change… button (bundles only): the folder picked is written to `IAF/data-folder.txt`
in the same per-user folder, and the wizard opens again on it. Data already built stays where it was.

The data folder cannot be the game's own folder (the `.app` on macOS) or inside it: an update replaces that folder, and
a new Windows install and the uninstaller delete folders in it. `Settings.inside_game` asks `update::inside` about
`Settings.game_folder()` (`$IAF_GAME_DIR` names one in tests); it
compares the paths as written and with links and junctions resolved, without case on Windows and macOS. The wizard
refuses such a folder with one line under the path, and shows the same line for a saved folder that is already inside;
the game keeps using that folder, and nothing moves or deletes it.

`$IAF_DATA_HOME` names another per-user folder on every system (tests): the default data folder and `data-folder.txt`
are then in it. The shortcuts' icon does not depend on the data folder: the Windows installer takes it from the game's
own `branding/icon.ico`.

`$IAF_ASSETS_DIR` overrides both (tests). The settings, pilot records, flights and logs stay in Godot's
user folder (`user://`, per game), in the checkout and in a bundle alike.

### One place

`Settings` (shared/settings.gd) answers every path:

| function | the checkout | a bundle |
|---|---|---|
| `bundled()` | false | true (`OS.has_feature("template")`) |
| `app_root()` | the repo root | the game's folder; `Contents/Resources` in the macOS app |
| `assets_dir()` | `<repo>/assets` | `data_folder()` |
| `disk_path("res://…")` | `globalize_path` | the copy under `app_root()/<project folder>/` (`res://shared/…`: `app_root()/shared/…`) |
| `readable("res://…")` | the path itself | for the folders the `.pck` leaves out, the copy on disk |
| `version()` | `dev` | the nightly's version |

A file that Rust or a font reader opens by path goes through `disk_path`: in an exported game the project's files are
in the `.pck`, which `globalize_path` does not reach. The folders with a `.gdignore` (`modern-iaf/data`, `branding`,
`manuals`, `shared/extra`) are never in the `.pck`, so every GDScript reader of them (`Settings.load_json`, the image
decoder, the glTF reader, the folder listings) opens `readable(path)`; `tools/release/bundle.sh` copies those folders
beside the game. In an exported game a `res://` file outside the `.pck` would otherwise be looked up from the working
folder.

Godot's export templates have no texture encoder behind `Image.compress`. The terrain and the detailed models
compress their images to S3TC through `Img.compress_s3tc` (shared/util/img.gd): Godot's encoder in the checkout,
`IafImage.bc1` in a bundle (BC1 by texpresso's range fit, the encoder of setup's `.dds` tiles). The extension is
callable from the main thread only, so an image decoded on a worker is compressed when the main thread takes it
(`terrain.gd` `_finish_jobs`, `gltf.gd` `open`). An image with alpha stays uncompressed there. Most terrain tiles
come as setup's `.dds` and need none.

The setup wizard gives `app_root()` to `IafSetup` as the repo (`modern-iaf/data`, `shared/extra`). In a bundle the game starts its own wizard: Modern IAF while its data is
missing (no `converted/modern-iaf/missions`), Jane's IAF reborn without `converted/`, and both with `--setup`
(`--setup --install`: unattended, §5).

## 3. Versions

| game | a nightly's version | in the checkout |
|---|---|---|
| Modern IAF | `0.2.0-nightly.<YYYYMMDD>+<short hash>` | `dev` |
| Jane's IAF reborn | `1.1.0-nightly.<YYYYMMDD>+<short hash>` | `dev` |

The base numbers are [tools/release/versions.txt](../tools/release/versions.txt). `tools/release/bundle.sh` writes the
version into the exported project's `application/config/version` (the checkout's stays `dev`). Modern IAF shows it
under the title of its Attributions screen, Jane's IAF reborn in its credits roll under "IAF-REBORN", and both print
it in the game log's first line.

## 4. The workflow

The Nightly workflow runs every day at 02:41 UTC:

1. **changed**: compares `main` with the commit of the `nightly` tag; when they are the same and that nightly has every
   download from one build, nothing else runs.
2. **bundle**, on Linux, macOS (arm64) and Windows: builds the extension, installs Godot 4.7.2 and this system's
   export templates (`tools/ci_install_godot.sh templates`), imports both projects, runs
   `tools/release/bundle.sh` for each game and starts each bundle headless (`tools/release/smoke.sh`). On Windows it
   then installs Inno Setup and builds each game's installer from its zip (`tools/release/installer.sh`). The
   bundles stay as the run's artifacts for 7 days. macOS has one job for each game, side by side: baking the Metal
   shaders is the longest step ("Baked shaders" below). Baking and packing stop after 65 minutes, a job after 90. Two
   caches make it shorter: the Rust dependencies, which it takes from CI's godot job ([ci.md](ci.md) "Caches"), and the
   baked shaders.
3. **publish**, on `main` only: deletes the `nightly` pre-release and its tag, then creates them again at this commit
   with the six bundles, the two Windows installers and `nightly.json`. The notes list the commits since the last
   nightly and the two unsigned-program notes. A bundle job that failed or ran out of time does not hold back the
   others: `tools/release/keep_missing.sh` puts the last nightly's file in the missing one's place, with its entry in
   `nightly.json`. Its version is the old one, so the update on start offers nothing for it, and the notes name it
   under "Not built this time" (a file the last nightly did not have reads "no download"). With no new bundle at all,
   or when GitHub does not give the old file whole, nothing is published and the last nightly stays.

Run workflow (by hand) builds the bundles from any branch as artifacts; its "publish" box also replaces the
pre-release, on `main` only. Its "tag" field (default `nightly`) names the release to replace: another tag, a test
channel such as `nightly-test`, is published from any branch and leaves the public `nightly` as it is (the update's
end-to-end test, §7.3: `gh workflow run nightly.yml --ref <branch> -f publish=true -f tag=nightly-test`).

The exports are each project's `export_presets.cfg` (Linux, Windows, macOS): every resource and `*.json`, without
`tests/` and `tools/`. Jane's IAF reborn's boot splash is the CD's art in the checkout; in a bundle it shows none
(`boot_splash/show_image.template=false`). Modern IAF's is its start's splash, both languages' logos and loading lines
(`modern-iaf/branding/splash.png`, [front-end.md](../modern-iaf/docs/front-end.md)), in the checkout and the bundles.

### Baked shaders

Every preset has Godot's shader baker on (`shader_baker/enabled`): the export compiles the shaders of the exported
resources into the `.pck` for the system's graphics driver (Vulkan on Linux and Windows, Metal on macOS), so a
bundle's first start does not compile them: Godot's own shaders and the project's `.gdshader` files (333 bake steps
for Modern IAF). The pipelines (a shader with its draw state) are the driver's and still compile on the player's
machine.

The bake includes the flight's material list that the front end warms up ([rendering.md](rendering.md) §1.6 "The
first start", `shared/util/flight_materials/`), so the built-in materials' shaders the flight draws are baked
too (1646 bake steps for Modern IAF).

The macOS presets set the minimum macOS to 14 (`application/min_macos_version_arm64`). The baker picks its Metal
profile from that version (Godot 4.7.2's `shader_baker_export_plugin_platform_metal.cpp` and
`metal_device_profile.cpp`), for an Apple7 GPU (M1):

- From macOS 13 it compiles with argument buffers, as Godot does at run time on Apple silicon. With 11.00 the shaders
  get one Metal slot per texture and sampler; a material's sampler then gets slot 17 (Metal allows 0–15), its shader
  fails ("'sampler' attribute parameter is out of bounds") and the bundle stops at the flight's start.
- From macOS 14 it compiles for Metal Shading Language 3.1, which the image atomics in Godot's scene shader
  (`SceneForwardClusteredShaderRD`), volumetric fog and FSR 2 need. For a lower version the baker prints "Shader '…'
  requires Apple6 / MSL 3.1 but target is Apple7 / MSL 3.0" and stores the shader empty, marked invalid. Godot 4.7.2
  then cannot read that entry back ("Not enough bytes for uniform in shader container", "Failed to parse shader
  container from binary"): it compiles the whole shader group at the first start. With 13.00 that is 102 of Modern
  IAF's 1670 baked shader variants, the scene shader's among them.

`bundle.sh` turns that baker message into a `::warning::` in the run's log. Vulkan (Linux, Windows) and Direct3D 12
have no such limit: their baker stores every shader.

The baker needs a rendering device, so `bundle.sh` exports without `--headless` (stopped after 45 minutes): on Linux
under `xvfb-run` (the workflow installs Mesa's software Vulkan, `mesa-vulkan-drivers`, and Xvfb), on macOS with the
runner's Metal, on Windows with Direct3D 12's software adapter when Vulkan has no device (the project's
`fallback_to_d3d12`). It checks the `.pck` for baked shaders (`shader_cache/….vulkan.cache`, `.metal.cache` or
`.d3d12.cache`); when there are none it exports again headless, unbaked, with a `::warning::` in the run's log, so the
nightly still ships. `IAF_BAKE=0` skips the baker. Baking makes the `.pck` larger (Modern IAF: 2.1 to 4.2 MB on Linux,
2.1 to 39 MB on macOS).

A whole bake is 2402 steps. On Linux and Windows it takes about half a minute. On macOS each step starts Apple's Metal
compiler twice for each shader stage: about 18 minutes on the runner. So the bake is kept from one run to the
next:

- Godot keeps it in the project's `.godot/exported`. The next export takes the shaders of an unchanged material from
  there and bakes only Godot's own shaders again (332 steps). The `.pck` holds the same shader files.
- Godot compares a material's own file only, not the shaders it uses. So the workflow's cache has one key over every
  tracked shader, material, scene, `project.godot` and `export_presets.cfg`, the Godot version and, on macOS, the
  Metal compiler's version (its first line only: another line names a folder that differs between runners). When one
  of them changes, the whole bake runs.
- `bundle.sh` exports the scenes anew each time, because a saved scene also depends on its scripts' defaults. It
  deletes a bake that stopped early or left a shader out, so such a bake is never reused.

On macOS `bundle.sh` also sets `GODOT_MTL_SHADER_LOAD_STRATEGY=lazy` for the export. The export's own editor then
compiles a shader only when it draws with it. Without it the editor compiles every variant of every material it loads,
for the runner's virtual GPU, which has too few samplers for them ("'sampler' attribute parameter is out of bounds").
The baker does not use these variants.

## 5. Building a bundle by hand

From a checkout with the extension built and the project imported, and Godot with its export templates:

```sh
tools/release/tools_env.sh /some/tools              # setup's GDAL and curl (optional; needs curl, jq, a network)
IAF_TOOLS=/some/tools tools/release/bundle.sh modern-iaf /some/out   # or iaf-reborn; prints the bundle's path
tools/release/smoke.sh /some/out/modern-iaf-nightly-linux-x86_64.tar.gz
ISCC=<Inno Setup>/ISCC.exe tools/release/installer.sh /some/out/modern-iaf-nightly-windows-x86_64.zip /some/out   # Windows, Git Bash
```

`smoke.sh` unpacks the bundle and runs it headless for 900 frames on an empty data folder: the game opens its setup
wizard. It fails on a `SCRIPT ERROR`, the game's crash page (a `crash:` line), a missing version line or a non-zero exit.
For Jane's IAF reborn it first checks that the bundle holds the files that setup and the game read by path (a list in
`smoke.sh`): a start without a CD reads none of them. A new file of that kind goes into `files=` and into that list.
With `tools/`, it then runs the bundled programs in the environment that `Settings._use_bundled_tools` sets (the script
sets the same variables): `ogr2ogr` has the OSM driver, PROJ knows
EPSG:2039, curl fetches `https://github.com/` and `gdalinfo` reads a GLO-30 tile's header through `/vsicurl/`.
These checks test the bundled programs and their CA file, so curl asks GitHub, the host the runner has just cloned
from. curl retries four times, 15 s apart; GDAL retries its HTTP errors up to four times.
Arguments after the bundle go to the game, and then the game runs until it quits. An exported game runs no test script (`-s` is the editor's), so the
checks of a bundle go through the game's own arguments:

```sh
# setup, unattended: the run on the saved choices; exit 0 when it finished (the wizard's --install)
IAF_ASSETS_DIR=<data folder> tools/release/smoke.sh <bundle> -- --setup --install
# a mission flown from the front end (Modern IAF)
IAF_ASSETS_DIR=<built data> tools/release/smoke.sh <bundle> --quit-after 3000 -- --mission <id>
```

`--setup --install` is also the scripted setup for players: the wizard starts the run at once on the last run's choices
(the defaults the first time), prints each step's end state and quits, 0 when the run finished and 1 when it failed.

## 6. Checks

- Linux and macOS: each bundle built by the workflow, then run here (§5): `smoke.sh`; Modern IAF's setup unattended
  into a data folder that holds only the built terrain (so the offline steps run: units and weapons, flight data,
  sounds and voices, airbases, missions; scenery and textures left out); a mission flown on the laptop's data.
- Windows: the workflow's smoke run. Both installers on a Windows 11 PC (5 December 2026): a silent install
  without an admin prompt (the files, both shortcuts and the Apps entry), the installed game started headless, an
  older build upgraded in place (one Apps entry, its version raised), and an uninstall that removes the program,
  its shortcuts and the uninstaller and keeps the data folder. For Modern IAF also the update on start's swap done
  by hand on the installed copy (the folder renamed aside, the newer zip's folder put in its place): the game then
  started at the newer version, and the uninstall still removed it.

## 7. Updates on start

On each start, both games look for two things and, when they find one, show a dialog in the middle of the screen with
**Update**, **Later** and a **Don't ask me again** box (en / he, `shared/util/update_strings_*.json`). A click outside
the dialog is Later. In Modern IAF the dialog takes the front end's look over every screen, its setup wizard
included (the front end's theme on its 1080-high canvas, scaled to the window); in Jane's IAF reborn it takes the setup
wizard's (its framed grey buttons and check box on a black panel, sized to the window). The user's requests: "we need to
add auto update on startup for released assests", then "same for setup" (24 November 2026); "a pop-up, not like that?
Clicking outside dismiss it, have don't ask me again option. In setting, add option to always download and never ask or
download" (25 November 2026).

The setting "Updates on start" (`Settings.update_mode`; Modern IAF: Settings → General, Jane's IAF reborn: Extras)
has three choices:

| Choice | On start |
| --- | --- |
| Ask (the default) | the dialog |
| Always download | no question: a newer nightly downloads and installs at once (its progress shows in the dialog); setup's steps run in the wizard, whose Back goes on to the game after a failed run |
| Never | no check |

With **Don't ask me again** ticked, the button pressed becomes the setting: **Update** sets Always download,
**Later** (or a click outside) sets Never. A line under the box says so. A settings file from before the three
choices keeps its choice: the old switch's Off reads as Never. Scripted runs (`IAF_DEFAULT_SETTINGS=1`) and
`--mission` runs check nothing.
The logic is Rust's (`crates/iaf-setup/src/update.rs`, through `IafSetup`); `shared/util/updater.gd` shows it.
Each game's first screen calls `Updater.start` (Modern IAF `menu/front_end.gd`, Jane's IAF reborn `menu/startup.gd`).

Modern IAF's usage data and crash reports are its other network contact, apart from setup's downloads. They are
sent only after the player's yes ([telemetry-plan.md](../modern-iaf/docs/telemetry-plan.md) §4); the update check sends
none of them.

### 7.1 A newer nightly (a bundle only)

1. The game reads the release's `nightly.json` (`<release>/nightly.json`, one HTTPS request with the User-Agent
   `IAF-update` and an 8 s timeout). Offline, or without the file: no dialog, the game goes on. The checkout's
   version is `dev` and checks no release.
2. `update::pick` takes this game's download for this system from the manifest; `update::newer` compares its version
   with the game's own: a later base, then a later day; on the same base and day a different build (the nightly is
   the latest one). Never from or to a version that is not a nightly's. A second run of the workflow on the same day
   is newer by this rule; so is an older commit published again that day (a re-run of an old ref): the release then
   holds that build, and the game takes it, as the release is what the nightly is.
3. **Update** first refuses, with one line in the dialog, when the data folder is inside the game's folder (§2; it would go
   with the old version; the new version checks again before the swap), and removes an earlier update's leftovers beside the game's folder (`update::cleanup`). It then
   downloads it into the per-user folder's `updates/` (`Settings.data_home()`), with the percentage on the
   line, while a shade over the screen holds the game. `update::verify` checks its size and SHA-256 against the
   manifest; a mismatch deletes the file and the line says the update failed.
4. `update::unpack` unpacks it beside the game's folder, into `.<folder>.update/` (Linux: `tar`; Windows: the zip,
   in Rust; macOS: the disk image attached read-only with `diskutil image attach`, or `hdiutil attach` on an older
   macOS whose `diskutil` has no `image` verb, and the app copied with `ditto`, which keeps its signature).
   When the game's folder's parent is not writable (an app run from the disk image, or translocated by macOS), the
   line says to move the game to a folder the player can write to. Later during the check or the unpack stops them
   (`IafSetup.cancel_jobs`): the check ends, `tar` or `ditto` is stopped and the unpack's folder is removed.
5. The game starts the unpacked copy with `--update-apply <game folder> --update-pid <its pid>` and quits. Every
   program the update starts runs in the game's folder's parent (`update::launch`), never inside the game's folder:
   on Windows a program's working folder cannot be moved. Such a program holds none of the game's open files
   (`iaf_telemetry::alone::spawn_alone`, which telemetry's `curl` starts with too: on Windows `CreateProcessW` without inherited handles; on Linux and macOS every file but
   standard input and output closed at its start): a started program holding the copy's `.pck` would keep the
   unpacked download from being removed on Windows. The copy waits in Rust for the old game's process to end
   (`update::wait_exit`, 60 s at most: `ps` on Linux and macOS, where an ended process not yet reaped counts as
   ended; `tasklist` on Windows); when it still runs, the
   copy starts it again with `--update-failed`. Then `update::swap`: the game's folder becomes `.<folder>.old/`
   (tried again for up to 30 s, as Windows keeps a folder locked a moment after its program quit) and the new
   version is copied into the game's folder; a failed copy puts the old one back. A swap is refused while an
   earlier `.<folder>.old/` is still there. A failed update deletes its download.
   On Windows, what the player opens from the game (a manual, a web link; `Settings.open_outside`) starts in the
   temporary folder, and a file of the game is opened as a copy there, so a viewer left open does not keep the game's
   folder from moving. When something else holds the folder (a program of the player's own inside it), the move fails
   before anything changes, and the old version starts again and says the update did not install.
6. The copy starts the game again from its folder with `--update-done --update-pid <its pid>` and waits for it to
   write `updates/started-<project>` (one file per game, as both share the per-user folder; `update::start_and_wait`
   keeps the program's handle). A start that is slow but alive (macOS's first-launch check) is waited for up to
   10 minutes, then stopped. When the new version ends or is stopped without writing the file, `update::rollback`
   moves it aside to `.<folder>.failed/`, puts the old one back and starts it with `--update-failed`: its line says
   the update did not install. When the old one cannot be put back (also after a copy whose own rollback failed), the
   copy stays open and its line says which folder to move back where; its Close quits
   it. The swap and the wait run on threads, so the
   copy's window keeps drawing.
7. The new version, once the copy has quit, removes `.<folder>.old/`, `.<folder>.update/` and
   `.<folder>.failed/` (`update::cleanup`, on its own thread; never the folder the program runs from). The data
   folder is never touched.

The manifest is written by `tools/release/manifest.sh` in the workflow's publish job: every bundle's name, version,
size and SHA-256. The workflow's `changed` job sets one `IAF_NIGHTLY=<YYYYMMDD>+<hash>` for all bundles and the
manifest, so their versions agree. `$IAF_UPDATE_URL` replaces the release: a URL, or a folder that holds a
`nightly.json` and the bundles (a local release, as the test uses).

### 7.2 Setup steps to run again (a bundle and the checkout)

After the release check (or without one), `update::setup_stale` (IafSetup job `setup_stale`) finds the steps of
the last run's choices whose stamps no longer hold: their code or inputs changed, or a newer version added a step
([setup.md](setup.md) "Running only what changed"). The check only reads: it moves and adopts nothing (the wizard's run does that). A user's own file (the CD image,
the patch, the Hebrew packs) keeps its stamp's line while its size is the one listed, so no start reads a whole CD
image; a file that moved or changed size is read, and its step then shows when it would run again. Steps that keep
no stamp of their own decide for themselves (imagery, the scenery's
fetch, the guides) and are left out, as is the launcher in a bundle. Modern IAF also offers the Survey of Israel
sheets still missing (step `mapi2015-fetch`, which keeps no stamp), by the sheets' mean size. Before the first setup it finds nothing (the
game opens the wizard anyway): a data folder counts as never set up, also when some data is there, without the last
run's choices (Jane's IAF reborn's `setup.json`; Modern IAF's `converted/modern-iaf/setup.json`, which the wizard's
Include boxes and a run's start write) or, in Modern IAF, without a stamp of a step a run finished. So Always
download never starts a first setup. Data built only with `iaf-sim`, or by a wizard of before 12 November 2026
(which wrote no choice file), gets no check: the wizard's own run finds its stale steps. The dialog gives the
number of steps and, when one of them would download a source that is not on the disk yet, its size (Modern IAF's
scenery and textures from their pinned sizes, the terrain's tiles as "new data", the remake's F-15 sources). **Update**
opens the setup wizard on its Install page and starts the run at once (`Settings.setup_update`); a finished run goes on
to the front end, a failed one stays on the page with its log. Nothing on the disk is downloaded again: the steps'
sources stay under `assets/source` by name.

### 7.3 Checks

- `cargo test -p iaf-setup update`: the data folder's rule (`update::inside`), the version compare, the manifest's pick, the size and SHA-256 check, the swap
  (refused over an old folder), rollback and cleanup, a process waited for and one started in another folder holding
  none of the starter's open files, Windows command-line quoting, a
  Linux bundle unpacked, on macOS a disk image unpacked, and setup's check finding nothing in a data folder never
  set up.
- `modern-iaf/tests/test_update.gd` (headless, offline): an older nightly against a local release folder finds the
  newer one, downloads, checks and unpacks it beside a scratch game folder, and the swap puts it in place; Always
  download does it without the dialog; a click outside the dialog is Later, and with Don't ask me again it sets Never; a wrong
  SHA-256 is refused; with no newer one, setup's check on a scratch data folder never set up (also with a choice
  file only) finds nothing and Always download starts no setup, and once a step's stamp is there it shows its steps.
- End to end, by hand: two runs of the workflow into the `nightly-test` channel (§4), the older build's bundle
  started with `IAF_UPDATE_URL=https://github.com/assapir/iaf-reborn/releases/download/nightly-test` and a scratch
  per-user folder (Linux: `XDG_DATA_HOME`), then the test release deleted (`gh release delete nightly-test
  --cleanup-tag`).

[^apple-open]: Apple Support, "Safely open apps on your Mac": <https://support.apple.com/en-us/102445>
[^godot-req]: Godot Engine documentation, "System requirements", the desktop exports: <https://docs.godotengine.org/en/latest/about/system_requirements.html>
