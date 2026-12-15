import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
const src = readFileSync(new URL('../src/index.html', import.meta.url), 'utf8');
const start = src.indexOf('async function vidPrep(');
const end = src.indexOf('\n/* ---------- used-goods', start);
assert.ok(start > 0 && end > start);
const compressed = { size: 1000000, d: 13.4 };
let listener, interrupt = false, calls = 0;
const document = { hidden: false, addEventListener(k, fn) { listener = fn; }, removeEventListener() { listener = null; } };
const prep = runInNewContext(src.slice(start, end) + '\nvidPrep', {
  VSKIP: 6e6, VSHORT: 720, VMAXS: 180,
  vidMeta: async f => f, document, vidCompress: async () => {
    calls++;
    if (interrupt && listener) {
      document.hidden = true; listener(); document.hidden = false;
      return { d: 13, size: 1e6 };
    }
    return compressed;
  }
});
const original = { size: 9e6, w: 1920, h: 1080, d: 8 };
assert.equal(await prep(original), original);
await assert.rejects(prep({ ...original, size: 6e7 }));
compressed.d = 8.1;
assert.equal(await prep(original), compressed);
compressed.d = 4;
assert.equal(await prep(original), original);
interrupt = true;
calls = 0;
compressed.d = 8;
assert.equal(await prep(original), compressed);
assert.equal(calls, 2);
assert.equal(listener, null);
console.log('7/7');
