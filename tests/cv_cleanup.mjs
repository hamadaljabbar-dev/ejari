import assert from 'node:assert/strict';
import { drain } from '../server/cv-cleanup/drain.ts';
const prefix = '11111111-1111-1111-1111-111111111111/';
const paths = ['used.pdf', 'gone.pdf', 'fail.pdf', 'unknown.pdf', '../no.pdf'].map(name => prefix + name);
const removed = [], retry = [];
const result = await drain(paths.map(path => ({ path, queued_at: 'test' })), {
  async inUse(path) {
    if (path === paths[3]) throw new Error('db');
    return path === paths[0];
  },
  async remove(path) {
    if (path === paths[2]) throw new Error('storage');
    removed.push(path);
  },
  async finish(item, failed) { if (failed) retry.push(item.path); }
});
assert.deepEqual(result, { retained: 1, removed: 1, failed: 3 });
assert.deepEqual(removed, [paths[1]]);
assert.deepEqual(retry, paths.slice(2));
console.log('3/3');
