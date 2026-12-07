# Modern IAF: telemetry plan (proposal)

**Terms:** telemetry = facts about the game's use and health that the game sends to the project's server; event =
one record in it (one flight, one crash); install id = a random number that groups one install's events; opt-out =
on until the player turns it off; opt-in = off until the player says yes; EU = the EU and the EEA; "inferred" = our
own reasoning; "open" = no source was found.

This page is a proposal. Nothing on it is decided and nothing is built. It answers the user's question of 7 December
2026: "lets plan opt-out telemetry maybe?". §3 is the legal answer, §10 the questions that need the user's word.
Research date: 2026-12-07. This is research, not legal advice: §3 names the points a lawyer should check.

## 1. What telemetry would answer

Today the project learns about a fault only when a player opens an issue (the crash page's **Report the problem on
GitHub**, [front-end.md](front-end.md) §11) or the user sees it himself. Telemetry would answer:

| question | what answers it | used for |
|---|---|---|
| Where does the game crash or freeze, on which build and system? | crash and hang events (§2.7) | bugs first: the most frequent crash is the next fix |
| How fast does it run, per GPU and per graphics setting? | the flight's frame times (§2.3) with the start's hardware and settings (§2.2) | the Iris Xe target and each setting's cost; the default preset per GPU |
| Where does setup fail, and how big are the downloads? | setup steps (§2.6) | the setup wizard's failures; the download sizes the site states |
| Which missions, jets and screens are used? | flights (§2.3) and screens (§2.4) | what to build next; screens nobody opens |
| Where do players stop in the campaign and the training course? | campaign days (§2.5) and flights' results | the lessons or days where players give up |

Every question is answered by counts over many installs. None needs to know who a player is.

## 2. Exactly what is sent

### 2.1 Rules for every field

- **Fixed fields only.** Each event has a fixed list of fields, and each field is a number, a yes / no, or a value
  from a fixed list in the game's code (a mission number, a setting's value, a step's name). The game sends no free
  text it did not write itself: no log lines, no file paths, no error messages from the system.
- **Never sent:** names (the player's, the pilot's, the computer's, the user account's), email addresses, file
  paths, hardware serial numbers or MAC addresses, the IP address (the server sees it to answer; §5.3 keeps it out of
  storage), the exact time of day, the keys and joystick bindings, the settings file itself.
- **The install id** is a random 128-bit number (a version 4 UUID) made on this computer the first time telemetry is
  allowed to send. It is not made from the hardware. The player can reset it (§4.4), and the game makes a new one
  every 13 months (the limit France's regulator sets for analytics identifiers[^cnil]). It is kept in its own file
  under the user folder, not in `settings.cfg`, so an exported settings file (front-end.md §1) never carries it.
- **Dates, not times.** An event carries the UTC day it happened, not the hour.
- **Rounded values.** RAM in whole GB, minutes in whole minutes, download sizes in whole MB.

### 2.2 The envelope and the start

Every batch has an envelope: `v` (the format's version), `id` (the install id), `game` (`modern-iaf`) and the
list of events. Once per start, the game records:

| field | example | where it comes from today |
|---|---|---|
| `day` | `2026-12-07` | the clock, UTC date only |
| `build` | `cfd7ec58` | the extension's commit (`IafInfo.commit()`, [docs/logs.md](../../docs/logs.md) §2) |
| `os`, `os_ver` | `windows`, `11` | the startup log's OS line, major version only |
| `lang` | `he` | the language setting |
| `cpu_cores`, `ram_gb` | `8`, `16` | the startup log |
| `gpu`, `gpu_vendor` | `Intel(R) Iris(R) Xe Graphics`, `intel` | the startup log (the adapter's model name, the same for every unit of that model) |
| `api`, `renderer` | `vulkan`, `forward_plus` | the startup log |
| `win`, `ui_scale` | `1920x1080`, `1.0` | the window size and UI scale |
| `preset`, `changed` | `low`, `{"msaa":"off"}` | the Graphics preset and the settings changed from the default (`Settings.changed_settings()`), only those on a fixed list of switches and choices |

### 2.3 A flight

| field | example | meaning |
|---|---|---|
| `mission`, `kind`, `jet` | `2012`, `training`, `f16i` | the mission number, its section, the jet's id |
| `result` | `pass` | pass, fail, quit, crash (the aircraft), ejected |
| `min` | `24` | minutes flown, whole |
| `load_ms` | `4199` | the flight's loading time (the `loading: done at` line, docs/logs.md §2) |
| `ft_ms` | `{"p50":16.4,"p95":24.1,"p99":41.0,"max":212.0}` | frame time percentiles over the flight |
| `stalls`, `hangs` | `1`, `0` | the count of `stall:` and `hang:` lines (frames over 250 ms; the watchdog) |

### 2.4 Screens

One event per session: how many times each front-end screen was opened, by the screen's fixed name (`hangar`,
`missions`, `training`, `briefing`, `loadout`, `settings`, `debrief` and the rest of [front-end.md](front-end.md)'s
table).

### 2.5 The campaign and the course

| field | example | meaning |
|---|---|---|
| `id`, `day` | `epic_fury`, `3` | the campaign and its day ([campaign-plan.md](campaign-plan.md)) |
| `result` | `day_done` | day done, day failed, left |

The training course's progress is in the flights' events: the lesson is the mission number, the grade is `result`.

### 2.6 Setup

One event per setup step that ran: `step` (the step's name, as `iaf-sim` names it), `outcome` (done, failed,
skipped, cancelled), `sec` (its time), `dl_mb` (the MB it downloaded) and `error`, a class from a fixed list
(download, disk full, no write permission, checksum, converter) and never the error's text.

### 2.7 Crashes and hangs

| field | example | meaning |
|---|---|---|
| `kind` | `panic` | a Rust panic, the crash page, a hang (the watchdog), or an unclean exit (the game found its "running" mark from the last start) |
| `where` | `crates/iaf-ai/src/bfm.rs:214` | for a panic, the source file and line, from the panic hook (`crates/iaf-godot/src/lib.rs`), only when the path is relative to the repo (a dependency's path can be absolute and hold the user name; then nothing is sent); for the crash page, its fixed reason |
| `step` | `terrain` | the loading step, when it happened during a flight's start |
| `stack` | `["iaf_ai::bfm::Bfm::tick", …]` | the function names of the panic's backtrace, only those of the game's own crates |
| `minutes_in` | `12` | minutes since the start |

A panic's message is not sent: it can hold formatted values, paths among them (inferred). The log's last lines are
not sent either; they stay what the crash page's GitHub button offers, which the player sends himself.

### 2.8 Size per session

Measured on the sample events above (2026-12-07, `wc -c` of the compact JSON): the start 321 bytes, a flight 176,
the screens 125, a campaign day 61, a setup step 94, a crash 188. A session with a start, two flights and the
screens is one batch of **880 bytes** with its envelope. A month of daily play is under 30 KB.

### 2.9 Who is counted

Every install that allows telemetry sends all its events: no random sample. At about 1 KB a session the full
stream costs nothing to send or store (§5.1), and a sample would hide rare crashes (inferred).

### 2.10 What is not collected

The things the questions in §1 do not need stay out: the pilot log's contents, the debrief's details (scores,
kills, targets), positions in the world, keypresses, the joystick's model, and anything from the Jane's IAF reborn
game.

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

### 3.5 The proposed split

The game cannot tell where the player is before it sends: the server's IP lookup comes too late, and nothing may
leave before the player has chosen. So the choice of rule is the game's, made on the player's computer.

| group | EU | UK | Israel | proposal |
|---|---|---|---|---|
| start, flights, screens, campaign, setup (§2.2–§2.6) | opt-in | opt-out allowed | opt-out allowed | **Option A** (recommended): one question at first run, for every player: "Send" / "Don't send". Nothing is sent before an answer. Lawful everywhere. **Option B:** opt-out, except where the computer's time zone is in the EU (`Europe/…` zones of EU and EEA states), which gets Option A's question. A VPN does not change the time zone; a player in the EU whose computer is set to a zone outside it is the risk (inferred). |
| crashes and hangs (§2.7) | opt-in | opt-in (inferred: a crash report is not usage statistics) | opt-out allowed | opt-in everywhere, per crash: the crash page gets **Send the report** beside the GitHub button; a "Always send" box makes it standing. |
| install id | opt-in | opt-out allowed | opt-out allowed | made only after the first "yes" (or, in Option B, after the notice was shown) |

Option A is not what the user asked for ("opt-out"); it is what the EU's law asks for. Option B keeps opt-out for
most players. The user picks (§10).

## 4. The player's side

Every new element here goes on the Approvals page with pictures before it is built (the project's rule for new UI).
Each reuses an existing pattern: the update dialog's look (docs/release.md §7) and the Settings screen's rows.

### 4.1 The first-run notice

Shown on the first screen the player meets: the setup wizard's first page for a new install, the Hangar for an
install from before telemetry. One line in the screen's normal text size, with two buttons.

| | English | Hebrew |
|---|---|---|
| Option A (the question) | Send usage data, with no personal details, to help improve the game? | לשלוח נתוני שימוש, ללא פרטים אישיים, לשיפור המשחק? |
| its buttons | Send · Don't send | לשלוח · לא לשלוח |
| Option B (the notice) | The game sends usage data, with no personal details, to improve it. To turn it off: Settings, General. | המשחק שולח נתוני שימוש, ללא פרטים אישיים, לשיפורו. לכיבוי: הגדרות, כללי. |
| its buttons | OK · Turn off | אישור · כיבוי |

Hebrew: the infinitive forms keep it gender-neutral and formal. "נתוני שימוש" is the plain Hebrew for usage data
(inferred: no Israeli source on the term was found). Crash reports are asked separately, on the crash page (§3.5),
so the question covers usage data only; the crash page's Hebrew term stays "דף התקלה"
(`modern-iaf/manuals/text/he/terms.yaml`). The line does not say "anonymous": the install id makes the data
pseudonymous, not anonymous (§3.1).

### 4.2 The setting

Settings → General, beside "Updates on start": **Usage data** ("נתוני שימוש") with Send / Don't send. Off stops
sending at once and deletes the local spool. Two more rows under it:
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
(Article 11)[^gdpr]. Turning telemetry off does not delete; deleting does not turn it off (each says so in its pane
line).

### 4.5 Nothing before the notice

- The game makes no install id and sends nothing until the notice was shown (Option B) or answered (Option A).
- Setup's events from before the notice are not kept: the notice comes on the wizard's first page, before any step.
- Telemetry is off, with no notice, in every run that is not a player's: `IAF_DEFAULT_SETTINGS=1`, `--mission`,
  headless runs, CI, and a source checkout. The last is the update check's own test (`shared/util/updater.gd`: a
  build whose version does not hold `-nightly.` fetches no manifest), so tests and the developers' flights never send.

## 5. The server

### 5.1 Recommended: a Cloudflare Worker with D1

The domain is already at Cloudflare. A Worker at `t.moderniaf.fly` takes `POST /v1/batch` and `POST /v1/delete`,
and writes to a D1 (SQLite) database.

- **Cost.** The free plan: 100,000 Worker requests a day[^cfworkers], and D1's 100,000 rows written and 5 million
  rows read a day, 5 GB stored[^d1]. One batch per session with about five events is 1 request and 5 rows; the
  free plan carries about 20,000 sessions a day (inferred). Past that, Workers Paid is $5 a month with 10 million
  requests[^cfworkers] and 50 million rows written[^d1].
- **Why not a crash collector.** Sentry self-hosted needs 4 cores, 16 GB RAM and 20 GB disk[^sentry]. GlitchTip
  needs 256 MB with PostgreSQL and takes Sentry's SDKs[^glitchtip][^glitchtipdocs], but it still needs a server to
  run and patch. Our crash events are fixed fields (§2.7), so one table in D1 holds them; the Worker is one
  service, not two.

### 5.2 What the Worker checks

- The body is at most 16 KB, JSON, of the current `v`; every event's type and field is on the schema's list, and
  values within their range. Anything else is refused whole (400), not stored.
- A rate limit per IP (Cloudflare's rate-limiting binding: the IP is a counter key in memory, not stored): 30
  batches an hour. Over it: 429, and the game keeps the spool for later.
- No cookies, no redirects, no other paths.

### 5.3 What is stored

- Each event as one row: the install id, the day, the type, the fields. No IP, no user agent, no country. The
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

A scheduled Worker (Cron Trigger) does the folding once a day.

### 5.5 Who sees it

The project's maintainer, through the Cloudflare dashboard and `wrangler d1` queries. Nobody else has the account.
Aggregates may go on the site as a page like OpenTTD's, each table published only over 100 installs[^openttd]
(§10).

## 6. Where the code goes

Per CLAUDE.md: collecting, storing and sending are Rust; GDScript shows the notice, the setting and the panel.

| part | where | what |
|---|---|---|
| events and spool | a new module, crates/iaf-tools/src/telemetry.rs | the event types as Rust enums and structs (the schema: only these fields exist); the install id file; the spool, a JSON lines file in the user folder, capped at 256 KB (oldest dropped); the 13-month id rotation |
| sending | the same module | one background thread started once per run: at start it sends the previous runs' spool, then every 10 minutes at most. Nothing is sent at exit: the last session's events go at the next start, so quitting never waits on the network (and no thread is left for Godot's quit to hang on). |
| HTTP | the same thread | the `curl` program, as setup's downloads already use it (`crates/iaf-setup/src/steps.rs`, `crates/iaf-tools/src/imagery_run.rs`): no new crate. Windows 10 and later, macOS and Linux ship it; setup's checks already look for it (`crates/iaf-setup/src/checks.rs`). The request carries a fixed User-Agent `ModernIAF/<build>` and nothing else of the player's. |
| frame times | `IafTelemetry.frame(ms)` | one call per frame from the flight scene adds the frame to a histogram in Rust (a few array writes); the percentiles are computed once, at the flight's end |
| crashes | the panic hook in `crates/iaf-godot/src/lib.rs` writes a crash event to the spool beside its log line; the crash page's reason and the watchdog's hang go through `IafTelemetry.crash(...)`; an unclean exit is found at the next start from a "running" mark file | |
| bridge | a new file, crates/iaf-godot/src/telemetry.rs, class `IafTelemetry` | consent state, `record_*` calls, `preview()` for §4.3, `reset_id()`, `delete_remote()` |
| UI | `modern-iaf/menu/` (the notice, the General rows, the panel), `modern-iaf/setup/` (the wizard's first page), `strings_en.json` / `strings_he.json` | GDScript only shows and forwards |
| the server | new files, tools/telemetry/worker.js and schema.sql | the Worker, deployed with `wrangler` by the maintainer |

**Frame time.** The game thread does only the per-frame call and appending events to memory. The file write and
the network are on the sender thread. A failed or slow send changes nothing in the game: the spool waits (inferred:
no lock is shared with the game thread other than the in-memory queue, taken for a push).

**Reuse.** The fields come from what the game already measures: the startup log (`settings.gd` `_log_startup`),
`Settings.changed_settings()`, the `stall:` and `hang:` lines' detectors, the loading timer, the panic hook, the
setup pipeline's step results. Telemetry adds a record call beside each, not a second measurement.

## 7. The privacy page and where it is mentioned

### 7.1 The site's page

A new page `/privacy` (and `/he/privacy`) on moderniaf.fly, built by `site/src/build.py` like the others, linked in
the footer. Its text (English; the Hebrew page says the same):

> **Privacy**
>
> Modern IAF is a free game. The project behind it is <the user's choice of name> (contact: <address>).
>
> **What the game sends.** If you allow it, the game sends usage data to the project's server at t.moderniaf.fly, and a
> crash report when you choose to send one: your system's type (operating system, processor cores, memory, graphics card
> model), the game's version and settings, which screens and missions you use, how fast the game runs, setup steps that
> fail, and, in a crash report, where the game crashed. Each install has a random id, made on your computer and renewed
> every 13 months.
>
> **What it never sends.** Your name, your pilot's name, your email, file paths, serial numbers, keystrokes or
> anything else that names you. The server does not store your IP address.
>
> **Why.** To fix crashes and slow frames, and to see what to improve. Nothing is sold or shared, and the data is
> used for nothing else.
>
> **Your choice.** Sending is your choice; the game works the same either way. Change it in Settings, General,
> Usage data. **Show what is sent** there shows the data before it leaves your computer.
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
> setup downloads free map, terrain and model data from their sources, and the crash page's GitHub button opens an
> issue you write and send yourself. None of these send telemetry.

### 7.2 Where else it is mentioned

| where | what |
|---|---|
| [front-end.md](front-end.md) | the notice, the General rows and the panel, with pictures |
| [docs/logs.md](../../docs/logs.md) | the spool file and the id file in the user folder |
| [docs/release.md](../../docs/release.md) §7 | beside the update check: the other network contact |
| [status.md](status.md) | its row |
| the game manual (manuals.md) | one paragraph in the settings chapter |
| [docs/credits.md](../../docs/credits.md) | nothing: telemetry adds no third-party asset or code |
| `modern-iaf/README.md` | one line and the link to the privacy page |

## 8. Phases

| phase | what | effort (inferred) |
|---|---|---|
| 0 | the user's answers (§10); a lawyer's look at §3 if the user wants one | — |
| 1 | the server: the Worker, the schema, the checks, the delete path, the daily fold; tested with `curl` | 1 day |
| 2 | the Rust module: the schema types, the spool, the id, the sender thread; unit tests (schema refuses unknown fields, spool cap, id rotation, nothing sent while off) | 2 days |
| 3 | the UI: the notice (setup and Hangar), the General rows, the panel; Hebrew and English; Approvals pictures | 2 days, plus the approval round |
| 4 | the events: start, flights with frame times, screens, campaign, setup | 1–2 days |
| 5 | crashes: the panic hook, the crash page's button, hangs, unclean exits | 1 day |
| 6 | the privacy page on the site, the docs of §7.2, the manual's paragraph | ½ day |

About 8 to 9 working days in all, phases 1 and 2 side by side.

## 9. Tried and dropped

Nothing tried yet (7 December 2026).

## 10. Questions for the user

1. **The EU.** Option A (one question for everyone, opt-in, lawful everywhere) or Option B (opt-out, the question
   only where the time zone is in the EU)?
2. **Crash reports.** Ask on each crash with an "Always send" box (proposed), or one standing setting?
3. **The contact** on the privacy page: a name for the project and an address (for example a forwarding address
   under moderniaf.fly).
4. **Country.** Store the country Cloudflare derives from the IP (not the IP)? Proposed: no.
5. **Public numbers.** Publish aggregates on the site, OpenTTD-style?
6. **Jane's IAF reborn.** Modern IAF only (proposed), or both games?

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
