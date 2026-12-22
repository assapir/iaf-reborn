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
  n: number; // installs that started this step
  p: number; // installs that passed it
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
  course: FunnelStep[];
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

// GET /api/github: the open issues and pull requests of the public repository. Titles and names are other people's
// text: shown as text only, and links are built from the number.
export interface GithubItem {
  number: number;
  title: string;
  author: string;
  bot: boolean; // opened by a bot (dependabot)
  pr: boolean;
  created: string;
  updated: string;
  comments: number;
  reply: "yes" | "no" | "own" | "unknown"; // has the project answered; "own" = the project opened it
}

export interface Github {
  items: GithubItem[] | null; // null: never fetched, with `error` saying why
  more: boolean; // over one page is open; only the newest are listed
  at: string | null; // when `items` was fetched
  error: string | null; // the latest try failed; `items` is then the last good copy
}
