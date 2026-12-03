/* The Sale Mela assistant for the website: the same rules as the app's
   (app/lib/assistant.dart), with the same word lists (d/ask.json is read from
   the app's code when the site is built). English and Roman Urdu. */

export const AGE_BANDS = [['0–12 months', 0, 12], ['1–3 years', 12, 48], ['4–6 years', 48, 84], ['7–9 years', 84, 120], ['10–12 years', 120, 156], ['13+ years', 156, 240]];

/* kids' sizes → age range in months ("2-3Y", "6-9 M", "18/24-M", "4 Y", "3+") */
export function ageOfSize(size) {
  const s = size.toLowerCase().replace(/\s+/g, '').replace(/(years?|yrs?)/g, 'y').replace(/(months?|mths?)/g, 'm');
  let r = s.match(/(\d{1,2})[-/](\d{1,2})-?(y|m)/);
  if (r) { const a = +r[1], b = +r[2]; return r[3] === 'y' ? [a * 12, b * 12 + 11] : [a, b]; }
  r = s.match(/(\d{1,2})-?(y|m)/);
  if (r) { const a = +r[1]; return r[2] === 'y' ? [a * 12, a * 12 + 11] : [a, a]; }
  r = s.match(/^(\d{1,2})\+$/);
  if (r) { const a = +r[1]; return [a * 12, a * 12 + 23]; }
  return null;
}
export function ageBandsOf(sizes) {
  const out = new Set();
  for (const s of sizes || []) {
    const a = ageOfSize(s); if (!a) continue;
    AGE_BANDS.forEach(([, lo, hi], i) => { if (a[0] < hi && a[1] >= lo) out.add(i); });
  }
  return out;
}

const rupees = (n) => `Rs ${n.toLocaleString('en-US')}`;
const amount = (s) => { const k = s.endsWith('k'); const n = parseFloat(s.replace(/,/g, '').replace('k', '')); return isNaN(n) ? null : Math.round(k ? n * 1000 : n); };
const norm = (s) => s.toLowerCase().replace(/[^a-z0-9]/g, '');
const skeleton = (w) => {
  let s = w.replace(/q/g, 'k').replace(/ph/g, 'f');
  s = (s[0] || '') + s.slice(1).replace(/[aeiouy]/g, '');
  return s.replace(/(.)\1+/g, '$1');
};

export function makeAssistant(T) {
  const set = (k) => new Set(T[k] || []);
  const W = {
    women: set('women'), men: set('men'), kids: set('kids'), age: set('ageWords'), girl: set('girlWords'), boy: set('boyWords'),
    unst: set('unstitched'), stit: set('stitched'), cheap: set('cheap'), nw: set('new'), last: set('lastChance'),
    greet: set('greet'), thanks: set('thanks'), sale: set('saleWords'), stop: set('stop'),
  };
  const kinds = T.kinds || {}, fabrics = T.fabrics || {}, colours = T.colours || {}, occasions = T.occasions || {}, named = T.named || {}, urdu = T.urdu || {};
  const known = new Set([...W.women, ...W.men, ...W.kids, ...W.age, ...W.unst, ...W.stit, ...Object.keys(kinds), ...Object.keys(fabrics),
    ...Object.keys(occasions), ...Object.keys(colours), ...W.cheap, ...W.nw, ...W.last, ...W.greet, ...W.thanks, ...W.sale, ...W.stop]);
  const bySkel = new Map();
  for (const [k, v] of Object.entries(urdu)) { const s = skeleton(k); if (s.length >= 3 && !bySkel.has(s)) bySkel.set(s, v); }
  const canon = (w) => {
    if (w in urdu) return urdu[w];
    if (known.has(w) || /^\d/.test(w)) return w;
    const sk = skeleton(w);
    if (sk.length >= 3 && bySkel.has(sk)) return bySkel.get(sk);
    return w;
  };

  /* brands: [id, name, domain, logo, onSale, maxOff, manual, live] */
  function understand(text, brands) {
    const raw = text.toLowerCase().replace(/’/g, "'");
    const s = raw.replace(/t[\s-]shirt/g, 'tshirt').replace(/off[\s-]white/g, 'offwhite').replace(/co[\s-]ord/g, 'coord')
      .replace(/ready[\s-]to[\s-]wear/g, 'rtw').replace(/ready[\s-]made/g, 'readymade').replace(/un[\s-]stitch/g, 'unstitch')
      .replace(/(\d)\s*(k|thousand|hazar|hazaar)\b/g, '$1k');
    const words = (s.match(/[a-z]+(?:-[a-z]+)?|\d+(?:[.,]\d+)?k?/g) || []).map(canon).filter((w) => w);
    const has = new Set(words);
    const f = { gender: 'All', types: [], kinds: [], fabrics: [], colors: [], pieces: [], ages: [], brands: [], priceMin: 0, priceMax: 0, minOff: 0, sort: 'off', newOnly: false, lastChance: false };
    const labels = [];
    if (words.length && words.every((w) => W.greet.has(w) || W.stop.has(w))) return { intent: 'greet', f, labels, extra: [], found: [] };
    if (words.some((w) => W.thanks.has(w)) && words.length <= 4) return { intent: 'thanks', f, labels, extra: [], found: [] };
    if (has.has('help') || raw.includes('what can you do') || raw.includes('how does this work')) return { intent: 'help', f, labels, extra: [], found: [] };

    // brands
    const found = [];
    const flat = ` ${words.join(' ')} `, squashed = norm(raw);
    for (const b of brands) {
      const n = b[1].toLowerCase().replace(/[^a-z0-9 ]/g, ' ').trim();
      const hit = n.includes(' ') ? squashed.includes(norm(n)) : flat.includes(` ${n} `) || flat.includes(` ${b[0]} `);
      if (hit && n.length >= 3) found.push(b);
    }
    if (flat.includes(' jj ') || raw.includes('junaid')) brands.filter((b) => b[0] === 'junaidjamshed' && !found.includes(b)).forEach((b) => found.push(b));
    const brandWords = new Set(found.flatMap((b) => [...b[1].toLowerCase().split(/[^a-z0-9]+/).filter(Boolean), b[0]]));

    // who
    const kidsAge = words.some((w) => W.age.has(w)), kidish = words.some((w) => W.kids.has(w));
    const girlish = words.some((w) => W.girl.has(w)) || ((has.has('girl') || has.has('girls')) && (kidsAge || kidish));
    const boyish = words.some((w) => W.boy.has(w));
    if (girlish && !boyish) f.gender = 'Girls';
    else if (boyish && !girlish) f.gender = 'Boys';
    else if (kidish || (kidsAge && has.has('girls'))) f.gender = 'Kids';
    else if (words.some((w) => W.men.has(w))) f.gender = 'Men';
    else if (words.some((w) => W.women.has(w)) || has.has('girls') || has.has('girl')) f.gender = 'Women';

    // kids' age
    const age = s.match(/\b(\d{1,2})\s*(?:-|to)?\s*(\d{1,2})?\s*(years?|yrs?|yr|saal|sal|months?|mahine|mahiny)\b/);
    if (age) {
      const a = +age[1], b = age[2] ? +age[2] : a, months = age[3].startsWith('m');
      const lo = months ? a : a * 12, hi = months ? b : b * 12 + 11;
      AGE_BANDS.forEach(([, l, h], i) => { if (lo < h && hi >= l) f.ages.push(i); });
      if (f.ages.length) {
        if (['All', 'Women', 'Men'].includes(f.gender)) f.gender = 'Kids';
        labels.push(`Age ${a}${b !== a ? `–${b}` : ''} ${months ? 'months' : 'years'}`);
      }
    }
    if (f.gender !== 'All') labels.unshift(f.gender);

    if (words.some((w) => W.unst.has(w))) { f.types = ['Unstitched']; labels.push('Unstitched'); }
    else if (words.some((w) => W.stit.has(w))) { f.types = ['Ready to Wear']; labels.push('Ready to wear'); }

    const pcs = s.match(/\b(\d|one|two|three)\s*-?\s*(pc|pcs|piece|pieces)\b/);
    if (pcs) { const n = +pcs[1] || { one: 1, two: 2, three: 3 }[pcs[1]]; if (n >= 1 && n <= 3) { f.pieces = [n]; labels.push(`${n} piece`); } }

    for (const w of words) { const k = kinds[w]; if (k && !f.kinds.includes(k)) { f.kinds.push(k); labels.push(k); } }
    const namedHit = [...new Set(words.filter((w) => named[w]).map((w) => named[w]))];
    if (namedHit.length) {
      const i = labels.indexOf('Shirts & Tops'); if (i >= 0) labels.splice(i, 1);
      namedHit.forEach((n) => labels.push(n === 'kurta' ? 'Kurta' : 'Kurti'));
    }
    for (const w of words) { const v = fabrics[w]; if (v && !f.fabrics.includes(v)) { f.fabrics.push(v); labels.push(v); } }
    if (!f.fabrics.length) for (const w of words) { const o = occasions[w]; if (o) { f.fabrics.push(...o[1]); labels.push(o[0]); break; } }
    for (const w of words) { const c = colours[w]; if (c && !f.colors.includes(c)) { f.colors.push(c); labels.push(c); } }

    // price
    const range = s.match(/(\d[\d,.]*k?)\s*(?:-|to|and|se)\s*(\d[\d,.]*k?)/);
    const under = s.match(/(?:under|below|less than|upto|up to|max|within|budget|kam)\s*(?:rs\.?|pkr)?\s*(\d[\d,.]*k?)/) || s.match(/(\d[\d,.]*k?)\s*(?:se kam|or less|and below|tak|max)/);
    const over = s.match(/(?:over|above|more than|min|from)\s*(?:rs\.?|pkr)?\s*(\d[\d,.]*k?)/) || s.match(/(\d[\d,.]*k?)\s*(?:se zyada|or more|and above|plus)/);
    let lo = null, hi = null;
    if (range && (s.includes('between') || range[0].includes('-') || range[0].includes(' to '))) { lo = amount(range[1]); hi = amount(range[2]); }
    else { if (under) hi = amount(under[1]); if (over) lo = amount(over[1]); }
    if (lo == null && hi == null) { const bare = s.match(/(?:rs\.?|pkr)\s*(\d[\d,.]*k?)/); if (bare) hi = amount(bare[1]); }
    if (hi != null && hi >= 100) { f.priceMax = hi; labels.push(`Under ${rupees(hi)}`); }
    if (lo != null && lo >= 100) { f.priceMin = lo; labels.push(`From ${rupees(lo)}`); }

    const off = s.match(/(\d{1,2})\s*(?:%|percent)/);
    if (off) { f.minOff = +off[1]; labels.push(`${f.minOff}%+ off`); }

    if (words.some((w) => W.cheap.has(w)) && !f.priceMax) { f.sort = 'low'; labels.push('Cheapest first'); }
    else if (has.has('expensive') || has.has('luxury')) f.sort = 'high';
    if (words.some((w) => W.nw.has(w)) || raw.includes('just dropped')) { f.newOnly = true; labels.push('New today'); }
    if ((has.has('last') && (has.has('size') || has.has('chance'))) || raw.includes('selling fast') || raw.includes('sold out')
      || words.some((w) => W.last.has(w) && w !== 'last' && w !== 'selling')) { f.lastChance = true; labels.push('Last chance'); }

    const searchy = f.gender !== 'All' || f.types.length || f.kinds.length || f.fabrics.length || f.colors.length || f.pieces.length || f.priceMax || f.priceMin;
    if (found.length && !searchy && (words.some((w) => W.sale.has(w)) || raw.includes('?') || words.length <= 3)) return { intent: 'brandStatus', f, labels, extra: [], found };
    if (found.length) { f.brands = found.map((b) => b[0]); labels.unshift(...found.map((b) => b[1])); }

    const skip = new Set([...known, ...brandWords, 'girls', 'girl', 'expensive', 'luxury', 'one', 'two', 'three', 'jj', 'junaid']);
    const extra = [...namedHit, ...words.filter((w) => !skip.has(w) && !/^\d/.test(w) && w.length >= 3)];
    return { intent: 'search', f, labels, extra: [...new Set(extra)], found };
  }
  return { understand };
}

/* A filter object (from understand) as a test on a compact deal.
   d: [id, brand#, title, path, img, price, was, off, g, unstitched, kind, fabric, colours, sizes, flags, seenMin, check, kid, pieces] */
export function matcher(f, brandIds, query = '') {
  const bset = new Set((f.brands || []).map((id) => brandIds.indexOf(id)));
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  return (d, hay) => {
    const g = d[8], kid = d[17];
    if (f.gender === 'Women' && g !== 'W') return false;
    if (f.gender === 'Men' && g !== 'M') return false;
    if (f.gender === 'Kids' && g !== 'K') return false;
    if (f.gender === 'Boys' && !(g === 'K' && kid !== 'G')) return false;
    if (f.gender === 'Girls' && !(g === 'K' && kid !== 'B')) return false;
    if (f.types?.length && !f.types.includes(d[9] ? 'Unstitched' : 'Ready to Wear')) return false;
    if (f.kinds?.length && !f.kinds.includes(d[10])) return false;
    if (f.fabrics?.length && !f.fabrics.includes(d[11])) return false;
    if (f.colors?.length && !(d[12] || []).some((c) => f.colors.includes(c))) return false;
    if (f.pieces?.length && !f.pieces.includes(d[18])) return false;
    if (bset.size && !bset.has(d[1])) return false;
    if (f.priceMin && d[5] < f.priceMin) return false;
    if (f.priceMax && d[5] > f.priceMax) return false;
    if (f.minOff && d[7] < f.minOff) return false;
    if (f.newOnly && !(d[14] & 1)) return false;
    if (f.lastChance && !(d[14] & 2)) return false;
    if (f.ages?.length) { const a = ageBandsOf(d[13]); if (![...a].some((x) => f.ages.includes(x))) return false; }
    if (words.length) { const h = hay(d); for (const w of words) if (!h.includes(w)) return false; }
    return true;
  };
}
