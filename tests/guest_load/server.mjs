import { createServer } from 'node:http';
import { createRequire } from 'node:module';
import { servePub } from '../../functions/_lib/pub.js';
const { PGlite } = createRequire(import.meta.url)('@electric-sql/pglite');
const db = new PGlite();
const sizes = {
  props_public: 300,
  profiles: 100,
  ratings: 120,
  settings: 1,
  anns: 4,
};
for (const [name, n] of Object.entries(sizes)) {
  const val =
    name === 'props_public'
      ? {
          title: 'بيت للإيجار',
          gov: 'كركوك',
          price: 350000,
          desc: 'غرفتين وصالة '.repeat(6),
          photos: ['https://example.invalid/demo.jpg'],
          st: 'a',
          ok: 1,
        }
      : name === 'profiles'
        ? { name: 'اختبار', un: 'load_test', vf: 1 }
        : name === 'ratings'
          ? { pid: 1, s: 5, t: 'Synthetic rating' }
          : { v: 1 };
  await db.exec(
    'create table ' +
      name +
      " as select i::text id, 'test-'||i phone, now() updated_at, '" +
      JSON.stringify(val) +
      "'::jsonb || jsonb_build_object('id',i) as data from generate_series(1," +
      n +
      ') i',
  );
}
const cache = new Map();
let misses = 0;
globalThis.fetch = async (url, opt) => {
  const u = new URL(url),
    path = u.pathname.split('/').pop(),
    name = path === 'public_props_list' ? 'props_public' : path === 'public_profiles_list' ? 'profiles' : path === 'public_ratings_list' ? 'ratings' : path;
  if (!Object.hasOwn(sizes, name)) throw Error('unexpected');
  let item = cache.get(url);
  if (!item || item.exp < Date.now()) {
    misses++;
    const cols =
      name === 'profiles'
        ? 'id,phone,data,updated_at'
        : ['props_public', 'ratings'].includes(name)
          ? 'id,data,updated_at'
          : 'id,data';
    const limit = Number(u.searchParams.get('p_limit') || 1000);
    const offset = Number(u.searchParams.get('p_offset') || 0);
    const rows = db
      .query(
        'select ' +
          cols +
          ' from ' +
          name +
          ' order by ' +
          (cols.includes('updated_at') ? 'updated_at,' : '') +
          'id limit ' + limit + ' offset ' + offset,
      )
      .then((r) => JSON.stringify(r.rows));
    item = { rows, exp: Date.now() + opt.cf.cacheTtlByStatus[200] * 1000 };
    cache.set(url, item);
  }
  return new Response(await item.rows);
};
const server = createServer(async (req, res) => {
  if (req.url === '/reset') {
    cache.clear();
    misses = 0;
    res.end('ok');
    return;
  }
  if (req.url === '/queries') {
    res.end(String(misses));
    return;
  }
  const out = await servePub(
    { request: new Request('http://127.0.0.1' + req.url) },
    'fixture',
  );
  res.writeHead(out.status, { 'content-type': 'application/json' });
  res.end(Buffer.from(await out.arrayBuffer()));
});
server.keepAliveTimeout = 15000;
server.listen(0, '127.0.0.1', 4096, () => console.log(server.address().port));
