// The repository's open issues and pull requests, asked of GitHub's public API by the viewer's browser without a login,
// so GitHub's hourly limit counts on the viewer's own address. The last good list is kept in localStorage. Titles and
// names are other people's text: shown as text only, and links are built from the number.
import { GITHUB } from "../../src/config.ts";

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

type Kept = Github & { tried: number };

const KEY = "open-issues";
const PROJECT = new Set(["OWNER", "MEMBER", "COLLABORATOR"]);
const NO_ANSWER = "GitHub did not answer";

// A reload or a closed page cuts a running request, and some browsers report that as a failed one before the page goes.
let leaving = false;
globalThis.addEventListener?.("beforeunload", () => (leaving = true));
globalThis.addEventListener?.("pageshow", () => (leaving = false));

export async function github(now: number = Date.now()): Promise<Github> {
  const kept = read(now);
  // A try that was cut before it finished, with nothing from before it, leaves no result: ask again.
  if (kept && (kept.items || kept.error) && now >= kept.tried && now - kept.tried < GITHUB.freshMinutes * 60_000) return kept;
  const last = { items: kept?.items ?? null, more: kept?.more ?? false, at: kept?.at ?? null };
  // Written before asking, so a reload or a second tab does not ask again while this try runs.
  write({ ...last, error: kept?.error ?? null, tried: now });
  let next: Kept;
  try {
    next = { ...(await load(kept?.items ?? [])), at: new Date(now).toISOString(), error: null, tried: now };
  } catch (e) {
    if (leaving) return { ...last, error: null };
    next = { ...last, error: e instanceof Refused ? `GitHub answered ${e.status}` : NO_ANSWER, tried: now };
  }
  write(next);
  return next;
}

// Storage that is blocked, full or damaged reads as nothing kept.
function read(now: number): Kept | null {
  try {
    const k: Kept | null = JSON.parse(localStorage.getItem(KEY) ?? "null");
    if (typeof k?.tried !== "number") return null;
    const good = Array.isArray(k.items) && k.at && now - Date.parse(k.at) <= GITHUB.keepDays * 86_400_000;
    return good ? k : { ...k, items: null, more: false, at: null };
  } catch {
    return null;
  }
}

function write(k: Kept): void {
  try {
    localStorage.setItem(KEY, JSON.stringify(k));
  } catch {}
}

class Refused extends Error {
  status: number;
  constructor(status: number) {
    super();
    this.status = status;
  }
}

async function get(path: string): Promise<{ rows: any[]; more: boolean }> {
  const r = await fetch(`https://api.github.com/repos/${GITHUB.repo}/${path}`, {
    headers: { accept: "application/vnd.github+json" },
    referrerPolicy: "no-referrer",
    credentials: "omit",
    signal: AbortSignal.timeout(GITHUB.timeoutMs),
  });
  if (!r.ok) throw new Refused(r.status);
  const rows = await r.json();
  if (!Array.isArray(rows)) throw new Error("not a list");
  return { rows, more: /rel="next"/.test(r.headers.get("link") ?? "") };
}

async function load(before: GithubItem[]): Promise<{ items: GithubItem[]; more: boolean }> {
  const { rows, more } = await get("issues?state=open&per_page=100");
  const items = rows.map((r): GithubItem => {
    if (!Number.isSafeInteger(r.number)) throw new Error("no number");
    return {
      number: r.number,
      title: String(r.title),
      author: String(r.user?.login ?? "ghost"),
      bot: r.user?.type === "Bot",
      pr: Boolean(r.pull_request),
      created: String(r.created_at),
      updated: String(r.updated_at),
      comments: Number(r.comments) || 0,
      reply: PROJECT.has(r.author_association) ? "own" : !r.pull_request && !r.comments ? "no" : "unknown",
    };
  });
  // Replies are read again only for an item that changed, so a quiet repository costs one request a try.
  const ask: GithubItem[] = [];
  for (const i of items) {
    if (i.reply !== "unknown") continue;
    const b = before.find((x) => x.number === i.number && x.updated === i.updated);
    if (b && b.reply !== "unknown") i.reply = b.reply;
    else ask.push(i);
  }
  await Promise.all(ask.slice(0, GITHUB.lookups).map(async (i) => (i.reply = await reply(i))));
  return { items, more };
}

// A comment by the project, or on a pull request also a review. ponytail: reads the first 100 of each; past that
// without a hit it says "unknown".
async function reply(i: GithubItem): Promise<GithubItem["reply"]> {
  const paths = [...(i.comments ? [`issues/${i.number}/comments?per_page=100`] : []), ...(i.pr ? [`pulls/${i.number}/reviews?per_page=100`] : [])];
  try {
    const got = await Promise.all(paths.map((p) => get(p)));
    if (got.some((g) => g.rows.some((r) => PROJECT.has(r.author_association)))) return "yes";
    return got.some((g) => g.more) ? "unknown" : "no";
  } catch {
    return "unknown";
  }
}
