# EJARI web 1.0.194 sign-in repair

## Failure

On the user site, the browser chose the visitor cache while it was still loading the member profile. A valid session already existed at that point. The visitor endpoint only returns rows visible to anonymous readers, so a member with a private profile could land back in guest mode. Reopening the site with an empty profile cache could also trigger a sign-out.

## Changes

- Use the session user ID to select the authenticated read path before looking up a profile. Refresh all initial data after sign-in, account creation and password recovery.
- Scope cached data and incremental sync timestamps to the current user. Ignore late responses from a previous visitor or account.
- Wait for the profile request even when another request fails. If the profile cannot be loaded, preserve the session and show retry and sign-out controls. Keep account screens unavailable until the profile is linked.
- Clear previous profile and private data from the client on sign-out and refresh the public listings for visitors.

This is a web client change. The anonymous endpoint, database permissions, account records, OTP service and Edge Functions require no changes. The first load after updating discards unscoped cached data and needs a connection to refresh it.

## Verification

The browser regression uses a fictitious member and an empty visitor endpoint. It reproduced the failure with 1.0.193. Run `python3 tests/login_session.py dist` and `python3 tests/login_session.py deploy_out` after `scripts/build.sh`. The checks include cold startup, delayed guest responses, missing profiles, retry, failed session setup, a secondary request failure and explicit logout. The standard test script includes this regression.

The browser tests use local fixtures. They do not sign in to a live account or establish the state of an installed app on a user's phone.
