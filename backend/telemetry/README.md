# Modern IAF telemetry server

The Cloudflare Worker behind `t.moderniaf.fly` ([the plan](../../modern-iaf/docs/telemetry-plan.md) §5):

| path | what |
|---|---|
| `POST /v1/batch` | a batch of events, checked against `schema/events.schema.json`; 204 stored, 400 refused whole, 413 over 16 KB, 429 over the rate limit |
| `POST /v1/delete` | `{"v":1,"id":"<install id>"}` (`schema/delete.schema.json`): deletes every stored event of that id; 204 |
| `GET /api/summary` | the dashboard's aggregates (`src/aggregates.ts`); only through Cloudflare Access |
| `/dashboard/` | the React dashboard (`dashboard/`), static files |

A daily cron (03:17 UTC) folds raw events past 90 days (crashes past 180) into the `daily` table, which holds no
install id. The thresholds of the dashboard's rules are in `src/config.ts`. The D1 tables are in `migrations/`.

## Work on it locally

Nothing here touches the Cloudflare account.

```sh
cd backend/telemetry
npm ci
npm test                        # the schema's samples, then the Worker under a local wrangler dev
npm run dev                     # http://127.0.0.1:8787/dashboard/, local D1, /api open (DEV=1)
npm run seed                    # in a second shell: the A175 mock's sample installs, sent as real batches
npm run types                   # after a schema change: regenerates src/events.d.ts and src/delete.d.ts
npm run names                   # after a mission or jet change in modern-iaf/data: regenerates src/names.json
```

The open issues at the top of the local dashboard are the real ones. The tests use a made-up GitHub.

A change to `schema/` is a change to the game's side too: the game's Rust types and its test read the same files. Deploy
the server before a game that sends a new field: a server refuses a batch with a field it does not know (400). A
flight's `why` is safe either way: the server drops a value it does not know, and the game sends a refused batch once
more without it.

## The live server

The Worker runs at `https://t.moderniaf.fly` on D1 database `moderniaf-telemetry` (its id in `wrangler.toml`).
`/v1/batch` and `/v1/delete` take requests, and every game build sends there after the player's Send (since 10 Dec
2026). `/dashboard` and `/api` are behind the Access application (step 3, done 10 Dec 2026): without the
maintainer's login they redirect to the Access login, and the Worker checks the Access token against `ACCESS_TEAM`
and `ACCESS_AUD` in `wrangler.toml`.

## Deploy (the maintainer, by hand)

Run every `wrangler` command as `env -u CLOUDFLARE_API_TOKEN npx wrangler …` (and `env -u CLOUDFLARE_API_TOKEN npm run
deploy`), so the logged-in account is used.

1. `npx wrangler d1 create moderniaf-telemetry`, and write the `database_id` it prints into `wrangler.toml` (done).
2. `npx wrangler d1 migrations apply DB --remote` creates the tables (done; again after a new migration).
3. Cloudflare Access, in the Cloudflare dashboard (done):
   1. Zero Trust, Access, Applications, Add an application, Self-hosted.
   2. Name `telemetry dashboard`. Add two public hostnames: `t.moderniaf.fly` with path `dashboard`, and
      `t.moderniaf.fly` with path `api`. Only these two paths: Access on the whole host would stop the game's
      `/v1/` requests.
   3. Add a policy: action Allow, include Emails, the maintainer's login. Save.
   4. Open the application, Overview: copy the Application Audience (AUD) Tag into `ACCESS_AUD` in `wrangler.toml`.
   5. Zero Trust, Settings, Team name and domain: copy `<team>` of `<team>.cloudflareaccess.com` into
      `ACCESS_TEAM`.
   6. Deploy again (step 4). Values typed into the Worker's settings in the dashboard are replaced at the next deploy.
4. `npm run deploy` builds the dashboard and deploys the Worker. The custom domain `t.moderniaf.fly` and its DNS
   record are made by the deploy (`routes` in `wrangler.toml`).
5. Test it:

   ```sh
   curl -i -X POST --data-binary @schema/samples/valid/crash.json https://t.moderniaf.fly/v1/batch   # 204
   curl -i -X POST -d '{"v":1,"id":"3f2b8c1e-9a4d-4e6f-8b2a-1c3d5e7f9a0b"}' https://t.moderniaf.fly/v1/delete  # 204
   curl -i https://t.moderniaf.fly/api/summary   # 403, or Access's login once step 3 is done; never data
   ```

   Then open `https://t.moderniaf.fly/dashboard/`, which asks for the Access login.
6. privacy.moderniaf.fly, in the Cloudflare dashboard for the zone `moderniaf.fly`:
   1. DNS, Records, Add record: type `AAAA`, name `privacy`, IPv6 `100::`, Proxied on.
   2. Rules, Redirect Rules, Create rule: when Hostname equals `privacy.moderniaf.fly`; then Dynamic, expression
      `concat("https://moderniaf.fly/privacy", http.request.uri.path)`, status 301, Preserve query string on. Deploy.
   3. Check: `curl -sI https://privacy.moderniaf.fly/` answers 301 to `https://moderniaf.fly/privacy/`.

   Email Routing forwards `privacy@moderniaf.fly` to the maintainer (a rule on the zone, its address verified).

Workers Logs stay off (`[observability]` in `wrangler.toml`), and there is no `workers.dev` or preview URL.

## The open issues

The dashboard page asks `https://api.github.com` itself (`dashboard/src/github.ts`), without a login, so GitHub's limit
of 60 requests an hour counts on the viewer's own address. It asks for the list at most once in 5 minutes (`GITHUB` in
`src/config.ts`), and for comments and reviews only of an item that changed. A request cut by a reload or a closed page is asked again. The browser keeps the last good list for up
to 30 days (`localStorage`). When GitHub does not answer, the dashboard shows that list with its age, or an error when
there is no list.

The requests carry no referrer, cookie or telemetry data. The page's Content-Security-Policy (`dashboard/index.html`)
lets it connect to its own host and `https://api.github.com` only. Cloudflare Access covers `/dashboard` and `/api`
as in step 3.
