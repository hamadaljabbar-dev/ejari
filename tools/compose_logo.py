"""Composes tools/logo.svg (+ the pieces src/index.html embeds) from tools/logo_paths.json."""
import json
P = json.load(open('tools/logo_paths.json'))
def tf(b, w, left, top, base_y_off=None):
    s = w / (b[2] - b[0]); return s, left - b[0] * s, top - b[1] * s
sa, txa, tya = tf(P['arb'], 560, 100, 118)
sl, txl, tyl = tf(P['lab'], 430, 165, 380)
FR = "M13 72 747 13V587H13Z"
def svg(frame='#F2CC00', ar='#F2CC00', la='#FFFFFF', extra=''):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 760 600"{extra}>'
            f'<path d="{FR}" fill="none" stroke="{frame}" stroke-width="26" stroke-linejoin="miter"/>'
            f'<path transform="translate({txa:.1f} {tya:.1f}) scale({sa:.4f})" fill="{ar}" d="{P["ar"]}"/>'
            f'<path transform="translate({txl:.1f} {tyl:.1f}) scale({sl:.4f})" fill="{la}" d="{P["la"]}"/></svg>')
open('tools/logo.svg', 'w').write(svg())
open('tools/logo_ink.svg', 'w').write(svg('#0B142A', '#0B142A', '#0B142A'))
json.dump({'fr': FR, 'a': [round(txa,1), round(tya,1), round(sa,4)], 'l': [round(txl,1), round(tyl,1), round(sl,4)], 'ar': P['ar'], 'la': P['la']}, open('tools/logo_embed.json', 'w'))
print('ok')
