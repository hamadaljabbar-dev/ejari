# EJARI verification after the merge

The local repair branch started from GitHub main fc12fc3. No production migration, file removal, deployment or notification was performed by the new checks. The user reported checking real devices, the payment gateway and OTP.

## Observed configuration

- Read-only metadata queries against the Supabase project named by the repository counted 60 public tables with RLS enabled out of 60 and 73 policies. These counts do not test individual rows, ownership rules or cross-role behavior.
- Of anon, authenticated and service_role, only service_role could execute next_uid, migrate_phone and purge_phone. Authenticated and service_role could execute cv_ok. All three could call is_staff. Permission to ask for a role check does not itself confer the role.
- Supabase reported both cvs and kyc as private, three named CV storage policies, five enabled triggers matching push and two active scheduled tasks matching cv_sweep and jobs_sweep. These counts do not establish delivery or successful cleanup.
- A HEAD request to the public homepage returned HTTP 200, no-sniff, one-year HSTS including subdomains, a CSP restricting framing, objects and base URLs, and mandatory cache revalidation. Cloudflare account settings, private R2 bindings and the commit serving traffic were not verified.

## Branch changes and local tests

Push now surfaces errors while reading the hook configuration, staff list or subscriptions. Delivery errors no longer log the exception text. Five mocked checks cover routing to technician and customer apps, missing hook credentials and subscription lookup failure. No message was sent to an actual device.

The independent CV cleanup candidate lives in server/cv-cleanup. It is inactive until configured. The trigger queues paths in the same transaction that removes job applications, including employer, withdrawal and expiry actions. Rollback also rolls back queue entries. The worker takes a server-only POST, ignores client paths, checks for surviving references and processes 25 items per call. Failed operations retry after an hour. Acknowledgment matches the queue timestamp to preserve newer entries. Storage removal is idempotent. This supplements the existing expiry sweep. It cannot recover references lost before the trigger was installed.

For isolated staging, use the jobs schema and queue.sql alone. Do not replay the historical wipe. Configure CV_CLEANUP_SECRET through a secret store and set CV_CLEANUP_MODE to supabase or both. The latter requires CV_R2_ACCOUNT, CV_R2_BUCKET, CV_R2_KEY and CV_R2_SECRET scoped to the private CV bucket. Use a trusted scheduler with valid Edge gateway credentials and x-cleanup-secret. Only one worker should run at a time. Verify a full cycle with synthetic uploads before rollout. Use unique immutable object names. Reusing a path between the reference check and storage removal could affect a new upload. No production scheduler or storage credentials were configured.

Offline coverage includes 3 cleanup checks, 7 worker checks and 4 PostgreSQL checks. The worker tests mock the Edge runtime, R2 signing and Supabase. The SQL test uses an in-memory database with synthetic rows and roles. Run tests/cv_queue.mjs with Node 24 and @electric-sql/pglite 0.6.3 in NODE_PATH. The default test runner includes the remaining tests.

## Browser run

The full local run started from the merged build. The first attempt could not start Chromium under the restricted sandbox. The subsequent run completed all 26 Python suites. Four suites reported failures. The legacy payment fixture intercepted the older pay function but let SwiftPay readiness reach the network. The test double now handles readiness locally. This leaves application payment code unchanged. Both affected groups passed independently on the next run (30/30 and 27/27). The remaining failures were video editor initialization and trim checks in features14 (185/187), plus two duration checks in video (14/16). A temporary VP8 experiment did not reliably preserve duration and was discarded.

The editor test now waits for metadata, a decoded frame and completed seeks before trimming and exporting. The extracted editor cases passed 11/11 in isolation. The entire 187-check group was not rerun after this adjustment.

Automatic video preparation now checks finite output durations against the source. A mismatch above the tolerance triggers one retry for short clips (up to 15 seconds) or interrupted recordings. If the output still drifts, the app follows the original fallback path for files up to 50 MB and rejects larger originals. This can increase upload size. Streams without a finite duration cannot be checked this way. Seven mocked timing and fallback checks passed. In Chromium, resume now passed, but the 1080p landscape sample fell back to the source. Its duration was preserved while compression and downscaling failed. Keep this issue open. The default browser pass was not fully green.

The changes after fc12fc3 are local to fix/prelaunch-security. No new merge or push was performed.
