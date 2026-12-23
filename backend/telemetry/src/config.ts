// Every threshold of the dashboard's rules and the server's limits, in one place (telemetry-plan.md §5.2, §5.4, §5.7).

export const LIMITS = {
  bodyBytes: 16 * 1024, // the largest batch (§5.2)
  futureMinutes: 24 * 60, // an event stamped further ahead than this is refused
  rawDays: 90, // raw events, then folded into daily counts (§5.4)
  crashDays: 180, // crash events
  maxRangeDays: 90, // the dashboard's widest range
};

// The open issues and pull requests (dashboard/src/github.ts). GitHub allows 60 requests an hour per IP without a login.
export const GITHUB = {
  repo: "assapir/iaf-reborn",
  freshMinutes: 5, // between two tries, a failed one included
  keepDays: 30, // the last good copy, for when GitHub does not answer
  timeoutMs: 8000,
  lookups: 15, // items whose replies are read in one try (two requests each at most, of the viewer's 60 an hour)
};

export const DASHBOARD = {
  spotlightGpu: "Iris(R) Xe", // the weak-GPU target the spotlight card follows (a substring of the model name)
  minFlightsPerCard: 3, // a card / preset pair needs this many flights to be drawn
  minSessionsPerBuild: 8, // a build needs this many sessions for the worst-builds list
};

// Each rule that fires becomes one sentence; the highest score is the headline. score = weight × how far past the
// threshold, so the weights rank the rules against each other.
export const INSIGHTS = {
  slowGpu: { p95Fps: 30, minFlights: 5, weight: 1.0 },
  crashSite: { share: 0.15, minCrashes: 10, weight: 1.2 },
  worseBuild: { crashRatio: 2, crashExtraPer100: 5, fpsRatio: 0.85, minSessions: 20, weight: 1.5 },
  funnelDrop: { minPlayers: 10, weight: 0.6 },
  setupJump: { extraRate: 0.03, ratio: 2, minRuns: 10, weight: 0.9 },
};
