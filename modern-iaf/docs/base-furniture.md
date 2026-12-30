# What stands on the airbases

This page describes the buildings, shelters, parked jets and vehicles that Modern IAF stands on its airbases: where
each one's place comes from, the data file, and how the game draws it. Ramon (LLRM, the Sufa's home base) was filled
first (2026-11-19); the user approved its look the same day: "A64 approved, do it for all air bases". Hatzerim (LLHB),
Nevatim (LLNV), Ramat David (LLRD) and Tel Nof (LLEK) followed the same day by the same method (§2.1).

Terms: HAS = hardened aircraft shelter; S2 = Sentinel-2 (the ESA satellite pictures, 10 m); OSM = OpenStreetMap;
"inferred" = our own reasoning.

The user's words (17 November 2026, [research/models-catalogue.md](research/models-catalogue.md) §7): "fill the base
with hangers and building and other airplanes"; "for bases, look on air photos of the bases and try to put things as in
reality"; parked aircraft use the flying jets' models ("why not just use the same models").

## 1. The sources

- **Imagery.** The Survey of Israel 2015 photo paints Ramon over with desert ([airbases.md](airbases.md) §6), so the
  only picture of the base is Sentinel-2 at 10 m (ESA WorldCover 2021 composite, CC BY 4.0[^wc]), already in
  `assets/source/imagery/sentinel2/`. A shelter is 2 to 5 pixels there. Places hold to about 10 m; kinds, doors and
  heights are inferred. Jets, vehicles and blast walls cannot be seen.
- **OpenStreetMap**[^osm] (the scenery step's extract `israel-and-palestine-260101.osm.pbf` and the airbases step's
  Overpass answer): 25 `building=yes` ways (mostly 21–29 m squares in the north-east dispersal), the 7 "hangars" of a
  fenced compound north of 07L/25R, the base's fence (`barrier=fence` on the aerodrome way), 45 helipads (the Apache
  lines; nothing stands there: the sim has no helicopter model).
- Microsoft's building footprints have none on the base.

The other four bases, from the same kinds of source:

| base | picture | OpenStreetMap buildings inside the outline | Microsoft footprints |
|---|---|---|---|
| Hatzerim | Sentinel-2 (the 2015 photo shows desert there) | 21 hangars (the airbase file's) | 1 |
| Nevatim | the Survey of Israel 2015 photo, 2 m[^soi]: at the survey (2026-11-19) Sentinel-2's tile `N31E035` was not on disk | 17 hangars, 11 bunkers, 11 buildings, 65 houses | none |
| Ramat David | Sentinel-2 (the 2015 photo shows fields) | 505 buildings, 25 bunkers, 22 munitions bunkers, 14 hangars | none |
| Tel Nof | Sentinel-2 (the 2015 photo shows fields) | none | none |

## 2. The survey

`tools/modern-iaf/base_survey/` (run with `python3 -I`, with `D` set to the survey's work folder that holds the
extracts): `blobs.py` finds bright objects against the ground within 90 m in S2, `survey.py` crops them with the OSM
layers, `blobplot.py` numbers them, `rows.py OUT` writes the rows and checks them against the taxiways and the AI's
taxi paths. `s2:<n>` in a row is that survey's object number.

What it found at Ramon:
- 10 bright roofs at the ends of the loop taxiways (S1–S10): one shelter per loop, its door toward the loop 22–34 m away;
- 10 more bright roofs off the mapped taxiways (S11–S20), shelters by size (inferred);
- the 13 OSM squares of the north-east dispersal (S21–S33), two with a bright roof: shelters, several earth-covered
  (inferred: not bright);
- the 7 OSM "hangars" of the alert compound (S34–S40), with two fence rings, 3 gates and its own runway link: alert
  shelters (inferred);
- 6 large OSM buildings and 4 large bright roofs in the technical area: hangars (H1–H10);
- a walled compound midfield between 07R/25L and the parallel taxiway with a bright roof: the tower (T1, inferred;
  OSM and the airbase file have no tower);
- 14 smaller buildings (B1–B14), a 370 m roof line beside the helipads (the sunshade U1).

### 2.1 The other bases

`prep.py ICAO OUT_ROOT` cuts each base's inputs from files on disk: Sentinel-2 at 10 m and the 2015 photo at 2 m in
UTM 36N, and the OSM extract's buildings, roads and gates. `gen.py` writes the rows by Ramon's rules
(`BASE=<icao> D=<folder>`; `plot.py` draws them on either picture to check by eye):
- the airbase file's hangars and shelters: one under 12 m long is left out; a long narrow one (over 2.5 times as long
  as wide, up to 30 m wide) is a sunshade over a parking row; one up to 40 × 34 m is a shelter with its door toward
  the nearest pavement; a larger one is a hangar with its doors in the end toward the pavement;
- OSM's other buildings: a bunker (8–45 m) is an earth-covered arch; a large one by the pavement (over 45 m, over
  1,500 m²) is a hangar; the rest are buildings;
- `blobs`: S2's bright roofs at a taxiway's dead end are shelters, the door toward the end (as Ramon's loop ends). Most
  of these roofs are one 10 m pixel (12 of Hatzerim's 13, 7 of Tel Nof's 8): weak evidence, held up by the place at a
  stub's end;
  `roofs` (Hatzerim, Tel Nof, where OSM maps few buildings): also S2's other bright roofs 30–120 m from the pavement, at most 3 times as long as wide;
- placed by eye at 1.3 m a pixel (`manual/<icao>.json`): Tel Nof's shelter row north-west of 15R/33L and the large
  roofs of its technical area, five roofs of Hatzerim's technical area, 19 roofs of Nevatim's technical area on the
  2015 photo;
- the tower: the airbase file's (Nevatim's only);
- the home jets in up to 12 shelters by the taxiways (at least 16 m deep and wide), every second one by distance,
  nose out;
- the ramp vehicles beside the player's first spot, on the side away from the other spots; the fence along the
  outline;
- a row that fails the checks of §4 is left out (with a jet in that shelter), and so is a building or shelter whose
  footprint reaches over a taxiway (23 m wide, inferred) and a building on an apron.

What it found, by base:

| base | shelters | hangars | sunshades | buildings | parked jets | tower |
|---|---|---|---|---|---|---|
| Hatzerim | 14 | 4 | 14 (the long roofs between the taxiway stubs north of 10L/28R) | 5 | 4 Sufas, 5 Ra'ams | an invented place |
| Nevatim | 10 | 9 | 5 | 95 | 5 F-35I | the airbase file's |
| Ramat David | 53 (22 of them munitions bunkers) | 4 | 6 | 399 | 4 Baraks | an invented place |
| Tel Nof | 13 | 7 | 0 | 47 | 7 Bazes | an invented place |

The squadrons are sourced ([airbases.md](airbases.md) §3): 69 flies the Ra'am from Hatzerim, 133 and 106 the Baz from
Tel Nof. Which shelter holds which jet is inferred. The Bazes wear the two squadrons' own numbers in turn
(`f15c.tail.json` `bases`). A jet whose shelter is a start spot gives way to it (§3).

**The towers of Hatzerim, Ramat David and Tel Nof stand at invented places** (2026-12-30): rows T1, `source`
`inferred`, not the real towers' positions. Each was picked from the game's own layout alone: open ground beside a
group of the base's buildings, at least 200 m from a runway's centre line and 60 m from a taxiway's, 80 m or more from a
start spot, facing the nearest runway.

## 3. The data: `modern-iaf/data/furniture/<icao>.json`

One file per base, `{"icao", "survey", "frame", "footnotes", "rows": [...]}`. Each row:

| key | what |
|---|---|
| `ref` | the row's name (S1, H1, J1...) |
| `kind` | `shelter`, `hangar`, `building`, `tower`, `sunshade`, `fence`, a jet (its aircraft definition's id: `f16i`, `f16` the Barak, `f35i`), `gpu`, `fuel_truck`, `extinguisher`, `tug` |
| `lat`, `lon`, `heading` | WGS-84, true heading in degrees: a shelter's door, a hangar's or building's long side, a jet's nose |
| `size_m` | [along the heading, across] in metres |
| `along` | `"boundary"` for the fence: it runs along the airbase file's `boundary` |
| `tag` | a building's OpenStreetMap tag where it says more than `yes`: `house` (65 at Nevatim), `roof`, `garage` (2 each at Ramat David); a tower's own shape (`hatzerim`, `ramat_david`, `tel_nof`; §5); compiled into `airbases.json` |
| `source`, `osm`, `id`, `note` | `s2`, `soi` (the 2015 photo), `osm` or `inferred`; the OSM way; the survey's object; why it stands there |

The folder is its own: `data/furniture` is an input of the `sim-terrain` stamp (the shelters' pads are graded flat
into the bases' ground, `sim_terrain::grade_base`) and of the `sim-airbases` stamp, not of the scenery or the missions
(`crates/iaf-setup/src/stamp.rs` `sim_io`). A changed furniture file re-grades the theatre's height nodes only:
the files' hash is in its `grade.txt` (`sim_terrain::grade_text`).

Ramon's 83 rows: 40 shelters, 12 parked Sufas (10 in the loop-end shelters, 2 in the alert compound, each at its
shelter's middle, nose out), 10 hangars, 14 buildings, the tower, the sunshade, the fence, and by the player's
shelter S2 a ground power unit and a fire extinguisher inside, a fuel truck off its left wall (inferred; until
2026-11-19 beside the apron row the jets started on); a tug stands outside the alert shelter S35.

A start spot in a shelter (parking.json `shelter`, [airbases.md](airbases.md) §5) takes the shelter's place: the
parked jet of that shelter is left out when the base is compiled (`sim_bases::base`). At Ramon the Sufas start in
S2, S3, S1 and S5, so their parked jets J2, J3, J1 and J5 do not stand; the other eight do. The same holds at
Nevatim, Ramat David and Tel Nof for their start shelters ([airbases.md](airbases.md) §5).

## 4. Compiled: `iaf-sim airbases`

`sim_bases::files` reads the furniture file beside the airbase file; `base` puts each row in the frame (UTM 36N, the
grid heading) as `sim_bases::Item`. `airbases.json` gets each base's `furniture`: [{`kind`, `at`, `heading`, `size`}]
or for the fence {`kind`, `line`} ([data-formats.md](data-formats.md) §12).

A building or hangar whose rectangle reaches over a taxiway's width is cut back on that side until it is clear
(`clear_of_taxiways`: at Ramat David one 138 × 46 m building, two hangars and two small buildings, at Hatzerim one
hangar); the furniture file keeps OpenStreetMap's outline.

Each shelter's pad and 20 m of concrete before its door join the base's shelters' pads (`SHELTER_APRON_M`): the mask
draws them as apron and `terraintype.dat` flags them paved, so the door's apron meets the loop taxiway.

`sim_bases::tests::the_furniture_stands_clear` checks every base: its shelters load, every footprint stands over 40 m
from a runway's edge, over 25 m from the departure from each parking spot (the ramp vehicles 5 m), and every shelter
stands on its pad.

## 5. In the game

`shared/terrain/base_furniture.gd` builds the nearest base's furniture once the ground under it has loaded
(`airbases.gd`, as the taxiway signs). Every shape is our own, in vertex colours with one material (the shelters with a small shader of their own whose
lamps glow):
- a shelter (one mesh per footprint size, built in metres, so nothing in it is stretched): a buried arch, as the
  IAF's shelters at Ramon and Uvda (built 1979–1982, ten complexes of six at each base): precast concrete walls under a
  cast arch, the arch's steel form left in place as its liner, backfilled with earth, with blast doors in front and an
  exhaust flume at the back[^usace]. In the game the earth ends at the footprint's sides at the ground, steep there, and
  runs 2.4 m over the liner's crown, in an ochre near the ground's; shelters standing side by side keep their earth
  out of each other. The liner stands 0.9 m inside the footprint's sides; its crown is 0.4 of the shelter's width
  less 0.9 m high (8.7 m in a 24 m shelter; a TAB-VEE is about 22 m wide and 8.5 m high: inferred for the IAF's), on
  straight side walls 0.15 of the width high (3.6 m in a 24 m
  shelter; Uvda's walls stand about that high in the photos[^bf2019]). Its back is a 1 m concrete wall across the
  arch with the exhaust's opening right of the middle (seen from the door), 3.5 m wide and 4 m high where the arch allows (2.5–3.8 m high in the shelters up to 17 m wide), as the back
  walls in the photos from Uvda and Nevatim[^bf2019][^nv2017][^has]; outside, the earth slopes down behind it (0.8 m
  back for each metre down, inferred) and the opening's outlet is a concrete face between two wing walls (inferred:
  no photo of a shelter's back from outside was found). Across the front
  stands a flat sand-coloured headwall, from the ground to 0.3 m over the earth's crown, as wide as the earth or the
  leaves' pockets, with the door's opening: 0.64 of the width, at least 13.8 m (an F-15I's span with room) where the
  liner allows; its flat head 0.3 m under the liner at its sides, 7.0 m in a 24 m shelter. Where that head would be
  under 5.8 m (the shelters under about 21 m wide) the opening has no head and follows the arch, so a jet's fin
  passes. The two concrete leaves stand slid open before their pockets, under a track beam, with the rails in the
  ground. These follow the IAF's shelters at Uvda and an F-16I's shelter of the flight test centre: a flat
  sand-coloured front with a rectangular opening, thick concrete leaves, rails in the floor and a yellow lead-in
  line[^uvda][^bf2017][^idf2010]. A lamp hangs over the door.
- a shelter's inside (drawn out to 4 km from the middle of the shelters of its size, no shadow): a dark ribbed steel
  liner (each other 0.6 m rib turned a little; dark steel or dark concrete in every photo: Uvda's, Nevatim's and the
  others[^bf2019][^nv2012][^nv2017][^idf2010][^has]), two rows of lamps hanging on cords under the roof, a shade
  lit beneath (lit: the shader's emission; pendant lamps in every photo), and two shadowless lights under the roof
  that reach the floor and the jet but not the ground beside the walls, shown within 90–110 m of the camera (in
  practice the one shelter the camera is in or before). Under the roof the open sky's blue ambient light gives way to
  a near-grey daylight of the hour (`light_insides`; its strength and colour are inferred): the walls and the floor
  take it in their shader, and a reflection probe in each of the six shelters nearest the camera, within 400 m, gives
  it to the jets there, whose shine mirrors the inside and a bright doorway. So the paint of a jet in a shelter,
  parked or the player's, has its colours of the open air. The lamps cast no shadows, so a soft dark sheet lies on the
  floor under each jet, the parked ones and those of the flight while they stand inside (`shade_jets`); it fades as a
  jet rolls out through the door, where the sun gives the jet its own shadow.
  A sealed floor carries a red and white hatched band 3 m deep
  across the floor inside the door (Uvda's band across the door, Nevatim's hatched boxes by the nose
  wheel[^bf2019][^nv2017]), a yellow lead-in line from the back out 12 m over the door's apron, a nose wheel stop
  bar 4.5 m ahead of the middle and white lines for the wing tips' lane. By the walls stands the ground equipment: a
  tool cabinet, a work bench and a wheeled extinguisher on the left; the ground power cart, the nitrogen cart and a
  maintenance stand on the right; a fire-hose cabinet each side on the headwall (§5.1). The equipment's choice, the lamps' places and the
  markings' sizes are inferred. The equipment stays out where the arch is under 2.6 m high 5.3 m from the middle
  (clear of the wing tips);
- a shelter leans with the plane of the ground under it, its floor 1.5 cm over the ground's highest point there
  (`_on_ground`): the bases' ground is smooth, not level (it slopes by up to 3.5 % at Ramon, 1.4 % at the other
  bases). So the floor covers the ground from wall to wall and meets the apron at the door within 8 cm. The jet
  parked in it leans with it, its wheels on the floor;
- the buildings and hangars (`crates/iaf-avionics/src/scenery/base_buildings.rs`): one mesh a base in the towns' format,
  drawn by the towns' material with its wall textures and its windows lit at night. The footprint decides what a
  building is, its place's seed chooses between likes, so a building always looks the same (all inferred: OpenStreetMap
  gives a footprint and at most a tag):

  | building | footprint | shape |
  |---|---|---|
  | hut | up to 60 m² | one storey |
  | barrack | up to 10 m wide, twice as long | one storey, a tiled or sheet pitched roof |
  | block (offices, quarters) | long, or up to 400 m² | 1–3 storeys, a flat roof with a parapet and its plant |
  | workshop | from 250 m² | roller doors, a band of high windows, a low pitched roof |
  | store | from 900 m² and 16 m wide | a sheet-metal hall with tall doors |
  | house, garage, roof | by the `tag` | a family house, a garage, a roof on posts |
  | hangar | the row's kind | walls to 10 m, a low gable to 13 m, a door in the front end |

  Walls are weathered plaster, concrete or sheet metal; sheet metal is lighter than the towns' walls on its side away from
  the sun (`sheet_light`). No open photo shows a base's buildings close by: the colours
  follow distant views of Ramat David and a grey sheet-metal shed at Tel Nof[^rd2019][^tn2019];
- the towers of Hatzerim, Ramat David and Tel Nof: each its own shape by its `tag` (`base_buildings::TOWERS`), built in
  Rust in the buildings' mesh, with no draw call of its own (§6). Shape and paint follow one or two
  photos of the real tower; every size is estimated by eye:

  | tower | shaft | cab | roof |
  |---|---|---|---|
  | Hatzerim[^twr-hz] | square, beige, a row of windows under the gallery, a low building beside it | glass, corners slightly cut, leaning out | 13.9 m, a mast to 21 m |
  | Ramat David[^twr-rd] | cut corners, beige, widening to a grey concrete band, in a low building | eight-sided, green glass, leaning out | 21.2 m, a mast to 26 m |
  | Tel Nof[^twr-tn] | a brown concrete block, three rows of four windows and a ribbon of them above | eight-sided, dark glass, leaning out | 21.2 m, a mast to 30 m |

- the towers of Ramon and Nevatim: a low building, a shaft and a glass cab at about 18 m (inferred);
- the sunshade: a 5.5 m roof on posts every 15 m; the fence: 2.4 m of grey mesh on posts every 6 m, see-through;
- the ramp vehicles: a power cart, a fuel truck, a wheeled extinguisher and a tow tractor (§5.1);
- a parked jet (kind = an aircraft definition's id): the flying jet's model (`jet_model`: the definition's `model`,
  else its detailed model, else `<id>.gltf` in its folder), each with its own tail number (docs/aircraft-models.md §1.6).
  Every surface is merged into one with one material a type. Its paint is one sheet: the picture that covers the most
  of the model at 1,024 px, up to four others (the gear's, the F-35I's roundels) at 512 px; the rest is a colour per
  vertex. The jet is pitched until its nose wheel and main wheels touch the floor, as the flying jet sits. It has two
  copies: 14,700 to 20,900 triangles near, 4,100 to 5,500 from about 130 m, the wheels in both. The cockpit,
  the seats and the pilot, hidden by the dark canopy, and the empty pylons are left out. It casts no shadow (§6); a
  soft shade lies on the floor under it. Made on a worker thread from the model file's data when the mission page aims
  the preload (docs/rendering.md §1.6).

One MultiMesh per kind but the jets and the ground equipment (a node each, so each takes its near or far copy), and the shelters two per
footprint size (the shell; the inside): the whole base is a few dozen draw calls (Ramon has 11 shelter sizes, Ramat
David 13), and one more for each piece of ground equipment within 300 m. The buildings show out to 15 km, the jets to 4 km, the ground equipment to 300 m, the fence to 2.5 km. Nothing collides: the
flight model does not know them.

At night (Night lights = Detailed, `airbase_lights.gd`) a sodium lamp shines over each shelter's door and a red
obstruction light stands on the tower and on each hangar's ridge (inferred), with the base's other lights.

### 5.1 The ground equipment

One file, `shared/extra/models/ground_kit/ground_kit.glb`, holds every piece twice: `<name>` up to 45 m from the camera
and the simpler `<name>_far` from there to 300 m (`base_furniture.gd` `KIT_NEAR`, `KIT_FAR`). They share one material:
a 2,048 px colour sheet and a 1,024 px sheet of occlusion, roughness and metal. They are our own models, shaped and
painted after photographs:

| piece | type | triangles near / far | after |
|---|---|---|---|
| `fuel_truck` | the U.S. Air Force's R-11 refueller on an International WorkStar cab. No open photo shows the IAF's own fuel truck: the type is inferred. The IAF has a sweeper on that cab; the olive is its bomb lift truck's | 7,426 / 2,318 | [^kit-r11][^kit-r11b][^kit-sweeper][^kit-lift] |
| `gpu` | an AM32A-60 type power cart, the common one for these jets (inferred for the IAF), in the tan of the IAF's cooling carts | 3,490 / 666 | [^kit-gpu][^kit-cool] |
| `extinguisher` | a wheeled flight-line extinguisher, red as the extinguishers in the IAF's shelters | 3,816 / 388 | [^kit-ext][^kit-tug2] |
| `tug` | the IAF's Clark CT-40 tow tractor | 2,862 / 878 | [^kit-ct40] |
| `stand` | the IAF's yellow and white maintenance platform | 782 / 200 | [^kit-stand] |
| `nitrogen_cart` | a NAN-4 type servicing cart (inferred for the IAF) | 4,170 / 860 | its general form |
| `tool_cabinet`, `bench`, `hose_cabinet` | common ones (inferred) | 674 / 38, 912 / 110, 674 / 176 | their general form |

No open photo shows Hebrew on such equipment, so its few labels are English. The file is built with Blender:
`blender -b --factory-startup --python-exit-code 3 -P tools/ground_kit/equipment.py -- <out.glb>`, its painted labels by
`tools/ground_kit/decals.sh`. It is committed, so setup builds and downloads nothing for it. Pictures:
`modern-iaf/tests/_ground_kit_shot.gd`.

## 6. Pictures and cost

Before and after, from the same cameras, day and night, beside the Sentinel-2 picture: the approvals page, section
"Ramon filled"; the other four bases (a shelter by day and at 22:00, the base from 450 m, the render over the picture)
the same page, item A64.

The cost on the Linux laptop's Intel Iris Xe (default settings, a 1920 × 994 window, GPU time, the median of 12
frames, two runs each, 2026-11-19), against main with the same airbase data:

| camera | before | after |
|---|---|---|
| on the ground before a loop-end shelter | 12.8 ms, 440 draw calls | 10.9–13.6 ms, 462 draw calls |
| 450 m up over the technical area | 23.5–23.9 ms, 289 draw calls | 24.7–24.9 ms, 311 draw calls |

The other four bases, the same way (2026-11-19, 1600 × 900, the median of 300 frames, two runs each), with the
furniture shown and hidden in the same run (the pads and lamps stay in both):

| base | camera | hidden | shown | draw calls |
|---|---|---|---|---|
| Hatzerim | before a shelter | 12.4–12.5 ms | 12.8–13.2 ms | 868 → 887 |
| Hatzerim | 450 m up | 26.9 ms | 27.8 ms | 1,085 → 1,112 |
| Nevatim | before a shelter | 15.1 ms | 14.1 ms | 382 → 401 |
| Nevatim | 450 m up | 25.1–25.2 ms | 25.4–25.5 ms | 566 → 589 |
| Ramat David | before a shelter | 17.0–17.1 ms | 15.5–16.7 ms | 454 → 477 |
| Ramat David | 450 m up | 25.5–26.9 ms | 26.1 ms (one run 32.7 ms) | 824 → 851 |
| Tel Nof | before a shelter | 14.7–15.9 ms | 15.2–17.1 ms | 488 → 498 |
| Tel Nof | 450 m up | 27.3–29.5 ms | 27.5 ms (one run 37.1 ms) | 707 → 727 |

The furniture costs up to about 1 ms (Hatzerim from the air); the other differences are within the runs' spread.

The hardened shelters (2026-12-03): the GPU time with the base's shelters shown and hidden in the same run (their
lights included), default settings, 1600 × 900, the median of 300 frames, two runs each, against the arch before them:

| base | camera | the arch before | the shelters now | draw calls added |
|---|---|---|---|---|
| Ramon (11 sizes) | 45 m before the start shelter's door | −0.4 to +0.3 ms | +0.7 to +1.5 ms | 5 → 39 |
| Ramon | 450 m up, 300 m behind the start shelter | −0.3 to +1.2 ms | +0.8 to +1.6 ms | 5 → 28 |
| Ramat David (13 sizes) | 45 m before the start shelter's door | −0.1 to +2.2 ms | −0.7 to +0.1 ms | 5 → 6 |
| Ramat David | 450 m up | −0.6 to +0.1 ms | +0.5 to +0.7 ms | 5 → 21 |

The shelters cost up to about 1.5 ms more than the arch; in the cockpit inside the shelter the runs spread wider
than the difference.

The buried shelters (2026-12-03, Ramon, the same way, 1600 × 900, 60 m before the start shelter's door and 450 m up,
300 m behind it, two runs each): shown against hidden +0.3 ms before the door (one run's warm-up read −4 ms) and +1.2
to +1.6 ms from the air, against +0.7 and +0.8 to +1.0 ms for the shelters before them in the same runs; the draw
calls are unchanged. The meshes are built once per size: about 1,800 vertices for a 30 × 24 m shell and 9,700 for its
inside (the liner's ribs and walls, the hanging lamps), about 0.4 MB a size, 4.5–5 MB for a base of 11–13 sizes.

Tried and dropped (2026-11-19): the parked jets as the full model (62k triangles each, with shadows) cost 11 ms more
at both cameras (3.8 million more primitives a frame with the shadow passes). They are now the importer's simplified
copies (§5) and cast no shadow (they stand in the shelters' shade).

The shade under the player's jet in its shelter (2026-12-30, Ramon, an Iris Xe laptop, 1600 × 900, the medians of 8
turns with it and 8 without): +0.06 to +0.08 ms of the graphics chip, less than the spread between turns (about 1 ms).

The buildings with walls and roofs (2026-12-28, Ramat David's 399 buildings and 4 hangars, 1600 × 900, the median of 8
× 60 frames, one run each on a busy machine; a run on a quiet one is owed), against the plain blocks:

| camera | blocks | buildings | triangles (with the shadow passes) | draw calls |
|---|---|---|---|---|
| 50 m up on the approach | 16.3 ms | 16.6 ms | 558,000 → 659,000 | 1,474 → 1,471 |
| at the runway's edge | 14.4 ms | 14.8 ms | 567,000 → 665,000 | 361 → 357 |
| 25 m over the barracks | 14.8 ms | 15.2 ms | 593,000 → 694,000 | 402 → 398 |

The same frames with the buildings hidden vary by up to ±0.8 ms, more than the difference.

The towers of Hatzerim, Ramat David and Tel Nof (2026-12-30, a GTX 1070, one frame before and after from the same
cameras, the shadow passes included): each adds about 1,600 triangles and no draw call.

| base | from the taxiway: triangles | draw calls | from the air: triangles | draw calls |
|---|---|---|---|---|
| Hatzerim | 452,700 → 454,200 | 81 → 81 | 461,900 → 463,500 | 123 → 123 |
| Ramat David | 601,600 → 603,200 | 491 → 491 | 591,300 → 592,900 | 476 → 476 |
| Tel Nof | 420,200 → 421,800 | 309 → 309 | 433,900 → 435,600 | 578 → 578 |

## 7. Open

- The towers of Ramon and Nevatim and the sunshades are plain shapes in vertex colours.
- The places of the towers of Hatzerim, Ramat David and Tel Nof are invented (§2.1).
- No ground crew stands at the bases.
- Nevatim's places come from OSM and the 2015 photo: the newer north-east hangars stand as OSM maps them; Sentinel-2's
  tile `N31E035`, on disk since 2026-11-25, shows them as they are in 2021 (a new survey of Nevatim from it is open).

[^wc]: ESA WorldCover 2021 Sentinel-2 RGBNIR composite, "Contains modified Copernicus Sentinel data (2021) processed by ESA WorldCover consortium" (CC BY 4.0), https://esa-worldcover.org
[^soi]: Survey of Israel orthophoto 2015 (2 m), the sheets in `assets/source/imagery/mapi2015/` ([airbases.md](airbases.md) §6)
[^osm]: OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright
[^rd2019]: "2019-06-16 Ramat David Airbase" (CC BY-SA 4.0): the base from a distance, https://commons.wikimedia.org/wiki/File:2019-06-16_Ramat_David_Airbase.jpg (reference only)
[^tn2019]: IDF Spokesperson's Unit, "Tel Nof change of command, September 2019, II" (CC BY-SA 3.0): a grey corrugated shed behind the parade, Wikimedia Commons (reference only)
[^twr-hz]: IDF Spokesperson's Unit, "ATC tower in Hazerim IAF base", 1 and 2 (2009, 2010; CC BY-SA 3.0), https://commons.wikimedia.org/wiki/File:ATC_tower_in_Hazerim_IAF_base_1.jpg (reference only)
[^twr-rd]: IDF Spokesperson's Unit, "ATC tower in Ramat David IAF base", 1 and 2 (CC BY-SA 3.0), https://commons.wikimedia.org/wiki/File:ATC_tower_in_Ramat_David_IAF_base_1.jpg (reference only)
[^twr-tn]: IDF Spokesperson's Unit, "ATC tower in Tel Nof IAF base" (CC BY-SA 3.0), https://commons.wikimedia.org/wiki/File:ATC_tower_in_Tel_Nof_IAF_base.jpg (reference only)
[^usace]: U.S. Army Corps of Engineers, "Building Air Bases in the Negev: The U.S. Army Corps of Engineers in Israel, 1979–1982" (a U.S. Government work, public domain), pp. 65, 69–70, 145–146: the shelters' design, their walls, arch, liner, earth cover, doors and exhaust flume, https://commons.wikimedia.org/wiki/File:Building_air_bases_in_the_Negev-_The_U.S._Army_Corps_of_Engineers_in_Israel,_1979-1982_-_USACE-p16021coll4-353.pdf (seen 2026-12-03)
[^bf2019]: U.S. Air Force photos by A1C Kyle Cope, Blue Flag 2019 at Uvda (7 Nov 2019, 191107-F-YU906-0043 and -0091; public domain): the inside of a shelter, its walls, dark arch, hanging lamps, the back wall with an arched opening to one side, the red and white hatched floor, https://commons.wikimedia.org/wiki/File:Blue_Flag_November_2019_(191107-F-YU906-0043).jpg and https://commons.wikimedia.org/wiki/File:Blue_Flag_November_2019_(191107-F-YU906-0091).jpg (seen 2026-12-03; reference only)
[^bf2017]: IDF Spokesperson's Unit, photo by Yuval Shmueli, Blue Flag 2017 at Uvda (7 Nov 2017; CC BY-SA 3.0): the front of two shelters, flat sand-coloured headwalls with rectangular openings, a red shelter number and a low building beside them, https://commons.wikimedia.org/wiki/File:Blue_Flag,_2017_(38300860496).jpg (seen 2026-12-03; reference only)
[^idf2010]: IDF Spokesperson's Unit, "First Female Pilot to Fly F-16I (Sufa) Aircraft" (3 Feb 2010; CC BY 2.0): an F-16I of the flight test centre leaving its shelter (the base is inferred), the flat front with a rectangular opening and the door's pocket, inside the dark arch, hanging lamps and the back wall, https://commons.wikimedia.org/wiki/File:Flickr_-_Israel_Defense_Forces_-_First_Female_Pilot_to_Fly_F-16I_(Sufa)_Aircraft.jpg and its companion "(1)" (seen 2026-12-03; reference only)
[^nv2012]: IDF Spokesperson's Unit, photo by Ori Shifrin, "Landing and Take-Off Exercise" at Nevatim (28 Aug 2012; CC BY-SA 3.0): an F-16 in a shelter with a corrugated steel liner and hanging lamps, https://commons.wikimedia.org/wiki/File:Flickr_-_Israel_Defense_Forces_-_Landing_and_Take-Off_Exercise_(2).jpg (seen 2026-12-03; reference only)
[^nv2017]: U.S. Embassy Tel Aviv, "David Friedman visit to Nevatim Air Base, December 2017" (11 Dec 2017; CC BY 2.0): an F-35I in its shelter, a dark corrugated liner, hanging lamps, red and white hatched boxes on the floor, daylight through an opening at the back, https://commons.wikimedia.org/wiki/File:David_Friedman_visit_to_Nevatim_Air_Base,_December_2017_DSC_1933P_(25111398408).jpg (seen 2026-12-03; reference only)
[^has]: Nehemia G, "IAF F-16B HAS" (23 Apr 2006; CC BY-SA 3.0): an F-16B of 116 Squadron in a shelter (the base is inferred), a corrugated liner, hanging lamps, the back wall with an opening to one side, https://commons.wikimedia.org/wiki/File:IAF_F-16B_HAS.jpg (seen 2026-12-03; reference only)
[^uvda]: U.S. Air Force photos from Blue Flag 2021 at Uvda (17 Oct 2021, DVIDS 6891604 and 6891598; a U.S. Government work): F-16s towed into and out of the IAF's shelters, https://www.dvidshub.net/image/6891604 and https://www.dvidshub.net/image/6891598 (seen 2026-12-03; used as a reference only, nothing from them ships)
[^kit-r11]: U.S. Air Force, "R-11 Refueler - U.S. Air Force" (090628-F-6967G-035; public domain), https://commons.wikimedia.org/wiki/File:R-11_Refueler_-_U.S._Air_Force.jpg (seen 2026-12-29; reference only)
[^kit-r11b]: Noah Wulf, "International R-11 Refueler - Aviation Nation 2019" (CC BY-SA 4.0), https://commons.wikimedia.org/wiki/File:International_R-11_Refueler_-_Aviation_Nation_2019.jpg (seen 2026-12-29; reference only)
[^kit-sweeper]: "Tel Nof IAF base airport sweeper The ELGIN CROSSWIND International WorkStar truck" (CC BY-SA 4.0), https://commons.wikimedia.org/wiki/File:Tel_Nof_IAF_base_airport_sweeper_The_ELGIN_CROSSWIND_International_WorkStar_truck.jpg (seen 2026-12-29; reference only)
[^kit-lift]: McKaby, "IAF Bomb lift truck" (8 Sep 2022; CC BY-SA 4.0), https://commons.wikimedia.org/wiki/File:IAF_Bomb_lift_truck.png (seen 2026-12-29; reference only)
[^kit-gpu]: Senior Airman Curt Beach, U.S. Air Force, a power cart pushed at Red Flag-Alaska 18-3 (13 Aug 2018; public domain), https://commons.wikimedia.org/wiki/File:A_U.S._Air_Force_Airman_pushes_ground_power_equipment_during_Red_Flag-Alaska_18-3_at_Joint_Base_Elmendorf-Richardson,_Alaska,_Aug._13,_2018.jpg (seen 2026-12-29; reference only)
[^kit-cool]: McKaby, "JetAIRE Aircraft Ground Support Equipment Cooling Systems IAF Equipment" (29 Apr 2021; CC BY-SA 4.0), https://commons.wikimedia.org/wiki/File:JetAIRE_Aircraft_Ground_Support_Equipment_Cooling_Systems_IAF_Equipment.jpg (seen 2026-12-29; reference only)
[^kit-ext]: Airman Dylan Myers, U.S. Air Force, "76th AS elevates travel for the Global Gateway" (31 May 2024; public domain), https://commons.wikimedia.org/wiki/File:76th_AS_elevates_travel_for_the_Global_Gateway_(8448472).jpg (seen 2026-12-29; reference only)
[^kit-tug2]: McKaby, "Towbarless Aircraft tug NadHaf IAF Equipment" (29 Apr 2021; CC BY-SA 4.0): red extinguishers in a shelter behind the tug, https://commons.wikimedia.org/wiki/File:Towbarless_Aircraft_tug_NadHaf_IAF_Equipment.jpg (seen 2026-12-29; reference only)
[^kit-ct40]: McKaby, "Clark CT-40 tractor IAF Equipment" (29 Apr 2021; CC BY-SA 4.0), https://commons.wikimedia.org/wiki/File:Clark_CT-40_tractor_IAF_Equipment.jpg (seen 2026-12-29; reference only)
[^kit-stand]: Cpl. Yarden Mann, IDF Spokesperson's Film Unit, "Airplane Technician, March 2010" (CC BY 2.0), https://commons.wikimedia.org/wiki/File:Flickr_-_Israel_Defense_Forces_-_Airplane_Technician,_March_2010.jpg (seen 2026-12-29; reference only)
