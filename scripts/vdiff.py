"""Compare two directories of PNG snapshots. Prints scenarios whose pixels differ. Exit 1 if any differ."""
import os, sys
from PIL import Image, ImageChops
a, b = sys.argv[1], sys.argv[2]; thr = int(sys.argv[3]) if len(sys.argv) > 3 else 40
bad = []
for f in sorted(os.listdir(a)):
    if not os.path.exists(f'{b}/{f}'): bad.append((f, 'missing')); continue
    x = Image.open(f'{a}/{f}').convert('RGB'); y = Image.open(f'{b}/{f}').convert('RGB')
    if x.size != y.size: bad.append((f, f'size {x.size}->{y.size}')); continue
    d = ImageChops.difference(x, y).convert('L').point(lambda v: 255 if v > 12 else 0)
    n = sum(d.histogram()[255:])
    if n > thr: bad.append((f, f'{n}px'))
for f, w in bad: print('DIFF', f, w)
print(f'{len(bad)} differing of {len(os.listdir(a))}')
sys.exit(1 if bad else 0)
