# Modern terrain imagery layers

This doc describes the optional modern imagery for the terrain: how the converter builds it and how the game draws
it. Key facts:

- It is opt-in; the game shows the original imagery by default (docs/deviations.md §2).
- Each modern source becomes its own **layer**: a node set on the game's terrain quadtree with the same keys as the
  converted map.ptt (`L<level>/c_<i>_<j>.jpg`).
- A layer replaces only a node's colour texture. Heights, terrain types, missions and insets stay the original's.
- Setup downloads the photos ready-made ([imagery-package.md](imagery-package.md)) and starts at the warp (§2, step 3). The fetch
  below is what it does without them.
- Why these sources, and their licences: the research (§10–§13, 2026-09-30) and the licence survey for sharper
  sources (§14, 2026-10-01). The warp into the game frame: docs/georef.md. The user-facing summary:
  iaf-reborn/README.md, "Terrain imagery data".

Terms used below:

- **ESA**: the European Space Agency. **CNES**: the French space agency.
- **COG**: Cloud-Optimised GeoTIFF, a GeoTIFF laid out so that a client can read parts of it over HTTP.
- **DEM**: digital elevation model. **DSM**: digital surface model (a DEM that includes buildings and trees).
- **WMTS**: Web Map Tile Service, a standard tile server protocol. **XYZ tiles**: slippy-map tiles addressed by
  zoom / x / y. **STAC**: SpatioTemporal Asset Catalog, a search API for scenes.
- **GCP**: ground control point. **TPS**: thin-plate spline. **OSM**: OpenStreetMap. **UTM**: Universal Transverse
  Mercator. **ITM**: the Israeli Transverse Mercator grid (the Israeli TM Grid). **S2**: Sentinel-2.
- **Ln**: quadtree level n of the terrain (L0 finest; §12 lists the pixel sizes).
- **NIR**: the near-infrared band.
- **NDWI**: normalised difference water index, (green − NIR) / (green + NIR); above 0 means water.
- **TM**: transverse Mercator, a map projection. The **Israeli TM Grid** is Israel's national grid (EPSG:2039).
- **Inset**: a map.ptt record that holds finer imagery for one area (docs/formats/ptt.md).
- **Feather**: a soft blend from one image to the other across a border.

## 1. Sources and layers

| layer id | region | source | state |
|---|---|---|---|
| `sentinel2` | outside Israel | ESA WorldCover 2021 Sentinel-2 RGB(NIR) composite, 10 m, CC BY 4.0, colour-matched to the 1998 imagery | built |
| `sentinel2_modern` | outside Israel | the same, modern colours | built |
| `mapi2015` | Israel | Survey of Israel 2015 aerial photo, 2 m (data.gov.il), written at level 1 (2.5 m/px), colour-matched to the 1998 imagery | built (§8) |
| `mapi2015_modern` | Israel | the same, the photo's own colours (haze removed) | built (§8) |
| SPOT 5 | outside Israel | CNES SPOT World Heritage, 5 m | candidate (§14.3) |

## 2. Pipeline (`iaf-imagery`, crates/iaf-tools/src/imagery_run.rs + src/imagery.rs)

The tool converts a source in seven steps:

1. **Work units**: level-5 nodes (40 km of game frame; `mapi2015`: level-4 nodes, 20 km, §8) that contain at least
   one pixel the layer may replace (§3). The tool first prints the number of units, the download estimate
   (WorldCover tile bytes × overlap) and the output size.
2. **Fetch** per unit: the unit's lon/lat box (through the georef warp, plus a margin) is cut out of the WorldCover
   1°×1° COGs (`gdalbuildvrt` + `gdal_translate`). The tiles live in `assets/source/imagery/sentinel2/` under the
   bucket's file names, shared with Modern IAF's `iaf-sim terrain` (modern-iaf/docs/terrain.md §1.1): a tile the units to
   convert need and the folder lacks is downloaded there whole first (curl, the setup's stall rule, 3 at once, a
   line every 15 s with the MB so far, a `.part` resumes). A
   tile with no room on the disk (a download must leave 5 GB free) is read over the network by **HTTP range reads**
   (`/vsicurl/`). The S3 listing API (`curl`) lists the tiles once per latitude band (`listing_N<lat>.tsv`
   in the same folder, written whole and only from a complete answer); a listed band needs no network. The free
   space is measured once per run with `df` (on Windows by the system's list of disks).
   The sim's output was compared byte for byte before and after this cache (modern-iaf/docs/terrain.md §7); this
   layer's was not measured again (inferred the same: GDAL reads the same tile bytes, locally instead of by range).
3. **Warp**, per layer node (level 3: 1024², 9.9 m/px; `mapi2015`: level 1, 2.5 m/px):
   - the spline `iaf_tools::georef` gives (lon, lat) every 32 px;
   - from that, the source's pixel position (lon/lat directly, or the Israeli TM Grid via `iaf_tools::itm`),
     bilinear between;
   - the source is sampled bilinearly.
4. **Compose** (§3): the layer where it is allowed, the original elsewhere, feathered borders. The tool also composes
   the original's own nodes in the unit that are finer than the layer level (the site insets' level 0–2 nodes). Near
   the jet the runtime draws those nodes in place of the layer's coarser node; without a layer version the layer
   would end at their node-grid edge in a hard straight line. Nodes wholly inside a kept inset compose to nothing and
   stay the original's.
5. **Two looks** (§4), written as JPEG (quality 88) into `assets/converted/imagery/<id>/` and `<id>_modern/`.
6. **Coarser levels up to 11**: each parent is built from its four children (the layer's child where written, else
   the original's rendition), so a layer node exists at every level above a written node. They are all rebuilt on
   every run (minutes), so they take in units converted later.
7. **manifest.json** per layer: name, title, region, source, licence, attribution, levels, node list. Finished units
   are recorded in `assets/converted/imagery/.work/` (`.work/mapi2015/` for the sheets), so a run resumes where it
   stopped. Each unit's mark (`done_<i>_<j>`) is a small text file:
   - `rules v<N> <hash>`: the rules tag. `N` is `RULES_VERSION` (crates/iaf-tools/src/imagery.rs, now 2); the hash
     covers what the rules decide in the unit and 1 km around it: the region, the kept target insets and the airbase
     footprint cells (§3).
   - `# <sheets>`: the sheets in the unit's window (`mapi2015` only).
   - one line per node the unit wrote.

   A run converts a unit again when its mark is missing, its sheets changed or its rules tag differs. A footprint
   change therefore redoes only the units near that base. A change to the rules or to the composition elsewhere must
   bump `RULES_VERSION`, which redoes every unit.
   - A mark without a `rules` line (older than the tags) still counts off the airbases. On an airbase the unit is
     converted again, because it may hold the base's old inset rectangle (`RULES_VERSION` 1).
   - `--dry-run` lists each unit it would convert again with the reason (`rules changed`, `sheets changed`) and
     counts the units not converted yet.
   - `--stale` converts only units whose mark is out of date, plus unmarked units on an airbase; units never
     converted stay so. `tools/setup-cli.sh` runs it for each layer after restoring imagery from a mirror
     (`IAF_IMAGERY_MIRROR`; setup's `imagery-refresh` step). The restore copies imagery only when
     `assets/converted/imagery` is missing, so it never overwrites newer local units. When the sheets were not restored,
     the `mapi2015` units keep their older rules (with a warning).

## 3. Where a layer replaces the original

A layer replaces the original only on land inside its region, with real data, away from the airbases and site insets:

- **Region**: map.ptt's largest inset record is "Israel". An outside-Israel layer writes only outside it; an Israel
  layer only inside.
- **Water stays the original's**: open water in the source and sea in terraintype.dat keep the 1998 sea.
  - Water test: Sentinel-2 water is NIR below green (NDWI > 0); photo water is blue-green clearly above red and not
    bright.
  - The coastline is the real one (feather ≈ 20 m).
  - Source water counts only within ≈ 500 m of terraintype.dat's water. This moves the coast and the Kinneret's and
    the Dead Sea's shores to the real ones.
  - Ponds, reservoirs and rivers elsewhere stay the layer's (else a blurred 1998 blob shows inside a modern pond).
  - Water patches narrower than ≈ 100 m are ignored.
- **No data stays the original's**: areas outside the source (no tile, no sheet; a sheet's white fill beyond the
  photographed area, e.g. the sea and across the border) keep the original, feathered like the region border.
  No-data patches narrower than ≈ 100 m (a saturated white roof) are ignored.
- **Airbases keep their footprint, target sites their inset**: a site is a group of overlapping original insets of
  level ≤ 2 (map.ptt records; every site has level 0–2 records). terraintype.dat's runway cells always stay the
  original's.
  - Reason: the game's airbases are off their real positions (docs/georef.md §4), so a modern layer there would put
    the mission's base in empty desert. The real bases cannot be moved onto the game's bases either (§9).
  - **Airbase sites** (a site with a terraintype.dat runway cell) keep only the base's **footprint**
    (`iaf_tools::airbases::footprint`, rasterised once per site at level 2, ≈ 5 m cells):
    1. Seeds: the runway cells, discs of 40 m around iaf.ibx's base points (tower, lineup, taxi and hangar points).
    2. The base art: paved pixels of the 1998 inset (grey, or the aprons' blue / purple tint), strips narrower than
       ≈ 12 m (roads) dropped, reached from the seeds within 400 m.
    3. The missions' ground units (the playable missions that missionlist.json names; a unit higher than its nearest
       base's lineup + 150 m is in the air): discs of 80 m for units within 700 m of the base, in two rounds, so the
       base's building clusters (hangars, shelters, revetments, factories) stay on 1998 ground.
    4. Gaps closed over 150 m, holes filled, then a margin of 150 m.
  - Footprints (`iaf-imagery footprints <install> <theatre> <out-dir>` prints them and draws each site):

    | site | inset rectangle | footprint |
    |---|---|---|
    | Ramon | 48.9 km² | 8.1 km² |
    | Tel Nof | 169.6 km² | 11.0 km² |
    | Ramat David | 142.1 km² | 13.5 km² |

    The other airbase sites (Refidim, Damascus, Kuzeir, Bley) lie outside the Survey sheets, so their footprint
    changes nothing today.
  - **Target sites** keep their whole inset rectangle.
  - map.ptt's four large level-3 inset records are the original's regional 9.9 m cover of the whole of Israel, not
    sites. An Israel layer replaces them (with "level ≤ 3" it could replace nothing).
- **Feathering**: region / target-site / coverage borders over ≈ 240 m, airbase footprints over ≈ 120 m (two box
  passes). They are computed with a margin (64 px at level 3), so neighbouring nodes match at their seams. Radii are
  ground sizes: at level 1 every pixel radius is ×4.
- **Colour at the seams**: the colour match (§4) leaves out the airbase footprints, so the base's pavement does not
  tint the ring around it. In the modern look the original's colours move toward the modern image's local means
  across the feather (by the layer's weight), so the 1998 base meets the 2015 fields without a colour step.

## 4. Looks

Each source has two looks: one in the 1998 palette and one in modern colours.

- **1998 colours** (`sentinel2`, `mapi2015`): the modern pixel × the per-channel ratio of the local means (≈ 500 m,
  land pixels only) of the original and the modern image, clamped to 0.33–3. This keeps the modern detail with the
  original's palette, so the layer blends into the untouched original around it.
- **Modern colours** (`sentinel2_modern`): surface reflectance to display values: linear (0.42 reflectance =
  white), display gamma, a little extra saturation.
- **Survey of Israel photo** (`mapi2015_modern`, and the input of `mapi2015`): the photo's own colours after
  auto-levels per sheet. This is the whole correction.
  - Why: the sheets differ a lot in haze and exposure (0.5th percentile RSH 32 / 45 / 50 against HEF 4 / 5 / 8;
    99.5th percentile MZR, a Negev sheet, 156 against HEF 250). As delivered, they look washed out (Rishon) or dull
    grey (the Negev).
  - **Auto-levels**: each band maps from the sheet's **dark-object level** (its 0.5th percentile; haze removal) to 0,
    and the sheet's white level (the brightest band's 99.5th percentile, one value for all bands so the colour
    balance stays) to 235, then a display gamma of 1.1.
  - The levels come from a 40 m copy of the sheet (photo pixels only, without the white fill), cached in
    `.work/mapi2015/sheets.tsv`. They are blended over 4 km across sheet borders, so the correction adds no seam.

## 5. In the game

The player picks a layer per region in Preferences → Graphics → MORE (ours); the terrain then reads those nodes from
the layer.

- `shared/terrain/imagery_layers.gd`: the options per region (`REGIONS`), `available(id)` (= its manifest exists;
  "original" always), `selected()` (the picked, converted layers, Israel first), `attributions()`.
- **Graphics → MORE** rows, after the other graphics rows (the view scrolls, 8 rows shown):
  - "Imagery Israel": Original / Survey 2 m / Survey 2 m modern;
  - "Imagery outside Israel": Original / Sentinel-2 / Sentinel-2 modern;
  - three choices in narrower columns. Options whose layer is not converted are greyed out and cannot be picked.
  - Default "Original"; DEFAULT on that view resets them. Hebrew labels in iaf-reborn/menu/strings_he.json.
  - Settings `imagery_israel` / `imagery_outside` ([gameplay] section, with the other Extras).
- `terrain.gd`:
  - At `_ready` it adds each picked layer's nodes to the colour-node set with their directory (`colour_dir(node)`).
  - `_path()` reads those nodes from the layer and everything else (and every height) from the original.
  - It skips the preload's textures when they were loaded with other layers.
  - A level-1 layer needs no extra code: a node of level ≤ 2 splits near the focus when finer imagery exists below it
    (`_finest`). So a level-2 node splits into the layer's level-1 nodes within ≈ 7.6 km (1.5 × its 5 km side at the
    default terrain detail; a 2.5 m texel is one screen pixel at ≈ 2 km), as for the airbase insets.

- **Warm hills** (Survey 2 m modern only; `render_options.gd` sets the global `terrain_warm`): the photo's auto-levels
  keep each sheet's colour balance, so the pale limestone, chalk and terra rossa of the Carmel, the Galilee and the
  Judean hills come out a neutral grey, which reads as snow under the sky's blue light. `terrain.gdshader` multiplies
  grey (chroma under 0.06–0.12 in ≈ sRGB), pale (luminance 0.3–0.75) land by (1.2, 1.0, 0.76), faded in from 60 m
  to 200 m above sea level, so the coastal plain's towns and roads keep the photo's own colours; water and white
  (snow, bright roofs) stay. A few ALU per pixel, no texture sample (inferred: no measurable cost).

## 6. Attribution and checks

- **Credits**: CC BY (Creative Commons Attribution) sources need a credit. Every converted layer's `attribution`
  (manifest) rolls in the credits on Quit, before the original's credits, under "Terrain Imagery"
  (`imagery_layers.gd attributions()`, docs/credits.md).
  - CC BY 4.0 §3(a)(1) allows attribution "in any reasonable manner based on the medium"; a game's credits roll is
    the usual place.
  - The roll comes on every quit from the menus (QUIT, Esc on Main / Login, the window's close button).
  - A new source only needs its `attribution` in the manifest (Survey of Israel: "© Survey of Israel 2015, via
    data.gov.il").
- `iaf-imagery compare <theatre-dir> <layers-root> <level> <i> <j> <out.png>`: the original node, the 1998-colour and
  the modern-colour layer node side by side (from the first layer pair that has the node).
- `tests/godot/_imagery_shot.gd` (dev helper): real-render shots of the Israel layers at a `--at` pose, one per
  layer, with the frame rate.
- Tests:
  - Rust `imagery` unit tests: feather inside only, tone curve, small patches dropped, photo water, sheet levels
    ignore the fill and blend across sheets.
  - Rust `itm`: WGS84 (World Geodetic System 1984) → Israeli TM Grid equals PROJ.
  - `tests/godot/test_imagery.gd`: a layer node replaces only its node, a level-1 layer node is drawn near the focus,
    heights stay original, only converted layers count.
  - `test_ui_smoke.gd`: drop-downs open, greyed options cannot be picked, they close on a click elsewhere, EN + HE.

## 7. How to run

`tools/setup-cli.sh --imagery` fetches and converts a layer; the `iaf-imagery` binary does the same by hand for an area.

```sh
tools/setup-cli.sh --imagery sentinel2          # fetch + convert (needs gdal); without the ISO: added to the last setup
tools/setup-cli.sh --imagery mapi2015-bases     # Survey of Israel sheets around the airbases, through the browser, + convert
tools/setup-cli.sh --imagery mapi2015           # all 79 sheets (download what is missing) + convert (incremental)

# by hand: a small sample (lon0,lat0,lon1,lat1), e.g. the head of the Gulf of Suez (a few 40 km units)
cargo build --release -p iaf-tools
./target/release/iaf-imagery sentinel2 assets/install assets/converted/terrain/theatre assets/converted/imagery \
    --area 32.4,29.8,32.7,30.1 [--dry-run] [--stale] [--threads 4]
```

- A full `sentinel2` run: 318 work units, ≈ 28 GB of range reads (an upper bound: the estimate counts all four bands
  of the overlapping tiles; the whole tiles, which setup keeps when the disk has the room, are more), ≈ 2.5 GB written for both looks (1.2 + 1.3 GB measured).
- To remove a layer, delete `assets/converted/imagery/<id>/`; the drop-down greys it out again.

## 8. Survey of Israel 2015 (2 m): `mapi2015`

The Israel layers come from the Survey of Israel 2015 aerial photo: 79 ZIPs, one per 1:50 000 sheet, listed in
tools/imagery/mapi2015_sheets.tsv.

Setup takes the photo ready-made ([imagery-package.md](imagery-package.md)); it reads the sheets when they are all on the disk or
when the package cannot be had.

**Getting the sheets** (what `tools/setup-cli.sh --imagery mapi2015` runs):

1. `./target/release/iaf-imagery fetch-mapi2015 assets/source/imagery/mapi2015 [--bases]` (setup's `mapi2015-fetch`
   step; code in `crates/iaf-tools/src/mapi2015_fetch.rs`) downloads the sheets with curl and the data.gov.il WAF
   (web application firewall) token that Firefox earned. It reads the token from every Firefox profile's
   `cookies.sqlite` on Linux (classic, XDG, snap, flatpak), macOS and Windows (`%APPDATA%\Mozilla\Firefox\Profiles`).
   The wizard's Extras page says how to earn the token before Install and has a "Copy a sheet's link" button.
2. When the token expired (data.gov.il answers HTTP 202) or the site refuses curl (401, 403,
   405, 429), it goes on in the browser (3). A broken connection keeps the sheet's `.part`, and the next run resumes it (curl's patience: setup.md, "Running only what changed").
3. With no token in Firefox it opens the links in the default browser's tabs, four at a time, and moves each finished
   ZIP from the system's download folder into place. It knows a sheet by the folder inside the ZIP, so a browser's
   second name (`hzr (1).zip`) is taken and another file named `hzr.zip` is left alone.
   - Every 30 s it looks for a token again: once a tab earned one in Firefox, curl fetches the sheets not yet opened.
   - When nothing arrives for 5 minutes it opens the missing links once more. After 60 minutes with nothing arriving it
     stops and names a link, and the wizard shows "Copy the data.gov.il link above".
   - A browser that saves into another folder than the system's download folder is not followed: the message names the
     folder setup reads.
4. Setup then converts them. By hand: `./target/release/iaf-imagery mapi2015 assets/install
   assets/converted/terrain/theatre assets/converted/imagery [--sheets DIR] [--area …] [--dry-run] [--threads N]`.

Details:

- **Format** (checked on all 79):
  - Each ZIP holds one GeoTIFF (some sheets two or four parts, `_N` / `_S`, `_NE` …): 2 m pixels, RGB bytes (HEF:
    RGBA with an all-opaque alpha), uncompressed or LZW, strips.
  - Projection: the **Israeli TM Grid** (EPSG:2039). Five sheets carry no CRS (coordinate reference system), only a
    .tfw on the same grid.
  - Outside the photographed area (the sea, across the border) the fill is pure white.
  - The ZIPs are deflated, so the tool reads a sheet in place through GDAL's `/vsizip/` (no unzip). Opening one
    inflates it up to its TIFF directory (1–2 s), so the extents and levels (§4) are measured once and cached
    (`.work/mapi2015/sheets.tsv`, per ZIP name, size and time).
- **Projection**: lon/lat (WGS84, the georef's) → Israeli TM Grid, in Rust (`iaf_tools::itm`).
  - The datum shift is large: ≈ 78 m around Tel Aviv (Israel 1993 vs WGS84). So the code applies the EPSG 7-parameter
    Helmert "Israel 1993 to WGS 84 (2)" (PROJ's default for EPSG:2039) inverted, then the transverse Mercator on GRS80
    (Krüger series).
  - The result equals `gdaltransform -s_srs EPSG:4326 -t_srs EPSG:2039` within 2 cm (test).
- **Work units**: level-4 nodes (20 km, 64 level-1 nodes) in the Israel region that overlap a sheet.
  - A unit's window is the unit's TM box + 1 km for the node margins, cut from its sheets (`gdalbuildvrt` of those
    sheets + `gdal_translate` to an ENVI temp file, ≈ 0.4 GB, deleted after the unit; black where no sheet is).
  - A unit takes ≈ 2 min on one thread (≈ 1.5 s per level-1 node: warp, rules, blurs over 1536² px with the
    margins).
  - A run works on 4 units at once (2 from the ready-made tiles) and spreads their nodes over `--threads` threads
    (4 when not given; setup gives every core).
- **Level 1** (2.5 m/px, the source's 2 m): the runtime draws level-1 layer nodes as they are (§5).
- **Incremental** (§2, step 7): after downloading more sheets, re-run `tools/setup-cli.sh --imagery mapi2015` (or the
  command above); it redoes the units whose sheet set changed and rebuilds the coarser levels. Incomplete downloads
  (`*.part`, `*.crdownload`, a ZIP that does not open) are skipped.
- **Rules**: §3, with the region = map.ptt's Israel rectangle.
- **Credit / licence** (manifest): attribution "© Survey of Israel 2015, via data.gov.il"; licence the data.gov.il
  open licence (§14.2); `downloaded` = the ZIPs' file dates (the licence in force at download
  time governs); `sheets` = the sheets used.
- **Full run** (79 ZIPs, 102 sheet parts, ≈ 34 900 km² incl. the white fill; 8-core desktop, `--threads 6`):
  - 112 work units; ≈ 13 min to measure the sheets once (cached), then ≈ 41 min;
  - 4 621 level-1 nodes (+ 74 level-0) and 6 413 nodes per layer up to level 11;
  - ≈ 2.4 GB per look (≈ 4.7 GB both); peak temp ≈ 6 × 0.4 GB in `.work/mapi2015/`.
  - In the game, the frame rate low over Rishon LeZion and Tel Nof is the same with the layer as without. The layer
    only swaps textures: ≈ 64 level-1 nodes of 0.7 MB BC1 (a GPU block-compressed texture format) near the jet.
- **Seams**: the 1998-colour look blends into the kept original; the modern look differs from it in colour by
  design and is graded toward it across the feather (§3).
- **Known limit**: when the player picks both an Israel and an outside-Israel layer, a coarse node (level ≳ 6) that
  straddles the Israel rectangle comes from the Israel layer (Israel first, §5). Its outside part then shows the
  original. This is visible only from high up, at the region border.

## 9. Real airbases on the game's bases: checked, kept original

A Survey layer shows the 1998 imagery at the game's three airbases in Israel: Ramon, Tel Nof and Ramat David
(iaf.ibx `David`). This section checks whether the real base, taken from the 2 m photo and moved onto the game's
runways, could replace it. It cannot, for two reasons, so the bases keep the original (§3).

**1. The 2015 photo hides the real bases.** At all three real bases the Survey of Israel photo shows filler terrain
with straight edges around the base: fields at Tel Nof and Ramat David, desert at Ramon, with no runway, taxiway or
building. The source has no airbase imagery to move. Crops of the game base (1998) and of the real place (the
`mapi2015_modern` layer), 6 km wide with a 100 m / 500 m grid, are in `assets/converted/research/airbases/`.

**2. The game's runway layouts are not the real ones.** The test is a similarity transform (move, rotate, one scale)
fitted by least squares on the runway ends.
- Game runway ends: the runway digit centres (docs/formats/ptt.md, "Runway number fix"), or the 1998 image for Tel
  Nof, whose digits cannot be read. Real runway ends: OpenStreetMap runway ways (© OpenStreetMap contributors, ODbL;
  Overpass query 2026-10-17), put into engine metres with the georeference.
- Digits sit tens of metres inside the paved ends, so the ends agree only to about ± 50 m. The residuals below are
  far larger.

| base | game runways (heading, length) | real runways (heading, length) | best similarity | residuals |
|---|---|---|---|---|
| Ramon | two parallel at 050°: 3355 m and 3209 m, 645 m apart, the south one 930 m further south-west | two parallel at 067°: 2682 m and 2990 m, 351 m apart, the south one 155 m longer at each end | scale 1.16, rotation 15° | 380–635 m (rms 526 m) |
| Tel Nof | 090° 4041 m and 150° 3908 m, crossing (60° apart) | 151° 3047 m, 151° 3198 m and 183° 3020 m (0° and 32° apart) | no pairing keeps the angle; best scale 1.17, rotation 53° | 551–1269 m (rms 885 m) |
| Ramat David | 090° 3845 m, 150° 3386 m, 030° 2554 m | 087° 2934 m, 145° 2944 m, 108° 3154 m | on the two matching runways: scale 1.25, rotation −7° | 153–467 m (rms 344 m) |

- An affine transform (6 parameters) brings Ramon to 120–130 m, but only by stretching the base 3.5 times along one
  axis and shrinking it to 0.6 along the other. Shelters and aprons would land nowhere near the game's shelter and
  apron models. For Ramat David the affine transform still leaves 130–450 m.
- So the game's runways and its airbase models (hangars, shelters, tower) cannot sit on a moved real base. (World
  scale Real moves the game's whole base layout onto the real main runway instead: docs/world-scale.md §3.3.)

**What improves the take-off view instead** (both built):
- **The base's footprint** (§3): the layers keep the 1998 imagery only on the base itself (runways, taxiways, aprons,
  shelters, the painted area and the base's building clusters, plus 150 m), so the 2 m photo comes up to the base.
  - The 1998 / 2015 border runs 150–270 m outside the base edge, feathered over ≈ 120 m and colour-graded (§3).
  - Of the playable missions' ground units in the three sites, 9 stand on 2015 ground (`iaf-imagery footprints` lists
    them): route and audio markers and sensors (not drawn) and one jeep (401, 4 km east of Ramat David).
  - Before / after captures (take-off, roll, final, 1500 m overhead, low pass; noon and night; both looks):
    `assets/converted/research/airbases/a_footprint/`.
- **Detailed airbases** (Graphics → MORE → Airbases, docs/rendering.md §7): a procedural runway, taxiway and apron
  surface with markings drawn over the original's paved surface near the ground.

Airbases in the Israel rectangle outside Israel (Damascus / Mezzeh, Bley, the Jordanian bases) lie outside the
Survey sheets' photographed area, so they keep the original in any case.

## 10. Research: the theatre in geographic terms

§10 to §13 are the research for this optional modern imagery layer (and maybe elevation), drawn over the 1998
map.ptt photos behind an opt-in switch with the original as the default. Checked 2026-09-30; licences quoted from the
providers' own pages / capabilities. Its recommendation: ESA WorldCover Sentinel-2 2021 as the imagery base,
Copernicus DEM GLO-30 for elevation, the original always on top (§13). Built from it: the georeference
(docs/georef.md) and the layers above; §13 says, per part, what was built. Open: the elevation part (§13.5;
docs/roadmap.md "Modern DEM").

Every modern source is in lat/lon (EPSG:4326) or Web Mercator (EPSG:3857), so the game frame needs a lat/lon
georeference first. The frame is the original's planar one: terrain units `tx, ty` (docs/formats/ptt.md), engine
metres `X = tx·1.2411389 − 166850`, `Y = 1043780 − ty·1.2411389`.

**First cut.** A least-squares fit to 5 hand-picked control points on the L8/L10 nodes (±1–2 km picking error): Eilat
gulf head, Suez gulf head, Ramat David runway from takeoff.mis, Cape Andreas, Cape Arnauti.

| model | rms | max |
|---|---|---|
| affine in (lon, lat) — plate carrée | **3.2 km** | 4.8 km |
| similarity on UTM 36N / any transverse Mercator (lon0 33..36) | 4.9 km | 8.5 km |

What the fit shows:

- The affine fit has 96.10 km per degree of longitude (= plate carrée at ~30.3° N) and 110.0 km per degree of
  latitude. So **the 1998 mosaic looks like a geographic (lat/lon) raster**, rather than UTM / ITM.
- Theatre corners under that fit: NW 36.62 N 29.77 E, NE 36.70 N 38.24 E, SW 27.01 N 29.79 E, SE 27.09 N 38.26 E
  (813 × 1057 km; includes NW Saudi Arabia in the south-east corner). docs/georef.md §2 starts its first pass from
  this fit.
- The kilometre residuals are partly picking error and partly the old mosaic's own local distortion. So the real
  georeference must be a **dense control-point warp**; a single formula is too coarse.

**Built** (docs/georef.md): a smoothed thin-plate spline fitted to 610 control points found automatically (patch
correlation against EOxCloudless 2017). The direction is the one planned here: **the modern imagery is warped into
the game's frame**, never the game into the real world, so missions, insets, terraintype.dat (water = crash, runway
polygons) and the heights stay where the 1998 data put them. The airbases turned out unfit as control points
(georef.md §4).

## 11. The friend's projects (github.com/ziv, github.com/opentiles)

Summary: godotiles is a full real-world terrain streamer, too different from our frame to be our terrain, but its
fetch + cache code, Terrarium decoding and normal-map lighting are worth reusing.

Relevant repos (the rest of github.com/ziv is web / Angular / Node tooling):

| repo | what | licence |
|---|---|---|
| **ziv/godotiles** (Rust GDExtension, Godot 4.4+, dev on 4.7) | streams real-world terrain: slippy-map XYZ tiles, quadtree LOD z9–22, Terrarium heightmaps (vertex displacement) + normal maps, worker-thread HTTP with a resumable on-disk cache `cache/{texture,heightmap,normals}/z/x/y.png`, heightmap synthesis above the provider's zoom, `ground_height()` queries, large-world rebasing, pre-warm script `scripts/tiles-cache.mjs` | MIT OR Apache-2.0 |
| ziv/raytiles (C++/raylib), ziv/bevytiles (Bevy), ziv/threetiles (three.js) | the same engine in other hosts (shared LOD policy, cache layout, tests) | MIT / Apache-2.0 |
| **opentiles/opentiles-server** (Rust) | on-demand 3D terrain tiles as GLB (`/z/x/y.glb` + JSON metadata: height range, measured geometric error), built from the same providers, cached (disk / S3), spec in `specs.md` | MIT OR Apache-2.0 |
| opentiles/opentiles-threejs | three.js client for the server (screen-space-error quadtree) | MIT OR Apache-2.0 |
| ziv/hot-tail, airborne, airborne-rs | jet games (web arcade; MicroProse remake): no terrain data pipeline to reuse | — |

**Can godotiles be the terrain?** Not as a drop-in:

- **Frame**: it lives in Web Mercator, anchored at one lat/lon with a single metres-per-tile scale. Over our 27°–37° N
  theatre the Mercator scale changes by ~12 %, so airbase distances would drift by tens of km against the original
  frame, where our missions, insets, terraintype polygons and physics heights live.
- **Providers**: its default imagery providers are closed to us: Esri World Imagery and Mapbox forbid bulk download
  and offline caching (§14.8). The Terrarium elevation default (AWS Open Data) is fine.
- **Duplication**: it would be a second terrain renderer next to ours (ptt quadtree, FUN_004281e0 heights, skirts,
  inset precedence, runway fixes, surface types).

**Worth reusing (licences are GPL-3-compatible; keep their notices):**

- The **fetch + cache pattern** (`rust/src/core/source/native.rs`): worker threads, blocking `ureq`, `:zoom:/:x:/:y:`
  URL templates, atomic write-through cache, resumable. It fits a setup-time downloader for XYZ / WMTS sources; the
  COG sources below want HTTP range reads.
- **Terrarium decode / carry-safe re-encode / quadrant upsampling** (`synth.rs`, `height.rs`) if we take the AWS
  Terrarium DEM (§12), and the rule "never interpolate Terrarium RGB per channel".
- The **normal-map lighting** idea from `terrain.gdshader` (sun · normal from a DEM-derived normal texture) for
  relief shading on top of our heights (§13.5).
- Maybe later: opentiles-server's **measured geometric error** per tile, for our split rule.
- Feedback for ziv: a `file://` / local-mosaic provider would let godotiles use offline data, and the Esri default
  deserves a licence note.

**Plug-in point on our side** (built this way): the converter writes our own node layout (`L<L>/c_<i>_<j>.jpg`,
1024², `2^L` units per pixel) in the game frame, using the georeference to map each node pixel to lat/lon. The runtime
only chooses a directory per node. Web Mercator stays out of the game.

## 12. Sources: 10 m imagery and elevation

The theatre is ≈ 860 000 km², of which roughly 30 % is sea (kept from the original anyway).

Our levels, in metres per pixel: L0 1.24 m, L1 2.5 m, L2 5.0 m, L3 9.9 m, L4 19.9 m, L5 39.7 m, L6 79.4 m.

What the original covers at each level:

- L6 everywhere;
- L5/L4 over Israel, Lebanon, southern Syria, northern Jordan and the Nile delta–Suez;
- L3 bands over Israel;
- L2..L0 at ~20 airbases/targets.

### Imagery

Recommended base: the ESA WorldCover Sentinel-2 2021 composite. Abbreviations in the table: S2 = Sentinel-2; STAC =
SpatioTemporal Asset Catalog; CDSE = Copernicus Data Space Ecosystem; MGRS = Military Grid Reference System; TCI =
true-colour image; GIBS = NASA's Global Imagery Browse Services.

| source | res. | coverage / date | licence | access | theatre size | verdict |
|---|---|---|---|---|---|---|
| **ESA WorldCover S2 RGBNIR composite 2021** (VITO) | 10 m (0.3″), 4 bands u16 | global land, yearly median 2020/2021, seamless | **CC BY 4.0** | AWS `s3://esa-worldcover-s2/rgbnir/2021/` (no account, HTTPS), 1°×1° COGs in EPSG:4326 with overviews (12000² → 750²) | **83 tiles, 43.5 GB** for 10 m; the 20 m overview ≈ ¼ by range reads | **recommended base** (built: `sentinel2`) |
| EOxCloudless (Sentinel-2 cloudless) **2016, 2017** | 10 m | global, colour-balanced, very clean | **CC BY 4.0** (per the WMTS capabilities) | WMTS `tiles.maps.eox.at/wmts/1.0.0/s2cloudless-2017_3857/default/g/{z}/{y}/{x}.jpg` (also EPSG:4326 layers) | z14 ≈ 200 k JPEG tiles ≈ 4 GB | good alternative; bulk harvesting a free WMTS should be agreed with EOX / throttled (used at z9 / z10 for the georeference) |
| EOxCloudless **2018–2025** | 10 m | global | **CC BY-NC-SA 4.0** (commercial licence from EOX) | same WMTS | same | the licence keeps it out of a GPL distribution; skip |
| Copernicus Sentinel-2 L2A (scenes) | 10 m | 5-day revisit, 2017– | Copernicus free, full and open ("Contains modified Copernicus Sentinel data YYYY") | AWS Element84 COGs / STAC (no account), CDSE (account) | ~100 MGRS tiles × TCI 100–200 MB ≈ 15 GB for one pass | more work: scene choice, seams between dates; the WorldCover composite already did it |
| CDSE Sentinel-2 quarterly cloudless mosaics | 10 m (global product 20 m) | 2023+ | Copernicus open | CDSE STAC/OData/Sentinel Hub (account) | similar | possible later (newer year) |
| Landsat 5/7/8/9 (USGS Collection 2) | 30 m (15 m pan) | 1984– | **public domain** | EarthExplorer (free account), Microsoft Planetary Computer (free), AWS (requester pays) | ~10 GB per pass | a **period-correct "1998" option** (Landsat 5 TM 1997–98: only the towns that stood by 1998), coarser, needs scene mosaicking |
| NASA Blue Marble NG / GIBS (MODIS/VIIRS) | 500 m / 250 m | global | NASA open, no restrictions | GIBS WMTS, direct files | tens of MB | only for a horizon ring outside the theatre |
| Esri World Imagery, Google, Bing, Mapbox | sub-metre | — | no offline / bulk use | — | — | **not usable** (§14.8) |
| Survey of Israel / govmap orthophoto | ~0.25–0.5 m | Israel | © State of Israel, use needs the Survey director's permission | govmap viewer | — | usable only with written permission (the open 2 m set: §14.2) |

**Sample check** (scratchpad, not committed): EOX 2016 and 2025 z13 tiles over Ramat David, and the 750² overview of
the WorldCover N32E034 COG.

- WorldCover is u16 reflectance ×10⁴ (R, G, B, NIR order, nodata 0 over open sea). It needs a tone curve (≈ ×0.07 →
  8 bit plus gamma) and comes out darker / greyer than EOX's balanced mosaic.
- EOX 2016 is bright and hazy, 2025 dark and saturated.
- **The original L4 over Israel (19.9 m) is sharp, aerial-looking and at least as good as 10 m Sentinel-2 at that
  scale.** The big win is outside the insets, where the original has only L6 (79 m): Sinai, Egypt, Jordan, Syria,
  Lebanon's east, Cyprus, the Saudi corner. S2 is 8× finer there.

### Elevation

Recommended: Copernicus DEM GLO-30. SRTM = NASA's Shuttle Radar Topography Mission; JAXA = the Japan Aerospace
Exploration Agency.

| source | res. | licence | access | theatre size | notes |
|---|---|---|---|---|---|
| **Copernicus DEM GLO-30** | 30 m | Copernicus DEM licence: free, redistribution allowed with attribution (Armenia/Azerbaijan excluded, outside our theatre) | AWS `copernicus-dem-30m` COGs, 1° tiles (no account); N32E035 = 44 MB | ~2.5–3.5 GB | DSM (buildings/trees); best quality; **recommended** |
| Copernicus DEM GLO-90 | 90 m | same | `copernicus-dem-90m`; N32E035 = 5.4 MB | ~0.4 GB | ≈ our L6 heights (79 m): little gain |
| SRTM 1″ (NASA) | 30 m | public domain | EarthData (account), OpenTopography | ~3 GB | voids in steep terrain; GLO-30 is better |
| ALOS AW3D30 (JAXA) | 30 m | free with credit | JAXA portal (account) | ~3 GB | alternative to GLO-30 |
| Mapzen/Tilezen Terrarium (AWS Open Data) | z≤15 (~30 m here, SRTM/GMTED/ETOPO mix) | open, attribution list | XYZ PNGs, no account (godotiles' default) | z12 ≈ 1 GB | easiest (godotiles code applies); has bathymetry (we keep the original sea) |

### Detail layers

Two extra open datasets help with masks and control points:

- **ESA WorldCover 2021 land cover** (10 m, CC BY 4.0, same bucket family): water / built-up / cropland masks for
  colour matching per class, and later for a texture-splat detail layer at L0..L2.
- **OpenStreetMap** (ODbL, the Open Database License):
  - Licence: rendered imagery may be any licence with "© OpenStreetMap contributors"; a derived *database* must stay
    ODbL. Fine for a user-side download.
  - Use: `aeroway=runway` ways for runway checks (used in §9 and world-scale.md §1.2); roads / rivers as
    an optional low-altitude overlay.
  - Access: Geofabrik extracts (Israel-Palestine, Egypt, Jordan, Lebanon, Syria, Cyprus; clip Saudi Arabia), a few
    hundred MB; or an Overpass query for just runways (small).

## 13. Plan, and what was built

The plan: modern colour nodes on land, in a 1998 palette by default, with the original winning where it has detail;
gameplay heights unchanged.

### 13.1 Levels and precedence

Planned:

- **Base**: ESA WorldCover S2 2021 composite (CC BY 4.0, seamless, open bucket, already EPSG:4326 like the
  original). EOX 2017 (CC BY) as an alternative source if its bulk use is agreed.
- New colour nodes at L3..L6 on land outside the original insets.
- **The original wins**: the L0..L2 airbase insets stay untouched (they are sharper, carry the runway fixes and match
  the mission objects); over the L4–L5 insets the original stays by default (1998 vs 2021 towns differ).
- **Sea**: the original sea wherever terraintype.dat says water (0x2/0x4 bits), so the drawn coast matches the
  gameplay water polygons (water = crash); modern pixels only on land.

Built (§3): one layer per region. Outside Israel, Sentinel-2 at L3. In Israel, the Survey of Israel 2 m at
L1, which also replaces the original's L3 regional cover. Airbases keep only their footprint, target sites their
inset. Sea: source water near terraintype.dat's water stays the original's.

### 13.2 Colour matching

Planned: two looks.

- **1998 palette** (detail transfer): `out = S2 · blur(orig) / blur(S2)` with the blur at L8-ish scale
  (~300 m–1 km). It keeps the 1998 overall colour and adds the 10 m detail, and inset borders need little
  feathering. Ratios per land-cover class (WorldCover) would keep fields from tinting towns.
- **Modern colours**: a global tone curve only (reflectance → sRGB, gamma ≈ 2.2, slight saturation), with the insets
  histogram-matched *to it* at their borders.

Built (§4): both looks, as separate layers, so the player picks the look; the ratio uses ≈ 500 m local
means over land pixels, without per-class ratios.

### 13.3 Seams

Planned: nodes composed coarse to fine (4-pixel margins, Lanczos to the node lattice), so neighbours match; a 300–500 m feather inside the inset edge;
mipmaps / BC1 per node as today. Built: §2 step 4 and §3 (240 m / 120 m feathers).

### 13.4 Airbases, runways, mission objects

Planned: the L0..L2 airbase insets untouched; at the bases only in L3+ (Egypt, Jordan, Syria, Lebanon, Saudi) the
georeference would use the OSM runways as control points so the painted runway sits under the mission's airbase.

Found instead: the game's bases lie kilometres from the real ones by design (georef.md §4), so the layers keep the
original at every game base, and the bases cannot be moved onto real imagery (§9).

### 13.5 Elevation (open)

- **Gameplay heights stay the original**: missions place objects at data heights, terraintype and runways, physics
  `height_at` = the drawn surface; "no elevation west of Suez" and the −557 m plane are kept, as in deviations.md.
- Phase 1 (safe, most of the visual gain): a **normal map from Copernicus GLO-30** per L3..L6 node (the godotiles
  lighting idea). Ridges and wadis are shaded at 30 m on top of the 79 m geometry; positions stay the same.
  Estimate: ~3 GB download, ~0.3–0.5 GB of normal nodes; 2–3 days.
- Phase 2 (a separate opt-in switch "Modern relief"): replace L3+ geometry with GLO-30, blended to the original within
  ~2 km of airbases / mission ground objects; snap ground objects to the surface; keep runways flat. Physics follows
  the drawn surface, so this changes gameplay slightly, hence opt-in. Estimate: 3–5 days.
- docs/graphics-research.md §3.3 rates the option against the other graphics work.

### 13.6 Setup step, disk, runtime switch

Built as `tools/setup-cli.sh --imagery <source>` → `iaf-imagery` (GDAL as a setup dependency; the WorldCover COGs
downloaded whole into `assets/source/imagery/sentinel2/`, read by range through `/vsicurl/` when the disk has no room),
layers in `assets/converted/imagery/<id>/` with a manifest that carries the attribution (§2,
§7). Nothing is committed; the user downloads the data. Disk: §7 and §8 (measured).

Runtime (§5): Graphics → MORE "Imagery Israel" / "Imagery outside Israel"; terrain.gd takes a node's
colour from the picked layer when the layer has it. Geometry already splits to L2 everywhere (`GEOM_MIN_LEVEL`), and
heights are untouched. The credits roll the attribution: "Contains modified Copernicus Sentinel data (2021) processed by
ESA WorldCover consortium; ESA WorldCover project 2021 (CC BY 4.0)".

### 13.7 Open questions

Answered by the build: both looks are offered (§13.2); the Israel layer replaces the L3 cover but not the site insets
(§13.1); WorldCover 2021 over EOX 2017; GDAL as the setup dependency.

Still open: the period-correct Landsat-1998 variant as a later option (§14.10 also lists SPOT 2/4).

## 14. High-resolution imagery sources: licence survey

This survey (checked 2026-10-01) finds the **sharpest imagery we may legally use** over the game's theatre. Key
results: the Survey of Israel's open 2 m aerial orthophoto covers Israel, and the CNES SPOT 5 archive (5 m, open
licence) covers the rest. All commercial basemaps (Google, Bing, Esri and others) are ruled out by their terms. The
full ranking is in §14.1, the recommendation in §14.10. It follows up the research (§10–§13), which picked ESA
WorldCover / Sentinel-2 at 10 m as the base. The rules for a usable source:

- **Theatre**: Israel, Sinai / Egypt incl. the Nile delta and Suez, Jordan, Lebanon, Syria, western Iraq, Cyprus.
- **Project**: an open-source game under the GPL (GNU General Public License).
- **Delivery**: the game downloads and converts it on the user's machine at setup. The original game never redistributes
  it. Modern IAF also shares its **converted** ground, with the sources' credits
  ([ground-package.md](../modern-iaf/docs/ground-package.md)); the raw sheets are not shared.
- **Access**: no "bring your own API key" step.

Built from it: the Survey of Israel 2 m layers (§8). SPOT 5 and the other sources are not started. The clauses are
quoted from the providers' own pages (links inline). This is not legal advice; where a clause is ambiguous, the text
says so.

Check sites used below:

- Ramat David (32.665 N 35.179 E)
- Tel Nof (31.839 N 34.822 E)
- Ramon (30.776 N 34.667 E)
- Rishon LeZion (31.96 N 34.80 E)
- Cairo West (30.116 N 30.915 E)
- Damascus / Mezze (33.477 N 36.223 E)
- Paphos (34.718 N 32.486 E)

### 14.1 Result in one table

Abbreviations in the table: res. = ground resolution; pan = panchromatic (one black-and-white band); B&W = black and
white; COG = Cloud Optimized GeoTIFF; WMTS = Web Map Tile Service; STAC = SpatioTemporal Asset Catalog (a search API for
scenes); WAF = web application firewall; RPC = rational polynomial coefficients (a sensor model for orthorectifying);
NC = non-commercial; OAM = OpenAerialMap; DLS = Cyprus Department of Lands and Surveys; S2 = Sentinel-2.

| rank | source | res. | where | dates | licence (short) | access | verdict |
|---|---|---|---|---|---|---|---|
| 1 | **Survey of Israel aerial orthophoto "2015, 2 m"** on data.gov.il | **2 m** colour | all Israel + West Bank + Golan (79 map sheets) | 2015 | **data.gov.il open licence**: copy, distribute, derive, commercial OK, credit the source | direct ZIP per sheet (no account); AWS-WAF bot challenge | **use — best legal high-res for Israel** |
| 2 | ESA WorldCover S2 composite / EOX S2 cloudless 2016–17 | 10 m colour | whole theatre | 2016–2021 | CC BY 4.0 | AWS COGs / WMTS | keep as base (built: `sentinel2`) |
| 3 | **CNES SPOT World Heritage** (SPOT 1–5 archive) | **5 m pan** (SPOT 5; 2.5 m "THR" pairs exist), 10 m pan SPOT 1–4, 10/20 m colour | whole theatre (1 810 SPOT 5 scenes touch Ramat David, 374 Cairo, 364 Damascus, 135 one Sinai point) | 1986–2015 (incl. **1997–98**) | **Etalab Open Licence 2.0** (≈ CC BY) | GEODES STAC API, free CNES account (a free login; no paid key); raw L1A — we orthorectify | **use for the rest of the theatre** (5 m modern-ish, or 10 m period-correct 1998) |
| 4 | **Declassified CORONA KH-4B** (USGS Declass 1) / CAST "CORONA Atlas" | **~1.8 m** B&W | very heavy Middle East coverage | 1967–72 | **public domain** (USGS); CAST's orthorectification aids CC BY-SA 4.0 | EarthExplorer (free account; $30/frame to scan unscanned film); CAST atlas download with RPCs | **use as an optional "historical" look** |
| 5 | Declassified KH-7 GAMBIT (Declass 2) | 0.6–1.2 m B&W | targeted frames only | 1963–67 | public domain | EarthExplorer | spot patches, if frames exist over our bases |
| 6 | Declassified KH-9 mapping camera (Declass 2) / KH-9 panoramic (Declass 3) | 6–9 m / 0.6–1.2 m B&W | mapping camera global; panoramic at USGS "primarily over the United States, Antarctica, and the Arctic Circle" | 1971–84 | public domain | EarthExplorer | mapping camera: meh; panoramic: probably no theatre frames at EROS |
| 7 | Cyprus Dept. of Lands and Surveys orthophotos (1963, 1993, 2014 10 cm, 2019) | ≤ 0.5 m | Cyprus (2019 covers the whole island) | 1963–2019 | INSPIRE metadata says "open licence"; OSM's JOSM list says "unclear license" | ArcGIS MapServer tiles (tile export disabled) | **ask DLS first**; then a nice Cyprus patch |
| 8 | Sentinel-2 super-resolution (ESA OpenSR **SEN2SR**) | 2.5 m (synthesised) | anywhere S2 is | any S2 date | code CC0; outputs = derived Copernicus data | run locally (GPU) | **an option only, not a recommendation** (it is learned upscaling) |
| 9 | Landsat 7 / 8 / 9 pan-sharpened | 15 m | whole theatre | 1999– | public domain | AWS / Planetary Computer / EarthExplorer | coarser than S2; only for a 1999 look |
| 10 | Maxar(Vantor) Open Data / OpenAerialMap | 0.3–0.8 m (sat), 2–10 cm (drones) | Beirut 2020; Hatay / Afrin / Azaz 2023; tiny drone patches in Israel | event dates | CC BY-NC 4.0 (Maxar), CC BY / BY-SA / BY-NC (OAM) | AWS / OAM API | not useful (wrong places, NC) |
| ✗ | Google Map Tiles (2D satellite, Photorealistic 3D), Bing / Azure Maps, Mapbox Satellite, Esri World Imagery + Wayback, Apple, Yandex, HERE, MapTiler | 0.15–1 m | everywhere | current | proprietary; bulk download, offline use and derivatives forbidden, key required | — | **not usable** (details §14.8) |
| ✗ | Copernicus Contributing Missions VHR (VHR2021/2024 mosaics) | 2–4 m | Europe (EEA39) incl. Cyprus | 2021, 2024 | eligible institutional users only; mosaic "only available as a web map service (WMS), and not for data download" | — | not usable |
| ✗ | Planet NICFI | 4.77 m | tropical forest belt only | 2015–2025 | non-commercial; program ended Jan 2025 | — | no coverage |
| ✗ | Satellogic EarthView, ALOS PRISM, Airbus OneAtlas / Pléiades, ESA third-party missions | 1–2.5 m | scattered chips / research-only / paid | — | gated or research-only | — | not usable |

**Recommendation (§14.10):**

- **Israel**: 2 m from the Survey of Israel open orthophoto (→ our L1/L2 everywhere in Israel).
- **Sinai / delta / Suez / Jordan / Lebanon / Syria / Iraq**: SPOT 5 pan-sharpened at 5 m (→ L2/L3).
- **Everywhere**: WorldCover 10 m as the seamless fallback and colour reference.
- **Opt-in "historical" layer**: CORONA KH-4B (1.8 m B&W) near selected bases.
- **Period-correct "1998" variant**: SPOT 2/4 (10 m pan, 1997–98) from the same SWH archive.

### 14.2 Survey of Israel (MAPI) 2015 aerial orthophoto, 2 m — data.gov.il  ★ best find

Key fact: a 2 m colour orthophoto of all Israel under an open, CC BY-like licence. The site's bot challenge makes the
download a manual browser step.

- **What**: the organisation "המרכז למיפוי ישראל" (Survey of Israel) publishes 79 datasets titled
  "תצלום אויר 2015 2 מטר - גליון <name>" ("aerial photo 2015, 2 m — sheet <name>"), one ZIP per 1:50 000 map sheet.
  - Found via the API of CKAN (the portal's data-catalogue software):
    `https://data.gov.il/api/3/action/package_search?q=תצלום&rows=200`.
  - Sheets include שפרעם / נצרת (Ramat David), גדרה / רחובות בנגב / ראשון לציון (Tel Nof, Rishon LeZion), מצפה רמון /
    הר ארדון / הר לוץ (Ramon), תל אביב, חיפה, באר שבע, אילת, מרום גולן, עין זיון, רמאללה, שכם, יריחו … i.e. **all of
    Israel, the West Bank and the Golan**.
  - Published 2017-11-01, metadata updated 2023-03-21.
- **Resolution**: 2 m, colour aerial photography (2015). That is finer than our L1 (2.5 m): the whole of Israel could
  get L1-level imagery; today only ~20 insets have it.
- **Licence**: the dataset carries no licence of its own, so the portal's default applies. Quoted from the data.gov.il
  terms of use ([data.gov.il/he/terms-of-use](https://data.gov.il/he/terms-of-use), read via a text proxy because the
  site sits behind a bot challenge):
  > "השימוש במאגרי המידע … אינו כפוף לתנאי השימוש, אלא לרישיון השימוש המובא להלן. ככל שלמאגר מידע מוצמד רישיון
  > שימוש השונה מהרישיון המובא להלן, יגבר הרישיון המוצמד"
  > (use of the datasets is governed by the licence below, unless a dataset carries its own licence)
  >
  > "רישיון זה מעניק לך רישיון עולמי, ללא תמלוגים, בלתי מוגבל בזמן ולא בלעדי לשימוש במידע"
  > (a worldwide, royalty-free, perpetual, non-exclusive licence)
  >
  > **"אתה רשאי להעתיק את המידע, להפיץ אותו, להעמיד אותו לרשות לציבור, לשדר אותו, לבצע שינויים טכניים במידע וליצור
  > ממנו יצירות נגזרות בכל מדיום או פורמט. אתה רשאי לעשות שימוש במידע באופן מסחרי ובאופן שאינו מסחרי."**
  > (you may copy, distribute, make available to the public, transmit, technically modify and create derivative works
  > in any medium or format; commercial and non-commercial use allowed)
  >
  > "בשימוש במידע, עליך לציין את מקור המידע." (you must credit the source)
  >
  > Forbidden: misleading / distorting presentation, unlawful use, privacy harm, implying access to identified data.

  What this means for us:
  - It is effectively CC BY. A GPL game may ship a downloader, and the user may convert the data. Modern IAF's
    converted ground is hosted this way, with the credit ([ground-package.md](../modern-iaf/docs/ground-package.md)).
  - Attribution: "Contains aerial photography © Survey of Israel 2015, via data.gov.il".
  - The licence text says changes apply from posting, and the version in force at download time governs. So the setup
    tool should record the download date.
- **Access**: direct, unauthenticated URLs, e.g.
  `https://data.gov.il/dataset/dc0b20a2-…/resource/0d1f45b4-…/download/bqt.zip`.
  - Sizes measured by range request: bqt 249 MB, hzf 240 MB, hmr 201 MB, bsh 328 MB → **~79 × ~250 MB ≈ 20 GB** for
    the country (estimate; all 79 together are 17.3 GB).
  - The site is behind CloudFront + AWS WAF. The first few `curl` range requests returned 206; after that every
    request got **HTTP 202 with a JavaScript challenge** (also for the HTML pages; the CKAN `/api/3/` JSON stayed
    open). So a plain scripted bulk download is unreliable.
  - Built (§8): the sheet list is committed (tools/imagery/mapi2015_sheets.tsv); the download uses
    curl with the WAF token the user's Firefox earned, else browser tabs; then the converter runs. The ZIPs hold
    GeoTIFFs on the Israeli TM Grid (EPSG:2039).
- **Caveats**:
  - The photos are from 2015, newer than the game's 1998: towns, roads and airbase shelters differ. See the "original
    wins" rule in §13.1.
  - data.gov.il has this 2015 set only. Searched: "אורתופוטו", "orthophoto", "תצלום", and the whole Survey of Israel
    organisation.
  - The newer govmap orthophotos (≈ 25–50 cm) remain "© State of Israel, use needs the Survey director's permission"
    (§12). We could ask for them, but a 2 m pack works without them.

### 14.3 CNES SPOT World Heritage (SWH) — SPOT 1–5, 1986–2015

Key fact: open-licence (Etalab 2.0) SPOT scenes cover the whole theatre, many times over, including 1997–98. They come
raw, so we must orthorectify them ourselves.

- **What / resolution**: the whole SPOT 1–5 archive.
  - SPOT 1–4: 10 m pan, 20 m multispectral.
  - SPOT 5: 5 m pan, 10 m colour, plus "THR" mode, where two 5 m pan scenes are combined to 2.5 m. The STAC items list
    `coupled_scenes_thr`, i.e. the pairs exist; the 2.5 m product itself is not distributed.
  - Scenes are 60 × 60 km.
- **Coverage**: GEODES STAC search (`https://geodes-portal.cnes.fr/api/stac/search`, no auth for search) returns, per
  point (Ramat David / Cairo / Damascus / a Sinai point):
  - SPOT 5 L1A: 1 810 / 374 / 364 / 135.
  - SPOT 4: 664 / 451 / 235 / 270.
  - SPOT 1–3: 469 / 251 / 179 / 148.

  Sample: `S5 HRG-1 2006-08-21`, 5 % cloud, covering Haifa–Jezreel (quicklook kept in the scratchpad). So **every part
  of the theatre has many scenes**, including 1997–98 SPOT 2/4 for a period-correct look.
- **Licence**:
  - GEODES: "la licence ETALAB Ouverte 2.0", requiring only a CNES credit
    ([geodes.cnes.fr — Les images SPOT scintillent dans Geodes](https://geodes.cnes.fr/les-images-spot-scintillent-dans-geodes/)).
  - SWH since June 2021: "simply create an account and agree to the terms of the ETALAB 2.0 licence"
    ([cartonumerique](https://cartonumerique.blogspot.com/2021/06/spot.html), [CNES SWH](https://regards.cnes.fr/html/swh/Home-swh3.html)).
  - Etalab 2.0 allows reuse, modification, commercial use and redistribution with attribution ("© CNES <year>,
    distribution SWH / Airbus DS" style credit). Fine for a GPL project and a user-side downloader.
- **Access**: a free CNES/GEODES account gives an API key; the download endpoint returns an error without it. This is a
  *free account*, with no payment or metering. Is that acceptable? Open question for the user; the alternative is the
  user logging in once at setup.
- **Effort**: the archive is **L1A (raw, no geometric correction)**. The L1C (orthorectified) SWH collections exist in
  GEODES (`THEIA_SWH-PHASE1_SPOT*_L1C`) but returned **0 items** over our points (France-centric so far). Our own
  pipeline would be:
  1. Orthorectify: SPOT DIMAP metadata + Copernicus GLO-30 DEM (digital elevation model) with Orfeo ToolBox (OTB;
     `otbcli_OrthoRectification`, supports SPOT 5), or GDAL with GCPs (ground control points).
  2. Pan-sharpen 5 m pan + 10 m colour (`gdal_pansharpen.py`).
  3. Colour-match to WorldCover.

  Scene choice per area (cloud, season, sun) is manual-ish. Size: ~60 × 60 km per scene, 12 000² pan; theatre land
  ≈ 600 000 km² → ~170–250 scenes per pass, **roughly 20–40 GB** download (estimate).
- **Quality**: 5 m pan is 2× sharper than Sentinel-2, and the content is 2015 or older (closer to 1998). Radiometry is
  older (8-bit, some striping). Colour from the 10 m MX (multispectral) bands after pan-sharpening is decent.

### 14.4 Declassified US reconnaissance imagery (USGS EROS) — the "period" look

Key fact: public-domain film from 1960–84 (USGS EROS = Earth Resources Observation and Science center). CORONA KH-4B
reaches 1.8 m over the Middle East; georeferencing it takes real work.

| set | system | years | ground res. | theatre | notes |
|---|---|---|---|---|---|
| Declass 1 (1996) | CORONA KH-1…KH-4B, ARGON, LANYARD | 1960–72 | KH-4B "6 feet" (1.8 m), KH-6 "6 feet" | **excellent** (CORONA is the standard archive for Middle East landscape archaeology) | panoramic film, stereo pairs |
| Declass 2 (2002) | KH-7 GAMBIT, KH-9 mapping camera | 1963–67 / 1973–80 | KH-7 "2 to 4 feet" (0.6–1.2 m); KH-9 MC "20-30 feet" | KH-7 targeted (military sites — possibly our bases); KH-9 MC broad | |
| Declass 3 (2011–13) | KH-9 HEXAGON panoramic | 1971–84 | "2-4 feet" | EROS subset "primarily over the United States, Antarctica, and the Arctic Circle" ([data.gov](https://catalog.data.gov/dataset/declass-3-2013-usgs-subset-of-hexagon-missions-kh-9-1971-1984)) | rest of the film at NARA (US National Archives) |

(MC = mapping camera.)

- **Licence**: USGS says "Data are **Public Domain**" (Declass 2 page) and, for Declass 3, "Imagery is public domain"
  ([Declass 1](https://www.usgs.gov/centers/eros/science/usgs-eros-archive-declassified-data-declassified-satellite-imagery-1),
  [Declass 2](https://www.usgs.gov/centers/eros/science/usgs-eros-archive-declassified-data-declassified-satellite-imagery-2),
  [Declass 3](https://www.usgs.gov/centers/eros/science/usgs-eros-archive-declassified-data-declassified-satellite-imagery-3)).
  Any use is allowed; credit "USGS EROS".
- **Access / cost**:
  - EarthExplorer needs a free USGS login.
  - Already-scanned frames download free at 7 µm (3 600 dpi) or 14 µm TIFF, 188 MB–1 GB per file.
  - Unscanned frames cost "$30.00 per frame" for an on-demand scan.
  - The machine-to-machine API needs an approved account.
  - Images "have not been georeferenced".
- **CAST CORONA Atlas** ([corona.cast.uark.edu](https://corona.cast.uark.edu/), Univ. of Arkansas):
  - Middle East focused: 279 missions / 2 214 KH-4B images.
  - Downloadable NITF **with RPC sensor models**, so GDAL can orthorectify with a DEM.
  - "licensed under CC BY-SA 4.0", credit "Center for Advanced Spatial Technologies, University of Arkansas/U.S.
    Geological Survey"; the site also says access is "for non-commercial use".
  - The CAST RPCs are the cheap way to get CORONA onto the map. The underlying pixels are public domain either way.
- **Fit**: sub-2 m black-and-white with film grain, from 1967–72 (Sinai under Israeli control, pre-1973 airfields).
  That is an earlier world than 1998, and a striking optional "historical recon" look for a few airbases / targets.
  Panoramic distortion and stereo convergence make georeferencing real work (RPCs or many GCPs per frame). It suits
  local patches only; it is not a theatre-wide layer.

### 14.5 Cyprus — Department of Lands and Surveys

Key fact: sharp orthophotos (incl. 1993) exist, but the licence is unclear; ask DLS before use.

- **Services**: ArcGIS services at `https://eservices.dls.moi.gov.cy/arcgis/rest/services/BASEMAPS` list:
  - `Imagery_Orthophoto_1963`
  - `Imagery_Orthophoto_1993` (period!)
  - `Imagery_Orthophoto_2014_10cm`
  - `Imagery_Satellite_2009_2013`
  - `Orthoimagery_2019_WebMercator` (tiled, 22 LODs — levels of detail; the extent covers the whole island)

  A z16 sample at Paphos airport loads fine. `exportTilesAllowed: false`.
- **Licence**: the INSPIRE geoportal record (the EU spatial-data catalogue) lists the use limitation
  "Ανοικτής Άδειας Χρήσης" (open licence) and no access restrictions. But JOSM (an OpenStreetMap editor) removed the
  layer in 2020 as "unclear license + server does not work"
  ([JOSM Maps/Cyprus](https://josm.openstreetmap.de/wiki/Maps/Cyprus)).
- **Action**: **Ask DLS** (one e-mail) before using. Cyprus is a small, mostly-sea part of the theatre anyway.

### 14.6 Sentinel-2 super-resolution (flagged option, not a recommendation)

Key fact: a model synthesises 2.5 m from 10 m Sentinel-2. The detail is learned, so it is listed as an experiment only.

- **ESA OpenSR / SEN2SR** ([github.com/ESAOpenSR/SEN2SR](https://github.com/ESAOpenSR/SEN2SR), code **CC0-1.0**;
  the diffusion model repo `opensr-model` has a custom licence): "super-resolve Sentinel-2 satellite imagery up to 2.5
  meters", designed for radiometric consistency with the 10 m input. The output is derived Copernicus data (free,
  credit "Contains modified Copernicus Sentinel data").
- **Why only an experiment**:
  - It is learned upscaling: plausible edges, sometimes invented detail (roads / field borders), especially in the
    diffusion variant.
  - The user dislikes AI upscaling of *art*. So it is listed only for areas where real imagery stops at 10 m (e.g.
    western Iraq, Jordan desert). The SPOT 5 real 5 m data covers those, so SR (super-resolution) is probably
    unnecessary.
  - It needs a GPU. Theatre-wide at 2.5 m is ~100 Gpx (gigapixels), so it would run only near airbases, if at all.
- Commercial SR (Gamma Earth S2DR3 1 m) is paid and closed: not considered.

### 14.7 Others checked

These sources were checked and rejected (or add nothing over the ones above):

- **Landsat 7 ETM+ / 8 / 9 pan**: 15 m, public domain (USGS). Landsat 7 1999–2003 is the closest "late 90s" colour
  source. It is coarser than Sentinel-2.
- **Maxar (now Vantor) Open Data Program**: "licensed under the Creative Commons Attribution Non-Commercial 4.0"
  ([AWS registry](https://registry.opendata.aws/maxar-open-data/)); events only. On OpenAerialMap over our bbox
  (bounding box):
  - Beirut port explosion 2020 strips (0.4–0.8 m; one strip reaches 32.4 N along 35.4–35.6 E).
  - Turkey–Syria earthquake 2023 (Hatay, Afrin, Azaz, 0.3 m) at the theatre's northern edge.

  Non-commercial is OK for a free game but incompatible with redistribution under the GPL. The places are wrong for us
  anyway.
- **OpenAerialMap** (`api.openaerialmap.org/meta?bbox=29.7,27.0,38.3,36.7` → 83 items): drone patches of a few
  hectares (Weizmann Institute, Yatir forest, Nahariya, Kfar Ruppin, Douma…), CC BY / BY-SA / BY-NC. Useless as a layer.
- **Planet NICFI**: "tropical forested regions between 30 degrees North and 30 degrees South", non-commercial, contract
  ended 2025-01 ([Planet NICFI FAQ](https://assets.planet.com/docs/NICFI_General_FAQs.pdf)). No coverage.
- **Copernicus Contributing Missions VHR (very high resolution)**: Europe only, for institutions; the public has no
  access.
  - VHR2021 mosaic: "only available as a web map service (WMS), and not for data download"
    ([CLMS](https://land.copernicus.eu/en/products/european-image-mosaic/very-high-resolution-image-mosaic-2021-true-colour-2m)).
  - VHR2024: for "Copernicus Services and Union Institutional Users, National Public Authorities, Union Research
    Projects, and International Organisations" ([CDSE](https://dataspace.copernicus.eu/node/4048)).
- **Satellogic EarthView**: CC BY 4.0, 1 m, but ~3 M scattered 384 m chips for ML (machine learning) training, gated on
  Hugging Face. Rejected.
- **ALOS PRISM 2.5 m**: closed (ESA third-party / commercial). JAXA's open AVNIR-2 ORI (orthorectified product) is 10 m,
  so it adds nothing.
- **Airbus OneAtlas, Pléiades, SPOT 6/7, ESA TPM (Third Party Missions)**: paid or research-proposal only.
- **USGS high-res orthoimagery / NAIP**: US only.
- Egypt, Jordan, Lebanon, Syria and Iraq: no open orthophoto programme found.

### 14.8 Commercial basemaps: why not

Every commercial basemap below forbids what we need. Common to all:

- An API key/token is required: either ours (embedded in a public GPL client and billed to us) or the user's
  (rejected).
- Caching is allowed only as a transient HTTP cache.
- Bulk download and derivative imagery are forbidden.

Our use (warp into the game frame, colour-match, blend with the 1998 photos, keep on disk) breaks each of these terms.

- **Google Maps Platform** (Map Tiles API: 2D satellite, Photorealistic 3D Tiles). [Terms §3.2.3](https://cloud.google.com/maps-platform/terms):
  > "(a) No Scraping. Customer will not export, extract, or otherwise scrape Google Maps Content for use outside the
  > Services. For example, Customer will not: (i) pre-fetch, index, store, reshare, or rehost Google Maps Content
  > outside the services; (ii) bulk download Google Maps tiles …"
  > "(b) No Caching. Customer will not cache Google Maps Content except as expressly permitted under the Maps Service
  > Specific Terms." (the [Service Specific Terms](https://cloud.google.com/maps-platform/terms/maps-service-terms) grant no
  > tile caching)
  > "(c) No Creating Content From Google Maps Content …"
  > "(e) No Use With Non-Google Maps. … Customer will not use the Google Maps Core Services with or near a non-Google
  > Map in a Customer Application."

  [Map Tiles API policies](https://developers.google.com/maps/documentation/tile/policies): "you must not pre-fetch,
  index, store, or cache any Content … You may not use Map Tiles API for any non-visualization use cases, such as: …
  Offline uses", and you must respect `Cache-Control`.

  Third-party renderers (Cesium etc.) are allowed for 3D Tiles with Google logo + attribution, and you "may overlay
  your own 3D objects on Photorealistic 3D Tiles". So *live streaming* of 3D Tiles into a Godot renderer is
  conceptually allowed, but only:
  - with a billed Google key;
  - with no disk cache beyond HTTP rules;
  - with Google branding on screen;
  - kept apart from our own (non-Google) 1998 map ((e)).

  Not compatible with this project.
- **Bing Maps / Azure Maps**: Bing Maps for Enterprise free (Basic) accounts ended 2025-06-30, and Enterprise ends
  2028-06-30. The successor is Azure Maps (`microsoft.imagery` tiles).
  [Microsoft Product Terms — Azure Maps](https://www.microsoft.com/licensing/terms/productoffering/MicrosoftAzure/MCA):
  - "Customer may not cache or store results delivered by the Azure Maps API for the purpose of scaling such Results …
    to serve multiple users, or to circumvent any functionality … including … map data tiles"
  - "Customer will not modify or create a derivative work based on Azure Maps"
  - "Customer may not, nor may permit end users to, replace maps from Azure Maps with maps supplied by any other
    mapping platform"
  - and notably "When using content licensed under or subject to an open-source license, Customer may not combine the
    use of Azure Maps … in a way that potentially compromises copyright protection."

  Rejected.
- **Mapbox Satellite**: [Product Terms (2026-07)](https://www.mapbox.com/legal/product-terms):
  - §1.9 "not scrape or systematically download Licensed Map Content … (v) not export, download, cache or store
    Licensed Map Content".
  - §2.8.1 allows an on-device cache, but "limited to thirty (30) days on the same device" and populated directly from
    the API.
  - §2.8.2 "Customer shall not use Mapbox's satellite and/or aerial imagery to improve the accuracy of or otherwise
    enhance any imagery".
  - §1.6 forbids tracing / deriving.

  The only legal shape would be streaming with a 30-day cache, with our token and our bill. Blending it into the 1998
  photos is arguably "enhancing imagery". Rejected.
- **Esri World Imagery (and World Imagery Wayback)**: item licence
  ([ArcGIS item](https://www.arcgis.com/home/item.html?id=10df2279f9684e4a9f6a7f08febac2a9)):
  "This work is licensed under the Esri Master License Agreement … Export: This layer is not intended to be used to
  export tiles for offline. If you would like to export imagery for offline use in ArcGIS applications, you may use
  the World Imagery (for Export) layer". That layer is for "offline use in ArcGIS applications and other applications
  built with an ArcGIS Runtime SDK", max 150 000 tiles per request. Wayback export follows the same rule.
  - Content: Vantor (ex-Maxar) Vivid 0.3–1.2 m, dates 2021–2025 at our sites (identify: Ramat David 2024-10-26, Tel Nof
    2024-12-24, Ramon 2021-02-22, Cairo West 2025-05-07, Mezze 2025-05-31).
  - The quality is what we'd want (a z16 sample at Ramat David clearly shows taxiways, hangars, buildings), but the
    terms rule it out.
  - Also: it is the godotiles default provider, see §11.
- **Apple MapKit / MapKit JS**: Map Data "may not be cached, pre-fetched, or stored … other than on a temporary and
  limited basis solely as necessary for your use of the Apple Maps Service"; Apple platforms / web only. Rejected.
- **Yandex Maps API**: free tier "You may not store the data you receive from the API"
  ([terms of free use](https://yandex.com/dev/commercial/doc/)); for web/apps open to all; logo always visible.
  Rejected.
- **HERE**: "Satellite Imagery is made available for online use and viewing only and may not be downloaded or
  otherwise extracted for offline use in any capacity" ([HERE general content supplier terms](https://legal.here.com/terms/general-content-supplier/terms-and-notices/)).
  Rejected.
- **MapTiler Satellite**: [terms](https://www.maptiler.com/terms/): "You may not resell or redistribute … our Products",
  "you may not produce commercial derivative works … to improve the accuracy of other satellite imagery", and
  "It is expressly prohibited to manipulate or modify map content, in the form of vectors, pixels or underlying
  metadata". Warping / colour-matching is modifying pixels. Rejected.

Side note — Israel resolution: until 2020 the US Kyl–Bingaman Amendment capped US-sourced imagery of Israel at 2 m.
NOAA moved the cap to 0.4 m in June 2020. That is why commercial basemaps of Israel only became sharp after 2020, and
why a 2 m national orthophoto was "the best public" for years.

### 14.9 Quality / size comparison at our levels

The table shows, per source, the finest game level it can feed and the download / disk cost (WB = West Bank,
Gpx = gigapixels).

| source | native | best game level it can feed | theatre part | download | on disk (converted) |
|---|---|---|---|---|---|
| Survey of Israel 2015 | 2 m | **L1 (2.5 m)** | Israel, WB, Golan (~28 000 km²) | 17.3 GB (79 ZIPs) | estimated L1 ≈ 4.5 Gpx → ~1.2–1.5 GB JPEG nodes, + L2/L3 ≈ 0.4 GB; measured ≈ 2.4 GB per look (§8) |
| SPOT 5 pan-sharpened | 5 m | **L2 (5 m)** / L3 | rest of the land (~600 000 km²) | ~20–40 GB (est., per pass) | L3 everywhere ≈ 2.5 GB; L2 everywhere ≈ 10 GB (or L2 only within ~30 km of bases) |
| SPOT 2/4 (1997–98) | 10 m pan / 20 m colour | L3 | whole theatre | ~20 GB | ~2.5 GB |
| WorldCover / EOX | 10 m | L3 | whole theatre | 11–43 GB (COG ranges) | 0.8–3 GB |
| CORONA KH-4B | ~1.8 m B&W | L1 | selected bases | ~0.3–1 GB per frame | small (patches) |

The original's L4 (19.9 m) over Israel is already sharp. The visible wins:

- Survey of Israel set: **L3→L1 everywhere in Israel** (low-level flying between bases).
- SPOT 5: **L6 (79 m) → L2/L3** over Sinai, Egypt, Jordan, Syria.

### 14.10 Recommendation

Use these sources, in this order of priority:

1. **Israel (incl. West Bank, Golan): Survey of Israel 2015 2 m** (open licence, credit "© Survey of Israel").
   Built (§8): the sheets download into `assets/source/imagery/mapi2015/`, and `iaf-imagery
   mapi2015` converts them through the georeference warp into L1 nodes and coarser. The airbases keep their
   footprint and the target sites their inset; the original's L3 regional cover is replaced (§3).
2. **Rest of the theatre: SPOT 5 (SWH, Etalab 2.0), 5 m pan + 10 m colour, pan-sharpened**: the best low-cloud scene
   per area, 2003–2012, orthorectified with OTB/GDAL + GLO-30, colour-matched to WorldCover. Needs a free CNES account
   (open question: acceptable as a one-time setup login?). Feeds L2 near bases / targets, L3 elsewhere.
3. **Fallback / colour reference everywhere: WorldCover S2 10 m** (built outside Israel). It fills gaps (clouds, missing
   SPOT scenes) and is the colour target for both packs.
4. **Optional "Historical recon" layer: CORONA KH-4B 1967–72** (public domain; CAST RPCs), B&W, over a handful of
   airbases and targets. Cheap to try on one base (Ramat David or an Egyptian base) before committing.
5. **Optional "1998" variant**: SPOT 2/4 1997–98 at 10 m from the same SWH pipeline (period-correct towns).
6. **Rejected**: Google / Bing / Azure / Mapbox / Esri / Apple / Yandex / HERE / MapTiler (terms), CCM (Copernicus
   Contributing Missions) VHR (eligibility), NICFI (coverage), Maxar open data (places, NC). **Maybe later**: Cyprus
   DLS 2019 after an e-mail confirming the licence; SEN2SR only as an experiment.

Open questions for the user:

- (a) Free-account downloads (CNES GEODES, USGS EarthExplorer): OK as a one-time setup step, or manual-download only?
- (b) Answered by the build: the 2 m imagery fills around the airbase footprints and target-site insets (§3).
- (c) Is it worth an e-mail to Cyprus DLS (licence) and to the Survey of Israel (newer orthophoto for a free
  non-commercial game)?
- (d) Which default outside Israel: SPOT 5 "modern-ish 5 m" or SPOT 2/4 "1998 10 m"?

Scratchpad samples (not committed): Esri z13/z16 at the five sites (comparison only), EOX 2017 z13, Cyprus 2019 z16/z18,
SPOT 5 2006 quicklook over Haifa–Jezreel.
