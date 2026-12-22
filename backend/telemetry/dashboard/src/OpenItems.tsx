// The open issues and pull requests, above the dashboard and apart from its filters (GET /api/github).
import { useEffect, useState } from "react";
import type { Github, GithubItem } from "../../src/aggregates";
import { GITHUB } from "../../src/config";

const REPO = `https://github.com/${GITHUB.repo}`;
const REPLY: Record<GithubItem["reply"], string> = { yes: "Replied", no: "No reply", own: "Ours", unknown: "Reply not checked" };
const waits = (i: GithubItem) => i.reply === "no" && !i.bot;
const age = (iso: string) => {
  const min = Math.max(0, Math.floor((Date.now() - Date.parse(iso)) / 60_000));
  return min < 60 ? `${min}\u00a0min` : min < 2880 ? `${Math.floor(min / 60)}\u00a0h` : `${Math.floor(min / 1440)}\u00a0days`;
};
const Out = ({ to, children }: { to: string; children: React.ReactNode }) => (
  <a href={REPO + to} target="_blank" rel="noopener noreferrer">
    {children}
  </a>
);

export function OpenItems() {
  const [g, setG] = useState<Github | null>(null);
  useEffect(() => {
    fetch("/api/github")
      .then((r) => r.json())
      .then(setG)
      .catch(() => setG({ items: null, more: false, at: null, error: "The dashboard's server did not answer" }));
  }, []);

  const items = g?.items && [...g.items].sort((a, b) => Number(waits(b)) - Number(waits(a)));
  const waiting = items ? items.filter(waits).length : 0;
  return (
    <section id="open">
      <div className="sh">
        <h2>Open issues and pull requests</h2>
        {g?.at && items && (
          <p className="sub">
            {items.length > 0 && `${items.length}${g.more ? "+" : ""} open, ${waiting} waiting for a reply · `}checked {age(g.at)} ago
          </p>
        )}
      </div>
      <div className="card">
        {!g && <p className="sub">Loading…</p>}
        {g?.error && (
          <p className="down" role="alert">
            {g.error}. {items && g.at ? `This list is from ${age(g.at)} ago.` : "The open issues are not known."} <Out to="/issues">See them on GitHub</Out>
          </p>
        )}
        {items?.length === 0 && <p>No open issues or pull requests</p>}
        {!!items?.length && (
          <ul className="open">
            {items.map((i) => (
              <li key={i.number}>
                <span className={waits(i) ? "tag p" : "tag"}>{REPLY[i.reply]}</span>
                <div>
                  <Out to={`/${i.pr ? "pull" : "issues"}/${i.number}`}>
                    #{i.number} <bdi>{i.title}</bdi>
                  </Out>
                  <div className="sub">
                    {i.pr ? "Pull request" : "Issue"} · <bdi>{i.author}</bdi> · {age(i.created)} ago · {i.comments} comment{i.comments === 1 ? "" : "s"}
                  </div>
                </div>
              </li>
            ))}
          </ul>
        )}
      </div>
    </section>
  );
}
