
// Extension to mock_supabase.js: mirrors the newer server features (welcome on signup, pay function,
// delete-me / change-phone). Loaded right after the base mock, wraps its fetch double.
(function () {
  const L = () => JSON.parse(localStorage.getItem('MOCKDB'));
  const SV = (db, ts) => { localStorage.setItem('MOCKDB', JSON.stringify(db)); (ts || []).forEach(t => { try { localStorage.setItem('MOCKEV', JSON.stringify({ t, n: Math.random() })) } catch (_) {} }); };
  const T = (db, t) => (db.tables[t] = db.tables[t] || []);
  const WD = "هلا بيك بإيجاري! 🎉\nحسابك تفعّل بنجاح. تكدر هسة تتصفّح العقارات، تنشر إعلانك، وتتواصل مباشرة ويا المؤجرين.\nأي سؤال أو مساعدة، احنا بخدمتك على مدار الساعة من هنا.\n— إدارة إيجاري";
  const J = (x, s) => new Response(JSON.stringify(x), { status: s || (x.error ? 400 : 200) });
  const meOf = o => { const t = ((o && o.headers && (o.headers.Authorization || o.headers.authorization)) || '').replace('Bearer ', ''); return t.startsWith('tok:') ? t.slice(4) : null; };
  window.__calls = [];
  const prev = window.fetch;
  window.fetch = async function (u, o) {
    // Legacy checkout fixtures use the local pay double. Never let provider
    // readiness depend on the live gateway. features8 supplies its own spFn.
    if (typeof u === 'string' && u.includes('/functions/v1/swiftpay')) {
      const b = JSON.parse(o.body);
      return b.action === 'ready' ? J({ ready: false }) : J({ error: 'not_mocked' }, 503);
    }
    if (typeof u === 'string' && u.includes('/functions/v1/pay')) {
      const b = JSON.parse(o.body), db = L(), me = meOf(o);
      window.__calls.push(['pay', b.action]);
      if (b.action === 'init') {
        const amount = Number(b.amount) || 0;
        if (amount < 1000 || !b.name || !b.phone) return J({ error: 'bad_input' });
        const ref = 'PAY' + Date.now(), days = Math.max(1, Math.floor(amount / 5000));
        T(db, 'pays').push({ id: ref, data: { ref, user: b.user || me, amt: amount, name: b.name, phone: b.phone, gateway: b.gateway, days, st: 'بالانتظار', ts: Date.now() } });
        SV(db, ['pays']);
        return J({ url: location.origin + '/?pay=1&ref=' + ref + '&demo=1', ref, demo: true, gateway: b.gateway });
      }
      if (b.action === 'verify') {
        const ref = b.ref, rec = T(db, 'pays').find(r => r.id === ref);
        if (!rec) return J({ error: 'not_found' }, 404);
        const p = rec.data;
        if (b.demo && p.st !== 'مدفوع') {
          p.st = 'مدفوع'; const id = Date.now();
          T(db, 'vip_ads').push({ id: String(id), data: { id, name: p.name, phone: p.phone, amt: p.amt, exp: Date.now() + (p.days || 1) * 864e5 } });
          SV(db, ['pays', 'vip_ads']);
        }
        return J({ ok: true, paid: p.st === 'مدفوع', ref, st: p.st });
      }
      return J({ error: 'unknown_action' });
    }
    if (typeof u === 'string' && u.includes('/functions/v1/ejari-auth')) {
      const b = JSON.parse(o.body), me = meOf(o);
      window.__calls.push(['auth', b.action]);
      if (b.action === 'delete-me') {
        const db = L(); if (!me) return J({ error: 'auth' }, 401);
        db.tables.profiles = T(db, 'profiles').filter(r => r.phone !== me); delete db.auth[me];
        db.tables.props = T(db, 'props').filter(r => r.data.owner !== me);
        SV(db, ['profiles', 'props']); return J({ ok: true });
      }
      if (b.action === 'change-phone') {
        const db = L(), n = String(b.phone || '').trim();
        if (!db.auth[me] || db.auth[me].pw !== b.pw) return J({ error: 'bad_old' });
        if (!/^07[3-9]\d{8}$/.test(n)) return J({ error: 'bad_phone' });
        if (db.auth[n]) return J({ error: 'exists' });
        const p = T(db, 'profiles').find(r => r.phone === me); if (!p) return J({ error: 'auth' }, 401);
        db.auth[n] = db.auth[me]; delete db.auth[me]; p.phone = n; p.data.phone = n;
        T(db, 'props').forEach(r => { if (r.data.owner === me) { r.data.owner = n; } });
        T(db, 'msgs').forEach(r => { if (r.data.th === me) r.data.th = n; });
        T(db, 'notifs').forEach(r => { if (r.data.to === me) r.data.to = n; });
        SV(db, ['profiles', 'props', 'msgs', 'notifs']); return J({ ok: true, phone: n });
      }
      const r = await prev(u, o);
      if (b.action === 'signup') {
        try {
          const j = await r.clone().json();
          if (j.session) {
            const db = L(), st = T(db, 'settings').find(x => x.id === 'main');
            const txt = ((st && st.data && st.data.cfg && st.data.cfg.welcome) || '').trim() || WD, ts = Date.now();
            T(db, 'msgs').push({ id: 'w' + ts, data: { f: 'a', t: txt, ts, by: 'support', th: b.phone } });
            T(db, 'notifs').push({ id: 'wn' + ts, data: { k: 's', to: b.phone, from: 'support', t: txt, ts } });
            SV(db, ['msgs', 'notifs']);
          }
        } catch (_) {}
      }
      return r;
    }
    return prev(u, o);
  };
})();
