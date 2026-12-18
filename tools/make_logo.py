"""Offline helper: builds the brand lock-up (leaning frame + Arabic wordmark + italic Latin) as SVG paths.
Run once; output goes to tools/logo_paths.json (embedded in src/index.html and used by build_pwa.py).
Usage: python3 tools/make_logo.py KUFI_BLACK.ttf POPPINS_800_ITALIC.ttf"""
import sys, json
import uharfbuzz as hb
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

def run(path, text, size, direction, script, lang):
    blob = hb.Blob.from_file_path(path); face = hb.Face(blob); font = hb.Font(face)
    buf = hb.Buffer(); buf.add_str(text); buf.direction = direction; buf.script = script; buf.language = lang
    hb.shape(font, buf, {"kern": True, "liga": True})
    tt = TTFont(path); gs = tt.getGlyphSet(); order = tt.getGlyphOrder(); upm = tt['head'].unitsPerEm; k = size / upm
    x = 0; parts = []; B = [1e9, 1e9, -1e9, -1e9]
    for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
        name = order[info.codepoint]; pen = SVGPathPen(gs)
        tp = TransformPen(pen, (k, 0, 0, -k, (x + pos.x_offset) * k, -pos.y_offset * k)); gs[name].draw(tp)
        bp = BoundsPen(gs); gs[name].draw(TransformPen(bp, (k, 0, 0, -k, (x + pos.x_offset) * k, -pos.y_offset * k)))
        if bp.bounds: B = [min(B[0], bp.bounds[0]), min(B[1], bp.bounds[1]), max(B[2], bp.bounds[2]), max(B[3], bp.bounds[3])]
        parts.append(pen.getCommands()); x += pos.x_advance
    return " ".join(parts), B

def bbox(d):
    import re
    nums = [float(n) for n in re.findall(r'-?\d+\.?\d*', d)]
    xs, ys = nums[0::2], nums[1::2]
    return min(xs), min(ys), max(xs), max(ys)

ar, arb = run(sys.argv[1], "اجرلي", 200, "rtl", "Arab", "ar")
la, lab = run(sys.argv[2], "Ajerli", 120, "ltr", "Latn", "en")
out = {"ar": ar, "la": la, "arb": arb, "lab": lab}
json.dump(out, open("tools/logo_paths.json", "w"))
print(out["arb"], out["lab"], len(ar), len(la))
