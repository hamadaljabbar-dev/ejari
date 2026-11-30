"""Measured removal of CSS `!important`.

For every rule that contains `!important` (outside hover/active/focus states and media queries the snapshot
harness cannot exercise) try removing the flag, rebuild, take the deterministic snapshots (tests/visual.py)
and keep the removal only if no screenshot changes. Group testing (halving) keeps the number of runs low.

Usage:  python3 tools/impdrop.py <html-file> <baseline-snapshot-dir> [--apply out.html] [--jobs 4]
The html file is the built dist/index.html (CSS identical to src/index.html). Accepted rule ids are printed
as JSON; with --apply the final html with all accepted removals is written to out.html."""
import json, os, re, shutil, subprocess, sys, threading, tempfile, itertools
from concurrent.futures import ThreadPoolExecutor

SRC, BASE = sys.argv[1], sys.argv[2]
OUT = sys.argv[sys.argv.index('--apply') + 1] if '--apply' in sys.argv else None
JOBS = int(sys.argv[sys.argv.index('--jobs') + 1]) if '--jobs' in sys.argv else 4
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
html = open(SRC, encoding='utf-8').read()

SKIP_SEL = re.compile(r':hover|:active|:focus|:disabled|:checked|::placeholder|::selection|::-webkit|::-moz|:target|:visited|\.(on|sc|go|open|sel|cur|ok|rdy|ld|pop|hid|rg|wg|sn)\b|\[style\*=')
# properties a screenshot cannot show (masked by the harness or behavioural): never drop their !important
INVISIBLE = re.compile(r'^(animation[a-z-]*|transition[a-z-]*|overflow[a-z-]*|overscroll[a-z-]*|pointer-events|cursor|touch-action|scroll[a-z-]*|user-select|content-visibility|will-change|caret-color)$')

def media_ok(cond):
    c = cond.lower()
    if 'print' in c or 'hover' in c or 'pointer' in c or 'prefers-color-scheme' in c or 'orientation' in c: return False
    if 'prefers-reduced-motion' in c: return False                  # animation overrides are masked by the harness
    m = re.search(r'max-width:\s*(\d+)', c)
    if m and 'min-width' not in c: return int(m.group(1)) >= 390
    if 'min-width' in c or 'max-width' in c or 'height' in c: return False
    return True

def parse(css, base, out, ok=True):
    i = 0; n = len(css); start = 0
    while i < n:
        j = css.find('{', i)
        if j < 0: break
        sel = css[start:j].strip()
        # matching brace
        d = 1; k = j + 1
        while k < n and d:
            if css[k] == '{': d += 1
            elif css[k] == '}': d -= 1
            k += 1
        inner = css[j + 1:k - 1]
        if sel.startswith('@media') or sel.startswith('@supports'):
            parse(inner, base + j + 1, out, ok and (media_ok(sel[6:]) if sel.startswith('@media') else True))
        elif sel.startswith('@'):
            pass
        else:
            pos = [base + j + 1 + m.start() for m in re.finditer(r'!important', inner)]
            props = re.findall(r'([a-z-]+)\s*:[^;{}]*!important', inner)
            visible = any(not INVISIBLE.match(x) for x in props)
            if pos: out.append(dict(sel=sel.split('}')[-1].strip(), pos=pos, ok=ok and visible and not SKIP_SEL.search(sel)))
        i = k; start = k

rules = []
for m in re.finditer(r'<style[^>]*>(.*?)</style>', html, re.S):
    parse(m.group(1), m.start(1), rules)
for n, r in enumerate(rules): r['id'] = n
cand = [r for r in rules if r['ok']]
total = sum(len(r['pos']) for r in rules); ctotal = sum(len(r['pos']) for r in cand)
print(f'rules with !important: {len(rules)} ({total} declarations); testable: {len(cand)} ({ctotal} declarations)', flush=True)

if '--dry' in sys.argv:
    for r in cand[:5]+rules[-3:]: print(r['id'], r['ok'], r['sel'][:70], len(r['pos']))
    print('excluded:', [ (r['sel'][:50]) for r in rules if not r['ok']][:12]); sys.exit(0)

def variant(ids):
    pos = sorted((p for r in rules if r['id'] in ids for p in r['pos']), reverse=True)
    s = html
    for p in pos:
        a = p
        while a > 0 and s[a - 1] in ' \t': a -= 1
        s = s[:a] + s[p + len('!important'):]
    return s

if '--ids' in sys.argv:
    final = set(json.load(open(sys.argv[sys.argv.index('--ids') + 1]))) & {r['id'] for r in cand}
    assert OUT, '--ids needs --apply'
    open(OUT, 'w', encoding='utf-8').write(variant(final)); print('applied', len(final), 'rules ->', OUT); sys.exit(0)

lock = threading.Lock(); ports = itertools.count(8200); cache = {}
def evaluate(ids):
    key = tuple(sorted(ids))
    if key in cache: return cache[key]
    with lock: port = next(ports)
    d = tempfile.mkdtemp(prefix='imp_'); os.makedirs(d + '/shots')
    open(d + '/index.html', 'w', encoding='utf-8').write(variant(set(ids)))
    r = subprocess.run(['python3', ROOT + '/tests/visual.py', d, str(port), d + '/shots'], capture_output=True, text=True, timeout=600)
    ok = False
    if os.path.isdir(d + '/shots') and len(os.listdir(d + '/shots')) == len(os.listdir(BASE)):
        v = subprocess.run(['python3', ROOT + '/scripts/vdiff.py', BASE, d + '/shots'], capture_output=True, text=True)
        ok = v.returncode == 0
    shutil.rmtree(d, ignore_errors=True)
    cache[key] = ok
    print(f'  test {len(ids):3d} rules -> {"OK" if ok else "diff"}', flush=True)
    return ok

accepted = set()
def solve(group):
    """group testing: returns the set of removable ids in group (assuming independence, verified at the end)."""
    if not group: return set()
    if evaluate([r['id'] for r in group]): return {r['id'] for r in group}
    if len(group) == 1: return set()
    mid = len(group) // 2
    return solve(group[:mid]) | solve(group[mid:])

chunks = [cand[i:i + 20] for i in range(0, len(cand), 20)]
with ThreadPoolExecutor(JOBS) as ex:
    for res in ex.map(solve, chunks): accepted |= res
print(f'candidates accepted individually/by group: {len(accepted)} of {len(cand)}', flush=True)
# combined check (interactions): all accepted together; if it fails, drop chunk by chunk
final = set(accepted)
while final and not evaluate(list(final)):
    print('combined diff -> bisecting accepted set', flush=True)
    ids = sorted(final); half = ids[:len(ids) // 2] or ids
    keep = set()
    for chunk in (ids[:len(ids) // 2], ids[len(ids) // 2:]):
        if chunk and evaluate(chunk): keep |= set(chunk)
    if keep == final or not keep: final = keep; break
    final = keep
print('FINAL', len(final), 'rules;', sum(len(r['pos']) for r in rules if r['id'] in final), 'declarations removed')
json.dump(sorted(final), open('/tmp/impdrop_accepted.json', 'w'))
json.dump([dict(id=r['id'], sel=r['sel'][:120], n=len(r['pos']), removed=r['id'] in final, testable=r['ok']) for r in rules], open('/tmp/impdrop_report.json', 'w'), ensure_ascii=False, indent=1)
if OUT: open(OUT, 'w', encoding='utf-8').write(variant(final)); print('written', OUT)
