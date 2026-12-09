-- Modern IAF telemetry (modern-iaf/docs/telemetry-plan.md §5.3, §5.4). No IP, user agent, country or time zone.

-- One row per event, kept 90 days (crashes 180), then folded into daily.
CREATE TABLE events (
  h TEXT PRIMARY KEY,           -- SHA-256 of the install id and the event: a batch sent twice adds nothing
  id TEXT NOT NULL,             -- the install id
  ts TEXT NOT NULL,             -- UTC to the minute, 2026-12-07T14:32Z
  day TEXT NOT NULL,            -- 2026-12-07
  t TEXT NOT NULL,              -- the event's type
  channel TEXT NOT NULL,
  build TEXT NOT NULL DEFAULT '', -- from the install's latest start (setup_start for setup events)
  os TEXT NOT NULL DEFAULT '',    -- os and os_ver, same source
  gpu TEXT NOT NULL DEFAULT '',   -- the start's gpu
  data TEXT NOT NULL            -- the event as received
);
CREATE INDEX events_id ON events (id, t, ts);
CREATE INDEX events_day ON events (t, day);

-- Daily counts with no install id, kept. k / v is the counted dimension ('' / '' counts the events themselves).
CREATE TABLE daily (
  day TEXT NOT NULL,
  t TEXT NOT NULL,
  channel TEXT NOT NULL,
  build TEXT NOT NULL,
  os TEXT NOT NULL,
  gpu TEXT NOT NULL,
  k TEXT NOT NULL,
  v TEXT NOT NULL,
  n INTEGER NOT NULL,
  PRIMARY KEY (day, t, channel, build, os, gpu, k, v)
);
