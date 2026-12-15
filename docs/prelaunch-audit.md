# EJARI prelaunch review

Scope covers the local fix/prelaunch-security checkout starting at bb6c9b7 and version 1.0.192. No hosted configuration, database state, billing transactions or deployment was changed. The web build retains the same UI and branding.

## Changes

- Cloudflare Pages checks the authenticated folder owner, staff role and, for employer access, the existing cv_ok RPC before serving a CV. CV removal follows the same authorization rules. KYC downloads require the owner or staff. Failed permission checks deny access. Storage tests use in-memory R2 and mocked Supabase responses.
- Guest queries and direct reads use deterministic ID ordering, with updated_at first on incremental feeds. The browser app appends pages without repeatedly copying the accumulated list. Public reads normalize offsets, validate array responses and exclude upstream error statuses from the edge cache. Errors are marked no-store.
- Auth checks password, profile, phone migration, purge and account deletion results. It reserves the UID before creating an Auth account. Malformed account requests fail early. Auth and payment replies disable caching. Unexpected errors in Auth, payment, push and CV cleanup return generic codes. The payment client checks HTTP success before accepting a gateway ID.
- AI usage reservations use conditional updates and bounded retries on concurrent changes. Database errors stop provider calls. The handler rejects malformed JSON and avoids logging provider response bodies.
- Browser tests respect CHROME and discover Google Chrome or Chromium. Navigation has a separate timeout in suites with short action limits. Accessibility and scroll checks wait for state. The update test uses a dedicated ephemeral port. CI pins Node 24 for TypeScript support. The test runner includes mocked Auth and AI tests and allows a PORT override.

## Review boundaries and remaining work

- Reviewed checked-in schema, selected policies, grants and RPC callers including next_uid, migrate_phone, purge_phone, is_staff and cv_ok. The base schema revokes client execution for the first three. Job storage policies authorize CV access by folder ownership, staff or employer linkage. Historical advisor notes are not a current hosted policy inventory. The repository does not contain a complete reproducible production schema. No SQL was applied. **Do not replay 20270102_prelaunch_wipe.sql against existing data.** Verify effective grants, RLS, view masking, Auth settings and function JWT configuration on a disposable, sanitized environment.
- Auth and database operations span separate services. A failed phone migration after an Auth update, or a failed Auth deletion after a purge, still needs reconciliation. A consumed UID can leave a harmless sequence gap.
- Job deletion removes employer linkage before client cleanup. A subsequent CV removal may therefore be denied. Retain owner/staff checks and implement durable server-side cleanup with job deletion. The checked-in CV sweep targets Supabase Storage. R2 lifecycle rules and cleanup require separate verification. Technician photos and service media retain their current sharing behavior pending a verified participant policy.
- Reviewed Pages middleware, redirects, static headers, guest cache and storage handlers. Confirm live Pages bindings, private bucket settings, deployment branch filters, cache rules and custom domains separately. Static headers do not establish headers for function-generated responses.
- The checks use browser fixtures and service mocks. Real SMS, WhatsApp, AI, push, payment settlement, live database behavior, native mobile builds, physical devices, load tests and public deployment are outside the verified results. A passing local suite alone does not establish launch readiness.
