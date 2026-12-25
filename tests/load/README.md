# Load tests (k6)

These scripts hit the **live** site and database. Run them only with the owner's approval, ideally at a quiet hour. They only read; they write nothing.

They are not part of the automated test runs.

## Running

```
export SB_KEY=<the public anon key from src/index.html (SB_KEY)>
k6 run tests/load/load.js    # normal load: up to 200 users, about 3 minutes
k6 run tests/load/break.js   # find the limit: up to 2000 users, stops itself at 5% errors or p95 > 3s
```

## Results on 2026-12-25 (4 listings, 7 users)

**load.js** (home page, guest listings via Cloudflare, listings straight from Supabase):
- 93,660 requests, 0% errors, about 520 requests/second
- average reply 0.17 s, p95 0.64 s, slowest 1.8 s

**break.js** (listings straight from Supabase only):
- The database levels off at about **230 requests/second**, from about 80 users at once. More users only make the queue longer.
- p95 reply: 0.35 s at 80 users, 1.4 s at 300, 2.3 s at 480, 3 s at about 670 users, where the test stopped itself.
- No request failed.

Rough estimate: 3,000 to 7,000 logged-in users with the site open at the same time. Guests read through the Cloudflare cache and are not counted. Raising the Supabase compute size raises the limit.

All load comes from one machine, so the numbers are approximate. Compare new runs against these.
