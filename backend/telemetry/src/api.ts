// GET /api/summary: every aggregate the dashboard draws, from the raw events of the range (at most 90 days, so
// always inside the raw window), in one D1 batch. The SQL does the counting and the percentiles; the Worker only
// shapes the small results. Query: days (7..90), ch (release,nightly,local), build, os.
import type { Channel, FunnelStep, GpuStats, Insight, LessonFails, Pairs, Phase, Summary } from "./aggregates";
import { FT_BUCKETS, PRESET_ORDER, SPEED_BUCKETS } from "./aggregates";
import { DASHBOARD, INSIGHTS, LIMITS } from "./config";
import type { Flight } from "./events";
import names from "./names.json";

// A flight's `why` in plain words; the type asks for every value of the schema's list.
const WHY: Record<NonNullable<Flight["why"]>, string> = {
  no_start: "Engine never started",
  over_time: "Out of time",
  no_liftoff: "Never took off",
  ejected: "Ejected",
  crash: "Crashed",
  damage: "Jet damaged",
  off_pavement: "Left the pavement",
  not_done: "Engine never at idle with the avionics up",
  lesson_not_done: "Lesson's end not reached in time",
  item_unsat: "Graded Unsatisfactory",
  no_power: "Starter without main power",
  jfs_switch: "JFS handle with the JFS switch at OFF",
  jfs_accumulator: "JFS accumulators empty",
  hot_start: "Hot start: throttle to idle too early",
  no_rotation: "Throttle to idle with the engine not turning",
  no_fuel: "Throttle to idle without fuel",
  shutdown: "Engine shut down",
  starter_high: "Starter while the engine wound down",
  no_ipp: "Engine start without the IPP",
  ipp_not_ready: "Engine start before the IPP was ready",
  avionics_early: "Avionics on before the generators",
  ins_no_power: "INS alignment without main power",
  skip_main_power: "Skipped main power",
  skip_starter: "Skipped the starter",
  skip_engine: "Skipped the engine start",
  skip_avionics: "Skipped avionics power",
  skip_ins: "Skipped INS alignment",
  skip_canopy: "Skipped the canopy",
  skip_item: "Skipped a checklist item",
  wrong_runway: "Wrong runway",
  excursion: "Left the runway in the take-off roll",
  gear_down: "Gear never raised",
  off_heading: "Off the runway heading",
  short_air_kills: "Too few drones shot down",
  short_ground_kills: "Too few ground targets destroyed",
  no_start_clearance: "Engine start without clearance",
  no_taxi_clearance: "Taxi without clearance",
  no_runway_clearance: "Runway entry without clearance",
  no_takeoff_clearance: "Take-off without clearance",
  no_score: "Flight could not be scored",
  shot_down: "Shot down",
  left: "Left before the end",
};
const whyText = (why: string, item: string | null) =>
  (WHY[why as keyof typeof WHY] ?? why) + (item ? `: ${item.replaceAll("_", " ")}` : "");

const CHANNELS: Channel[] = ["release", "nightly", "local"];
const j = (path: string) => `json_extract(data, '$.${path}')`;
const iso = (d: Date) => d.toISOString().slice(0, 10);
const bucketSql = (expr: string, edges: [number, string][], strict = false) =>
  `CASE ${edges
    .filter(([e]) => e !== Infinity)
    .map(([e, l]) => `WHEN ${expr} ${strict ? "<" : "<="} ${e} THEN '${l}'`)
    .join(" ")} ELSE '${edges[edges.length - 1][1]}' END`;

// The SQL of per-group quantiles: one row per group with n and each column's quantile (nearest rank). `from` is a
// table expression; rows where a column is null take no part in that column's rank.
function quantiles(group: string[], cols: Record<string, [string, number]>, from: string): string {
  const names = Object.keys(cols);
  const gs = group.map((g, i) => `${g} AS g${i}`).join(", ") || "0 AS g0";
  const part = group.length ? group.map((_, i) => `g${i}`).join(", ") : "g0";
  const x = names.map((k) => `${cols[k][0]} AS ${k}`).join(", ");
  const r = names
    .map((k) => `${k}, row_number() OVER (PARTITION BY ${part}, ${k} IS NULL ORDER BY ${k}) AS r_${k}, count(${k}) OVER (PARTITION BY ${part}) AS n_${k}`)
    .join(", ");
  const sel = names
    .map((k) => `max(CASE WHEN ${k} IS NOT NULL AND r_${k} = CAST(${cols[k][1]} * (n_${k} - 1) AS INTEGER) + 1 THEN ${k} END) AS ${k}`)
    .join(", ");
  return `WITH x AS (SELECT ${gs}, ${x} FROM ${from}), r AS (SELECT ${part}, ${r} FROM x)
    SELECT ${part}, count(*) AS n, ${sel} FROM r GROUP BY ${part}`;
}

export async function summary(db: D1Database, q: URLSearchParams, now: Date): Promise<Summary> {
  const span = Math.min(LIMITS.maxRangeDays, Math.max(1, Number(q.get("days")) || 14));
  const channels = (q.get("ch") ?? "release,nightly").split(",").filter((c): c is Channel => CHANNELS.includes(c as Channel));
  const build = q.get("build") || "";
  const os = q.get("os") || "";
  const days = [...Array(span)].map((_, i) => iso(new Date(now.getTime() - (span - 1 - i) * 86_400_000)));
  const from = days[0];
  const twoWeeks = iso(new Date(now.getTime() - 13 * 86_400_000));
  const lastWeek = iso(new Date(now.getTime() - 6 * 86_400_000));

  // The filter: channels, build, OS; `W` adds the range.
  const p: (string | number)[] = [];
  const bindv = (v: string | number) => (p.push(v), `?${p.length}`);
  const chSql = channels.length ? `channel IN (${channels.map(bindv).join(", ")})` : "0";
  const F = `${chSql}${build ? ` AND build = ${bindv(build)}` : ""}${os ? ` AND os = ${bindv(os)}` : ""}`;
  const W = `day >= ${bindv(from)} AND ${F}`;
  const two = bindv(twoWeeks);
  const week = bindv(lastWeek);
  // A training flight's jet is its mission's (names.json: [title, jet]).
  const jetOf = `coalesce(json_extract(${bindv(JSON.stringify(names))}, '$."' || ${j("mission")} || '"[1]'), 'Other')`;

  const ft = (k: string) => `${j(`ft_ms.${k}`)}`;
  const flights = `events WHERE ${W} AND t = 'flight'`;
  const preset = `coalesce(${j("settings.preset")}, '')`;
  const sql: Record<string, string> = {
    players: `SELECT day, channel, count(DISTINCT id) AS n FROM events WHERE ${W} AND t = 'start' GROUP BY day, channel`,
    newInstalls: `SELECT d AS day, count(*) AS n FROM (SELECT min(day) AS d FROM events WHERE ${F} AND t = 'start' GROUP BY id) WHERE d >= ${bindv(from)} GROUP BY d`,
    totals: `SELECT count(DISTINCT id) AS installs, count(*) AS sessions FROM events WHERE ${W} AND t = 'start'`,
    counts: `SELECT t, count(*) AS n FROM events WHERE ${W} AND t IN ('flight', 'crash') GROUP BY t`,
    p95: quantiles([], { p95: [ft("p95"), 0.5] }, flights),
    gpus: quantiles(
      ["gpu", preset],
      {
        p50: [ft("p50"), 0.5],
        p95: [ft("p95"), 0.5],
        p99: [ft("p99"), 0.5],
        busy: [`coalesce(${j("phase.busy.p95")}, ${j("phase.start.p95")})`, 0.5],
        stalls: [j("stalls"), 0.5],
      },
      flights,
    ),
    stalls: `SELECT gpu, ${preset} AS preset, avg(${j("stalls")}) AS a FROM ${flights} GROUP BY 1, 2`,
    integrated: `SELECT DISTINCT gpu FROM events WHERE ${W} AND t = 'start' AND ${j("gpu_type")} = 'integrated'`,
    hist: `SELECT ph, ${bucketSql("ms", FT_BUCKETS)} AS b, count(*) AS n FROM (
      ${(["start", "cruise", "busy"] as Phase[]).map((ph) => `SELECT '${ph}' AS ph, ${j(`phase.${ph}.p95`)} AS ms FROM ${flights}`).join(" UNION ALL ")}
      ) WHERE ms IS NOT NULL GROUP BY ph, b`,
    crashDays: `SELECT day, ${j("kind")} = 'hang' AS hang, count(*) AS n FROM events WHERE ${W} AND t = 'crash' GROUP BY day, hang`,
    builds: `SELECT build, min(channel) AS channel, max(${j("version")}) AS version, min(ts) AS first, min(day) AS day, sum(t = 'start') AS sessions, sum(t = 'crash') AS crashes
      FROM events WHERE ${W} AND t IN ('start', 'crash') AND build != '' GROUP BY build ORDER BY first`,
    buildFps: quantiles(["build"], { p95: [ft("p95"), 0.5] }, flights),
    sites: `SELECT coalesce(${j("where")}, '') AS "where", ${j("kind")} AS kind, count(*) AS n, count(DISTINCT build) AS builds, max(day) AS last
      FROM events WHERE ${W} AND t = 'crash' GROUP BY 1, 2 ORDER BY n DESC LIMIT 6`,
    course: `SELECT ${j("mission")} AS l, count(DISTINCT id) AS n, count(DISTINCT CASE WHEN ${j("result")} = 'pass' THEN id END) AS p
      FROM ${flights} AND ${j("kind")} = 'training' GROUP BY l ORDER BY l`,
    courseWhy: `SELECT ${j("mission")} AS l, ${j("why")} AS why, ${j("why_item")} AS item, count(*) AS n
      FROM ${flights} AND ${j("kind")} = 'training' AND ${j("why")} IS NOT NULL GROUP BY 1, 2, 3 ORDER BY n DESC, why, item`,
    courseJets: `SELECT ${jetOf} AS jet FROM ${flights} AND ${j("kind")} = 'training' GROUP BY jet ORDER BY jet = 'Other', count(DISTINCT id) DESC, jet`,
    campaign: `WITH c AS (SELECT ${j("id")} AS c FROM events WHERE ${W} AND t = 'campaign' GROUP BY c ORDER BY count(DISTINCT id) DESC LIMIT 1)
      SELECT (SELECT c FROM c) AS id, ${j("day")} AS l, count(DISTINCT id) AS n, count(DISTINCT CASE WHEN ${j("result")} = 'day_done' THEN id END) AS p
      FROM events WHERE ${W} AND t = 'campaign' AND ${j("id")} = (SELECT c FROM c) GROUP BY l ORDER BY l`,
    steps: `SELECT ${j("step")} AS step, count(*) AS n, sum(${j("outcome")} = 'failed') AS failed FROM events WHERE ${W} AND t = 'setup_step' GROUP BY step ORDER BY min(ts)`,
    stepErrors: `SELECT ${j("step")} AS step, ${j("error")} AS error, count(*) AS n FROM events WHERE ${W} AND t = 'setup_step' AND ${j("error")} IS NOT NULL GROUP BY 1, 2 ORDER BY n DESC`,
    stepWeeks: `SELECT ${j("step")} AS step, day >= ${week} AS recent, count(*) AS n, sum(${j("outcome")} = 'failed') AS failed
      FROM events WHERE day >= ${two} AND ${F} AND t = 'setup_step' GROUP BY 1, 2`,
    runs: quantiles([], { med: [j("total_sec"), 0.5], p90: [j("total_sec"), 0.9] }, `events WHERE ${W} AND t = 'setup_run'`),
    download: quantiles([], { mb: ["mb", 0.5] }, `(SELECT sum(${j("dl_mb")}) AS mb FROM events WHERE ${W} AND t = 'setup_step' GROUP BY id)`),
    speeds: `SELECT ${bucketSql(j("mbit"), SPEED_BUCKETS, true)} AS b, count(*) AS n FROM events WHERE ${W} AND t = 'setup_step' AND ${j("mbit")} IS NOT NULL GROUP BY b`,
    machines: `WITH s AS (SELECT os, data, row_number() OVER (PARTITION BY id ORDER BY ts DESC) AS r FROM events WHERE ${W} AND t = 'start'),
      m AS (SELECT s.data, mon.value AS v FROM s, json_each(s.data, '$.mon') AS mon WHERE s.r = 1 AND json_extract(mon.value, '$.on'))
      SELECT 'os' AS k, os AS v, count(*) AS n FROM s WHERE r = 1 GROUP BY v
      UNION ALL SELECT 'monitors', json_array_length(data, '$.mon'), count(*) FROM s WHERE r = 1 GROUP BY 2
      UNION ALL SELECT 'ram', ${j("ram_gb")}, count(*) FROM s WHERE r = 1 GROUP BY 2
      UNION ALL SELECT 'res', json_extract(v, '$.w') || '×' || json_extract(v, '$.h'), count(*) FROM m GROUP BY 2
      UNION ALL SELECT 'hz', json_extract(v, '$.hz'), count(*) FROM m WHERE json_extract(v, '$.hz') IS NOT NULL GROUP BY 2`,
    buildList: `SELECT build, max(${j("version")}) AS version FROM events WHERE day >= ${bindv(from)} AND channel != 'local' AND t = 'start' GROUP BY build ORDER BY min(ts)`,
    osList: `SELECT DISTINCT os FROM events WHERE day >= ${bindv(from)} AND t = 'start' ORDER BY os`,
    releases: `SELECT ${j("version")} AS version, min(day) AS day FROM events WHERE day >= ${bindv(from)} AND t = 'start' AND channel = 'release' GROUP BY 1 ORDER BY 2`,
  };
  const keys = Object.keys(sql);
  // Each statement binds only the numbered parameters it names; D1 wants exactly as many values as the highest.
  const stmts = keys.map((k) => {
    const hi = Math.max(0, ...[...sql[k].matchAll(/\?(\d+)/g)].map((m) => Number(m[1])));
    return db.prepare(sql[k]).bind(...p.slice(0, hi));
  });
  const res = await db.batch(stmts);
  const R: Record<string, any[]> = Object.fromEntries(keys.map((k, i) => [k, res[i].results]));

  // Players per day.
  const players = days.map((d) => {
    const o: Summary["players"][number] = { day: d, installs: 0 };
    for (const c of channels) o[c] = 0;
    return o;
  });
  const at = new Map(days.map((d, i) => [d, i]));
  for (const r of R.players) if (at.has(r.day)) players[at.get(r.day)!][r.channel as Channel] = r.n;
  for (const r of R.newInstalls) if (at.has(r.day)) players[at.get(r.day)!].installs = r.n;
  const act = (o?: Summary["players"][number]) => (o ? channels.reduce((a, c) => a + (o[c] ?? 0), 0) : 0);
  const count = (t: string) => R.counts.find((r) => r.t === t)?.n ?? 0;
  const sessions = R.totals[0]?.sessions ?? 0;
  const crashes = count("crash");

  // Performance.
  const stalls = new Map(R.stalls.map((r) => [`${r.gpu}\u0000${r.preset}`, r.a as number]));
  const gpus: GpuStats[] = R.gpus.map((r) => ({
    gpu: r.g0,
    preset: r.g1,
    n: r.n,
    p50: r.p50,
    p95: r.p95,
    p99: r.p99,
    busy: r.busy,
    stalls: stalls.get(`${r.g0}\u0000${r.g1}`) ?? 0,
  }));
  const seen = new Set(gpus.map((g) => g.preset));
  const presets = [...PRESET_ORDER.filter((x) => seen.has(x)), ...[...seen].filter((x) => !PRESET_ORDER.includes(x)).sort()];
  const hist = Object.fromEntries(
    (["start", "cruise", "busy"] as Phase[]).map((ph) => [
      ph,
      FT_BUCKETS.map(([, l]) => [l, R.hist.find((r) => r.ph === ph && r.b === l)?.n ?? 0] as [string, number]),
    ]),
  ) as Record<Phase, Pairs>;

  // Crashes.
  const crashDays = days.map((d) => ({
    day: d,
    crashes: R.crashDays.find((r) => r.day === d && !r.hang)?.n ?? 0,
    hangs: R.crashDays.find((r) => r.day === d && r.hang)?.n ?? 0,
  }));
  const fps = new Map(R.buildFps.map((r) => [r.g0, r.p95 as number]));
  const builds = R.builds.map((b) => ({ ...b, p95: fps.get(b.build) ?? null }));
  const worstBuilds = builds
    .filter((b) => b.sessions >= DASHBOARD.minSessionsPerBuild)
    .map((b) => ({ build: b.build, version: b.version ?? "", sessions: b.sessions, per100: (100 * b.crashes) / b.sessions }))
    .sort((a, b) => b.per100 - a.per100)
    .slice(0, 6);

  const funnel = (rows: { l: unknown; n: number; p: number }[], label: (l: unknown) => string): FunnelStep[] =>
    rows.map((r) => ({ l: label(r.l), n: r.n, p: r.p }));
  const mission = (l: number) => (names as unknown as Record<string, [string, string]>)[l] ?? [`Mission ${l}`, "Other"];
  const course = R.courseJets.map(({ jet }) => {
    const rows = R.course.filter((r) => mission(r.l)[1] === jet);
    const fails = rows.flatMap((r): LessonFails[] => {
      const why = R.courseWhy.filter((w) => w.l === r.l).map((w): [string, number] => [whyText(w.why, w.item), w.n]);
      return why.length ? [{ l: mission(r.l)[0], m: r.l, n: why.reduce((a, w) => a + w[1], 0), why }] : [];
    });
    return { jet: jet as string, steps: rows.map((r): FunnelStep => ({ l: mission(r.l)[0], m: r.l, n: r.n, p: r.p })), fails };
  });
  const errors = new Map<string, string>();
  for (const r of R.stepErrors) if (!errors.has(r.step)) errors.set(r.step, r.error);
  const pairs = (k: string, numeric = false): Pairs => {
    const xs: Pairs = R.machines.filter((r) => r.k === k).map((r) => [String(r.v), r.n]);
    return numeric ? xs.sort((a, b) => Number(a[0]) - Number(b[0])) : xs.sort((a, b) => b[1] - a[1]);
  };

  const s: Summary = {
    days,
    channels,
    builds: R.buildList.map((r) => ({ build: r.build, version: r.version ?? "" })),
    oses: R.osList.map((r) => r.os),
    releases: R.releases,
    worseBuild: null,
    players,
    kpi: {
      active: act(players[players.length - 1]),
      activeWeekBefore: players.length > 7 ? act(players[players.length - 8]) : null,
      newInstalls: players.reduce((a, o) => a + o.installs, 0),
      installs: R.totals[0]?.installs ?? 0,
      flights: count("flight"),
      sessions,
      crashes,
      crashFree: sessions ? Math.max(0, 100 * (1 - crashes / sessions)) : 100,
      p95: R.p95[0]?.p95 ?? null,
    },
    presets,
    gpus,
    integrated: R.integrated.map((r) => r.gpu),
    hist,
    crashDays,
    worstBuilds,
    sites: R.sites,
    course,
    campaign: { id: R.campaign[0]?.id ?? "", steps: funnel(R.campaign, (l) => `Day ${l}`) },
    setup: {
      steps: R.steps.map((r) => ({ step: r.step, n: r.n, failed: r.failed, error: errors.get(r.step) ?? null })),
      runMedianSec: R.runs[0]?.med ?? null,
      runP90Sec: R.runs[0]?.p90 ?? null,
      downloadMbMedian: R.download[0]?.mb ?? null,
      speeds: SPEED_BUCKETS.map(([, l]) => [l, R.speeds.find((r) => r.b === l)?.n ?? 0]),
    },
    machines: { os: pairs("os"), monitors: pairs("monitors", true), ram: pairs("ram", true), res: pairs("res"), hz: pairs("hz", true) },
    insights: [],
  };
  s.insights = insights(s, builds, R.stepWeeks);
  const worse = s.insights.find((i) => i.rule === "worseBuild");
  if (worse) {
    const b = builds.find((x) => x.build === worse.build);
    if (b) s.worseBuild = { build: b.build, version: b.version ?? "", day: b.day };
  }
  return s;
}

const fpsOf = (ms: number) => Math.round(1000 / ms);
const pct = (x: number) => `${Math.round(100 * x)}%`;

// The fixed rules of §5.7 over the summary; thresholds in config.ts. Highest score first.
export function insights(
  s: Summary,
  builds: { build: string; channel: string; version: string; sessions: number; crashes: number; p95: number | null }[],
  stepWeeks: { step: string; recent: number; n: number; failed: number }[],
): Insight[] {
  const out: Insight[] = [];
  const I = INSIGHTS;

  // A card under 30 FPS at p95 on its most-used preset.
  const byGpu = new Map<string, GpuStats>();
  for (const g of s.gpus) if (!byGpu.has(g.gpu) || byGpu.get(g.gpu)!.n < g.n) byGpu.set(g.gpu, g);
  for (const g of byGpu.values()) {
    const f = 1000 / g.p95;
    if (g.n >= I.slowGpu.minFlights && f < I.slowGpu.p95Fps)
      out.push({
        rule: "slowGpu",
        chart: "perf",
        text: `${g.gpu} holds ${fpsOf(g.p95)} FPS at p95 on ${g.preset || "its preset"}`,
        score: I.slowGpu.weight * (1 - f / I.slowGpu.p95Fps),
      });
  }

  // A crash site over 15 % of all crashes.
  const total = s.kpi.crashes;
  if (total >= I.crashSite.minCrashes)
    for (const c of s.sites) {
      const share = c.n / total;
      if (share > I.crashSite.share)
        out.push({
          rule: "crashSite",
          chart: "crashes",
          text: `${{ panic: `one panic (${c.where})`, crash_page: `the crash page's ${c.where}`, hang: `the hang at ${c.where}` }[c.kind] ?? "unclean exits"} ${c.kind === "unclean" ? "are" : "is"} ${pct(share)} of all crashes`,
          score: I.crashSite.weight * share,
        });
    }

  // A build whose crash rate or p95 is clearly worse than the build before it on its channel (in first-seen
  // order; local builds are not compared).
  const pairsOf = (ch: string) => {
    const xs = builds.filter((b) => b.channel === ch && b.sessions >= I.worseBuild.minSessions);
    return xs.slice(1).map((b, i) => [xs[i], b] as const);
  };
  for (const [a, b] of [...pairsOf("release"), ...pairsOf("nightly")]) {
    const ra = (100 * a.crashes) / a.sessions;
    const rb = (100 * b.crashes) / b.sessions;
    const name = b.version || b.build;
    if (rb > ra * I.worseBuild.crashRatio && rb - ra >= I.worseBuild.crashExtraPer100)
      out.push({
        rule: "worseBuild",
        chart: "crashes",
        build: b.build,
        text: `${name} crashes ${rb.toFixed(1)} times per 100 sessions, against ${ra.toFixed(1)} before it`,
        score: I.worseBuild.weight * Math.min(1, (rb - ra) / 10),
      });
    else if (a.p95 && b.p95 && 1000 / b.p95 < (1000 / a.p95) * I.worseBuild.fpsRatio)
      out.push({
        rule: "worseBuild",
        chart: "perf",
        build: b.build,
        text: `${name} runs at ${fpsOf(b.p95)} FPS p95, against ${fpsOf(a.p95)} before it`,
        score: I.worseBuild.weight * (1 - a.p95 / b.p95),
      });
  }

  // The biggest drop in the course and in the campaign, each within one funnel (the course's: one jet's).
  const drop = (funnels: { steps: FunnelStep[]; what: string }[]) => {
    let keep = 1;
    let text = "";
    for (const { steps, what } of funnels)
      for (let i = 1; i < steps.length; i++)
        if (steps[i - 1].n >= I.funnelDrop.minPlayers && steps[i].n / steps[i - 1].n < keep) {
          keep = steps[i].n / steps[i - 1].n;
          text = `${what} loses the most players at ${steps[i].l}: ${pct(keep)} carry over`;
        }
    if (text) out.push({ rule: "funnelDrop", chart: "funnels", text, score: I.funnelDrop.weight * (1 - keep) });
  };
  drop(s.course.filter((c) => c.jet !== "Other").map((c) => ({ steps: c.steps, what: `the ${c.jet} course` })));
  drop([{ steps: s.campaign.steps, what: "the campaign" }]);

  // A setup step whose failure rate jumped this week (the last 7 days against the 7 before).
  for (const step of new Set(stepWeeks.map((r) => r.step))) {
    const now = stepWeeks.find((r) => r.step === step && r.recent);
    const was = stepWeeks.find((r) => r.step === step && !r.recent);
    if (!now || now.n < I.setupJump.minRuns) continue;
    const rn = now.failed / now.n;
    const rw = was && was.n ? was.failed / was.n : 0;
    if (rn - rw >= I.setupJump.extraRate && rn >= rw * I.setupJump.ratio)
      out.push({
        rule: "setupJump",
        chart: "setup",
        text: `setup's ${step} step fails ${pct(rn)} of runs this week, against ${pct(rw)} the week before`,
        score: I.setupJump.weight * Math.min(1, (rn - rw) * 5),
      });
  }
  return out.sort((a, b) => b.score - a.score);
}
