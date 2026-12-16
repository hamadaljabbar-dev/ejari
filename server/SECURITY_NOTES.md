# Supabase advisor notes (reviewed 2026-11-30)

All 35 `public` tables have RLS enabled. The embedded key in the web app is the **anon** key only.

Findings the linter reports that are **intentional**:

| Lint | Why it is fine |
|---|---|
| `rls_enabled_no_policy` on `otp`, `login_fail`, `ai_usage`, `promo_try`, `pstats`, `push_kv`, `ss_sent`, `track_seen`, `wm_sent`, `wr_sent` | Internal tables touched only by Edge Functions / SECURITY DEFINER functions. No policy = no direct client access (deny by default). |
| `security_definer_view` on `props_public`, `wants_public` | These views deliberately hide private phone numbers (private-family listings, housing requests). Switching to `security_invoker` would break that. |
| SECURITY DEFINER functions executable by `anon` / `authenticated` | App RPCs with fixed `search_path`, internal auth checks (`my_phone()`, `is_staff()`), and rate limits (`check_promo`: 10 tries/hour). Revoking `EXECUTE` from `anon` could break RLS policies that call the helpers. |
| `unused_index` | Tables are still tiny; indexes will be used as data grows. |

Manual items (cannot be changed from SQL):
- **Auth → Password security → Leaked password protection**: enable in the Supabase dashboard.

## 2027-01-03 public profile read path

- Added `public.public_profiles_list` for anonymous profile display. It returns only phone, username, display name, a validated HTTPS photo URL, and the verified badge, and only for unbanned users with an approved, active listing. Result pages are capped at 1,000 rows.
- The RPC is executable by `anon` and `authenticated`, but not `PUBLIC`; the raw `profiles` table remains unreadable to `anon`. Do not grant anonymous SELECT on the raw table.
- The guest client fallback and Cloudflare `/api/pub` cache now use the RPC. The cache validates the RPC response against an explicit field allowlist before caching it.
- Applied and permission-checked on the isolated `load-test-10k` Supabase branch. Production database and public deployment were not changed.
- Capacity caveat: this change prevents exposing private profile fields and reduces anonymous profile reads. It does not prove 10,000 simultaneous users. The earlier direct-read ramp reached 500 requests with all responses successful, but a full mixed authenticated, Realtime, messaging, and Edge Function load test is still needed before claiming that target.

## 2027-01-04 bounded public listing RPC

- Added `public.public_props_list`, a bounded RPC over the existing `props_public` view. It keeps the view's listing visibility rules while allowing the view's ban-check helper to run without granting anonymous SELECT on raw profiles.
- Updated the app and `/api/pub` cache to use this RPC when loading listings; both listing and profile RPC reads cap pages at 1,000 rows. Cloudflare response validation rejects unexpected columns.
- The branch API originally returned HTTP 401 for `props_public` with `permission denied for table profiles`; the RPC now returns a successful bounded response without adding raw profile table grants. Verified on `load-test-10k` only.
- The isolated branch load test was seeded with 1,000 synthetic listings and cleaned afterward. At 100 virtual users, the warmed run completed 402 requests with 0 errors and 686 ms p95. At 500, it stopped at 1,724 requests, 15.2% client-observed errors, and 13.9 s p95. The runner reported proxy errors and timeouts; branch Edge logs showed only HTTP 200s, with p95 upstream time 2.6–2.9 s and p95 total origin time 5.1–5.4 s. This run is inconclusive about the runner's 502 source, but the slow Supabase timings are a concern. It did not reach 1,000 or 10,000 users.
- Reproduction assets: `tests/load_staging_seed.sql`, `tests/load_staging.py`, and `tests/load_staging_cleanup.sql`. This covers public read traffic only. Authenticated messaging and Realtime capacity remain untested.

## 2027-01-05 public home bundle and rating privacy

- Added `public.public_ratings_list`, returning only rating property ID, score, and comment to anonymous callers; an authenticated caller receives their own author phone only on their own rating. It only includes ratings for visible listings. Anonymous raw SELECT on `ratings` remains denied.
- Removed `vip_ads` from the guest bundle because the table stores phone numbers and payment amounts and is not rendered by the app. This also prevents it from failing the all-or-nothing public home bundle.
- The first 100-user run exposed statement timeouts in the ratings-to-listings lookup. `20270106_optimize_public_ratings.sql` now joins through the listing primary key and adds a ratings `(pid,id)` index. After that change, the isolated branch returned all five guest read paths successfully at 100 VUs: 601 requests, zero errors, p95 956 ms.
- At 500 VUs, the load generator saw 2,755 requests, 58.7% proxy/HTTP 502/timeout failures, and 15.3 s p95. Supabase Edge logs recorded successful requests with p95 upstream time 2.3–2.5 s; no Postgres statement timeouts remained. The sandbox HTTP proxy prevents attributing every failed request, and the service latency is still above target. The test stopped at 500; 1,000–10,000 VUs, auth, messaging, and Realtime were not tested.
- Temporary listings and ratings were deleted from staging; verification found zero remaining fixture rows. No production database or deployment was changed.
