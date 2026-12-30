# Logs

This doc lists the logs the game and its tools write, where each one is, and what it holds. Send these with a bug
report.

## 1. Where they are

`<user>` is Godot's user folder, `user://`. It holds the settings, key bindings, pilots, screenshots, the blackbox's
`flights/` and the game's `logs/`. Its folder is `<base>/iaf-reborn/` for Jane's IAF reborn and `<base>/Modern IAF/`
for Modern IAF (each project's `config/name`), where `<base>` is:

| system | `<base>` |
|---|---|
| Linux | `~/.local/share/godot/app_userdata` |
| macOS | `~/Library/Application Support/Godot/app_userdata` |
| Windows | `%APPDATA%\Godot\app_userdata` |

| log | where | kept |
|---|---|---|
| game | `<user>/logs/godot.log` (the current run); older runs `godot<date>T<time>.log` beside it | the newest 30 |
| blackbox | `<user>/flights/flight-<date>_<time>-m<mission>.jsonl` (one per flight, blackbox.schema.json) | the newest 10 |
| setup wizard | `assets/logs/setup-<date>-<time>.log` (one per run, setup.md) | all |
| telemetry (Modern IAF) | `<user>/telemetry/state.json` (the Usage data and Crash reports answers, the install id, the last batch sent), `spool.jsonl` (the events waiting to be sent) and, while a send runs, `curl-<pid>.json` and `.txt` (its body and the answer's headers; one a quit left goes at the next start; modern-iaf/docs/telemetry-plan.md §6) | the spool capped at 256 KB |
| guide pictures | `assets/logs/guide-shots-<seconds>-<pid>/` (one Godot log per process, guides/README.md) | only when one failed |

## 2. The game log

Godot writes everything the game prints, and every error and warning, with the script and line. The game adds:
- **At startup** (`settings.gd` `_log_startup`): the build (the extension's git commit, `IafInfo.commit()`), the
  Godot version, the OS and its version, the CPU, cores and RAM; the GPU, its driver API and the renderer; the window
  size and UI scale; this log's path and the assets folder; every setting changed from the default, the Physics
  switches on and the Better cockpit items off (`Settings.changed_settings()`).
- **At a flight's start** (`terrain_view.gd`): the mission number and name, the player's entity and flight; the jet
  (flight-model section, type code, model, cockpit) and the Arming screen's picks; the blackbox file.
- **During the flight:** a crash with its reason, an ejection, a jump to another aircraft.
- **At the flight's end:** the mission, debrief or exit, and the sim time flown.
- **The sound device** ([sound.md](../modern-iaf/docs/sound.md) §1.14): `sound driver: <name>` at the start,
  `sound device: away, …` and `sound device: back after 1.6 s` when it goes and returns.
- **A stall:** a frame longer than 250 ms gets a `stall:` line with its length, the scene (in the menus, the screen)
  and the last mouse click (button, double or not, where, how long before). A scene that loads in one frame shows as
  one; the flight's start is spread over frames behind the loading screen (rendering.md §1.5). A test script's frames
  before its first scene show the scene as `?`. A pause (the pause menu) also shows as a stall when it ends.
  The line also splits the frame: `stall: 2785 ms in FrontEnd / hangar: script 2780 ms, draw 5 ms; pipelines draw 0,
  specialization 0, surface 0; ran jet model f35i 2648 ms, page hangar 2785 ms; last click …`. Script, draw and the
  pipelines read as in "The loading's long frames" below; "ran" names our own work in that frame (`Settings.ran`): a
  menu page built, a jet's model, a step of the shader warm-up, the mission page's preload; "nothing noted" is a wait
  in Godot or work with no name yet.
- **A Rust panic** in the extension: godot-rust's error line (the message and its source file and line), then
  `[panic backtrace]` with the call stack by function name (the hook in `crates/iaf-godot/src/lib.rs`).

- **The flight's loading** (`terrain_view.gd`): each step with its time since the loading screen opened
  (`loading: terrain at 2250 ms`), each sub-step with its own time (`loading:   cockpit cut 213 ms`), the end
  (`loading: done at 4199 ms`); the stores as loaded, per station (`stores: 1 AIM-9M x1, …`). Modern IAF's watchdog
  adds `hang:` lines (modern-iaf/docs/front-end.md §7).
- **The loading's long frames** (`terrain_view.gd`, every frame over 100 ms until the first frames after the loading
  are drawn): `loading: frame 2135 ms in scenery: script 1984 ms, draw 151 ms; pipelines draw 0, specialization 14,
  surface 20`. "In" names the step whose work the frame did (its sub-step lines are just above). Script is the main
  loop's time up to the frame's drawing (the build's steps, every node's process), draw is the drawing. The pipelines
  are those Godot compiled in the frame: "draw" ones made the drawing wait, "specialization" and "surface" ones
  compiled on its worker threads (rendering.md §1.6). A long draw with no "draw" pipelines waited for a shader or a
  pipeline still compiling on the worker threads.

**Modern IAF's log** (`shared/util/timed_log.gd`, since 2026-11-10) starts every line with the local wall-clock time,
`HH:MM:SS.mmm`, so a stall shows as a gap. Its project turns Godot's own file log off and the sim writes the log itself,
at the same path (`<user>/logs/godot.log`, `<user>` the "Modern IAF" folder) with the same rotation (the newest 30). It
misses only what Godot prints before the scripts load (Godot's first line and the GPU's line; the startup lines repeat
both). Its own thread prints `hang: no frame for 30 s; loading step <step>, after <sub-step>` when the main thread runs
no frame for 30 s (a paused game still runs frames: no hang); `ran <what>` at its end is the last work noted before. The hang line only logs, since a first start's single
frame can compile shaders that long on a Mac. On macOS the watchdog then samples every thread for a second (macOS's
`sample`), keeps the report as `hang-<time>.txt` beside the log and prints the main thread's stack under `hang: every
thread's stack in <file>; the main thread's:`; when `sample` fails it prints `hang: no stacks (sample exit <n>: <its
output>)`. Modern IAF's crash reports carry the hang with its step, its last `loading: frame` lines as numbers and that
stack's heaviest path (modern-iaf/docs/telemetry-plan.md §2.7). After a flight's first 10 frames after the loading come
the first world frame's time (`loading: first world frame drawn at <ms>`), a line per shader in use and `shaders: <n> in
use, <n> failed, <n> shader errors logged`; `safe:` lines name the features IAF_SAFE turned off
(modern-iaf/docs/front-end.md §11.1). A scripted run (`IAF_DEFAULT_SETTINGS=1`, with `--log-file`) gets Godot's log
there, without the times. The original game's log is Godot's own file log, without the times.

A test or tool run with `--log-file` writes its log there instead; the startup line still names the default path
(Godot does not show scripts that argument).
