// GET /api/github: the repository's open issues and pull requests, from GitHub's public API. Kept in the Worker's cache
// (a named one, which no URL serves), apart from the telemetry in D1.
import type { Github, GithubItem } from "./aggregates";
import { GITHUB } from "./config";

type Kept = Github & { tried: number };
type Opts = { api: string; token?: string };

const KEY = "https://t.moderniaf.fly/api/github";
const PROJECT = new Set(["OWNER", "MEMBER", "COLLABORATOR"]);

export async function github(opts: Opts, now: number): Promise<Github> {
  const cache = await caches.open("github");
  const kept = await (await cache.match(KEY))?.json<Kept>();
  if (kept && now - kept.tried < GITHUB.freshMinutes * 60_000) return shown(kept);
  let next: Kept;
  try {
    next = { ...(await load(opts, kept?.items ?? [])), at: new Date(now).toISOString(), error: null, tried: now };
  } catch (e) {
    const error = e instanceof Refused ? `GitHub answered ${e.status}` : "GitHub did not answer";
    next = { items: kept?.items ?? null, more: kept?.more ?? false, at: kept?.at ?? null, error, tried: now };
  }
  await cache.put(KEY, new Response(JSON.stringify(next), { headers: { "cache-control": `max-age=${GITHUB.keepDays * 86_400}` } }));
  return shown(next);
}

const shown = ({ items, more, at, error }: Kept): Github => ({ items, more, at, error });

class Refused extends Error {
  constructor(readonly status: number) {
    super();
  }
}

async function get(opts: Opts, path: string): Promise<{ rows: any[]; more: boolean }> {
  const headers: Record<string, string> = { accept: "application/vnd.github+json", "user-agent": "issue-list" };
  if (opts.token) headers.authorization = `Bearer ${opts.token}`;
  const r = await fetch(`${opts.api}/repos/${GITHUB.repo}/${path}`, { headers, signal: AbortSignal.timeout(GITHUB.timeoutMs) });
  if (r.status === 401 && opts.token) {
    opts.token = undefined; // expired or wrong: the public API answers without it, for this whole try
    return get(opts, path);
  }
  if (!r.ok) throw new Refused(r.status);
  const rows = await r.json();
  if (!Array.isArray(rows)) throw new Error("not a list");
  return { rows, more: /rel="next"/.test(r.headers.get("link") ?? "") };
}

async function load(opts: Opts, before: GithubItem[]): Promise<{ items: GithubItem[]; more: boolean }> {
  const { rows, more } = await get(opts, "issues?state=open&per_page=100");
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
  await Promise.all(ask.slice(0, GITHUB.lookups).map(async (i) => (i.reply = await reply(opts, i))));
  return { items, more };
}

// A comment by the project, or on a pull request also a review. ponytail: reads the first 100 of each; past that
// without a hit it says "unknown".
async function reply(opts: Opts, i: GithubItem): Promise<GithubItem["reply"]> {
  const paths = [...(i.comments ? [`issues/${i.number}/comments?per_page=100`] : []), ...(i.pr ? [`pulls/${i.number}/reviews?per_page=100`] : [])];
  try {
    const got = await Promise.all(paths.map((p) => get(opts, p)));
    if (got.some((g) => g.rows.some((r) => PROJECT.has(r.author_association)))) return "yes";
    return got.some((g) => g.more) ? "unknown" : "no";
  } catch {
    return "unknown";
  }
}
