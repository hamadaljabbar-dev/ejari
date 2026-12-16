import sys
import asyncio
import aiohttp
import time
import random
import subprocess
import json
import math
import collections
from pathlib import Path

clock = time.perf_counter
random.seed(194)
bundle = "--bundle" in sys.argv
names = ["profiles", "props", "ratings", "vip_ads", "settings", "anns"]
paths = ["home"] if bundle else names


def p95(a):
    return round(sorted(a)[math.ceil(0.95 * len(a)) - 1] * 1000)


expected = {}


async def phase(s, n, burst=False):
    async with s.get("/reset") as r:
        assert await r.text() == "ok"
    times = []
    visits = []
    errors = collections.Counter()
    total = 0
    peak = active = 0
    bad = 0

    async def hit(k):
        nonlocal total
        t = clock()
        try:
            async with s.get("/api/pub?t=" + k, allow_redirects=False) as r:
                b = await r.read()
                total += len(b)
                if r.status != 200 or len(b) != expected[k]:
                    errors[str(r.status)] += 1
                    return False
                return True
        except Exception as e:
            errors[type(e).__name__] += 1
            return False
        finally:
            times.append(clock() - t)

    async def user(i):
        nonlocal active, peak, bad
        if not burst:
            await asyncio.sleep(i * 5 / n)
        for j in range(1 if burst else 4):
            if j:
                await asyncio.sleep(random.uniform(3, 8))
            t = clock()
            active += 1
            peak = max(peak, active)
            ok = await asyncio.gather(*(hit(k) for k in paths))
            active -= 1
            visits.append(clock() - t)
            bad += int(not all(ok))

    start = clock()
    await asyncio.gather(*(user(i) for i in range(n)))
    duration = clock() - start
    async with s.get("/queries") as r:
        q = await r.text()
    print(
        json.dumps(
            dict(
                users=n,
                burst=burst,
                visits=len(visits),
                peak_batches=peak,
                requests=len(times),
                seconds=round(duration, 1),
                rps=round(len(times) / duration, 1),
                errors=dict(errors),
                bad_batches=bad,
                req95=p95(times),
                batch95=p95(visits),
                max_ms=round(max(times) * 1000),
                queries=q,
                MB=round(total / 1e6, 2),
            )
        ),
        flush=True,
    )


async def main(port):
    async with aiohttp.ClientSession(
        "http://127.0.0.1:" + str(port),
        connector=aiohttp.TCPConnector(limit=6100, keepalive_timeout=10),
        timeout=aiohttp.ClientTimeout(total=90),
    ) as s:
        for k in paths:
            async with s.get("/api/pub?t=" + k) as r:
                data = await r.read()
                rows = json.loads(data)
                sizes = dict(zip(names, [100, 300, 120, 5, 1, 4]))
                if bundle:
                    assert {key: len(v) for key, v in rows.items()} == sizes
                else:
                    assert len(rows) == sizes[k]
                expected[k] = len(data)
        for n in [1000, 2500, 5000]:
            await asyncio.sleep(6)
            await phase(s, n, True)
        if "--steady" in sys.argv:
            await asyncio.sleep(6)
            await phase(s, 5000)


proc = subprocess.Popen(
    ["node", str(Path(__file__).with_name("server.mjs"))], stdout=subprocess.PIPE
)
try:
    asyncio.run(main(int(proc.stdout.readline())))
finally:
    proc.terminate()
    proc.wait()
