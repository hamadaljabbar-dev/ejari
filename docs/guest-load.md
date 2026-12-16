# EJARI guest data load test, 1.0.196 candidate

When a guest opens the user app without cached listings, the client asks for the first pages of six public collections together. The worker uses the fixed anonymous key and retains one validated response of at most 1,048,576 UTF-16 code units for five seconds per warm instance. Larger responses are served without that local reuse. The server still reads up to six upstream pages on a miss. Continued pages use the original endpoints. Malformed bundles or older hosts fall back to individual requests. Signed-in sessions bypass this path.

## Reproduction

Use Node 24, PGlite 0.6.3, Python 3.12 and aiohttp 3.14.5. Put PGlite in the Node search path and allow 16,384 open files per process. Run sequentially from the repository root.

```sh
python3 tests/guest_load/run.py --steady
python3 tests/guest_load/run.py --bundle --steady
node tests/pub_fn.mjs
bash scripts/build.sh
python3 tests/login_session.py deploy_out
```

The client connects only to a loopback port. The server replaces upstream fetch with in-memory PostgreSQL and a simulated edge cache that shares concurrent misses. All rows are synthetic, including 300 properties, 100 public profiles and 120 ratings. Preflight validates row counts. During load the client checks HTTP status and payload length. The two processes share a two-core budget and 8 GiB of memory. The client allows 6,100 open connections. Timing includes queueing in the load generator, which particularly affects the six-request baseline.

Burst tests schedule all visits together. The repeated test starts 5,000 virtual users over five seconds and makes four visits per user, waiting three to eight seconds between visits. This is a closed workload. Slower responses delay later visits. Each visit requests the complete first pages, without browser caching. The visit metric measures time to receive the complete API data. It excludes rendering, media, internet latency, TLS, authentication, uploads and Realtime. These runs cannot establish production capacity.

## Observed local results

| Workload | Previous visit p95 | Bundled visit p95 | Bundled request p95 | Failed requests |
| --- | ---: | ---: | ---: | ---: |
| 1,000 burst | 4,408 ms | 858 ms | 740 ms | 0 |
| 2,500 burst | 7,544 ms | 1,928 ms | 1,545 ms | 0 |
| 5,000 burst | 15,226 ms | 3,955 ms | 2,644 ms | 0 |
| 5,000 repeated | 8,821 ms | 48 ms | 39 ms | 0 |

All 28,500 bundled requests passed. The repeated run peaked at 274 overlapping visits. The largest burst reached 5,000 overlapping visits. The six-request baseline used 171,000 requests across the same scenarios. Each scenario has one measurement per variant. A trial storing encoded bytes had a 3,961 ms visit p95 at 5,000 and was discarded.

The existing 1,500 ms request p95 target was missed at 2,500 and 5,000 simultaneous starts. Total response bytes stayed roughly constant (637 MB for 5,000 starts). Validate against a separate staging deployment with realistic data and network conditions before making a production claim. Signed-in usage needs a separate test including Realtime limits.
