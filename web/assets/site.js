/* Sale Mela website: filters, endless scrolling, quick view, saved items and search.
   Pages arrive as plain HTML; this only adds behaviour on top. No libraries. */
(() => {
  'use strict';
  const SM = window.SM || {};
  const base = SM.base || '/';
  const $ = (s, el = document) => el.querySelector(s);
  const $$ = (s, el = document) => [...el.querySelectorAll(s)];
  const fmt = (n) => n.toLocaleString('en-US');
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  // compact deal: [id, brand#, title, path, img, price, was, off, g, unstitched, kind, fabric, colours, sizes, flags, seenMin, check, kid]
  const I = { id: 0, b: 1, t: 2, p: 3, im: 4, pr: 5, w: 6, o: 7, g: 8, u: 9, k: 10, f: 11, c: 12, s: 13, fl: 14, sm: 15, ck: 16, kid: 17 };
  const SW = { Black: '#111', White: '#fff', Beige: '#E6D5B8', Grey: '#9CA3AF', Brown: '#8B5A2B', Red: '#DC2626', Maroon: '#7F1D1D', Pink: '#F472B6', Purple: '#8B5CF6', Blue: '#2563EB', Green: '#16A34A', Yellow: '#FACC15', Orange: '#F97316', Multi: 'conic-gradient(#f43f5e,#f59e0b,#22c55e,#3b82f6,#a855f7,#f43f5e)' };
  const items = new Map();             // id -> compact deal (everything loaded on this page)
  let brands = [];                      // [id, name, domain, hasLogo]
  const brandsReady = fetch(`${base}d/brands.json`).then((r) => r.json()).then((b) => (brands = b)).catch(() => []);

  const store = {
    get(k, d) { try { return JSON.parse(localStorage.getItem(k)) ?? d; } catch { return d; } },
    set(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); } catch {} },
  };
  const img = (u, w) => `${u}${u.includes('?') ? '&' : '?'}width=${w}`;
  const shopUrl = (d) => {
    const b = brands[d[I.b]] || [];
    return `https://${b[2]}${d[I.p]}?utm_source=salemela&utm_medium=web&utm_campaign=deals`;
  };
  const logo = (bi, size = 32) => {
    const b = brands[bi] || ['', '?', '', 0];
    return b[3]
      ? `<img class="logo-img" src="${base}logos/${b[0]}.png" alt="" width="${size}" height="${size}">`
      : `<span class="logo-txt" aria-hidden="true">${esc(b[1].split(' ').slice(0, 2).map((w) => w[0]).join('').toUpperCase())}</span>`;
  };

  /* ------------------------------------------------------------ toast, theme, shortcuts */
  const toastEl = $('.toast');
  let toastT;
  const toast = (msg) => {
    toastEl.textContent = msg; toastEl.classList.add('show');
    clearTimeout(toastT); toastT = setTimeout(() => toastEl.classList.remove('show'), 2200);
  };
  $('.theme-btn')?.addEventListener('click', () => {
    const dark = document.documentElement.dataset.theme
      ? document.documentElement.dataset.theme === 'dark'
      : matchMedia('(prefers-color-scheme: dark)').matches;
    const next = dark ? 'light' : 'dark';
    document.documentElement.dataset.theme = next;
    try { localStorage.setItem('sm-theme', next); } catch {}
  });
  document.addEventListener('keydown', (ev) => {
    if (ev.key === '/' && !/INPUT|TEXTAREA|SELECT/.test(document.activeElement.tagName)) {
      ev.preventDefault(); $('.top .search input')?.focus();
    }
    if (ev.key === 'Escape') { closeQv(); closeSaved(); closeFilters(); }
  });

  /* ------------------------------------------------------------ saved items */
  let saved = store.get('sm-saved', {});
  const savedCount = () => {
    const n = Object.keys(saved).length, c = $('.saved-btn .sbadge');
    if (c) { c.hidden = !n; c.textContent = n; }
  };
  const paintHearts = () => $$('.heart').forEach((h) => h.classList.toggle('on', !!saved[h.dataset.id]));
  const toggleSave = (id, btn) => {
    const d = items.get(id) || saved[id];
    if (!d) return;
    if (saved[id]) { delete saved[id]; toast('Removed from saved'); }
    else { saved[id] = d; toast('Saved. Find it under ♡ Saved'); }
    store.set('sm-saved', saved);
    savedCount(); paintHearts();
    if (btn) { btn.classList.remove('pop'); void btn.offsetWidth; btn.classList.add('pop'); }
    if (!$('#saved').hidden) renderSaved();
    const q = $('.qv-acts .icon-btn.save');
    if (q) q.classList.toggle('on', !!saved[id]);
  };
  const renderSaved = () => {
    const list = Object.values(saved);
    $('.saved-list').innerHTML = list.length
      ? list.map((d) => `<div class="srow"><a href="#p=${esc(d[I.id])}" data-id="${esc(d[I.id])}" class="srow-a"><img src="${esc(img(d[I.im], 200))}" alt=""></a>
          <a href="#p=${esc(d[I.id])}" data-id="${esc(d[I.id])}" class="srow-a"><small>${esc((brands[d[I.b]] || [])[1] || '')}</small><b>${esc(d[I.t])}</b><small>Rs ${fmt(d[I.pr])} · <span style="color:var(--pink);font-weight:700">-${d[I.o]}%</span></small></a>
          <button class="rm" type="button" aria-label="Remove" data-id="${esc(d[I.id])}">×</button></div>`).join('')
      : '<div class="saved-empty"><p><b>Nothing saved yet</b></p><p>Tap ♡ on any deal to keep it here. Saved items stay on this browser.</p></div>';
  };
  const openSaved = async () => {
    await brandsReady; renderSaved();
    $('#saved').hidden = false; document.body.classList.add('lock'); $('#saved .x').focus();
  };
  const closeSaved = () => {
    if ($('#saved').hidden) return;
    $('#saved').hidden = true; if ($('#qv').hidden) document.body.classList.remove('lock');
  };
  $('.saved-btn')?.addEventListener('click', openSaved);
  $('#saved').addEventListener('click', (ev) => {
    if (ev.target.closest('[data-close]')) closeSaved();
    const rm = ev.target.closest('.rm');
    if (rm) toggleSave(rm.dataset.id);
    const a = ev.target.closest('.srow-a');
    if (a) { ev.preventDefault(); const d = saved[a.dataset.id]; items.set(d[I.id], d); openQv(d[I.id]); }
  });

  /* ------------------------------------------------------------ cards */
  const cardHtml = (d) => {
    const fl = d[I.fl], s = d[I.s] || [];
    const tag = fl & 2 ? `<span class="tag warn">${s.length === 1 ? 'LAST SIZE' : '2 SIZES LEFT'}</span>` : fl & 1 ? '<span class="tag">NEW</span>' : '';
    const id = esc(d[I.id]);
    return `<a class="card" href="#p=${id}" data-id="${id}"><div class="ph"><img loading="lazy" decoding="async" src="${esc(img(d[I.im], 400))}" srcset="${esc(img(d[I.im], 300))} 300w, ${esc(img(d[I.im], 500))} 500w, ${esc(img(d[I.im], 700))} 700w" sizes="(max-width: 600px) 48vw, (max-width: 1100px) 30vw, 230px" alt="${esc(d[I.t])}"><span class="off">-${d[I.o]}%</span>${tag}<button class="heart${saved[d[I.id]] ? ' on' : ''}" type="button" aria-label="Save" data-id="${id}"></button></div><div class="info"><div class="br">${esc((brands[d[I.b]] || [])[1] || '')}</div><div class="ti">${esc(d[I.t])}</div><div class="pr"><b>Rs ${fmt(d[I.pr])}</b><s>${fmt(d[I.w])}</s></div><div class="sv">Save Rs ${fmt(d[I.w] - d[I.pr])}</div></div></a>`;
  };
  document.addEventListener('click', (ev) => {
    const heart = ev.target.closest('.heart');
    if (heart) { ev.preventDefault(); ev.stopPropagation(); toggleSave(heart.dataset.id, heart); return; }
    const c = ev.target.closest('a.card, a.card-lite');
    if (c && !ev.metaKey && !ev.ctrlKey) { ev.preventDefault(); openQv(c.dataset.id); }
  });

  /* ------------------------------------------------------------ quick view */
  const qv = $('#qv');
  const openQv = async (id) => {
    const d = items.get(id);
    if (!d) return;
    await brandsReady;
    const b = brands[d[I.b]] || ['', '', '', 0];
    const pills = [];
    if (d[I.ck] === 'l') pills.push('<span class="good">✓ Lowest price we\'ve seen</span>');
    if (d[I.ck] === 'd') pills.push('<span class="good">↓ Price dropped</span>');
    if (d[I.fl] & 2) pills.push(`<span class="warn">${(d[I.s] || []).length === 1 ? 'Last size left' : 'Only 2 sizes left'}</span>`);
    if (d[I.fl] & 1) pills.push('<span>New on sale today</span>');
    const facts = [d[I.u] ? 'Unstitched' : 'Ready to wear', d[I.k], d[I.f], ({ W: 'Women', M: 'Men', K: d[I.kid] === 'B' ? 'Boys' : d[I.kid] === 'G' ? 'Girls' : 'Kids' })[d[I.g]]].filter(Boolean);
    const sizes = (d[I.s] || []).filter((s) => s && s !== 'Default Title');
    qv.querySelector('.qv-panel').innerHTML = `
      <button class="x" type="button" data-close aria-label="Close">×</button>
      <div class="qv-img"><img src="${esc(img(d[I.im], 900))}" alt="${esc(d[I.t])}"></div>
      <div class="qv-body">
        <a class="qv-brand" href="${base}brand/${esc(b[0])}/">${logo(d[I.b])}<span>${esc(b[1])}</span></a>
        <h2>${esc(d[I.t])}</h2>
        <div class="qv-price"><b>Rs ${fmt(d[I.pr])}</b><s>Rs ${fmt(d[I.w])}</s><span class="off">-${d[I.o]}%</span></div>
        <div class="qv-save">You save Rs ${fmt(d[I.w] - d[I.pr])}</div>
        ${pills.length ? `<div class="qv-pills">${pills.join('')}</div>` : ''}
        <div class="qv-pills">${facts.map((f) => `<span>${esc(f)}</span>`).join('')}</div>
        ${(d[I.c] || []).length ? `<div class="qv-sec"><h4>Colour</h4><div class="qv-pills">${d[I.c].map((c) => `<span><i class="sw" style="display:inline-block;width:10px;height:10px;border-radius:50%;margin-right:6px;background:${SW[c] || '#ccc'}"></i>${esc(c)}</span>`).join('')}</div></div>` : ''}
        ${sizes.length ? `<div class="qv-sec"><h4>Sizes in stock</h4><div class="sizes">${sizes.map((s) => `<span>${esc(s)}</span>`).join('')}</div></div>` : ''}
        <p class="qv-note">Price checked with ${esc(b[1])} in the last few minutes. Check the final price on their site.</p>
        <div class="qv-acts">
          <a class="btn pink" href="${esc(shopUrl(d))}" target="_blank" rel="noopener">Shop on ${esc(b[1])} ↗</a>
          <button class="btn icon-btn save${saved[id] ? ' on' : ''}" type="button" aria-label="Save" data-id="${esc(id)}"><svg viewBox="0 0 24 24"><path d="M12 21s-7.5-4.6-9.6-9.2C.9 8.3 3 4.5 6.7 4.5c2.1 0 3.5 1.1 4.3 2.4.8-1.3 2.2-2.4 4.3-2.4 3.7 0 5.8 3.8 4.3 7.3C19.5 16.4 12 21 12 21Z"/></svg></button>
          <button class="btn icon-btn share" type="button" aria-label="Share"><svg viewBox="0 0 24 24"><path d="M18 16a3 3 0 0 0-2.4 1.2l-6.7-3.4a3 3 0 0 0 0-1.6l6.7-3.4A3 3 0 1 0 15 7l-6.7 3.4a3 3 0 1 0 0 3.2L15 17a3 3 0 1 0 3-1Z"/></svg></button>
        </div>
      </div>`;
    qv.hidden = false; document.body.classList.add('lock');
    if (location.hash !== `#p=${id}`) history.pushState({ qv: id }, '', `#p=${id}`);
    qv.querySelector('.x').focus();
  };
  const closeQv = () => {
    if (qv.hidden) return;
    qv.hidden = true; if ($('#saved').hidden) document.body.classList.remove('lock');
    if (location.hash.startsWith('#p=')) history.pushState({}, '', location.pathname + location.search);
  };
  qv.addEventListener('click', async (ev) => {
    if (ev.target.closest('[data-close]')) return closeQv();
    const s = ev.target.closest('.icon-btn.save');
    if (s) return toggleSave(s.dataset.id);
    if (ev.target.closest('.share')) {
      const url = location.href, title = qv.querySelector('h2').textContent;
      if (navigator.share) { try { await navigator.share({ title, text: `${title}: found on Sale Mela`, url }); } catch {} }
      else { try { await navigator.clipboard.writeText(url); toast('Link copied'); } catch { toast(url); } }
    }
  });
  window.addEventListener('popstate', () => {
    const m = location.hash.match(/^#p=(.+)$/);
    if (m && items.has(decodeURIComponent(m[1]))) openQv(decodeURIComponent(m[1])); else if (!qv.hidden) { qv.hidden = true; document.body.classList.remove('lock'); }
  });
  const openFromHash = () => {
    const m = location.hash.match(/^#p=(.+)$/);
    if (m && items.has(decodeURIComponent(m[1]))) openQv(decodeURIComponent(m[1]));
  };

  /* ------------------------------------------------------------ home */
  if (SM.items) { Object.values(SM.items).forEach((d) => items.set(d[I.id], d)); openFromHash(); }
  $$('.rail').forEach((r) => {
    const t = $('.track', r);
    $('.prev', r)?.addEventListener('click', () => t.scrollBy({ left: -t.clientWidth * 0.9, behavior: 'smooth' }));
    $('.next', r)?.addEventListener('click', () => t.scrollBy({ left: t.clientWidth * 0.9, behavior: 'smooth' }));
  });
  const num = $('.hero .num');
  if (num && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
    const to = +num.dataset.to, t0 = performance.now();
    const step = (t) => { const k = Math.min(1, (t - t0) / 1100), e = 1 - Math.pow(1 - k, 3); num.textContent = fmt(Math.round(to * e)); if (k < 1) requestAnimationFrame(step); };
    requestAnimationFrame(step);
  }

  /* ------------------------------------------------------------ brands page */
  const bfind = $('.bfind input');
  if (bfind) bfind.addEventListener('input', () => {
    const q = bfind.value.trim().toLowerCase();
    $$('.brow').forEach((r) => { r.hidden = q && !r.dataset.name.includes(q); });
  });

  /* ------------------------------------------------------------ listing engine */
  if (!SM.key) { savedCount(); paintHearts(); return; }

  const grid = $('.grid'), more = $('.more'), countEl = $('.toolbar .count'), sortSel = $('.sort select');
  const all = [];                       // loaded deals in data order (biggest discount first)
  let loaded = 0, done = false;
  const params = new URLSearchParams(location.search);
  const list = (k) => (params.get(k) || '').split(',').filter(Boolean);
  const st = {
    q: params.get('q') || '', g: list('g'), t: list('t'), k: list('k'), f: list('f'), c: list('c'), b: list('b'),
    min: +params.get('min') || 0, max: +params.get('max') || 0, d: +params.get('d') || 0,
    lc: params.get('lc') === '1', nw: params.get('nw') === '1', sort: params.get('sort') || 'off',
  };
  sortSel.value = st.sort;
  const lockG = SM.lock && SM.lock.g;
  const isBrandPage = SM.key.startsWith('b-');
  const PAGE = 36;
  let shown = 0, view = [];
  const isDefault = () => !st.q && !st.g.length && !st.t.length && !st.k.length && !st.f.length && !st.c.length && !st.b.length && !st.min && !st.max && !st.d && !st.lc && !st.nw && st.sort === 'off';

  // ---- search words: every word must appear in the title, brand, fabric, kind or colour
  const SYN = { kurtas: 'kurta', kurte: 'kurta', kurtay: 'kurta', kurtis: 'kurti', shirts: 'shirt', suits: 'suit', frocks: 'frock', trousers: 'trouser', jackets: 'jacket', '3pc': '3 piece', '2pc': '2 piece', unstiched: 'unstitched' };
  const GW = { women: 'W', woman: 'W', ladies: 'W', men: 'M', mens: 'M', gents: 'M', kids: 'K', kid: 'K', boys: 'B', boy: 'B', girls: 'G', girl: 'G' };
  let words = [], wordG = null;
  const setQuery = (q) => {
    st.q = q;
    words = []; wordG = null;
    q.toLowerCase().replace(/[^\w\s-]/g, ' ').split(/\s+/).filter(Boolean).forEach((w) => {
      if (GW[w]) wordG = GW[w]; else words.push(SYN[w] || w);
    });
  };
  setQuery(st.q);
  const hay = new Map();
  const hayOf = (d) => {
    let h = hay.get(d);
    if (!h) { h = `${d[I.t]} ${(brands[d[I.b]] || [])[1] || ''} ${d[I.f]} ${d[I.k]} ${(d[I.c] || []).join(' ')} ${d[I.u] ? 'unstitched' : 'stitched pret ready to wear'}`.toLowerCase(); hay.set(d, h); }
    return h;
  };
  const who = (d) => (d[I.g] === 'K' ? (d[I.kid] === 'B' ? 'B' : d[I.kid] === 'G' ? 'G' : 'K') : d[I.g]);
  const match = (d, skip) => {
    if (words.length) { const h = hayOf(d); for (const w of words) if (!h.includes(w)) return false; }
    if (wordG) { const g = who(d); if (wordG === 'K' ? d[I.g] !== 'K' : wordG === 'B' ? !(d[I.g] === 'K' && g !== 'G') : wordG === 'G' ? !(d[I.g] === 'K' && g !== 'B') : g !== wordG) return false; }
    if (skip !== 'g' && st.g.length && !st.g.some((g) => (g === 'B' ? d[I.g] === 'K' && who(d) !== 'G' : g === 'G' ? d[I.g] === 'K' && who(d) !== 'B' : d[I.g] === g))) return false;
    if (skip !== 't' && st.t.length && !st.t.includes(d[I.u] ? 'u' : 'r')) return false;
    if (skip !== 'k' && st.k.length && !st.k.includes(d[I.k])) return false;
    if (skip !== 'f' && st.f.length && !st.f.includes(d[I.f])) return false;
    if (skip !== 'c' && st.c.length && !(d[I.c] || []).some((c) => st.c.includes(c))) return false;
    if (skip !== 'b' && st.b.length && !st.b.includes(String(d[I.b]))) return false;
    if (st.min && d[I.pr] < st.min) return false;
    if (st.max && d[I.pr] > st.max) return false;
    if (st.d && d[I.o] < st.d) return false;
    if (st.lc && !(d[I.fl] & 2)) return false;
    if (st.nw && !(d[I.fl] & 1)) return false;
    return true;
  };
  const SORTS = {
    off: null,
    save: (a, b) => (b[I.w] - b[I.pr]) - (a[I.w] - a[I.pr]),
    low: (a, b) => a[I.pr] - b[I.pr],
    high: (a, b) => b[I.pr] - a[I.pr],
    new: (a, b) => (b[I.sm] || 0) - (a[I.sm] || 0),
  };

  // ---- url
  const syncUrl = () => {
    const p = new URLSearchParams();
    if (st.q) p.set('q', st.q);
    for (const k of ['g', 't', 'k', 'f', 'c', 'b']) if (st[k].length) p.set(k, st[k].join(','));
    if (st.min) p.set('min', st.min); if (st.max) p.set('max', st.max); if (st.d) p.set('d', st.d);
    if (st.lc) p.set('lc', '1'); if (st.nw) p.set('nw', '1'); if (st.sort !== 'off') p.set('sort', st.sort);
    const s = p.toString();
    history.replaceState(history.state, '', location.pathname + (s ? `?${s}` : '') + location.hash);
  };

  // ---- results
  const skeleton = () => { more.innerHTML = done ? '' : `<div class="grid">${'<div class="skel"></div>'.repeat(4)}</div>`; };
  const paintCount = () => {
    const pct = SM.chunks ? Math.round((loaded / SM.chunks) * 100) : 100;
    countEl.innerHTML = `<b>${fmt(view.length)}</b> deal${view.length === 1 ? '' : 's'}${done ? '' : `<span class="prog">${SM.search || !isDefault() ? `· searching… ${pct}%` : ''}</span>`}`;
    $('.empty').hidden = !(done && view.length === 0);
    if (SM.search && st.q) $('.q-sub').textContent = done ? `${fmt(view.length)} deal${view.length === 1 ? '' : 's'} found` : `Searching ${fmt(SM.total)} deals…`;
  };
  const compute = () => {
    view = all.filter((d) => match(d));
    const s = SORTS[st.sort];
    if (s) view.sort(s);
  };
  const render = (keep = false) => {
    compute();
    if (!keep) { grid.innerHTML = ''; shown = 0; }
    appendMore();
    paintCount(); renderChips(); renderFilters();
  };
  const appendMore = () => {
    const next = view.slice(shown, shown + PAGE);
    if (next.length) grid.insertAdjacentHTML('beforeend', next.map(cardHtml).join(''));
    shown += next.length;
    skeleton();
    if (done && shown >= view.length) more.innerHTML = '';
  };
  const io = new IntersectionObserver((es) => { if (es.some((x) => x.isIntersecting) && shown < view.length) appendMore(); }, { rootMargin: '900px 0px' });
  io.observe(more);

  // ---- loading: first chunk now, the rest one by one in the background
  const loadChunk = async (i) => {
    const r = await fetch(`${base}d/${SM.key}/${i}.json`);
    const rows = await r.json();
    rows.forEach((d) => { items.set(d[I.id], d); all.push(d); });
    loaded = i + 1; done = loaded >= SM.chunks;
  };
  const start = async () => {
    await brandsReady;
    await loadChunk(0);
    // the page already shows the first cards in the default order: keep them
    if (isDefault() && !SM.search && grid.children.length) { compute(); shown = Math.min(SM.first || 0, view.length); skeleton(); paintCount(); renderFilters(); renderChips(); }
    else render();
    openFromHash(); paintHearts(); savedCount();
    for (let i = 1; i < SM.chunks; i++) {
      await new Promise((res) => (window.requestIdleCallback || setTimeout)(res, { timeout: 400 }));
      await loadChunk(i);
      if (isDefault() && !SM.search) { compute(); paintCount(); renderFilters(); skeleton(); }
      else { const had = shown; compute(); if (st.sort === 'off') { appendIfNeeded(had); } else render(); paintCount(); renderFilters(); }
      if (i % 4 === 0 || done) openFromHash();
    }
    skeleton(); paintCount();
  };
  // in discount order new chunks only add to the end, so the page doesn't jump
  const appendIfNeeded = (had) => { if (shown < PAGE * 2 && view.length > had) appendMore(); else skeleton(); };

  // ---- search page
  if (SM.search) {
    const qi = $('.top .search input');
    if (qi) qi.value = st.q;
    $('.q-title').textContent = st.q ? `“${st.q}”` : 'Search';
    document.title = st.q ? `${st.q}: deals on sale | Sale Mela` : document.title;
    if (!st.q) $('.q-sub').textContent = 'Type what you want above: a garment, fabric, colour or brand.';
  }

  // ---- filters panel
  const fbox = $('.filters'), fin = $('.f-in');
  const openFilters = () => { fbox.classList.add('open'); document.body.classList.add('lock'); };
  function closeFilters() { if (!fbox?.classList.contains('open')) return; fbox.classList.remove('open'); document.body.classList.remove('lock'); }
  $('.f-open')?.addEventListener('click', openFilters);
  fbox?.addEventListener('click', (ev) => { if (ev.target === fbox) closeFilters(); });
  const expanded = new Set();
  const facet = (key, getter) => {
    const m = new Map();
    for (const d of all) {
      if (!match(d, key)) continue;
      for (const v of [].concat(getter(d))) if (v !== '' && v != null) m.set(v, (m.get(v) || 0) + 1);
    }
    return [...m.entries()].sort((a, b) => b[1] - a[1]);
  };
  const group = (key, title, opts, label = (v) => v, limit = 8, extra = '') => {
    if (!opts.length) return '';
    const sel = st[key];
    const open = expanded.has(key);
    const list2 = open ? opts : opts.slice(0, limit);
    // always show chosen options even when collapsed
    sel.forEach((v) => { if (!list2.some((o) => String(o[0]) === v)) { const o = opts.find((x) => String(x[0]) === v); if (o) list2.push(o); } });
    return `<div class="fg"><h3>${title}</h3>${extra}<div class="opts">${list2.map(([v, n]) => `<button class="opt" type="button" data-k="${key}" data-v="${esc(v)}" aria-pressed="${sel.includes(String(v))}">${key === 'c' ? `<i class="sw" style="background:${SW[v] || '#ccc'}"></i>` : ''}${esc(label(v))} <small>${fmt(n)}</small></button>`).join('')}</div>${opts.length > limit ? `<button class="moreopts" type="button" data-more="${key}">${open ? 'Show less' : `Show all ${opts.length}`}</button>` : ''}</div>`;
  };
  function renderFilters() {
    if (!fin) return;
    const scroll = fin.scrollTop;
    const whoOpts = lockG ? [] : facet('g', (d) => (d[I.g] === 'K' ? [d[I.kid] !== 'G' ? 'B' : null, d[I.kid] !== 'B' ? 'G' : null].filter(Boolean) : d[I.g]));
    const WL = { W: 'Women', M: 'Men', B: 'Boys', G: 'Girls' };
    let h = '<div class="f-grab"></div>';
    h += group('g', 'Who', whoOpts.sort((a, b) => 'WMBG'.indexOf(a[0]) - 'WMBG'.indexOf(b[0])), (v) => WL[v], 4);
    h += group('t', 'Type', facet('t', (d) => (d[I.u] ? 'u' : 'r')), (v) => (v === 'u' ? 'Unstitched' : 'Ready to wear'), 2);
    h += group('k', 'Garment', facet('k', (d) => d[I.k]), undefined, 6);
    h += group('f', 'Fabric', facet('f', (d) => d[I.f]), undefined, 8);
    h += group('c', 'Colour', facet('c', (d) => d[I.c] || []), undefined, 14);
    if (!isBrandPage) h += group('b', 'Brand', facet('b', (d) => String(d[I.b])), (v) => (brands[v] || [])[1] || v, 8);
    h += `<div class="fg"><h3>Price (Rs)</h3><div class="price-in"><input type="number" inputmode="numeric" min="0" placeholder="Min" value="${st.min || ''}" data-p="min" aria-label="Minimum price"><span>–</span><input type="number" inputmode="numeric" min="0" placeholder="Max" value="${st.max || ''}" data-p="max" aria-label="Maximum price"></div>
      <div class="opts" style="margin-top:8px">${[[0, 2000, 'Under 2k'], [2000, 5000, '2k–5k'], [5000, 10000, '5k–10k'], [10000, 0, '10k+']].map(([a, b, l]) => `<button class="opt" type="button" data-pr="${a}-${b}" aria-pressed="${st.min === a && st.max === b}">${l}</button>`).join('')}</div></div>`;
    h += `<div class="fg"><h3>Discount</h3><div class="opts">${[[0, 'Any'], [30, '30%+'], [50, '50%+'], [70, '70%+']].map(([v, l]) => `<button class="opt" type="button" data-d="${v}" aria-pressed="${st.d === v}">${l}</button>`).join('')}</div></div>`;
    h += `<div class="fg"><h3>Show only</h3><div class="opts"><button class="opt" type="button" data-flag="lc" aria-pressed="${st.lc}">Last chance</button><button class="opt" type="button" data-flag="nw" aria-pressed="${st.nw}">New today</button></div></div>`;
    h += `<div class="f-foot"><button class="btn clear-all" type="button">Clear</button><button class="btn pink f-done" type="button">Show ${fmt(view.length)} deals</button></div>`;
    fin.innerHTML = h;
    fin.scrollTop = scroll;
    const n = ['g', 't', 'k', 'f', 'c', 'b'].reduce((s, k) => s + st[k].length, 0) + (st.min || st.max ? 1 : 0) + (st.d ? 1 : 0) + st.lc + st.nw;
    const fc = $('.fcount'); if (fc) { fc.hidden = !n; fc.textContent = n; }
  }
  const changed = () => { syncUrl(); render(); window.scrollTo({ top: Math.min(window.scrollY, $('.shop').offsetTop - 120), behavior: 'smooth' }); };
  fin?.addEventListener('click', (ev) => {
    const o = ev.target.closest('.opt');
    if (o?.dataset.k) { const k = o.dataset.k, v = o.dataset.v, a = st[k]; const i = a.indexOf(v); i >= 0 ? a.splice(i, 1) : a.push(v); return changed(); }
    if (o?.dataset.pr) { const [a, b] = o.dataset.pr.split('-').map(Number); const same = st.min === a && st.max === b; st.min = same ? 0 : a; st.max = same ? 0 : b; return changed(); }
    if (o && 'd' in o.dataset) { st.d = +o.dataset.d; return changed(); }
    if (o?.dataset.flag) { st[o.dataset.flag] = !st[o.dataset.flag]; return changed(); }
    const m = ev.target.closest('.moreopts');
    if (m) { const k = m.dataset.more; expanded.has(k) ? expanded.delete(k) : expanded.add(k); return renderFilters(); }
    if (ev.target.closest('.clear-all')) return clearAll();
    if (ev.target.closest('.f-done')) return closeFilters();
  });
  fin?.addEventListener('change', (ev) => {
    const p = ev.target.dataset.p; if (!p) return;
    st[p] = Math.max(0, parseInt(ev.target.value, 10) || 0); changed();
  });
  const clearAll = () => {
    Object.assign(st, { g: [], t: [], k: [], f: [], c: [], b: [], min: 0, max: 0, d: 0, lc: false, nw: false });
    changed();
  };
  $('.empty .clear-all')?.addEventListener('click', clearAll);
  sortSel.addEventListener('change', () => { st.sort = sortSel.value; changed(); });

  // ---- active filter chips
  function renderChips() {
    const WL = { W: 'Women', M: 'Men', B: 'Boys', G: 'Girls', u: 'Unstitched', r: 'Ready to wear' };
    const out = [];
    for (const k of ['g', 't', 'k', 'f', 'c', 'b']) st[k].forEach((v) => out.push([k, v, k === 'b' ? (brands[v] || [])[1] : WL[v] && (k === 'g' || k === 't') ? WL[v] : v]));
    if (st.min || st.max) out.push(['price', '', `Rs ${st.min ? fmt(st.min) : '0'}–${st.max ? fmt(st.max) : 'any'}`]);
    if (st.d) out.push(['d', '', `${st.d}%+ off`]);
    if (st.lc) out.push(['lc', '', 'Last chance']);
    if (st.nw) out.push(['nw', '', 'New today']);
    $('.chips').innerHTML = out.map(([k, v, l]) => `<button class="chip" type="button" data-k="${k}" data-v="${esc(v)}" aria-label="Remove ${esc(l)}">${esc(l)}</button>`).join('');
  }
  $('.chips')?.addEventListener('click', (ev) => {
    const c = ev.target.closest('.chip'); if (!c) return;
    const { k, v } = c.dataset;
    if (k === 'price') { st.min = 0; st.max = 0; } else if (k === 'd') st.d = 0; else if (k === 'lc' || k === 'nw') st[k] = false;
    else st[k] = st[k].filter((x) => x !== v);
    changed();
  });

  // ---- back to top
  const top = document.createElement('button');
  top.className = 'top-btn'; top.type = 'button'; top.setAttribute('aria-label', 'Back to top'); top.textContent = '↑';
  document.body.append(top);
  top.addEventListener('click', () => window.scrollTo({ top: 0, behavior: 'smooth' }));
  addEventListener('scroll', () => top.classList.toggle('show', scrollY > 1400), { passive: true });

  savedCount();
  start().catch(() => { countEl.innerHTML = '<b>Couldn\'t load more deals.</b> Check your connection and refresh.'; more.innerHTML = ''; });
})();
