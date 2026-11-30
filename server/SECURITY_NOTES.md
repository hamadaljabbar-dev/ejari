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
