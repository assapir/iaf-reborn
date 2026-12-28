# Jane's IAF reborn and Modern IAF

Two flight sims on one open-source engine (Godot 4 and Rust), for Linux, macOS and Windows. Each has its own folder,
its own README and its own setup.

**Download and play:** the [nightly pre-release](https://github.com/assapir/iaf-reborn/releases/tag/nightly) has
both games for Linux, macOS (Apple silicon) and Windows, built each day that `main` changed. Unpack it and start the
game: its setup wizard builds the data with the GDAL and curl it carries. The programs are unsigned: on macOS open the
app once, then choose Open Anyway in System Settings, Privacy & Security (or
`xattr -dr com.apple.quarantine "/Applications/Modern IAF.app"`); on Windows choose More info, then Run anyway.
On start, the game offers each newer nightly and the setup steps a new version changed (a dialog with Update / Later;
the setting "Updates on start" chooses Ask, Always download or Never).
It draws with Vulkan, Direct3D 12 or Metal. Tested on Windows 11 Pro (Core i5-6600K, 16 GB, GeForce GTX 1070),
Arch Linux (a laptop with Intel Iris Xe graphics) and macOS on an Apple M4 Pro (48 GB):
[Tested on](docs/release.md#tested-on).
Details: [docs/release.md](docs/release.md). The commands below run the games from this checkout.

## Jane's IAF reborn: the 1998 game

A re-implementation of **Jane's IAF: Israeli Air Force** (1998). It loads the game data from **your own copy** of
the original game and renders it with modern graphics.

**You need your own copy of the original game (the CD / ISO).** This repository holds no original game assets or
data. Setup extracts and converts everything the engine uses on your machine, from your ISO.

```sh
./setup        # the setup wizard: pick your CD, it does the rest
./iafjets      # builds what changed and starts the game
```

Requirements, setup, controls and the rest: [iaf-reborn/README.md](iaf-reborn/README.md). What works and what is
open: [docs/status.md](docs/status.md).

## Modern IAF: the present-day sim

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="modern-iaf/branding/lockup_en_dark.svg">
  <img src="modern-iaf/branding/lockup_en_light.svg" alt="Modern IAF, הזרוע הארוכה: four F-35s over the two names" height="120">
</picture>

Modern IAF (in Hebrew: הזרוע הארוכה) is a flight sim of today's Israeli Air Force: five jets (F-16I Sufa, F-16D
Barak, F-35I Adir, F-15I Ra'am, F-15C Baz), 3D cockpits, Israel at full scale, a training course, in Hebrew and English. Pictures from the sim: the
[showcase page](https://moderniaf.fly/) (its source: `site/`, built by `python3 site/src/build.py`).

**It needs no data from the original game.** Setup downloads open data once, about 4.8 GB: the ready-made ground (3.7 GB
of heights and imagery), its buildings, trees and roads (0.5 GB) and close-up textures (0.5 GB). When the download server
does not answer, it builds the ground from the sources (0.6 GB of heights, 8.3 GB of satellite colour tiles and the
Survey of Israel's 17.3 GB of aerial photo sheets).

```sh
./modern-iaf-setup     # the setup wizard: downloads the open data and builds the sim's data
./start-modern-iaf     # builds what changed and starts the sim
```

Setup, running it on a Mac, folders: [modern-iaf/README.md](modern-iaf/README.md). What works and what is open:
[modern-iaf/docs/status.md](modern-iaf/docs/status.md).

## The shared engine

Both games run on the same engine: the Rust crates in `crates/` and the Godot scripts, scenes and shaders in
`shared/`. Commands, architecture and conventions: [CLAUDE.md](CLAUDE.md).

## Layout

- `crates/`: Rust workspace: file-format parsers, extraction / conversion tools, setup, flight model, avionics,
  Godot extension (both games)
- `shared/`: the engine's GDScript, scenes and shaders (both games)
- `iaf-reborn/`: the Godot 4.7 or 4.8 project of the 1998 game, and its README
- `modern-iaf/`: the Godot project, data and README of Modern IAF
- `docs/`: notes per system for the 1998 game and the shared engine; `docs/formats/`: file formats
- `modern-iaf/docs/`: Modern IAF's plan, status and design notes
- `assets/`: generated on your machine (git-ignored): from your ISO for the 1998 game, from open data for Modern IAF

## License and trademarks

The code in this repository is licensed under the GNU General Public License v3.0 or later: see [LICENSE](LICENSE).
It contains no data from the original game; the 1998 game needs your own copy. Third-party models, pictures and
sounds in `shared/extra/` keep their own licences ([docs/credits.md](docs/credits.md)).

"Jane's" and "Jane's IAF" are trademarks of their respective owners. This project is an independent, non-commercial
re-implementation and is not affiliated with, endorsed by or sponsored by them or by the original publisher
(Electronic Arts) or developer.
