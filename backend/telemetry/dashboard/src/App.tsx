// The telemetry dashboard: the approved A175 mock, fed by GET /api/summary instead of its sample data.
import { Fragment, useEffect, useState } from "react";
import {
  Area,
  AreaChart,
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  ReferenceLine,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from "recharts";
import type { Channel, FunnelStep, GpuStats, Pairs, Phase, Summary } from "../../src/aggregates";
import { DASHBOARD } from "../../src/config";

const ANIM = location.hash !== "#static";
const CH: Record<Channel, { c: string; hex: string; l: string }> = {
  release: { c: "var(--blue)", hex: "#338ced", l: "Release" },
  nightly: { c: "var(--aqua)", hex: "#00a888", l: "Nightly" },
  local: { c: "var(--orange)", hex: "#e76624", l: "Local" },
};
const ax = { stroke: "#2a3b55", tick: { fill: "#9aabc2", fontSize: 13 }, tickLine: false };
const tip = {
  contentStyle: { background: "#0a1424", border: "1px solid #2a3b55", borderRadius: 8 },
  labelStyle: { color: "#e8eef7" },
  itemStyle: { color: "#e8eef7" },
  cursor: { stroke: "#5ef08f", strokeOpacity: 0.4 },
};
const barCursor = { fill: "rgba(94,240,143,.08)" };
const fmt = (x: number) => x.toLocaleString("en-US");
const dlab = (d: string) => new Date(d + "T00:00Z").toLocaleDateString("en-GB", { day: "numeric", month: "short", timeZone: "UTC" });
const fps = (ms: number | null | undefined) => (ms ? 1000 / ms : 0);
const short = (g: string) =>
  g
    .replace(/\((R|TM)\)/g, "")
    .replace(/^(NVIDIA GeForce|AMD Radeon|Intel)\s+/, "")
    .replace(/\s+Graphics$/, "")
    .trim();
const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
const siteName = (w: string, kind: string) =>
  kind === "panic" ? w : kind === "crash_page" ? `crash page: ${w}` : kind === "hang" ? `watchdog: ${w}` : "unclean exit";

function Rows({ items, max, color, fmtv }: { items: [string, number, string?][]; max?: number; color?: string; fmtv?: (v: number) => string }) {
  const m = max || Math.max(1, ...items.map((x) => x[1]));
  return (
    <div className="rows">
      {items.map(([k, v, note], i) => (
        <Fragment key={k}>
          <span className="l">{k}</span>
          <span className="t">
            <span className="f" style={{ width: `${(v / m) * 100}%`, background: color || "var(--blue)", animationDelay: `${i * 40}ms` }} />
          </span>
          <span className="v">
            {fmtv ? fmtv(v) : fmt(v)}
            {note ? (
              <>
                {" "}
                <span className="tag">{note}</span>
              </>
            ) : null}
          </span>
        </Fragment>
      ))}
    </div>
  );
}

function Gauge({ value, max = 120, label }: { value: number; max?: number; label: string }) {
  const [v, setV] = useState(0);
  useEffect(() => {
    const t = setTimeout(() => setV(value), 120);
    return () => clearTimeout(t);
  }, [value]);
  const a = (x: number) => Math.PI * (1 - Math.min(x, max) / max);
  const P = (r: number, x: number) => [100 + r * Math.cos(a(x)), 100 - r * Math.sin(a(x))];
  const arc = (x0: number, x1: number, col: string) => {
    const [ax0, ay0] = P(80, x0);
    const [ax1, ay1] = P(80, x1);
    return <path d={`M${ax0} ${ay0}A80 80 0 0 1 ${ax1} ${ay1}`} stroke={col} strokeWidth="10" fill="none" />;
  };
  return (
    <div>
      <svg className="gauge" viewBox="-14 0 228 122" role="img" aria-label={`${label}: ${Math.round(value)} FPS`} style={{ width: "100%", maxWidth: 260, display: "block", margin: "0 auto" }}>
        {arc(0, 30, "#5a2a2a")}
        {arc(30.5, 60, "#5a4a1a")}
        {arc(60.5, max, "#1d4a35")}
        {[0, 30, 60, 90, 120].map((t) => {
          const [x1, y1] = P(68, t);
          const [x2, y2] = P(92, t);
          return (
            <g key={t}>
              <line x1={x1} y1={y1} x2={x2} y2={y2} stroke="#3a5070" />
              <text x={P(104, t)[0]} y={P(104, t)[1] + 4} fill="#9aabc2" fontSize="11" textAnchor="middle">
                {t}
              </text>
            </g>
          );
        })}
        <g className="needle" style={{ transform: `rotate(${(180 * Math.min(v, max)) / max}deg)`, transformOrigin: "100px 100px" }}>
          <line x1="100" y1="100" x2="30" y2="100" stroke="#5ef08f" strokeWidth="3" strokeLinecap="round" />
        </g>
        <circle cx="100" cy="100" r="6" fill="#5ef08f" />
      </svg>
      <div className="num" style={{ textAlign: "center", fontSize: 40, fontWeight: 600, color: "var(--hud)", marginTop: -6 }}>
        {Math.round(value)} <span style={{ fontSize: 18, color: "var(--mute)" }}>FPS</span>
      </div>
    </div>
  );
}

// `counts`: the steps do not follow each other (the course's Other), so nothing is compared.
function Funnel({ arr, counts }: { arr: FunnelStep[]; counts?: boolean }) {
  if (!arr.length) return <p className="sub">No players in the filter.</p>;
  let w = -1; // no drop
  let keep = 1;
  arr.forEach((x, i) => {
    if (!counts && i && arr[i - 1].n >= 5 && x.n / arr[i - 1].n < keep) {
      keep = x.n / arr[i - 1].n;
      w = i;
    }
  });
  const m = Math.max(1, ...arr.map((x) => x.n));
  return (
    <>
      <div className="funnel">
        {arr.map((x, i) => (
          <Fragment key={x.m ?? x.l}>
            <span title={x.m === undefined ? undefined : `Mission ${x.m}`}>{x.l}</span>
            <span className={"fb" + (i === w ? " worst" : "")}>
              <span style={{ width: `${(x.n / m) * 100}%`, animationDelay: `${i * 50}ms` }} />
            </span>
            <span className="rows v" style={{ color: i === w ? "var(--amber)" : "var(--mute)" }}>
              {x.n}
              {i && !counts ? ` · ${Math.round((100 * x.n) / Math.max(1, arr[i - 1].n))}%` : ""}
            </span>
          </Fragment>
        ))}
      </div>
      {arr.length > 1 && !counts && (
        <p className="sub" style={{ marginTop: 10 }}>
          Players who started each step; the percentage carried over from the step before.
          {w > 0 && (
            <>
              {" "}
              <span style={{ color: "var(--amber)" }}>Amber</span>: the biggest drop, at {arr[w].l}.
            </>
          )}
        </p>
      )}
    </>
  );
}

export function App() {
  const [range, setRange] = useState(14);
  const [chs, setChs] = useState<Record<Channel, boolean>>({ release: true, nightly: true, local: false });
  const [build, setBuild] = useState("");
  const [os, setOs] = useState("");
  const [preset, setPreset] = useState("");
  const [phase, setPhase] = useState<Phase>("busy");
  const [jet, setJet] = useState("");
  const [s, setS] = useState<Summary | null>(null);
  const [err, setErr] = useState("");

  useEffect(() => {
    const ch = (Object.keys(chs) as Channel[]).filter((c) => chs[c]).join(",");
    const q = new URLSearchParams({ days: String(range), ch, build, os });
    fetch(`/api/summary?${q}`)
      .then((r) => (r.ok ? r.json() : Promise.reject(new Error(`The API answered ${r.status}.`))))
      .then((x: Summary) => {
        setS(x);
        setErr("");
      })
      .catch((e: Error) => setErr(`${e.message} Reload to try again.`));
  }, [range, chs, build, os]);

  if (!s)
    return (
      <div id="boot">
        <div className="radar" aria-hidden="true" />
        <div>{err || "Loading the dashboard…"}</div>
      </div>
    );

  const shown = s.channels;
  const k = s.kpi;
  const pr = s.presets.includes(preset) ? preset : (s.presets[0] ?? "");
  const byGpu = s.gpus
    .filter((g) => g.preset === pr && g.n >= DASHBOARD.minFlightsPerCard)
    .map((g) => ({ g, p50: fps(g.p50), p95: fps(g.p95), p99: fps(g.p99) }))
    .sort((a, b) => b.p95 - a.p95);
  const cards = [...new Set(s.gpus.map((g) => g.gpu))];
  const cell = (gpu: string, p: string) => {
    const x = s.gpus.find((g) => g.gpu === gpu && g.preset === p && g.n >= DASHBOARD.minFlightsPerCard);
    return x ? fps(x.p95) : null;
  };
  const heat = cards
    .map((g) => ({ g, cells: s.presets.map((p) => cell(g, p)) }))
    .filter((r) => r.cells.some((c) => c))
    .sort((a, b) => Math.max(...b.cells.map((c) => c ?? 0)) - Math.max(...a.cells.map((c) => c ?? 0)));
  const hist = s.hist[phase].map(([b, flights]) => ({ b, flights }));
  const xeAll = s.gpus.filter((g) => g.gpu.includes(DASHBOARD.spotlightGpu));
  const xe: GpuStats | undefined = [...xeAll].sort((a, b) => b.n - a.n)[0];
  const xeFlights = xeAll.reduce((a, g) => a + g.n, 0);
  const players = s.players.map((o) => ({ ...o, label: dlab(o.day) }));
  const last = s.players[s.players.length - 1];
  const tot = (o?: Summary["players"][number]) => shown.reduce((a, c) => a + (o?.[c] ?? 0), 0);
  const crashDays = s.crashDays.map((o) => ({ ...o, label: dlab(o.day) }));
  const scale = Math.max(144, ...byGpu.map((x) => x.p50)) * 1.02;
  const releases = s.releases.filter((r) => s.days.includes(r.day));
  const head = s.insights.length ? cap(s.insights.slice(0, 2).map((i) => i.text).join("; ")) : "Players, performance and crashes";
  const tab = <T extends string>(v: T, cur: T, set: (v: T) => void, l: string) => (
    <button key={v} className="chip" aria-pressed={String(cur === v) as "true" | "false"} onClick={() => set(v)}>
      {l}
    </button>
  );
  const pairs = (xs: Pairs, unit = "") => xs.map(([a, b]) => [a + unit, b] as [string, number]);
  const setup = s.setup;
  const course = s.course.find((c) => c.jet === jet) ?? s.course[0];

  return (
    <>
      <header>
        <div>
          <div className="brand">
            <span className="roundel" aria-hidden="true" />
            Modern IAF telemetry · t.moderniaf.fly/dashboard
          </div>
          <h1>{head}</h1>
          <p className="sub">
            {dlab(s.days[0])} to {dlab(s.days[s.days.length - 1])} {s.days[s.days.length - 1].slice(0, 4)} · {shown.map((c) => CH[c].l).join(", ") || "no channel"}
            {build ? ` · ${s.builds.find((b) => b.build === build)?.version || build}` : ""}
            {os ? ` · ${os}` : ""}
          </p>
          {s.insights.length > 2 && (
            <ul className="insights">
              {s.insights.slice(2, 8).map((i) => (
                <li key={i.text}>
                  <a href={`#${i.chart}`}>{cap(i.text)}</a>
                </li>
              ))}
            </ul>
          )}
        </div>
      </header>
      <div className="bar" role="toolbar" aria-label="Filters">
        <label>
          Dates{" "}
          <select value={range} onChange={(e) => setRange(+e.target.value)}>
            <option value="7">Last 7 days</option>
            <option value="14">Last 14 days</option>
            <option value="30">Last 30 days</option>
            <option value="90">Last 90 days</option>
          </select>
        </label>
        <div className="chips">
          {(Object.keys(CH) as Channel[]).map((c) => (
            <button key={c} className="chip" aria-pressed={String(chs[c]) as "true" | "false"} onClick={() => setChs({ ...chs, [c]: !chs[c] })}>
              <i style={{ background: CH[c].c }} />
              {CH[c].l}
              {c === "local" ? (chs.local ? " shown" : " hidden") : ""}
            </button>
          ))}
        </div>
        <label>
          Build{" "}
          <select value={build} onChange={(e) => setBuild(e.target.value)}>
            <option value="">All builds</option>
            {s.builds.map((b) => (
              <option key={b.build} value={b.build}>
                {b.version || b.build}
              </option>
            ))}
          </select>
        </label>
        <label>
          OS{" "}
          <select value={os} onChange={(e) => setOs(e.target.value)}>
            <option value="">All</option>
            {s.oses.map((o) => (
              <option key={o} value={o}>
                {o}
              </option>
            ))}
          </select>
        </label>
        <span className="sample">{err || `${fmt(k.installs)} installs`}</span>
      </div>
      <div className="kpis">
        <div className="kpi">
          <small>Active players, {dlab(last.day)}</small>
          <div className="num">{tot(last)}</div>
          <small>
            {k.activeWeekBefore !== null ? (
              <>
                <span className={k.active >= k.activeWeekBefore ? "up" : "down"}>
                  {k.active >= k.activeWeekBefore ? "▲" : "▼"} {Math.abs(k.active - k.activeWeekBefore)}
                </span>{" "}
                vs a week before
              </>
            ) : (
              "one week shown"
            )}
          </small>
        </div>
        <div className="kpi">
          <small>New installs</small>
          <div className="num">{fmt(k.newInstalls)}</div>
          <small>{fmt(k.installs)} installs in all</small>
        </div>
        <div className="kpi">
          <small>Flights</small>
          <div className="num">{fmt(k.flights)}</div>
          <small>{fmt(k.sessions)} sessions</small>
        </div>
        <div className="kpi">
          <small>Crash-free sessions</small>
          <div className="num hud">{k.crashFree.toFixed(1)}%</div>
          <small>{fmt(k.crashes)} crashes and hangs</small>
        </div>
      </div>
      <div className="grid">
        <div className="card w8">
          <h3>Active players per day</h3>
          <p className="sub">Installs that started the game that day, by channel{chs.local ? "" : "; local builds hidden"}.</p>
          <div className="legend">
            {shown.map((c) => (
              <span key={c}>
                <i style={{ background: CH[c].c }} />
                {CH[c].l}
              </span>
            ))}
          </div>
          <ResponsiveContainer width="100%" height={260}>
            <AreaChart data={players} margin={{ top: 8, right: 8, left: -18, bottom: 0 }}>
              <defs>
                {shown.map((c) => (
                  <linearGradient key={c} id={"g" + c} x1="0" y1="0" x2="0" y2="1">
                    <stop offset="0" stopColor={CH[c].hex} stopOpacity=".55" />
                    <stop offset="1" stopColor={CH[c].hex} stopOpacity=".08" />
                  </linearGradient>
                ))}
              </defs>
              <CartesianGrid stroke="#1a283c" vertical={false} />
              <XAxis dataKey="label" {...ax} interval="preserveStartEnd" minTickGap={18} />
              <YAxis {...ax} allowDecimals={false} />
              <Tooltip {...tip} />
              {releases.map((r) => (
                <ReferenceLine key={r.version} x={dlab(r.day)} stroke="#5ef08f" strokeOpacity={0.6} label={{ value: r.version, fill: "#5ef08f", fontSize: 13, position: "insideTopLeft" }} />
              ))}
              {shown.map((c) => (
                <Area isAnimationActive={ANIM} key={c} type="monotone" dataKey={c} name={CH[c].l} stackId="1" stroke={CH[c].hex} strokeWidth={2} fill={`url(#g${c})`} animationDuration={1200} />
              ))}
            </AreaChart>
          </ResponsiveContainer>
        </div>
        <div className="card w4">
          <h3>p95 frame rate, all flights</h3>
          <p className="sub">The median flight's slowest 5% of frames.</p>
          <Gauge value={fps(k.p95)} label="p95 FPS" />
          <h3 style={{ marginTop: 12 }}>New installs per day</h3>
          <ResponsiveContainer width="100%" height={110}>
            <BarChart data={players} margin={{ top: 6, right: 4, left: -10, bottom: 0 }}>
              <XAxis dataKey="label" {...ax} interval="preserveStartEnd" minTickGap={30} />
              <YAxis {...ax} allowDecimals={false} width={40} />
              <Tooltip {...tip} cursor={barCursor} />
              <Bar isAnimationActive={ANIM} dataKey="installs" name="New installs" fill="#338ced" radius={[4, 4, 0, 0]} maxBarSize={14} />
            </BarChart>
          </ResponsiveContainer>
        </div>
      </div>

      <section id="perf">
        <div className="sh">
          <h2>Performance</h2>
          <div className="tabs" role="group" aria-label="Preset">
            {s.presets.map((p) => tab(p, pr, setPreset, cap(p)))}
          </div>
        </div>
        <div className="grid">
          <div className="card w7">
            <h3>FPS by graphics card, {pr || "any"} preset</h3>
            <p className="sub">Median of each flight's p50, p95 and p99 frame time, as FPS; ranked by p95. Cards with {DASHBOARD.minFlightsPerCard} or more flights.</p>
            <div className="legend">
              <span><i className="d50" style={{ borderRadius: "50%" }} />p50</span>
              <span><i className="d95" style={{ borderRadius: "50%" }} />p95</span>
              <span><i className="d99" style={{ borderRadius: "50%" }} />p99 (1% low)</span>
              <span>lines at 30 and 60 FPS</span>
            </div>
            {byGpu.length ? (
              <div className="range">
                {byGpu.map((x, i) => (
                  <Fragment key={x.g.gpu}>
                    <span className={x.g.gpu.includes(DASHBOARD.spotlightGpu) ? "hl" : ""} title={x.g.gpu}>
                      {short(x.g.gpu)}
                    </span>
                    <span className="track" title={`${x.g.gpu}: p50 ${x.p50.toFixed(0)}, p95 ${x.p95.toFixed(0)}, p99 ${x.p99.toFixed(0)} FPS, ${x.g.n} flights`}>
                      <span className="ref" style={{ left: `${(30 / scale) * 100}%` }} />
                      <span className="ref" style={{ left: `${(60 / scale) * 100}%` }} />
                      <span className="seg" style={{ left: `${(x.p99 / scale) * 100}%`, width: `${((x.p50 - x.p99) / scale) * 100}%`, animationDelay: `${i * 50}ms` }} />
                      <span className="dot d99" style={{ left: `${(x.p99 / scale) * 100}%` }} />
                      <span className="dot d95" style={{ left: `${(x.p95 / scale) * 100}%` }} />
                      <span className="dot d50" style={{ left: `${(x.p50 / scale) * 100}%` }} />
                    </span>
                    <span className="rows v" style={{ color: x.p95 < 30 ? "var(--amber)" : "var(--ink)" }}>
                      {x.p95.toFixed(0)}
                    </span>
                  </Fragment>
                ))}
              </div>
            ) : (
              <p className="sub">No card has {DASHBOARD.minFlightsPerCard} flights on this preset in the filter.</p>
            )}
          </div>
          <div className="card w5">
            <h3>p95 FPS, card by preset</h3>
            <p className="sub">
              Brighter is faster. <span style={{ color: "var(--amber)" }}>Amber</span>: under 30 FPS.
            </p>
            <div className="scroll">
              <div className="heat" style={{ gridTemplateColumns: `minmax(90px,1.4fr) repeat(${s.presets.length},minmax(44px,1fr))` }}>
                <div className="h" />
                {s.presets.map((p) => (
                  <div key={p} className="h" style={{ textAlign: "center" }}>
                    {p}
                  </div>
                ))}
                {heat.map((r) => (
                  <Fragment key={r.g}>
                    <div className="h" title={r.g}>
                      {short(r.g)}
                    </div>
                    {r.cells.map((c, j) => (
                      <div
                        key={j}
                        className={"c" + (c && c < 30 ? " lo" : "")}
                        title={c ? `${r.g}, ${s.presets[j]}: ${c.toFixed(0)} FPS p95` : "too few flights"}
                        style={{
                          background: c ? `color-mix(in oklab,#338ced ${Math.min(100, 15 + c / 1.3)}%,#0d1828)` : "transparent",
                          color: c ? (c < 30 ? "var(--amber)" : "#fff") : "#4a5a70",
                        }}
                      >
                        {c ? c.toFixed(0) : "·"}
                      </div>
                    ))}
                  </Fragment>
                ))}
              </div>
            </div>
          </div>
          <div className="card w7">
            <div className="sh" style={{ marginBottom: 4 }}>
              <h3>Flights by their p95 frame time</h3>
              <div className="tabs" role="group" aria-label="Phase">
                {([["start", "Start-up"], ["cruise", "Cruise"], ["busy", "Busiest minute"]] as [Phase, string][]).map(([v, l]) => tab(v, phase, setPhase, l))}
              </div>
            </div>
            <p className="sub">Each flight counted once, in the bucket of its phase's 95th-percentile frame time (ms). 16.7 ms = 60 FPS, 33 ms = 30 FPS.</p>
            <ResponsiveContainer width="100%" height={230}>
              <BarChart data={hist} margin={{ top: 8, right: 8, left: -14, bottom: 0 }}>
                <CartesianGrid stroke="#1a283c" vertical={false} />
                <XAxis dataKey="b" {...ax} interval={0} />
                <YAxis {...ax} allowDecimals={false} />
                <Tooltip {...tip} cursor={barCursor} />
                <Bar isAnimationActive={ANIM} dataKey="flights" name="Flights" radius={[4, 4, 0, 0]} maxBarSize={48} animationDuration={900}>
                  {hist.map((_, i) => (
                    <Cell key={i} fill={i >= 4 ? "#fbb315" : "#338ced"} />
                  ))}
                </Bar>
              </BarChart>
            </ResponsiveContainer>
          </div>
          <div className="card w5">
            <h3>Spotlight: Intel Iris Xe</h3>
            <p className="sub">
              The weak-GPU target. {fmt(xeFlights)} flights{xe ? `, mostly on ${xe.preset}` : ""}.
            </p>
            {xe ? (
              <>
                <div className="spot">
                  <Gauge value={fps(xe.p95)} label="Iris Xe p95 FPS" />
                  <div className="kpis" style={{ margin: 0, gridTemplateColumns: "1fr 1fr" }}>
                    <div className="stat"><small className="sub">p50</small><span className="num">{fps(xe.p50).toFixed(0)}</span></div>
                    <div className="stat"><small className="sub">1% low</small><span className="num" style={{ color: "var(--amber)" }}>{fps(xe.p99).toFixed(0)}</span></div>
                    <div className="stat"><small className="sub">Busiest min p95</small><span className="num">{fps(xe.busy).toFixed(0)}</span></div>
                    <div className="stat"><small className="sub">Stalls / flight</small><span className="num">{xe.stalls.toFixed(1)}</span></div>
                  </div>
                </div>
                <p className="sub">
                  Other integrated GPUs on {xe.preset}:{" "}
                  {s.gpus
                    .filter((g) => g.preset === xe.preset && g.gpu !== xe.gpu && s.integrated.includes(g.gpu) && g.n >= DASHBOARD.minFlightsPerCard)
                    .map((g) => `${short(g.gpu)} ${fps(g.p95).toFixed(0)}`)
                    .join(" · ") || "none in the filter"}{" "}
                  FPS p95.
                </p>
              </>
            ) : (
              <p className="sub">No Iris Xe flights in the filter.</p>
            )}
          </div>
        </div>
      </section>

      <section id="crashes">
        <div className="sh">
          <h2>Crashes and hangs</h2>
          <p className="sub">Builds marked on the timeline: releases in green, a build worse than the one before in orange.</p>
        </div>
        <div className="grid">
          <div className="card w7">
            <h3>Per day</h3>
            <div className="legend">
              <span><i style={{ background: "var(--orange)" }} />Crashes (panic, crash page, unclean exit)</span>
              <span><i style={{ background: "var(--violet)" }} />Hangs (watchdog)</span>
            </div>
            <ResponsiveContainer width="100%" height={250}>
              <BarChart data={crashDays} margin={{ top: 18, right: 8, left: -18, bottom: 0 }}>
                <CartesianGrid stroke="#1a283c" vertical={false} />
                <XAxis dataKey="label" {...ax} interval="preserveStartEnd" minTickGap={18} />
                <YAxis {...ax} allowDecimals={false} />
                <Tooltip {...tip} cursor={barCursor} />
                {releases.map((r) => (
                  <ReferenceLine key={r.version} x={dlab(r.day)} stroke="#5ef08f" strokeOpacity={0.6} label={{ value: r.version, fill: "#5ef08f", fontSize: 13, position: "top" }} />
                ))}
                {s.worseBuild && s.days.includes(s.worseBuild.day) && (
                  <ReferenceLine x={dlab(s.worseBuild.day)} stroke="#e76624" strokeOpacity={0.7} label={{ value: s.worseBuild.version || s.worseBuild.build, fill: "#ffb08a", fontSize: 13, position: "top" }} />
                )}
                <Bar isAnimationActive={ANIM} dataKey="crashes" name="Crashes" stackId="a" fill="#e76624" maxBarSize={22} stroke="#0d1828" strokeWidth={2} />
                <Bar isAnimationActive={ANIM} dataKey="hangs" name="Hangs" stackId="a" fill="#9887ef" radius={[4, 4, 0, 0]} maxBarSize={22} stroke="#0d1828" strokeWidth={2} />
              </BarChart>
            </ResponsiveContainer>
          </div>
          <div className="card w5">
            <h3>Worst builds</h3>
            <p className="sub">Crashes and hangs per 100 sessions; builds with {DASHBOARD.minSessionsPerBuild} or more sessions.</p>
            <Rows
              items={s.worstBuilds.map((x) => {
                const name = (x.version || x.build).replace(/-nightly\./, " n.");
                return [name.length > 16 ? name.slice(0, 16) + "…" : name, x.per100, `${x.sessions} sess.`];
              })}
              color="var(--orange)"
              fmtv={(v) => v.toFixed(1)}
            />
          </div>
          <div className="card w12">
            <h3>Top crash sites</h3>
            <p className="sub">By file and line for panics; the fixed reason for the crash page and hangs.</p>
            <div className="scroll">
              <table>
                <thead>
                  <tr><th>Where</th><th>Kind</th><th className="r">Count</th><th className="r">Share</th><th className="r">Builds</th><th className="r">Last seen</th></tr>
                </thead>
                <tbody>
                  {s.sites.map((x) => (
                    <tr key={x.kind + x.where}>
                      <td><code>{siteName(x.where, x.kind)}</code></td>
                      <td><span className={"tag " + (x.kind === "hang" ? "h" : "p")}>{x.kind.replace("_", " ")}</span></td>
                      <td className="r">{x.n}</td>
                      <td className="r">{Math.round((100 * x.n) / Math.max(1, k.crashes))}%</td>
                      <td className="r">{x.builds}</td>
                      <td className="r">{dlab(x.last)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      </section>

      <section id="funnels">
        <div className="sh"><h2>Where players stop</h2></div>
        <div className="grid">
          <div className="card">
            <div className="sh" style={{ marginBottom: 8 }}>
              <h3>Training course</h3>
              <div className="tabs" role="group" aria-label="Jet">
                {s.course.map((c) => tab(c.jet, course?.jet ?? "", setJet, c.jet))}
              </div>
            </div>
            <Funnel arr={course?.steps ?? []} counts={course?.jet === "Other"} />
            {course && course.fails.length > 0 && (
              <>
                <h3 style={{ marginTop: 14 }}>Why lessons end without a pass</h3>
                <p className="sub">Flights of each lesson by reason, from the games that send it.</p>
                {course.fails.map((f) => (
                  <Fragment key={f.m}>
                    <p className="sub" title={`Mission ${f.m}`} style={{ margin: "10px 0 4px" }}>{f.l} · {fmt(f.n)}</p>
                    <Rows items={f.why} color="var(--amber)" />
                  </Fragment>
                ))}
              </>
            )}
          </div>
          <div className="card"><h3>{s.campaign.id ? s.campaign.id.split("_").map(cap).join(" ") : "Campaign"} campaign</h3><Funnel arr={s.campaign.steps} /></div>
        </div>
      </section>

      <section id="setup">
        <div className="sh"><h2>Setup</h2></div>
        <div className="grid">
          <div className="card w7">
            <h3>Failures per step</h3>
            <p className="sub">Share of runs of each step that failed, with the most common error class.</p>
            <Rows items={setup.steps.map((x) => [x.step, x.n ? (100 * x.failed) / x.n : 0, x.error?.replace("_", " ")])} color="var(--amber)" fmtv={(v) => v.toFixed(1) + "%"} max={10} />
          </div>
          <div className="card w5">
            <h3>Setup time and downloads</h3>
            <div className="kpis" style={{ margin: "4px 0 10px", gridTemplateColumns: "repeat(3,minmax(0,1fr))" }}>
              <div className="stat"><small className="sub">Median run</small><span className="num">{Math.round((setup.runMedianSec ?? 0) / 60)} min</span></div>
              <div className="stat"><small className="sub">p90 run</small><span className="num">{Math.round((setup.runP90Sec ?? 0) / 60)} min</span></div>
              <div className="stat"><small className="sub">Downloaded</small><span className="num">{((setup.downloadMbMedian ?? 0) / 1000).toFixed(1)} GB</span></div>
            </div>
            <h3>Download speed, Mbit/s</h3>
            <ResponsiveContainer width="100%" height={150}>
              <BarChart data={setup.speeds.map(([b, downloads]) => ({ b, downloads }))} margin={{ top: 6, right: 4, left: -22, bottom: 0 }}>
                <XAxis dataKey="b" {...ax} interval={0} />
                <YAxis {...ax} allowDecimals={false} />
                <Tooltip {...tip} cursor={barCursor} />
                <Bar isAnimationActive={ANIM} dataKey="downloads" name="Downloads" fill="#338ced" radius={[4, 4, 0, 0]} maxBarSize={34} />
              </BarChart>
            </ResponsiveContainer>
          </div>
        </div>
      </section>

      <section>
        <div className="sh"><h2>Machines</h2><p className="sub">{fmt(k.installs)} installs.</p></div>
        <div className="grid">
          <div className="card w4"><h3>Operating system</h3><Rows items={s.machines.os} /></div>
          <div className="card w4">
            <h3>Monitors</h3>
            <Rows items={s.machines.monitors.map(([n, v]) => [`${n} monitor${n === "1" ? "" : "s"}`, v] as [string, number])} />
            <h3 style={{ marginTop: 14 }}>RAM</h3>
            <Rows items={pairs(s.machines.ram, " GB")} />
          </div>
          <div className="card w4">
            <h3>Game's monitor</h3>
            <Rows items={s.machines.res} />
            <h3 style={{ marginTop: 14 }}>Refresh rate</h3>
            <Rows items={pairs(s.machines.hz, " Hz")} />
          </div>
        </div>
      </section>
    </>
  );
}
