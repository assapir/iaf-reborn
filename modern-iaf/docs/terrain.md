# Modern IAF: the terrain

**Terms:** DEM = digital elevation model (the ground's heights); GLO-30 = the Copernicus DEM at 30 m; S2 =
Sentinel-2 (the ESA satellite pictures); UTM 36N = Universal Transverse Mercator zone 36 north (EPSG:32636); ITM =
Israeli Transverse Mercator (EPSG:2039, the Survey of Israel's grid); node = one 1024² tile of the theatre tree; level
L = a node covers 1024 · 2^L m with a pixel of 2^L m; "inferred" = our own reasoning; "open" = no source found.

The sim's terrain is one theatre at 1:1 built from open data by `iaf-sim terrain` (plan.md item B1): heights from the
Copernicus DEM, colour from Sentinel-2 everywhere and from the Survey of Israel's 2 m photo over Israel. It is written
in the same shape as the original game's converted theatre, so `shared/terrain/terrain.gd` and `IafHeights` read it
with no change of their own.

```sh
cargo build --release -p iaf-setup --bin iaf-sim
target/release/iaf-sim terrain [assets] [--box E0 N0 E1 N1] [--out DIR] [--threads N]   # needs GDAL and curl
```

The setup wizard runs it as its first step ([setup.md](setup.md)). A run resumes: finished work units are marked in
`<out>/.work/`, and every download stays in `assets/source/` (§1.1), so a second build, or the original game's
imagery setup, reads it from there. A finished run is stamped in `meta.json` (`built_from`: the box, the
detail area, the sheet ZIPs' names and sizes and each airbase's outline); a run with the same inputs ends at once ("up to
date"). A base's new outline makes only the units near it again (`forget_near`), and the coarser levels only over the units
made (`.work/levels_done`, `.work/levels_todo`). To build all of it again, use the wizard's **Run again**.

Players get the finished theatre ready-made ([ground-package.md](ground-package.md)); this step builds it for the package,
and on a player's computer when the server does not answer. A theatre from the package (`ground.json` beside `meta.json`)
is current by the same `built_from`, with the sheets it was built from instead of those on the disk.

## 1. Sources

| what | source | licence | how it is read |
|---|---|---|---|
| heights | Copernicus DEM GLO-30[^dem] | Copernicus WorldDEM-30 licence[^dem-licence]: free use, the notices of §5 | 1° tiles (Cloud-Optimised GeoTIFF, one band, about 40 MB) from the public AWS bucket `copernicus-dem-30m`[^dem-aws], downloaded once into `assets/source/dem/` (a `.none` mark for a cell with no tile: open sea) by the shared fetcher `imagery_run::fetch_dem` |
| colour, whole box | ESA WorldCover 2021 Sentinel-2 RGBNIR composite, 10 m[^wc] | CC BY 4.0 | the 1° tiles (Cloud-Optimised GeoTIFF) in `assets/source/imagery/sentinel2/`, shared with `iaf-imagery sentinel2` (docs/imagery.md §2); four bands (red, green, blue, near infrared: the colour and the water test), 10 m, about 650 MB per tile. The 14 tiles under the 8 m nodes are downloaded whole there first (8.28 GB); the 7 read only at 32 m (west of 34° E: N29–N31 E033; north of 34° N: N34 E033–E036, 2.34 GB whole) are never downloaded whole: on the first build the theatre's window of each tile's 20 m overview is cut over the network (range reads) into `<tile>_20m.tif` beside them (about 0.34 GB for the 7, estimated 2026-11-09 from a local cut of N31E034; its `.ok` mark names the window), and every later build reads that file with no network; a tile the cache holds whole is used as it is |
| colour, Israel | Survey of Israel orthophoto 2015, 2 m[^soi] | data.gov.il open licence | the sheet ZIPs already in `assets/source/imagery/mapi2015/` (`iaf-imagery fetch-mapi2015`); nothing is downloaded for this step |
| airbase outlines | OpenStreetMap, the five bases' `boundary` in `modern-iaf/data/airbases/` ([airbases.md](airbases.md))[^osm] | ODbL 1.0 | §4 |

### 1.1 The download cache

Every source is read from `assets/source/` first; only what is missing goes over the network, into the same folder
under the same name, so the next run of either game finds it. The log says per source what was reused and what
was fetched (MB).

| what | where | name | complete when |
|---|---|---|---|
| GLO-30 tiles | `assets/source/dem/` | `Copernicus_DSM_COG_10_N31_00_E034_00_DEM.tif`, or `….none` for an open-sea cell | the file is there (renamed from `.part` only after curl ended cleanly with HTTP 200 or 206; a `.part` that begins as a TIFF resumes, any other is dropped) |
| WorldCover tile list | `assets/source/imagery/sentinel2/` | `listing_N31.tsv` (tile, bytes) per latitude band | the file is there: it is written whole (a `.tmp` renamed) and only from an answer that lists tiles on one page; an empty or first-page answer is refused and asked again next run |
| WorldCover tiles | `assets/source/imagery/sentinel2/` | the bucket's own: `ESA_WorldCover_10m_2021_v200_N31E034_S2RGBNIR.tif` | its size is the listed one (a `.part` resumes; a `.lock` beside it lets one run at a time write it, so both games can build at once) |
| Survey sheets | `assets/source/imagery/mapi2015/` | `<sheet>.zip`, the original's (`iaf-imagery fetch-mapi2015`) | never downloaded here |
| Survey sheet measurements (extent, levels) | `assets/converted/imagery/.work/mapi2015/sheets.tsv`, the original's | copied into `.work/` on a first run; a line counts when its ZIP's size and date match | measuring 102 sheets takes about 13 min |
| airbase outlines | `modern-iaf/data/airbases/` (in the repo) | | never downloaded here |

A complete cache (the whole tiles, the edge tiles' 20 m extracts) needs no network. The 32 m nodes read every tile
at 20 m through one VRT (`s2_20m.vrt`): a whole tile through its first overview, an edge tile's extract as it is;
the pixels are the same as the 20 m overview read over the network before (checked 2026-11-09 on N31E034 / N32E034:
the 32 m warp identical, byte for byte). Without the network, cutting a missing extract stops the build with "the
20 m extract (offline? run again when online)". A tile download must leave 5 GB free on the disk
(`imagery_run::S2_KEEP_FREE`); a tile with no room is read over the network as before (`/vsicurl/`, range reads)
and the log warns. The free space is measured once per run (with `df`, on Windows by the system's list of
disks): if another job fills the disk meanwhile, the download stops with "disk full: free space and run again". The sim's theatre reads 21 WorldCover tiles (10.62 GB whole) and downloads 14 of them (8.28 GB, 2026-11-09; before, all 21); the original's whole `sentinel2` layer
up to about 28 GB. The original game's imagery setup uses the same cache (docs/imagery.md §2), and an uninstall keeps
it (`iaf_setup::KEPT` holds `source/imagery`).

GLO-30 is a surface model: its heights include buildings and trees, above the EGM2008 geoid (≈ mean sea level)[^dem].
Nothing is read from `assets/install`.

## 2. The frame and the box

The frame is UTM 36N with 1 terrain unit = 1 m. Terrain unit (tx, ty) is easting `E0 + tx`, northing `N1 − ty`, so
the engine's world X / Y (metres east / north) are the UTM easting / northing themselves. B2b places an airbase by
converting its lat / lon to UTM 36N (`gdaltransform -s_srs EPSG:4326 -t_srs EPSG:32636`, or any UTM formula) and
uses the numbers as world X / Y; no other step.

`meta.json` holds the georeference: `units_to_metres` 1, `x_shift` = E0, `y_shift` = N1, `crs` "EPSG:32636", raw
height = 5000 + 10 · metres (`sea_level_raw` 5000, `height_scale` 10: 0.1 m steps from −500 m to 6,053 m; the Dead
Sea shore is −430 m, Mount Hermon 2,814 m).

The box (`sim_terrain::BOX`), UTM 36N metres, corners on multiples of 1024 m:

| | E0 | N0 | E1 | N1 | size |
|---|---|---|---|---|---|
| theatre | 507,904 | 3,255,296 | 855,040 | 3,766,272 | 347 × 511 km |
| detail area (`DETAIL`) | 611,000 | 3,258,000 | 786,500 | 3,694,000 | Israel's bounding box: lon 34.2–35.95° E, lat 29.45–33.35° N |

The theatre is the four bases with at least 150 km around each: Ramon (659,428 E, 3,405,964 N) and Hatzerim (658,381,
3,456,728) set the west edge (−150.5 km), Ramon the south (−150.7 km), Ramat David (704,340, 3,616,248) the east
(+150.7 km) and the north (+150.0 km); Nevatim (691,678, 3,454,398) and Tel Nof lie inside all four. In lon / lat it spans about 33.08–36.84°
E and 29.38–34.04° N: the Sinai's north, Jordan to Amman's east, Lebanon to Beirut, Syria to Damascus.

The box meets 21 WorldCover tiles. Seven lie outside the 8 m nodes and are read at 32 m only (2026-11-09, measured
by sampling the box every 1.7 km): N29E033 (the Sinai west of 34° E in the box's south-west corner, about 3 % of the
theatre), N30E033 and N31E033 (the Sinai's north and the sea off it), and N34E033–N34E036 (a strip 4 km deep along
the north edge; N34E036 meets the box only in a 58 m sliver at its north-east). They stay in the box: the 150 km
around each base is the theatre's rule; they cost one cut of their 20 m overview's window, kept (§1), not a download of the whole tile.

## 3. Detail by area

| level (m per pixel) | where | from |
|---|---|---|
| 1 (2 m) | where a Survey sheet has pixels, off the airbases | the Survey photo over the 8 m node (§4) |
| 2 (4 m) | over the level-1 nodes | their children; a missing child: the 8 m node |
| 3 (8 m) | the detail area, in whole level-5 nodes (32.8 km) | Sentinel-2, bilinear; over the level-2 nodes their children (the photo's own pyramid, as the original game's Survey layer), a missing child Sentinel-2 |
| 4 (16 m) | the detail area | the 8 m nodes |
| 5 (32 m) | outside the detail area | Sentinel-2's overviews, averaged |
| 5–11 | everywhere | their children |
| heights 6–11 (64 m … 2 km) | everywhere | GLO-30 averaged to a 64 m grid (the level-6 texel), point-sampled for the coarser levels |

The open sea has no Sentinel-2 pixels away from the coast: it takes one colour (`SEA`, RGB 53, 72, 82) at the DEM's
0 m. That is the composite's own open-sea tone where its pixels end, measured 2026-11-08 at five places off Tel Aviv
and Ashdod (50–56, 69–76, 81–83). Tried and dropped (to 2026-11-08): a darker navy fill (30, 52, 78) picked by eye,
against which the composite's edge, which runs in straight blocks, showed as steps between two blues. `iaf-sim terrain` repaints the old fill in a
theatre built before (`repaint_sea`, once; the stamp's "sea" holds the colour). The faint line where the composite's pixels end was its 20 m overviews' edge: averaged with the no-data (zero),
the 32 m nodes' last one or two pixels before the fill came out darker than both the fill and the sea inside (off El
Arish, 51, 69, 79 against the fill's 53, 72, 82 and the composite's 62, 87, 94; measured 2026-11-11). The 8 m nodes'
bilinear warp skips the no-data, so their edge keeps the composite's own colour. The 32 m nodes take
the fill within two pixels of the no-data (`RIM`). A theatre built before gets the clean edge when it is built again:
by Setup's terrain redo, or when its Survey sheets, airbase layouts or box change (its 32 m units are marked
`s2_32m_rim`, so that rebuild makes them again; it reads the composite's tiles, which it reads for the 8 m nodes
anyway). Where the composite's edge runs along a unit's border, the no-data across the border is outside the unit's
warp, so a short stretch of the rim can stay there.
  - Tried and dropped (2026-11-11): the rim trimmed in a built theatre's JPEGs (no tiles needed). The rim's pixels
    cannot be told from the composite's own dark sea after JPEG (off Lebanon the composite's sea is darker than
    the fill, so the trim moved its edge by two pixels instead), and every trimmed node lost a JPEG generation.

The renderer draws the ground with one vertex per height texel at levels 0–2, so the drawn surface is GLO-30 at 64 m
(the original's level 6 was 79 m). Finer heights (a level-5 height level, 32 m) are possible later: the shape allows any
`height_level`, but the probe and the weapons' height field would need a check.

## 4. The pipeline

Steps 2 and 3–4 run at the same time on two branches: the heights (half the workers) and the colour. A failure in
one stops the other at its next check, and Cancel stops a download within a second. At most 4 downloads run at once
(the DEM tiles one by one, the WorldCover tiles 3 at once), all with the setup's stall rule (`thirdparty::CURL_PATIENCE`:
under 1 kB/s for 60 s is a stall, 5 retries, a `.part` resumes). Step 5 waits for both branches. The log names
each step and sub-step (`heights:`, `sentinel-2:`, `survey:`, `levels:`) and ends with one summary line (`terrain
done in …`). Every 15 s a download in progress adds a line: the WorldCover tiles' "downloaded X of Y MB, rate, time
left" over the tiles still to fetch, a DEM tile's MB so far.

1. **Box**: its lon / lat extent through `gdaltransform`.
2. **Heights**: the GLO-30 tiles over the extent (curl, `-A "iaf-reborn terrain setup (curl)"`, 4 retries;
   only a missing key, 404 or 403 with `NoSuchKey`, marks a cell as open sea), one VRT,
   one `gdalwarp` to the 64 m UTM grid (average, nodata = 0 m), then the `h_<i>_<j>.png` nodes of levels 6–11 (R = high
   byte, G = low byte, 1025² with the neighbour's first row and column, as `terrain::theatre`).
3. **Sentinel-2**: the WorldCover tiles in the extent from the cache (§1.1): a VRT over the 10 m tiles for the 8 m nodes, one at 20 m (the tiles' first overviews and the edge tiles' extracts) for the 32 m nodes. Work units: level-7 nodes for the 32 m nodes,
   level-5 nodes for the 8 m nodes; each is one `gdalwarp` to UTM, then `imagery::tone` (the WorldCover layer's
   modern colours) per pixel.
4. **Survey of Israel**: one VRT over the sheets within 2 km of a work unit (EPSG:2039, white = no data), kept as
   `.work/soi.vrt` and reused while its stamp (`soi.vrt.stamp`: gdalbuildvrt's options, each sheet's full GDAL path,
   its ZIP's size and modification time) is the same. A ZIP replaced by one of the same size and modification time
   keeps the old VRT, as it keeps its line in `sheets.tsv`; delete `.work/soi.vrt` then.
   While the WorldCover tiles download, the sheets are unpacked, measured and toned.
   For the run the sheets are unpacked into `.work/unpacked/` (`imagery_run::Unpacked`: 24 GB for all 102, several ZIPs
   at a time), because GDAL inflates a sheet in its ZIP again from the start at every read; the VRT is then
   `.work/unpacked/soi.vrt`. A run unpacks only the sheets under the units still to do (all of them for the tone), each
   file goes when its last unit is built, and the folder goes at the end of the run, after a failure or a cancel too;
   the next run removes what a killed one left. A ZIP that would leave less than 35 GB free (`UNPACK_KEEP_FREE`: the
   other downloads' room) is read as it is, slower, with the same pixels. Of a sheet's side files only those named
   exactly as the sheet are unpacked, because names in a ZIP have a letter case and names on Windows do not: ATL's
   `atl_res200-m.aux` would bring overviews of other colours. The passes over the whole photo (the sheets'
   tone, the border's, the bases') run one `gdalwarp` on every core (`EVERY_CORE`). Work units: level-4 nodes
   (16.4 km, 8192² px at 2 m). Per pixel: its own sheet's levels (`imagery::sheet_levels`, haze and exposure:
   `imagery::photo_levels`, the same pixel as the original game's `mapi2015_modern`,
   docs/imagery.md §4), laid over the 8 m node upsampled. Until 2026-11-13 the sheet's colours were then matched to
   Sentinel-2 (a scale and offset per band from both images' mean and spread at 40 m, `.work/gains.tsv`): dropped
   with the user's order to copy the original game's ground (§15).
   - **The sheets toned to each other** (2026-11-25, `sheet_tone`, "sheets2"): the sheets were flown on different days,
     and their levels leave them darker or lighter than the ground around. From the air they showed as rectangles 10
     to 25 km wide. The worst was a dark grey block 20 by 40 km south-west of Ramon (the tanker shots, 2026-11-25).
     Each sheet now gets a gain per band that brings it to its neighbours:
     - **Measure**: the photo is warped at 100 m in the Survey's own grid (ITM, every sheet read whole: about
       10 min). Each land cell is levelled by its own sheet's levels alone, and water is left out. Along every
       border between two sheets, each sheet's cells up to 1.5 km from the other sheet give a median per band.
       The difference between the two sides is that border's step (185 borders over 102 sheets).
     - **Fit**: the gains are the least-squares fit that cancels the steps. A border weighs as the square root of
       its cells. The gains are held to 1 on average, so the photo keeps its overall brightness. Ten rounds of
       Huber weighting (0.1 in log) lower the weight of a border where the step stays large. There the ground
       really changes, as at a crater's rim or a field's edge, and that border should not shade a whole sheet.
     - **Seams**: one gain per sheet leaves a step at some borders. With the gains applied, each sheet's cells
       200 m from the other sheet (at least 50 on each side) give that border's remaining step, its seam. Each side
       takes half of it back, fading to nothing 2 km from the border.
     - **Apply**: the gains run from × 0.64 to × 1.97. Each pixel takes its own sheet's levels, gain and seams
       (`photo_px`), the sheet the Survey VRT takes it from (the last sheet whose extent holds it). The correction
       steps at a sheet border with the photo itself: HSV_S at Eilat is three times darker than BOR beside it in the
       photo, and a correction blended across the border leaves that step standing in the 2 km beside it. On the
       100 m cells, right at the borders (one cell apart), half the borders step by 1.3 % or less, nine in ten by
       4 % or less, the largest by 8 %; HSV_S and BOR meet within 4 %. The correction applies everywhere the sim
       reads the photo: the 2 m nodes, the bases' tone and the border's tone.
     The gains are kept in `.work/sheet_tone.tsv` (a line per sheet: its gains; a line per seam: the two sheets, the step) while the Survey VRT's stamp and the sheets' levels stay the
     same. A theatre built before redoes every 8 m and Survey unit (their marks end in `_sheets3`) from the files
     on disk only: a unit an earlier run built, under any older mark, never fetches a tile (`s2_rest_left`). Where a
     10 m tile under it is not in the cache whole, the unit keeps its earlier build. On 2026-11-25 the first build
     of this change, before that rule, downloaded 3 tiles east of 36° E (N31–N33 E036, 1.94 GB) that the theatre
     had read over the network on 2026-11-03 (inferred: no file of them on disk before). A gain above 1 can take
     the brightest ground to white (255). The original game's Survey layer (`mapi2015_modern`) keeps its own levels.
   - **Water the photo covers in part** (2026-12-06, `split_lakes`, "sheets3"): the photo's water is near black
     (0, 2, 25), Sentinel-2's grey green, and the Survey's sheets end inside the Dead Sea: the photo's edge there
     would be a dark block with stepped edges in the lake. A body of OpenStreetMap's standing water (§11) is
     split when, on 100 m cells inside its outline, both the photo and its no-data hold at least 1 % of the cells
     (and 4 cells). A split body's water is Sentinel-2's whole: the photo gives way inside its outline, and within
     200 m of it on the photo's water-coloured pixels (blue over red, and green over red or dark), so the photo's own
     waterline leaves no dark fringe. The beach stays the photo's, sharp, as at the sea. A body wholly in the photo,
     as the Kinneret, keeps the photo. The list is kept in `.work/lakes.json` while `.work/lakes.stamp` (the sheets' tone rule, the
     Survey VRT's stamp, the extracts) stays the same; a new lake rule renames the
     marks' `sheets` suffix.
   - **Airbases**: the published Survey photo paints the military bases over with made-up ground (checked at Ramon:
     no runway in sheet SVT). Inside the five bases' OSM outlines and 160 m beyond, with the Survey fading back in
     over the next 160 m, the 8 m Sentinel-2 node shows instead (a 10 m mask: the outline rasterised, grown by 240 m,
     blurred over ± 80 m; a base counts for a unit when its outline's bounding box comes within 340 m).
     That Sentinel-2 is toned to the levelled photo around the base (2026-11-14, `BaseTone`; before, its own
     colours: a tan block in the photo's grey at every base). On a 40 m grid over the base and 3 km around it, the
     photo (warped at 40 m, its sheets' levels) and Sentinel-2 (the 8 m node's mean) are compared on the ground the
     photo shows outside the mask. One colour map per base, the same at every pixel of it:
     - **Brightness**: the base's median brightness (Sentinel-2's inside the outline) becomes the photo's median
       around it, over the cells whose brightness ratio (photo over Sentinel-2) is within × 1.25 of the median one.
       So one odd Survey sheet beside a base (a darker one at Ramon's south-west) neither enters the match nor shades
       part of the base, and Sentinel-2's brighter dry grass on a base takes the brightness of the ground around
       (with the photo's ratio alone it stayed a light grey at Ramat David).
     - **Contrast**: about that median Sentinel-2's values spread as the photo's over all the cells (between the
       quartiles of the bands' mean), times the ratio of the two images' median brightness; the factor between 0.5
       and 1 (below 1 at Ramat David only, where Sentinel-2 spreads more). Around the four southern bases the photo
       spreads more, and a factor above 1 raised the base's own difference from the ground around (Ramon cyan,
       Hatzerim blue-grey).
     - **Tint**: Sentinel-2's tint (each band's offset from the bands' mean) scaled onto the photo's, at least × 0.3
       (the scaled factor is 0.08 to 0.36: the photo is far less saturated; × 0.08 left Ramat David's dry grass grey),
       the rest of the photo's tint added. So grey roofs and gravel stay near grey: one ratio per band turned them
       pale blue at Hatzerim and Ramon's base cyan (the desert's band ratios on a colour other than the desert's).
     - **Bright ground**: above the photo's 90th percentile around the base, the brightness rises at 0.3 (the hue
       kept), so Sentinel-2's bright tracks in the dry grass are no white streaks from the cockpit.
     - **Detail**: Sentinel-2's own, through the same map, and no pixel's bands more than 40 levels apart (an
       irrigated lawn went a lime disc at Nevatim).
     Tried the same day and dropped: the ratio of local means blurred over ± 0.5 km, with a half pull to the photo's
     tint and Sentinel-2's detail raised up to × 1.3 and cut to 35 % of its colour. A darker sheet beside Ramon shaded
     its south-west; at Ramat David the ratio of the darker fields around made the base's brighter dry grass an icy
     white, with Sentinel-2's bright tracks white streaks from the cockpit; Tel Nof's ground went the grey of its
     runways. A histogram match per band turned Ramon's base pink with black blots (its values past the ring's on
     both ends); a gain and offset per band, black-red.
     Every 2 m node on a base's mask is written, so the toned colour reaches every level. The units on a base (the
     Survey's level-4 units with the mask, the 8 m Sentinel-2 level-5 units within 3.6 km of an outline) have their
     own done marks (`survey_2m_median_sheets3`, `s2_8m_median_sheets3`) and run again when the fill changes (`stamp`'s `base_fill`),
     Sentinel-2's from the local tiles first, as its level-3 nodes hold the photo after a run. A theatre built before
     redoes those units only: 8 Sentinel-2 units and 12 Survey units, then the coarser levels, 2 min 30 s on the Mac
     (M4 Pro), nothing downloaded (run with the network blocked; `would_fetch` lists nothing while the cache holds
     the 10 m tiles whole).
   - **Borders** (2026-11-15, `BorderTone`; the user: "the change between israel and other country looks bad"):
     the photo covers Israel only, so at Lebanon, Syria, Jordan, Egypt and Gaza the ground changed at once from the
     levelled 2 m photo to Sentinel-2's own colours. Sentinel-2 beyond the photo's edge is now toned to the photo,
     with the bases' colour map (above) on the border's cells: on a 100 m grid over the detail area and 10 km around,
     the photo (warped at 100 m, its sheets' levels) and Sentinel-2 (the 10 m tiles averaged) give the photo's edge
     (where the photo shows, no white no-data) and per cell the distance to it, inside and out (a two-pass chamfer,
     within 8 %). One colour map per 16.4 km block, from the photo's cells within 4 km of its edge in the block and
     half a block around (at least 200): Sentinel-2's median brightness there becomes the photo's, the contrast,
     tint and band limit as a base's, and no knee (the neighbours' bright ground, as Sinai's dunes, keeps its
     contrast). A pixel out of the photo takes the blocks' maps blended between the blocks' centres, fully at the
     edge and less to 10 km out (smoothstep); on the photo's side Sentinel-2 is toned to 200 m in (under the photo's
     soft edge in the 2 m nodes) and kept from 400 m (the bases' fill reads it). Water keeps Sentinel-2's colour.
     Open: Sentinel-2 stays 10 m beside the 2 m photo; along the Egyptian border the blocks show as stepped edges
     (approved as shown, 2026-11-17).
     The sheets' white fill (`white_fill`, 2026-11-24): a pixel near-white in every band (235 or more) joined, through
     near-white pixels, to one the warp left without the photo or to a pure white one is the fill, not ground, inland
     as at the shore; white ground inside the photo touches no fill and stays (a clipped pure-white roof goes to
     Sentinel-2). The first build of the rule ("tone2") seeded from the warp's no-data alone and left a unit west of
     Ramon white: its fill came through the warp as pure white with alpha 255. Before, the fill's JPEG noise (240–254) passed the warp's
     no-data test and took the levels' white: grey-white blocks 2–10 km wide along the Egyptian border west of Ramon
     (L1 nodes 64–66 / 184 among them; the "lighter outlined patch" of 2026-11-17), the Arava and the northern
     border, seen from every air start in the south (Scramble, docs/ai.md §23).
     A near-white patch of 0.1 km² or more is the fill too, joined to no-data or not ("tone4", 2026-11-25): west of
     Ramon a 37 km² patch of fill (grey 249, alpha 255; L1 nodes 64–65 / 181–183) stayed white under "tone3", its
     no-data lying in the next unit, out of the unit's reach. White ground comes in patches of 0.004 km² at most (the
     salt pans at Sedom, the Arava's greenhouses, measured 2026-11-25). The fill reaches 2 pixels past its near-white
     ("tone5"): the warp blends the photo's edge pixels with it, and "tone4" left them as a grey-white line along the
     photo (west of Ramon the first pixel 185 grey, the second 99, the photo 90).
     The seam at the photo's edge ("tone6" and "tone7", 2026-11-25, the user: "the shim between tiles can look better"): the
     blocks' tone matched a 16 km block, so a darker or lighter sheet still met Sentinel-2 with a step in brightness,
     and the photo stopped at its fill and no-data in one pixel, a sharp stepped line from the air (west of Ramon,
     Dimona's censored block). Two changes:
     - **Local match**: on the 100 m cells, per band the log ratio of the levelled photo to the blocks' tone of
       Sentinel-2, on the photo's land cells 150–800 m in from its edge, averaged around (three box blurs of 8 cells,
       about a Gaussian of 850 m; each band within × 1.6). Out of the photo Sentinel-2 takes that ratio over the
       blocks' tone, fully at the edge and none from 2 km out (smoothstep); on the photo's side with the blocks' tone's
       weight (full to 200 m in, none from 400 m).
     - **Fade**: in the 2 m nodes the photo fades out over 200 m toward the fill and no-data (smoothstep of the
       distance, measured on 8 m cells), onto that matched Sentinel-2; the fill's cells on the sea (the shore's
       `ShoreSea`, and the coastline's water side within its reach) are left out, so the beach stays sharp. Only a
       fill of 0.1 km² or more counts ("tone7"): the first build ("tone6") also faded toward a clipped white roof's
       few pixels, whose Sentinel-2 deep in the photo is untoned, and left tan discs 400 m wide. The Survey unit's warp reaches 200 m past the unit, so the
       fade and the fill see across a unit's border (a fill joined to no-data only beyond those 200 m can still differ across it: rare).
     The cost is the build's only (a few seconds for the field; nothing at run time).
     A 10 m tile whose download began and stopped short (its `.part` in the cache, or a `.lock` with no tile beside
     it) is finished by the next terrain run, and setup's stamp of the terrain does not hold until it is whole, then the border's units over it are toned (the user, 2026-11-24: "lmk what you need me to downaload and
     download the missing tiles, ofcourse!"): on this laptop the Arava and the Dead Sea's south (N30E035, 653 MB,
     302 MB of it on disk), Eilat's border (N29E034, 664 MB), N30E036 (141 MB on disk) and the Dead Sea's north and
     the Judean desert (N31E035, 678 MB, only its lock: 2026-11-24, the stamp held over all four and nothing ran). `would_fetch` names
     "sentinel-2" while one is unfinished. A begun tile counts only while the disk has room to keep it (the 5 GB room rule above): without room it is read
     over the network and the stamp holds; once the disk has room, the next setup finishes it (2026-11-25: the run of
     2026-11-24 kept three tiles and read N31E035 over the network, under 7 GB free).
     The 8 m Sentinel-2 units (level 5) and Survey units (level 4) with a toned pixel are listed in
     `.work/border_tone7.json` and have their own done marks (`s2_8m_border_tone7_sheets3`, `survey_2m_border_tone7_sheets3`; "tone1"
     before the white fill, "tone2" to "tone6" its earlier rules): a
     theatre built before redoes those (`stamp`'s `border_fill`), Sentinel-2's from the local tiles, nothing
     downloaded. A base within reach of the toned ground has all its 8 m units redone too: its own tone reads
     Sentinel-2 from them, which would otherwise mix the photo into its fit; the 100 m warps of the photo and Sentinel-2 run once per run that writes an 8 m unit.
     A theatre built before reads only the 10 m tiles kept whole under `assets/source` for this: a border unit over a
     tile not kept whole (a theatre built by reading tiles over the network) keeps Sentinel-2's own colour, and a base
     with such a unit near it keeps all its units as they are. No other tile is fetched (2026-11-17: the laptop's
     theatre would have fetched 7 tiles, 4.6 GB). A new theatre fetches its tiles whole anyway and tones every border unit.
5. **Coarser levels**: levels 2 and 4–11 from their four children (Triangle filter); level 3 too over the photo (§3).
6. **`meta.json`**: the node lists per level, the georeference, `attribution` (§5) and `notice` (the DEM's liability
   sentence).

## 5. Credits the sim must show

The package of the finished theatre carries these lines too, in its manifest and its licence text
([ground-package.md](ground-package.md) §4).

The Copernicus WorldDEM-30 licence, Article 6, asks for these lines verbatim with every distribution of modified data
(we ship a converted copy)[^dem-licence]:

- (b) "produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018
  provided under COPERNICUS by the European Union and ESA; all rights reserved"
- (c) "The organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for
  any use of the Copernicus WorldDEM-30"

With the imagery's lines ("Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium;
ESA WorldCover project 2021 (CC BY 4.0)"; "© Survey of Israel 2015, via data.gov.il") they are `ATTRIBUTION` and
`DEM_LIABILITY` in `crates/iaf-tools/src/sim_terrain.rs` and in the theatre's `meta.json`. The sim's setup wizard
(item A3) lists them on its Attributions page and the credits roll shows them; [docs/credits.md](../../docs/credits.md)
"Modern IAF data" names them.

## 6. Flying it in the original game

The original game can fly the sim's theatre for a look (screenshots, checks): the environment variable
`IAF_THEATRE=<name>` makes `Settings.theatre_dir()` answer `converted/terrain/<name>`. A theatre whose `meta.json`
has `crs` turns off what belongs to the 1998 frame: the imagery layers, `terraintype.dat` (all ground is land) and
World scale Real's base move. Missions still start at their 1998 positions, so fly free (no mission) with `--at`:

```sh
tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 IAF_THEATRE=israel SHOT_DIR=/tmp/shots SHOT_NAME=ramon \
    SHOT_LAYERS=original SHOT_ORBIT=180,8,45 -- --log-file /tmp/shot.log --path iaf-reborn --resolution 1600x900 \
    -s ../tests/godot/_imagery_shot.gd -- --at 655800 3402500 930 55 -4 --freeze
```

In the sim (`modern-iaf/sim_settings.gd`) `theatre_dir()` is always `converted/terrain/israel`. The M0 probe
(`modern-iaf/tests/test_m0_boot.gd`) flies 5 s over the theatre's centre and checks the heights at the jet and that it
is above them.

## 7. Sizes and times

Measured on this Linux laptop (8 threads, `nice -n 15`, 4 workers), 2026-11-03.

| run | DEM tiles | output | time |
|---|---|---|---|
| 60 km box around Ramon (`--box 628736 3375104 690176 3436544`) | 2 tiles, 72 MB | 302 MB (L1 816 nodes, L2 206, L3 64) | 9 min (heights 14 s, 8 m nodes 1 min, colour match 4 min, Survey 4 min) |
| the theatre (§2) | 21 tiles, 627 MB (the other 3 cells are open sea) | 3.57 GB: L1 7,266 nodes, L2 1,894, L3 1,320, L4 336, L5 176, L6 48 colour + 48 height, L7–L11 19 + 19 | 1 h 42 min: DEM 2 min, Sentinel-2 21 min (32 m 9 units, 8 m 84 units; network-bound), colour match of 102 sheets 7 min, Survey 166 units 68 min, coarser levels and `meta.json` 3 min |

**With the shared cache (2026-11-08)**, on a 10 km box around Ramon (`--box 654336 3400960 664576 3411200`,
1 DEM tile, 1 WorldCover tile, 5 sheets, 52 files), `nice -n 15`, 4 workers; the outputs of all three runs are
byte-identical (every `L*` file and `meta.json` compared):

| run | time | peak memory (the process and its GDAL children) |
|---|---|---|
| before (streaming, the sheets measured again) | 31 min 18 s: 8 m node 35 s, measuring all 102 sheets and the colour match 30 min | 1.23 GB |
| after, cold (the tile fetched into the cache, 666 MB in 2 min 25 s; the sheet measurements reused) | 4 min 44 s: 8 m node 4 s, colour match 4 min 25 s | 1.23 GB |
| after, warm, network blocked (`https_proxy` / `GDAL_HTTP_PROXY` on a closed port) | succeeded with no network and the same bytes; 1 h 02 min, the machine at a load of 20–39 from other jobs (the colour match 39 min, cold 4 min 25 s), so the time is not comparable: the DEM and the tile steps took 0 s, the 8 m node 1 min 7 s | 1.26 GB |

**The Survey VRT over the nearby sheets only, kept (2026-11-08)**, the same 10 km box, `nice -n 15`, 4 workers, the
DEM and WorldCover tile cached and the sheet measurements reused; "warm" is a second run with `.work/` kept and
`meta.json` removed (a rebuild after an input changed). The VRT used to cover all 102 sheets, opening each inside its
ZIP (about 2 min 30 s on this laptop at a load of 5); now it covers the sheets within 2 km of a work unit (5 sheets
here) and is reused while its stamp is the same. Both builds' outputs are byte-identical (all 53 files, `L*` and
`meta.json`, compared):

| run | before | after |
|---|---|---|
| cold (a new output folder) | 3 min 09 s (VRT and colour match 2 min 47 s, Survey unit 19 s) | 58 s (VRT and colour match 34 s, Survey unit 22 s) |
| warm (`.work/` kept) | 2 min 47 s (the VRT 2 min 28 s) | 3 s (the VRT reused) |

The peak stays the colour-match and Survey workers' (4 GDAL warps at once); the heights branch adds the DEM grid
(about 170 MB for the whole theatre) while it runs.

The whole theatre was not rebuilt for this change (it would download 11.4 GB of tiles; this laptop had 15 GB free).
Estimated from the step times above: cold, the DEM (2 min) runs beside the tile downloads (11.4 GB, about 25–40 min
at the 4.6 MB/s measured per transfer, 3 at once) and the 8 m / 32 m nodes then read local files (4 s per 8 m unit
instead of 35 s streamed); warm, no download at all and Sentinel-2 drops from 21 min to about 6 min, so the build is
about 1 h 25 min, the Survey's 68 min dominating (estimate). Measuring the sheets (13 min) is reused from the
original's `sheets.tsv` when the original built its Survey layer.

The full build ran in three goes (a reset connection during the DEM download and two colour-match bugs, fixed in
the same change); the times above add up the parts. The disk had 23 GB free before and needs the output plus the DEM
cache (≈ 4.2 GB) and up to 1 GB of temporary rasters in `.work/` while it runs.

## 8. Checks

- `cargo test -p iaf-tools --lib sim_terrain`: the tile writer on a box of two level-6 nodes (height encoding, shared
  node edges, the east edge, level 7, the parents up to level 11, `meta.json`), the DEM reader on a synthetic lon / lat
  grid (the 64 m grid's values against `gdaltransform`), the tile names.
- The M0 probe's terrain checks (§6).
- The pictures over Ramon at 500 m and 5,000 m beside the satellite picture ("IAF 2026 Progress" page).

## 9. Why the desert renders pale

The in-game desert over Ramon is much paler than the satellite picture. Measured 2026-11-03 on a 4 × 4 km square of
open desert south-west of the base (UTM 652–656 km E, 3,398–3,402 km N), mean RGB:

| what | R | G | B |
|---|---|---|---|
| the written tiles: 2 m Survey (L1) / 8 m Sentinel-2 (L3) | 242 / 246 | 209 / 212 | 167 / 171 |
| the Sentinel-2 composite there, cut with GDAL (the same tone without its saturation step) | 243 | 212 | 176 |
| the rendered ground (500 m shot, the lower half of the frame) | 203 | 192 | 183 |
| the same spot in the original game's 1998 theatre, same renderer and settings | 182 | 180 | 186 |
| the same spot with the Survey layer `mapi2015_modern` in the 1998 frame | 93 | 98 | 103 |

The tiles hold the satellite's colours, so the colour match is right. The renderer takes the colour out: the haze and
the light of the shared terrain shader turn bright sand toward the sky's grey-white, and the 1998 art at the same spot
renders even paler. That belongs to the renderer's look (`shared/terrain/terrain.gdshader`, the sky and fog), not to
the terrain data; the pictures (`pale500` in the progress page's B1 section) set the three side by side.

### 9.1 Against the original game (B4, 2026-11-09)

Picture pairs at the same place and hour (11:00), 1920 × 994, `tests/godot/_imagery_shot.gd` with Scenery On, the
jet hidden, the external view (`SHOT_ORBIT`). The original game flies its best look: Imagery Israel Survey 2 m modern,
outside Sentinel-2 modern, Ground textures ambientCG, Terrain close up, Sky Atmospheric, Water, Roads, Airbases,
Night lights, Models Detailed, Model detail ambientCG. The sim flies its profile (Sky Levant). The poses (sim UTM 36N
metres; the original's engine metres from `iaf-terrain game`):

- Tel Aviv, 500 m, looking north along the coast: `667500 3548000 500 15`, orbit `180,15,200`.
- The Negev south-west of Ramon, ≈ 500 m above the ground: `654000 3400000 1250 20`, orbit `180,15,150`.
- Fields in the Jezreel Valley, ≈ 100 m: `712043 3611416 160 20`, orbit `180,10,150`.

Mean sRGB of the same boxes (sand: the Negev's lower 400 rows; field: the valley's rows 580–930; town: Tel Aviv's
centre, rows 580–910; sea: Tel Aviv's 300 × 150 px offshore):

| | sand | field | town | sea |
|---|---|---|---|---|
| the original game | 114 / 114 / 113 | 118 / 103 / 102 | 124 / 131 / 145 | 79 / 115 / 164 |
| the sim before | 208 / 192 / 171 | 155 / 125 / 95 | 159 / 151 / 139 | 86 / 106 / 118 |
| the sim after | 176 / 151 / 119 | 131 / 95 / 61 | 168 / 158 / 142 | 74 / 97 / 114 |

The sim's sand stays lighter than the original's: that is the Survey sheet's grey, not a target. The field's
luminance is within 5 % of the original's (102 against 106), the town 22 % lighter (158 against 130: the 3D
buildings' walls, not the ground), the sea 14 % darker (95 against 111).

Sharpness and local contrast of the same pictures, on rows 560–930 in luminance: the variance of the Laplacian (fine
edges) and the mean standard deviation within 32 px windows (local contrast):

| | Tel Aviv | the Negev | the fields | Ein Bokek |
|---|---|---|---|---|
| the original game | 3,337 / 54.9 | 76.7 / 9.11 | 168 / 9.62 | — |
| the sim before | 338 / 18.9 | 12.0 / 2.63 | 243 / 11.3 | 146 / 7.77 |
| the sim, first grade (by the pixel's luminance) | 364 / 20.6 | 4.8 / 1.67 | 199 / 10.7 | — |
| the sim after | 674 / 27.9 | 73.2 / 7.66 | 325 / 15.2 | 286 / 15.1 |

Why the sim's ground was soft, measured on 2026-11-09:

- **The photo itself**: both games read the Survey 2 m photo at 2 m (the sim's level 1, the original's level 1 at
  2.5 m), with the same filtering (the shared shader, 16× anisotropic with the close up). But the sim's colour match
  to Sentinel-2 scales each sheet to the satellite's spread at 40 m: the Negev sheet MZR by 0.63 / 0.71 / 0.62
  (`.work/gains.tsv`). Its tile under the Negev pose (L1 71 / 178) has a 32 px spread of 5.2 at a mean of 212; the
  original's (L1 182 / 256) 9.9 at a mean of 87, so the wadis are five times fainter against the ground. The
  shared shader raised the photo's 4–32 m band in the sim by 2.5 from 2026-11-09 to 2026-11-13 (`terrain_photo_detail`,
  dropped, §15). The match itself was dropped on 2026-11-13 (§3).
- **The first grade**: its knee by each pixel's own luminance flattened the bright ground's detail (the Negev's
  Laplacian 12 → 4.8). It now divides by the neighbourhood's mean.
- **The haze**: Sky Levant's haze lowers the Negev's Laplacian by about a third against Atmospheric (49 against 74
  with the detail raised 2×; not changed here: the sky item's).
- **Tel Aviv**: the sim draws the 3D buildings over the photo; the original game shows no scenery over the city's
  centre (a kept target inset), so its picture is the photo with its dark shadows. With Scenery Off the sim's frame
  measures 2,970 / 63.0, the original's level. The difference is the buildings' flat walls (the building colours
  item), not the ground.
- **Not a cause**: the ground textures' farther layer (Ein Bokek 285 with it, 285 without), the textures' mip bias
  and filtering (the shared defaults in both games).
- **Ein Bokek**: its pale marl's detail doubled (146 → 286): with the grade it leaves the tone mapper's shoulder, so
  the photo's own mottle and the close up's patches show. With the patches at 0.4 it reads as a fine brown texture,
  with no orange speckle (checked at full size).

What differed, and what the sim does now:

- **The Survey colour correction**: the original's "modern" layer is each sheet auto-levelled on its own
  (docs/imagery.md §4); the sim's 2 m photo is the same since 2026-11-13 (§3; before, colour-matched to Sentinel-2's
  8 m nodes). The sim keeps its own:
  the original's Negev sheet renders grey (sand 114 / 114 / 113), the real chalk and loess are tan. Its "warm" fix
  for those grey hills (`terrain_warm`) stays off in the sim, whose photo is already tan.
- **Exposure and tone mapping**: the same shared scene and AgX tone mapper in both. The sim's tiles are brighter than
  the original's layer, so the same light washed them out more: the photo is lit a second time, and AgX pulls bright
  ground to grey-white. Fixed then by Colour grading Natural in the sim's profile (until 2026-11-13, §15; docs/rendering.md §1.9): the albedo
  toward a real reflectance, contrast 1.15 and saturation 1.1 after the tone mapper, the exposure target 0.6.
- **The ground textures**: both draw them; the sim's own setup now fetches them (its optional step `sim-textures`,
  [setup.md](setup.md)), where it relied on the original game's setup before. Farther out they now hold as the land
  cover's material at 8 × size, and a macro tint varies the ground (docs/rendering.md §1.4; §13.1).
- **The close-up grain**: the same in both (Terrain close up on).
- **The patches**: the sim draws them as the original game does (§13, §15).
- **The sea**: the sim's sea is Sentinel-2's, under the Levant sky's warm grey haze: grey-teal where the original's is
  a deep blue. Open: the Levant haze's colour over water.
- **Double lighting**: the albedo knee above. Dark ground (the fields) changes little; the bright desert most.

| Original game | Sim before | Sim after |
|---|---|---|
| ![Tel Aviv, original](pictures/ground/telaviv_original.webp) | ![Tel Aviv, before](pictures/ground/telaviv_before.webp) | ![Tel Aviv, after](pictures/ground/telaviv_after.webp) |
| ![The Negev, original](pictures/ground/negev_original.webp) | ![The Negev, before](pictures/ground/negev_before.webp) | ![The Negev, after](pictures/ground/negev_after.webp) |
| ![Fields, original](pictures/ground/fields_original.webp) | ![Fields, before](pictures/ground/fields_before.webp) | ![Fields, after](pictures/ground/fields_after.webp) |

The Dead Sea shore at Ein Bokek, the patches in tone only (`725300 3451300 -150 345`, orbit `180,20,300`):

| Before | After |
|---|---|
| ![Ein Bokek before](pictures/ground/einbokek_before.webp) | ![Ein Bokek after](pictures/ground/einbokek_after.webp) |

Cost on this laptop's Intel Iris Xe at 1920 × 1080, 2026-11-09, over the Jezreel fields at 100 m (the pose above),
measured as the original's Ground textures were: `tests/godot/_airbase_shot.gd` with `SHOT_BENCH`, 12 pairs of 120
frames switching one global in place, the median of the GPU time's differences (the machine was busy, so the whole
frame's times scatter by ± 3 ms; the GPU medians hold):

- Ground textures (`ground_tex`) on this branch: +1.05 ms GPU (quartiles +0.91 / +1.45); +1.20 ms in a second run
  (+1.13 / +1.46). The same switch on main at
  the same pose: −0.23 ms (−0.63 / +0.21): at 100 m the near textures do not resolve, so the +1.05 ms is the new far
  layer and macro tint.
- The albedo knee (`terrain_grade`): +0.08 ms GPU 500 m over the Negev (−0.03 / +0.12).
- The photo's detail (`terrain_photo_detail`): +0.69 ms GPU 500 m over the Negev (+0.58 / +0.80). The contrast and saturation
  adjustments are one more full-screen pass (estimated 0.1–0.2 ms; the bench does not switch it).
- Video memory: no new textures (the far layer reads the same material arrays, the macro tint the close up's noise):
  0 MB.

The original game with the new rows off is unchanged. Two renders on main and two on this branch with the exposure
fixed (Sky Original) over the Jezreel fields are identical pixel for pixel (0 px differ between any two; checked again
after the photo's detail was added). At Tel Aviv the sea's waves and the trees move between any two runs, so no run
there is exact: the branch differs from main by 27,456 and 41,889 px, main's own two runs by 21,461 (on land alone
5,278 and 7,289 against main's 4,219; the largest change 28 levels). `test_terrain.gd` checks the parameters: with the defaults the knee and the ground textures are
off, the patches keep their hue, the Environment's adjustments are Godot's defaults, and the exposure target is as
before. With the Atmospheric sky the auto-exposure adapts by the frame's time, so two builds that run at different
speeds differ by about 1.5 levels over the whole picture (measured: main against this branch, while two runs of one
build agree within 0.1 level on average).

## 10. Open

- **Other censored sites**: the Survey photo also paints over military sites other than the five bases; there the
  made-up ground shows (open: no list of them).
- **Survey and Sentinel-2 look**: the levelled 2 m photo (and its 4 m and 8 m levels) differs in colour from the
  Sentinel-2 ground around it; the step shows at the coverage's edge. At the airbases Sentinel-2 is toned to the
  photo around (§4, 2026-11-14), but stays softer than the 2 m photo: 10 m pixels.
- **Heights at 64 m**: §3.

## 11. Inland water

`iaf-sim airbases` writes the sim's `terraintype.dat` ([data-formats.md](data-formats.md) §12). Besides the sea and
the runways it flags inland water (0x2) on its 64 m grid: OpenStreetMap's standing water[^osm], cut from the extracts
the road layer reads (Israel and Palestine, Lebanon, Syria, Jordan, Egypt; [scenery.md](scenery.md) §1). A body is
kept when it is:

- a lake, reservoir, pond, lagoon or salt pond: a `natural=water`, `landuse=reservoir` or `landuse=salt_pond` polygon
  whose `water` tag names standing water (a river's, stream's or canal's polygon is its bed, and stays land);
- there all year: not tagged `intermittent` or `seasonal` (the desert's salt pans, dry in the satellite's pictures,
  such as the 148 km² sabkha east of Ma'an);
- 10 ha or more (`WATER_MIN_M2`, about 24 grid cells; inferred: a smaller body is a cell or two).

Its islands (inner rings) stay land, and the sea's flag wins where both are. The polygons are also saved beside the
theatre (`water.json`): the scenery keeps its trees and buildings off them ([scenery.md](scenery.md) §4).

Measured 2026-11-03: 316 bodies, 1,144 km²; the cut takes about 40 s of the step's 47 s.

The flight model takes both waters as water (`SURFACE_WATER` 0x6), and the water shader (Preferences "Water",
docs/rendering.md §1.3) draws waves on the photo's blue-green pixels inside them. The heights are the DEM's: GLO-30
edits each lake to one flat surface, and the step logs that surface's median for the lakes over 50 km²:

| Water body | Area (OSM) | Surface in the DEM | Published level |
|---|---|---|---|
| The Dead Sea (northern basin) | 602 km² | −427.0 m | −427.8 m in January 2013[^ds2013]; −439.78 m in 2025, falling more than 1 m a year[^ds2025] |
| The Sea of Galilee | 168 km² | −214.5 m | between −215 and −209 m with the rain; the lower red line −213.2 m, the record low −214.87 m (November 2001)[^kin] |
| The Dead Sea Works' evaporation pans (Israel) | 59 and 76 km² | −390 m, −391 m | open |
| The Arab Potash Company's evaporation pans (Jordan) | 101 km² | −395 m | open |

The DEM's surfaces are those of its radar passes (2011–2015, inferred from the levels: the Dead Sea's −427 m matches
early 2013). The Dead Sea has fallen about 13 m since, so the theatre's lake lies 13 m above today's; its shore is the
OSM polygon of 2026, smaller than the DEM's flat surface, so the exposed seabed between them is land at −427 m
(open: lowering the lake to today's level).

## 12. The coastline

OpenStreetMap's coastline (`natural=coastline`)[^osm] is the sea's one boundary near the shore (2026-11-08,
`crates/iaf-tools/src/sim_coast.rs`). Its ways keep the land on their left and the water on their right (the OSM
rule); within 300 m of them (`COAST_REACH_M`) that side decides, farther out the DEM's 0 m cells joined to the edge
do (`sea_cells`):

- **The colour**: with the Survey, the sea is Sentinel-2's from the beach out. The 2 m photo gives way to it on the
  coastline's water side, and beyond the coastline's reach wherever the 8 m Sentinel-2 nodes show open water joined
  to that side (`ShoreSea`: `imagery::is_photo_water`, a fill from the coastline's water cells, so an inland pond
  keeps the photo). Near the coast the photo's near-white pixels (all bands 235 or more: the sheets' white no-data
  with its JPEG noise) are left out too. The Survey units the coastline comes near have their own marks
  (`survey_2m_sea`), so they run again once; the theatre's `built_from` holds the extracts' hashes and the rule
  ("shore": 2).
  - Before the coastline (a Mac run, 2026-11-08), the sheets' white border showed as white patches off Tel Aviv and
    Ashdod. With the coastline alone, the photo still covered the sea beyond its 300 m reach: its levelled sea is a
    lighter grey-blue than Sentinel-2's and ends at the sheets' straight edges, so offshore two blues met in steps.
  - Measured on this machine's theatre (2026-11-08): it was built on 2026-11-03, before the coastline, so its
    `.work` had no shore marks. The white four-sided patch off Herzliya in the Tel Aviv picture (node L1 78/100–101,
    about 668.4–668.8 km E) was the sheets' no-data, 255 in every band after the levels; Sentinel-2's node there is
    clean sea. The light blocks offshore were the photo's sea. Both are gone after the rule above.
  - Tried and dropped (2026-11-08): the sea beyond the reach from Sentinel-2's own bands (near-infrared below green)
    warped per unit from the composite's tiles. It worked the same, but it reads the tiles again, and a theatre whose
    tile cache was cleared then downloads (or streams) 9.4 GB. The 8 m nodes the run wrote already hold the same
    water.
- **The surface flags**: `terraintype.dat`'s sea follows the coastline to 16 m (`COAST_LEAF_M`) within its reach; the
  flight model's water test and the water shader's mask (96 m texels, docs/rendering.md §1.3) read it.

The shore south of Tel Aviv from 800 m (2026-11-08; [scenery.md](scenery.md) §7), before and after: the teal near
the beach met the old navy fill in a straight-edged step; after, the sea is Sentinel-2's out to the fill of its tone.

| Before | After |
|---|---|
| ![The shore before: two blues in a step](pictures/scenery/shore_before.webp) | ![The shore after: one sea](pictures/scenery/shore.webp) |

The extracts are the ones the inland water is cut from (§11), downloaded by `iaf-sim terrain` (with the Survey) when
missing. The airbases' step needs only the coastline and the lakes, so the game carries them, cut from the same extracts:
`crates/iaf-tools/data/ground/osm_israel.zip` (0.57 MB, ODbL 1.0, with its credit inside). `iaf-sim airbases` reads that
cut when an extract is not on the disk, and the extracts when all are there; both give the same files, byte for byte.
The bases themselves (`modern-iaf/data/airbases`) are compiled by the step on the player's computer, so a change to one
takes effect with the next update of the game.

Make the cut again after a new pin of an extract, a new box or a change of the filters (the test
`sim_coast::tests::the_shipped_cut_is_current` fails then), on a computer with the extracts and GDAL:

```sh
iaf-ground cut <assets> crates/iaf-tools/data/ground/osm_israel.zip
```

Where an extract has no coastline (Saudi Arabia's shore of the Gulf of Aqaba is in
none of them) the DEM decides.

Check: `cargo test -p iaf-tools --lib sim_coast` (the sides, a corner, the reach) and `sim_terrain::tests::
the_shore_follows_the_coastline` (data: 50 points along the coastline from Tel Aviv to Ashdod, 20 m seaward sea and no
near-white pixel, 20 m landward land, 1 km seaward the 2 m colour equal to the 8 m Sentinel-2 node's where that shows
water, at 25 points or more; skipped on a theatre built before the coastline).

## 13. The ground close up

The shared Terrain close up (docs/rendering.md §1.1, on in the sim's profile) adds a grain and normal detail near the
camera, and colour patches: about 40 m and 9 m, toward a deeper, more saturated version of the ground's colour or a
paler one. The sim draws all three as the original game does (the shader global `terrain_patches` is 1 in both
projects' `project.godot`, §15).

Measured 2026-11-08 at Ein Bokek, 300 m behind the jet over the Dead Sea shore (the same pose as [scenery.md](scenery.md)
§7): the coarse orange speckle on the pale marl near the camera went away with the close up off, and with the patches
off alone; with the grain off alone it stayed. The deeper colour (c² / luminance) of a pale beige is orange, and the
2 m photo needs no made-up patches. The original game's picture at the same settings is unchanged, pixel for pixel.

The sim draws the patches as the original game does (§15). Tried and dropped (2026-11-09 to 2026-11-13): the patches
in tone only (the global `terrain_patch_hue` 0, so a patch was the ground's own colour × 0.7 or × 1.2, never a deeper
hue, at 0.4 of the original's strength). With the colour grading
the pale marl no longer sits in the tone mapper's shoulder, so full-strength patches read as a brown mottle at Ein
Bokek from 300 m (measured 2026-11-09: 32 px luminance spread 16.3 at 1, 15.1 at 0.4).

### 13.1 The land cover

The ground textures (docs/rendering.md §1.4) pick a material per pixel: grass, sand, gravel, soil, rock, and in an
airbase asphalt and concrete. The sim's sources were checked for land-cover classes on 2026-11-09:

- `terraintype.dat` and `IafSurface`: only water (0x2, 0x4, island 0x8) and runways (0x10). No land cover.
- ESA WorldCover: setup reads the Sentinel-2 RGBNIR composite, not the class map (its tiles in
  `assets/source/imagery/sentinel2`, §1.1). The theatre's tiles keep red,
  green and blue only, so the near-infrared band (an NDVI) is not there at run time either. The class map would be a
  new download (open).

So the land cover is a proxy: the photo's colour, compared in ≈ sRGB. Green is grass, pale is sand, saturated brown
is soil, the rest gravel, and the terrain's slope over ≈ 30° is rock. Since 2026-11-09 that choice also holds
farther out, with the same material at 8 times its size, so a field reads as grass to a few hundred metres. The
upgrade path is OpenStreetMap's land use (farmland, orchard, forest, scrub, residential) from the extract setup
already downloads, rasterised beside the water flags (open).

## 14. The sky and the horizon haze

Since 2026-11-13 the sim flies the Atmospheric sky, as the original game at its best (§15). From 2026-11-09 to then its
profile flew the shared Sky row's Levant value (docs/rendering.md §1.2 "Sky Levant", the look study's proposal 4): the Atmospheric sky with a deeper blue up high, a warm haze band low on the horizon, and the
far land's haze warm brown-grey in place of a cool blue-white. The original game keeps its own Sky row's default.

Measured at the look study's Shoham pose (`--at 672750 3537452 240 100 0 --freeze`, heading 100°, the sim's defaults,
`tests/godot/_imagery_shot.gd` with `SHOT_SCENERY=on`, 1920 × 994). Each value is the mean sRGB of a box: up high is
500 × 30 px at the frame's top (about 28° above the horizon), above the horizon is 500 × 12 px just above it, and the
haze band is 500 × 12 px over the far hills just below it. The reference (the study's Epic Fury picture, 1920 × 1089,
mostly cloudy up high) is sampled in a blue gap at its top left, and in 300 px boxes above and below its horizon.

| Hour | Up high, before → after | Above the horizon, before → after | Haze band, before → after |
|---|---|---|---|
| 07:00 | 182, 201, 218 → 154, 169, 196 | 180, 199, 215 → 193, 191, 199 | 142, 158, 185 → 139, 130, 127 |
| 12:00 | 158, 192, 224 → 143, 164, 203 | 163, 195, 224 → 186, 190, 208 | 160, 168, 187 → 169, 157, 145 |
| 16:58 | 169, 200, 227 → 148, 172, 208 | 177, 206, 228 → 188, 195, 213 | 155, 165, 187 → 159, 147, 138 |
| Reference, 16:58 | 118, 127, 142 | 186, 190, 197 | 116, 112, 101 |

The haze band turned from blue (blue 185–187) to warm grey (red above blue), and the sky above the horizon from blue
to a pale, warm grey close to the reference's. The sky up high is deeper (blue over red 1.4 in place of 1.2–1.3).
The reference's haze band is darker and browner: its ground is darker, and its sky is overcast up high (open: a
darker haze would need the ground's colours too).

| Hour | Before | After |
|---|---|---|
| 07:00 | ![07:00 before](pictures/sky/shoham_0700_before.jpg) | ![07:00 after](pictures/sky/shoham_0700_after.jpg) |
| 12:00 | ![12:00 before](pictures/sky/shoham_1200_before.jpg) | ![12:00 after](pictures/sky/shoham_1200_after.jpg) |
| 16:58 | ![16:58 before](pictures/sky/shoham_1658_before.jpg) | ![16:58 after](pictures/sky/shoham_1658_after.jpg) |


## 15. The ground as the original game's (2026-11-13)

Since 2026-11-13 the sim renders its ground on the original game's path with the original game's values, as its
player flies it at its best (Imagery Survey 2 m modern, Sky Atmospheric, Colour grading Original, Terrain close up,
Water). The user, that day, comparing the two: "the ground (terrain itself) in reborn look so much better, just copy
what it does … it all should be shared between." What changed in the sim:

- **The shader globals are one set**: the same values in both projects' `project.godot`; the sim's own
  (`terrain_grade_tint`, `terrain_photo_detail`, `terrain_patch_hue`, `terrain_patches` 0.4) are gone, and the
  globals and shader code that only they used with them.
- **Sky Atmospheric and Colour grading Original** in the sim's profile (`sim_settings.gd` PROFILE), the original
  game's values. Sky Levant and Natural stay the original game's own Preferences choices.
- **Kept**: the A20 towns and roads (the roofs' and walls' colours, the roads to 5.5 km); the ground textures
  (ambientCG) and the Detailed airbases.
- **The data** (the same day, the second step): the 2 m photo levelled per sheet alone, the same pixel as the
  original game's Survey 2 m modern layer, its 4 m and 8 m levels built from it (§3, §4), and its grey hills warmed as
  that layer's (`terrain_warm`, `Settings.own_survey_photo`). Until then it was matched to Sentinel-2, brighter and
  flatter (the "after" column below; the pictures after the data in §15.2).

Same place, hour (11:00), camera and settings, scenery off (pictures: `_imagery_shot.gd` on the Mac, 1920 × 1080):

| | The original game | The sim before | The sim after |
|---|---|---|---|
| The Judean hills by Jerusalem | ![original](pictures/ground/g13_jlm_original.webp) | ![before](pictures/ground/g13_jlm_before.webp) | ![after](pictures/ground/g13_jlm_after.webp) |
| The Negev south-west of Ramon | ![original](pictures/ground/g13_ramon_original.webp) | ![before](pictures/ground/g13_ramon_before.webp) | ![after](pictures/ground/g13_ramon_after.webp) |

Mean sRGB of the frames' lower 45 % (the original game / the sim before / the sim after): Ramon 115 / 116 / 114,
167 / 134 / 73, 201 / 186 / 168; the fields 131 / 115 / 114, 124 / 83 / 30, 158 / 126 / 99; Tel Aviv 131 / 137 / 151,
110 / 100 / 86, 159 / 153 / 147; Jerusalem 135 / 130 / 121, 132 / 112 / 68, 170 / 160 / 146. The original game's
pictures are the same before and after, pixel for pixel. Frame cost: none (the sim's shader does less: no detail
gain's two samples, no tint).

### 15.1 Tried and dropped: the ground against a photo (A17, 2026-11-11 to 2026-11-13)

Dropped on 2026-11-13 by the user's verdict above: the gold tint and the detail gain turned the Judean hills into a
harsh, noisy gold with a black speckle (the "before" column; the Mac's maximum-settings showcase of that day showed
the same), nothing like the original game's photo. The Levant sky (A16, "the haze stays") went with it. What A17 was:

The reference is a photo of Makhtesh Ramon from the air in the late afternoon: "Israel-2013-Aerial 00-Negev-Makhtesh
Ramon" by Godot13[^ramon-photo]. It is a comparison only; no pixel of it is in the game. Against it the sim's ground
was salmon-grey where the photo's is golden, and flat in its local contrast. The look study (look batch 1) proposed
three causes; the user approved the first two. The third, the haze, stays as it is (A16).

What the sim's profile did (each project's own shader globals in `project.godot`):

- **Golden sunlight on the ground**: with Colour grading Natural, the land's albedo is multiplied by
  `terrain_grade_tint` after the grade's knee (docs/rendering.md §1.9): 0.86 / 0.78 / 0.43 in the sim, white in the
  original game. The sea, inland water and the Detailed airbases' pavement (its white paint stays white) keep their
  own colour. The tint is the same at every hour (open: a tint that follows the sun's height). The study's proposal was the sun's colour
  1.0 / 0.86 / 0.58; a tint on the albedo reaches the same target without turning the jets and the buildings gold.
  The value was fitted at the Ramon view to the photo's ground (the auto-exposure takes back part of any darkening).
- **The photo's detail ×4.5** (`terrain_photo_detail`, was 2.5).
- **Grey towns** (2026-11-13, A20, [scenery.md](scenery.md) §7): the tint leaves built-up ground grey, the tint's
  brightness without its colour. Built-up is the photo's own grey: its chroma (≈ sRGB) under 0.11–0.16 at the ≈ 32 m
  mean and 0.15–0.20 at the pixel (Tel Aviv's centre averages 0.10, open land 0.16–0.33). The streets of Tel Aviv: 158
  / 140 / 96 before, 163 / 150 / 128 after (164 / 153 / 136 without the tint); open land keeps the gold.

The poses: `look_shot.gd` (the study's tool, the chase camera at the hidden jet), 1920 × 1080:

- Ramon: `--at 674117 3387642 1300 75 0 --freeze`, 37° across, 6° down, 16:30.
- Tel Aviv: `--at 667500 3548000 500 15 0 --freeze`, 70° across, 15° down, 11:00.
- The Jezreel fields: `--at 712043 3611416 160 20 0 --freeze`, 70° across, 10° down, 11:00.

Measured on the frame's lower 45 % (mean sRGB), and as the study measured the spread: the standard deviation of the
HSL lightness over rows 267–486 (the far ground at Ramon). The photo's: ground 149 / 118 / 63, spread 23.4.

| View | Ground before → after | Spread before → after |
|---|---|---|
| Ramon | 160 / 134 / 105 → 150 / 118 / 66 | 13.9 → 18.4 |
| Tel Aviv | 158 / 148 / 132 → 156 / 145 / 125 | 43.6 → 46.7 |
| The fields | 130 / 94 / 60 → 122 / 81 / 27 | 28.5 → 32.9 |

At Tel Aviv and over the fields that band holds the horizon, the sea and the buildings, so its spread is above the
desert photo's before the change. The noise check there is on the ground alone:

- The fields, the frame's lower 45 %: 18.4 → 18.5, within 23.4 (at 100 m the detail gain fades out under 700 m, so
  the close ground is unchanged).
- Tel Aviv with Scenery off, the land right of the coast (60 % × 45 % of the frame from 768, 594): 64.6 → 65.6
  (+1.5 %). The city's photo is that contrasty itself (streets, roofs, shadows); the change adds little.
- The fine grain (the luminance minus its 2 px blur, the lower 45 %): Ramon 10.6 → 14.7 (the photo 11.6), Tel Aviv
  17.3 → 18.2, the fields 9.8 → 9.7.

Checked at full size: no speckle; the fields read a deeper gold-brown, Tel Aviv's open ground and streets a warmer
sand.

Cost on this laptop's Intel Iris Xe, the GPU time over 120 frames, three before / after pairs switched in place in
one run (the median): Ramon 28.56 → 28.50 ms, Tel Aviv 34.38 → 34.29 ms, the fields 20.76 → 20.78 ms. Both are free:
the tint is one multiply, and the detail gain is the same code with another factor. Video memory: 0 MB.

| | Before | After |
|---|---|---|
| Ramon | ![Ramon before](pictures/ground/a17_ramon_before.webp) | ![Ramon after](pictures/ground/a17_ramon_after.webp) |
| Tel Aviv | ![Tel Aviv before](pictures/ground/a17_telaviv_before.webp) | ![Tel Aviv after](pictures/ground/a17_telaviv_after.webp) |
| The fields | ![Fields before](pictures/ground/a17_fields_before.webp) | ![Fields after](pictures/ground/a17_fields_after.webp) |

### 15.2 The data (2026-11-13)

After the theatre's rebuild with the photo levelled as the original game's (§4; 1 h 40 min on this laptop, in place,
no download), the same views on this laptop (1920 × 994), the original game's beside the sim's:

| | The original game | The sim |
|---|---|---|
| The Judean hills | ![original](pictures/ground/g13_jlm_original_laptop.webp) | ![sim](pictures/ground/g13_jlm_data.webp) |
| The Negev south-west of Ramon | ![original](pictures/ground/g13_ramon_original_laptop.webp) | ![sim](pictures/ground/g13_ramon_data.webp) |

Mean sRGB of the frames' lower 45 % (the original game / the sim): Ramon 100 / 100 / 99, 112 / 114 / 112; the fields
113 / 98 / 98, 119 / 104 / 103; Tel Aviv 118 / 123 / 135, 108 / 109 / 117 (the sim's dark A20 roads and its
Sentinel-2 sea); the Judean hills 118 / 113 / 103, 132 / 128 / 120. The sim's frame rate at the same poses: 39–72 fps
(the laptop's GPU shared with other jobs; the shader does less than before, §15).

## 16. Graded airbases

GLO-30 is a surface model with metre-scale noise, so the runways' raw heights were not a runway: along Nevatim's
runways the slope went from −2.2 % to +2.0 %, and a crest threw a jet off its wheels at 118 and 161 kt
([flight-model.md](flight-model.md) "Hops on Nevatim's runway"). The heights step grades the five bases in the 64 m
grid before it writes the height nodes (`grade_base` in `crates/iaf-tools/src/sim_terrain.rs`), so every level, the
flight's `height_at`, `IafHeights` and the airbases' heights read the graded ground:

- **The runways**: one quadratic surface per base, fitted by least squares to the DEM at the grid points within a
  texel of a runway. One surface for all of a base's runways, so crossing runways meet; its curvature is at most
  5 × 10⁻⁶ /m at the five bases, a sixth of the most a runway may have (inferred from the FAA's vertical curves[^faa]).
- **Taxiways, aprons and shelters' pads**: the DEM smoothed (a box blur of 4 grid points, twice: σ ≈ 230 m), blending
  into the runway surface from 100 m to 400 m off a runway's edge.
- **The shoulder**: every grid point within 96 m of the pavement takes the graded surface (a texel's diagonal is
  91 m, so every texel touching the pavement is graded whole), fading back to the DEM at 320 m.

The cut or fill is at most 3.2 m on a runway, 10.4 m on a taxiway (Nevatim's shelters, which the surface model holds
as mounds) and 13.3 m in Ramon's shoulders (the crater's slopes).

Check (`grading_smooths_the_runways` on a synthetic base; `modern-iaf/tests/test_runway_grade.gd` on the built
theatre): along each runway's centreline and edges, every 4 m, the height's second difference over a 64 m texel stays
within 0.24 m: a 1 % grade change over 305 m of vertical curve (0.134 m over 64 m)[^faa] plus the nodes' 0.1 m step.
Across the width (edge, centre, edge) it stays within a 1.5 % crown's (0.015 per metre of width). Before the grading:
0.31–1.08 m along and up to 0.025 per metre across; after: 0.08–0.14 m and at most 0.001. The scripted take-off of
all three jets (`test_mvp.gd`) keeps its wheels on the runway until the rotation and leaves it once.

`grade.txt` beside `meta.json` holds the grading's version and a hash of the pavement and shelters it reads. A theatre built before it rebuilds only the 12 height nodes
around the bases (about 20 s, no colour, no download) and keeps its `meta.json`, so the scenery stays up to date: its
cells read no ground height (the game sets them on the ground as it loads them).

## 17. The time of day (2026-11-19)

The sim lights its world by the sun's real place over the camera and its own sky colours by the sun's height; the
1998 game keeps its colour table (docs/rendering.md §4). `Settings.real_sun()` switches it on; the rules are in Rust
(`crates/iaf-avionics/src/sky.rs`, `IafSky`), the scene's use in `shared/terrain/time_of_day.gd`.

- **The place**: the camera's latitude and longitude each frame (`TimeOfDay.place_at`, from the world's UTM 36N
  point), so over Tehran the sun rises about 66 minutes before it does over Israel's middle on the same clock. The
  sun's, the moon's and the stars' azimuths are turned into the world's grid by the meridian convergence there
  (`frame::convergence`, §18.3), so the shadows fall true over Iran too. Before the flight places it (the front end),
  the place is 31.5° N, 34.9° E.
- **The sun**: NOAA's general solar position equations[^noaa] on Israel Standard Time (UTC+2), on the March equinox
  (day 79). The times below are over Israel's middle. A mission has an hour (its `time`) and no date, so every mission flies that day: the sun
  rises about 05:45, stands 58° up in the south at about 11:48 and sets about 17:48. A Scramble flies on its own date
  (this year's, set or drawn: front-end.md §2.1) with Israel's clock of that day, summer time included: on 21 December
  the sun rises about 06:40 and sets about 16:35 (UTC+2), on 21 June about 05:40 and 19:45 (UTC+3), so 0630 is dark in
  December and day in June. The date moves the sun (its path, the day's length, so when night falls) and the moon
  (§17.1); the air (ISA, 15 °C at sea level), the haze, the clouds and the rain (Preferences) are the same in every
  season.
- **Day** (the sun above the horizon): the Atmospheric sky, as before. The sun's light follows its height: white
  above 30°, warmer below (255, 228, 195 at 15°; 255, 185, 135 at 5°; 255, 135, 75 on the horizon; inferred from
  sunset photographs). Shadows above 5°.
- **Night** (the sun below the horizon): the gradient sky in our own colours by the sun's height (`OWN_ROWS`:
  the sky's top and the horizon toward the sun, across and away; inferred from twilight photographs): an orange
  glow toward the set sun and a blue-violet sky away from it just after sunset, deep blue at −6°, near black below
  −18°. The fog takes the horizon's colour, so the far land darkens with the sky. The Detailed night lights come on
  (the moon's light, the stars, the airbases' and the towns' lights), and the cockpit's night starts by the same
  rule. The Atmospheric sky's own twilight turned the whole sky one flat brown below the horizon, so the gradient
  sky takes over at sunset.

Frame time (1600 × 900, all settings on: TAA, Upscaling Quality, Clouds Volumetric, shadows; the Iris Xe laptop,
`modern-iaf/tests/_night_sky_shot.gd`, 1,500 m over the Negev looking north to Be'er Sheva). The change adds no
draw: night costs what the night lights already cost.

| Hour | Cockpit, before → after | Outside, before → after |
|---|---|---|
| 12:00 | 30.5 → 29.8 ms | 20.5 → 19.9 ms |
| 17:30 | 29.1 → 29.4 ms | 19.7 → 18.8 ms |
| 18:00 | 43.2 → 34.4 ms | 19.8 → 20.2 ms |
| 22:00 | 37.3 → 34.7 ms | 21.7 → 20.3 ms |

| Hour | Before | After |
|---|---|---|
| 12:00 | ![12:00 before](pictures/night/h12_before.jpg) | ![12:00 after](pictures/night/h12_after.jpg) |
| 17:30 | ![17:30 before](pictures/night/h175_before.jpg) | ![17:30 after](pictures/night/h175_after.jpg) |
| 18:00 | ![18:00 before](pictures/night/h18_before.jpg) | ![18:00 after](pictures/night/h18_after.jpg) |
| 22:00 | ![22:00 before](pictures/night/h22_before.jpg) | ![22:00 after](pictures/night/h22_after.jpg) |

Check: `modern-iaf/tests/test_real_sun.gd` (sunrise and sunset, the sun's place at noon, night and day, the colours).

### 17.1 The moon, the stars and the night's light (2026-11-25)

The night is as dark as the moon makes it: a moonless night is near black with only the lights and the stars, a
full moon high up gives a dim grey light. The user's words, 25 November 2026: "night should be much
darker [...] real dark based on the moon phase based on date". The code is in `shared/terrain/time_of_day.gd`
(`real_moon_at`, `scene_light`), `shared/terrain/night_lights.gd` (`sky_at`) and `shared/terrain/terrain_view.gd`
(`_real_night`).

- **The date**: a Scramble's own date; a mission without a date (training and the others) has today's moon, on the
  sun of the equinox day (§17).
- **The moon**: its place by the Astronomical Almanac's low-precision formulas (about 0.3°)[^aa-moon], seen from the
  ground (its parallax, up to 1°, counted), at the flight's date, hour and place; the sun's place for its lit side by
  the Almanac's low-precision sun; the sidereal time by the USNO's formula[^usno-gmst]. It is drawn at its place,
  lit on the side toward the sun by its phase (a crescent, a half, a full disc; a new moon shows nothing).
- **The light** (lux on level ground, clear sky)[^lux]: the moon's 0.3 lux at the zenith when full, fainter by its phase
  (a half moon about a tenth of the full) and lower in the sky by the air it shines through (Krisciunas and
  Schaefer's phase and extinction terms[^ks91]); the stars and the airglow 0.002 lux; the twilight by the sun's
  height: 400 lux at sunset, 3.4 lux at the end of civil twilight (6° down), falling to 0.0007 lux at the end of
  astronomical twilight (18° down; ours, inferred) and none after; the sun by day 400 + 100,000 · sin(height). This
  one value (`scene_lux`) drives the night's look and the night-vision goggles' noise.
- **What the eye sees**: the scene's light level is (lux / 0.3)^0.4, 1 under a full moon at the zenith (inferred: an
  eye adapted to the dark sees a wide range of light as a narrower one). The ambient light is 0.12 × the level (at
  most the sunset's), the moon's own light comes from its place by its own level. It casts no shadows
  (tried and dropped, below). So the ambient light under a full moon at the zenith is about a quarter of the
  old fixed night's, and on a moonless night about 3 %. The Volumetric clouds' night light follows the same level: grey under a full moon,
  near black on a moonless night, so a clear night's thin cloud no longer veils the stars.
- **Civil twilight** (the sun 0° to 6° down): the glow over the sunset lights what faces it, warm, from 50° up on the
  sun's side (`TWILIGHT_GLOW`; a wide source drawn as one light), fading out with the twilight; its shadows are soft
  in depth (`TWILIGHT_SHADOW`) and end about 3° down. With the sun up but under 8° the same light comes in as ambient
  light (`LOW_SUN_DEG`), so the ground dims evenly through sunset. Opposite the sun the horizon is pink-lilac, the Belt of Venus
  (`OWN_ROWS`). The values are inferred from twilight photographs.
- **The stars**: the 5,080 stars of the Yale Bright Star Catalogue to magnitude 6.0[^bsc5] (`shared/terrain/
  stars_bsc5.json`, made by `tools/stars/bsc5_stars.py`; docs/credits.md), at their real places turned with the
  sidereal time, their brightness and size by magnitude (full to magnitude 2, then 10^(−0.2 a magnitude); inferred) and their colour by the B−V
  index. They come out through nautical twilight (the sun 4° to 12° down) and fade under a bright moon. Clouds hide
  them by the light the clouds let through.
- **What stays**: the towns', airbases' and jets' lights; the cockpit's own lighting, the HUD and the displays (their
  own light, not the scene's). The 1998 game keeps its fixed moon and random stars.
- **The goggles** (docs/rendering.md §8): their gain still aims the tubes' picture at one level, so it stays bright
  while the scene is dark; their grain follows `scene_lux`: little under a full moon, heavy on a moonless night.

The pictures (the chase view, 1600 × 900, `modern-iaf/tests/_night_sky_shot.gd` with `SHOT_DATE`; before: main at
e7357c83b, the fixed moon). After: a moonless night over the Negev (12 August 2026, 23:00), the full moon high over
Tel Aviv (24 November, 00:00; the moon behind the camera), a crescent after sunset over the coast (12 November,
17:15; its glint on the sea), a half moon over Jerusalem (17 November, 19:00).

| Night | Before | After |
|---|---|---|
| Moonless | ![before](pictures/night/moonless_before.jpg) | ![after](pictures/night/moonless_after.jpg) |
| Full moon | ![before](pictures/night/full_before.jpg) | ![after](pictures/night/full_after.jpg) |
| Dusk | ![before](pictures/night/dusk_before.jpg) | ![after](pictures/night/dusk_after.jpg) |
| Half moon | | ![after](pictures/night/half_after.jpg) |

Frame time (the root viewport's GPU time, the same views, this Iris Xe laptop, other jobs' renders between them): the
moonless Negev 17.6 → 16.6 ms outside, 18.7 → 17.2 ms in the cockpit: the moon, the stars and the light are a few
GDScript lines once a sim second and one point sprite, no measurable cost.

Tried and dropped (25 Nov 2026): the moon's shadows above 0.03 lux (a gibbous moon high up), as the brief asked ("a
full moon high gives dim grey light with moon shadows"). Over Tel Aviv under the full moon they cost +2.8 ms in the
sun's four cascades to 2.5 km (32.8 → 35.6 ms outside, 30.1 → 32.9 ms in the cockpit), and still +3 ms in two
cascades to 300 m (outside 30.7 / 31.5 → 34.3 / 34.5 ms, cockpit 28.2 / 26.6 → 30.9 / 30.4 ms, two runs each): the
night's budget is 0.3 ms, and in the dim light the shadows barely show. So the night has none.

Check: `modern-iaf/tests/test_night_moon.gd` (a full moon at the 3 March 2026 lunar eclipse, a new moon at the
12 August 2026 solar eclipse, the full moon of 24 November high in the south at midnight, the light values).

## 18. The Epic Fury map (2026-12-06)

The ground east of the theatre along the Epic Fury route: Jordan, Iraq and Iran, built by `iaf-sim terrain-iran`
(`crates/iaf-tools/src/sim_terrain/iran.rs`) into `converted/terrain/iran`, a second tree beside the theatre in the
same UTM 36N frame (the campaign plan's option E, chosen by the user on 5 and 6 December 2026: "Yes, bring full cost
for all options", then "yes" to its download list). The theatre (`israel`) is not built again and not changed. The
game draws both trees, so a sortie flies from the take-off at home to Iran and back over ground all the way.

### 18.1 The areas

The area is a list of 1° cells (`CELLS`), each at one of two levels of detail, by the cells' south-west corners
(T = full detail, m = the middle, w = the rest of Iran, both coarse; I = the theatre, not built):

```text
      33 34 35 36 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52  °E
38°N   .  .  .  .  .  .  .  .  .  .  .  w  T  T  w  w  w  w  w  w
37°N   .  .  .  .  .  .  .  .  .  .  .  w  T  T  w  w  w  w  w  w
36°N   .  .  .  .  .  .  .  .  .  .  .  w  w  w  w  w  w  w  w  w
35°N   .  .  .  m  m  m  m  m  m  m  m  w  w  w  w  w  w  T  T  w
34°N   I  I  I  m  m  m  m  m  m  m  m  w  w  T  T  T  T  T  T  w
33°N   I  I  I  m  m  m  m  m  m  m  m  w  w  T  T  T  T  T  T  w
32°N   I  I  I  m  m  m  m  m  m  m  m  w  w  w  w  w  w  T  T  w
31°N   I  I  I  m  m  m  m  m  m  m  m  w  w  w  w  w  w  w  w  w
30°N   I  I  I  m  m  m  m  m  m  m  m  .  .  .  .  .  .  .  .  .
```

- **T, the target areas (20 cells):** Tabriz (45–47° E × 37–39° N); the west, Kermanshah, Hamadan, Khorramabad and
  Arak (46–50° E × 33–35° N); Tehran, Qom and Fordow, Natanz, Kashan and Isfahan (50–52° E × 32–36° N).
- **m, the middle (48 cells):** Jordan, Syria's south and Iraq's west, 36–44° E × 30–36° N. The 36° E column is built
  where it lies outside the theatre (the theatre ends at 36.7–36.8° E), so there is no gap.
- **w, the rest of Iran's box (52 cells).**

| | colour | heights |
|---|---|---|
| T | 32 m (level 5) from WorldCover's 20 m overview | the whole GLO-30 tiles, averaged to the 64 m grid |
| m, w | 64 m (level 6) from WorldCover's 40 m overview | GLO-30's 60 m overview, bilinear to the 64 m grid |
| where GLO-30 has no tile | | GLO-90 (90 m), bilinear |

The tree's box is 723,968–2,493,440 E × 3,307,520–4,552,704 N (`iran::BOX`). Its nodes are level 6 (65.5 km) and finer:
the tree's root level is 6, and only the level-6 nodes that touch a listed cell are built (326 nodes, 76 of them
with level-5 nodes at full detail, 248 level-5 nodes). A node is built whole: where it reaches past the listed cells
(into Turkey, Armenia, Saudi Arabia) its sources are read there too, at the coarse level, so the map's edge has no
sea-coloured wedges. A node touching a T cell is at full detail.

The box puts the theatre's east edge (855,040 E) and north edge (3,766,272 N) on level-6 node edges, and its 64 m
height grid on the theatre's. So a node of the tree lies either inside the theatre (not built) or outside it, the
two trees' heights meet on the same grid points at the seam, and both trees have their skirts there, as two nodes of
one tree do.

### 18.2 The sources

Every source is one the theatre already credits (§5), read from `assets/source/` by file name first, fetched only
when missing:

| what | where | name |
|---|---|---|
| WorldCover windows | `assets/source/imagery/sentinel2/` | `ESA_WorldCover_10m_2021_v200_<tile>_S2RGBNIR_iran20m.tif` (20 m) and `_iran40m.tif` (40 m), each with an `.ok` mark naming its window: per tile the window of the nodes over it, cut from the tile's overview by range reads (`gdal_translate -oo OVERVIEW_LEVEL`); no tile is downloaded whole. A tile under full-detail nodes is read at 20 m there and at 40 m elsewhere only where the 20 m window does not cover it |
| GLO-30, full detail | `assets/source/dem/` | the theatre's names (`Copernicus_DSM_COG_10_N34_00_E046_00_DEM.tif`) |
| GLO-30, coarse | `assets/source/dem/` | `…_DEM_60m.tif`: the tile's first overview (60 m), by range reads |
| GLO-90 | `assets/source/dem/` | `Copernicus_DSM_COG_30_N38_00_E046_00_DEM.tif`, from the public bucket `copernicus-dem-90m` |
| OpenStreetMap | `assets/source/roads/` | Geofabrik's `iran-260101.osm.pbf` and `iraq-260101.osm.pbf`, pinned by their SHA-256 as the theatre's extracts |

**The GLO-90 fallback.** The public GLO-30 bucket[^dem-aws] has no tile for parts of Armenia and Azerbaijan (its
listing, and a 404 for each on 6 December 2026), so none for north-west Iran by them (N38 E045, E046, E048, E049,
Tabriz among them) and the cells north of them the map's nodes reach into (N39 E044–E049). Where GLO-30 answers 404, a `.none` mark beside GLO-30's name records it and the cell takes GLO-90; a
cell is open sea at 0 m only when GLO-90 answers 404 too (its own `.none`). No cell of the map is open sea: the
Caspian's tiles exist in GLO-30. The theatre's own rule (§4: a missing GLO-30 tile is open sea) is unchanged; its
cells are all in GLO-30.

**The roads** of the target areas (`ROAD_AREAS`: Tabriz, the west, Tehran to Isfahan) are cut from both extracts
into `roads/<area>/`, a road layer each in the theatre's road frame (the blocks of `israel/roads`), drawn by Roads
Detailed beside the theatre's (`IafRoads.add_dir`). A block on the edge of two areas is in both layers, each with its
part of the roads; the game merges the parts when it reads the block. An area's blocks end at its edge (`roads::clip`
keeps a way's points inside the box). The main roads (motorway to secondary) are one layer of their own,
`roads/main/main.bin` (`iran::MAIN_ROADS`), cut from both extracts over 45–52° E × 32–39° N: the three areas and the
ground between them, so a way crossing an area's edge (the west and Tehran meet at 50° E) is whole, and Tabriz is
joined to the west. It is merged into the theatre's main roads when the game opens the road layer (`ground_roads.gd`
`open()`), so the convoys' routes and the road queries up to secondary find them, with Roads Detailed off too
([../../docs/scenery.md](../../docs/scenery.md) §6.3). It has its own stamp (`main_roads_stamp`): a tree built before it
gets only this layer, from the extracts in `assets/source/roads` (fetched only when missing), and the areas' own
`main.bin` of that time are removed. Check: `cargo test -p iaf-tools --lib sim_terrain::iran::tests::the_main_roads_join_the_areas`
(Hamadan to Tehran across 50° E, Tabriz to Hamadan; skipped without the layer).

### 18.3 In the game

`Settings.extra_theatres()` names the map when its `meta.json` is there (the sim only; the original game has none).
`terrain.gd` makes a child terrain node for it (`extra`), which streams around its parent's focus: its roots are its
level-6 nodes, so it loads and draws only those within the view range. A point outside the theatre's rect reads its
height from the map (`height_at`), and `IafHeights` keeps one tree per theatre (`set_meta_at`, `add_held`): each
answers inside its own rect. Outside the theatre's rect the surface types are the map's own (§18.6, `IafSurface.add`):
the flight model's water and the water shader's mask read them as they read the theatre's.

The moving map draws the map's land and lakes ([cockpit.md](cockpit.md) §8 "TSD map": its extent is the theatre's box
and the map's together), and the briefing map scrolls over the map and draws its colour nodes and main roads beside
the theatre's ([front-end.md](front-end.md) §10).

The frame stays UTM 36N: over Iran the grid is 2–4 % too large and turned 8–11° from true north (the campaign plan's
§10.1). Every heading and bearing the player reads or hears is true: the grid one plus the meridian convergence at
the jet (`crates/iaf-avionics/src/frame.rs` `convergence`, behind `Settings.north` and `IafUfc.north`; the cockpit's
`state.north`, `cockpit.true_deg`). That covers the HUD's heading scale and steerpoint bearing, the helmet's heading,
the DED (THDG, the TACAN's bearing, the wind), the EHSI's rose, the panel compasses, the HSD's north tic and
bullseye, the FCR's target track, the F-35I's EFI, TSD rose and GPS targets, the AWACS's, Eitam's and the raid's
spoken bearings and headings, the standby compass, the briefing's and the kneeboard's runway headings and the
take-off lesson's sheet. The EHSI's heading marker is set on the true rose and the autopilot flies it; the tower's
wind is true at the jet's start and blows in the grid from there; the sun and the moon stand in the grid by the same
turn (§17). The flight, the AI and the weapons move in grid metres and headings. The scene frame's origin follows the jet
([../../docs/rendering.md](../../docs/rendering.md) §11): the kept positions stay within 70 km of it, a 32-bit step of
8 mm, all the way to Iran.

### 18.4 Sizes and times

Measured on the first build (6 December 2026, the build machine: 4 cores, GDAL 3.13, 33 min 16 s from nothing on disk
to the finished tree):

| part | sources in `assets/source` | built |
|---|---|---|
| WorldCover windows | 56 at 20 m (5.9 GB), 147 at 40 m (6.5 GB) | colour: 277 level-6 units in 2 min 37 s, 76 level-5 units in 1 min 17 s |
| GLO-30 | 18 whole tiles (0.69 GB), 144 60 m overviews (1.33 GB) | heights: 326 nodes in 36 s |
| GLO-90 | 10 tiles (42 MB) | |
| OpenStreetMap | Iran and Iraq extracts (312 MB) | roads: three areas, 73 MB, in under 2 min |
| Microsoft footprints | 53 files over the target areas (290 MB) | |
| all | 15.1 GB | 805 MB: L6 496 MB, L5 75 MB, roads 73 MB, the buildings 161 MB ([scenery.md](scenery.md) §10, 3 min 50 s) |

The windows are stored as Cloud-Optimised GeoTIFFs with their own overviews, so they take more room than the range
reads they are cut from (inferred: the transfer was not counted). Most of the time is the windows' cuts, bound by the
network. A window, a tile or an extract already in `assets/source` is not fetched again.

In flight (the Iris Xe laptop, 1920 × 1080, every setting on, 6 December 2026; `_night_sky_shot.gd`, cockpit / outside
view): GPU time a frame 20.9 / 21.8 ms over Israel at 3,000 m, 20.8 / 19.8 ms at the seam, 16.7 / 16.5 ms over Iraq at
9,000 m, 15.4 / 14.0 ms 300 m over Kermanshah, 19.1 / 20.1 ms 2,500 m over Tabriz.

### 18.5 Built elsewhere, copied in

The tree's stamp (`meta.json` "built_from", `iran::stamp`) holds its box, cells, rules' version and the extracts'
pins, and its buildings' (`scenery/manifest.json` "made_from", `iran::buildings_stamp`) their rules' version, the
scenery's generator, the extracts' pins and the areas; nothing of the machine: a tree built on another machine and
copied into `assets/converted/terrain/iran` is up to date. A tree whose ground is up to date and whose buildings are
not makes only the buildings, and one whose surface types are not (`terraintype.json` "made_from", `iran::surface_stamp`)
makes only them, from its own heights. The setup's preview adopts it (`sim_adopt`: its `built_from` is what a run would write) and writes the
step's stamp, and `iaf-sim terrain-iran` ends at once ("up to date"): nothing is read or fetched, and its sources need
not be on this machine. To move a build: copy the folder (without `.work`, which a finished run removes), then run
`target/release/iaf-sim terrain-iran` or open the setup wizard with the row ticked.

### 18.6 The water

The map's surface types (`converted/terrain/iran/terraintype.dat`, the format of the theatre's, [data-formats.md](data-formats.md)
§12) hold its water: the Caspian and the Mediterranean off Syria as sea (0x4), Lake Urmia, the reservoirs, the Iraqi
lakes and marshes as inland water (0x2), the rest land. `iaf-sim terrain-iran` makes them from the tree's own height
nodes (`iran::surface`), so nothing is read from the sources or fetched, and a tree copied in makes them too.

The rule: GLO-30 edits every water body to one flat height[^dem] (the Caspian at −28.0 m, Lake Urmia at 1,268.0 m).
On a 128 m grid (every second texel of the 64 m height grid) a cell is flat where its height equals a neighbour
cell's on each axis; flat cells joined by their sides are a body of water when there are at least 61 of them (1 km²,
`WATER_MIN_CELLS`; inferred: a few flat cells together are not water). A body that reaches the cells outside the built nodes or the box's edge goes on past them,
and is sea; the others are inland water. The theatre's own rule differs (§11: OpenStreetMap's lakes from the
extracts): the map's extracts are not on every machine that has the map (§18.5), its heights are.

What it shows:

- the shore follows the 128 m grid: a cell on the shore mixes water and land in the height average, so it is not
  flat and stays land (inferred: the shore lies up to one cell, 128 m, inside the photo's). At 64 m the shore's steps
  made about 2.5 million tree nodes, more than the reader takes (a million); the file is a quadtree of its own
  (`iran::quadtree`), each block split on a cell edge;
- the water is the DEM's of its radar passes (2011–2015): Lake Urmia's whole bed of that time is water, though the
  photo (2021) shows it mostly dry, tan salt; the water shader draws waves only on the photo's blue-green pixels inside
  the water, so the tan bed keeps its look and only the flight model takes it as water. Lake Namak's flat part
  (a salt lake south-east of Tehran, mostly dry) is water likewise;
- the Caspian's open sea, where WorldCover has no tile (a rotated square about 120 km across off Rasht), is filled
  with the sea around it (`iran::sea_fill`, own stamp `sea.json`, after the surface types and before the briefing's
  coarse levels): the gap is a patch of 256 or more 1,024 m cells, each 90 % the generated colour, and the ring of
  cells around it (the real sea is near the colour in many small patches, which keep their own pixels); on that grid
  the real sea's mean colour (sea per the surface types) is pushed into the gap (push-pull, each level bilinear from
  the coarser one), and each pixel of the gap is that colour times the sea's mottling, value noise of seven octaves from
  16 km to 256 m (inferred from the photo's sea around it), as strong as the real sea's brightness spread about its
  16 km mean beside the gap (at most 12 %). Level 5 is filled before level 6, where the gap is found, so a run stopped
  halfway fills the rest the next time; a filled node no longer holds the generated colour, so a new fill needs a new
  ground. Levels 5 and 6; nothing is read from the sources or fetched. Inside the water mask it
  takes the water shader's waves near the camera.

Measured 10 December 2026 (the laptop, from the map as built on 6 December): 722 bodies of water, 127,283 km² (the
Caspian's part 108,696 km², the Mediterranean's 9,275 km², Lake Urmia 3,179 km², Lake Tharthar 1,661 km²), a file of
11.0 MB with about 390,000 nodes, made in 50 s, about 180 MB at its peak (the grid's byte a cell, 134 MB).

Check: `cargo test -p iaf-tools --lib sim_terrain::iran` (a flat body inside the data inland water, one reaching the
cells without data sea, a small one land; the map as built: the Caspian sea, Lake Urmia inland water, Tehran and Tabriz
land, skipped without it).

### 18.7 The briefing's coarse levels

The tree's root is level 6, so the flight streams it from its level-6 nodes. The briefing map shows the whole map at
about 1 km a pixel, where level 6 alone would be some 300 nodes of 1024² pixels. `iaf-sim terrain-iran` therefore
also makes levels 7 to 11 from the level-6 colour nodes (`iran::overview`, `sim_terrain::parents`; black where a
level-6 node is missing) and lists them in `overview.json` beside `meta.json` (its "made_from" `overview_stamp`,
"root_level" 11, "nodes"). `meta.json` and its root stay as the flight reads them. Nothing is read from the sources or
fetched; a tree built before the file gets only the file and its levels.

### 18.8 The towns' names

The briefing map names the towns east of the theatre from `places.json` in the tree's folder, as the theatre's
(`sim_scenery::places`: OpenStreetMap's cities, towns and villages, English and Hebrew names, UTM 36N), with the
places inside today's theatre left out (its own file holds them). `iaf-sim terrain-iran` reads them from the
extracts on disk: Iran's and Iraq's, and the theatre's that meet the box (Syria, Jordan and the others,
`sim_coast::road_downloads`). Nothing is fetched for them; `places_made.json` lists the extracts read. When the map
is built on a computer whose ground came ready-made, the theatre's extracts are not there: the names in Syria and Jordan
east of the theatre are then left out. The ready-made map has every name. Turkey,
Armenia and Saudi Arabia have no extract here, so the box's corners there have no names.

[^faa]: FAA, Advisory Circular 150/5300-13B "Airport Design" (2022), runway longitudinal grades: vertical curves of
    at least 1,000 ft for each 1 % of grade change (approach categories C and D), transverse grade 1.0–1.5 %,
    https://www.faa.gov/airports/resources/advisory_circulars/index.cfm/go/document.current/documentNumber/150_5300-13

## 19. The ground beyond the photo's detail (2026-12-06)

The Epic Fury map's colour is 32 m and 64 m (§18) and its far nodes are meshes of 32 × 32 quads: alone they draw
the Zagros as smooth pale beige folds (the user on Approvals A167, 6 December 2026: "A167 is a bit dull, no? the
terrain looks like that in reallity also?"). Photographs of the same ground show sharp folded ridges with shadows,
darker rock on the slopes, browner plains and, in winter, snow on the crests[^p-parau][^p-iss][^p-alvand]. The sim
draws three things over the photo (`shared/terrain/far_ground.gdshaderinc`, included by `terrain.gdshader`). The original
game draws none of them: its `project.godot` keeps `terrain_far_detail` 0 and `terrain_snow_line` 100,000.

### 19.1 The relief

A far node's mesh has fewer quads than its height texels (a level-6 node: 32 quads of 2 km over 1,024 texels of
64 m), so its vertex normals smooth the ridges away. On such a node (`h_span` over `quads`, a per-node uniform from
`terrain.gd`) the light falls on a normal made per pixel from the height texture: the four height texels around the
pixel, each by central differences (one-sided at the texture's edge), blended bilinearly (16 reads). A node with a
vertex per height texel keeps its vertex normals, which are the same light. It applies to every node of both trees, so the theatre's far hills show
their relief too.

### 19.2 The ground's own detail

Where the colour is coarse, the ground is varied at the scales the photo does not resolve:

- **Rock on the slopes:** on the 32 m and coarser colour (`texel_m` 12 to 30 m and over), at every distance, slopes
  of about 20–35° and steeper are darker and greyer, broken up by a 150 m noise. The satellite's median colour is one
  pale beige on slope and plain alike; the darker slopes draw the ridges in the photo's own tone.
- **Patches and gullies:** on the same colour, where a colour texel spans 2–6 pixels or more (`texel_m` over the
  pixel's footprint: near the camera), patches of about 2.5 km and 600 m toward a deeper, more saturated colour or a
  paler, drier one, a 150 m grain, and a normal detail of about 40 m. The ground textures (§13.1) take the place
  nearest the camera.
- **Neither** on the 2 m and 8 m photo, which resolves its own ground: the theatre's look over Israel is the same.

### 19.3 Snow

A flight with a date (a mission's `date`, [data-formats.md](data-formats.md) §5; a Scramble's) has snow on the high
ground from December to June. Each map has its own snow line by month in `modern-iaf/data/snow.json`; `iaf-avionics`
`snow.rs` reads it (`IafSky.snow_line`, `snow_rise`). `time_of_day.gd` `apply_season()` sets the theatre's line and the
Epic Fury map's line at the flight's start (`terrain_snow_line`, x and y), and `terrain.gd` gives each node its map
and the line's rise across it (`snow_node`). A flight without a date (the missions so far: the equinox's sun alone)
has none, and neither does the original game.

| map, line (m) | Jan | Feb | Mar | Apr | May | Jun | Dec |
|---|---|---|---|---|---|---|---|
| the theatre (the Hermon) | 1,600 | 1,600 | 1,900 | 2,300 | 2,600 | 2,750 | 2,000 |
| the Epic Fury map (the Zagros) | 2,000 | 2,100 | 2,400 | 2,900 | 3,400 | none | 2,300 |

The theatre's line is the Hermon's (33.4° N). It is taken from these sources:
- The Hermon ski area runs from 1,600 m to 2,040 m and opens at the peak of winter, usually January to March, when
  enough snow has built up[^hermon-ski].
- On Mount Lebanon the winter snow line is about 1,550 m. Snowstorms come from November to March, and the snow cover
  is largest in January and February. Ground from 1,300 m to 2,000 m is usually free of snow by mid-March to
  mid-April, ground above 2,300 m keeps snow to the end of May, and patches stay into June above 2,700 m[^lebanon-snow].
- The Anti-Lebanon, the Hermon's range, lies in Mount Lebanon's rain shadow and is warmer. At the same height it has
  less snow than Mount Lebanon[^lebanon-ersnow].

January and February are taken as 1,600 m, the ski area's foot. The other months are inferred from the Lebanon
figures: December 2,000 m (the ski area seldom opens before January), March 1,900 m, April 2,300 m, May 2,600 m, and
June 2,750 m (only the Hermon's crest, 2,814 m). July to November have none.

South of the Hermon the line rises by 250 m a degree of latitude (`rise`: 0.00225 m per metre of northing south of
3,701 km). This is inferred. Jordan's southern highlands (Tafilah and Shobak, 1,600–1,850 m, about 30–31° N) get
snow in storms, such as up to 10 cm at 1,640 m in February 2025[^jordan-snow], but no source found describes a cover
that lasts the month there, so a winter month's line is drawn above them. In January that gives
1,700 m on Meron, 1,780 m on Jebel Druze and 2,250 m at Tafilah.

The Zagros line is inferred from these sources; no source gives a March figure for the central Zagros:
- In north-west Iran the snow line is lowest in December to February: 2,230 m in the winter's maximum phase, 1,974 m
  in January[^snowline-nw].
- On the lower Zagros the snow has melted by the middle of February; on the higher ground it lies to the end of
  winter[^snow-iran].

So early March is taken as 2,400 m. On the Zagros that whitens the crests above Kermanshah (Bisotun 2,794 m) and
Alvand (3,580 m) and leaves the plains and the lower folds bare, as in the photographs of December to April.

Both maps draw the line the same way:
- **Aspect:** 150 m lower on a north-facing slope and 150 m higher on a south-facing one, in full from slopes of
  about 15°. North- and east-facing slopes hold more snow-covered days than west- and south-facing ones[^snow-aspect].
  Between north- and south-facing glaciers the height differs by 70–320 m, most in sunny climates, in mid-latitudes
  and on steep relief[^glacier-aspect]; the sim takes the top of that range.
- **Edge:** patchy, by a wave of about 10–15 km (±250 m) and a 150 m noise (±125 m), with a soft 180 m edge. Slopes
  over about 45° hold little.
- **Colour:** fresh snow, albedo 0.9 and neutral, so the sun's light gives it its colour: white at noon, pink at
  sunset. A slope turned away from the sun is a little bluer (its light is mostly the blue sky's, which the scene's
  warm ambient light does not give). Colour grading Natural (`terrain_grade`, [docs/rendering.md](../../docs/rendering.md)
  §1.9) darkens the photo's ground but not the snow, whose albedo is a real reflectance already.
- **Brightness:** at noon in January the snow draws at sRGB 190–240, white. Near sunset (16:30 on 20 January, the
  sun about 5° up) it draws pink, about 1.6 times the bare ground beside it in sRGB (186 against 118), as in a
  photograph of the Hermon at sunset[^hermon-sunset]. The sunlit cloud tops draw no brighter, so the light and the
  exposure set that level, not the snow.

### 19.4 Pictures and cost

Before and after, the same pose and hour (2560 × 1440, every setting on, the Iris Xe laptop): the pictures are on the
Approvals page (A167's follow-up). The cost was measured in one process, the globals off and on in turn four times
each (a scratch helper, 3 s each):

| pose (`--at`, 11:00, outside view) | off | on | added |
|---|---|---|---|
| the folds west of Bisotun, 2,600 m (snow line 2,400 m) | 33.27 ms | 33.37 ms | 0.1 ms |
| 300 m over Kermanshah (snow line 2,400 m) | 31.12 ms | 32.11 ms | 1.0 ms |
| north of Sahand, 3,000 m (snow line 2,400 m) | 31.17 ms | 31.90 ms | 0.7 ms |
| Iraq, 9,000 m | 30.73 ms | 31.87 ms | 1.1 ms |
| Ramon, 1,500 m (the theatre) | 32.77 ms | 32.81 ms | 0.0 ms |

So the map's ground costs up to about 1 ms, 3–4 % of the frame, and the theatre's none. The snow reads no texture
of its own (§19.3: a wave and the rock's 150 m noise): two reads over the whole screen cost about 1.5 ms (Bisotun,
34.75 against 32.69 ms).

The theatre's snow over the Hermon (20 January 12:00, 4,200 m at 751,700 / 3,677,500, 2560 × 1440, every setting
on, GPU time, three runs each, interleaved): with snow 35.7, 34.9, 45.5 ms in the cockpit and 35.2, 36.6, 38.9 ms
outside; without 31.0, 37.6, 44.8 ms and 34.0, 54.0, 50.2 ms. The runs spread by up to 20 ms, so the cost is below
what the laptop can measure; it reads no texture but the rock's 150 m noise.

### 19.5 32 m colour along the whole route (costed, not built)

The user asked on 6 December 2026 for the cost of 32 m colour on every cell of the map, not only the target areas
(the same counting as §18.4, the real tiles and windows):

| | today (32 m in the target areas, 64 m elsewhere) | 32 m everywhere |
|---|---|---|
| level-5 colour nodes | 248 | 1,235 (+987) |
| WorldCover 20 m windows | 56 | 169 (113 new, 32 cut again larger); the 40 m ones 147 → 43 |
| download, a new player (range reads) | about 12.0 GB | about 22.9 GB (+10.9 GB) |
| sources as stored | 14.8 GB | about 29.5 GB (+14.7 GB) |
| download on the build machine, which holds today's sources | | 16.4 GB |
| built tree | 644 MB | about 0.93 GB (+0.28–0.30 GB) |
| build on the build machine | 33 min from nothing | about 62 min from nothing, about 48 min from today's sources |
| the laptop | | about +30–40 MB of video memory near the jet, one more colour node to decode every 16–20 s at 250 m/s; GPU time unchanged (inferred: the same meshes and draws) |

The counts re-do `Area::new` and `Sources::new` (a script, checked against today's build: the same 326, 76 and 248
nodes and 56 and 147 windows). The download is each window's overview share of the tile (the 20 m overview 23.5 %
of a file, the 40 m 6.9 %) × the tile's size in the bucket's listing × the window's share of the tile; the stored size
applies today's measured ratio (1.34 at 20 m: the stored windows carry their own overviews). The times are today's
rates. Heights stay as today (64 m from the 60 m overviews outside the target areas).

How much better it looks: the same pose over Kermanshah with its 32 m colour and with the 64 m colour made from it
(the level-5 nodes left out), 300 m over the town and 1,200 m over the folds west of Bisotun at 09:00, on the
Approvals page: the 64 m colour is a little softer on the near slopes, and over the town the two are hard to tell
apart. Most of what the near ground shows is the relief and the detail of §19.1–19.2, which both draw.

### 19.6 Winter green

The ground's colour is the dry season's. The Sentinel-2 composite is a median of every cloud-free observation from 1
January to 31 December 2021[^wc-pum], and the southern Levant is dry for six to seven months of that year, so its
rain-fed ground draws as dry grass and bare fields (inferred). The Survey of Israel photo looks the same over Israel; its
flight months are open. In winter that ground is green. A flight with a date in the theatre greens it by month and by
the year's rainfall (`modern-iaf/data/green.json`, read by `iaf-avionics` `green.rs`). The summer and the original
game keep the photo's colour (`terrain_green` 0).

**By month.** NDVI (the vegetation index) along Israel's rainfall gradient rises with the rains and falls in spring:
- **Arid ground, about 100 mm a year (the Negev, the Sinai):** low from May to October, a slight rise from November
  to January, the highest values from February to April, then a steady fall from the end of May. The rise is
  small[^sk2000].
- **Semi-arid ground, 285 mm (Yatir):** the ground layer's NDVI is about 0.23 in summer. It rises from October, and the
  herbs peak about February and dry out from April to June. On the wetter Carmel (550–750 mm) the herb cover peaks
  from March to May[^helman2015].
- **Sentinel-2 across central Israel:** NDVI follows the rain of the two months before[^isprs2022].
- **The dry-season floor:** below 0.1 at about 200 mm, above 0.25 in the Mediterranean north[^ndvi-floor].

So the share of the full green by month is taken as below. These shares are inferred from those phases; no source
found gives monthly NDVI for the Galilee's or the Golan's open ground.

| Jan | Feb | Mar | Apr | May | Jun–Oct | Nov | Dec |
|---|---|---|---|---|---|---|---|
| 0.8 | 1.0 | 1.0 | 0.7 | 0.3 | 0 | 0.15 | 0.45 |

**By place.** The year's rainfall at a point is the gauges' long-term means weighted by the inverse cube of the
distance. Inverse squares let the wet west's gauges green the Jordanian desert; the cube keeps the dry east and the
Sinai on their own gauges. The green is none below 150 mm and full from 450 mm, smooth between (inferred: no source
found gives a threshold). At the flight's start `render_options.gd` draws that green over the theatre's box into a
texture of 1 km texels (`IafSky.green_grid`), which the terrain shader reads by its world position. The texture is
made once a flight, on the main thread: 347 × 511 texels, each weighing every gauge.

| gauge | mm | gauge | mm | gauge | mm |
|---|---|---|---|---|---|
| Eilat | 24[^r-eilat] | Haifa (airport) | 542[^r-haifa] | Mafraq | 135[^r-mafraq] |
| Aqaba | 28.7[^r-aqaba] | Safed | 655[^r-safed] | Azraq (the basin) | 122[^r-azraq] |
| Mitzpe Ramon | 69.6[^r-mramon] | Merom Golan | 830[^r-merom] | Karak | 324[^r-karak] |
| Ma'an | 47[^r-maan] | Tiberias | 437[^r-tiberias] | Tafilah | 318[^r-tafilah] |
| Al-Arish | 106[^r-arish] | Jericho | 204[^r-jericho] | Daraa | 251[^r-daraa] |
| Beersheba | 192.8[^r-beersheba] | Ein Gedi | 50[^r-eingedi] | Damascus (airport) | 124.6[^r-damascus] |
| Arad | 150[^r-arad] | Hebron | 472[^r-hebron] | Beirut (airport) | 730[^r-beirut] |
| Gaza | 394[^r-gaza] | Dimona | 213[^r-dimona] | Zahle | 641.9[^r-zahle] |
| Tel Aviv | 583[^r-telaviv] | Beit She'an | 305[^r-beitshean] | Amman (airport) | 238.5[^r-amman] |
| Jerusalem | 525.5[^r-jerusalem] | Irbid | 430[^r-irbid] | Amman (university) | 525[^r-amman] |

That gives the full green to the Galilee, the Golan, the coast, Samaria, the Judean hills, northern Jordan's
highlands and Lebanon. Beersheba gets 0.06 and Jericho 0.09. The Negev, the Arava, the Dead Sea, the Sinai, Jordan's
and Syria's desert and Damascus get none. The Hauran gets about half. The Judean desert's west edge also gets about
half, because no gauge lies between Jerusalem and Ein Gedi.

**On the ground.** `far_ground.gdshaderinc` `winter_green` tints the photo's colour before the ground textures pick
their material, so a greened field takes the grass texture near the camera. The target is the imagery's own green
vegetation at its native resolution: sRGB 79, 88, 71 in the Survey photo and 74, 85, 58 in Sentinel-2 (the
north's level-3 tiles, pixels greener than red and blue). The tint uses 76, 86, 64, at 0.85 of the pixel's own
brightness and at most sRGB 0.42 light (inferred: green vegetation is darker than dry grass, and a pale slope
would otherwise turn mint). It leaves out ground that is:
- green already (forest, orchards, irrigated fields);
- bright (towns, chalk, sand);
- dark or bluish (water, shade, roofs).

The Epic Fury map has no table (not started).

[^p-parau]: "Parau mountain, Kermanshah" (January 2018), Wikimedia Commons, CC BY-SA 4.0; the photographs' list with
    their authors and links: `look/photos/photos.json` beside the Approvals pictures. Comparison only; no pixel is
    in the game.
[^p-iss]: NASA, the International Space Station's photographs of the central Zagros (29 December 2011) and of north-west
    Iran (23 March 2010), public domain, via Wikimedia Commons.
[^p-alvand]: "Alvand" (26 December 2014, CC BY 3.0; 19 April 2024, CC0), Wikimedia Commons.
[^hermon-ski]: "Mount Hermon ski resort", Wikipedia, read 2026-12-17,
    https://en.wikipedia.org/wiki/Mount_Hermon_ski_resort
[^lebanon-snow]: Fayad et al., "Snow observations in Mount Lebanon (2011–2016)", Earth System Science Data 9,
    573–587 (2017), https://doi.org/10.5194/essd-9-573-2017
[^lebanon-ersnow]: Alonso-González et al., "Snowpack dynamics in the Lebanese mountains from quasi-dynamically
    downscaled ERA5 reanalysis updated by assimilating remotely sensed fractional snow-covered area", Hydrology and
    Earth System Sciences 25, 4455–4471 (2021), https://doi.org/10.5194/hess-25-4455-2021
[^jordan-snow]: "Southern Tafilah Highlands Witness Snowfall", Jordan News, 6 February 2025,
    https://www.jordannews.jo/Section-109/News/Southern-Tafilah-Highlands-Witness-Snowfall-39264
[^glacier-aspect]: Evans and Cox, "Global variations of local asymmetry in glacier altitude: separation of
    north–south and east–west components", Journal of Glaciology 51 (174), 469–482 (2005),
    https://doi.org/10.3189/172756505781829205
[^hermon-sunset]: Yoni Lerner, "Mt. Hermon", 30 December 2010, CC BY 2.0, Wikimedia Commons,
    https://commons.wikimedia.org/wiki/File:Mt._Hermon_(5330547343).jpg (snow sRGB about 227, 186, 166; the bare
    slope below it 146, 123, 117)
[^snowline-nw]: Salahi, Halabian and Kashan, "Analysis of Snowline Altitude Phenology in Northwestern Iran",
    Hydrogeomorphology (2025), https://hyd.tabrizu.ac.ir/article_20519.html
[^snow-iran]: Keikhosravi Kiany and Masoodian, a climatology of Iran's snow cover from MODIS, Physical Geography
    Research (2021), https://jphgr.ut.ac.ir/article_81096.html?lang=en
[^snow-aspect]: Keikhosravi Kiany and Masoodian, "Exploring the Relation of Snow-Covered Days with Elevation, Slope
    and Aspect in Iran", Physical Geography Research (2016), https://jphgr.ut.ac.ir/article_57024_en.html

[^dem]: ESA, "Copernicus DEM: Product Handbook" and the collection description, https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM
[^dem-licence]: "Licence for the use of the Copernicus WorldDEM-30", Article 6, read 2026-11-02, https://documentation.dataspace.copernicus.eu/APIs/SentinelHub/Data/DEM/resources/license/License-COPDEM-30.pdf
[^dem-aws]: Registry of Open Data on AWS, "Copernicus Digital Elevation Model (DEM)", https://registry.opendata.aws/copernicus-dem/
[^wc]: ESA WorldCover 2021 Sentinel-2 RGBNIR composite, "Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium" (CC BY 4.0), https://esa-worldcover.org
[^soi]: Survey of Israel, orthophoto 2015, 2 m, via data.gov.il (docs/imagery.md §14.2)
[^osm]: OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright
[^ds2013]: The Jerusalem Post, "Despite winter storms Dead Sea water level continues to fall" (the Water Authority's
    Hydrological Service: 427.82 m below sea level in early January), https://www.jpost.com/Enviro-Tech/Despite-winter-storms-Dead-Sea-water-level-continues-to-fall-337432
[^ds2025]: Wikipedia, "Dead Sea" (read 2026-11-03: "As of 2025, the lake's surface is 439.78 metres below sea level"),
    https://en.wikipedia.org/wiki/Dead_Sea
[^kin]: Wikipedia, "Sea of Galilee" (read 2026-11-03: the level between 215 and 209 m below sea level, the red lines
    208.9 and 213.2 m, the lowest level since 1969 in November 2001), https://en.wikipedia.org/wiki/Sea_of_Galilee
[^ramon-photo]: Godot13, "Israel-2013-Aerial 00-Negev-Makhtesh Ramon", 2013-03-28, CC BY-SA 4.0, Wikimedia Commons,
    https://commons.wikimedia.org/wiki/File:Israel-2013-Aerial_00-Negev-Makhtesh_Ramon.jpg
[^noaa]: NOAA Global Monitoring Laboratory, "General Solar Position Calculations", https://gml.noaa.gov/grad/solcalc/solareqns.PDF
[^aa-moon]: The Astronomical Almanac (US Naval Observatory and HM Nautical Almanac Office), its low-precision
    formulas for the Moon (section D: longitude, latitude and horizontal parallax, about 0.3°) and for the Sun
    (section C). Written from the printed formulas (no web copy was reachable, 2026-11-25); the test checks them
    against the 2026 eclipses' full and new moons.
[^usno-gmst]: US Naval Observatory, "Computing Greenwich Apparent Sidereal Time" (GMST = 280.46061837 +
    360.98564736629 · days since J2000.0), https://aa.usno.navy.mil/faq/GAST (written from the
    formula as known; the site refused automated access on 2026-11-25).
[^lux]: Wikipedia, "Lux", illuminance examples (read 2026-11-25: 0.002 lux a moonless clear night with airglow,
    0.05–0.3 lux a full moon, 3.4 lux the dark limit of civil twilight, 400 lux sunrise or sunset, 32,000–100,000 lux
    direct sunlight), https://en.wikipedia.org/wiki/Lux
[^ks91]: K. Krisciunas and B. E. Schaefer, "A model of the brightness of moonlight", Publications of the Astronomical
    Society of the Pacific 103 (1991) 1033–1039, https://doi.org/10.1086/132921
[^bsc5]: D. Hoffleit and W. H. Warren Jr., The Bright Star Catalogue, 5th revised edition (1991), public domain;
    the ASCII file from http://tdc-www.harvard.edu/catalogs/bsc5.html
[^wc-pum]: ESA WorldCover 2021, Product User Manual V2.0, §3.4.3 (the Sentinel-2 composites: L2A, cloud-free
    observations of 1 January to 31 December 2021, 10-day medians on a 20-day moving window, then the median):
    https://esa-worldcover.s3.eu-central-1.amazonaws.com/v200/2021/docs/WorldCover_PUM_V2.0.pdf
[^sk2000]: H. Schmidt and A. Karnieli, "Remote sensing of the seasonal variability of vegetation in a semi-arid
    environment", Journal of Arid Environments 45 (2000): https://karnieli-rsl.com/wp-content/uploads/2022/05/1049376.pdf
[^helman2015]: Remote Sensing 7(9) (2015) 12314 (MODIS NDVI of the pine forests at Yatir and on Mount Carmel and of the
    ground layer under the trees): https://www.mdpi.com/2072-4292/7/9/12314
[^isprs2022]: ISPRS Archives XLIII-B3-2022, 939 (Sentinel-2 NDVI and rainfall from the Judean lowland to the Negev):
    https://isprs-archives.copernicus.org/articles/XLIII-B3-2022/939/2022/
[^ndvi-floor]: Remote Sensing 12(8) (2020) 1231 (late-summer NDVI along Israel's rainfall gradient):
    https://www.mdpi.com/2072-4292/12/8/1231/htm
[^r-eilat]: Wikipedia, "Eilat", climate table (Israel Meteorological Service, 1980–2010), read 2026-12-18: https://en.wikipedia.org/wiki/Eilat
[^r-aqaba]: Wikipedia, "Aqaba", climate table, read 2026-12-18: https://en.wikipedia.org/wiki/Aqaba
[^r-mramon]: Wikipedia, "Mitzpe Ramon", climate table (Israel Meteorological Service), read 2026-12-18: https://en.wikipedia.org/wiki/Mitzpe_Ramon
[^r-maan]: Wikipedia, "Ma'an", climate table (the months summed), read 2026-12-18: https://en.wikipedia.org/wiki/Ma%27an
[^r-arish]: Wikipedia, "Arish", climate table (NOAA), read 2026-12-18: https://en.wikipedia.org/wiki/Arish
[^r-beersheba]: Wikipedia, "Beersheba", climate table (1991–2020), read 2026-12-18: https://en.wikipedia.org/wiki/Beersheba
[^r-arad]: Wikipedia, "Arad, Israel", climate table (1960–1990), read 2026-12-18: https://en.wikipedia.org/wiki/Arad,_Israel
[^r-gaza]: Wikipedia, "Gaza City", climate table, read 2026-12-18: https://en.wikipedia.org/wiki/Gaza_City
[^r-telaviv]: Wikipedia, "Tel Aviv", climate table (Israel Meteorological Service; the months summed), read 2026-12-18: https://en.wikipedia.org/wiki/Tel_Aviv
[^r-jerusalem]: Wikipedia, "Jerusalem", climate table (1991–2020), read 2026-12-18: https://en.wikipedia.org/wiki/Jerusalem
[^r-haifa]: Wikipedia, "Haifa", climate table (the airport; the months summed), read 2026-12-18: https://en.wikipedia.org/wiki/Haifa
[^r-safed]: Wikipedia, "Safed", climate table (Har Kenaan, 2004–2022; the months summed), read 2026-12-18: https://en.wikipedia.org/wiki/Safed
[^r-merom]: Wikipedia, "Merom Golan", climate table (Israel Meteorological Service; the months summed), read 2026-12-18: https://en.wikipedia.org/wiki/Merom_Golan
[^r-tiberias]: Wikipedia, "Tiberias", climate table (WMO, 1981–2010), read 2026-12-18: https://en.wikipedia.org/wiki/Tiberias
[^r-jericho]: Wikipedia, "Jericho", climate table, read 2026-12-18: https://en.wikipedia.org/wiki/Jericho
[^r-eingedi]: Wikipedia, "Ein Gedi (kibbutz)", climate table (Climate-Data.org), read 2026-12-18: https://en.wikipedia.org/wiki/Ein_Gedi_(kibbutz)
[^r-hebron]: Wikipedia, "Hebron", climate table (Palestinian Meteorological Department, 2007–2018), read 2026-12-18: https://en.wikipedia.org/wiki/Hebron
[^r-dimona]: Wikipedia, "Dimona", climate table (Climate-Data.org), read 2026-12-18: https://en.wikipedia.org/wiki/Dimona
[^r-beitshean]: Wikipedia, "Beit She'an", Climate (no source given there), read 2026-12-18: https://en.wikipedia.org/wiki/Beit_She%27an
[^r-irbid]: Wikipedia, "Irbid", climate table (the months summed), read 2026-12-18: https://en.wikipedia.org/wiki/Irbid
[^r-mafraq]: Wikipedia, "Mafraq", climate table (the months summed), read 2026-12-18: https://en.wikipedia.org/wiki/Mafraq
[^r-azraq]: The Azraq basin's mean, second-hand (a search engine's quote): Jordan Journal of Earth and Environmental
    Sciences 12(3): https://jjees.hu.edu.jo/files/Vol12No3/JJEES_Vol_12_No_3_P5.pdf
[^r-karak]: Wikipedia, "Al-Karak", climate table (Rabba), read 2026-12-18: https://en.wikipedia.org/wiki/Al-Karak
[^r-tafilah]: Wikipedia, "Tafilah", climate table (FAO; the months summed), read 2026-12-18: https://en.wikipedia.org/wiki/Tafilah
[^r-daraa]: Wikipedia, "Daraa", climate table (WMO; the months summed), read 2026-12-18: https://en.wikipedia.org/wiki/Daraa
[^r-damascus]: Wikipedia, "Template:Damascus weatherbox" (the airport, 1991–2020), read 2026-12-18: https://en.wikipedia.org/wiki/Template:Damascus_weatherbox
[^r-beirut]: Wikipedia, "Beirut", climate table (the airport), read 2026-12-18: https://en.wikipedia.org/wiki/Beirut
[^r-zahle]: Wikipedia, "Zahle", climate table (Meteostat), read 2026-12-18: https://en.wikipedia.org/wiki/Zahle
[^r-amman]: Wikipedia, "Amman", climate tables (Jordan Meteorological Department: the airport and the university), read
    2026-12-18: https://en.wikipedia.org/wiki/Amman
