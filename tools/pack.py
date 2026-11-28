"""Pack the app's inline <script> into an XOR+base64 blob injected at runtime.
Defeats View-Source / casual copying. Preserves global scope (injected as a
real <script> element) so inline onclick handlers keep working."""
import sys, base64, os
src = sys.argv[1]; dst = sys.argv[2]
s = open(src, encoding='utf-8').read()
# locate the app inline <script> = the last plain <script>...</script> block
end = s.rfind('</script>')
assert end != -1
open_tag = s.rfind('<script>', 0, end)   # nearest plain <script> (no attributes) before it
assert open_tag != -1
body = s[open_tag+len('<script>'):end]
assert 'function go(' in body and 'function draw(' in body, 'wrong script captured'
KEY = b'Ej@ri#2026$IQ!secure^pwa&key'
import zlib, re
def xor(d): return bytes(b ^ KEY[i % len(KEY)] for i, b in enumerate(d))
raw = body.encode('utf-8')
co = zlib.compressobj(9, zlib.DEFLATED, -15)
comp = co.compress(raw) + co.flush()
blob = base64.b64encode(xor(comp)).decode()
keyhex = KEY.hex()
# fallback for browsers without DecompressionStream (old iOS/WebView): uncompressed, same XOR, fetched as l.bin
open(os.path.join(os.path.dirname(dst) or '.', 'l.bin'), 'w').write(base64.b64encode(xor(raw)).decode())
loader = (
 "<script>(function(){"
 "var _b=\"%s\",_k=\"%s\".match(/../g).map(function(h){return parseInt(h,16)});"
 "function run(t){var s=document.createElement('script');s.textContent=t;document.documentElement.appendChild(s)}"
 "function dec(b64,z){var r=atob(b64),a=new Uint8Array(r.length),i;"
 "for(i=0;i<r.length;i++)a[i]=r.charCodeAt(i)^_k[i%%_k.length];"
 "if(!z)return Promise.resolve(new TextDecoder().decode(a));"
 "var d=new DecompressionStream('deflate-raw'),w=d.writable.getWriter();w.write(a);w.close();"
 "return new Response(d.readable).text()}"
 "function go(){var p=window.DecompressionStream?dec(_b,1):fetch('l.bin').then(function(r){return r.text()}).then(function(t){return dec(t,0)});"
 "p.then(run).catch(function(){fetch('l.bin').then(function(r){return r.text()}).then(function(t){return dec(t,0)}).then(run)})}"
 "var sj=document.getElementById('sbjs');"
 "if(!sj||window.supabase)go();else{var d=0,f=function(){if(!d){d=1;go()}};sj.addEventListener('load',f);sj.addEventListener('error',f);setTimeout(f,8000)}"
 "})();</script>"
) % (blob, keyhex)
out = s[:open_tag] + loader + s[end+len('</script>'):]
# supabase-js: load async from <head> (starts early, no parse blocking); the loader above waits for it
SB = re.search(r'<script src="(https://cdn\.jsdelivr\.net/npm/@supabase/[^"]+)"></script>\n?', out)
if SB:
    out = out.replace(SB.group(0), '')
    out = out.replace('</head>', '<link rel="preconnect" href="https://cdn.jsdelivr.net" crossorigin><script async id="sbjs" src="%s"></script></head>' % SB.group(1), 1)
assert 'function go(' not in out.replace('function go(){var p=window.Decomp',''), 'plain source still present!'
assert 'draw();boot();' not in out
open(dst, 'w', encoding='utf-8').write(out)
print('packed %d -> %d bytes, blob %d' % (len(s), len(out), len(blob)))
