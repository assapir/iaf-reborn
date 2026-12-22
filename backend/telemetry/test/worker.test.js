// The Worker end to end under `wrangler dev` (local D1, nothing leaves the machine): the checks, the stamps, a
// resent batch, the delete path, the daily fold, the API, the open issues (a stand-in for GitHub), Access and the rate limit. Two instances: one with DEV=1
// (/api open, the rate limit keyed per test by x-dev-key), one as deployed (no DEV).
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { spawn, execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { mkdtempSync, readFileSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { seed } from "./seed.js";

const root = new URL("..", import.meta.url).pathname;
const wrangler = join(root, "node_modules/.bin/wrangler");
const env = { ...process.env, WRANGLER_SEND_METRICS: "false", CI: "1" };
delete env.CLOUDFLARE_API_TOKEN; // local only: no account is touched
const dir = mkdtempSync(join(process.env.TMPDIR || tmpdir(), "telemetry-test-"));
const procs = [];
let n = 0;

async function start(port, dev, persist, ...more) {
  const args = ["dev", "--local", "--ip", "127.0.0.1", "--port", String(port), "--inspector-port", String(port + 1000), "--persist-to", persist, "--test-scheduled", "--show-interactive-dev-session=false", "--var", `GITHUB_API:http://127.0.0.1:${gh.address().port}`, ...more];
  if (dev) args.push("--var", "DEV:1");
  const p = spawn(wrangler, args, { cwd: root, env, stdio: ["ignore", "pipe", "pipe"] });
  let log = "";
  p.stdout.on("data", (d) => (log += d));
  p.stderr.on("data", (d) => (log += d));
  p.on("error", (e) => (log += String(e)));
  p.on("exit", (c) => (log += ` exit ${c}`));
  procs.push(p);
  for (let i = 0; i < 120 && p.exitCode === null; i++) {
    try {
      await fetch(`http://127.0.0.1:${port}/`);
      return `http://127.0.0.1:${port}`;
    } catch {
      await new Promise((r) => setTimeout(r, 500));
    }
  }
  throw new Error(`wrangler dev did not start:\n${log}`);
}

// SQL on the DEV instance's D1, through the Worker (a second process on the SQLite file would race workerd).
const sql = async (command) => (await fetch(`${A}/__dev/sql`, { method: "POST", body: command })).json();

// The stand-in for api.github.com: answers `routes` by path, or `down` for everything, and keeps what it was asked.
let routes = {}, down = 0, asked = [];
const gh = createServer((req, res) => {
  asked.push(req);
  if (req.headers.authorization) return res.writeHead(401).end("{}"); // an expired token
  const body = routes[req.url.replace("/repos/assapir/iaf-reborn/", "").split("?")[0]];
  res.writeHead(down || (body ? 200 : 404), { "content-type": "application/json" }).end(JSON.stringify(down ? { message: "secret upstream text" } : body));
});

let A, B, C;
before(async () => {
  await new Promise((r) => gh.listen(0, "127.0.0.1", r));
  execFileSync(wrangler, ["d1", "migrations", "apply", "DB", "--local", "--persist-to", dir], { cwd: root, env, stdio: "ignore" });
  // B (as deployed) never reaches D1; its own folder keeps the two workerd processes off one SQLite file.
  // C has a GitHub token, which the stand-in refuses.
  [A, B, C] = await Promise.all([
    start(8811, true, dir),
    start(8812, false, join(dir, "b")),
    start(8813, true, join(dir, "c"), "--var", "GITHUB_TOKEN:expired"),
  ]);
});
after(() => {
  for (const p of procs) p.kill("SIGTERM");
  gh.close();
  rmSync(dir, { recursive: true, force: true });
});

const post = (base, path, body, key = `k${n++}`) =>
  fetch(base + path, { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body), headers: { "x-dev-key": key } });
// The samples are dated 7-14 Dec 2026; their events move by whole days so the newest is two days old, inside every window.
const shift = Math.floor((Date.now() - Date.parse("2026-12-16")) / 86_400_000) * 86_400_000;
const redate = (ts) => (typeof ts === "string" ? new Date(Date.parse(ts) + shift).toISOString().slice(0, 16) + "Z" : ts);
const sample = (kind, f) => {
  const b = JSON.parse(readFileSync(join(root, "schema/samples", kind, f), "utf8"));
  if (kind === "valid") b.events = b.events.map((e) => ({ ...e, ts: redate(e.ts) }));
  return b;
};
const uuid = () => crypto.randomUUID();
const ago = (days) => new Date(Date.now() - days * 86_400_000).toISOString().slice(0, 16) + "Z";
const withId = (b, id) => ({ ...b, id });

test("valid samples are stored, invalid ones refused whole", async () => {
  for (const f of readdirSync(join(root, "schema/samples/valid"))) {
    const id = uuid();
    const r = await post(A, "/v1/batch", withId(sample("valid", f), id));
    assert.equal(r.status, 204, f);
    assert.equal((await sql(`SELECT count(*) AS n FROM events WHERE id = '${id}'`))[0].n, sample("valid", f).events.length, f);
  }
  const before = (await sql("SELECT count(*) AS n FROM events"))[0].n;
  for (const f of readdirSync(join(root, "schema/samples/invalid"))) {
    const r = await post(A, "/v1/batch", readFileSync(join(root, "schema/samples/invalid", f), "utf8"));
    assert.equal(r.status, 400, f);
  }
  assert.equal((await sql("SELECT count(*) AS n FROM events"))[0].n, before);
});

test("a hang's details: the plan's query reads them (§2.7)", async () => {
  const id = uuid();
  await post(A, "/v1/batch", withId(sample("valid", "crash.json"), id));
  const r = await sql(`SELECT json_extract(data, '$.step') AS step, json_extract(data, '$.no_frame_s') AS stuck_s,
    json_extract(data, '$.frames[#-1].draw') AS last_draw, json_extract(data, '$.native[#-1]') AS deepest,
    json_extract(data, '$.settings.antialiasing') AS aa, json_extract(data, '$.gpu') AS gpu
    FROM events WHERE id = '${id}' AND t = 'crash' AND json_extract(data, '$.kind') = 'hang' AND json_extract(data, '$.frames') IS NOT NULL`);
  assert.deepEqual(r, [{ step: "first_frames", stuck_s: 30, last_draw: 4108, deepest: "MTLCompilerService::compile(...) (Metal)", aa: "taa", gpu: "Apple M2" }]);
});

test("no IP or user agent is stored", async () => {
  const cols = (await sql("PRAGMA table_info(events)")).map((c) => c.name);
  assert.deepEqual(cols, ["h", "id", "ts", "day", "t", "channel", "build", "os", "gpu", "data"]);
});

test("bad bodies, methods and paths", async () => {
  assert.equal((await post(A, "/v1/batch", "nope")).status, 400);
  assert.equal((await post(A, "/v1/batch", " ".repeat(17 * 1024))).status, 413);
  assert.equal((await fetch(A + "/v1/batch")).status, 405);
  assert.equal((await fetch(A + "/v1/other")).status, 404);
  const future = sample("valid", "crash.json");
  future.events[0].ts = "2099-01-01T00:00Z";
  assert.equal((await post(A, "/v1/batch", future)).status, 400);
  const r = await fetch(A + "/v1/batch", { redirect: "manual" });
  assert.equal(r.headers.get("set-cookie"), null);
});

test("a flight without its start in the batch takes the install's stored start; a resent batch adds nothing", async () => {
  const id = uuid();
  const s = sample("valid", "session.json");
  await post(A, "/v1/batch", withId({ ...s, events: [s.events[0]] }, id));
  const flight = withId({ ...s, events: [s.events[1]] }, id);
  assert.equal((await post(A, "/v1/batch", flight)).status, 204);
  assert.equal((await post(A, "/v1/batch", flight)).status, 204);
  const rows = await sql(`SELECT build, os, gpu FROM events WHERE id = '${id}' AND t = 'flight'`);
  assert.deepEqual(rows, [{ build: "cfd7ec58", os: "ubuntu 24.04", gpu: "Intel(R) Iris(R) Xe Graphics" }]);
});

test("delete removes every row of the install and nothing else", async () => {
  const [a, b] = [uuid(), uuid()];
  await post(A, "/v1/batch", withId(sample("valid", "session.json"), a));
  await post(A, "/v1/batch", withId(sample("valid", "session.json"), b));
  assert.equal((await post(A, "/v1/delete", { v: 1, id: a, why: "x" })).status, 400);
  assert.equal((await post(A, "/v1/delete", { v: 1, id: a })).status, 204);
  assert.equal((await sql(`SELECT count(*) AS n FROM events WHERE id = '${a}'`))[0].n, 0);
  assert.equal((await sql(`SELECT count(*) AS n FROM events WHERE id = '${b}'`))[0].n, 5);
});

test("the daily fold: raw past 90 days, crashes past 180, once", async () => {
  const id = uuid();
  const s = sample("valid", "session.json");
  const c = sample("valid", "crash.json").events[0];
  const events = [
    { ...s.events[0], ts: ago(100) },
    { ...s.events[1], ts: ago(100) },
    { ...s.events[1], ts: ago(10) },
    { ...c, ts: ago(100) },
    { ...c, ts: ago(200) },
  ];
  // Stored as if they had come in before their days were folded (ingest drops events past the window).
  for (const e of events) {
    const data = JSON.stringify(e).replaceAll("'", "''");
    const b = e.t === "crash" ? "" : "cfd7ec58";
    await sql(`INSERT INTO events VALUES ('${crypto.randomUUID()}', '${id}', '${e.ts}', '${e.ts.slice(0, 10)}', '${e.t}', '${e.channel}', '${b}', 'ubuntu 24.04', 'x', '${data}')`);
  }
  // Sent again after the fold: past the window, dropped.
  const resend = { v: 1, id, game: "modern-iaf", events: [{ ...s.events[1], ts: ago(100) }] };
  const old = ago(100).slice(0, 10);
  for (let i = 0; i < 2; i++) {
    const r = await fetch(`${A}/__scheduled?cron=17+3+*+*+*&time=${Date.now()}`);
    assert.equal(r.status, 200, await r.text());
  }
  assert.deepEqual((await sql(`SELECT t, day FROM events WHERE id = '${id}' ORDER BY ts`)).map((r) => r.t), ["crash", "flight"]);
  assert.equal((await post(A, "/v1/batch", resend)).status, 204);
  assert.equal((await sql(`SELECT count(*) AS n FROM events WHERE id = '${id}'`))[0].n, 2);
  const d = await sql(`SELECT t, k, v, n FROM daily WHERE day = '${old}' AND t = 'flight' ORDER BY k`);
  assert.deepEqual(d.map((r) => [r.k, r.v, r.n]), [["", "", 1], ["mission", "2012", 1], ["p95_ms", "20–25", 1], ["preset", "laptop", 1], ["result", "pass", 1]]);
  const w = await sql(`SELECT v, n FROM daily WHERE day = '${ago(200).slice(0, 10)}' AND k = 'where'`);
  assert.deepEqual(w, [{ v: "crates/iaf-ai/src/bfm.rs:214", n: 1 }]);
  assert.ok(!(await sql("PRAGMA table_info(daily)")).some((c) => c.name === "id"));
});

test("the summary API with nothing to show", async () => {
  const r = await fetch(`${A}/api/summary?days=7&ch=`);
  assert.equal(r.status, 200);
  const s = await r.json();
  assert.deepEqual([s.kpi.flights, s.kpi.sessions, s.kpi.crashes, s.kpi.p95, s.gpus.length, s.sites.length], [0, 0, 0, null, 0, 0]);
});

test("the summary API", async () => {
  const r = await fetch(`${A}/api/summary?days=14&ch=release,nightly,local`);
  assert.equal(r.status, 200);
  const s = await r.json();
  assert.equal(s.days.length, 14);
  assert.ok(s.kpi.flights >= 1 && s.kpi.sessions >= 1);
  assert.ok(s.gpus.some((g) => g.gpu.includes("Iris") && g.preset === "laptop"));
  assert.ok(s.sites.some((x) => x.where === "crates/iaf-ai/src/bfm.rs:214"));
  assert.ok(s.setup.steps.some((x) => x.step === "voices" && x.failed >= 1 && x.error === "converter"));
  assert.ok(s.machines.res.some(([k]) => k === "1920×1080"));
  assert.equal((await fetch(`${A}/api/summary?ch=release`)).status, 200);
  assert.equal((await fetch(`${A}/api/summary`, { method: "POST" })).status, 405);
});

const open = async (laterMin) => {
  asked = [];
  const r = await fetch(`${A}/api/github`, { headers: { "x-dev-later-min": String(laterMin) } });
  return { status: r.status, ...(await r.json()), asked: asked.map((q) => q.url.split("?")[0].split("iaf-reborn/")[1]) };
};
const issue = (number, x = {}) => ({
  number, title: `t${number}`, user: { login: "player", type: "User" }, created_at: "2026-12-16T02:18:42Z", updated_at: "2026-12-16T02:18:42Z",
  comments: 0, author_association: "NONE", html_url: "javascript:alert(1)", body: "long", ...x,
});

test("open issues: failure, list, cache, last good copy", async () => {
  down = 403;
  let r = await open(0);
  assert.deepEqual([r.status, r.items, r.at, r.error], [502, null, null, "GitHub answered 403"]);
  // A failed try also waits its five minutes.
  down = 0;
  r = await open(4);
  assert.deepEqual([r.status, r.items, r.asked], [502, null, []]);

  const pr = { pull_request: {} };
  routes = {
    issues: [
      issue(9, { title: "<img src=x onerror=alert(1)>" }), issue(8, { comments: 2 }), issue(7, { comments: 1 }), issue(6, { ...pr, user: { login: "dependabot[bot]", type: "Bot" } }),
      issue(5, pr), issue(4, { author_association: "OWNER" }), issue(3, { comments: 1, user: null }),
    ],
    "issues/8/comments": [{ author_association: "NONE" }, { author_association: "OWNER" }],
    "issues/7/comments": [{ author_association: "NONE" }],
    "pulls/6/reviews": [],
    "pulls/5/reviews": [{ author_association: "COLLABORATOR" }],
  }; // no route for issue 3's comments: 404
  r = await open(6);
  assert.deepEqual([r.status, r.error, r.more], [200, null, false]);
  assert.deepEqual(r.items.map((i) => [i.number, i.pr, i.bot, i.reply]), [
    [9, false, false, "no"], [8, false, false, "yes"], [7, false, false, "no"], [6, true, true, "no"], [5, true, false, "yes"], [4, false, false, "own"], [3, false, false, "unknown"],
  ]);
  assert.equal(r.items[0].title, "<img src=x onerror=alert(1)>");
  assert.equal(r.items[6].author, "ghost");
  assert.ok(!JSON.stringify(r.items).includes("javascript:"));
  assert.equal(asked[0].headers["user-agent"], "issue-list");
  assert.equal(asked[0].headers.authorization, undefined);
  const at = r.at;

  r = await open(10);
  assert.deepEqual([r.items.length, r.at, r.asked], [7, at, []]);
  // Past five minutes: the list again, and replies only for what changed or is not known yet.
  routes.issues[2] = issue(7, { comments: 2, updated_at: "2026-12-17T00:00:00Z" });
  routes["issues/7/comments"].push({ author_association: "MEMBER" });
  r = await open(12);
  assert.deepEqual(r.asked.sort(), ["issues", "issues/3/comments", "issues/7/comments"]);
  assert.deepEqual([r.items[1].reply, r.items[2].reply], ["yes", "yes"]);

  const good = r.at;
  down = 500;
  r = await open(180);
  assert.deepEqual([r.status, r.items.length, r.at, r.error], [200, 7, good, "GitHub answered 500"]);
  assert.ok(!JSON.stringify(r).includes("secret"));

  down = 0;
  routes = { issues: [] };
  r = await open(200);
  assert.deepEqual([r.status, r.items, r.error], [200, [], null]);
  routes = { issues: { message: "not a list" } };
  r = await open(210);
  assert.deepEqual([r.items, r.error], [[], "GitHub did not answer"]);
});

test("open issues: a refused token falls back to a request without one", async () => {
  routes = { issues: [issue(2, { comments: 1 })], "issues/2/comments": [{ author_association: "OWNER" }] };
  asked = [];
  const r = await (await fetch(`${C}/api/github`)).json();
  assert.deepEqual([r.items[0].reply, r.error], ["yes", null]);
  assert.deepEqual(asked.map((q) => q.headers.authorization), ["Bearer expired", undefined, undefined]);
});

test("as deployed: /api and /dashboard need Access, the rate limit holds", async () => {
  assert.equal((await fetch(`${B}/api/summary`)).status, 403);
  asked = [];
  assert.equal((await fetch(`${B}/api/github`)).status, 403);
  assert.equal((await fetch(`${B}/api/github`, { headers: { "cf-access-jwt-assertion": "x.y.z" } })).status, 403);
  assert.equal(asked.length, 0);
  const files = readdirSync(join(root, "dashboard/dist/dashboard/assets")).map((f) => `/dashboard/assets/${f}`);
  for (const p of ["/dashboard", "/dashboard/", "/dashboard/index.html", ...files]) {
    assert.equal((await fetch(B + p)).status, 403, p);
    assert.equal((await fetch(B + p, { headers: { "cf-access-jwt-assertion": "x.y.z" } })).status, 403, p);
  }
  assert.equal((await fetch(`${A}/dashboard/`)).status, 200);
  assert.equal((await fetch(`${B}/__dev/sql`, { method: "POST", body: "SELECT 1" })).status, 404);
  assert.equal((await fetch(`${B}/api/summary`, { headers: { "cf-access-jwt-assertion": "x.y.z" } })).status, 403);
  const codes = [];
  for (let i = 0; i < 7; i++) codes.push((await post(B, "/v1/batch", "{}", "ignored")).status);
  assert.deepEqual(codes.slice(0, 5), [400, 400, 400, 400, 400]);
  assert.equal(codes[6], 429);
});

test("the mock's sample data: every chart has data and the rules fire", async () => {
  assert.ok((await seed(A)) > 1000);
  const s = await (await fetch(`${A}/api/summary?days=14`)).json();
  assert.ok(s.kpi.installs > 300 && s.kpi.flights > 1000 && s.kpi.p95 > 0);
  assert.deepEqual(s.presets, ["laptop", "balanced", "high", "everything"]);
  assert.ok(s.gpus.length > 20, s.gpus.length); assert.ok(s.course.length >= 10, JSON.stringify(s.course)); assert.ok(s.campaign.steps.length >= 5 && s.setup.steps.length === 8, JSON.stringify([s.campaign, s.setup.steps]));
  assert.ok(s.releases.some((r) => r.version === "0.2.1") && s.worstBuilds.length > 0 && s.sites.length === 6);
  assert.ok(s.machines.os.length === 7 && s.machines.hz.length > 3 && s.setup.runMedianSec > 0);
  const rules = new Set(s.insights.map((i) => i.rule));
  for (const r of ["slowGpu", "crashSite", "worseBuild", "funnelDrop"]) assert.ok(rules.has(r), `${r}: ${JSON.stringify(s.insights)}`);
  assert.ok(s.worseBuild);
});
