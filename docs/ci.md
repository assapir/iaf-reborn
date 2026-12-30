# Continuous integration

GitHub Actions runs [the CI workflow](../.github/workflows/ci.yml) on every push to any branch and on every pull
request. A newer push to the same branch cancels the run still going; every run on
`main` is left to finish, because only it saves the caches.

CI never reads or downloads game data: no CD image, no `assets/`. It runs only what works without them. The Rust tests
that need data skip themselves with a message.

## What runs

| Job | Runs on | Time limit | What it does |
|---|---|---|---|
| lint | Linux | 15 min | `cargo fmt --all --check`, clippy with warnings as errors, gdformat (`--line-length 120`) and gdlint on every tracked `.gd` file, `tools/doclint.py`, `tests/test_flight_timeline.py` |
| telemetry | Linux | 15 min | in `backend/telemetry`: `npm ci`; the TypeScript types regenerated from the JSON Schema must match the committed ones; `tsc` over the Worker and the dashboard; the dashboard's Vite build; `npm test`: the schema's valid and invalid samples (`schema/samples/`), then the Worker under a local `wrangler dev` (local D1, no account). It never deploys |
| rust | Linux, macOS (arm64), Windows | 15 min; Windows 25 min | `cargo test --workspace --no-fail-fast` (every crate runs, all failures in one log) |
| godot | Linux, macOS (arm64), Windows; Linux twice | 15 min | builds the extension (`cargo build --release -p iaf-godot`), installs the official Godot build (`tools/ci_install_godot.sh`: 4.7.2 on every system, 4.8 in a second Linux job), imports both projects (`iaf-reborn`, `modern-iaf`), parse-checks every script of each (`tools/gdparse.gd`), checks that every script and shader has its tracked `.uid` (`tools/check_uids.sh`) and runs the 9 Godot tests that pass without data |
| godot-sweep | Linux, macOS (arm64), Windows | 20 min | on `main`, by hand (Run workflow), nightly at 03:17 UTC, and for a push whose commit message holds `[sweep]`: every Godot test without data (below); informational |

Lint runs once, on Linux. The other systems run only what differs per system: the build, the tests, the Godot import
and parse check, the `.uid` check. A push to a branch takes about 5 minutes.

The godot job keeps the built extension (`libiaf_godot.so`, `libiaf_godot.dylib`, `iaf_godot.dll`) as a workflow
artifact for 7 days. The godot-sweep job uses that artifact instead of building again.

[The Nightly workflow](../.github/workflows/nightly.yml) is apart: once a day, when `main` changed, it builds both
games' release bundles on the three systems and replaces the `nightly` pre-release ([release.md](release.md) §4).

[The Manuals workflow](../.github/workflows/manuals.yml) is apart: it builds Modern IAF's manuals when their inputs
change and, on `main`, commits the rebuilt PDFs ([manuals.md](../modern-iaf/docs/manuals.md) §3.1). Its Typst version
and SHA-256 are `TYPST_VERSION` and `TYPST_SHA256` at its top.

[The Pages workflow](../.github/workflows/pages.yml) is apart: on a push to `main` that changes Modern IAF's public
showcase page (`site/`, the logo and font it copies, the ground packages' pins, the workflow itself), or by hand, it
builds the page (`site/src/build.py`) and publishes it on GitHub Pages. The page's download sizes are read at the build:
setup's from the pins, the builds' from the nightly's `nightly.json`. So the workflow also runs after each Nightly, and
then publishes only a page that differs from the public one.

## Caches

GitHub keeps 10 GB of caches for the repository and deletes the ones unused for longest. The jobs that build Rust keep
the compiled dependencies there (`Swatinem/rust-cache`). Only a run on `main` saves them, about 2.7 GB for all jobs and
systems. A branch reads `main`'s and saves none, so branches cannot push `main`'s out. The Nightly workflow reads the
godot job's cache (`shared-key: godot`): it builds the same library.

A stopped or cancelled run saves no cache, so every time limit leaves room for a run after a `Cargo.lock` change, which
compiles most dependencies again. On Windows the rust job takes 14 minutes with its cache.

## Godot tests without data

`tools/ci_godot_tests.sh [tests…]` runs the given tests (default: every `tests/godot/test_*.gd` and
`modern-iaf/tests/test_*.gd`) headless, each in its own project (`modern-iaf/tests/` in `modern-iaf`, named `sim_<test>`
in the results): six at a time, 60 seconds each, with `IAF_DEFAULT_SETTINGS=1` and the log in the runner's temp folder. The job log shows each
result as it comes; a failed or timed-out test adds its FAIL lines and its output's last 40 lines. The run's summary page shows the counts and a table: pass, fail, needs-data or timeout per test.
The five tests that `tools/test.sh` flies at a fixed frame time run with the same `--fixed-fps`. It exits 1 when a
test fails or times out; needs-data is a test that skips cleanly without the data.

- The godot job runs the tests that pass without data: `test_console`, `test_f35i_model`, `test_g_effects`,
  `test_mission_events`, `test_scenery`, `test_setup_wizard`, and Modern IAF's `test_converted_gate`,
  `test_setup_wizard` and `test_telemetry_quiet`. They are required. A test that passes without data
  can join this list in `.github/workflows/ci.yml`.
- The godot-sweep job runs them all. It keeps each test's output as a 7-day artifact. Its failures do not fail the
  workflow.

"needs-data" means the test printed `NEEDS DATA`, or its errors name `assets/` (the boot splash's missing image does
not count). `require_data()` in `tests/godot/base.gd` (its body is `shared/util/scene_script.gd`) prints `NEEDS DATA` and quits at once when
`assets/converted/keys.json` or `assets/install` is missing; with the data it returns at once. `start_mission` calls
it, and so do the tests that read data directly, just before their first read. A new test that reads data calls
`await require_data()` there too. In Modern IAF (`Settings.own_dir()` apart from the install) it checks the sim's
own data instead: `own_dir()/resource`. A test that needs other files overrides it (`test_own_sources`, `test_m0_boot`).

On macOS the script runs under the system's bash 3.2 and uses coreutils' `gtimeout`, which the jobs install with
Homebrew when missing.

On 2026-10-26 the sweep gave the same result on all three systems, in about 2 minutes:

| Result | Tests |
|---|---|
| pass (6) | `test_console`, `test_f35i_model`, `test_g_effects`, `test_mission_events`, `test_scenery`, `test_setup_wizard` |
| needs-data (106) | 89 print `NEEDS DATA`; 17 fail with errors that name `assets/` (menus, front end, credits, imagery) |
| fail (0) | |
| timeout (0) | |

## Modern IAF in CI

The same workflow checks Modern IAF with no assets (the git-ignored `assets/` folder: the converted data, the sim's
built theatre and downloads), on Linux, macOS and Windows. It took this form on 2026-11-09; the free runners and the
cost of about a minute per system decided it.

- **Rust.** The sim's compiler tests read only the repo (`modern-iaf/data/`, `shared/extra/`), so they run in full.
  The Rust tests that need assets return early with a message: about 40 places in 21 files print `skip…` or
  `skipped…` (counted 2026-11-09), for example "skip: no converted missions" and "skipped: no assets/converted/own".
  `--no-fail-fast` keeps a failure in one crate from hiding the sim's tests in another. With `assets/` moved aside
  every Rust test passed locally; the one failure CI showed then was iaf-setup's stamp test (the terrain's row
  reached `training.rs` through a constant), not missing data.
- **Lint.** clippy, fmt, gdformat, gdlint and doclint need only the source; they run once, on Linux, for both games.
- **Import and parse.** The godot job imports `modern-iaf` and parse-checks it after `iaf-reborn`. The sim's
  `Settings` (`modern-iaf/sim_settings.gd`) reads its data under `Settings.assets_dir()`, which `IAF_ASSETS_DIR` can
  point at an empty folder. Run on the development laptop on 2026-11-09 that way, after
  `godot --headless --path modern-iaf --import`, `godot --headless --path modern-iaf -s ../tools/gdparse.gd --log-file
  <temp>` printed `gdparse: 0 scripts failed` with no `SCRIPT ERROR` and exit code 0: the sim's autoloads load with
  no assets. `tools/ci_install_godot.sh` downloads the official headless build from the Godot releases on
  GitHub[^godot-rel] for all three systems.
- **Godot tests.** With no assets, locally (2026-11-09): `test_converted_gate` and `test_setup_wizard` pass and are
  required (`test_telemetry_quiet` joined them later);
  `test_devices`, `test_flight_ui`, `test_front_end` and `test_sim_look` print `NEEDS DATA` and pass without checking
  anything; `test_m0_boot`, `test_mvp`, `test_sim_gun` and `test_own_sources` print `NEEDS DATA`. The sweep runs them
  all. A sim test that passes with no assets joins the godot job's required list, as for `tests/godot/`. The flights
  (`test_m0_boot.gd`, `test_mvp.gd`) fly on the built theatre (the terrain, the airbases) and stay local.
- **Runners.** Standard GitHub-hosted runners are free for public repositories; `ubuntu-latest` has 4 processors,
  16 GB of memory and 14 GB of disk[^gh-runners]. The sim's import and parse step takes about a minute per system
  (inferred from the `iaf-reborn` step's time).

## Dependencies and their versions

Once a month Dependabot (`.github/dependabot.yml`) opens one pull request for each kind that has newer releases:

| Kind | Where the versions are |
|---|---|
| Actions | the workflows |
| Rust crates | the crates' `Cargo.toml`, `Cargo.lock` |
| The telemetry server's npm packages | `backend/telemetry/package.json`, `package-lock.json` |
| Python tools (gdtoolkit) | `tools/requirements.txt` |

The crates that setup's stamps name (`explode`, `image`, `rayon`; [setup.md](setup.md) "A step's sources") come in a
pull request of their own: a new version makes every player's setup run the steps that use it again. `sha2` stays on
0.10: the change to 0.11 edits the converters' sources, which runs several setup steps again.

Dependabot updates the crates that a `Cargo.toml` names. The crates below them move with `cargo update`. `zune-jpeg`
stays on 0.5.15, with `zune-core` 0.5.4: 0.5.17 decodes a JPEG to other pixels, so a new setup would write other
pictures than the players have. After any update of a crate that reads or writes pictures or compressed files (`image`,
`zune-jpeg`, `png`, `flate2`, `zlib-rs`), check that it still gives the same bytes. Return a crate that does not:
`cargo update -p zune-jpeg --precise 0.5.15`.

These are checked by hand: Typst (`manuals.yml`), Inno Setup (`nightly.yml`), Godot (`ci.yml`, `nightly.yml`),
micromamba and GDAL (`tools/release/tools_env.sh`). GDAL writes the terrain and the imagery, so a new GDAL needs the
same check of the bytes.

Each action is pinned to the full commit of its latest release, with the version in a comment:
`uses: actions/checkout@<sha> # v7.0.1`. To bump one by hand, look up the latest release and its commit:

```sh
tag=$(gh api repos/actions/checkout/releases/latest -q .tag_name)
gh api repos/actions/checkout/commits/$tag -q .sha
```

The Godot version is `GODOT_VERSION` at the top of the workflow.

## Tried and dropped

- 2026-10-26: Godot on Windows as a copy of the console exe (`godot.exe` in a folder on the PATH). The console exe
  starts the main exe by its own file name, so the copy found nothing and the run failed with exit code 127. A
  bash wrapper script that runs the console exe from its own folder works.
- 2026-10-26: the terrain removal test checked that `/tmp` is refused. On macOS `/tmp` links to `/private/tmp`, and
  the runner's is empty, so it counted as removable. The test now checks the temp folder's top-level folder.
- 2026-10-26: the Godot tests as a step of the godot job, four at a time with 300 seconds each. On Linux and Windows
  the step still ran after 56 minutes, holding back the build and parse results. They now run in their own job,
  six at a time with 60 seconds each.
- 2026-10-26: the same sweep with 60 seconds each still took 8 minutes: 68 tests waited in `start_mission` until the
  time ran out. `start_mission` now quits at once without the data.
- 2026-10-26: that check first looked for `assets/converted`. A test running alongside creates that folder, so many
  tests went on to wait anyway. It now looks for `assets/converted/keys.json` and `assets/install`.
- 2026-10-26: 21 tests failed without data on empty lists or `Nil` values, and `test_terrain` waited for terrain
  until the time ran out. They now call `require_data()` before their first data read.

[^godot-rel]: Godot Engine, releases on GitHub (`Godot_v4.7.2-stable_linux.x86_64.zip`, `macos.universal.zip`, `win64.exe.zip`), https://github.com/godotengine/godot/releases
[^gh-runners]: GitHub Docs, "GitHub-hosted runners reference" (standard runners free and unlimited on public repositories; ubuntu-latest: 4 processors, 16 GB RAM, 14 GB SSD), https://docs.github.com/en/actions/reference/runners/github-hosted-runners
