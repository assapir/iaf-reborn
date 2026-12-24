# AGENTS.md

Workspace rules for Antigravity agents in this repository.

## Overview

Two flight sims share one engine here: `iaf-reborn/` (Jane's IAF 1998 re-implementation) and `modern-iaf/` (present-day IAF sim on own/open data). Rust (`crates/`) runs parsers, converters, physics, avionics, AI, and campaigns; Godot 4.7/4.8 renders via `shared/`. Original 1998 data stays in git-ignored `assets/`.

Read [CLAUDE.md](CLAUDE.md) for full commands, crate layout, and system notes when working in unfamiliar areas. Where [CLAUDE.md](CLAUDE.md) or [modern-iaf/docs/plan.md](modern-iaf/docs/plan.md) name Claude models, use the Gemini mapping below.

## Roles and Gemini Model Mapping

| Role | Scope | Model / `invoke_subagent` |
| --- | --- | --- |
| **Orchestrator session** | Plans, writes briefs quoting user words and date, relays, tracks verdicts/approvals, and merges. Writes no repo code directly. | **Orchestrator** (**Gemini 4 Neon** / **Carbon** planner + **Gemini 4 Helium** executor) |
| **Design, build, and review** (replaces Opus) | Design, research, feature/bug builds, formal reviews (`VERDICT: MERGE` / `VERDICT: FIX`), reference-photo critiques. | **Gemini 4 Neon** (default; `High`/`Extra` for deep design or complex bugs) or **Gemini 4 Carbon** (heaviest reasoning/architecture). `Model: "pro"` (or `"inherit"` on Neon/Carbon). |
| **Mechanical chores** (replaces Sonnet / smaller models) | Clear-spec work: shared `target/` builds, `iaf-sim` steps, status/page updates, scripted refactors, data authoring, probe tests, picture retakes. | **Gemini 4 Helium** (primary fast) or **Gemini 4 Hydrogen** (everyday fast). `Model: "flash"` (or `"flash_lite"` for trivial high-volume chores). |

- **Worktrees:** Workers use `tools/worktree.sh <name>` (symlinks `assets/`), stop all background jobs before finishing, and send one final report. Stop finished agents after merge; retire and re-brief long contexts.

## Merges, Scope, and Approvals

- **Squash merges only:** Land on `main` via `git merge --squash <branch>` and a real commit message. Rebase branches onto `main` (never merge commits).
- **Merge gate:** Every merge (docs/chores included) needs a formal review with a `VERDICT` line (`MERGE` / `FIX`), findings fixed, rebase on `main`, one squash commit, green CI, and local + remote worktree/branch removal.
- **Approvals:** Open bugs come before look/design work. Direct user orders and fixes restoring an approved state merge after review; other visible changes wait on their branch with before/after renders.
- **Scope and looks:** Scope is the user's words (list extra inventory rows as "not started"). Close known gaps unless blocked with a concrete reason. Match cockpit/model looks side-by-side and overlaid against same-camera reference photos. Agents push only their own worktree branch when needed for `READY_TO_BUILD <hash>` or CI; push to `main` only when the user asks.

## Shared Machine, Builds, Assets, and Tests

- **Cargo:** Build/test Rust on the named build machine. Use the shared dev machine only if unreachable: one `nice` run, narrow packages, disposable target dir, 5+ GB free disk.
- **Shared `target/`:** Only the build chore writes main's `target/`. An agent commits, pushes, and sends `READY_TO_BUILD <hash>` with needed steps; one Rust branch at a time. Chore checks free disk, idle Cargo, and that the branch contains `origin/main`, touches `crates/iaf-setup/build.rs` and `crates/**/lib.rs`, runs release build (`-p iaf-godot -p iaf-tools -p iaf-setup`), and runs named `iaf-sim` steps. Report `REBUILD FROM MAIN` after Rust merges when `main`'s Rust differs from the last built hash.
- **Assets:** Use stamped setup steps only (`iaf-sim <step>`, wizards). Register converter sources/data in `crates/iaf-setup/build.rs` and `crates/iaf-setup/src/stamp.rs`. Download nothing without user approval. Voices run offline (`HF_HUB_OFFLINE=1`, `IAF_KOKORO_PYTHON`, [modern-iaf/docs/sound.md](modern-iaf/docs/sound.md)).
- **Scripted Godot:** Pass `IAF_DEFAULT_SETTINGS=1` on all scripted Godot, test, capture, `gdparse`, and `iaf-sim`/`iaf-setup` runs (protects user settings, disables telemetry). Pass `--log-file <temp>` on scripted Godot invocations (tests, captures, `gdparse`) to protect user logs.
- **Renders and tests:** Run real renders via `tools/godot_window.sh` under `flock ~/.cache/iaf-gpu-bench.lock`; report locked-desktop black/hanging renders as owed. Run only diff-touched tests once. Pass requires `RESULT PASS` and zero `SCRIPT ERROR` lines.

## Architecture, Modern IAF, Hebrew, and Quality Gates

- **Placement:** Put logic, AI, physics, loops, and batched scene data in Rust (`crates/`); keep GDScript (`shared/`, `iaf-reborn/`, `modern-iaf/`) for scene wiring, input, UI, and drawing.
- **`iaf-reborn/`:** Match v1.1 exe by default (`FUN_xxxxxxxx` citations); opt-in extras go in [docs/deviations.md](docs/deviations.md).
- **Modern IAF:** Own/open data only (no `assets/install/` or 1998-converted data). Define jets in `shared/extra/planes/<id>/airframe.json` ([docs/adding-a-plane.md](docs/adding-a-plane.md)). Refuse unusable loadouts/presets in one shared Rust rule at every entry point (screen, saved presets, mission defaults) with a one-line notice. Keyboard input is first-class; every screen supports Hebrew and English.
- **Hebrew:** Formal, gender-neutral, straight ASCII `"` and `'` (never gershayim or geresh), researched IAF/Israeli aviation terms (one term per concept).
- **Quality gates:** `cargo fmt --all`, `cargo clippy --workspace --all-targets` (zero warnings, no `#[allow(clippy::...)]`), `gdformat --line-length 120`, `gdlint`, `tools/gdparse.gd` on affected projects, `tools/check_uids.sh` (commit `.uid` files), and `tools/doclint.py`.
- **Docs and research:** Write ISO 24495-1 plain language. Cite external research as Markdown footnotes (`[^name]`), marking `inferred`/`open` ([docs/real-betty.md](docs/real-betty.md)); omit personal info in `User-Agent` and respect sites refusing automated access. Update relevant `docs/*.md` and [docs/status.md](docs/status.md) in the same change; for Modern IAF avionics slices, also update [modern-iaf/docs/avionics-plan.md](modern-iaf/docs/avionics-plan.md), [modern-iaf/docs/research/pods.md](modern-iaf/docs/research/pods.md), and the controls doc.
- **Tools:** Full command reference, including `tools/manuals.py` ([modern-iaf/docs/manuals.md](modern-iaf/docs/manuals.md)), is in [CLAUDE.md](CLAUDE.md).
