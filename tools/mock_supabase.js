// Test double for supabase-js + the ejari-auth function. Data lives in localStorage['MOCKDB'] so all three apps share it.
(function () {
  const OWNER = '07705020400';
  const load = () => JSON.parse(localStorage.getItem('MOCKDB') || 'null') || { tables: {}, auth: {}, seq: 100001, files: {} };
  const store = (db, tables) => { localStorage.setItem('MOCKDB', JSON.stringify(db)); (tables || []).forEach(t => { try { localStorage.setItem('MOCKEV', JSON.stringify({ t, n: Math.random() })) } catch (_) {} }); };
  const T = (db, t) => (db.tables[t] = db.tables[t] || []);
  const listeners = [];
  addEventListener('storage', e => { if (e.key === 'MOCKEV' && e.newValue) { const t = JSON.parse(e.newValue).t; listeners.forEach(f => f({ table: t })); } });
  // seed owner
  (function () { const db = load(); if (!db.auth[OWNER]) { db.auth[OWNER] = { pw: '0770', id: 'uid-' + OWNER }; T(db, 'profiles').push({ id: 'uid-' + OWNER, phone: OWNER, data: { phone: OWNER, name: 'المدير', role: 'admin', uid: 100001, ban: 0, credit: 0, ts: Date.now() } }); db.seq = 100002; T(db, 'settings').push({ id: 'main', data: { cfg: { contact: OWNER }, banners: ['', '', '', '', '', ''], guide: 'دليل', movers: [], adv: [], sales: OWNER } }); T(db, 'secret').push({ id: 'main', data: { promo: '' } }); store(db); } })();

  function meOf(key) { try { const s = JSON.parse(localStorage.getItem(key) || 'null'); return s && s.phone; } catch (_) { return null; } }
  function prof(db, ph) { return T(db, 'profiles').find(r => r.phone === ph); }

  function createClient(url, k, opts) {
    const key = (opts && opts.auth && opts.auth.storageKey) || 'sb';
    const myPhone = () => meOf(key);
    const role = () => { const p = prof(load(), myPhone()); return p && p.data.role; };
    const staff = () => ['admin', 'cs'].includes(role());
    const sessionOf = ph => ph ? { access_token: 'tok:' + ph, refresh_token: 'r', user: { id: ((load().auth[ph]) || {}).id || 'uid-' + ph } } : null;
    function q(t0) {
      const view = t0 === 'props_public' || t0 === 'wants_public', t = t0 === 'props_public' ? 'props' : t0 === 'wants_public' ? 'wants' : t0;
      const st = { t, op: 'select', filters: [], rng: null };
      const api = {
        select() { return api; },
        range(a, b) { st.rng = [a, b]; return api; },
        gte(c, v) { st.filters.push(r => (r.updated_at || '') >= v); return api; },
        order() { return api; },
        eq(c, v) { st.filters.push(r => (c === 'phone' ? r.phone : r.id) === v); return api; },
        in(c, vs) { st.filters.push(r => vs.includes(r.id)); return api; },
        insert(rows) { st.op = 'insert'; st.rows = rows; return api; },
        update(v) { st.op = 'update'; st.val = v; return api; },
        delete() { st.op = 'delete'; return api; },
        then(res, rej) { return Promise.resolve(run()).then(res, rej); }
      };
      function run() {
        const db = load(), rows = T(db, t), me = myPhone();
        if (st.op === 'select') {
          let out = rows.filter(r => {
            if (t === 'props') return view ? (r.data.ok == 1 || r.data.owner === me || staff()) : ((r.data.ok == 1 && r.data.pv != 1) || r.data.owner === me || staff());
            if (t === 'notifs') return r.data.to === me || r.data.from === me;
            if (t === 'msgs') return r.data.th === me || staff();
            if (t === 'dms') return r.data.a === me || r.data.b === me;
            if (t === 'reads') return r.data.by === me || r.data.to === me || staff();
            if (t === 'pays' || t === 'activity' || t === 'logs' || t === 'secret') return role() === 'admin' || r.data.user === me || r.data.p === me;
            if (t === 'apps') return r.data.u === me || r.data.lo === me || staff();
            if (t === 'svc') return r.data.u === me || staff();
            return true;
          });
          if (st.rng) out = out.slice(st.rng[0], st.rng[1] + 1);
          out = JSON.parse(JSON.stringify(out));
          if (view) out.forEach(r => { if (r.data.pv == 1 && r.data.owner !== me && !staff()) { delete r.data.owner; delete r.data.phone; } });
          return { data: out, error: null };
        }
        if (!me) return { error: { message: 'not signed in' } };
        if (st.op === 'insert') {
          for (const r of st.rows) {
            if (rows.some(x => x.id === r.id)) return { error: { code: '23505', message: 'dup' } };
            const d = JSON.parse(JSON.stringify(r.data));
            if (t === 'props' && !staff()) Object.assign(d, { owner: me, ok: 0, pd: 1, rj: 0 });
            if (t === 'msgs') { if (staff() && d.th !== me) Object.assign(d, { f: 'a', by: me }); else Object.assign(d, { f: 'u', th: me }); }
            if (t === 'notifs' && !staff()) d.from = me;
            if (t === 'apps') { const pr = T(db, 'props').find(x => x.id === String(d.pid)); if (!pr) continue; Object.assign(d, { u: me, lo: pr.data.owner, st: 'new' }); T(db, 'notifs').push({ id: 'ap_' + r.id, data: { k: 'ap', to: d.lo, from: me, pid: d.pid, ts: Date.now() } }); }
            if (t === 'svc') Object.assign(d, { u: me, st: 'new' });
            if (t === 'reads') Object.assign(d, { by: me, ts: Date.now() });
            rows.push({ id: r.id, data: d, updated_at: new Date().toISOString() });
          }
          store(db, [t]); return { error: null };
        }
        const hit = rows.filter(r => st.filters.every(f => f(r)));
        if (st.op === 'update') {
          for (const r of hit) {
            const d = JSON.parse(JSON.stringify(st.val.data));
            if (t === 'profiles' && r.phone === me) Object.assign(d, { role: r.data.role, ban: r.data.ban, uid: r.data.uid });
            if (t === 'props' && !staff()) Object.assign(d, { ok: r.data.ok, owner: r.data.owner });
            if (t === 'apps') { const o = r.data; if (o.lo === me) Object.assign(d, o, { st: d.st, rs: d.rs || '' }); else Object.assign(d, o, { sh: d.sh || o.sh }); }
            if (t === 'svc') { const o = r.data; if (staff()) Object.assign(d, o, { st: d.st }); else Object.assign(d, o, { st: d.st === 'cx' ? 'cx' : o.st }); }
            if (t === 'reads') Object.assign(d, { by: me, ts: Date.now() });
            r.data = d; r.updated_at = new Date().toISOString();
          }
          store(db, [t]); return { error: null };
        }
        if (st.op === 'delete') { db.tables[t] = rows.filter(r => !hit.includes(r)); store(db, [t]); return { error: null }; }
      }
      return api;
    }
    return {
      auth: {
        async getSession() { return { data: { session: sessionOf(myPhone()) } }; },
        async getUser() { const p = myPhone(); return { data: { user: p ? { id: ((load().auth[p]) || {}).id || 'uid-' + p } : null } }; },
        async setSession(s) { localStorage.setItem(key, JSON.stringify({ phone: s.access_token.slice(4) })); return { data: {} }; },
        async signOut() { localStorage.removeItem(key); return {}; },
        onAuthStateChange() { return { data: { subscription: { unsubscribe() {} } } }; }
      },
      from: q,
      async rpc(n, a = {}) {
        const db = load();
        if (n === 'check_promo') { const p = (T(db, 'secret')[0] || {}).data || {}; return { data: !!p.promo && a.code === p.promo }; }
        if (n === 'public_props_list') {
          const me = myPhone(), staffUser = staff(), since = a.p_since || '';
          const rows = T(db, 'props').filter(r => (r.data.ok == 1 || r.data.owner === me || staffUser) && (!since || (r.updated_at || '') >= since)).slice().sort((x, y) => (x.updated_at || '').localeCompare(y.updated_at || '') || String(x.id).localeCompare(String(y.id))).slice(+a.p_offset || 0, (+a.p_offset || 0) + Math.min(1000, Math.max(1, +a.p_limit || 1000))).map(r => {
            const data = JSON.parse(JSON.stringify(r.data));
            if (data.pv == 1 && data.owner !== me && !staffUser) { delete data.owner; delete data.phone; }
            return { id: r.id, data, updated_at: r.updated_at || new Date().toISOString() };
          });
          return { data: rows, error: null };
        }
        if (n === 'public_profiles_list') {
          const approved = T(db, 'props').filter(r => r.data.ok == 1 && r.data.pd != 1).map(r => r.data.owner);
          const rows = T(db, 'profiles').filter(r => approved.includes(r.phone) && r.data.ban != 1).slice().sort((x, y) => String(x.id).localeCompare(String(y.id))).slice(+a.p_offset || 0, (+a.p_offset || 0) + Math.min(1000, Math.max(1, +a.p_limit || 1000))).map(r => {
            const data = { phone: r.phone };
            for (const k of ['un', 'name']) if (typeof r.data[k] === 'string' && r.data[k]) data[k] = r.data[k].slice(0, k === 'name' ? 80 : 40);
            if (typeof r.data.photo === 'string' && /^https:\/\/[^\s"<>]+$/.test(r.data.photo)) data.photo = r.data.photo;
            if (r.data.vf == 1) data.vf = 1;
            return { id: r.id, phone: r.phone, data, updated_at: r.updated_at || new Date().toISOString() };
          });
          return { data: rows, error: null };
        }
        if (n === 'public_ratings_list') {
          const active = new Set(T(db, 'props').filter(r => r.data.ok == 1 && r.data.pd != 1).map(r => String(r.data.id || r.id)));
          const offset = +a.p_offset || 0, limit = Math.min(1000, Math.max(1, +a.p_limit || 1000));
          const rows = T(db, 'ratings').filter(r => active.has(String(r.data.pid))).slice().sort((x, y) => String(x.data.pid).localeCompare(String(y.data.pid)) || String(x.id).localeCompare(String(y.id))).slice(offset, offset + limit).map((r, i) => {
            const data = { pid: r.data.pid, s: +r.data.s };
            if (typeof r.data.t === 'string' && r.data.t) data.t = r.data.t.slice(0, 500);
            if (r.data.u === myPhone()) data.u = r.data.u;
            return { id: String(r.data.pid) + ':' + (offset + i + 1), data, updated_at: r.updated_at || new Date().toISOString() };
          });
          return { data: rows, error: null };
        }
        return { data: null, error: null };
      },
      storage: { from() { return { async upload(path, blob) { window.__uploads = (window.__uploads || 0) + 1; return { error: null }; }, getPublicUrl(path) { return { data: { publicUrl: 'https://mock.storage/' + path } }; } }; } },
      channel() { const c = { on(_, __, f) { listeners.push(f); return c; }, subscribe() { return c; } }; return c; },
      __key: key
    };
  }

  // ---- edge function double
  const realFetch = window.fetch.bind(window);
  window.fetch = async function (u, o) {
    if (typeof u === 'string' && u.includes('/functions/v1/ejari-auth')) {
      const b = JSON.parse(o.body), db = load(), tok = (o.headers.Authorization || '').replace('Bearer ', ''), me = tok.startsWith('tok:') ? tok.slice(4) : null;
      const out = x => new Response(JSON.stringify(x), { status: x.error ? 400 : 200 });
      const mk = (ph, pw, data) => { db.auth[ph] = { pw, id: 'uid-' + ph }; T(db, 'profiles').push({ id: 'uid-' + ph, phone: ph, data: Object.assign({ phone: ph, ban: 0, credit: 0, uid: db.seq++, ts: Date.now(), role: 'user' }, data) }); };
      const resolve = id => { id = String(id || '').replace(/^[@#]/, ''); return T(db, 'profiles').find(r => r.phone === id || String(r.data.uid) === id || r.data.un === id.toLowerCase()); };
      const session = ph => ({ access_token: 'tok:' + ph, refresh_token: 'r' });
      const P = me && prof(db, me), role = P && P.data.role;
      switch (b.action) {
        case 'otp-send': { if (b.purpose === 'signup' && db.auth[b.phone]) return out({ error: 'exists' }); if (b.purpose === 'reset' && !db.auth[b.phone]) return out({ error: 'not_found' }); const code = String(100000 + Math.floor(Math.random() * 900000)); db.otp = db.otp || {}; db.otp[b.phone] = { code, purpose: b.purpose }; T(db, 'otp_test').push({ id: b.phone, data: { code, purpose: b.purpose, at: Date.now() } }); store(db, ['otp_test']); return out({ ok: true, test: true }); }
        case 'reset-otp': { const o = (db.otp || {})[b.phone]; if (!o || o.code !== b.code || o.purpose !== 'reset') return out({ error: 'bad_code' }); delete db.otp[b.phone]; db.auth[b.phone].pw = b.pw; store(db); return out({ session: session(b.phone) }); }
        case 'signup': if (db.auth[b.phone]) return out({ error: 'exists' }); { const o = (db.otp || {})[b.phone]; if (!o || o.code !== b.code || o.purpose !== 'signup') return out({ error: 'bad_code' }); delete db.otp[b.phone]; }
        { let credit = 0, inv; const ip = (b.inv || '').toUpperCase().startsWith('EJ') && resolve(b.inv.slice(2)); if (ip) { credit = 1; inv = ip.phone; ip.data.credit = (ip.data.credit || 0) + 1; } mk(b.phone, b.pw, { name: b.name, credit, inv }); } store(db, ['profiles']); return out({ session: session(b.phone) });
        case 'login': { const p = resolve(b.id); if (!p || db.auth[p.phone].pw !== b.pw) return out({ error: 'bad_login' }); if (p.data.ban == 1) return out({ error: 'banned' }); if (b.app === 'admin' && (p.phone !== OWNER || p.data.role !== 'admin')) return out({ error: 'bad_login' }); if (b.app === 'cs' && !['admin', 'cs'].includes(p.data.role)) return out({ error: 'bad_login' }); return out({ session: session(p.phone) }); }
        case 'staff-create': if (role !== 'admin') return out({ error: 'forbidden' }); if (db.auth[b.phone]) { db.auth[b.phone].pw = b.pw; prof(db, b.phone).data.role = 'cs'; } else mk(b.phone, b.pw, { name: b.name, role: 'cs' }); store(db, ['profiles']); return out({ ok: true });
        case 'staff-remove': if (role !== 'admin') return out({ error: 'forbidden' }); prof(db, b.phone).data.role = 'user'; store(db, ['profiles']); return out({ ok: true });
        case 'reset-pw': if (!['admin', 'cs'].includes(role)) return out({ error: 'forbidden' }); db.auth[b.phone].pw = b.pw; store(db); return out({ ok: true });
        case 'change-pw': if (b.old === undefined || db.auth[me].pw !== b.old) return out({ error: 'bad_old' }); db.auth[me].pw = b.pw; store(db); return out({ ok: true });
        default: return out({ error: 'unknown_action' });
      }
    }
    return realFetch(u, o);
  };
  window.supabase = { createClient };
})();
