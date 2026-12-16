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
