#import "/modern-iaf/manuals/layout/manual.typ": *

This section lists what the computer needs before you start setup (@setup).

=== The computer <requirements-computer>

#idx("Linux")#idx("macOS")#idx("Windows")The game runs on Linux, on macOS and on Windows 10 or 11 (64-bit). The first setup is started from the game's folder (@setup-start); after it, the game and its setup start from the system's menu (@start-game-start).

Setup downloads all its data once, under open licences. The sources and their licences are listed in @attributions.

=== The programs <requirements-programs>

#idx("GDAL")#idx("curl")#idx("Godot")#idx("Rust")The downloaded game (@setup-download) carries its own GDAL and curl. The game built from its source needs the four programs below. The first step checks the first two when it starts and says which one is missing; install it with your system's package manager. The #term("Setup wizard")'s first page checks the other two under #stp("needs"), shows each as #stp("found") or #stp("missing"), and names the command that installs a missing one.

#grid-table(
  (auto, 1fr, 1.4fr),
  ([Program], [What it is for], [How to install it]),
  [Rust (cargo)], [Builds the game's program.], [Linux: with your distribution's package manager, or rustup.rs. macOS: Homebrew. Windows: winget.],
  [Godot 4.7 or 4.8], [Runs the game and the setup wizard.], [Linux: with your distribution's package manager, or godotengine.org. macOS: Homebrew. Windows: winget.],
  [GDAL], [Reads the terrain heights and the imagery. Cuts the inland water, the buildings and the roads from the map data.], [Linux: with your distribution's package manager (GDAL's command-line tools). macOS: Homebrew. Windows: the GISInternals installer.],
  [curl], [Downloads the data.], [Linux: with your distribution's package manager. macOS and Windows 10 or later have it.],
)

On Windows, Rust also needs the C++ workload of Microsoft's Visual Studio Build Tools. Windows must also allow the first step's script to run.

#note[On Windows the setup steps that use GDAL (the imagery and the buildings, trees and roads) are not yet tested.]

=== Disk space and downloads <requirements-disk>

#idx("Disk space")#idx("Download sizes")Setup downloads the data once and keeps the downloaded files, so a later setup run uses them again. The first page of the setup wizard shows the free disk space and what the build needs.

#grid-table(
  (auto, 1fr),
  ([], [Size or time]),
  [Download, once], [The ready-made ground: 3.7 GB.],
  [Download time], [About 5 minutes at 100 Mbit/s for the ready-made ground.],
  [Disk use], [About 3.8 GB],
  [Free space the first setup needs], [About 5.1 GB],
  [Download when the ground is built on your computer], [Terrain heights: 627 MB. Satellite imagery: 8.3 GB. The Survey of Israel's sheets not on the disk yet: up to 17 GB (@setup-imagery).],
  [Disk use then], [About 30 GB: 12.6 GB, and the sheets' 17 GB],
  [Time of the first setup then], [About 1 hour 42 minutes],
)

Setup builds the ground on your computer when the game's download server does not answer; the other cases are in @setup-imagery. The times were measured on a laptop with 8 processor threads. Before the first setup, the game's program is built once; that took about 6.5 minutes on the same laptop.

The optional steps download more: #stp("step_sim-scenery") 0.52 GB and #stp("step_sim-textures") about 310 MB. #stp("step_sim-models") downloads about 18 MB. The wizard shows each optional step's download and disk use under the step's name (@setup-steps).

When the free space is too small for every imagery file, setup reads a part of them online during the build and keeps the rest. The first page then says how much it reads online.

An internet connection is needed for the downloads only. With every downloaded file on the disk, setup and the game use no network.
