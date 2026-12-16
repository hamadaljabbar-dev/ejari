"""Read-only graduated load test for EJARI's isolated Supabase load-test branch.

Seed with load_staging_seed.sql and clean with load_staging_cleanup.sql in the
isolated branch first. Requires its anon key in STAGING_ANON_KEY or
work/loadtest/keys.json. Refuses every target except difokgcfcyetoviffzkk.
It never calls production.
"""
import asyncio
import base64
import json
import math
import os
import random
import time
from pathlib import Path
from collections import Counter

import aiohttp

REF = "difokgcfcyetoviffzkk"
TARGET_REF = os.environ.get("TARGET_REF", REF)
if TARGET_REF != REF:
    raise SystemExit("Refusing load test: only the isolated load-test-10k branch is allowed")


def get_key():
    key = os.environ.get("STAGING_ANON_KEY")
    if not key:
        key_path = Path(__file__).resolve().parents[1] / "work/loadtest/keys.json"
        try:
            entries = json.loads(key_path.read_text())["keys"]
            key = next(x["api_key"] for x in entries if x.get("name") == "anon")
        except Exception as exc:
            raise SystemExit("Provide the staging anon key with STAGING_ANON_KEY") from exc
    try:
        claims = json.loads(base64.urlsafe_b64decode(key.split(".")[1] + "=="))
    except Exception as exc:
        raise SystemExit("Staging key is not a valid JWT") from exc
    if claims.get("ref") != REF or claims.get("role") != "anon":
        raise SystemExit("Refusing load test: key is not the staging branch anon key")
    return key


KEY = get_key()
BASE = f"https://{REF}.supabase.co/rest/v1"
ENDPOINTS = [
    BASE + "/rpc/public_props_list?p_offset=0&p_limit=20",
    BASE + "/rpc/public_profiles_list?p_offset=0&p_limit=20",
    BASE + "/rpc/public_ratings_list?p_offset=0&p_limit=20",
    BASE + "/settings?select=id&limit=1",
    BASE + "/anns?select=id,data&limit=20",
]
STAGES = [100, 500, 1000, 2500, 5000, 10000]
STAGE_SECONDS = 18
MAX_P95_MS = 1500
MAX_ERROR_RATE = 0.01
random.seed(194)


def percentile(samples, p):
    if not samples:
        return 0
    return round(sorted(samples)[max(0, math.ceil(p * len(samples)) - 1)] * 1000)


async def stage(n, session):
    times = []
    timings = {url.split('/rest/v1/')[1].split('?')[0]: [] for url in ENDPOINTS}
    codes = Counter()
    bytes_read = 0
    start = time.perf_counter()
    stop_at = start + STAGE_SECONDS

    async def hit(url):
        nonlocal bytes_read
        t = time.perf_counter()
        endpoint = url.split('/rest/v1/')[1].split('?')[0]
        try:
            async with session.get(url) as response:
                payload = await response.read()
                bytes_read += len(payload)
                codes[str(response.status)] += 1
                if response.status == 200:
                    try:
                        json.loads(payload)
                    except Exception:
                        codes["invalid_json"] += 1
        except Exception as exc:
            codes[type(exc).__name__] += 1
        finally:
            elapsed = time.perf_counter() - t
            times.append(elapsed)
            timings[endpoint].append(elapsed)

    async def user(i):
        # Spread arrivals over four seconds; each visitor opens the same five
        # read paths as a cold browse, then makes one read every 8-12 seconds.
        await asyncio.sleep(random.uniform(0, 4))
        await asyncio.gather(*(hit(url) for url in ENDPOINTS))
        while time.perf_counter() < stop_at:
            await asyncio.sleep(random.uniform(8, 12))
            if time.perf_counter() < stop_at:
                await hit(random.choice(ENDPOINTS))

    users = [asyncio.create_task(user(i)) for i in range(n)]
    await asyncio.gather(*users)
    duration = time.perf_counter() - start
    requests = len(times)
    errors = sum(v for k, v in codes.items() if k != "200")
    result = {
        "virtual_users": n,
        "requests": requests,
        "rps": round(requests / duration, 1),
        "status_counts": dict(codes),
        "error_rate": round(errors / requests, 4) if requests else 0,
        "p95_ms": percentile(times, 0.95),
        "p99_ms": percentile(times, 0.99),
        "max_ms": percentile(times, 1),
        "endpoint_p95_ms": {name: percentile(values, 0.95) for name, values in timings.items()},
        "response_mb": round(bytes_read / 1_000_000, 2),
        "seconds": round(duration, 1),
    }
    print(json.dumps(result), flush=True)
    return result


async def main():
    timeout = aiohttp.ClientTimeout(total=15)
    connector = aiohttp.TCPConnector(limit=12000, limit_per_host=12000, keepalive_timeout=20)
    headers = {"apikey": KEY, "Authorization": "Bearer " + KEY}
    async with aiohttp.ClientSession(timeout=timeout, connector=connector, headers=headers, trust_env=True) as session:
        # Verify the branch and all read paths at low load before escalation.
        for index, url in enumerate(ENDPOINTS):
            async with session.get(url) as response:
                body = await response.read()
                if response.status != 200:
                    raise SystemExit(f"Preflight failed for {url.split('/rest/v1/')[1].split('?')[0]}: HTTP {response.status}")
                payload = json.loads(body)
                if not isinstance(payload, list):
                    raise SystemExit("Preflight returned a non-list response")
                if index == 0 and not payload:
                    raise SystemExit("No staging listing fixtures; run load_staging_seed.sql first")
        for n in STAGES:
            result = await stage(n, session)
            if result["error_rate"] > MAX_ERROR_RATE or result["p95_ms"] > MAX_P95_MS:
                print(f"STOP: acceptance limit exceeded at {n} virtual users", flush=True)
                break


asyncio.run(main())
