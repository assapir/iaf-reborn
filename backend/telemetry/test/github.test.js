// The dashboard's open issues (dashboard/src/github.ts) with a made-up GitHub and localStorage: nothing leaves.
import { test } from "node:test";
import assert from "node:assert/strict";

const on = {};
globalThis.addEventListener = (type, run) => (on[type] = run);
const { github } = await import("../dashboard/src/github.ts");

// `routes` answers by path, `down` refuses everything with that status, `asked` is what was requested.
let routes = {}, down = 0, asked = [];
globalThis.fetch = async (url, init) => {
  const path = url.replace("https://api.github.com/repos/assapir/iaf-reborn/", "").split("?")[0];
  asked.push({ path, ...init });
  const body = routes[path];
  const status = down || (body ? 200 : 404);
  return new Response(JSON.stringify(down ? { message: "secret upstream text" } : body), { status });
};
const stored = new Map();
globalThis.localStorage = { getItem: (k) => stored.get(k) ?? null, setItem: (k, v) => stored.set(k, v) };

const T0 = Date.parse("2026-12-23T00:00:00Z");
const open = async (laterMin) => {
  asked = [];
  const r = await github(T0 + laterMin * 60_000);
  return { ...r, asked: asked.map((a) => a.path) };
};
const issue = (number, x = {}) => ({
  number, title: `t${number}`, user: { login: "player", type: "User" }, created_at: "2026-12-16T02:18:42Z", updated_at: "2026-12-16T02:18:42Z",
  comments: 0, author_association: "NONE", html_url: "javascript:alert(1)", body: "long", ...x,
});

test("a 403 with no list: says so, and waits its five minutes", async () => {
  stored.clear();
  down = 403;
  let r = await open(0);
  assert.deepEqual([r.items, r.at, r.error, r.asked], [null, null, "GitHub answered 403", ["issues"]]);
  down = 0;
  r = await open(4);
  assert.deepEqual([r.items, r.error, r.asked], [null, "GitHub answered 403", []]);
});

test("list, replies, throttle, request headers", async () => {
  stored.clear();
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
  let r = await open(0);
  assert.deepEqual([r.error, r.more], [null, false]);
  assert.deepEqual(r.items.map((i) => [i.number, i.pr, i.bot, i.reply]), [
    [9, false, false, "no"], [8, false, false, "yes"], [7, false, false, "no"], [6, true, true, "no"], [5, true, false, "yes"], [4, false, false, "own"], [3, false, false, "unknown"],
  ]);
  assert.equal(r.items[6].author, "ghost");
  assert.ok(!JSON.stringify(r.items).includes("javascript:"));
  const q = asked[0];
  assert.deepEqual([q.referrerPolicy, q.credentials, q.headers], ["no-referrer", "omit", { accept: "application/vnd.github+json" }]);
  const at = r.at;

  r = await open(4);
  assert.deepEqual([r.items.length, r.at, r.asked], [7, at, []]);
  // Past five minutes: the list again, and replies only for what changed or is not known yet.
  routes.issues[2] = issue(7, { comments: 2, updated_at: "2026-12-17T00:00:00Z" });
  routes["issues/7/comments"].push({ author_association: "MEMBER" });
  r = await open(6);
  assert.deepEqual(r.asked.sort(), ["issues", "issues/3/comments", "issues/7/comments"]);
  assert.deepEqual([r.items[1].reply, r.items[2].reply], ["yes", "yes"]);
});

test("the last good list is kept when GitHub does not answer, for 30 days", async () => {
  stored.clear();
  routes = { issues: [issue(1)] };
  down = 0;
  const good = (await open(0)).at;
  down = 403;
  let r = await open(180);
  assert.deepEqual([r.items.length, r.at, r.error], [1, good, "GitHub answered 403"]);
  assert.ok(!JSON.stringify(r).includes("secret"));
  r = await open(31 * 1440);
  assert.deepEqual([r.items, r.at, r.error], [null, null, "GitHub answered 403"]);

  down = 0;
  routes = { issues: [] };
  r = await open(32 * 1440);
  assert.deepEqual([r.items, r.error], [[], null]);
  routes = { issues: { message: "not a list" } };
  r = await open(33 * 1440);
  assert.deepEqual([r.items, r.error], [[], "GitHub did not answer"]);
});

test("damaged storage reads as nothing kept; a second open during a try shows the kept list and asks nothing", async () => {
  stored.set("open-issues", "not json");
  down = 0;
  routes = { issues: [issue(1)] };
  assert.equal((await open(0)).items.length, 1);
  asked = [];
  const [a, b] = await Promise.all([github(T0 + 6 * 60_000), github(T0 + 6 * 60_000)]);
  assert.deepEqual([a.error, b.error, b.items.length, asked.length], [null, null, 1, 1]);
});

test("a request cut by a reload or a closed page is no failed answer", async () => {
  const answering = globalThis.fetch;
  // The page goes while the request runs: it never finishes.
  stored.clear();
  globalThis.fetch = () => new Promise(() => {});
  github(T0);
  globalThis.fetch = answering;
  routes = { issues: [issue(1)] };
  let r = await open(1);
  assert.deepEqual([r.items.length, r.error, r.asked], [1, null, ["issues"]]);
  // A browser that rejects the cut request before the page goes.
  stored.clear();
  globalThis.fetch = async () => {
    on.beforeunload();
    throw new TypeError("NetworkError");
  };
  assert.equal((await github(T0)).error, null);
  on.pageshow();
  globalThis.fetch = answering;
  r = await open(1);
  assert.deepEqual([r.items.length, r.error, r.asked], [1, null, ["issues"]]);
  // A network error on a page that stays is one.
  stored.clear();
  globalThis.fetch = async () => {
    throw new TypeError("NetworkError");
  };
  assert.equal((await github(T0)).error, "GitHub did not answer");
  globalThis.fetch = answering;
});
