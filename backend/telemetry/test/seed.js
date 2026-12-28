// Sample data for a local dashboard: the A175 mock's made-up installs (about 430 over 14 days), sent as real batches
// to a `wrangler dev` Worker. Usage: node test/seed.js [http://127.0.0.1:8787]. The test suite uses it too.
import { fileURLToPath } from "node:url";

let s = 20261207;
const rnd = () => (s = (s * 16807) % 2147483647) / 2147483647;
const pick = (arr) => {
  const t = arr.reduce((a, x) => a + x[1], 0);
  let r = rnd() * t;
  for (const x of arr) if ((r -= x[1]) < 0) return x[0];
  return arr[arr.length - 1][0];
};
const hex = (n) => [...Array(n)].map(() => Math.floor(rnd() * 16).toString(16)).join("");
const uuid = () => `${hex(8)}-${hex(4)}-4${hex(3)}-${"89ab"[Math.floor(rnd() * 4)]}${hex(3)}-${hex(12)}`;

const N_DAYS = 14;
// F-16I Sufa lessons of the course, in order (src/names.json); the same numbers ending 1 are the F-16D's, 3 the F-35I's.
const LESSONS = [3112, 3122, 3132, 3142, 3152, 3212, 3222, 3232, 3242, 3252];
const today = new Date(new Date().toISOString().slice(0, 10) + "T00:00Z").getTime();
const tsOf = (d, min) => new Date(today - (N_DAYS - 1 - d) * 86_400_000 + min * 60_000).toISOString().slice(0, 16) + "Z";
const ymd = (d) => tsOf(d, 0).slice(0, 10).replaceAll("-", "");
const nightly = [...Array(N_DAYS)].map((_, d) => ({ build: hex(8), version: `0.2.0-nightly.${ymd(d)}` }));
const releases = [
  { build: hex(8), version: "0.1.9" },
  { build: hex(8), version: "0.2.0" },
  { build: hex(8), version: "0.2.1" },
];
const relOf = (d) => releases[d < 3 ? 0 : d < 10 ? 1 : 2];
const BAD = 7;
const GPUS = [
  ["NVIDIA GeForce RTX 4070", "nvidia", 165, 9], ["NVIDIA GeForce RTX 3060", "nvidia", 118, 16], ["NVIDIA GeForce GTX 1660 SUPER", "nvidia", 82, 10],
  ["AMD Radeon RX 7800 XT", "amd", 158, 6], ["AMD Radeon RX 6600", "amd", 104, 9], ["AMD Radeon 780M", "amd", 58, 6, 1],
  ["Intel(R) Iris(R) Xe Graphics", "intel", 44, 14, 1], ["Intel(R) Arc(TM) A750 Graphics", "intel", 92, 4], ["Intel(R) UHD Graphics 620", "intel", 26, 4, 1],
  ["Apple M2", "apple", 72, 7, 1], ["Apple M3 Pro", "apple", 110, 4, 1],
].map(([name, vendor, base, w, igpu]) => ({ name, vendor, base, w, igpu: !!igpu }));
const OSES = [[["windows", "11 24H2"], 38], [["windows", "10 22H2"], 14], [["ubuntu", "24.04"], 17], [["arch", "rolling 6.12"], 7], [["fedora", "41"], 6], [["linux mint", "22"], 5], [["macos", "15.2"], 13]];
const PRESETS = ["laptop", "balanced", "high", "everything"];
const PF = { laptop: 1.45, balanced: 1, high: 0.72, everything: 0.52 };
const LPASS = [0.86, 0.9, 0.72, 0.8, 0.58, 0.78, 0.82, 0.74, 0.8, 0.7];
// Why a lesson was not passed, by its place in LESSONS: the most frequent first (no rnd(): the other data stays).
const WHYS = [["hot_start", "no_start_clearance", "shutdown"], ["avionics_early", "lesson_not_done"], ["no_taxi_clearance", "off_pavement", "no_start_clearance"]];
const whyOf = (lesson, result, n) => {
  if (result === "pass") return {};
  if (result === "quit") return { why: "left" };
  const w = WHYS[lesson];
  return w ? { why: w[n % 5 < 3 ? 0 : (n % w.length)] } : { why: "item_unsat", why_item: n % 3 ? "airspeed_error" : "sink_rate" };
};
const STEPS = [["survey", 1800, 0.035, "download"], ["terrain", 0, 0.015, "converter"], ["roads", 420, 0.02, "download"], ["scenery", 650, 0.01, "checksum"], ["textures", 900, 0.012, "disk_full"], ["airframes", 0, 0.004, "converter"], ["missions", 0, 0.003, "converter"], ["voices", 0, 0.07, "converter"]];
const SITES = [
  { kind: "panic", where: "crates/iaf-ai/src/bfm.rs:214", stack: ["iaf_ai::bfm::Bfm::tick"] }, { kind: "panic", where: "crates/iaf-avionics/src/radar.rs:388" },
  { kind: "panic", where: "crates/iaf-flight/src/spool.rs:97" }, { kind: "crash_page", where: "gpu_device_lost" },
  { kind: "hang", where: "loading", step: "terrain" }, { kind: "hang", where: "in_flight" }, { kind: "unclean" },
];
const r1 = (x) => Math.round(x * 10) / 10;

export function sample() {
  const batches = [];
  for (let n = 0; n < 432; n++) {
    const id = uuid();
    const [os, os_ver] = pick(OSES);
    const mac = os === "macos";
    const gpu = mac ? pick([[GPUS[9], 7], [GPUS[10], 4]]) : pick(GPUS.filter((g) => g.vendor !== "apple").map((g) => [g, g.w]));
    const channel = pick([["release", 60], ["nightly", 31], ["local", 9]]);
    const first = pick([...Array(N_DAYS)].map((_, i) => [i, (i === 3 || i === 10 ? 3.2 : 1) * (1 + i * 0.04)]));
    const mons = pick([[1, 58], [2, 34], [3, 8]]);
    const [w, h] = mac ? [2880, 1864] : pick([[[1920, 1080], 46], [[2560, 1440], 27], [[3840, 2160], 9], [[1366, 768], 5], [[1920, 1200], 7], [[3440, 1440], 6]]);
    const hz = mac ? pick([[60, 5], [120, 5]]) : pick([[60, 48], [75, 6], [120, 6], [144, 22], [165, 11], [240, 7]]);
    const ram = gpu.igpu && !mac ? pick([[8, 35], [16, 55], [32, 10]]) : pick([[8, 8], [16, 46], [32, 35], [64, 11]]);
    const act = 0.18 + rnd() * 0.5;
    let lesson = 0, cday = 1, quit = false;
    const buildOf = (d) => (channel === "nightly" ? nightly[d] : channel === "local" ? nightly[Math.max(0, d - 1)] : relOf(d));
    // Setup, on the first day.
    const b0 = buildOf(first);
    const setup = [{ t: "setup_start", ts: tsOf(first, 400), channel, build: b0.build, version: b0.version, os, os_ver, cpu_cores: 8, ram_gb: ram, disk_gb: 200 }];
    let tot = 60;
    const optional = [];
    let outcome = "done";
    for (const [step, mb, fail, error] of STEPS) {
      const opt = step === "scenery" || step === "voices";
      if (opt && rnd() < 0.35) continue;
      if (opt) optional.push(step);
      const failed = rnd() < fail;
      const mbit = Math.round(Math.exp(1.6 + rnd() * 4.2));
      const sec = Math.round((mb ? (mb * 8) / mbit : 60 + rnd() * 400) * (0.9 + rnd() * 0.3));
      tot += sec;
      if (failed) outcome = "failed";
      setup.push({ t: "setup_step", ts: tsOf(first, 400 + Math.round(tot / 60)), channel, step, outcome: failed ? "failed" : "done", sec, dl_mb: mb, ...(mb ? { mbit } : {}), retries: 0, error: failed ? error : null });
    }
    setup.push({ t: "setup_run", ts: tsOf(first, 400 + Math.round(tot / 60)), channel, optional, total_sec: tot, outcome });
    batches.push({ v: 1, id, game: "modern-iaf", events: setup });
    for (let d = first; d < N_DAYS; d++) {
      if (d > first && rnd() > act) continue;
      const b = buildOf(d);
      let min = 600 + Math.floor(rnd() * 600);
      const ev = [{
        t: "start", ts: tsOf(d, min), channel, build: b.build, version: b.version, os, os_ver, lang: pick([["en", 6], ["he", 4]]), cpu_cores: 8, ram_gb: ram,
        gpu: gpu.name, gpu_vendor: gpu.vendor, gpu_type: gpu.igpu ? "integrated" : "discrete", api: mac ? "metal" : "vulkan", api_ver: "1.3.274", renderer: "forward_plus",
        mon: [...Array(mons)].map((_, i) => ({ w: i ? 1920 : w, h: i ? 1080 : h, hz: i ? 60 : hz, sc: 1, on: i === 0 })), ui_scale: 1,
      }];
      const nf = pick([[0, 1], [1, 4], [2, 3], [3, 1.5]]);
      for (let f = 0; f < nf; f++) {
        const preset = gpu.base < 50 ? pick([["laptop", 8], ["balanced", 2]]) : gpu.base < 95 ? pick([["laptop", 3], ["balanced", 6], ["high", 2]]) : pick([["balanced", 2], ["high", 6], ["everything", 4]]);
        const fps50 = gpu.base * PF[preset] * (0.85 + rnd() * 0.3), spiky = gpu.igpu ? 1.25 : 1;
        const p50 = 1000 / fps50, p95 = p50 * (1.3 + rnd() * 0.35) * spiky, p99 = p95 * (1.25 + rnd() * 0.5) * spiky;
        const busy = p95 * (1.25 + rnd() * 0.4), st = p95 * (1.1 + rnd() * 0.3), cruise = p95 * (0.85 + rnd() * 0.12);
        let kind = "free", mission = 2019, result = "pass", why = {};
        if (!quit && lesson < LESSONS.length && rnd() < 0.7) {
          kind = "training";
          mission = LESSONS[lesson] + (n % 10 < 6 ? 0 : n % 10 < 8 ? -1 : 1);
          result = rnd() < LPASS[lesson] ? "pass" : pick([["fail", 3], ["quit", 2]]);
          why = whyOf(lesson, result, n);
          if (result === "pass") lesson++;
          else if (rnd() < 0.3) quit = true;
        } else if (lesson >= 3 && cday <= 8 && rnd() < 0.75) {
          kind = "campaign";
          const ok = rnd() < 0.8 - cday * 0.03;
          ev.push({ t: "campaign", ts: tsOf(d, (min += 20)), channel, id: "epic_fury", day: cday, result: ok ? "day_done" : pick([["day_failed", 3], ["left", 1]]) });
          if (ok) cday++;
        }
        const ph = (ms) => ({ fps: r1(1000 / ms), p50: r1(p50), p95: r1(ms) });
        ev.push({
          t: "flight", ts: tsOf(d, (min += 25)), channel, mission, kind, jet: kind === "training" ? { 1: "f16d", 2: "f16i", 3: "f35i" }[mission % 10] : "f16i", result, ...why, min: 24, load_ms: 4200, fps: r1(fps50 * 0.97),
          ft_ms: { p50: r1(p50), p95: r1(p95), p99: r1(p99), max: r1(p99 * 2) }, phase: { start: ph(st), cruise: ph(cruise), busy: ph(busy) },
          stalls: Math.round(rnd() * rnd() * (gpu.igpu ? 4 : 1.5)), hangs: 0, settings: { preset, clouds: preset !== "laptop" },
        });
      }
      let cr = 0.018 + (gpu.igpu ? 0.012 : 0);
      if (channel === "nightly" && d === BAD) cr += 0.3;
      if (rnd() < cr) {
        const site = channel === "nightly" && d === BAD && rnd() < 0.85 ? SITES[0] : pick([[SITES[1], 2], [SITES[2], 1.2], [SITES[3], gpu.vendor === "intel" ? 4 : 0.6], [SITES[4], 1.8], [SITES[5], 1], [SITES[6], 2]]);
        ev.push({ t: "crash", ts: tsOf(d, (min += 5)), channel, ...site, minutes_in: 12 });
      }
      ev.push({ t: "screens", ts: tsOf(d, min + 1), channel, opened: { hangar: 2, missions: nf } });
      batches.push({ v: 1, id, game: "modern-iaf", events: ev });
    }
  }
  return batches;
}

export async function seed(base) {
  const batches = sample();
  for (let i = 0; i < batches.length; i += 16) {
    await Promise.all(
      batches.slice(i, i + 16).map(async (b, j) => {
        const r = await fetch(`${base}/v1/batch`, { method: "POST", body: JSON.stringify(b), headers: { "x-dev-key": `seed${i + j}` } });
        if (r.status !== 204) throw new Error(`${r.status} ${await r.text()}: ${JSON.stringify(b).slice(0, 300)}`);
      }),
    );
  }
  return batches.length;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) console.log(`${await seed(process.argv[2] || "http://127.0.0.1:8787")} batches sent`);
