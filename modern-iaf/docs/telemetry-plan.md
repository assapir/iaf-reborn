# Modern IAF: telemetry plan (decided 7 December 2026; built and on since 10 December 2026)

**Terms:** telemetry = facts about the game's use and health that the game sends to the project's server; event =
one record in it (one flight, one crash); install id = a random number that groups one install's events; opt-out =
on until the player turns it off; opt-in = off until the player says yes; EU = the EU and the EEA; "inferred" = our
own reasoning; "open" = no source was found.

This page is the plan for the user's request of 7 December 2026: "lets plan opt-out telemetry maybe?", and the build
of 9 December 2026 ("finish all telemetry"). Built: the server (phase 1, §5), the game's Rust module (phase 2, §6), the
events (phase 4, §2.2–§2.6), crashes (phase 5, §2.7), the first-run question, the Settings rows and Show what is
sent with a Privacy link on each (phase 3, §4; approved by the user on 9 December 2026), and the privacy page with the
READMEs' disclosure (phase 6, §7). Since 10 December 2026 ("ok so finish all") every build sends to
`https://t.moderniaf.fly` once the player answered Send (§8). The user decided on 7 December 2026:

1. **Consent.** Every player is asked once, on the first run, and can opt out later in the general Settings (§3.5, §4).
2. **Crash reports.** One setting.
3. **The privacy page.** It is at privacy.moderniaf.fly, the project's name is "Modern IAF" and the contact address is
   privacy@moderniaf.fly (§7.1).
4. **No personal data.** No country, and no time zone either, since a time zone points to a region (§2.1).
5. **Totals on the website.** Later (§5.5).
6. **Scope.** Modern IAF only.
7. **Full disclosure in the README** ("full discloser in readme, o/c"): Modern IAF's README and the install README.txt
   of each download bundle disclose telemetry fully (§4.6, §7.2).

§3 is the legal reasoning behind the first decision, §10 what is still open. Research date: 2026-12-07. This is
research, not legal advice: §3 names the points a lawyer should check. Every phase is built (§8).

## 1. What telemetry would answer

Today the project learns about a fault only when a player opens an issue (the crash page's **Report the problem on
GitHub**, [front-end.md](front-end.md) §11) or the user sees it himself. Telemetry would answer:

| question | what answers it | used for |
|---|---|---|
| Where does the game crash or freeze, on which build and system? | crash and hang events (§2.7) | bugs first: the most frequent crash is the next fix |
| How fast does it run, per GPU, monitor and graphics setting? | the flight's frame times and FPS (§2.3) with its settings snapshot and the start's hardware (§2.2) | the Iris Xe target and each setting's cost; the default preset per GPU |
| Where does setup fail, how long does it take, and which optional steps do players tick? | setup steps and the wizard's run (§2.6) | the setup wizard's failures; the download sizes the site states; which options are worth their time |
| Which missions, jets and screens are used? | flights (§2.3) and screens (§2.4) | what to build next; screens nobody opens |
| Where do players stop in the campaign and the training course? | campaign days (§2.5), flights' results and why a lesson was not passed (§2.3) | the lessons or days where players give up, and the rules that stop them |

Setup is in §2.6: its steps, the wizard's choices and its total time. Every question is answered by counts
over many installs. None needs to know who a player is.

## 2. Exactly what is sent

### 2.1 Rules for every field

- **Fixed fields only.** Each event has a fixed list of fields, and each field is a number, a yes / no, or a value
  from a fixed list in the game's code (a mission number, a setting's value, a step's name). The game sends no free
  text it did not write itself: no log lines, no file paths, no error messages from the system.
- **Never sent:** names (the player's, the pilot's, the computer's, the user account's), email addresses, file
  paths, hardware serial numbers or MAC addresses, the IP address (the server sees it to answer; §5.3 keeps it out of
  storage), the country, the time zone, the keys and joystick bindings, the settings file itself.
- **The install id** is a random 128-bit number (a version 4 UUID) made on this computer the first time telemetry is
  allowed to send. It is not made from the hardware. The player can reset it (§4.4), and the game makes a new one
  every 13 months (the limit France's regulator sets for analytics identifiers[^cnil]). It is kept in its own file
  under the user folder, not in `settings.cfg`, so an exported settings file (front-end.md §1) never carries it.
- **Time to the minute, in UTC.** Each event carries `ts`, the UTC time it happened, to the minute (`2026-12-07T14:32Z`),
  and no time zone: a zone points to a region (decision 4). Consent is the reason this is allowed: the player is asked
  once on the first run (§3.5), and a minute lets the project order a session's events, match a crash to the flight
  before it, and see when a download fails. A minute with the install id makes a player's habits visible, which is
  why the time stops at the minute and the id is renewed every 13 months (inferred).
- **Rounded values.** RAM in whole GB, VRAM in whole MB, refresh rates in whole Hz, minutes in whole minutes, download
  sizes in whole MB.

### 2.2 The envelope and the start

Every batch has an envelope: `v` (the format's version), `id` (the install id), `game` (`modern-iaf`) and the
list of events. Every event has `t` (its type), `ts` (§2.1) and `channel`: `nightly`, `release` or `local`. The build sets the
channel: CI's nightly and release jobs stamp theirs (`<x.y.z>-nightly.<stamp>`, `[v]x.y.z`), and every other build is
`local`: a run that is not an exported game (the editor's binary on a checkout or a copy of one, on any OS), any other
version string, and the command-line setup. Once per start, the game records:

| field | example | where it comes from |
|---|---|---|
| `build`, `version` | `cfd7ec58`, `0.2.0-nightly.20261207+cfd7ec58` | the extension's commit (`IafInfo.commit()`, [docs/logs.md](../../docs/logs.md) §2); the version string ([docs/release.md](../../docs/release.md) §3) |
| `os`, `os_ver` | `ubuntu`, `24.04` | the OS's own name and version, see below |
| `lang` | `he` | the language setting |
| `cpu_cores`, `ram_gb` | `8`, `16` | the startup log |
| `gpu`, `gpu_vendor`, `gpu_type` | `Intel(R) Iris(R) Xe Graphics`, `intel`, `integrated` | the adapter's exact model name, vendor and type (integrated or discrete) |
| `gpu_driver`, `api`, `api_ver`, `renderer` | `i915 6.8.0`, `vulkan`, `1.3.274`, `forward_plus` | the driver's name and version, the graphics API and its version, the renderer |
| `vram_mb` | `2048` | the graphics memory on Windows and, where the driver has it, Linux (below) |
| `mon` | `[{"w":1920,"h":1080,"hz":60,"sc":1.0,"on":true}, …]` | one entry per monitor: resolution, refresh rate, scale, and `on`, the one the game window is on |
| `ui_scale` | `1.0` | the UI scale setting |

**The operating system.** `os` is the distribution's name in lower case and `os_ver` its version: `ubuntu` `24.04`,
`windows` `11 24H2`, `macos` `15.2`, `arch linux` `rolling 6.17`. The game and the command-line setup read them in Rust
with the `sysinfo` crate[^sysinfo] (`crates/iaf-telemetry/src/system.rs`), so both send the same values: on Linux the
`NAME` and `VERSION_ID` of `/etc/os-release`, with any character outside letters, digits, space, `.`, `_` and `-`
left out (`Debian GNU/Linux` is `debian gnulinux`). Godot's `OS.get_version()` is not used: on Linux it gives the
kernel's build line (`#1 SMP PREEMPT_DYNAMIC …`, checked on Arch, 9 December 2026). On Windows the build number
(`26100`) is mapped to the release name (`11 24H2`); a build older than 10 21H2 is sent as `10.0.<build>`. A rolling
distribution has no version, so the game sends `rolling` and the kernel's major and minor version (§10). The cores
are the logical cores, the RAM `sysinfo`'s total.

**The graphics card.** Godot's own calls give most of it: the model (`RenderingServer.get_video_adapter_name()`), the
vendor and type (`get_video_adapter_vendor()`, `get_video_adapter_type()`), the API's version
(`get_video_adapter_api_version()`) and, on Linux and Windows only, the driver's name and version
(`OS.get_video_adapter_driver_info()`; macOS gives none, and on Linux it is the kernel module's name and version, such
as `i915`, not Mesa's). VRAM is the exception: the rendering device reports the memory in use, not the card's total
(inferred from Godot's class reference; to confirm on 4.7). The decision (§10): `vram_mb` is sent on Windows and on
Linux where the driver's sysfs file has it (`mem_info_vram_total`, amdgpu), and is absent elsewhere. On Windows the
game reads each display adapter's `HardwareInformation.qwMemorySize` in the registry (the value Windows' display
settings show), with the `windows-sys` crate the setup already uses, not DXGI: DXGI is a COM interface that
`windows-sys` does not cover. The largest card counts. Which OS gives which value (9 December 2026):

| field | Linux (Arch, Intel Iris Xe) | Windows 11 (the PC) | macOS |
|---|---|---|---|
| `os`, `os_ver`, cores, RAM | yes (`arch linux`, `rolling 6.17`) | yes (`windows`, `11 25H2`, 4 cores, 16 GB) | open: not checked |
| `gpu_driver` | the kernel module (`i915`), no version | open: not checked | none (Godot's class reference) |
| `vram_mb` | amdgpu only (none on this Intel card) | yes (8192) | none |

The game cleans each value to the schema: `gpu` and `gpu_driver` keep printable ASCII only, `api` `opengl3` is sent
as `opengl`, `api_ver` keeps its leading digits and dots, a monitor without a size is left out, and an empty driver is
left out.

**The monitors.** Godot gives the count, sizes, refresh rates and the current screen on every OS
(`DisplayServer.get_screen_count()`, `screen_get_size()`, `screen_get_refresh_rate()`, `window_get_current_screen()`).
`screen_get_scale()` gives a real value on macOS and Wayland; on Windows and X11 it is 1.0. A value the system does
not report (a refresh rate of -1) is left out.

### 2.3 A flight

| field | example | meaning |
|---|---|---|
| `mission`, `kind`, `jet` | `2012`, `training`, `f16i` | the mission number, its section, the jet's id |
| `result` | `pass` | pass, fail, quit, crash (the aircraft), ejected |
| `why` | `no_taxi_clearance` | a training flight without a pass: the reason, one name from the fixed list below; absent otherwise |
| `why_item` | `sink_rate` | with `why` `item_unsat`: the graded item that was Unsatisfactory (its id in the course's data) |
| `min` | `24` | minutes flown, whole |
| `load_ms` | `4199` | the flight's loading time (the `loading: done at` line, docs/logs.md §2) |
| `ft_ms` | `{"p50":16.4,"p95":24.1,"p99":41.0,"max":212.0}` | frame time percentiles over the flight, in milliseconds |
| `fps` | `58.2` | the average FPS over the flight |
| `phase` | `{"start":{"fps":58.2,"p50":16.4,"p95":24.1}, "cruise":{…}, "busy":{…}}` | the average FPS and the frame time (median and 95th percentile) of each phase |
| `stalls`, `hangs` | `1`, `0` | the count of `stall:` and `hang:` lines (frames over 250 ms; the watchdog) |
| `settings` | `{"preset":"low","msaa":"off",…}` | the full snapshot of the settings the flight ran with (below) |

**Why a lesson was not passed.** The user, 28 December 2026: "so maybe we need to add to telemetry the why...". `why`
is the rule that failed the flight first: one of the training scorer's fail reasons (`Why` in
`crates/iaf-tools/src/training.rs`, the same list as the schema's), such as `hot_start`, `no_taxi_clearance`,
`off_pavement` or `over_time`. Three names are no rule: `left` (the player ended the flight with nothing failed),
`shot_down` and `no_score` (the flight could not be scored). A flight has no restart of its own: Fly again after
leaving counts as `left` and a new flight. It never holds text, a place or a time.

**FPS.** The frame-time percentiles are the FPS: FPS = 1000 / frame time in ms. A median of 16.4 ms is 61 FPS; the
95th percentile of 24.1 ms is 41 FPS, the speed of the slowest 5% of frames; 41.0 ms is 24 FPS, the "1% low". The
game computes the percentiles in milliseconds and the average FPS from the frame count over the time. The three
phases are: **start-up**, the first 60 seconds after loading; **the busiest minute**, the minute of the flight with
the highest 95th percentile; **cruise**, the rest. A flight under three minutes has `start` only.

**Settings.** Every flight event carries the whole snapshot of the settings it ran with: the Graphics preset and each
graphics setting, the sim options, and the fixed list of switches and choices (on / off, or a value from a fixed
list, never free text; no key or joystick bindings). A setting changed during a session shows in the next flight's
snapshot, so a change needs no event and there is no separate "run". The list is about 60 entries (inferred from
`Settings`' defaults); `Settings.changed_settings()` is the model for reading them.

### 2.4 Screens

One event per session: how many times each front-end screen was opened, by the screen's fixed name (`hangar`,
`missions`, `training`, `briefing`, `loadout`, `settings`, `debrief` and the rest of [front-end.md](front-end.md)'s
table).

### 2.5 The campaign and the course

| field | example | meaning |
|---|---|---|
| `id`, `day` | `epic_fury`, `3` | the campaign and its day ([campaign-plan.md](campaign-plan.md)) |
| `result` | `day_done` | day done, day failed, left |

The training course's progress is in the flights' events: the lesson is the mission number, the grade is `result`,
and `why` says what stopped a lesson that was not passed (§2.3).

### 2.6 Setup

Setup has its own events, apart from the game's start event: setup renders nothing, so it sends no GPU, monitor,
flight or screen fields. It sends under the same consent as the game (§4.7). Every setup event has the game's
envelope fields: the batch's `id` and the event's `t`, `ts` and `channel` (§2.2).

**The setup's start** (`setup_start`), once per wizard run or command-line run:

| field | example | meaning |
|---|---|---|
| `build`, `version` | `cfd7ec58`, `0.2.0-nightly.20261207+cfd7ec58` | the same as the game's start (§2.2) |
| `os`, `os_ver` | `ubuntu`, `24.04` | the same as the game's start (§2.2) |
| `cpu_cores`, `ram_gb` | `8`, `16` | the same as the game's start |
| `disk_gb` | `212` | the free disk where the data goes, in whole GB, at the start |

**The run** (`setup_run`), once at the end:

| field | example | meaning |
|---|---|---|
| `optional` | `["voices","scenery"]` | which optional steps the player ticked (step names from the fixed list) |
| `total_sec` | `1260` | the total time from the first page to the last step |
| `outcome` | `done` | done, failed, cancelled |

**Each step** that ran (`setup_step`):

| field | example | meaning |
|---|---|---|
| `step` | `terrain` | the step's name, as `iaf-sim` names it |
| `outcome` | `done` | done, failed, skipped, cancelled |
| `sec`, `dl_mb` | `412`, `380` | its time, and the MB it downloaded (the Survey sheets that came through the browser's tabs not counted) |
| `mbit` | `74` | the download speed in whole Mbit/s (absent without a download) |
| `retries` | `0` | how many times a download was retried |
| `error` | `null` | a class from a fixed list (download, disk full, no write permission, checksum, converter), never the error's text |

### 2.7 Crashes and hangs

| field | example | meaning |
|---|---|---|
| `kind` | `panic` | a Rust panic, the crash page, a hang (the watchdog), or an unclean exit (the game found its "running" mark from the last start: that run ended with no quit asked for and Windows not shutting down) |
| `where` | `crates/iaf-ai/src/bfm.rs:214` | for a panic, the source file and line, from the panic hook (`crates/iaf-godot/src/lib.rs`), only when the path is relative to the repo (a dependency's path can be absolute and hold the user name; then nothing is sent); for the crash page, its fixed reason (`shaders`, `loading_stopped`, `ground_data`, `flight_start`), and for any other error where it came from: the game's script and line (`shared/terrain/terrain_view.gd:498`), or one word made from the engine's source file (`engine_rendering_device`; a released build keeps no script lines for these, so an error the game's own scripts report with `push_error` reads `engine_variant_utility`); `other` when neither fits |
| `step` | `terrain` | the loading step, when it happened during a flight's start |
| `stack` | `["iaf_ai::bfm::Bfm::tick", …]` | the function names of the panic's backtrace, only those of the game's own crates |
| `minutes_in` | `12` | minutes since the start |

A hang (the user, 15 December 2026: "Hang reports with details in telemetry?", "yes") also carries what the game was
doing and on what system, so it can be found without the player's log:

| field | example | meaning |
|---|---|---|
| `no_frame_s` | `30` | the seconds without a frame when the watchdog recorded it |
| `step_s`, `load_s` | `31`, `64` | in a flight's loading: the seconds since its step (sub-step) began, and since the loading began |
| `frames` | `[{"step": "scenery", "ms": 2135, "script": 1984, "draw": 151, "pipes": [0, 14, 20]}, …]` | in a flight's loading: its last 16 frames over 100 ms (the log's `loading: frame` lines, docs/logs.md), oldest first: the step, the frame's ms, the main loop's part (script) and the drawing's (draw), and the pipelines Godot compiled in it (draw, specialization, surface) |
| `native` | `["main (Modern IAF)", "Main::iteration() (Modern IAF)", …]` | on macOS: the main thread's heaviest call path from the watchdog's `sample`, outermost first, each a function's name and its binary's name; no address and no path (a frame with a `/` is left out) |
| `settings` | `{"antialiasing": "taa", "clouds": true, …}` | the settings snapshot of §2.3 (anti-aliasing, clouds, scenery, shadows and the rest), taken when the last flight's loading began |
| `win` | `[1440, 900]` | the game window's size in pixels, at the same time |
| `os`, `os_ver`, `gpu`, `gpu_driver`, `api`, `mon` | `macos`, `15.2`, `Apple M2`, … | the start event's fields of the same names (§2.2) |

A hang outside a loading has no `step_s`, `load_s` or `frames`; one before the first flight has no `settings` or
`win`. The GDScript stack is not sent: Godot gives a script stack only of the thread that asks, and the watchdog's
own thread is not the stuck one. Each field is fitted to the schema (§5.8) on its own, and a hang event is at most
4 KB: past it the outermost `native` frames go first, then the oldest `frames`, then `settings`, then `mon`
(`collect::HANG_BYTES`).

A panic's message is not sent: it can hold formatted values, paths among them (inferred). The log's last lines are
not sent either; they stay what the crash page's GitHub button offers, which the player sends himself. A hang's
`frames` are the numbers of its loading lines, with the step as an identifier, not the lines.

### 2.8 Size per session

Measured on sample events with the fields above (2026-12-07, the compact JSON, two monitors, a settings snapshot of 61
entries, `channel` on every event): the start 469 bytes, a flight **1,121** (the snapshot is 739 of them), the screens
133, a campaign day 100, a crash 179, the envelope 83. A hang with its details (§2.7): about 2.4 KB with 16 loading
frames and the snapshot, at most 4 KB with macOS's call path (measured 2026-12-15). A session with a start, two flights
and the screens is one batch of about **2.9 KB**. A month of daily play is under 100 KB. The 16 KB limit of §5.2 holds
about 14 flights in one batch; the spool's 256 KB cap (§6) holds about 230.

Setup, once per install: the setup start 198 bytes, the run 128, a step 154. A run of ten steps is one batch of about
**1.9 KB**.

### 2.9 Who is counted

Every install that allows telemetry sends all its events: no random sample. At about 3 KB a session the full
stream costs nothing to send (§5.1), and a sample would hide rare crashes (inferred).

### 2.10 What is not collected

The things the questions in §1 do not need stay out: the pilot log's contents, the debrief's details (scores,
kills, targets), positions in the world, keypresses, the joystick's model, the country and the time zone, and
anything from the Jane's IAF reborn game (decision 6: Modern IAF only).

## 3. Opt-out or opt-in: the law

### 3.1 The EU: ePrivacy decides, and it asks for consent

- **The rule.** Article 5(3) of the ePrivacy Directive allows storing information on a user's device, or reading
  information from it, only with the user's consent, unless it is for sending a communication or strictly necessary
  for a service the user asked for[^epd].
- **It covers our game.** The EU's data protection board says the rule covers any information, personal or not
  (§10, §12), and that software installed on the device which sends information to an API on the network is
  "gaining access" (§33); information the software produces locally and then sends is covered too (§53)[^edpb]. So
  the install id, the GPU's name and the frame times all fall under it, though none of them names a person.
- **No exemption fits.** Analytics is not "strictly necessary": the regulators' 2012 opinion says first-party
  analytics is low risk but not exempt, and asks the law to add such an exemption[^wp194]. A crash report is not
  necessary to play either (inferred).
- **National exceptions.** France's regulator lets audience measurement run without consent, with a notice and a
  way to object, on conditions: the publisher's own use only, no cross-matching, identifiers live 13 months at most,
  the IP shortened[^cnil]. Its page speaks of sites and mobile apps; desktop games are open.
- **A change on the way, not in force.** The EU's "Digital Omnibus" proposal (November 2025) would add a consent
  exemption for aggregated audience measurement for the provider's own use. In late 2026 it was still in the
  legislative process, its text changing between Council drafts[^omnibus] (second-hand: law firm and lobby
  papers).
- **GDPR on top.** The install id, joined to a session's events, is pseudonymous data, and the GDPR treats online
  identifiers as personal data when a person can be singled out by them (Recital 30, Article 4(1))[^gdpr]. An IP address
  the server receives can be personal data too[^breyer]. Whether pseudonymous data is personal data for a recipient who
  cannot re-identify it depends on the means that recipient has[^srb]. The GDPR applies to a project outside the EU that
  monitors behaviour in the EU (Article 3(2))[^gdpr]; a free game's telemetry may be such monitoring (inferred; a point
  for a lawyer). Where ePrivacy asks for consent, the GDPR's "legitimate interest" cannot replace it (inferred from the
  EDPB's reading that the two apply side by side[^edpb]).

**Answer for the EU:** usage, performance and crash telemetry need **opt-in** consent in the EU on today's law,
with France's narrow exception and the Omnibus as possible later relief.

### 3.2 The UK: opt-out allowed for statistics

Since the Data (Use and Access) Act 2025, the UK's PECR lets a service store or read information without consent when
its sole purpose is statistics on how the service is used, to improve it; it is shared with no one except to help with
that; the user gets clear and comprehensive information; and the user gets "a simple means of objecting, free of
charge"[^pecr]. That is opt-out. The exception is for an "information society service" (paragraph 5(1)(a))[^pecr];
whether a free game, downloaded and played offline, is one is open (a point for a lawyer). The same schedule excludes
"information automatically emitted by the terminal equipment" (paragraph 5(2))[^pecr]; whether a GPU's name read by the
game counts as that is open.

### 3.3 Israel: notice, purpose and security; opt-out fits

- Amendment 13 to the Privacy Protection Law (published 14 August 2024, in force 14 August 2025[^pearl]) defines
  personal information as data on a person who is identified or "can be identified with reasonable effort", by an
  identifying detail such as an "online identifier" (מזהה מקוון)[^ppl13]. An install id that groups one computer's
  events is such an identifier when it can be tied to a person (inferred).
- Israel's law has no rule like ePrivacy's on reading from the device (inferred: none found in the amended law).
- Section 11 asks whoever requests personal information to say whether giving it is a legal duty or the person's
  free will, the purpose, who receives it, and, since Amendment 13, the result of not agreeing and the controller's
  name and contact, and the person's rights to see the information (section 13) and to have it corrected (section
  14)[^ppl13]. A first-run notice and the privacy page (§7) carry all of these.

**Answer for Israel:** opt-out with a clear notice, a stated purpose and an off switch fits the law (inferred;
the point for a lawyer: whether the notice line plus the privacy page meet section 11).

### 3.4 What similar projects do

| project | what it sends | default |
|---|---|---|
| Godot (the engine) | nothing: the editor's only personal data is the Asset Library's requests[^godot]; the project counts its users from downloads because the engine has no tracking[^godotstats] | none |
| OpenTTD | a survey after each game: settings, add-ons, game length, OS and CPU; the player can review it in Game Options; the IP never stored with the results; results published only over 100 surveys[^openttd] | opt-in |
| KDE | application statistics through KUserFeedback; no unique device, install or user id; the IP never stored with the data; information available offline[^kde] | opt-in |
| Steam's hardware survey | hardware and software, monthly, a random sample is asked; "optional, and anonymous"[^steam] | opt-in |
| Go's toolchain | counters kept on the computer; uploaded only after `go telemetry on`; published weekly[^go]. Proposed as opt-out in February 2023 and changed to opt-in after the community's objections[^go58894] | opt-in |
| Audacity | planned basic telemetry in May 2021, withdrew it within days after a user outcry, kept opt-in error reports[^audacity] | opt-in (errors) |
| Firefox | technical and interaction data, with a setting to turn it off[^firefox]; small crash pings automatic unless that setting is off, full crash reports sent when the user chooses[^ffcrash] | opt-out (crash reports: the user's choice) |

Open projects of our kind (OpenTTD, KDE, Go) ask first. Firefox is the large opt-out case, with its own crash
reports still the user's choice.

### 3.5 The decided split

The game cannot tell where the player is before it sends: the server's IP lookup comes too late, and nothing may
leave before the player has chosen. So the rule is the same everywhere, and it is the strictest one: **every player
is asked once, on the first run, and can change the answer later in Settings, General** (the user's words: "all are
asked once, with an option to opt-out on general settings"). That is lawful in the EU, the UK and Israel (§3.1 to
§3.3).

| group | EU | UK | Israel | decision |
|---|---|---|---|---|
| start, flights, screens, campaign, setup (§2.2–§2.6) | opt-in | opt-out allowed | opt-out allowed | the first-run question "Send" / "Don't send"; nothing is sent before an answer; the Settings switch **Usage data** changes it |
| crashes and hangs (§2.7) | opt-in | opt-in (inferred: a crash report is not usage statistics) | opt-out allowed | one setting, **Crash reports**, asked beside the usage question on the first run (the user: "one settings") |
| install id | opt-in | opt-out allowed | opt-out allowed | made only after the first "Send" to either question |

## 4. The player's side

The UI below was approved on the Approvals page (A174, 9 December 2026).
Each reuses an existing pattern: the update dialog's look (docs/release.md §7) and the Settings screen's rows.

### 4.1 The first-run notice

Shown on the first screen the player meets: the setup wizard's first page for a new install, the Hangar for an
install from before telemetry. Two questions in the screen's normal text size, each a line with two buttons.

| | English | Hebrew |
|---|---|---|
| usage data | Send usage data, with no personal details, to help improve the game? | לשלוח נתוני שימוש, ללא פרטים אישיים, לשיפור המשחק? |
| crash reports | Send a report when the game crashes? | לשלוח דוח קריסה כשהמשחק קורס? |
| the buttons of each | Send · Don't send | לשלוח · לא לשלוח |

Hebrew: the infinitive forms keep it gender-neutral and formal. The terms are those Hebrew software already uses
(searched 7 December 2026):

- **"נתוני שימוש"**: the title of Google's Hebrew Chrome help page, "איך Chrome שומר על הפרטיות של נתוני השימוש ודוחות
  הקריסה"[^chromehe], and the words of its setting, "Chrome ישלח מדי פעם נתוני שימוש אל Google"[^chromehe]. Android names
  the same setting "אופן השימוש בנתונים וניתוח הביצועים"[^androidhe] and Windows calls its data "נתוני אבחון"[^winhe]; we
  take Chrome's, the nearest to what the game sends.
- **"דוח קריסה"** (plural "דוחות קריסה"): the same Chrome page[^chromehe]. Windows' pages use "קריסה" for the crash
  dump[^winhe]. The crash page keeps its own name, "דף התקלה" (`modern-iaf/manuals/text/he/terms.yaml`), because it is
  a different thing.
- **"לשלוח" / "לא לשלוח"**: Windows' "אם תבחר לשלוח נתוני אבחון אופציונליים"[^winhe] and Chrome's "לשלוח"[^chromehe]
  use the infinitive "לשלוח"; the refusal is its negation (inferred).
- Not found: the privacy screens of Israeli banks' and government apps (no text of them was found online); Mozilla's
  Hebrew help has no Hebrew page for crash reports.

The line does not say "anonymous": the install id makes the data pseudonymous, not anonymous (§3.1). The two
questions share **one panel** (the user, 7 December 2026: "A174 one panel", Option A); the mock is approved as shown on
the Approvals page (A174).

### 4.2 The setting

Settings → General, beside "Updates on start": **Usage data** ("נתוני שימוש") and **Crash reports** ("דוחות קריסה"),
each with Send / Don't send. Off stops sending that group at once and deletes its events from the local spool. Two
more rows under them:
- **Show what is sent** ("הצגת הנתונים הנשלחים"): §4.3.
- **Delete my data** ("מחיקת הנתונים שלי"): §4.4.

### 4.3 Show what is sent

A panel in the front end's look with the spool as it will be sent: the envelope and each event, as indented JSON,
plus the last batch sent and its day. It is the same bytes the sender sends (one Rust function makes both). The
install id is shown, so a player can quote it to the project.

### 4.4 Deleting the data

**Delete my data** sends one request with the install id, which deletes every row of that id on the server (§5.4),
then makes a new install id. Offline, the request waits in the spool and goes with the next batch. A player without
the game (uninstalled) asks through the privacy page's contact with the id, or without it: the server cannot find
an install's rows without its id, and the GDPR does not ask the project to collect more to identify a person
(Article 11)[^gdpr]. Turning a switch off does not delete; deleting does not turn a switch off (each says so in its pane
line).

### 4.5 Nothing before the notice

- The game makes no install id and sends nothing until the notice was answered.
- The setup path is §4.7. Setup's events from before the answer are kept locally and sent only after a yes; after a no they are dropped.
- Test, CI and agent runs record nothing into the game's folder, never send and show no notice. One rule in the
  crate (`iaf_telemetry::test_run`) decides it for the game, the setup wizard and `iaf-sim`: `IAF_DEFAULT_SETTINGS=1`
  (spaces and quotes around the 1 dropped, as cmd's `set …=1 && …` leaves one), a `CI` variable, a headless display
  (`--headless`, `--display-driver headless`), a script run (`-s`, `--script`), an editor tool run (`--import`,
  `--export-*`, `--doctool`, `--check-only`) and `--mission`.
- **Local builds** (`channel` `local`, §2.2) send like any other build, under the same consent and the same first-run
  question, marked `channel: local` (the user: "they should sent in dev mode also, just with a flag so it can be
  easily ignored in statics"). Every event carries its channel, so the server and the dashboard can leave them out
  (§5.7).

### 4.6 The README

Modern IAF's README (`modern-iaf/README.md`) and the install `README.txt` in each download bundle
([docs/release.md](../../docs/release.md) §1, "README.txt") disclose telemetry fully (the user: "full discloser in readme, o/c"). The
same section, in both, says:

- **what is sent**, field by field, or a short list of the groups (system, graphics card and monitors, the game's
  build, the language, the settings each flight ran with, screens and missions used, frame rates, setup steps, crash reports) with a
  link to §2's full list;
- **why**: to fix crashes and slow frames and to see what to improve;
- **that the player is asked once**, on the first run, and **the setting that turns it off** (Settings, General, Usage
  data and Crash reports);
- **Show what is sent**, the view of the data before it leaves the computer (§4.3);
- **how to delete the data**: Delete my data, or a request through the contact (§4.4);
- **the privacy page** (§7.1).

One text feeds both files, so they cannot differ: the section of `modern-iaf/README.md` between the `telemetry-en` and
`telemetry-he` marks, which `tools/release/bundle.sh` copies into README.txt after the game's setup part, English and
Hebrew.

### 4.7 Setup

The setup wizard is the first thing a player runs, so the first-run question (§4.1) is asked on a page of its own
before Welcome, only while an answer is missing. The wizard stores the answer as the game's own setting (Usage data and Crash reports, §4.2), and the game reads
it at start, so the game never asks again (the user: "setup tick is the default for the game when started, so it won't
be asked twice").

- **Skipped setup.** If setup is not run (a copied install, the command-line setup), the game asks at its first
  start.
- **Events.** Setup's events (§2.6) are sent from the wizard after a yes. Those from before the answer are kept
  locally, sent after a yes and dropped after a no.
- **The command-line setup** (`iaf-sim`, `iaf-setup`) reads the same saved answer. If the question was never answered,
  it sends nothing and does not ask.
- **The switch.** The Settings switches (§4.2) turn off both the game and setup.

## 5. The server

### 5.1 A Cloudflare Worker with D1

The domain is already at Cloudflare. A Worker at `t.moderniaf.fly` takes `POST /v1/batch` and `POST /v1/delete`,
and writes to a D1 (SQLite) database.

- **Cost.** The free plan: 100,000 Worker requests a day[^cfworkers], and D1's 100,000 rows written and 5 million
  rows read a day, 5 GB stored[^d1]. One batch per session with about five events is 1 request and 5 rows; the
  free plan carries about 20,000 sessions a day by rows written (100,000 rows a day over 5 rows a session; inferred). By storage it is about 19,000: 5 GB over 90 days of 2.9 KB sessions, counting the JSON bytes only (inferred; §2.8). Past that, Workers Paid is $5 a month with 10 million
  requests[^cfworkers] and 50 million rows written[^d1].
- **Why not a crash collector.** Sentry self-hosted needs 4 cores, 16 GB RAM and 20 GB disk[^sentry]. GlitchTip
  needs 256 MB with PostgreSQL and takes Sentry's SDKs[^glitchtip][^glitchtipdocs], but it still needs a server to
  run and patch. Our crash events are fixed fields (§2.7), so one table in D1 holds them; the Worker is one
  service, not two.

### 5.2 What the Worker checks

- The body is at most 16 KB, JSON, of a `v` it knows (§5.8); every event's type and field is on the schema's list, and
  values within their range. Anything else is refused whole (400), not stored. One exception: a flight's `why` that this
  server does not know (a newer game's) is taken out with its `why_item`, an unknown `why_item` alone, and the rest of the
  batch is stored.
  A server older than the field refuses the batch, and the game sends that batch once more without it.
- A rate limit per IP (Cloudflare's rate-limiting binding: the IP is a counter key in memory, not stored): 5
  requests a minute, batches and deletes together. The binding counts per 10 or 60 seconds only, so the 30 an hour
  first planned cannot be set. Over it: 429, and the game keeps the spool for later.
- An event stamped more than a day ahead is refused. An event sent twice (the same install id and the same bytes)
  is stored once. An event older than the raw window (§5.4) is dropped, since its day is already folded.
- No cookies, no redirects. The only paths are the events, the delete path and the dashboard with its API
  routes (§5.7).

### 5.3 What is stored

- Each event as one row: the install id, the time `ts`, the type, the fields, and the build, OS and GPU of the
  install's start before it (from the same batch, or else the latest stored), so the dashboard can group flights and
  crashes by them. No IP, no user agent, no country, no time zone. The
  Worker's request logs (Workers Logs) stay off, so Cloudflare keeps no per-request record for the project to read
  (inferred: their logs are opt-in per Worker).
- Cloudflare is the processor; its own network logs are under its terms (open: their retention for Workers on the
  free plan).

### 5.4 Retention and aggregation

| data | kept |
|---|---|
| raw events | 90 days, then folded into daily counts per build, OS, GPU model and setting (no install id) and deleted |
| crash events | 180 days (a bug can wait for its fix that long), then counts per `where` |
| daily counts | kept; they hold no id |
| a deletion request | carried out at once; the request itself is not stored |

A scheduled Worker (Cron Trigger, 03:17 UTC) does the folding once a day, in one transaction, so a second run finds
nothing to fold. The `daily` table counts events per day, type, channel, build, OS and GPU, and per one dimension: a
flight's preset, result, mission, reason with its mission (`why`) and p95 frame-time bucket, a campaign day's result, a setup step's outcome, a setup
run's outcome, a crash's `where`.

### 5.5 Who sees it

The project's maintainer, through the Cloudflare dashboard and `wrangler d1` queries. Nobody else has the account.

The last hangs with their details (§2.7), read only, from `backend/telemetry/`:

```sh
env -u CLOUDFLARE_API_TOKEN npx wrangler d1 execute moderniaf-telemetry --remote --command "SELECT ts, build, os, gpu,
  json_extract(data, '\$.step') AS step, json_extract(data, '\$.no_frame_s') AS stuck_s,
  json_extract(data, '\$.load_s') AS load_s, json_extract(data, '\$.frames') AS frames,
  json_extract(data, '\$.native') AS native, json_extract(data, '\$.settings') AS settings
  FROM events WHERE t = 'crash' AND json_extract(data, '\$.kind') = 'hang' ORDER BY ts DESC LIMIT 10"
```
Totals on the site are decided for later (decision 5): a page like OpenTTD's, each table published only over 100
installs[^openttd]. Nothing of it is built in the phases of §8.

### 5.6 Where the server's code lives

The user, 7 December 2026: "yes own "backend" folder maybe, if we plan to add more things in the future". The server's
code is in this repository under a top-level `backend/` folder, so other services can sit beside it later. The
telemetry Worker is `backend/telemetry/` (`src/worker.ts`, `migrations/`, `wrangler.toml`, `schema/events.schema.json`,
`dashboard/`, its tests; [its README](../../backend/telemetry/README.md)).

- **Deploy.** The maintainer deploys with `wrangler`, by hand.
- **Secrets.** They live in Cloudflare's settings (Worker secrets), never in the repository.
- **CI.** CI checks the folder, lint and tests, and never deploys.
- **No data.** The folder holds code and schema only; the stored events are in D1.

### 5.7 The dashboard

The user, 7 December 2026: "lets have our own dashboard". A private page served by the same Worker at
`t.moderniaf.fly/dashboard`, locked with Cloudflare Access (Zero Trust's free plan), so only the owner's login opens
it. Its code is in `backend/telemetry/`. The user, 7 December 2026: "dashboard in react?" Yes.

- **The app.** A React app built with Vite[^vite], in `backend/telemetry/dashboard/`, served by the same Worker as
  static assets[^wsa] at `t.moderniaf.fly/dashboard`, behind Cloudflare Access as above.
- **Its data.** It reads aggregated JSON from the Worker's own API route, `/api/summary` (days, channels, build, OS). It never
  reads raw events; the SQL stays in the Worker.
- **Open issues and pull requests.** The user, 22 December 2026: "make the t.moderniaf.fly/dashboard show open
  issues/PR also on top of everything". The first section lists what is open in the public repository: the title with a
  link, issue or pull request, the author, the age, the comments, and whether the project has replied. A person's item
  without a reply is highlighted and comes first. The filters do not change it. The viewer's browser reads
  GitHub's public API itself, without a login, at most once in 5 minutes (the user, 23 December 2026: "it's open repo,
  why can't you just do un-auth?"). When GitHub does not answer, the section says so and shows the last
  good list with its age. Issue authors are never joined with installs.
- **Charts.** Recharts[^recharts]: a maintained React chart library with the bar, line and area charts the fixed
  charts need, and no wrapper to write. uPlot is the fallback if a chart with very many points is slow.
- **Mission names.** The user, 25 December 2026: "In the telemetry dashboard, write mission name and plane instead of
  number, please". The course has one funnel per jet, picked in the card's header, the jet with the most players first.
  Its rows carry the lesson's English title, with the number in the tooltip; a number the data does not know shows as
  `Mission 1234` in a last group, Other. Percentages, the amber step and the headline's sentence compare lessons of one
  jet only. The Worker resolves the stored numbers when it answers, from `src/names.json`, which `npm run names` writes
  from `modern-iaf/data`; `npm test` fails when the file is behind.
- **Why lessons are not passed.** Under the course's funnel, for the jet picked: each lesson's flights without a pass,
  counted by reason in plain words ("Taxi without clearance"), the most frequent first. Flights of games that do not
  send a reason are not in it.
- **Types.** The API's types come from the schema of §5.8 where they overlap, and from a small shared TypeScript file
  for the aggregates.
- **The look.** The user, 7 December 2026: "make it very cool dashboard with cool visuals". The look is a designed one,
  not a default admin theme: in the game's style, dark, with HUD-like accents, animated charts and clear big numbers.
  The design is shown as a mock with sample data and approved on the Approvals page before it is built (A175, "a175
  ok"). The fonts (Barlow Condensed, Inter) load from Google Fonts, as in the mock.
- **Insights.** The user, 7 December 2026, agreed. The Worker runs fixed rules over the range's aggregates. Each rule
  that fires becomes one sentence linked to its chart, and the headline is the top-ranked insight. The thresholds are in
  one config file (`src/config.ts`). No data leaves Cloudflare. The rules:
  - any GPU under 30 FPS at p95 on its most-used preset;
  - any crash site over 15 % of all crashes;
  - a build whose crash rate or p95 is clearly worse than the build before it;
  - the biggest funnel drop in the course and in the campaign;
  - a setup step whose failure rate jumped this week.
- **Later option, not planned:** a daily summary written by the Claude API from aggregates only, with no raw events and
  no ids. It needs an API key as a Cloudflare secret, costs a few cents a day, and needs a line in the privacy page
  (§7.1). It is shown under the rule insights and labelled as such.
- **Build and deploy.** CI builds the app and never deploys; the maintainer deploys with `wrangler` as before (§5.6).

- **Fixed charts:** FPS by graphics card and preset; crashes per build; where players stop in the course and the
  campaign; setup failures by step; installs and players per day; the OS and monitor mix.
- **Queries.** Aggregated SQL over D1. The same queries, the same API and the same components later serve the public
  totals on the website (§5.5).
- **Channel.** The charts and the public totals leave `local` events out by default, with a switch to show them.
- **Ad-hoc questions.** Cloudflare's D1 console.
- **Later option, not planned:** Grafana with the Workers Analytics Engine.

### 5.8 One schema for both sides

The user, 7 December 2026, on the backend: "no, TS or JS are fine"; then: "have the shared in JSON schema and import in
both? mabye?" The Worker stays in TypeScript. One JSON Schema file is the single source of the event format,
`backend/telemetry/schema/events.schema.json` (JSON Schema draft 2020-12), with `additionalProperties: false`
everywhere, so only the listed fields exist. The delete request's body is `schema/delete.schema.json`.

- **Two maps.** A flight's `settings` and the screens' `opened` are maps: each key a lower-case name, each value a
  yes / no, a number or a short lower-case word (or a list of words). The keys are not listed one by one, so a new
  setting or screen in a new build is not refused by the server.
- **Names as patterns.** Names from lists that grow (a step, a jet, a screen, a campaign) are lower-case identifiers;
  lists that are closed (a result, an outcome, an error class, a crash's kind, the GPU's vendor and type, the API, the
  renderer, the language) are enums. The GPU's model and driver take letters, digits, spaces and `()._+/,-` only. A
  crash's `where` is a repo-relative `path:line` (no `..`) or a fixed reason, and its `stack` holds only names that
  start with `iaf_`, without spaces.

- **The game, in Rust.** The game checks every event against the same schema file, built into the library
  (`crates/iaf-telemetry/src/events.rs`, the `jsonschema` crate[^jsonschema]), before it goes into the spool: an
  event the server would refuse (a field, a type, a value or a pattern the schema does not allow) never leaves the
  computer. A unit test runs the schema's samples (the valid pass, the invalid are refused) and checks a batch and a
  deletion request the module itself makes. Generated types (`typify`[^typify]) were not used: with the schema itself
  checking each event, types would add a second copy of it (9 December 2026).
- **The Worker, in TypeScript.** Types are generated with `json-schema-to-typescript`[^j2ts]. Incoming batches are
  validated at run time with `@cfworker/json-schema`[^cfworkerschema], which is made for Workers; Ajv's default mode
  compiles with `eval`, which Workers forbid[^ajv]. A batch that does not match is rejected (§5.2).
- **CI.** The samples in `schema/samples/valid/` (each must pass) and `schema/samples/invalid/` (each must be refused)
  run through both sides: the Worker's test and the game's Rust test read the same files. The CI job `telemetry` also
  regenerates the TypeScript types and fails when they differ from the committed ones.
- **The version.** The schema carries the format version `v` (§2.2). A breaking change raises it, and the Worker
  accepts the versions it knows.

## 6. Where the code goes

Per CLAUDE.md: collecting, storing and sending are Rust; GDScript shows the notice, the setting and the panel.

| part | where | what |
|---|---|---|
| events and spool | the crate crates/iaf-telemetry (built) | every event checked against the JSON Schema of §5.8 before it is spooled; the two answers, the install id and its 13-month renewal in `state.json`; the spool `spool.jsonl`, capped at 256 KB (oldest dropped); both in the telemetry folder of the user folder (`<user>/telemetry`). Its own crate, not iaf-tools: a change to iaf-tools' lib.rs would re-run every setup step (the stamps). |
| sending | the same crate (built) | one background thread started once per run, to `https://t.moderniaf.fly` (`SERVER`; `IAF_TELEMETRY_URL` at run time or at build time names another server, and an empty one turns sending off), when the run is not a test run (`test_run`, §4.5): at start it sends the previous runs' spool, then every 10 minutes. Nothing is sent at exit: the last session's events go at the next start, so quitting never waits on the network. Batches of at most 16 KB; a 2xx or a refusal (a 4xx other than 429) drops what was sent, anything else keeps it. |
| HTTP | the same thread | the `curl` program, as setup's downloads already use it (`crates/iaf-setup/src/steps.rs`, `crates/iaf-tools/src/imagery_run.rs`): no new crate. Windows 10 and later, macOS and Linux ship it; setup's checks already look for it (`crates/iaf-setup/src/checks.rs`). It runs with `-q` (no `.curlrc`), no console window and none of the game's open files, its working folder the telemetry folder (`alone::spawn_alone`; the body and the answer's headers go through files there), so a send still waiting when the game quits does not hold the game's folder against an update; the request carries a fixed User-Agent `ModernIAF/<build>` and nothing else of the player's. |
| the events (built) | `crates/iaf-telemetry/src/system.rs` (the computer, the start events), `collect.rs` (the flight, the settings, the screens, the campaign, setup, crashes) | each builder fits its fields to the schema: a value that cannot fit is left out, or the event is not made, so one odd value never loses an event |
| the start | `IafTelemetry.record_start(lang, ui_scale)` from the front end's first screen (`modern-iaf/menu/front_end.gd`), once per run | the graphics card and the screens read from Godot in Rust; the UI scale is the window's content scale (the sim has no UI scale setting) |
| frame times (built) | `IafTelemetry.flight_begin(load_ms)`, `frame(ms)`, `flight_end(info)` from the sim's part of the flight (`modern-iaf/flight/sim_flight.gd`) | each frame's real time (`Time.get_ticks_usec`, not the sim's scaled `delta`) from the end of the loading, kept in a list in Rust; a frame after frames the node did not see (a pause) restarts the clock. At the end Rust computes the percentiles, the FPS, the phases, the stalls (frames over 250 ms) and the hangs (frames of 30 s or more); a frame across a suspend counts as 600 s, the schema's longest. The result is ejected, crash (the jet), pass or fail from the debrief record (training, a campaign day, a raid), else quit; a training flight the player ends before anything passed or failed is quit |
| screens (built) | `IafTelemetry.screen(page)` from `front_end.gd` `show_page` when the page changes | counted in memory, recorded at the game's clean end (the extension's last stage) |
| campaign (built) | `IafTelemetry.campaign(id, day, result)` from `modern-iaf/flight/campaign_day.gd` | day done or failed at the day's end, left when the flight ends before it; the prologue has no day and no event |
| setup (built) | `SetupRun` (`collect.rs`) under the wizard's `IafSetup.sim_start` (`crates/iaf-godot/src/setup.rs`) and `iaf-sim` (`crates/iaf-setup/src/bin/iaf-sim.rs`) | no stamped source changed. A step's downloaded MB and speed come from its own log lines ("N MB to download", "downloaded X of Y MB, R MB/s"), its retries from its "retrying" lines; curl's own retries inside one download are not seen. `total_sec` runs from the run's start. `iaf-sim` records only when the game's Usage data answer is Send, in the game's user folder, never in a test run |
| crashes (built) | the panic hook in `crates/iaf-godot/src/lib.rs` (`telemetry::on_panic`); `IafTelemetry.crash(kind, what, step, source)` from `Settings.crash` (`modern-iaf/sim_settings.gd`); `IafTelemetry.hang(step, no_frame_ms, step_ms, native)` from the watchdog (`shared/util/timed_log.gd`), with `loading_begin(settings, window)` and `loading_frame(…)` from the flight's loading (`shared/terrain/terrain_view.gd`) kept in memory for it (`collect::hang`, `collect::native_path`) | a panic's place only for a path in the repository, `\` as `/`; its backtrace's frames of the game's crates, each frame the schema refuses left out. The crash page sends its fixed reason or the error's place (`collect::crash_where`, from the `file:line` the game's log gets with each error, `shared/util/timed_log.gd` `_source`), never its line. The running mark `running.json` {pid, start, alive, reported}: made when the folder opens, its sign of life once a minute on every screen (`IafTelemetry.alive`) and at each crash, removed as soon as the quit begins (`quitting`, from `Settings.quit` and its `_exit_tree`: closing may take up to 10 s more while a setup step stops) and when Windows shuts down or signs out (`watch_window`, `crates/iaf-godot/src/window.rs`; on Linux a run ended by the sign-out still counts as unclean); at the next start a mark whose game no longer runs and reported no crash is an `unclean` crash, its minutes from the start to the last sign of life. While another game runs, its mark stays |
| bridge | crates/iaf-godot/src/telemetry.rs, class `IafTelemetry` (built) | `open(dir, version)`, `consent(group)` / `set_consent(group, send)`, `record(event)`, `preview()` for §4.3, `id()`, `delete_remote()` |
| UI | `modern-iaf/menu/` (the notice, the General rows, the panel), `modern-iaf/setup/` (the question's page before Welcome), `strings_en.json` / `strings_he.json` | GDScript only shows and forwards |
| the server | `backend/telemetry/` (`src/worker.ts`, `migrations/`, `schema/events.schema.json`; built) | the Worker, deployed with `wrangler` by the maintainer; its folder is §5.6. The code is in this repository; the data is only in D1 |

**Frame time.** The game thread does only the per-frame call and, a few times a session, appends one event line to
the spool. The network is on the sender thread, which takes the spool aside (`sending.jsonl`) before it sends, so a
failed or slow send changes nothing in the game: the spool waits.

**Reuse.** The fields come from what the game already measures: the startup log (`settings.gd` `_log_startup`),
`Settings.changed_settings()`, the `stall:` and `hang:` lines' detectors, the loading timer, the panic hook, the
setup pipeline's step results, Godot's adapter, OS and display calls (§2.2). Telemetry adds a record call beside each, not a second measurement.

## 7. The privacy page and where it is mentioned

### 7.1 The site's page

A new page at privacy.moderniaf.fly (Hebrew under `/he`), served by the same Cloudflare setup as moderniaf.fly, built
by `site/src/build.py` like the others (its text in `site/src/content.py`, `PRIVACY`), linked in the footer of the
site. The build writes it to `privacy/` (English) and `privacy/he.html` on moderniaf.fly; privacy.moderniaf.fly
reaches it through a Cloudflare redirect rule (`privacy.moderniaf.fly/*` to `moderniaf.fly/privacy/*`), set up by
the maintainer (the server README's step 6). Its text (English; the Hebrew page says the same):

> **Privacy**
>
> Modern IAF is a free game. The project behind it is Modern IAF (contact: privacy@moderniaf.fly).
>
> **What the game sends.** If you allow it, the game sends usage data to the project's server at t.moderniaf.fly, and,
> if you allow that too, crash reports: your system's type (operating system and version, processor cores, memory,
> graphics card model, driver and memory, your monitors' sizes and refresh rates), the game's exact version, your
> language, the settings each flight ran with, which screens and missions you use, the results of missions and campaign
> days, how fast the game runs (frames per second), free disk space, setup steps, their times and failures, download
> sizes and speeds, the time of each event to the minute in UTC, and, in a crash report, where the game crashed or
> froze, and for a freeze what it was loading, its last slow frames, the game window's size and the game's call stack.
> Each install has a random id, made on your computer and renewed every 13 months.
>
> **What it never sends.** Your name, your pilot's name, your email, file paths, serial numbers, keystrokes, your
> country, your time zone or anything else that names you. The server does not store your IP address.
>
> **Why.** To fix crashes and slow frames, and to see what to improve. Nothing is sold or shared, and the data is
> used for nothing else.
>
> **Your choice.** The game asks you once, the first time you run it. Sending is your choice; the game works the same
> either way. Change it in Settings, General, Usage data and Crash reports. **Show what is sent** there shows the data before it leaves your computer.
>
> **Your rights.** You may ask to see the data stored under your install's id, and to have it corrected or
> deleted.
>
> **Deleting.** **Delete my data** in the same place deletes everything stored under your install's id. Or write to
> the contact above.
>
> **How long.** Raw data 90 days (crash reports 180 days), then only counts with no id.
>
> **Who.** The project's maintainer. The server runs on Cloudflare.
>
> **Other connections.** The game also checks for a newer version on start (Settings, General, Updates on start),
> setup downloads free map, terrain and model data from the project's storage at data.moderniaf.fly (on Cloudflare) or
> from their sources, and the crash page's GitHub button opens an issue you write and send yourself. None of these send telemetry. This website counts its page visits with Cloudflare
> Web Analytics, which uses no cookies.

### 7.2 Where else it is mentioned

| where | what |
|---|---|
| [front-end.md](front-end.md) | the notice, the General rows and the panel, with pictures |
| [docs/logs.md](../../docs/logs.md) | the spool file and the id file in the user folder |
| [docs/release.md](../../docs/release.md) §7 | beside the update check: the other network contact |
| [status.md](status.md) | its row |
| the game manual (manuals.md) | one paragraph in the settings chapter |
| [docs/credits.md](../../docs/credits.md) | nothing: telemetry adds no third-party asset or code |
| `modern-iaf/README.md` and the install `README.txt` of each download bundle | the full disclosure of §4.6, with the link to the privacy page |

## 8. Phases

| phase | what | effort planned |
|---|---|---|
| 0 | the user's decisions (done, 7 Dec 2026); the open items of §10; a lawyer's look at §3 if the user wants one | — |
| 1 | **built** (9 Dec 2026): the server in `backend/telemetry/`: the Worker, the JSON Schema and the CI check of §5.8, the D1 schema, the checks, the delete path, the daily fold, the dashboard's API route (`/api/summary`) and React app (§5.7); tested under a local `wrangler dev`. **Live** (9 Dec 2026) at `t.moderniaf.fly`: D1 `moderniaf-telemetry`, the Worker with its daily cron; `/dashboard` and `/api` behind Cloudflare Access since 10 Dec 2026 (the README's step 3) | 1 day |
| 2 | built: the Rust module, the events checked against the JSON Schema (§5.8), the spool, the id, the sender thread; unit tests (schema refuses unknown fields, spool cap, id rotation, nothing sent while off) | 2 days |
| 3 | built: the UI: the notice with its two questions (setup and Hangar), the two General rows, the panel; Hebrew and English; Approvals pictures | 2 days, plus the approval round |
| 4 | built: the events: start with hardware and monitors (and which OS gives which value, §2.2), flights with FPS, phases and the settings snapshot, screens, campaign, setup and the wizard's run | 2 days |
| 5 | built: crashes: the panic hook, hangs, unclean exits, the standing setting | 1 day |
| 6 | built: the privacy page on the site, the READMEs' disclosure (§4.6), the docs of §7.2, the manual's paragraph (Settings, General) | ½ day |
| 7 | **on** (10 Dec 2026): every build (the release bundles, a checkout's `./start-modern-iaf`) sends to `https://t.moderniaf.fly`, the crate's default server; only after the player's Send, never in a test run | — |

## 9. Tried and dropped

- **Option B: opt-out outside the EU's time zones** (7 December 2026). It kept opt-out for most players, with the
  first-run question only where the computer's time zone is in the EU (`Europe/…` zones of EU and EEA states), and a
  notice with OK / Turn off elsewhere. Dropped: the user chose to ask every player once. It also needed the time
  zone, which the game no longer reads or sends (§2.1).
- **A crash report asked on each crash** (7 December 2026). A "Send the report" button on the crash page with an
  "Always send" box. Dropped for one standing setting (decision 2).

## 10. Open

The user's answers of 7 December 2026: the privacy page is privacy.moderniaf.fly, the name "Modern IAF", the contact
privacy@moderniaf.fly, "the obvious match" (§7.1); the Hebrew terms from what Hebrew software uses ("look online fr
standard things", §4.1); VRAM and the rolling date: "you pick these", decided here:

- **VRAM.** The model name already tells a card's memory for almost every card, so `vram_mb` is sent only where the game
  can read it cheaply and the model leaves it open: on Windows (DXGI's dedicated memory, through a maintained crate
  named in phase 4) and on Linux where the driver has a sysfs file for it. Elsewhere it is absent: on macOS and on
  integrated GPUs the memory is the system's, which `ram_gb` already gives.
- **The rolling distribution.** `os_ver` is `rolling` and the kernel's major and minor version (`arch`, `rolling 6.14`),
  from one `uname` call. It dates the system to within weeks and reads no package manager's log or file path.

Still open:

1. **A lawyer's look** at §3.1 and §3.2 and at the time to the minute (§2.1), if the user wants one.
2. **The Hebrew wording of banks' and government apps' privacy screens** (§4.1), if the user wants it checked.

[^epd]: Directive 2002/58/EC (ePrivacy), Article 5(3), as amended by Directive 2009/136/EC:
    https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:02002L0058-20091219
[^edpb]: EDPB, Guidelines 2/2023 on the technical scope of Art. 5(3) of the ePrivacy Directive, version 2.0, adopted
    7 October 2024, paragraphs 10, 12, 33, 53:
    https://www.edpb.europa.eu/system/files/2024-10/edpb_guidelines_202302_technical_scope_art_53_eprivacydirective_v2_en_0.pdf
[^wp194]: Article 29 Working Party, Opinion 04/2012 on the cookie consent exemption (WP 194), section on first-party
    analytics: https://datenschutz.hessen.de/sites/datenschutz.hessen.de/files/2022-11/wp_194.pdf
[^cnil]: CNIL, "Sheet n°16: Use analytics on your websites and applications":
    https://www.cnil.fr/en/sheet-ndeg16-use-analytics-your-websites-and-applications
[^omnibus]: Taylor Wessing, "The Digital Omnibus: cookies" (2026, second-hand):
    https://www.taylorwessing.com/de/global-data-hub/2026/the-digital-omnibus-proposal/gdh---the-digital-omnibus---cookies;
    EDRi, ePrivacy position on the Omnibus (March 2026): https://edri.org/wp-content/uploads/2026/03/ePrivacy-position-omnibus.pdf
[^gdpr]: Regulation (EU) 2016/679 (GDPR), Recital 30, Articles 3(2), 4(1), 11:
    https://eur-lex.europa.eu/eli/reg/2016/679/oj
[^breyer]: Court of Justice of the EU, C-582/14 Breyer (19 October 2016), a dynamic IP address as personal data:
    https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:62014CJ0582
[^srb]: Court of Justice of the EU, C-413/23 P EDPS v SRB (4 September 2025), pseudonymised data and the
    recipient's means: https://eur-lex.europa.eu/case/EN/C_413_23_P
[^pecr]: The Privacy and Electronic Communications (EC Directive) Regulations 2003, Schedule A1, paragraph 5 (added
    by the Data (Use and Access) Act 2025): https://www.legislation.gov.uk/uksi/2003/2426/schedule/A1
[^ppl13]: חוק הגנת הפרטיות (תיקון מס' 13), התשפ"ד-2024, ספר החוקים 3287: the definitions of "מידע אישי" and "אדם
    הניתן לזיהוי", and the amendment of section 11:
    https://www.gov.il/BlobFolder/legalinfo/standards_law/he/laws_standards-law_law3287.pdf
[^pearl]: Pearl Cohen, "Israel: significant amendment to the privacy law takes effect" (second-hand):
    https://www.pearlcohen.com/israel-significant-amendment-to-the-privacy-law-takes-effect/
[^godot]: Godot Engine, privacy policy: https://godotengine.org/privacy-policy
[^godotstats]: Godot Engine, "Godot growth stats 2026": https://godotengine.org/article/godot-growth-stats-2026/
[^openttd]: OpenTTD survey, "Participate": https://survey.openttd.org/participate
[^kde]: KDE Community, Telemetry Policy: https://community.kde.org/Policies/Telemetry_Policy
[^steam]: Steam Hardware & Software Survey: https://store.steampowered.com/hwsurvey
[^go]: The Go Blog, "Telemetry in Go 1.23 and beyond" (2024): https://go.dev/blog/gotelemetry
[^go58894]: golang/go issue 58894, the telemetry design revised to opt-in: https://github.com/golang/go/issues/58894
[^audacity]: TechRadar, "Audacity reverses opt-in telemetry plans following user revolt" (May 2021):
    https://techradar.com/news/audacity-reverses-opt-in-telemetry-plans-following-user-revolt
[^firefox]: Mozilla, Firefox Privacy Notice: https://www.mozilla.org/en-US/privacy/firefox/
[^ffcrash]: Mozilla Support, "Crash reports in Firefox for Desktop": https://support.mozilla.org/en-US/kb/crash-report
[^cfworkers]: Cloudflare, Workers pricing: https://developers.cloudflare.com/workers/platform/pricing/
[^d1]: Cloudflare, D1 pricing: https://developers.cloudflare.com/d1/platform/pricing/
[^sentry]: Sentry, self-hosted requirements: https://develop.sentry.dev/self-hosted/
[^glitchtip]: GlitchTip, home page (Sentry SDK compatibility): https://glitchtip.com/
[^glitchtipdocs]: GlitchTip, installation requirements: https://glitchtip.com/documentation/install
[^chromehe]: Google, "איך Chrome שומר על הפרטיות של נתוני השימוש ודוחות הקריסה" (Chrome Help, Hebrew):
    https://support.google.com/chrome/answer/14746339?hl=he
[^androidhe]: Google, "Share usage & diagnostics information with Google" (Hebrew version, the setting "אופן השימוש בנתונים
    וניתוח הביצועים"): https://support.google.com/accounts/answer/6078260?hl=iw
[^winhe]: Microsoft, "אבחון, משוב ופרטיות ב-Windows" (Hebrew):
    https://support.microsoft.com/he-il/windows/אבחון-משוב-ופרטיות-ב-windows-28808a2b-a31b-dd73-dcd3-4559a5199319
[^typify]: oxidecomputer/typify, JSON Schema to Rust types: https://github.com/oxidecomputer/typify
[^jsonschema]: The `jsonschema` crate, JSON Schema validation for Rust: https://github.com/Stranger6667/jsonschema
[^j2ts]: bcherny/json-schema-to-typescript: https://github.com/bcherny/json-schema-to-typescript
[^cfworkerschema]: cfworker/cfworker, `@cfworker/json-schema`: https://github.com/cfworker/cfworker
[^ajv]: Ajv, "Security" and "Content Security Policy" (code generation with `new Function`):
    https://ajv.js.org/security.html
[^vite]: Vite, the build tool: https://vite.dev/
[^wsa]: Cloudflare, Workers static assets: https://developers.cloudflare.com/workers/static-assets/
[^recharts]: Recharts, a React chart library: https://recharts.org/
[^sysinfo]: The `sysinfo` crate, system information for Rust (MIT): https://github.com/GuillaumeGomez/sysinfo
