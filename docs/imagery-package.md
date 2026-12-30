# The ready-made photos and scenery sources

The 1998 game's setup downloads its optional satellite and aerial photos ready-made. The original downloads are large
and slow, and the Survey of Israel's site needs a browser. The scenery's sources come from our own server
too, and so do the ground, model and tree textures. When that server does not answer, setup reads the original sources,
as it does with `IAF_GROUND_URL=off`.

The packages are made, checked, downloaded and unpacked by the code Modern IAF's ground uses
([ground-package.md](../modern-iaf/docs/ground-package.md) §1, §2): the same pins, 64 MB parts, checks and server.

## 1. No data of the 1998 game

**No package holds anything of the 1998 game.** Every imagery layer the game draws ([imagery.md](imagery.md)) is mixed
with the 1998 art: its colours are matched to it, its edges are blended into it, and its outline comes from the game's
terrain files. So no layer is shared. What is shared is the step before: the open photo itself, cut into tiles on its
**own** map grid.

- `iaf-imagery tiles` makes the tiles. It takes the source's folder and an output folder, and no game folder: it runs
  on a computer without the game.
- The tiles cover the whole photo inside a plain box. No game mask or outline chooses them.
- Setup does the rest on the player's computer: the warp into the game's frame ([georef.md](georef.md)), the blend
  with the 1998 art, the two looks and the coarser levels.

| file on the server | made from | licence | what was done to it |
|---|---|---|---|
| `ground/survey-bases/…`: `t/<row>_<column>.jpg` | the Survey of Israel's 2015 aerial photo, 2 m: the 9 sheets around the 1998 game's airbases | data.gov.il terms of use ([imagery.md](imagery.md) §14.2) | haze and exposure evened per sheet (imagery.md §4), cut into tiles, JPEG |
| `ground/survey/…`: `t/<row>_<column>.jpg` | the other 70 sheets | the same | the same |
| `ground/sentinel2/…`: `t/<row>_<column>.jpg` | ESA WorldCover 2021's Sentinel-2 composite, 10 m | CC BY 4.0 | display colours from the reflectance (imagery.md §4), cut into tiles, JPEG |
| `t/<row>_<column>.png` in all three | the same photo | the same | marks where the photo has no data and, for Sentinel-2, where its near-infrared shows open water |
| `meta.json` in all three | the names, places and download days of the sheets | the same | written by `iaf-imagery tiles` |
| `LICENCE.txt`, `manifest.json` in all three | our own text and list | — | — |
| `ground/scenery-sources/…`: `osm/`, `ms/`, `ghs/`, `eth/` | the scenery's four sources below, cut to what the game reads (§2.1) | each source's own, as below | §2.1 |
| `sources/<hash>/*.osm.pbf` (6 files) | Geofabrik's extracts of OpenStreetMap, 1 January 2026 | ODbL 1.0 | unchanged |
| `sources/<hash>/ms-*.csv.gz` | Microsoft Global ML Building Footprints, release of 3 February 2026 | CDLA-Permissive-2.0 | unchanged |
| `sources/<hash>/GHS_*.zip` (4 files) | GHS-BUILT-H R2023A, European Commission, JRC | © European Union, 2023; re-use authorised with the source named (Decision 2011/833/EU) | unchanged |
| `sources/<hash>/eth-*.tif` (10 files) | Global Canopy Height 2020, ETH Zürich | CC BY 4.0 | unchanged |
| `sources/<hash>/<id>_2K-JPG.zip` (19 files, 497 MB) | ambientCG's ground, model and tree textures ([credits.md](credits.md)) | CC0 1.0 | unchanged |
| `sources/LICENCE.txt` | our own text, with the CDLA's | — | — |

The full terms and credits are in `crates/iaf-tools/data/ground/LICENCE_survey.txt`, `LICENCE_sentinel2.txt`,
`LICENCE_scenery-sources.txt` and `LICENCE_sources.txt`; [credits.md](credits.md) lists the sources.

**Not on the server**, and why:

| data | reason |
|---|---|
| the built imagery layers, the scenery's cells, the roads, the city lights, the compressed tiles (`.dds`), the airbases, the guides | made with the 1998 game's art, terrain or missions |
| the Survey's sheets as they come | we share only converted data of the Survey (its [ground-package.md](../modern-iaf/docs/ground-package.md) §4) |
| the detailed F-15's files (20 MB, GPL-2.0-only) | its own server is fast |

The licences' own texts were read again on 24 December 2026, and each allows the files to be passed on: the data.gov.il terms of
use, WorldCover's data page and the composites' entry in AWS's registry of open data (CC BY 4.0), OpenStreetMap's
copyright page, Microsoft's repository with the CDLA, the terms of use in JRC's zips, and the canopy map's page.

### 1.1 Why Modern IAF's packages do not serve

Modern IAF's ground and scenery come from the same sources. Tested on 24 December 2026 on its published files, moved
into the 1998 frame and compared with the layers that setup makes from the sources:

| part | what Modern's package has | result |
|---|---|---|
| Survey photo | The same photo, resampled to the UTM grid (2 m) and stored as JPEG at quality 88. Its L1 level alone is 2.7 GB, against 4.5 GB for our tiles | not used: visibly softer, and not the photo everywhere |
| Sentinel-2 | 8 m a pixel in the box around Israel, which the 1998 layer leaves to the Survey; 32 m elsewhere in its theatre | not used: 17 of the layer's 4519 level-3 nodes have their centre in the 8 m area, 315 in the 32 m area, the others outside the theatre |
| the scenery's sources | the finished cells in Modern's frame, for its theatre only, 0.52 GB | not used: 0.45 GB of the 2.7 GB of sources lie wholly inside its theatre, so the player would download more |

The Survey photo, on 100 nodes taken at random:

- **Colour**: Modern's grade (each sheet's gains and seams, [terrain.md](../modern-iaf/docs/terrain.md) §4) can be
  undone. The mean colour then differs by 0.1 of 255 (the median node). Roofs that the grade had clipped to white turn
  pink.
- **Sharpness**: 80 % of the fine detail is left (the high-pass RMS; 72–86 % over the nodes), because the photo is
  resampled twice and compressed once more. The mean PSNR is 32 dB; our tiles give 40 dB (§2). At twice the size the
  bushes of the Negev and the small roofs of Rishon LeZion are visibly blurred.
- **Coverage**: on 7 % of the ground the two do not show the same picture. At the five real airbases Modern shows
  Sentinel-2's 10 m picture of the base; the Survey's photo has fields there, and the 1998 game's own bases stand 7 to 20 km
  away, so a second, blurred base would lie beside the game's. 65 of the 4664 level-1 nodes have no Modern node under
  their centre.

A player who has both games shares the downloads that are the same files: the scenery's sources, the Sentinel-2 tiles
and the Survey's sheets in `assets/source` (§3).

## 2. The tiles

| tree, in `assets/source/imagery/ready/` | grid | tile | box |
|---|---|---|---|
| `survey-bases`, `survey` | the Israeli TM Grid, 2 m | 2048 × 2048 pixels, 4.1 km | the sheets' own |
| `sentinel2` | lon / lat, 1/12000° | 2000 × 2000 pixels, 1/6° | 29.5–38.5° E, 26.83–36.83° N |

- JPEG quality 93 (`imagery_tiles::QUALITY`).
- A tile with no photo has no file. A tile without marks has no `.png`.
- A tile that a sheet of `survey-bases` touches is in that tree, so the airbases' choice downloads that package alone.
- `meta.json` is written last and holds the tiles' rules (`imagery_tiles::VERSION`). Tiles of other rules are not
  read.
- The layer's marks name the Survey's sheets the same way from tiles and from ZIPs ([imagery.md](imagery.md) §2), so a
  layer made from the ZIPs is not made again when the tiles arrive, nor the other way round.

**The same quality.** The layers made from the tiles were compared with those made from the sources (23 December
2026). Both have the same files: 6665 a look for the Survey, 6247 for Sentinel-2. A sample of 41 Survey tiles has a
mean PSNR (a measure of likeness, higher is closer) of 40 dB, the lowest 32 dB; 42 Sentinel-2 tiles have 44 dB, the
lowest 39 dB. Side by side at full size they look the same. Quality 90 would save 18 % of the download and costs about
1 dB; quality 95 would add 26 % and gains about 1 dB.

### 2.1 The scenery's sources

The finished scenery holds data of the 1998 game, so it is made on the player's computer. What each part takes in:

| part | from the 1998 game |
|---|---|
| every place in the cells, the roads and the city lights | the georeference, measured on the 1998 terrain ([georef.md](georef.md)) |
| which buildings and trees stand | the coverage and the photo test against the 1998 art; the sea (`terraintype.dat`), the kept insets (`map.ptt`), the airbases, the missions' units ([scenery.md](scenery.md) §1.3) |
| the roofs' colours | the built imagery layers, mixed with the 1998 art; in the Israel region beyond the photo, the art itself |
| the roads' cuts at the airbases and the sea | the same terrain files |

The last step free of all of it is the sources cut to the features and tags that the scenery reads, still in longitude
and latitude. The first step after it, the warp, takes in the georeference. `iaf-scenery cut <assets>` makes the cut in
`assets/source/scenery/ready/` from the pinned downloads and a plain box, 29–39° E and 26.5–37° N. It reads no game
folder.

| folder | what is kept | difference |
|---|---|---|
| `osm/<extract>/` | buildings, land use, trees, lines, roads and towns, with the tags the scenery reads; the outer outlines | none: every coordinate is a whole number of 0.0000001° |
| `ms/` | the outlines | rounded to 0.0000001°, at most 6 mm |
| `ghs/` | the zips | none |
| `eth/` | the tiles | none |

`meta.json` is written last and holds the cut's rules (`scenery::cut::VERSION` and the sources' pins). A tree of other
rules is not read. Each source stays in files of its own, so each keeps its own licence: the OpenStreetMap cuts are a
derived database under the ODbL, and Microsoft's outlines are not merged into them.

The cut is 1.48 GB in place of 2.70 GB: `osm/` 413 MB, `ms/` 591 MB, `ghs/` 31 MB, `eth/` 442 MB.

**The same scenery.** The scenery and the roads made from the cut were compared with those made from the whole files
(27 December 2026). The 3523 road files are byte for byte equal. The 51 654 scenery cells are the same set:

| | from the whole files | from the cut | moved, new or gone |
|---|---|---|---|
| buildings | 17 016 256 | 17 016 261 | about 1970 (0.012 %) |
| trees | 116 525 506 | 116 525 516 | about 380 (0.0003 %) |

The rounding of Microsoft's outlines makes the difference; it is not visible.

**Tested and dropped (27 December 2026)**:

- The canopy tiles with every height under 2 m set to 0. They were 195 MB smaller, but the theatre beyond Israel got
  1.8 % more trees. The tiles stay as ETH publishes them.
- A package of the finished cells and roads. It would save the player the longest steps after the photos, but it holds
  data of the 1998 game (the first table of this section), and nothing made from that is published.

## 3. In setup

`mapi2015-fetch` brings the Survey's photo, `sentinel2` its own, `scenery-fetch` the scenery's sources. Each asks
for no more than is missing:

- **A finished layer stays.** Nothing is downloaded for it, also when its photo or its sheets were deleted since. A
  layer of all of Israel stays whole when only the airbases are chosen later.
- **Sources on the disk are used.** With all the chosen sheets there, the layer is made from them. When only some are
  missing, setup takes the smaller download: the missing sheets or the package. The same holds for the Sentinel-2
  tiles that Modern IAF's setup keeps.
- **The server fails:** the step's log says why and setup reads the original source. For the Survey it also says
  "ready-made data unavailable" and first checks the free space for the sheets. Without GDAL it does not download
  them: the step is skipped.
- **A damaged tile** stops the step, and the next run checks the package's files and brings the damaged ones again.
- **The scenery's sources**: when the ready-made cut (§2.1) is a smaller download than what is missing, setup takes the
  cut; otherwise the missing files. A file on the disk is read before its cut, and both give the same scenery.
- The scenery's sources stay on the disk: the scenery is built and checked from them, and those that were deleted are
  downloaded again.
- The scenery's files keep their pins and marks: setup checks the same SHA-256 whoever sends a file. A file that our
  server does not give comes from its own.
- Cloudflare's network keeps copies of the packages' zips. It keeps none of the six `.osm.pbf` files, which it does not
  cache by their extension: each download reads them from the storage.
- `textures` asks our server for each ambientCG zip that is not on the disk, and ambientCG for what our server does
  not give. Both are checked against the same SHA-256.
- With a ready-made photo the layers need no GDAL and no Firefox. The scenery still needs GDAL.

The tiles stay in `assets/source` for a later change of the layers' rules. They can be deleted when the layer is
finished.

## 4. What it saves

Measured on 23 December 2026 on a Windows PC (Core i5-6600K, 4 threads) while other builds ran on it. The game itself,
without imagery and scenery, took 5 min 21 s.

| part | download from the sources | ready-made | the step from the sources | the step ready-made |
|---|---|---|---|---|
| Survey, all of Israel | 17.3 GB from data.gov.il, with a browser's pass | 4.5 GB | 13 min to measure the sheets, then about 80 min | about 55 min |
| Survey, the airbases | about 2 GB | 0.7 GB | | |
| Sentinel-2 | 28 GB read in parts; 49 GB when the disk has the room to keep the tiles | 2.6 GB | about 100 min, the reading included, on an 8-thread laptop | 19 min |
| the scenery's sources | 2.7 GB; Microsoft's server sent 0.12 MB/s | 1.45 GB (§2.1) | | |
| together | 48 GB or more | 8.5 GB | | |

At 100 Mbit/s the downloads take about 11 minutes in place of an hour or more. The Survey's step was timed over 26 of
its 112 units while nothing else ran; its time from the sheets is that one times the ratio of a sample of 4 units made
both ways (297 s and 202 s). The whole setup with both photos and the scenery, with the packages read from the disk,
took about 2 h 30 min in two runs: the blend with the 1998 art, the scenery and the compressed tiles stay on the
player's computer. A second run took 11 s and downloaded nothing.

## 5. Publish

Publish the tiles again when `imagery_tiles::VERSION` changes, and the sources when a pin in
`crates/iaf-tools/src/thirdparty.rs` changes.

1. Make the tiles on a computer that has the sources, in any folder with no game data (`<out>` stands for one with
   the room):

   ```sh
   iaf-imagery tiles mapi2015  <folder of the 79 ZIPs>    <out>/source/imagery/ready
   iaf-imagery tiles sentinel2 <WorldCover tiles' folder> <out>/source/imagery/ready
   ```

   WorldCover tiles that are not in the folder are read over the network (49 GB for the 93 of them).

2. Pack them. The command refuses tiles that are not finished, of other rules, or made from too few sheets:

   ```sh
   iaf-ground pack survey-bases <out> modern-iaf/data <packages>
   iaf-ground pack survey       <out> modern-iaf/data <packages>
   iaf-ground pack sentinel2    <out> modern-iaf/data <packages>
   iaf-scenery cut <assets with the scenery's sources>
   iaf-ground pack scenery-sources <the same assets> modern-iaf/data <packages>
   iaf-ground sources <assets with the scenery's sources> <packages>
   ```

3. Try them, upload what the four `upload_<name>.tsv` files list, and commit the four pins, as in
   [ground-package.md](../modern-iaf/docs/ground-package.md) §3.
