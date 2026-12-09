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
```

A change to `schema/` is a change to the game's side too: the game's Rust types and its test read the same files.

## Deploy (the maintainer, by hand)

Run every `wrangler` command as `env -u CLOUDFLARE_API_TOKEN npx wrangler …`, so the logged-in account is used.

1. `npx wrangler d1 create moderniaf-telemetry`, and write the `database_id` it prints into `wrangler.toml`.
2. `npx wrangler d1 migrations apply DB --remote` creates the tables.
3. In Cloudflare Zero Trust, under Access, Applications, add a self-hosted application for `t.moderniaf.fly` with two
   paths, `dashboard` and `api`, and a policy that allows only the maintainer's login. Write the team's name (the
   `<team>` of `<team>.cloudflareaccess.com`) and the application's AUD tag into `ACCESS_TEAM` and `ACCESS_AUD` in
   `wrangler.toml`. Until both are set, `/api` answers 403.
4. `npm run deploy` builds the dashboard and deploys the Worker. The custom domain `t.moderniaf.fly` and its DNS
   record are made by the deploy (`routes` in `wrangler.toml`).
5. Test it:

   ```sh
   curl -i -X POST --data-binary @schema/samples/valid/crash.json https://t.moderniaf.fly/v1/batch   # 204
   curl -i -X POST -d '{"v":1,"id":"3f2b8c1e-9a4d-4e6f-8b2a-1c3d5e7f9a0b"}' https://t.moderniaf.fly/v1/delete  # 204
   curl -i https://t.moderniaf.fly/api/summary   # Access's login, not data
   ```

   Then open `https://t.moderniaf.fly/dashboard/`, which asks for the Access login.

Workers Logs stay off (`[observability]` in `wrangler.toml`), and there is no `workers.dev` or preview URL.
