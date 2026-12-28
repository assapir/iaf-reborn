// Modern IAF telemetry Worker (modern-iaf/docs/telemetry-plan.md §5): POST /v1/batch, POST /v1/delete, the daily
// fold, and the dashboard's API (/api/summary). The dashboard's files (/dashboard/) come through its Access check.
import { Validator } from "@cfworker/json-schema";
import { createRemoteJWKSet, jwtVerify } from "jose";
import batchSchema from "../schema/events.schema.json";
import deleteSchema from "../schema/delete.schema.json";
import type { Batch } from "./events";
import type { DeleteRequest } from "./delete";
import { LIMITS } from "./config";
import { summary } from "./api";

export interface Env {
  DB: D1Database;
  LIMITER: RateLimit;
  ASSETS: Fetcher; // the dashboard's files; the Worker runs first on /dashboard (wrangler.toml run_worker_first)
  ACCESS_TEAM: string;
  ACCESS_AUD: string;
  DEV?: string; // "1" under `wrangler dev` (npm run dev, the tests): /api and /dashboard open without Access
}

const batchValidator = new Validator(batchSchema as object, "2020-12", false);
// The `why` and `why_item` values this server knows; another (a newer game's) is dropped, not its batch (§5.2).
const WHYS = new Set<unknown>(batchSchema.$defs.flight.properties.why.enum);
const WHY_ITEMS = new Set<unknown>(batchSchema.$defs.flight.properties.why_item.enum);

const deleteValidator = new Validator(deleteSchema as object, "2020-12", false);

const answer = (status: number, body?: unknown) =>
  body === undefined
    ? new Response(null, { status })
    : new Response(typeof body === "string" ? body : JSON.stringify(body), {
        status,
        headers: { "content-type": typeof body === "string" ? "text/plain" : "application/json" },
      });

export default {
  async fetch(req: Request, env: Env): Promise<Response> {
    const url = new URL(req.url);
    if (url.pathname === "/v1/batch" || url.pathname === "/v1/delete") {
      if (req.method !== "POST") return answer(405, "POST only");
      // The IP is the limiter's key in memory and nothing else (§5.2). Under DEV a seeder may name its own key.
      const key = (req.headers.get("cf-connecting-ip") ?? "") + (env.DEV === "1" ? (req.headers.get("x-dev-key") ?? "") : "");
      if (!(await env.LIMITER.limit({ key })).success) return answer(429, "too many requests");
      const body = await readCapped(req, LIMITS.bodyBytes);
      if (body === null) return answer(413, "body over 16 KB");
      let json: unknown;
      try {
        json = JSON.parse(body);
      } catch {
        return answer(400, "not JSON");
      }
      return url.pathname === "/v1/batch" ? ingest(env.DB, json) : remove(env.DB, json);
    }
    // The tests' window into D1 under `wrangler dev` (DEV=1 only; never set in wrangler.toml): one process on the
    // local SQLite file.
    if (url.pathname === "/__dev/sql" && env.DEV === "1" && req.method === "POST")
      return answer(200, (await env.DB.prepare(await req.text()).all()).results);
    // The dashboard's files, only through Access like /api: refused before anything is read when it fails.
    if (url.pathname === "/dashboard" || url.pathname.startsWith("/dashboard/")) {
      if (!(await accessOk(req, env))) return answer(403, "forbidden");
      return env.ASSETS.fetch(req);
    }
    if (url.pathname.startsWith("/api/")) {
      if (req.method !== "GET") return answer(405, "GET only");
      if (!(await accessOk(req, env))) return answer(403, "forbidden");
      if (url.pathname === "/api/summary") return answer(200, await summary(env.DB, url.searchParams, new Date()));
    }
    return answer(404, "not found");
  },

  async scheduled(controller: ScheduledController, env: Env): Promise<void> {
    await fold(env.DB, new Date(controller.scheduledTime));
  },
};

// The body as text, or null past `cap` bytes: counted on the bytes read, not on Content-Length.
async function readCapped(req: Request, cap: number): Promise<string | null> {
  if (!req.body) return "";
  const reader = req.body.getReader();
  const parts: Uint8Array[] = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > cap) {
      await reader.cancel();
      return null;
    }
    parts.push(value);
  }
  const all = new Uint8Array(size);
  let at = 0;
  for (const p of parts) {
    all.set(p, at);
    at += p.byteLength;
  }
  return new TextDecoder().decode(all);
}

type Context = { build: string; os: string; gpu: string };
type Event = Batch["events"][number];

const SETUP = new Set(["setup_start", "setup_run", "setup_step"]);

// Takes the flights' unknown `why`, and an item unknown or without its `why`, out of a batch not checked yet.
function dropUnknownWhy(json: unknown): void {
  const events = (json as { events?: unknown } | null)?.events;
  if (!Array.isArray(events)) return;
  for (const e of events) {
    if (e?.t !== "flight") continue;
    if (!WHYS.has(e.why)) delete e.why;
    if (e.why !== "item_unsat" || !WHY_ITEMS.has(e.why_item)) delete e.why_item;
  }
}

async function ingest(db: D1Database, json: unknown): Promise<Response> {
  dropUnknownWhy(json);
  if (!batchValidator.validate(json).valid) return answer(400, "batch does not match the schema");
  const batch = json as Batch;
  const latest = Date.now() + LIMITS.futureMinutes * 60_000;
  if (batch.events.some((e) => Date.parse(e.ts) > latest)) return answer(400, "event time in the future");

  // Each event is stamped with the build, OS and GPU of the install's start before it: from this batch, or else
  // the latest one stored. Setup events take setup_start's (it has no GPU).
  const stored = async (t: string, ts: string): Promise<Context> => {
    const r = await db
      .prepare("SELECT build, os, gpu FROM events WHERE id = ? AND t = ? AND ts <= ? ORDER BY ts DESC LIMIT 1")
      .bind(batch.id, t, ts)
      .first<Context>();
    return r ?? { build: "", os: "", gpu: "" };
  };
  let game: Context | undefined;
  let setup: Context | undefined;
  const rows: D1PreparedStatement[] = [];
  const insert = db.prepare(
    "INSERT OR IGNORE INTO events (h, id, ts, day, t, channel, build, os, gpu, data) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
  );
  // Events past the raw window are dropped: their day is already folded, so storing them would count them twice.
  const oldest = (t: string) => new Date(Date.now() - (t === "crash" ? LIMITS.crashDays : LIMITS.rawDays) * 86_400_000).toISOString().slice(0, 10);
  for (const e of batch.events as Event[]) {
    if (e.ts.slice(0, 10) < oldest(e.t)) continue;
    if (e.t === "start") game = { build: e.build, os: `${e.os} ${e.os_ver}`, gpu: e.gpu };
    if (e.t === "setup_start") setup = { build: e.build, os: `${e.os} ${e.os_ver}`, gpu: "" };
    const c = SETUP.has(e.t) ? (setup ??= await stored("setup_start", e.ts)) : (game ??= await stored("start", e.ts));
    const data = JSON.stringify(e);
    rows.push(insert.bind(await sha256(batch.id + data), batch.id, e.ts, e.ts.slice(0, 10), e.t, e.channel, c.build, c.os, c.gpu, data));
  }
  if (rows.length) await db.batch(rows);
  return answer(204);
}

async function remove(db: D1Database, json: unknown): Promise<Response> {
  if (!deleteValidator.validate(json).valid) return answer(400, "request does not match the schema");
  await db.prepare("DELETE FROM events WHERE id = ?").bind((json as DeleteRequest).id).run();
  return answer(204);
}

async function sha256(s: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

let jwks: ReturnType<typeof createRemoteJWKSet> | undefined;

// /api and /dashboard are for the maintainer only: Cloudflare Access's signed header, checked against the team's keys
// and the application's AUD tag.
async function accessOk(req: Request, env: Env): Promise<boolean> {
  if (env.DEV === "1") return true;
  const token = req.headers.get("cf-access-jwt-assertion");
  if (!env.ACCESS_TEAM || !env.ACCESS_AUD || !token) return false;
  const issuer = `https://${env.ACCESS_TEAM}.cloudflareaccess.com`;
  jwks ??= createRemoteJWKSet(new URL(`${issuer}/cdn-cgi/access/certs`));
  try {
    await jwtVerify(token, jwks, { issuer, audience: env.ACCESS_AUD });
    return true;
  } catch {
    return false;
  }
}

const day = (now: Date, back: number) => new Date(now.getTime() - back * 86_400_000).toISOString().slice(0, 10);

// The daily fold (§5.4): raw events past 90 days (crashes past 180) become counts with no install id, then are
// deleted, in one transaction, so a second run finds nothing left to fold.
export async function fold(db: D1Database, now: Date): Promise<void> {
  const old = "((t != 'crash' AND day < ?1) OR (t = 'crash' AND day < ?2))";
  const cols = "day, t, channel, build, os, gpu";
  const p95 = "json_extract(data, '$.ft_ms.p95')";
  const bucket = `CASE WHEN ${p95} <= 16.7 THEN '≤16.7' WHEN ${p95} <= 20 THEN '16.7–20' WHEN ${p95} <= 25 THEN '20–25'
    WHEN ${p95} <= 33.3 THEN '25–33' WHEN ${p95} <= 50 THEN '33–50' ELSE '50+' END`;
  // [k, v, the event type it counts ('' = every event)]. One INSERT each: D1 allows few terms in a compound SELECT.
  const dims: [string, string, string][] = [
    ["", "''", ""],
    ["preset", "coalesce(json_extract(data, '$.settings.preset'), '')", "flight"],
    ["result", "json_extract(data, '$.result')", "flight"],
    ["mission", "json_extract(data, '$.mission')", "flight"],
    ["why", "json_extract(data, '$.mission') || ':' || json_extract(data, '$.why')", "flight"], // null without a why: not counted
    ["p95_ms", bucket, "flight"],
    ["day", "json_extract(data, '$.day') || ':' || json_extract(data, '$.result')", "campaign"],
    ["step", "json_extract(data, '$.step') || ':' || json_extract(data, '$.outcome')", "setup_step"],
    ["outcome", "json_extract(data, '$.outcome')", "setup_run"],
    ["where", "coalesce(json_extract(data, '$.where'), json_extract(data, '$.kind'))", "crash"],
  ];
  const a = day(now, LIMITS.rawDays);
  const b = day(now, LIMITS.crashDays);
  const inserts = dims.map(([k, v, only]) =>
    db
      .prepare(
        `INSERT INTO daily (${cols}, k, v, n)
        SELECT ${cols}, '${k}', CAST(${v} AS TEXT) AS v, count(*) FROM events WHERE ${old} AND (${v}) IS NOT NULL${only ? ` AND t = '${only}'` : ""}
        GROUP BY ${cols}, v ON CONFLICT DO UPDATE SET n = n + excluded.n`,
      )
      .bind(a, b),
  );
  await db.batch([...inserts, db.prepare(`DELETE FROM events WHERE ${old}`).bind(a, b)]);
}
