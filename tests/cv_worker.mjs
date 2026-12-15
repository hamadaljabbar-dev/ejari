import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { runInNewContext } from 'node:vm';
import { drain } from '../server/cv-cleanup/drain.ts';

const item = { path: '11111111-1111-1111-1111-111111111111/file.pdf', queued_at: 't' };
const calls = [];
const env = {
  CV_CLEANUP_SECRET: 'test', CV_CLEANUP_MODE: 'both', CV_R2_ACCOUNT: 'a'.repeat(32),
  CV_R2_BUCKET: 'cv-test', CV_R2_KEY: 'mock', CV_R2_SECRET: 'mock'
};
let handler, r2OK = true;
class AwsClient {
  async fetch(url, init) {
    assert.equal(url, 'https://' + env.CV_R2_ACCOUNT + '.r2.cloudflarestorage.com/cv-test/' + item.path);
    assert.equal(init.method, 'DELETE');
    calls.push('r2');
    return { ok: r2OK };
  }
}
const db = {
  from(name) {
    return {
      select() { return this; }, lte() { return this; }, order() { return this; },
      eq(key, value) {
        if (key === 'queued_at') assert.equal(value, item.queued_at);
        else assert.equal(value, item.path);
        return this;
      },
      limit() { return { data: name === 'job_apps' ? [] : [item] }; },
      delete() { calls.push('ack'); return this; },
      update() { calls.push('retry'); return this; }
    };
  },
  storage: { from(bucket) {
    assert.equal(bucket, 'cvs');
    return { remove: async paths => { assert.equal(paths[0], item.path); calls.push('storage'); return {}; } };
  } }
};
const code = readFileSync(new URL('../server/cv-cleanup/index.ts', import.meta.url), 'utf8');
runInNewContext(stripTypeScriptTypes(code.replace(/^import .*$/gm, '')), {
  Response, AwsClient, drain, createClient: () => db,
  Deno: { env: { get: key => env[key] }, serve: fn => { handler = fn; } }
});
const call = (token = 'test') => handler(new Request('https://example.invalid', {
  method: 'POST', headers: { 'x-cleanup-secret': token }
}));
assert.equal((await call('')).status, 403);
assert.equal((await call()).status, 200);
assert.deepEqual(calls.splice(0), ['r2', 'storage', 'ack']);
r2OK = false;
assert.equal((await call()).status, 503);
assert.deepEqual(calls.splice(0), ['r2', 'retry']);
env.CV_R2_BUCKET = '';
assert.equal((await call()).status, 503);
assert.deepEqual(calls, []);
console.log('7/7');
