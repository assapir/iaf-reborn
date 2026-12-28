// The dashboard's data: what GET /api/summary answers (telemetry-plan.md §5.7). Shared by the Worker and the
// React app. Frame times are milliseconds; the app shows them as FPS (1000 / ms).

export type Channel = "release" | "nightly" | "local";
export type Phase = "start" | "cruise" | "busy";
export type Pairs = [string, number][];

export interface Insight {
  rule: "slowGpu" | "crashSite" | "worseBuild" | "funnelDrop" | "setupJump";
  text: string;
  chart: "perf" | "crashes" | "funnels" | "setup"; // the section the sentence links to
  score: number;
  build?: string; // worseBuild: the build it names
}

export interface GpuStats {
  gpu: string;
  preset: string;
  n: number;
  p50: number;
  p95: number;
  p99: number;
  busy: number;
  stalls: number;
}

export interface FunnelStep {
  l: string;
  m?: number; // the course: the mission's number
  n: number; // installs that started this step
  p: number; // installs that passed it
}

// A lesson's flights without a pass, by their reason in plain words, the most frequent first.
export interface LessonFails {
  l: string;
  m: number;
  n: number; // all of them
  why: Pairs;
}

export interface Summary {
  days: string[]; // the range, oldest first, as 2026-12-07
  channels: Channel[];
  builds: { build: string; version: string }[];
  oses: string[];
  releases: { version: string; day: string }[];
  worseBuild: { build: string; version: string; day: string } | null;
  players: ({ day: string; installs: number } & Partial<Record<Channel, number>>)[];
  kpi: {
    active: number;
    activeWeekBefore: number | null;
    newInstalls: number;
    installs: number;
    flights: number;
    sessions: number;
    crashes: number;
    crashFree: number; // per cent
    p95: number | null; // the median flight's p95 frame time
  };
  presets: string[];
  gpus: GpuStats[]; // one per card and preset
  integrated: string[]; // the cards that reported gpu_type integrated
  hist: Record<Phase, Pairs>; // flights per p95 frame-time bucket
  crashDays: { day: string; crashes: number; hangs: number }[];
  worstBuilds: { build: string; version: string; sessions: number; per100: number }[];
  sites: { where: string; kind: string; n: number; builds: number; last: string }[];
  course: { jet: string; steps: FunnelStep[]; fails: LessonFails[] }[]; // the most players first; "Other" (unknown missions) last
  campaign: { id: string; steps: FunnelStep[] };
  setup: {
    steps: { step: string; n: number; failed: number; error: string | null }[];
    runMedianSec: number | null;
    runP90Sec: number | null;
    downloadMbMedian: number | null;
    speeds: Pairs;
  };
  machines: { os: Pairs; monitors: Pairs; ram: Pairs; res: Pairs; hz: Pairs };
  insights: Insight[];
}

export const PRESET_ORDER = ["laptop", "balanced", "high", "everything", "custom"]; // shared/util/pref_choices.gd
export const FT_BUCKETS: [number, string][] = [
  [16.7, "≤16.7"],
  [20, "16.7–20"],
  [25, "20–25"],
  [33.3, "25–33"],
  [50, "33–50"],
  [Infinity, "50+"],
];
export const SPEED_BUCKETS: [number, string][] = [
  [10, "<10"],
  [25, "10–25"],
  [50, "25–50"],
  [100, "50–100"],
  [250, "100–250"],
  [Infinity, "250+"],
];
