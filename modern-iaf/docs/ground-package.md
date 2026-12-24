# Modern IAF: the ready-made ground

Setup downloads the theatre's ground, its scenery and the optional Epic Fury map ready-made, instead of building them on
each player's computer. They are built once with the setup's own steps, packed by `iaf-ground pack` and served from
`https://data.moderniaf.fly/`. When the server does not answer, setup builds them on the player's computer from the
original sources ([terrain.md](terrain.md), [scenery.md](scenery.md)); the result is the same.
The airbases are built on the player's computer from the game's own data, in both cases ([terrain.md](terrain.md) §12).

The 1998 game's setup takes its photos and its scenery's sources the same way: [imagery-package.md](../../docs/imagery-package.md).

The code is `crates/iaf-tools/src/ground.rs`; the steps that use it are in `crates/iaf-setup/src/sim.rs`.

## 1. The packages

| package | what it holds, under `assets/converted/terrain/` | made by |
|---|---|---|
| `israel` | `israel/`: the levels L0–L11 (heights and colour), `meta.json`, `grade.txt` | `iaf-sim terrain`, all 79 Survey sheets |
| `scenery` | `israel/scenery`, `israel/roads`, `israel/places.json` | `iaf-sim scenery`, with every source |
| `iran` | `iran/`: the Epic Fury map with its buildings, roads, water and towns' names | `iaf-sim terrain-iran` |

Their sizes (`israel` and `iran` packed 22 December 2026, `scenery` 23 December):

| package | download | parts | on the disk | files |
|---|---|---|---|---|
| `israel` | 3.75 GB | 59 | 3.75 GB | 10,814 |
| `scenery` | 0.52 GB | 20 | 1.17 GB | 23,537 |
| `iran` | 0.68 GB | 14 | 0.85 GB | 21,031 |

On the server a package is these files under `ground/<name>/`:

- `parts/<hash>.zip`: about 64 MB each, far below the 512 MB a free CDN plan caches. JPEG photos are stored
  as they are (zstd took 0.2 % off a sample of them); every other file is deflated.
- `<id>/manifest.json`: the format, the sizes, the credits, and each part with its size, its SHA-256 and the files in it with
  theirs.
- `<id>/LICENCE.txt`: the sources with their licences and what was changed. It is also in the player's folder, as
  `LICENCE_<name>.txt`.

The `id` is the start of the manifest's own SHA-256, and a part's name the start of the part's. New content always has a
new path, so a file on the server never changes and may be cached for ever. A new package keeps the parts of the one
before it and lists in each only the files that are still the same; the changed files are in new parts. So an old part
can hold files that no list names: setup does not read them.

The game knows its packages by a pin, `crates/iaf-tools/data/ground/<name>.json`, compiled in: the id, the manifest's
SHA-256, the sizes and the **rules** the data was made by (the sheets, the box, the airbases' layouts, the code's
versions). An empty pin (`{}`) means that no package is published: setup builds the data on the computer.

## 2. In setup

The package is used when its rules are the ones this version of the game builds by, and the data on the disk is missing
or was made by others. So:

- Finished, current data is kept. It does not matter whether it was downloaded or built.
- A change of the code alone downloads nothing.
- When every source of the ground is on the disk already, the ground is built from them, and so is the scenery.
- An update of a package fetches only the parts with a file that changed.

The steps:

1. The room on the disk is checked: the files to come, four parts and 1 GB. Too little stops the step with "The disk is
   full".
2. The manifest is downloaded and checked against the pin.
3. Four parts download at once, over HTTPS with curl. A part that a stopped run
   left in the middle goes on from there; when the connection drops during a run, that part (64 MB) starts again.
4. Each part is checked against its SHA-256 and unpacked into `.package_<name>/` in the tree. Each file is checked again.
   Then the part is deleted.
5. When every file is there, they move into place, `meta.json` (for the scenery `manifest.json`) last. Without that file
   the data does not count as finished, so a computer that stops in the middle leaves nothing that looks finished. The
   next run goes on from the files it has.

A web page or other bytes instead of a file count as "server unavailable" and never as data. A part is asked for four
times, with waits of 5, 20 and 60 seconds between, and curl tries five times each time. After that setup builds the data
on the computer, and the step's row says so in one line. It first checks the free space for that build (the ground:
about 22 GB for a new player, less what is on the disk already). When there is too little, the step stops before it downloads a source, and
its row says how much to free. The Iran map builds beside the ground and the
scenery, so its check counts what these may still take, with every Sentinel-2 tile: with less room the ground is built
and the map, which is optional, waits for the server or for more space. A ground built here needs the Survey of Israel's sheets
([setup.md](setup.md) §2).

`ground.json` beside the last file names the package that the data came from. **Run again** on such a step checks every
file against the package and downloads the damaged ones; without the server the step fails and the data stays as it is.
A scenery that was built here without one of its sources is replaced by the package in the next setup run.

The requests carry no name, address or install id: they are curl's plain downloads.

`IAF_GROUND_URL` changes the server's address: a test server, or a folder as `file:///…`. `off` turns the packages off.

## 3. Publish a new version

Publish when the test `the_pinned_packages_are_current` fails: a change made the published data out of date. Until the
new package is out, empty the pin (`{}`). When only the form of the rules changed and the data is the same, write the
rules that the test prints into the pin instead: the package stays.

1. Build the data with the setup's own steps on a computer that has the sources: `iaf-sim terrain`, `iaf-sim scenery`,
   `iaf-sim terrain-iran`.
2. Pack it. The command refuses data that is not current, that lacks a sheet or that was built without one of its sources:

   ```sh
   iaf-ground pack israel  <assets> modern-iaf/data <out>
   iaf-ground pack scenery <assets> modern-iaf/data <out>
   iaf-ground pack iran    <assets> modern-iaf/data <out>
   ```

   When few files changed, give the manifest of the package before (`<id>/manifest.json` on the server) as a last
   argument: its parts stay, and only the new parts are written and listed for upload. After a change of most files leave
   it out, or players would download many bytes that nothing reads.

3. Try it from the folder before it is uploaded: `iaf-ground fetch <out>/israel.json file:///<out> <empty assets folder>`.
   With an older manifest, put the parts it keeps into the folder first.
4. Upload `<out>/ground/` to the storage under the same paths. `<out>/upload_<name>.tsv` lists each file with its content
   type and its `Cache-Control` (`public, max-age=31536000, immutable`). A part that is on the server already needs no upload.
   Upload the manifest last.
5. Copy `<out>/<name>.json` over the pin in `crates/iaf-tools/data/ground/`, and commit it.
6. Keep the older manifests and their parts on the server while released versions of the game still point to them.

The scenery is packed on the same ground as the `israel` package: its roofs take their colours from it. After a new
ground, build and pack the scenery again.

## 4. Licences

Every source allows the converted data to be shared. The full terms are in the packages' own text
(`crates/iaf-tools/data/ground/LICENCE_<name>.txt`); [docs/credits.md](../../docs/credits.md) lists the sources.

| source | in | licence | what it asks |
|---|---|---|---|
| Copernicus DEM GLO-30, GLO-90 | israel, iran (GLO-90 in iran only) | the Copernicus WorldDEM-30 and WorldDEM-90 licences | the two sentences word for word, no hint of endorsement, the same duties for whoever passes the data on |
| ESA WorldCover 2021 (Sentinel-2) | israel, iran | CC BY 4.0 | the credit, the licence's link, a word that it was changed |
| Survey of Israel 2015 photo | israel | the data.gov.il terms of use | the source's name. The raw sheets are not shared, only the converted ground |
| OpenStreetMap | all | ODbL 1.0 | the credit, and the data offered under the ODbL with its source database named |
| Microsoft building footprints, release of 3 February 2026 | scenery, iran | CDLA-Permissive-2.0 | the licence's text with the data |
| GHS-BUILT-H R2023A | scenery | free re-use with the source named | the credit |
| Global Canopy Height 2020 | scenery | CC BY 4.0 | the credit, the licence's link, a word that it was changed |

The buildings merge OpenStreetMap's and Microsoft's in one database: it is offered under the ODbL, the stricter of the
two, with both notices.
