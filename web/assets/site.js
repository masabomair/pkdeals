/* Sale Mela website. Pages arrive as plain HTML; this adds everything the app
   does that a browser can: filters, endless scrolling, quick view, saved items,
   followed brands, sign-in with the app's account (saved items, brands and
   taste sync both ways), the swipe deck and "For you", the Ask assistant,
   reports and feedback. No libraries; Firebase loads only when needed. */
(() => {
  'use strict';
  const SM = window.SM || {};
  const base = SM.base || '/';
  const $ = (s, el = document) => el.querySelector(s);
  const $$ = (s, el = document) => [...el.querySelectorAll(s)];
  const fmt = (n) => Number(n).toLocaleString('en-US');
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  // compact deal: [id, brand#, title, path, img, price, was, off, g, unstitched, kind, fabric, colours, sizes, flags, seenMin, check, kid, pieces]
  const I = { id: 0, b: 1, t: 2, p: 3, im: 4, pr: 5, w: 6, o: 7, g: 8, u: 9, k: 10, f: 11, c: 12, s: 13, fl: 14, sm: 15, ck: 16, kid: 17, pc: 18 };
  const SW = { Black: '#111', White: '#fff', Beige: '#E6D5B8', Grey: '#9CA3AF', Brown: '#8B5A2B', Red: '#DC2626', Maroon: '#7F1D1D', Pink: '#F472B6', Purple: '#8B5CF6', Blue: '#2563EB', Green: '#16A34A', Yellow: '#FACC15', Orange: '#F97316', Multi: 'conic-gradient(#f43f5e,#f59e0b,#22c55e,#3b82f6,#a855f7,#f43f5e)' };
  const AGE_BANDS = [['0–12 months', 0, 12], ['1–3 years', 12, 48], ['4–6 years', 48, 84], ['7–9 years', 84, 120], ['10–12 years', 120, 156], ['13+ years', 156, 240]];
  const items = new Map();              // product id -> compact deal (everything loaded on this page)
  let brands = [];                      // [id, name, domain, logo, onSale, maxOff, manual, live]
  const brandsReady = fetch(`${base}d/brands.json`).then((r) => r.json()).then((b) => (brands = b)).catch(() => []);
  const bIndex = (id) => brands.findIndex((b) => b[0] === id);

  const store = {
    get(k, d) { try { const v = localStorage.getItem(k); return v == null ? d : JSON.parse(v); } catch { return d; } },
    set(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); } catch {} },
    del(k) { try { localStorage.removeItem(k); } catch {} },
  };
  const img = (u, w) => `${u}${u.includes('?') ? '&' : '?'}width=${w}`;
  const tagUrl = (u, medium = 'web') => `${u}${u.includes('?') ? '&' : '?'}utm_source=salemela&utm_medium=${medium}&utm_campaign=deals`;
  const siteOf = (bi) => `https://${(brands[bi] || [])[2]}`;
  const shopUrl = (d) => tagUrl(siteOf(d[I.b]) + d[I.p]);
  const logo = (bi, size = 32) => {
    const b = brands[bi] || ['', '?', '', 0];
    return b[3]
      ? `<img class="logo-img" src="${base}logos/${b[0]}.png" alt="" width="${size}" height="${size}" loading="lazy">`
      : `<span class="logo-txt" aria-hidden="true">${esc(b[1].split(' ').slice(0, 2).map((w) => w[0]).join('').toUpperCase())}</span>`;
  };
  const nowMin = () => Math.floor(Date.now() / 60000);
  const ago = (sm) => {
    if (!sm) return '';
    const m = Math.max(1, nowMin() - sm);
    return m < 60 ? `${m} min ago` : m < 1440 ? `${Math.floor(m / 60)} h ago` : `${Math.floor(m / 1440)} d ago`;
  };
  const ageOfSize = (size) => {
    const s = String(size).toLowerCase().replace(/\s+/g, '').replace(/(years?|yrs?)/g, 'y').replace(/(months?|mths?)/g, 'm');
    let r = s.match(/(\d{1,2})[-/](\d{1,2})-?(y|m)/);
    if (r) { const a = +r[1], b = +r[2]; return r[3] === 'y' ? [a * 12, b * 12 + 11] : [a, b]; }
    r = s.match(/(\d{1,2})-?(y|m)/);
    if (r) { const a = +r[1]; return r[2] === 'y' ? [a * 12, a * 12 + 11] : [a, a]; }
    r = s.match(/^(\d{1,2})\+$/);
    if (r) { const a = +r[1]; return [a * 12, a * 12 + 23]; }
    return null;
  };
  const ageCache = new WeakMap();
  const agesOf = (d) => {
    let a = ageCache.get(d);
    if (!a) {
      a = new Set();
      if (d[I.g] === 'K') for (const s of d[I.s] || []) { const r = ageOfSize(s); if (r) AGE_BANDS.forEach(([, lo, hi], i) => { if (r[0] < hi && r[1] >= lo) a.add(i); }); }
      ageCache.set(d, a);
    }
    return a;
  };

  /* ------------------------------------------------------------ the app's record format (for syncing) */
  const GEN = { W: 'Women', M: 'Men', K: 'Kids' };
  const appId = (d) => `${(brands[d[I.b]] || [])[0]}-${d[I.id]}`;
  const toApp = (d) => ({
    id: appId(d), brand: (brands[d[I.b]] || [])[0], title: d[I.t], url: siteOf(d[I.b]) + d[I.p], gender: GEN[d[I.g]] || 'Women',
    category: d[I.u] ? 'Unstitched' : 'Ready to Wear', image: d[I.im], kind: d[I.k] || null, fabric: d[I.f] || null,
    price: d[I.pr], was: d[I.w], off: d[I.o], pieces: d[I.pc] || null, first_seen: null, colors: d[I.c] || [], sizes: d[I.s] || [],
    size_total: d[I.fl] & 2 ? 3 : 0, seen_min: d[I.sm] || null, kid: { B: 'Boys', G: 'Girls' }[d[I.kid]] || null,
  });
  const fromApp = (j) => {
    const bi = bIndex(j.brand);
    const dom = (brands[bi] || [])[2] || '';
    let path = String(j.url || '');
    const at = path.indexOf(dom); if (dom && at >= 0) path = path.slice(at + dom.length);
    return [String(j.id).slice(String(j.id).lastIndexOf('-') + 1), bi, j.title, path, j.image || '', j.price, j.was, j.off,
      { Women: 'W', Men: 'M', Kids: 'K' }[j.gender] || 'W', j.category === 'Unstitched' ? 1 : 0, j.kind || '', j.fabric || '',
      j.colors || [], j.sizes || [], 0, j.seen_min || 0, '', { Boys: 'B', Girls: 'G' }[j.kid] || '', j.pieces || 0];
  };

  /* ------------------------------------------------------------ toast, theme, shortcuts */
  const toastEl = $('.toast');
  let toastT;
  const toast = (msg) => {
    toastEl.textContent = msg; toastEl.classList.add('show');
    clearTimeout(toastT); toastT = setTimeout(() => toastEl.classList.remove('show'), 2600);
  };
  $('.theme-btn')?.addEventListener('click', () => {
    const dark = document.documentElement.dataset.theme ? document.documentElement.dataset.theme === 'dark' : matchMedia('(prefers-color-scheme: dark)').matches;
    const next = dark ? 'light' : 'dark';
    document.documentElement.dataset.theme = next;
    try { localStorage.setItem('sm-theme', next); } catch {}
  });
  const lock = () => document.body.classList.add('lock');
  const unlock = () => { if ($$('#qv, #saved, #acct, #dlg, #deck, #ask').every((x) => x.hidden)) document.body.classList.remove('lock'); };
  document.addEventListener('keydown', (ev) => {
    if (ev.key === '/' && !/INPUT|TEXTAREA|SELECT/.test(document.activeElement.tagName)) { ev.preventDefault(); $('.top .search input')?.focus(); }
    if (ev.key === 'Escape') {
      for (const id of ['dlg', 'deck', 'qv', 'ask', 'saved', 'acct']) if (!$(`#${id}`).hidden) { closePanel(id); break; }
      closeFilters?.();
    }
  });
  const closePanel = (id) => {
    if (id === 'qv') return closeQv();
    $(`#${id}`).hidden = true; unlock();
  };
  $$('#saved, #acct, #dlg, #deck').forEach((p) => p.addEventListener('click', (ev) => { if (ev.target.closest('[data-close]')) closePanel(p.id); }));

  /* ------------------------------------------------------------ taste (same rules as the app's taste.dart) */
  const Taste = {
    w: {}, n: 0,
    load(raw) { this.w = {}; this.n = 0; try { const j = JSON.parse(raw || 'null'); if (j) { this.w = j.w || {}; this.n = j.n || 0; } } catch {} },
    get raw() { return JSON.stringify({ w: this.w, n: this.n }); },
    get ready() { return this.n >= 4; },
    band: (p) => (p < 2000 ? 0 : p < 4000 ? 1 : p < 7000 ? 2 : p < 12000 ? 3 : p < 20000 ? 4 : 5),
    features(d) {
      return [`g:${GEN[d[I.g]] || 'Women'}`, `c:${d[I.u] ? 'Unstitched' : 'Ready to Wear'}`, d[I.k] && `k:${d[I.k]}`, d[I.f] && `f:${d[I.f]}`,
        d[I.pc] && `n:${d[I.pc]}`, `b:${(brands[d[I.b]] || [])[0]}`, `p:${this.band(d[I.pr])}`, ...(d[I.c] || []).slice(0, 2).map((c) => `o:${c}`)].filter(Boolean);
    },
    learn(d, amount, count = true) {
      for (const f of this.features(d)) {
        const k = f.startsWith('g:') || f.startsWith('p:') ? 1.5 : 1;
        this.w[f] = Math.max(-6, Math.min(6, (this.w[f] || 0) + amount * k));
      }
      if (count) this.n++;
      this.save();
    },
    follow(id) { this.w[`b:${id}`] = Math.min(6, (this.w[`b:${id}`] || 0) + 1.5); this.save(); },
    score(d) { let s = 0; for (const f of this.features(d)) s += this.w[f] || 0; return s / (4 + Math.abs(s)); },
    rank(d) { return this.score(d) * 0.65 + (d[I.o] / 100) * 0.35; },
    top(n = 4) {
      const band = ['Under Rs 2,000', 'Rs 2–4k', 'Rs 4–7k', 'Rs 7–12k', 'Rs 12–20k', 'Over Rs 20k'];
      return Object.entries(this.w).filter(([, v]) => v > 0.8).sort((a, b) => b[1] - a[1]).slice(0, n).map(([k]) =>
        k.startsWith('b:') ? ((brands[bIndex(k.slice(2))] || [])[1] || k.slice(2)) : k.startsWith('p:') ? band[+k.slice(2)] : k.startsWith('n:') ? `${k.slice(2)} Piece` : k.slice(2));
    },
    save() { store.set('sm-taste', this.raw); Acct.push(false); },
  };
  Taste.load(store.get('sm-taste', null));

  /* ------------------------------------------------------------ saved items and followed brands */
  let saved = store.get('sm-saved2', []);          // the app's records, newest first
  let favs = store.get('sm-fav', []);              // followed brand ids
  const savedPids = () => new Set(saved.map((j) => String(j.id).slice(String(j.id).lastIndexOf('-') + 1)));
  const isSaved = (pid) => savedPids().has(String(pid));
  const paint = () => {
    const n = saved.length, c = $('.saved-btn .sbadge');
    if (c) { c.hidden = !n; c.textContent = n; }
    const s = savedPids();
    $$('.heart').forEach((h) => h.classList.toggle('on', s.has(h.dataset.id)));
    $$('.follow, .bell').forEach((b) => {
      const on = favs.includes(b.dataset.brand);
      b.classList.toggle('on', on);
      if (b.classList.contains('follow')) b.textContent = on ? '✓ Following' : 'Follow';
      b.setAttribute('aria-pressed', on);
    });
    renderMine();
  };
  const toggleSave = (pid, btn) => {
    const d = items.get(pid);
    const i = saved.findIndex((j) => String(j.id).endsWith(`-${pid}`));
    if (i >= 0) { saved.splice(i, 1); toast('Removed from saved'); }
    else if (d) { saved.unshift(toApp(d)); Taste.learn(d, 1.4); toast('Saved. Find it under ♡ Saved'); }
    else return;
    store.set('sm-saved2', saved); paint(); Acct.push();
    if (btn) { btn.classList.remove('pop'); void btn.offsetWidth; btn.classList.add('pop'); }
    if (!$('#saved').hidden) renderSaved();
    $('.qv-acts .icon-btn.save')?.classList.toggle('on', isSaved(pid));
  };
  const toggleFollow = (id) => {
    const on = favs.includes(id);
    favs = on ? favs.filter((x) => x !== id) : [...favs, id];
    if (!on) Taste.follow(id);
    store.set('sm-fav', favs); paint(); Acct.push();
    const name = (brands[bIndex(id)] || [])[1] || id;
    toast(on ? `Stopped following ${name}` : Acct.user ? `Following ${name}. The app on your phone will tell you when its sale starts.` : `Following ${name}. Sign in and use the app to get its sale alerts.`);
  };
  document.addEventListener('click', (ev) => {
    const f = ev.target.closest('.follow, .bell');
    if (f) { ev.preventDefault(); brandsReady.then(() => toggleFollow(f.dataset.brand)); }
  });
  const renderSaved = () => {
    $('.saved-list').innerHTML = saved.length
      ? saved.map((j) => { const d = fromApp(j); items.set(d[I.id], items.get(d[I.id]) || d); return `<div class="srow"><a href="#p=${esc(d[I.id])}" data-id="${esc(d[I.id])}" class="srow-a"><img src="${esc(img(d[I.im], 200))}" alt=""></a>
          <a href="#p=${esc(d[I.id])}" data-id="${esc(d[I.id])}" class="srow-a"><small>${esc((brands[d[I.b]] || [])[1] || j.brand)}</small><b>${esc(d[I.t])}</b><small>Rs ${fmt(d[I.pr])} · <span style="color:var(--pink);font-weight:700">-${d[I.o]}%</span></small></a>
          <button class="rm" type="button" aria-label="Remove" data-id="${esc(d[I.id])}">×</button></div>`; }).join('')
      : `<div class="saved-empty"><p><b>Nothing saved yet</b></p><p>Tap ♡ on any deal to keep it here.${Acct.user ? '' : ' Sign in to see the items you saved in the app.'}</p></div>`;
  };
  $('.saved-btn')?.addEventListener('click', async () => { await brandsReady; renderSaved(); $('#saved').hidden = false; lock(); $('#saved .x').focus(); });
  $('#saved').addEventListener('click', (ev) => {
    const rm = ev.target.closest('.rm');
    if (rm) { items.has(rm.dataset.id) || items.set(rm.dataset.id, fromApp(saved.find((j) => String(j.id).endsWith(`-${rm.dataset.id}`)))); toggleSave(rm.dataset.id); }
    const a = ev.target.closest('.srow-a');
    if (a) { ev.preventDefault(); openQv(a.dataset.id); }
  });

  /* ------------------------------------------------------------ cards and quick view */
  const cardHtml = (d) => {
    const fl = d[I.fl], s = d[I.s] || [], id = esc(d[I.id]);
    const tag = fl & 2 ? `<span class="tag warn">${s.length === 1 ? 'LAST SIZE' : '2 SIZES LEFT'}</span>` : fl & 1 ? '<span class="tag">NEW</span>' : '';
    return `<a class="card" href="#p=${id}" data-id="${id}"><div class="ph"><img loading="lazy" decoding="async" src="${esc(img(d[I.im], 400))}" srcset="${esc(img(d[I.im], 300))} 300w, ${esc(img(d[I.im], 500))} 500w, ${esc(img(d[I.im], 700))} 700w" sizes="(max-width: 600px) 48vw, (max-width: 1100px) 30vw, 230px" alt="${esc(d[I.t])}"><span class="off">-${d[I.o]}%</span>${tag}<button class="heart${isSaved(d[I.id]) ? ' on' : ''}" type="button" aria-label="Save" data-id="${id}"></button></div><div class="info"><div class="br">${esc((brands[d[I.b]] || [])[1] || '')}</div><div class="ti">${esc(d[I.t])}</div><div class="pr"><b>Rs ${fmt(d[I.pr])}</b><s>${fmt(d[I.w])}</s></div><div class="sv">Save Rs ${fmt(d[I.w] - d[I.pr])}</div></div></a>`;
  };
  document.addEventListener('click', (ev) => {
    const heart = ev.target.closest('.heart');
    if (heart) { ev.preventDefault(); ev.stopPropagation(); toggleSave(heart.dataset.id, heart); return; }
    const c = ev.target.closest('a.card, a.card-lite, a.mini');
    if (c && !ev.metaKey && !ev.ctrlKey) { ev.preventDefault(); openQv(c.dataset.id); }
  });

  /* gallery: up to 3 photos on the product page (the first is already showing) */
  const galShards = new Map();
  const galOf = (pid) => {
    const n = Number(pid) % 251;   // the collector splits the photos into 251 files
    if (!Number.isFinite(n)) return Promise.resolve([]);
    if (!galShards.has(n)) galShards.set(n, fetch(`${base}d/g/${n}.json`).then((r) => (r.ok ? r.json() : {})).catch(() => ({})));
    return galShards.get(n).then((s) => s[pid] || []);
  };
  let galGo = null;
  const addGallery = async (d) => {
    galGo = null;
    const more = (await galOf(d[I.id])).slice(0, 2);
    const box = $('.qv-img', qv), gal = $('.gal', box);
    if (!more.length || !gal || qvDeal !== d) return;
    gal.insertAdjacentHTML('beforeend', more.map((u, i) => `<img src="${esc(u)}" alt="${esc(d[I.t])}, photo ${i + 2}" loading="lazy" decoding="async">`).join(''));
    const n = more.length + 1;
    box.insertAdjacentHTML('beforeend', `<button class="gal-arrow prev" type="button" aria-label="Previous photo">‹</button><button class="gal-arrow next" type="button" aria-label="Next photo">›</button><div class="gal-dots" aria-hidden="true">${'<i></i>'.repeat(n)}</div><span class="gal-count">1/${n}</span>`);
    const dots = $$('.gal-dots i', box), count = $('.gal-count', box);
    const at = () => Math.round(gal.scrollLeft / gal.clientWidth);
    const paintGal = () => { const k = at(); dots.forEach((x, i) => x.classList.toggle('on', i === k)); count.textContent = `${k + 1}/${n}`; };
    galGo = (step) => gal.scrollTo({ left: Math.max(0, Math.min(n - 1, at() + step)) * gal.clientWidth, behavior: 'smooth' });
    gal.addEventListener('scroll', () => requestAnimationFrame(paintGal), { passive: true });
    $('.gal-arrow.prev', box).onclick = () => galGo(-1);
    $('.gal-arrow.next', box).onclick = () => galGo(1);
    paintGal();
  };
  document.addEventListener('keydown', (ev) => {
    if (qv.hidden || !galGo || /INPUT|TEXTAREA/.test(document.activeElement.tagName)) return;
    if (ev.key === 'ArrowRight') galGo(1);
    if (ev.key === 'ArrowLeft') galGo(-1);
  });

  const qv = $('#qv');
  let qvDeal = null;
  const openQv = async (id) => {
    const d = items.get(id);
    if (!d) return;
    await brandsReady;
    qvDeal = d;
    const b = brands[d[I.b]] || ['', '', '', 0];
    const pills = [];
    if (d[I.ck] === 'l') pills.push('<span class="good">✓ Lowest price we\'ve seen</span>');
    if (d[I.ck] === 'd') pills.push('<span class="good">↓ Price dropped</span>');
    if (d[I.fl] & 2) pills.push(`<span class="warn">${(d[I.s] || []).length === 1 ? 'Last size left' : 'Only 2 sizes left'}</span>`);
    if (d[I.fl] & 1) pills.push('<span>New on sale today</span>');
    if (d[I.sm] && nowMin() - d[I.sm] < 24 * 60) pills.push(`<span>On sale since ${ago(d[I.sm])}</span>`);
    const facts = [d[I.u] ? 'Unstitched' : 'Ready to wear', d[I.k], d[I.f], d[I.pc] ? `${d[I.pc]} piece` : '', ({ W: 'Women', M: 'Men', K: d[I.kid] === 'B' ? 'Boys' : d[I.kid] === 'G' ? 'Girls' : 'Kids' })[d[I.g]]].filter(Boolean);
    const sizes = (d[I.s] || []).filter((s) => s && s !== 'Default Title');
    const fav = favs.includes(b[0]);
    qv.querySelector('.qv-panel').innerHTML = `
      <button class="x" type="button" data-close aria-label="Close">×</button>
      <div class="qv-img"><div class="gal"><img src="${esc(img(d[I.im], 900))}" alt="${esc(d[I.t])}"></div></div>
      <div class="qv-body">
        <div class="qv-brand"><a href="${base}brand/${esc(b[0])}/">${logo(d[I.b])}<span>${esc(b[1])}</span></a><button class="follow mini-follow${fav ? ' on' : ''}" type="button" data-brand="${esc(b[0])}">${fav ? '✓ Following' : 'Follow'}</button></div>
        <h2>${esc(d[I.t])}</h2>
        <div class="qv-price"><b>Rs ${fmt(d[I.pr])}</b><s>Rs ${fmt(d[I.w])}</s><span class="off">-${d[I.o]}%</span></div>
        <div class="qv-save">You save Rs ${fmt(d[I.w] - d[I.pr])}</div>
        ${d[I.ck] === 'x' ? '<p class="qv-warn">Heads up: this item\'s "was" price went up shortly before the sale, so the real saving is smaller than it looks.</p>' : ''}
        ${pills.length ? `<div class="qv-pills">${pills.join('')}</div>` : ''}
        <div class="qv-pills">${facts.map((f) => `<span>${esc(f)}</span>`).join('')}</div>
        ${(d[I.c] || []).length ? `<div class="qv-sec"><h4>Colour</h4><div class="qv-pills">${d[I.c].map((c) => `<span><i class="dot" style="background:${SW[c] || '#ccc'}"></i>${esc(c)}</span>`).join('')}</div></div>` : ''}
        ${sizes.length ? `<div class="qv-sec"><h4>Sizes in stock</h4><div class="sizes">${sizes.map((s) => `<span>${esc(s)}</span>`).join('')}</div></div>` : ''}
        <p class="qv-note">Price checked with ${esc(b[1])} in the last few minutes. Check the final price on their site. <button class="linkish report-open" type="button">Report a problem</button></p>
        <div class="qv-acts">
          <a class="btn pink shop" href="${esc(shopUrl(d))}" target="_blank" rel="noopener">Shop on ${esc(b[1])} ↗</a>
          <button class="btn icon-btn save${isSaved(d[I.id]) ? ' on' : ''}" type="button" aria-label="Save" data-id="${esc(d[I.id])}"><svg viewBox="0 0 24 24"><path d="M12 21s-7.5-4.6-9.6-9.2C.9 8.3 3 4.5 6.7 4.5c2.1 0 3.5 1.1 4.3 2.4.8-1.3 2.2-2.4 4.3-2.4 3.7 0 5.8 3.8 4.3 7.3C19.5 16.4 12 21 12 21Z"/></svg></button>
          <button class="btn icon-btn share" type="button" aria-label="Share"><svg viewBox="0 0 24 24"><path d="M18 16a3 3 0 0 0-2.4 1.2l-6.7-3.4a3 3 0 0 0 0-1.6l6.7-3.4A3 3 0 1 0 15 7l-6.7 3.4a3 3 0 1 0 0 3.2L15 17a3 3 0 1 0 3-1Z"/></svg></button>
        </div>
      </div>`;
    qv.hidden = false; lock();
    addGallery(d);
    Taste.learn(d, 0.25, false);
    if (location.hash !== `#p=${id}`) history.pushState({ qv: id }, '', `#p=${id}`);
    qv.querySelector('.x').focus();
  };
  const closeQv = () => {
    if (qv.hidden) return;
    qv.hidden = true; unlock();
    if (location.hash.startsWith('#p=')) history.pushState({}, '', location.pathname + location.search);
  };
  qv.addEventListener('click', async (ev) => {
    if (ev.target.closest('[data-close]')) return closeQv();
    const s = ev.target.closest('.icon-btn.save');
    if (s) return toggleSave(s.dataset.id);
    if (ev.target.closest('.report-open')) return openReport(qvDeal);
    if (ev.target.closest('.share')) {
      const d = qvDeal, url = location.href;
      const text = `${(brands[d[I.b]] || [])[1]}: ${d[I.t]}\nRs ${fmt(d[I.pr])} (was Rs ${fmt(d[I.w])}, ${d[I.o]}% off)\nFound on Sale Mela, every sale from Pakistani brands in one place`;
      if (navigator.share) { try { await navigator.share({ title: d[I.t], text, url }); } catch {} }
      else { try { await navigator.clipboard.writeText(`${text}\n${url}`); toast('Link copied'); } catch { toast(url); } }
    }
  });
  window.addEventListener('popstate', () => {
    const m = location.hash.match(/^#p=(.+)$/);
    if (m && items.has(decodeURIComponent(m[1]))) openQv(decodeURIComponent(m[1])); else if (!qv.hidden) { qv.hidden = true; unlock(); }
  });
  const openFromHash = () => {
    const m = location.hash.match(/^#p=(.+)$/);
    if (m && items.has(decodeURIComponent(m[1])) && qv.hidden) openQv(decodeURIComponent(m[1]));
  };

  /* ------------------------------------------------------------ small dialogs: report a problem, feedback */
  const dlg = $('#dlg');
  const openDlg = (html) => { dlg.querySelector('.dlg-panel').innerHTML = `<button class="x" type="button" data-close aria-label="Close">×</button>${html}`; dlg.hidden = false; lock(); };
  const REASONS = [['price', 'Wrong price'], ['soldout', 'Sold out or not on sale'], ['category', 'Wrong category, gender or details'], ['broken', "Link or photo doesn't work"], ['other', 'Something else']];
  const openReport = (d) => {
    if (!d) return;
    openDlg(`<h2>Report a problem</h2><p class="muted">${esc(d[I.t])}</p>
      <div class="reasons">${REASONS.map(([k, l]) => `<label class="reason"><input type="radio" name="reason" value="${k}"><span>${l}</span></label>`).join('')}</div>
      <textarea maxlength="300" placeholder="Anything to add? (optional)"></textarea>
      <button class="btn pink wide send-report" type="button" disabled>Send report</button>`);
    dlg.querySelector('.dlg-panel').onchange = () => { dlg.querySelector('.send-report').disabled = !dlg.querySelector('input[name=reason]:checked'); };
    dlg.querySelector('.send-report').onclick = async (ev) => {
      ev.target.disabled = true; ev.target.textContent = 'Sending…';
      try {
        const fb = await Acct.firebase();
        await fb.addDoc(fb.collection(fb.db, 'reports'), {
          deal: appId(d), brand: (brands[d[I.b]] || [])[0], title: d[I.t].slice(0, 300), url: (siteOf(d[I.b]) + d[I.p]).slice(0, 600),
          price: d[I.pr], reason: dlg.querySelector('input[name=reason]:checked').value, note: dlg.querySelector('textarea').value.slice(0, 300),
          uid: Acct.user?.uid ?? null, platform: 'web', createdAt: fb.serverTimestamp(),
        });
        closePanel('dlg'); toast("Thanks! We'll look into it.");
      } catch { ev.target.disabled = false; ev.target.textContent = 'Send report'; toast("Couldn't send. Check your connection and try again."); }
    };
  };
  const openFeedback = () => {
    openDlg(`<h2>How is Sale Mela for you?</h2><p class="muted">Honest answers help most, good or bad.</p>
      <div class="stars" role="radiogroup" aria-label="Rating">${[1, 2, 3, 4, 5].map((n) => `<button type="button" role="radio" aria-checked="false" data-n="${n}" aria-label="${['Not useful', 'Could be better', 'Okay', 'Good', 'Love it'][n - 1]}">★</button>`).join('')}</div>
      <p class="stars-label muted">&nbsp;</p>
      <textarea maxlength="500" placeholder="Tell us what you like or what's missing (optional)"></textarea>
      <button class="btn pink wide send-fb" type="button" disabled>Send feedback</button>`);
    let stars = 0;
    dlg.querySelector('.stars').onclick = (ev) => {
      const b = ev.target.closest('button'); if (!b) return;
      stars = +b.dataset.n;
      $$('.stars button', dlg).forEach((x) => { x.classList.toggle('on', +x.dataset.n <= stars); x.setAttribute('aria-checked', +x.dataset.n === stars); });
      dlg.querySelector('.stars-label').textContent = b.getAttribute('aria-label');
      dlg.querySelector('.send-fb').disabled = false;
    };
    dlg.querySelector('.send-fb').onclick = async (ev) => {
      ev.target.disabled = true; ev.target.textContent = 'Sending…';
      try {
        const fb = await Acct.firebase();
        await fb.addDoc(fb.collection(fb.db, 'feedback'), { stars, text: dlg.querySelector('textarea').value.slice(0, 500), version: 'web', platform: 'web', uid: Acct.user?.uid ?? null, createdAt: fb.serverTimestamp() });
        closePanel('dlg'); toast('Thank you! Your feedback helps a lot.');
      } catch { ev.target.disabled = false; ev.target.textContent = 'Send feedback'; toast("Couldn't send. Check your connection and try again."); }
    };
  };

  /* ------------------------------------------------------------ account: the app's Firebase sign-in and sync */
  const FBV = '10.12.5';
  const Acct = {
    user: null, _fb: null, _timer: null,
    async firebase() {
      if (this._fb) return this._fb;
      if (!SM.fb?.apiKey) throw new Error('no firebase');
      this._fb = (async () => {
        const [app, auth, fs] = await Promise.all([
          import(`https://www.gstatic.com/firebasejs/${FBV}/firebase-app.js`),
          import(`https://www.gstatic.com/firebasejs/${FBV}/firebase-auth.js`),
          import(`https://www.gstatic.com/firebasejs/${FBV}/firebase-firestore.js`),
        ]);
        const a = app.initializeApp(SM.fb);
        const fb = { ...auth, ...fs, auth: auth.getAuth(a), db: fs.getFirestore(a) };
        auth.onAuthStateChanged(fb.auth, (u) => this.changed(u));
        return fb;
      })();
      return this._fb;
    },
    async changed(u) {
      this.user = u;
      if (u) { store.set('sm-signed', 1); await this.syncDown(u); } else store.del('sm-signed');
      this.paintButton();
      if (!$('#acct').hidden) renderAcct();
    },
    async syncDown(u) {
      try {
        const fb = await this.firebase();
        const ref = fb.doc(fb.db, 'users', u.uid);
        const snap = await fb.getDoc(ref);
        const data = snap.exists() ? snap.data() : {};
        const have = new Set(saved.map((j) => j.id));
        for (const j of data.saved || []) if (j && j.id && !have.has(j.id)) saved.push(j);
        favs = [...new Set([...favs, ...(data.favBrands || [])])];
        const mine = Taste.n, before = Taste.raw;
        if (data.taste) { Taste.load(data.taste); if (Taste.n < mine) Taste.load(before); }
        store.set('sm-saved2', saved); store.set('sm-fav', favs); store.set('sm-taste', Taste.raw);
        const p = u.providerData[0];
        await fb.setDoc(ref, {
          name: u.displayName ?? null, email: u.email ?? null, photo: u.photoURL ?? null, provider: p ? p.providerId : null, platform: 'web',
          lastSeen: fb.serverTimestamp(), ...(snap.exists() ? {} : { createdAt: fb.serverTimestamp() }),
          saved: saved.slice(0, 200), favBrands: favs, taste: Taste.raw,
        }, { merge: true });
        paint(); refreshPersonal();
      } catch (e) { console.warn('sync failed', e); }
    },
    push(now = true) {
      if (!this.user) return;
      clearTimeout(this._timer);
      const send = async () => {
        try {
          const fb = await this.firebase();
          await fb.setDoc(fb.doc(fb.db, 'users', this.user.uid), { saved: saved.slice(0, 200), favBrands: favs, taste: Taste.raw, lastSeen: fb.serverTimestamp() }, { merge: true });
        } catch (e) { console.warn('push failed', e); }
      };
      if (now) send(); else this._timer = setTimeout(send, 2500);
    },
    paintButton() {
      const l = $('.acct-label'); const b = $('.acct-btn');
      if (!b) return;
      if (this.user) {
        const n = (this.user.displayName || this.user.email || '?').trim();
        b.classList.add('in'); b.dataset.initial = n[0].toUpperCase();
        if (l) l.textContent = n.split(/[\s@]/)[0];
      } else { b.classList.remove('in'); if (l) l.textContent = 'Sign in'; }
    },
  };
  const authMsg = (e) => ({
    'auth/invalid-credential': 'Email or password is wrong. Try again, or reset your password.',
    'auth/wrong-password': 'Email or password is wrong. Try again, or reset your password.',
    'auth/user-not-found': 'Email or password is wrong. Try again, or reset your password.',
    'auth/email-already-in-use': 'There\'s already an account with this email. Log in instead.',
    'auth/weak-password': 'Use at least 6 characters for your password.',
    'auth/invalid-email': 'That email address doesn\'t look right.',
    'auth/missing-password': 'Enter your password.',
    'auth/too-many-requests': 'Too many tries. Wait a minute and try again.',
    'auth/network-request-failed': 'No connection. Check your internet and try again.',
    'auth/unauthorized-domain': 'Sign-in isn\'t enabled for this website address yet (Firebase: Authentication → Settings → Authorized domains).',
    'auth/popup-blocked': 'Your browser blocked the sign-in window. Allow pop-ups for this site and try again.',
  }[e?.code] || 'Something went wrong. Please try again.');
  let acctMode = 'start';   // start | login | signup | reset
  const WHO = ['Everyone', 'Women', 'Men', 'Boys', 'Girls'];
  const renderAcct = async () => {
    await brandsReady;
    const u = Acct.user;
    const who = store.get('sm-who', 'Everyone');
    const followed = favs.map((id) => brands[bIndex(id)]).filter(Boolean);
    let top;
    if (u) {
      const n = u.displayName || u.email;
      top = `<div class="me"><span class="avatar">${esc((n || '?')[0].toUpperCase())}</span><div><b>${esc(n)}</b>${u.displayName ? `<small>${esc(u.email || '')}</small>` : ''}</div></div>
        <p class="muted small">Your saved items, followed brands and taste sync with the Sale Mela app on your phone.</p>`;
    } else if (acctMode === 'start') {
      top = `<div class="signin"><h3>Sign in to Sale Mela</h3><p class="muted small">Use the same account as the app: your saved items and brand alerts follow you. Browsing works without an account.</p>
        <button class="btn wide g-btn" type="button"><svg viewBox="0 0 48 48"><path fill="#FFC107" d="M43.6 20.5H42V20H24v8h11.3C33.7 32.7 29.2 36 24 36c-6.6 0-12-5.4-12-12s5.4-12 12-12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 12.9 4 4 12.9 4 24s8.9 20 20 20 20-8.9 20-20c0-1.3-.1-2.4-.4-3.5z"/><path fill="#FF3D00" d="m6.3 14.7 6.6 4.8C14.7 15.1 19 12 24 12c3.1 0 5.8 1.2 7.9 3.1l5.7-5.7C34 6.1 29.3 4 24 4 16.3 4 9.7 8.3 6.3 14.7z"/><path fill="#4CAF50" d="M24 44c5.2 0 9.9-2 13.4-5.2l-6.2-5.2C29.2 35.1 26.7 36 24 36c-5.2 0-9.6-3.3-11.3-8l-6.5 5C9.5 39.6 16.2 44 24 44z"/><path fill="#1976D2" d="M43.6 20.5H42V20H24v8h11.3c-.8 2.2-2.2 4.2-4.1 5.6l6.2 5.2C37 39.2 44 34 44 24c0-1.3-.1-2.4-.4-3.5z"/></svg>Continue with Google</button>
        <button class="btn wide" type="button" data-mode="login">Use email instead</button></div>`;
    } else {
      const signup = acctMode === 'signup', reset = acctMode === 'reset';
      top = `<form class="email-form" novalidate><h3>${signup ? 'Create your account' : reset ? 'Reset your password' : 'Log in with email'}</h3>
        ${signup ? '<label>Your name<input name="name" autocomplete="name"></label>' : ''}
        <label>Email<input name="email" type="email" autocomplete="email" required></label>
        ${reset ? '' : `<label>Password<input name="pw" type="password" autocomplete="${signup ? 'new-password' : 'current-password'}" minlength="6" required></label>`}
        <p class="form-err" role="alert"></p>
        <button class="btn pink wide" type="submit">${signup ? 'Create account' : reset ? 'Send reset link' : 'Log in'}</button>
        <div class="form-links">${reset ? '<button type="button" class="linkish" data-mode="login">Back to log in</button>' : signup ? '<button type="button" class="linkish" data-mode="login">Already have an account? Log in</button>' : '<button type="button" class="linkish" data-mode="signup">New here? Create an account</button><button type="button" class="linkish" data-mode="reset">Forgot password?</button>'}
        <button type="button" class="linkish" data-mode="start">Other ways to sign in</button></div></form>`;
    }
    $('.acct-body').innerHTML = `${top}
      <div class="acct-sec"><h4>Shopping for</h4><div class="opts">${WHO.map((w) => `<button class="opt who-pref" type="button" data-who="${w}" aria-pressed="${who === w}">${w}</button>`).join('')}</div></div>
      <div class="acct-sec"><h4>Brands you follow${followed.length ? ` · ${followed.length}` : ''}</h4>${followed.length ? `<div class="fol">${followed.map((b) => `<div class="fol-row"><a href="${base}brand/${esc(b[0])}/">${logo(bIndex(b[0]), 28)}<span>${esc(b[1])}<small>${b[4] ? `${fmt(b[4])} on sale · up to ${b[5]}%` : b[7] ? 'Sale live on their site' : 'No sale right now'}</small></span></a><button class="bell on" type="button" data-brand="${esc(b[0])}" aria-label="Unfollow"></button></div>`).join('')}</div>` : `<p class="muted small">Tap Follow on any brand. ${u ? 'The app on your phone' : 'With an account, the app'} tells you the moment its sale starts.</p>`}</div>
      <div class="acct-sec links"><button class="row-btn fb-open" type="button">Send feedback</button><a class="row-btn" href="mailto:salemela.app@gmail.com">Contact us</a><a class="row-btn" href="${'https://github.com/masabomair/pkdeals/releases/latest/download/SaleMela.apk'}">Get the Android app</a>
      ${u ? '<button class="row-btn signout" type="button">Sign out</button><button class="row-btn danger del-acct" type="button">Delete my account</button>' : ''}</div>`;
  };
  $('.acct-btn')?.addEventListener('click', async () => {
    acctMode = 'start'; await renderAcct(); $('#acct').hidden = false; lock();
    Acct.firebase().catch(() => {});
  });
  $('#acct').addEventListener('click', async (ev) => {
    const t = ev.target;
    const mode = t.closest('[data-mode]');
    if (mode) { acctMode = mode.dataset.mode; return renderAcct(); }
    const wp = t.closest('.who-pref');
    if (wp) { store.set('sm-who', wp.dataset.who); renderAcct(); refreshPersonal(); return toast(`Shopping for ${wp.dataset.who}`); }
    if (t.closest('.fb-open')) return openFeedback();
    if (t.closest('.g-btn')) {
      try { const fb = await Acct.firebase(); const p = new fb.GoogleAuthProvider(); p.setCustomParameters({ prompt: 'select_account' }); await fb.signInWithPopup(fb.auth, p); toast('Signed in'); }
      catch (e) { if (e?.code !== 'auth/popup-closed-by-user' && e?.code !== 'auth/cancelled-popup-request') toast(authMsg(e)); }
    }
    if (t.closest('.signout')) {
      const fb = await Acct.firebase(); await fb.signOut(fb.auth);
      // like the app: the account's items leave this browser (they stay in the account)
      saved = []; favs = []; store.set('sm-saved2', saved); store.set('sm-fav', favs); paint(); refreshPersonal(); renderAcct(); toast('Signed out');
    }
    if (t.closest('.del-acct')) {
      openDlg(`<h2>Delete your account?</h2><p class="muted">This permanently deletes your Sale Mela account and the saved items and brand alerts stored with it. This can't be undone.</p>
        <div class="dlg-acts"><button class="btn" type="button" data-close>Keep account</button><button class="btn danger-btn do-del" type="button">Delete account</button></div>`);
      dlg.querySelector('.do-del').onclick = async () => {
        const fb = await Acct.firebase(); const u = fb.auth.currentUser; if (!u) return;
        try {
          if (u.providerData.some((p) => p.providerId === 'google.com')) await fb.reauthenticateWithPopup(u, new fb.GoogleAuthProvider());
          else {
            const pw = prompt('For your security, enter your password to delete the account.');
            if (!pw) return;
            await fb.reauthenticateWithCredential(u, fb.EmailAuthProvider.credential(u.email, pw));
          }
          await fb.deleteDoc(fb.doc(fb.db, 'users', u.uid)).catch(() => {});
          await fb.deleteUser(u);
          saved = []; favs = []; store.set('sm-saved2', saved); store.set('sm-fav', favs); paint();
          closePanel('dlg'); renderAcct(); toast('Your account and its data were deleted.');
        } catch (e) { toast(authMsg(e)); }
      };
    }
  });
  $('#acct').addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const f = ev.target, err = $('.form-err', f), btn = $('button[type=submit]', f);
    const email = f.email.value.trim(), pw = f.pw?.value || '', name = f.name?.value?.trim() || '';
    if (!email) { err.textContent = 'Enter your email address.'; return; }
    if (acctMode !== 'reset' && pw.length < 6) { err.textContent = 'Use at least 6 characters for your password.'; return; }
    btn.disabled = true; err.textContent = '';
    try {
      const fb = await Acct.firebase();
      if (acctMode === 'reset') { await fb.sendPasswordResetEmail(fb.auth, email); toast('Check your email for a reset link.'); acctMode = 'login'; renderAcct(); return; }
      if (acctMode === 'signup') {
        const c = await fb.createUserWithEmailAndPassword(fb.auth, email, pw);
        if (name) { await fb.updateProfile(c.user, { displayName: name }); await Acct.changed(fb.auth.currentUser); }
        toast('Account created. Welcome to Sale Mela!');
      } else { await fb.signInWithEmailAndPassword(fb.auth, email, pw); toast('Signed in'); }
    } catch (e) { err.textContent = authMsg(e); btn.disabled = false; }
  });
  // signed in before on this browser: reconnect quietly once the page is idle
  if (store.get('sm-signed', 0)) setTimeout(() => Acct.firebase().catch(() => {}), 300);

  /* ------------------------------------------------------------ swipe deck: today's 10 picks */
  let deckPool = null;
  const loadDeckPool = async () => {
    if (!deckPool) deckPool = fetch(`${base}d/deck.json`).then((r) => r.json()).then((rows) => { rows.forEach((d) => items.has(d[I.id]) || items.set(d[I.id], d)); return rows; });
    return deckPool;
  };
  const isFor = (d, who) => who === 'Everyone' || (who === 'Women' && d[I.g] === 'W') || (who === 'Men' && d[I.g] === 'M') || (who === 'Boys' && d[I.g] === 'K' && d[I.kid] !== 'G') || (who === 'Girls' && d[I.g] === 'K' && d[I.kid] !== 'B');
  const today = () => new Date().toISOString().slice(0, 10);
  const makeDeck = (pool, who, n = 10) => {
    const seen = new Set(store.get('sm-swiped', []));
    const good = pool.filter((d) => isFor(d, who) && !seen.has(d[I.id]));
    const shuf = (a) => { for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
    if (!Taste.ready) {
      // first deck: as different as possible (brand, kind, fabric, price band), so a few swipes teach a lot
      const out = [], ub = new Set(), uk = new Set(); const src = shuf([...good]);
      for (let pass = 0; pass < 3 && out.length < n; pass++) for (const d of src) {
        if (out.length >= n) break;
        const key = `${d[I.u]}|${d[I.k]}|${d[I.f]}|${Taste.band(d[I.pr])}`;
        if (out.includes(d) || (pass < 2 && ub.has(d[I.b])) || (pass === 0 && uk.has(key))) continue;
        out.push(d); ub.add(d[I.b]); uk.add(key);
      }
      return out;
    }
    const ranked = shuf(good.sort((a, b) => Taste.rank(b) - Taste.rank(a)).slice(0, 200));
    const out = [], per = {};
    for (const d of ranked) { if (out.length >= n - 2) break; if ((per[d[I.b]] || 0) >= 2) continue; per[d[I.b]] = (per[d[I.b]] || 0) + 1; out.push(d); }
    const wild = good.filter((d) => !out.includes(d));
    for (let i = 0; i < 2 && wild.length; i++) out.splice(Math.floor(Math.random() * (out.length + 1)), 0, wild.splice(Math.floor(Math.random() * wild.length), 1)[0]);
    return out;
  };
  const deckEl = $('#deck');
  const openDeck = async () => {
    await brandsReady;
    deckEl.hidden = false; lock();
    const panel = $('.deck-panel', deckEl);
    const who = store.get('sm-who', null);
    if (!who) {
      panel.innerHTML = `<button class="x" type="button" data-close aria-label="Close">×</button><div class="deck-ask"><h2>Who do you shop for?</h2><p class="muted">Home shows these first. You can change it any time.</p>
        <div class="who-grid">${WHO.slice(1).concat('Everyone').map((w) => `<button class="who-pick" type="button" data-who="${w}">${w}</button>`).join('')}</div></div>`;
      panel.onclick = (ev) => { const b = ev.target.closest('.who-pick'); if (b) { store.set('sm-who', b.dataset.who); panel.onclick = null; openDeck(); } };
      return;
    }
    panel.innerHTML = '<button class="x" type="button" data-close aria-label="Close">×</button><div class="deck-load"><div class="skel"></div></div>';
    const deck = makeDeck(await loadDeckPool(), who);
    let i = 0;
    const liked = [];
    const draw = () => {
      if (i >= deck.length) return finish();
      const d = deck[i], nx = deck[i + 1];
      panel.innerHTML = `<button class="x" type="button" data-close aria-label="Close">×</button>
        <div class="deck-head"><h2>Swipe to show your style</h2><p class="muted">Right if you like it, left if not.</p></div>
        <div class="stack">${nx ? `<div class="scard back"><img src="${esc(img(nx[I.im], 600))}" alt=""></div>` : ''}
          <div class="scard top" data-id="${esc(d[I.id])}"><img src="${esc(img(d[I.im], 700))}" alt="${esc(d[I.t])}" draggable="false">
            <span class="stamp like">LIKE</span><span class="stamp nope">NOPE</span><span class="off">-${d[I.o]}%</span>
            <div class="scap"><small>${esc((brands[d[I.b]] || [])[1])}</small><b>${esc(d[I.t])}</b><span>Rs ${fmt(d[I.pr])} <s>${fmt(d[I.w])}</s></span></div></div></div>
        <div class="deck-btns"><button class="round nope-btn" type="button" aria-label="Not for me">✕</button><button class="round save-btn" type="button" aria-label="Save">♥</button><button class="round like-btn" type="button" aria-label="Like">✓</button></div>
        <p class="deck-n muted">${i + 1} of ${deck.length}</p>`;
      const top = $('.scard.top', panel);
      let sx = 0, dx = 0, dragging = false;
      top.addEventListener('pointerdown', (e) => { dragging = true; sx = e.clientX; top.setPointerCapture(e.pointerId); top.style.transition = 'none'; });
      top.addEventListener('pointermove', (e) => {
        if (!dragging) return; dx = e.clientX - sx;
        top.style.transform = `translateX(${dx}px) rotate(${dx / 18}deg)`;
        $('.stamp.like', top).style.opacity = Math.max(0, Math.min(1, dx / 90));
        $('.stamp.nope', top).style.opacity = Math.max(0, Math.min(1, -dx / 90));
      });
      const end = () => {
        if (!dragging) return; dragging = false; top.style.transition = '';
        if (Math.abs(dx) > 110) decide(dx > 0 ? 'like' : 'nope');
        else if (Math.abs(dx) < 6) openQv(d[I.id]);
        else { top.style.transform = ''; $$('.stamp', top).forEach((s) => (s.style.opacity = 0)); }
        dx = 0;
      };
      top.addEventListener('pointerup', end); top.addEventListener('pointercancel', end);
      $('.nope-btn', panel).onclick = () => decide('nope');
      $('.like-btn', panel).onclick = () => decide('like');
      $('.save-btn', panel).onclick = () => decide('save');
    };
    const decide = (what) => {
      const d = deck[i], top = $('.scard.top', panel);
      if (what === 'like') { Taste.learn(d, 1); liked.push(d); }
      if (what === 'nope') Taste.learn(d, -0.6);
      if (what === 'save') { if (!isSaved(d[I.id])) toggleSave(d[I.id]); liked.push(d); }
      const sw = store.get('sm-swiped', []); sw.push(d[I.id]); store.set('sm-swiped', sw.slice(-600));
      const dir = what === 'nope' ? -1 : 1;
      top.style.transform = `translateX(${dir * 700}px) rotate(${dir * 30}deg)`; top.style.opacity = 0;
      $(`.stamp.${what === 'nope' ? 'nope' : 'like'}`, top).style.opacity = 1;
      i++; setTimeout(draw, 220);
    };
    const finish = () => {
      store.set('sm-deckday', today());
      const likes = Taste.top();
      panel.innerHTML = `<button class="x" type="button" data-close aria-label="Close">×</button><div class="deck-done"><div class="spark">✦</div><h2>Your Home is tuned to you</h2>
        <p class="muted">Deals like the ones you liked now come first. It keeps learning from what you save and open.</p>
        ${likes.length ? `<div class="qv-pills center">${likes.map((l) => `<span>${esc(l)}</span>`).join('')}</div>` : ''}
        <button class="btn pink wide see-picks" type="button">See my picks</button></div>`;
      $('.see-picks', panel).onclick = () => { closePanel('deck'); refreshPersonal(); $('.foryou')?.scrollIntoView({ behavior: 'smooth', block: 'center' }); };
    };
    draw();
  };
  $$('.deck-open').forEach((b) => b.addEventListener('click', openDeck));

  /* ------------------------------------------------------------ home: personal parts */
  function renderMine() {
    const box = $('.mine'); if (!box || !brands.length) return;
    const fol = favs.map((id) => [bIndex(id), id]).filter(([bi]) => bi >= 0);
    box.hidden = !fol.length;
    $('.mine-chips', box).innerHTML = fol.map(([bi]) => { const b = brands[bi]; return `<a class="bchip" href="${base}brand/${esc(b[0])}/">${logo(bi, 52)}<b>${esc(b[1])}</b><small>${b[4] ? `up to ${b[5]}%` : b[7] ? 'sale live' : 'no sale'}</small></a>`; }).join('');
  }
  async function refreshPersonal() {
    renderMine();
    const fy = $('.foryou');
    const picks = $('.picks-wrap');
    if (picks) picks.hidden = store.get('sm-deckday', '') === today();
    if (!fy) return;
    if (!Taste.ready) { fy.hidden = true; return; }
    const pool = await loadDeckPool();
    const who = store.get('sm-who', 'Everyone');
    const all = [...new Map([...pool, ...items.values()].map((d) => [d[I.id], d])).values()].filter((d) => isFor(d, who));
    const out = [], per = {};
    for (const d of all.sort((a, b) => Taste.rank(b) - Taste.rank(a))) { if ((per[d[I.b]] || 0) >= 2) continue; per[d[I.b]] = (per[d[I.b]] || 0) + 1; out.push(d); if (out.length >= 16) break; }
    $('.track', fy).innerHTML = out.map(cardHtml).join('');
    const why = Taste.top(3);
    $('.foryou-why', fy).textContent = why.length ? `Because you like ${why.join(', ')}` : 'From what you liked and saved';
    fy.hidden = false;
  }

  /* ------------------------------------------------------------ home: rails, counter, just dropped */
  if (SM.items) Object.values(SM.items).forEach((d) => items.set(d[I.id], d));
  $$('.rail').forEach((r) => {
    const t = $('.track', r);
    $('.prev', r)?.addEventListener('click', () => t.scrollBy({ left: -t.clientWidth * 0.9, behavior: 'smooth' }));
    $('.next', r)?.addEventListener('click', () => t.scrollBy({ left: t.clientWidth * 0.9, behavior: 'smooth' }));
  });
  $$('.dropped .card').forEach((c) => {
    const d = items.get(c.dataset.id); if (!d || !d[I.sm]) return;
    const t = document.createElement('span'); t.className = 'ago'; t.textContent = ago(d[I.sm]);
    $('.ph', c).append(t);
  });
  const num = $('.hero .num');
  if (num && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
    const to = +num.dataset.to, t0 = performance.now();
    const step = (t) => { const k = Math.min(1, (t - t0) / 1100), e = 1 - Math.pow(1 - k, 3); num.textContent = fmt(Math.round(to * e)); if (k < 1) requestAnimationFrame(step); };
    requestAnimationFrame(step);
  }
  const bfind = $('.bfind input');
  if (bfind) bfind.addEventListener('input', () => { const q = bfind.value.trim().toLowerCase(); $$('.brow').forEach((r) => { r.hidden = q && !r.dataset.name.includes(q); }); });

  /* ------------------------------------------------------------ search suggestions (as in the app) */
  let sugData = null;
  const sugLoad = () => (sugData ||= fetch(`${base}d/suggest.json`).then((r) => r.json()).catch(() => ({ terms: [], cats: [], popular: [] })));
  const recent = () => store.get('sm-recent', []);
  const remember = (q) => { q = q.trim(); if (q) store.set('sm-recent', [q, ...recent().filter((x) => x !== q)].slice(0, 8)); };
  const SG = { g: { W: 'W', M: 'M', B: 'B', G: 'G' } };
  const hl = (text, q) => { const i = text.toLowerCase().indexOf(q); return i < 0 ? esc(text) : `${esc(text.slice(0, i))}<b>${esc(text.slice(i, i + q.length))}</b>${esc(text.slice(i + q.length))}`; };
  $$('form.search, form.hero-search').forEach((form) => {
    const input = $('input', form);
    if (!input) return;
    form.classList.add('sug-host');
    const box = document.createElement('div');
    box.className = 'sug-box'; box.id = `sug-${Math.random().toString(36).slice(2, 8)}`; box.setAttribute('role', 'listbox'); box.hidden = true;
    form.append(box);
    input.setAttribute('role', 'combobox'); input.setAttribute('aria-autocomplete', 'list'); input.setAttribute('aria-controls', box.id); input.setAttribute('aria-expanded', 'false');
    let active = -1;
    const opts = () => $$('.sug-opt', box);
    const setActive = (i) => {
      const o = opts(); if (!o.length) return;
      active = (i + o.length) % o.length;
      o.forEach((x, k) => x.classList.toggle('on', k === active));
      input.setAttribute('aria-activedescendant', o[active].id);
      o[active].scrollIntoView({ block: 'nearest' });
    };
    const head = (t) => `<div class="sug-head">${t}</div>`;
    let n = 0;
    const opt = (href, html, extra = '', q = '') => `<a class="sug-opt" role="option" id="${box.id}-${n++}" href="${href}"${q ? ` data-q="${esc(q)}"` : ''}>${html}${extra ? `<small>${extra}</small>` : ''}</a>`;
    const render = async () => {
      const q = input.value.trim().toLowerCase();
      const [s] = await Promise.all([sugLoad(), brandsReady]);
      if (input.value.trim().toLowerCase() !== q) return;   // typed on meanwhile
      n = 0; active = -1;
      let h = '';
      if (!q) {
        const r = recent();
        if (r.length) h += `<div class="sug-head row">Recent searches<button type="button" class="linkish sug-clear">Clear</button></div><div class="sug-chips">${r.map((x) => `<a class="sug-chip sug-opt" role="option" id="${box.id}-${n++}" data-q="${esc(x)}" href="${base}search/?q=${encodeURIComponent(x)}">${esc(x)}</a>`).join('')}</div>`;
        h += head('Popular right now') + `<div class="sug-chips">${s.popular.map((x) => `<a class="sug-chip sug-opt" role="option" id="${box.id}-${n++}" data-q="${esc(x)}" href="${base}search/?q=${encodeURIComponent(x)}">${esc(x)}</a>`).join('')}</div>`;
        const top = brands.filter((b) => b[4]).slice(0, 6);
        h += head('Biggest sales') + top.map((b) => opt(`${base}brand/${esc(b[0])}/`, `<span class="sug-l"><span class="sug-logo">${logo(brands.indexOf(b), 26)}</span><span class="sug-t" translate="no">${esc(b[1])}</span></span>`, `${fmt(b[4])} on sale · up to ${b[5]}% off`)).join('');
      } else {
        const cats = s.cats.filter(([l]) => { const x = l.toLowerCase(); return x.startsWith(q) || x.includes(` ${q}`) || x.includes(`/${q}`) || (q.length >= 3 && x.includes(q)); }).slice(0, 5);
        if (cats.length) h += head('Categories') + cats.map(([l, g, p, v, c]) => opt(`${base}search/?${p}=${encodeURIComponent(v)}`, `<span class="sug-l"><span class="sug-t">${hl(l, q)}<em>${esc(g)}</em></span></span>`, `${fmt(c)} deals`)).join('');
        const bs = brands.filter((b) => b[1].toLowerCase().includes(q) || b[0].includes(q.replace(/\s+/g, '')))
          .sort((a, b) => (b[1].toLowerCase().startsWith(q) ? 1 : 0) - (a[1].toLowerCase().startsWith(q) ? 1 : 0) || b[4] - a[4]).slice(0, 5);
        if (bs.length) h += head('Brands') + bs.map((b) => opt(`${base}brand/${esc(b[0])}/`, `<span class="sug-l"><span class="sug-logo">${logo(brands.indexOf(b), 26)}</span><span class="sug-t" translate="no">${hl(b[1], q)}</span></span>`, b[4] ? `${fmt(b[4])} on sale · up to ${b[5]}% off` : b[7] ? 'Sale live on their website' : 'No sale right now')).join('');
        const terms = s.terms.filter(([t]) => t.startsWith(q) || t.includes(` ${q}`)).slice(0, 6);
        h += head('Search for') + opt(`${base}search/?q=${encodeURIComponent(input.value.trim())}`, `<span class="sug-l"><span class="sug-t">“${esc(input.value.trim())}”</span></span>`, 'all matching deals', input.value.trim())
          + terms.filter(([t]) => t !== q).map(([t, c]) => opt(`${base}search/?q=${encodeURIComponent(t)}`, `<span class="sug-l"><span class="sug-t">${hl(t, q)}</span></span>`, `${fmt(c)} deals`, t)).join('');
      }
      box.innerHTML = h;
      box.hidden = false; input.setAttribute('aria-expanded', 'true');
    };
    const hide = () => { box.hidden = true; input.setAttribute('aria-expanded', 'false'); input.removeAttribute('aria-activedescendant'); };
    let t;
    input.addEventListener('focus', render);
    input.addEventListener('input', () => { clearTimeout(t); t = setTimeout(render, 60); });
    input.addEventListener('keydown', (ev) => {
      if (box.hidden) return;
      if (ev.key === 'ArrowDown') { ev.preventDefault(); setActive(active + 1); }
      else if (ev.key === 'ArrowUp') { ev.preventDefault(); setActive(active - 1); }
      else if (ev.key === 'Enter' && active >= 0) { ev.preventDefault(); opts()[active].click(); }
      else if (ev.key === 'Escape') { ev.stopPropagation(); hide(); }
    });
    box.addEventListener('mousedown', (ev) => ev.preventDefault());   // keep focus in the box while clicking
    box.addEventListener('click', (ev) => {
      if (ev.target.closest('.sug-clear')) { store.del('sm-recent'); render(); return; }
      const a = ev.target.closest('.sug-opt');
      if (a?.dataset.q) remember(a.dataset.q);
    });
    input.addEventListener('blur', () => setTimeout(hide, 120));
    form.addEventListener('submit', () => remember(input.value));
  });

  /* ------------------------------------------------------------ Ask: the assistant */
  const askEl = $('#ask'), log = $('.ask-log');
  let assistant = null, askAll = [], askLoaded = 0, askChunks = 0, askDone = false, askLoading = null;
  const askLoad = () => {
    if (askLoading) return askLoading;
    askLoading = (async () => {
      const [mod, T, meta] = await Promise.all([import(`${base}assets/ask.js`), fetch(`${base}d/ask.json`).then((r) => r.json()), fetch(`${base}d/all/meta.json`).then((r) => r.json()), brandsReady]);
      assistant = { ...mod, ...mod.makeAssistant(T) };
      askChunks = meta.chunks;
      (async () => {
        for (let i = 0; i < askChunks; i++) {
          const rows = await fetch(`${base}d/all/${i}.json`).then((r) => r.json());
          rows.forEach((d) => { askAll.push(d); items.has(d[I.id]) || items.set(d[I.id], d); });
          askLoaded = i + 1;
          if (askLoaded === askChunks) { askDone = true; document.dispatchEvent(new Event('ask-done')); }
        }
      })();
    })();
    return askLoading;
  };
  const say = (who, html) => { const m = document.createElement('div'); m.className = `msg ${who}`; m.innerHTML = html; log.append(m); log.scrollTop = log.scrollHeight; return m; };
  const SUGGEST = ['Lawn 3 piece under 3000', "Men's black kurta", 'Eid dress for my daughter', 'Winter khaddar unstitched', 'Biggest discounts today', 'Is Khaadi on sale?', 'bachon ke kapre 2k tak'];
  const openAsk = () => {
    askEl.hidden = false; lock();
    if (!log.children.length) say('bot', `Hi! I'm the Sale Mela assistant. Tell me what you're shopping for and I'll find it in today's sales. English or Roman Urdu, both are fine.<div class="sugg">${SUGGEST.map((s) => `<button type="button" class="sug">${esc(s)}</button>`).join('')}</div>`);
    $('.ask-form input').focus();
    askLoad().catch(() => {});
  };
  $('.ask-fab')?.addEventListener('click', openAsk);
  askEl.addEventListener('click', (ev) => {
    if (ev.target.closest('[data-close]') || ev.target === askEl) { askEl.hidden = true; unlock(); }
    const s = ev.target.closest('.sug'); if (s) ask(s.textContent);
  });
  $('.ask-form')?.addEventListener('submit', (ev) => { ev.preventDefault(); const i = $('.ask-form input'); const t = i.value.trim(); if (t) { i.value = ''; ask(t); } });
  const searchUrl = (f, extra) => {
    const p = new URLSearchParams();
    const G = { Women: 'W', Men: 'M', Boys: 'B', Girls: 'G', Kids: 'K' };
    if (extra.length) p.set('q', extra.join(' '));
    if (G[f.gender]) p.set('g', G[f.gender]);
    if (f.types.length) p.set('t', f.types.map((t) => (t === 'Unstitched' ? 'u' : 'r')).join(','));
    if (f.kinds.length) p.set('k', f.kinds.join(','));
    if (f.fabrics.length) p.set('f', f.fabrics.join(','));
    if (f.colors.length) p.set('c', f.colors.join(','));
    if (f.brands.length) p.set('b', f.brands.map(bIndex).join(','));
    if (f.ages.length) p.set('a', f.ages.join(','));
    if (f.pieces.length) p.set('pc', f.pieces.join(','));
    if (f.priceMin) p.set('min', f.priceMin); if (f.priceMax) p.set('max', f.priceMax); if (f.minOff) p.set('d', f.minOff);
    if (f.newOnly) p.set('nw', '1'); if (f.lastChance) p.set('lc', '1'); if (f.sort !== 'off') p.set('sort', f.sort);
    return `${base}search/?${p}`;
  };
  const ask = async (text) => {
    say('me', esc(text));
    const typing = say('bot', '<span class="dots"><i></i><i></i><i></i></span>');
    try { await askLoad(); } catch { typing.remove(); askLoading = null; return say('bot', "I couldn't load today's deals. Check your connection and try again."); }
    // answer once the biggest discounts are in; counts finish as the rest arrives
    while (askLoaded < Math.min(8, askChunks || 8)) await new Promise((r) => setTimeout(r, 120));
    const u = assistant.understand(text, brands);
    typing.remove();
    if (u.intent === 'greet') return say('bot', 'Assalam o alaikum! Tell me what you\'re looking for and I\'ll find the deals. For example: "lawn 3 piece under 3000" or "bachon ke kurte".');
    if (u.intent === 'thanks') return say('bot', 'You\'re welcome! Happy shopping.');
    if (u.intent === 'help') return say('bot', 'I search every sale on Sale Mela for you. Tell me who it\'s for (women, men, kids), what (kurta, suit, jeans…), the fabric (lawn, khaddar…), a colour, a budget ("under 3000") or a brand. Roman Urdu works too: "kala kurta 2k se kam".');
    if (u.intent === 'brandStatus') {
      const lines = u.found.map((b) => (b[6] ? (b[7] ? `${b[1]}'s sale is live: up to ${b[5]}% off on their website.` : `No sale at ${b[1]} right now. Follow it and I'll tell you when it starts.`)
        : b[4] ? `${b[1]} has ${fmt(b[4])} items on sale, up to ${b[5]}% off.` : `No sale at ${b[1]} right now. Follow it and I'll tell you when it starts.`));
      const acts = u.found.map((b) => `${b[4] ? `<a class="btn small pink" href="${base}brand/${esc(b[0])}/">See ${esc(b[1])}'s deals</a>` : `<a class="btn small" href="${esc(tagUrl(`https://${b[2]}`))}" target="_blank" rel="noopener">Shop on ${esc(b[1])} ↗</a>`}<button class="btn small follow" type="button" data-brand="${esc(b[0])}">Follow</button>`).join('');
      say('bot', `${lines.map(esc).join('<br>')}<div class="ask-acts">${acts}</div>`); paint(); return;
    }
    const f = u.f;
    const hay = (d) => `${d[I.t]} ${(brands[d[I.b]] || [])[1] || ''} ${d[I.f]} ${d[I.k]}`.toLowerCase();
    const ids = brands.map((b) => b[0]);
    const run = (q) => { const m = assistant.matcher(f, ids, q); return askAll.filter((d) => m(d, hay)); };
    let note = '', q = u.extra.join(' ');
    let list = q ? run(q) : [];
    if (q && !list.length) {
      if (!u.labels.length) return say('bot', `Sorry, I didn't understand "${esc(q)}". Try telling me who it's for and what, like "bachon ke kurte", "women lawn 3 piece" or "men black kurta under 3000".`);
      note = `I couldn't find "${esc(q)}", so I left it out. `; q = '';
    }
    if (!list.length) list = run(q);
    if (!list.length) {
      const steps = [['the price limit', () => { f.priceMin = 0; f.priceMax = 0; }], ['the colour', () => (f.colors = [])], ['the fabric', () => (f.fabrics = [])], ['the number of pieces', () => (f.pieces = [])],
        ['the minimum discount', () => (f.minOff = 0)], ['"new today"', () => (f.newOnly = false)], ['"last chance"', () => (f.lastChance = false)], ['the kind of item', () => (f.kinds = [])]];
      for (const [what, loosen] of steps) { loosen(); list = run(q); if (list.length) { note += `No exact matches, so I left out ${what}. `; break; } }
    }
    if (!list.length) return say('bot', `${note}Nothing on sale matches that right now. Try a wider budget, or follow a brand.`);
    const sorter = { low: (a, b) => a[I.pr] - b[I.pr], high: (a, b) => b[I.pr] - a[I.pr] }[f.sort];
    if (sorter) list.sort(sorter);
    const order = f.sort === 'low' ? 'cheapest first' : f.sort === 'high' ? 'most expensive first' : 'biggest discounts first';
    const url = searchUrl(f, q ? q.split(' ') : []);
    const m = say('bot', `${note}<span class="found">Found ${fmt(list.length)}${askDone ? '' : '+'} deal${list.length === 1 ? '' : 's'}</span>, ${order}.
      ${u.labels.length ? `<div class="qv-pills">${u.labels.map((l) => `<span>${esc(l)}</span>`).join('')}</div>` : ''}
      <div class="minis">${list.slice(0, 10).map((d) => `<a class="mini" href="#p=${esc(d[I.id])}" data-id="${esc(d[I.id])}"><img src="${esc(img(d[I.im], 300))}" alt="" loading="lazy"><span class="off">-${d[I.o]}%</span><small>${esc((brands[d[I.b]] || [])[1])}</small><b>Rs ${fmt(d[I.pr])}</b></a>`).join('')}
      <a class="mini see" href="${url}">See all<br><b class="see-n">${fmt(list.length)}${askDone ? '' : '+'}</b></a></div>`);
    if (!askDone) document.addEventListener('ask-done', () => { const n = run(q).length; $('.found', m).textContent = `Found ${fmt(n)} deal${n === 1 ? '' : 's'}`; $('.see-n', m).textContent = fmt(n); }, { once: true });
  };
  // the hero search and the header search can open Ask for sentence-like questions
  window.SMask = ask;

  /* ------------------------------------------------------------ listing engine */
  if (!SM.key) { brandsReady.then(() => { paint(); refreshPersonal(); openFromHash(); }); return; }

  const grid = $('.grid'), more = $('.more'), countEl = $('.toolbar .count'), sortSel = $('.sort select');
  const all = [];
  let loaded = 0, done = false;
  const params = new URLSearchParams(location.search);
  const list = (k) => (params.get(k) || '').split(',').filter(Boolean);
  const st = {
    q: params.get('q') || '', g: list('g'), t: list('t'), k: list('k'), f: list('f'), c: list('c'), b: list('b'), a: list('a'), pc: list('pc'),
    min: +params.get('min') || 0, max: +params.get('max') || 0, d: +params.get('d') || 0,
    lc: params.get('lc') === '1', nw: params.get('nw') === '1', sort: params.get('sort') || 'off',
  };
  const fyOpt = sortSel.querySelector('option[value=foryou]');
  if (fyOpt) fyOpt.hidden = !Taste.ready;
  sortSel.value = st.sort;
  const lockG = SM.lock && SM.lock.g;
  const isBrandPage = SM.key.startsWith('b-');
  const PAGE = 36;
  let shown = 0, view = [];
  const isDefault = () => !st.q && !['g', 't', 'k', 'f', 'c', 'b', 'a', 'pc'].some((k) => st[k].length) && !st.min && !st.max && !st.d && !st.lc && !st.nw && st.sort === 'off';

  const SYN = { kurtas: 'kurta', kurte: 'kurta', kurtay: 'kurta', kurtis: 'kurti', shirts: 'shirt', suits: 'suit', frocks: 'frock', trousers: 'trouser', jackets: 'jacket', '3pc': '3 piece', '2pc': '2 piece', unstiched: 'unstitched' };
  const GW = { women: 'W', woman: 'W', ladies: 'W', men: 'M', mens: 'M', gents: 'M', kids: 'K', kid: 'K', boys: 'B', boy: 'B', girls: 'G', girl: 'G' };
  let words = [], wordG = null;
  st.q.toLowerCase().replace(/[^\w\s-]/g, ' ').split(/\s+/).filter(Boolean).forEach((w) => { if (GW[w]) wordG = GW[w]; else words.push(SYN[w] || w); });
  const hayC = new WeakMap();
  const hayOf = (d) => {
    let h = hayC.get(d);
    if (!h) { h = `${d[I.t]} ${(brands[d[I.b]] || [])[1] || ''} ${d[I.f]} ${d[I.k]} ${(d[I.c] || []).join(' ')} ${d[I.u] ? 'unstitched' : 'stitched pret ready to wear'}`.toLowerCase(); hayC.set(d, h); }
    return h;
  };
  const gOk = (d, g) => (g === 'B' ? d[I.g] === 'K' && d[I.kid] !== 'G' : g === 'G' ? d[I.g] === 'K' && d[I.kid] !== 'B' : d[I.g] === g);
  const match = (d, skip) => {
    if (words.length) { const h = hayOf(d); for (const w of words) if (!h.includes(w)) return false; }
    if (wordG && !gOk(d, wordG)) return false;
    if (skip !== 'g' && st.g.length && !st.g.some((g) => gOk(d, g))) return false;
    if (skip !== 't' && st.t.length && !st.t.includes(d[I.u] ? 'u' : 'r')) return false;
    if (skip !== 'k' && st.k.length && !st.k.includes(d[I.k])) return false;
    if (skip !== 'f' && st.f.length && !st.f.includes(d[I.f])) return false;
    if (skip !== 'c' && st.c.length && !(d[I.c] || []).some((c) => st.c.includes(c))) return false;
    if (skip !== 'b' && st.b.length && !st.b.includes(String(d[I.b]))) return false;
    if (skip !== 'a' && st.a.length) { const a = agesOf(d); if (!st.a.some((x) => a.has(+x))) return false; }
    if (st.pc.length && !st.pc.includes(String(d[I.pc]))) return false;
    if (st.min && d[I.pr] < st.min) return false;
    if (st.max && d[I.pr] > st.max) return false;
    if (st.d && d[I.o] < st.d) return false;
    if (st.lc && !(d[I.fl] & 2)) return false;
    if (st.nw && !(d[I.fl] & 1)) return false;
    return true;
  };
  const SORTS = {
    off: null,
    foryou: (a, b) => Taste.rank(b) - Taste.rank(a),
    save: (a, b) => (b[I.w] - b[I.pr]) - (a[I.w] - a[I.pr]),
    low: (a, b) => a[I.pr] - b[I.pr],
    high: (a, b) => b[I.pr] - a[I.pr],
    new: (a, b) => (b[I.sm] || 0) - (a[I.sm] || 0),
  };
  const syncUrl = () => {
    const p = new URLSearchParams();
    if (st.q) p.set('q', st.q);
    for (const k of ['g', 't', 'k', 'f', 'c', 'b', 'a', 'pc']) if (st[k].length) p.set(k, st[k].join(','));
    if (st.min) p.set('min', st.min); if (st.max) p.set('max', st.max); if (st.d) p.set('d', st.d);
    if (st.lc) p.set('lc', '1'); if (st.nw) p.set('nw', '1'); if (st.sort !== 'off') p.set('sort', st.sort);
    const s = p.toString();
    history.replaceState(history.state, '', location.pathname + (s ? `?${s}` : '') + location.hash);
  };
  const skeleton = () => { more.innerHTML = done && shown >= view.length ? '' : `<div class="grid">${'<div class="skel"></div>'.repeat(4)}</div>`; };
  const paintCount = () => {
    const pct = SM.chunks ? Math.round((loaded / SM.chunks) * 100) : 100;
    countEl.innerHTML = `<b>${fmt(view.length)}</b> deal${view.length === 1 ? '' : 's'}${done ? '' : `<span class="prog">${SM.search || !isDefault() ? `· searching… ${pct}%` : ''}</span>`}`;
    $('.empty').hidden = !(done && view.length === 0);
    if (SM.search) {
      const q = $('.q-sub');
      if (q) q.textContent = done ? `${fmt(view.length)} deal${view.length === 1 ? '' : 's'} found` : `Searching ${fmt(SM.total)} deals…`;
    }
  };
  const compute = () => { view = all.filter((d) => match(d)); const s = SORTS[st.sort]; if (s) view.sort(s); };
  const appendMore = () => {
    const next = view.slice(shown, shown + PAGE);
    if (next.length) grid.insertAdjacentHTML('beforeend', next.map(cardHtml).join(''));
    shown += next.length; skeleton();
  };
  const render = (keep = false) => {
    compute();
    if (!keep) { grid.innerHTML = ''; shown = 0; }
    appendMore(); paintCount(); renderChips(); renderFilters();
  };
  const io = new IntersectionObserver((es) => { if (es.some((x) => x.isIntersecting) && shown < view.length) appendMore(); }, { rootMargin: '900px 0px' });
  io.observe(more);
  const loadChunk = async (i) => {
    const rows = await fetch(`${base}d/${SM.key}/${i}.json`).then((r) => r.json());
    rows.forEach((d) => { items.set(d[I.id], d); all.push(d); });
    loaded = i + 1; done = loaded >= SM.chunks;
  };
  const start = async () => {
    await brandsReady;
    await loadChunk(0);
    if (isDefault() && !SM.search && grid.children.length) { compute(); shown = Math.min(SM.first || 0, view.length); skeleton(); paintCount(); renderFilters(); renderChips(); }
    else render();
    openFromHash(); paint();
    for (let i = 1; i < SM.chunks; i++) {
      await new Promise((res) => (window.requestIdleCallback ? requestIdleCallback(() => res(), { timeout: 400 }) : setTimeout(res, 50)));
      await loadChunk(i);
      if (isDefault() && !SM.search) { compute(); paintCount(); renderFilters(); skeleton(); }
      else if (st.sort === 'off') { const had = shown; compute(); if (shown < PAGE * 2 && view.length > had) appendMore(); else skeleton(); paintCount(); renderFilters(); }
      else render();
      if (i % 4 === 0 || done) openFromHash();
    }
    skeleton(); paintCount();
  };

  if (SM.search) {
    const qi = $('.top .search input'); if (qi) qi.value = st.q;
    $('.q-title').textContent = st.q ? `“${st.q}”` : 'Search';
    if (st.q) document.title = `${st.q}: deals on sale | Sale Mela`;
    else if (isDefault()) $('.q-sub').textContent = 'Type what you want above: a garment, fabric, colour or brand.';
  }

  const fbox = $('.filters'), fin = $('.f-in');
  const openFilters = () => { fbox.classList.add('open'); lock(); };
  var closeFilters = () => { if (!fbox?.classList.contains('open')) return; fbox.classList.remove('open'); unlock(); };
  $('.f-open')?.addEventListener('click', openFilters);
  fbox?.addEventListener('click', (ev) => { if (ev.target === fbox) closeFilters(); });
  const expanded = new Set();
  const facet = (key, getter) => {
    const m = new Map();
    for (const d of all) { if (!match(d, key)) continue; for (const v of [].concat(getter(d))) if (v !== '' && v != null) m.set(v, (m.get(v) || 0) + 1); }
    return [...m.entries()].sort((a, b) => b[1] - a[1]);
  };
  const group = (key, title, opts, label = (v) => v, limit = 8) => {
    if (!opts.length) return '';
    const sel = st[key], open = expanded.has(key);
    const shownOpts = open ? opts : opts.slice(0, limit);
    sel.forEach((v) => { if (!shownOpts.some((o) => String(o[0]) === v)) { const o = opts.find((x) => String(x[0]) === v); if (o) shownOpts.push(o); } });
    return `<div class="fg"><h3>${title}</h3><div class="opts">${shownOpts.map(([v, n]) => `<button class="opt" type="button" data-k="${key}" data-v="${esc(v)}" aria-pressed="${sel.includes(String(v))}">${key === 'c' ? `<i class="sw" style="background:${SW[v] || '#ccc'}"></i>` : ''}${esc(label(v))} <small>${fmt(n)}</small></button>`).join('')}</div>${opts.length > limit ? `<button class="moreopts" type="button" data-more="${key}">${open ? 'Show less' : `Show all ${opts.length}`}</button>` : ''}</div>`;
  };
  function renderFilters() {
    if (!fin) return;
    const scroll = fin.scrollTop;
    const WL = { W: 'Women', M: 'Men', B: 'Boys', G: 'Girls' };
    const whoOpts = lockG ? [] : facet('g', (d) => (d[I.g] === 'K' ? [d[I.kid] !== 'G' ? 'B' : null, d[I.kid] !== 'B' ? 'G' : null].filter(Boolean) : d[I.g]));
    let h = '<div class="f-grab"></div>';
    h += group('g', 'Who', whoOpts.sort((a, b) => 'WMBG'.indexOf(a[0]) - 'WMBG'.indexOf(b[0])), (v) => WL[v], 4);
    // age only makes sense for kids
    const adultsOnly = lockG === 'W' || lockG === 'M' || (st.g.length && st.g.every((g) => g === 'W' || g === 'M'));
    if (!adultsOnly) h += group('a', 'Age (kids)', facet('a', (d) => [...agesOf(d)]).sort((a, b) => a[0] - b[0]), (v) => AGE_BANDS[v][0], 6);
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
    fin.innerHTML = h; fin.scrollTop = scroll;
    const n = ['g', 't', 'k', 'f', 'c', 'b', 'a', 'pc'].reduce((s, k) => s + st[k].length, 0) + (st.min || st.max ? 1 : 0) + (st.d ? 1 : 0) + st.lc + st.nw;
    const fc = $('.fcount'); if (fc) { fc.hidden = !n; fc.textContent = n; }
  }
  const changed = () => { syncUrl(); render(); window.scrollTo({ top: Math.min(window.scrollY, $('.shop').offsetTop - 120), behavior: 'smooth' }); };
  fin?.addEventListener('click', (ev) => {
    const o = ev.target.closest('.opt');
    if (o?.dataset.k) {
      const k = o.dataset.k, v = o.dataset.v, a = st[k]; const i = a.indexOf(v); i >= 0 ? a.splice(i, 1) : a.push(v);
      if (k === 'g' && st.g.length && st.g.every((g) => g === 'W' || g === 'M')) st.a = [];
      return changed();
    }
    if (o?.dataset.pr) { const [a, b] = o.dataset.pr.split('-').map(Number); const same = st.min === a && st.max === b; st.min = same ? 0 : a; st.max = same ? 0 : b; return changed(); }
    if (o && 'd' in o.dataset) { st.d = +o.dataset.d; return changed(); }
    if (o?.dataset.flag) { st[o.dataset.flag] = !st[o.dataset.flag]; return changed(); }
    const m = ev.target.closest('.moreopts');
    if (m) { const k = m.dataset.more; expanded.has(k) ? expanded.delete(k) : expanded.add(k); return renderFilters(); }
    if (ev.target.closest('.clear-all')) return clearAll();
    if (ev.target.closest('.f-done')) return closeFilters();
  });
  fin?.addEventListener('change', (ev) => { const p = ev.target.dataset.p; if (!p) return; st[p] = Math.max(0, parseInt(ev.target.value, 10) || 0); changed(); });
  const clearAll = () => { Object.assign(st, { g: [], t: [], k: [], f: [], c: [], b: [], a: [], pc: [], min: 0, max: 0, d: 0, lc: false, nw: false }); changed(); };
  $('.empty .clear-all')?.addEventListener('click', clearAll);
  sortSel.addEventListener('change', () => { st.sort = sortSel.value; changed(); });
  function renderChips() {
    const WL = { W: 'Women', M: 'Men', B: 'Boys', G: 'Girls', K: 'Kids', u: 'Unstitched', r: 'Ready to wear' };
    const out = [];
    for (const k of ['g', 't', 'k', 'f', 'c', 'b', 'a', 'pc']) st[k].forEach((v) => out.push([k, v, k === 'b' ? (brands[v] || [])[1] : k === 'a' ? AGE_BANDS[v]?.[0] : k === 'pc' ? `${v} piece` : (k === 'g' || k === 't') ? WL[v] : v]));
    if (st.min || st.max) out.push(['price', '', `Rs ${st.min ? fmt(st.min) : '0'}–${st.max ? fmt(st.max) : 'any'}`]);
    if (st.d) out.push(['d', '', `${st.d}%+ off`]);
    if (st.lc) out.push(['lc', '', 'Last chance']);
    if (st.nw) out.push(['nw', '', 'New today']);
    $('.chips').innerHTML = out.map(([k, v, l]) => `<button class="chip" type="button" data-k="${k}" data-v="${esc(v)}" aria-label="Remove ${esc(l)}">${esc(l)}</button>`).join('');
  }
  $('.chips')?.addEventListener('click', (ev) => {
    const c = ev.target.closest('.chip'); if (!c) return;
    const { k, v } = c.dataset;
    if (k === 'price') { st.min = 0; st.max = 0; } else if (k === 'd') st.d = 0; else if (k === 'lc' || k === 'nw') st[k] = false; else st[k] = st[k].filter((x) => x !== v);
    changed();
  });
  const topBtn = document.createElement('button');
  topBtn.className = 'top-btn'; topBtn.type = 'button'; topBtn.setAttribute('aria-label', 'Back to top'); topBtn.textContent = '↑';
  document.body.append(topBtn);
  topBtn.addEventListener('click', () => window.scrollTo({ top: 0, behavior: 'smooth' }));
  addEventListener('scroll', () => topBtn.classList.toggle('show', scrollY > 1400), { passive: true });
  start().catch(() => { countEl.innerHTML = '<b>Couldn\'t load more deals.</b> Check your connection and refresh.'; more.innerHTML = ''; });
})();
