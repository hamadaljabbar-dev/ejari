#!/usr/bin/env bash
# Build once, then run every browser test suite against dist/. Exit code 1 if any suite reports a FAIL.
# Needs: python3 + playwright + pillow + pypdf, google-chrome, ffmpeg, and pdf-lib (npm i pdf-lib --prefix /tmp/ac).
set -uo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh >/dev/null || { echo "build failed"; exit 1; }
SUITES=${SUITES:-"css_lint login_session cards_gps structure a11y i18n e2e e2e2 features features2 features3 features4 features5 features6 features7 features8 features9 features10 features11 features12 features13 features14 features15 features16 features17 features18 features19 features20 features21 features22 features23 features24 ios_native webp privacy video"}
BAD=0; PORT=${PORT:-8870}
node tests/auth_fn.mjs || BAD=1
node tests/cors_fn.mjs || BAD=1
node tests/ai_fn.mjs || BAD=1
node tests/ai_cache_fn.mjs || BAD=1
node tests/health_fn.mjs || BAD=1
node tests/push_fn.mjs || BAD=1
node tests/tech_push.mjs || BAD=1
node tests/cv_cleanup.mjs || BAD=1
node tests/cv_worker.mjs || BAD=1
node tests/video_duration.mjs || BAD=1
for s in $SUITES; do
  # Timing-sensitive browser suites can flake on slow CI runners: retry once before counting a failure.
  for attempt in 1 2; do
    out=$(timeout 900 python3 tests/$s.py dist $PORT 2>&1); rc=$?
    sum=$(echo "$out" | grep -E "TOTAL|^[0-9]+/[0-9]+" | tail -1)
    fails=$(echo "$out" | grep -E "^FAIL" | head -5)
    if [ -z "$fails" ] && [ $rc -eq 0 ] && [ -n "$sum" ]; then break; fi
    [ $attempt -eq 1 ] && echo "… $s failed (rc=$rc), retrying once"
  done
  if [ -n "$fails" ] || [ $rc -ne 0 ] || [ -z "$sum" ]; then
    echo "✗ $s  ${sum:-no summary (rc=$rc)}"; [ -n "$fails" ] && echo "$fails" | sed 's/^/    /'
    echo "--- last output of $s:"; echo "$out" | tail -15 | cut -c1-220 | sed 's/^/    /'; BAD=1
  else echo "✓ $s  $sum"; fi
done
out=$(node tests/icon_fn.mjs 2>&1); rc=$?; sum=$(echo "$out" | grep -E "^[0-9]+/[0-9]+" | tail -1)
if [ $rc -ne 0 ] || [ -z "$sum" ]; then echo "✗ icon_fn  ${sum:-no summary}"; echo "$out" | grep "^FAIL" | sed 's/^/    /'; BAD=1; else echo "✓ icon_fn  $sum"; fi
out=$(node tests/otp_fn.mjs 2>&1); rc=$?; sum=$(echo "$out" | grep -E "^[0-9]+/[0-9]+" | tail -1)
if [ $rc -ne 0 ] || [ -z "$sum" ]; then echo "✗ otp_fn  ${sum:-no summary}"; echo "$out" | grep "^FAIL" | sed 's/^/    /'; BAD=1; else echo "✓ otp_fn  $sum"; fi
out=$(node tests/pub_fn.mjs 2>&1); rc=$?; sum=$(echo "$out" | grep -E "^[0-9]+/[0-9]+" | tail -1)
if [ $rc -ne 0 ] || [ -z "$sum" ]; then echo "✗ pub_fn  ${sum:-no summary}"; echo "$out" | grep "^FAIL" | sed 's/^/    /'; BAD=1; else echo "✓ pub_fn  $sum"; fi
out=$(node tests/store_fn.mjs 2>&1); rc=$?; sum=$(echo "$out" | grep -E "^[0-9]+/[0-9]+" | tail -1)
if [ $rc -ne 0 ] || [ -z "$sum" ]; then echo "✗ store_fn  ${sum:-no summary}"; echo "$out" | grep "^FAIL" | sed 's/^/    /'; BAD=1; else echo "✓ store_fn  $sum"; fi
[ $BAD -eq 0 ] && echo "ALL SUITES PASSED" || { echo "SOME SUITES FAILED"; exit 1; }
