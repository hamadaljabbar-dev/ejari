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
data = body.encode('utf-8')
xored = bytes(b ^ KEY[i % len(KEY)] for i, b in enumerate(data))
blob = base64.b64encode(xored).decode()
keyhex = KEY.hex()
loader = (
 "<script>(function(){"
 "var _b=\"%s\",_k=\"%s\".match(/../g).map(function(h){return parseInt(h,16)});"
 "var r=atob(_b),a=new Uint8Array(r.length);"
 "for(var i=0;i<r.length;i++)a[i]=r.charCodeAt(i)^_k[i%%_k.length];"
 "var s=document.createElement('script');"
 "s.textContent=new TextDecoder().decode(a);"
 "document.documentElement.appendChild(s);"
 "})();</script>"
) % (blob, keyhex)
out = s[:open_tag] + loader + s[end+len('</script>'):]
assert 'function go(' not in out, 'plain source still present!'
assert 'draw();boot();' not in out
open(dst, 'w', encoding='utf-8').write(out)
print('packed %d -> %d bytes, blob %d' % (len(s), len(out), len(blob)))
