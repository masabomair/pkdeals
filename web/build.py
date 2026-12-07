"""Builds the Sale Mela website: plain, fast HTML pages from the deals data.

    python3 web/build.py DATA_DIR OUT_DIR [--base /]

DATA_DIR holds the collector's output (all.json, brands.json, logos/).
Every page is real HTML (so it opens fast and search engines can read it);
a small script then adds filters, sorting, endless scrolling, quick view,
saved items and search on top, loading the page's deals in chunks.
"""
import html
import json
import re
import shutil
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).parent
CHUNK = 800          # deals per data file
FIRST = 48           # deals written into the page itself
SITE_NAME = "Sale Mela"
SITE = ""           # the site's address once it has a domain, e.g. https://salemela.pk (--site)
APK_URL = "https://github.com/masabomair/pkdeals/releases/latest/download/SaleMela.apk"


def firebase_config():
    """The app's Firebase web settings (app/lib/firebase_config.dart); these are public by design."""
    src = (HERE.parent / "app" / "lib" / "firebase_config.dart").read_text(encoding="utf-8")
    get = lambda n: (re.search(n + r"\s*=\s*'([^']*)'", src) or [None, ""])[1]
    return {"apiKey": get("firebaseApiKey"), "authDomain": get("firebaseAuthDomain"), "projectId": get("firebaseProjectId"),
            "storageBucket": get("firebaseStorageBucket"), "messagingSenderId": get("firebaseSenderId"),
            "appId": get("firebaseWebAppId"), "measurementId": get("firebaseMeasurementId")}


FIREBASE = None

e = html.escape


def plain(n):
    return f"{n:,}"


# ------------------------------------------------------------------ data

def load(data_dir):
    raw = json.loads((data_dir / "all.json").read_text(encoding="utf-8"))
    cols = raw["cols"]
    rows = [dict(zip(cols, r)) for r in raw["rows"]]
    deals = [d for d in rows if d.get("category") in ("Ready to Wear", "Unstitched") and d.get("image")]
    b = json.loads((data_dir / "brands.json").read_text(encoding="utf-8"))
    brands = {x["id"]: x for x in b["brands"]}
    return raw["generated"], deals, brands


def now_hour(generated):
    t = datetime.fromisoformat(generated)
    return int(t.timestamp() // 3600), t


def is_new(d, hour):
    return d.get("first_seen") is not None and hour - d["first_seen"] < 24


def low_stock(d):
    s = d.get("sizes") or []
    return (d.get("size_total") or 0) >= 3 and 1 <= len(s) <= 2


FORMAL = {"Chiffon", "Organza", "Velvet", "Silk", "Net", "Raw Silk", "Jamawar", "Banarsi", "Tissue", "Karandi"}

# collections: slug -> (title, short label, description, test)
COLLECTIONS = {
    "women": ("Women's sale", "Women", "Every women's deal: pret, unstitched, lawn, formal and more.",
              lambda d, h: d["gender"] == "W"),
    "men": ("Men's sale", "Men", "Kurtas, shalwar kameez, shirts, jeans and unstitched suiting on sale.",
            lambda d, h: d["gender"] == "M"),
    "boys": ("Boys' sale", "Boys", "Boys' clothes on sale, from newborn to teens.",
             lambda d, h: d["gender"] == "K" and d.get("kid") != "G"),
    "girls": ("Girls' sale", "Girls", "Girls' frocks, suits and everyday wear on sale.",
              lambda d, h: d["gender"] == "K" and d.get("kid") != "B"),
    "lawn": ("Lawn sale", "Lawn", "Printed and embroidered lawn, stitched and unstitched.",
             lambda d, h: d.get("fabric") == "Lawn"),
    "unstitched": ("Unstitched sale", "Unstitched", "Unstitched suits and fabric from every brand.",
                   lambda d, h: d["category"] == "Unstitched"),
    "kurta": ("Kurta & kurti sale", "Kurtas", "Kurtas and kurtis for men, women and kids.",
              lambda d, h: re.search(r"\bkurt[ai]", d["title"], re.I) is not None),
    "formal": ("Formal & wedding sale", "Formal", "Chiffon, organza, velvet, silk and more for Eid, weddings and parties.",
               lambda d, h: d.get("fabric") in FORMAL),
    "under-2000": ("Deals under Rs 2,000", "Under Rs 2,000", "Everything on sale for under Rs 2,000.",
                   lambda d, h: d["price"] < 2000),
    "70-off": ("70% off and more", "70%+ off", "The deepest discounts: 70% off or more.",
               lambda d, h: d["off"] >= 70),
    "last-chance": ("Last chance", "Last chance", "Only one or two sizes left. Gone soon.",
                    lambda d, h: low_stock(d)),
    "new-today": ("New on sale today", "New today", "Deals that went on sale in the last 24 hours.",
                  lambda d, h: is_new(d, h)),
}
NAV = ["women", "men", "boys", "girls", "lawn", "unstitched", "kurta", "formal", "under-2000", "70-off", "last-chance", "new-today"]


def compact(d, bidx, hour):
    """One deal as a short array for the data files."""
    img = re.sub(r"[?&]width=\d+", "", d["image"])
    flags = (1 if is_new(d, hour) else 0) | (2 if low_stock(d) else 0)
    chk = (d.get("check") or [None])[0]
    return [d["id"], bidx[d["brand"]], d["title"], d["path"], img, d["price"], d["was"], d["off"],
            d["gender"], 1 if d["category"] == "Unstitched" else 0, d.get("kind") or "", d.get("fabric") or "",
            d.get("colors") or [], d.get("sizes") or [], flags, d.get("seen_min") or 0, chk or "",
            d.get("kid") or "", d.get("pieces") or 0]


# ------------------------------------------------------------------ html

def img_src(url, w):
    url = re.sub(r"[?&]width=\d+", "", url)
    return f"{url}{'&' if '?' in url else '?'}width={w}"


def dart_tables(src):
    """const NAME = ...{ ... }; blocks of the app's assistant as Python sets/dicts."""
    src = re.sub(r"(?m)^\s*//.*$", "", src)
    out = {}
    for m in re.finditer(r"const (_\w+) = (?:<[^{;]*>)?\{", src):
        i, depth, q = m.end(), 1, None
        while depth:
            ch = src[i]
            if q:
                if ch == "\\":
                    i += 1
                elif ch == q:
                    q = None
            elif ch in "'\"":
                q = ch
            elif ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
            i += 1
        body = src[m.end():i - 1]
        s = r"'((?:[^'\\]|\\.)*)'"
        rec = re.findall(s + r"\s*:\s*\(\s*" + s + r"\s*,\s*(_\w+)\s*\)", body)
        pairs = re.findall(s + r"\s*:\s*" + s, body)
        if rec:
            out[m.group(1)] = {k: [label, ref] for k, label, ref in rec}
        elif pairs:
            out[m.group(1)] = {k.replace("\\'", "'"): v.replace("\\'", "'") for k, v in pairs}
        else:
            out[m.group(1)] = [x.replace("\\'", "'") for x in re.findall(s, body)]
    return out


def assistant_tables():
    t = dart_tables((HERE.parent / "app" / "lib" / "assistant.dart").read_text(encoding="utf-8"))
    occ = {k: [label, t[ref]] for k, (label, ref) in t.get("_occasions", {}).items()}
    t["_occasions"] = occ
    return {k.lstrip("_"): v for k, v in t.items()}


def card(d, brands, hour, lazy=True):
    b = brands.get(d["brand"], {})
    tag = ""
    if low_stock(d):
        tag = f'<span class="tag warn">{"LAST SIZE" if len(d["sizes"]) == 1 else "2 SIZES LEFT"}</span>'
    elif is_new(d, hour):
        tag = '<span class="tag">NEW</span>'
    im = d["image"]
    return (
        f'<a class="card" href="#p={e(d["id"])}" data-id="{e(d["id"])}">'
        f'<div class="ph"><img {"loading=lazy " if lazy else ""}decoding="async" '
        f'src="{e(img_src(im, 400))}" srcset="{e(img_src(im, 300))} 300w, {e(img_src(im, 500))} 500w, {e(img_src(im, 700))} 700w" '
        f'sizes="(max-width: 600px) 48vw, (max-width: 1100px) 30vw, 230px" alt="{e(d["title"])}">'
        f'<span class="off">-{d["off"]}%</span>{tag}'
        f'<button class="heart" type="button" aria-label="Save" data-id="{e(d["id"])}"></button></div>'
        f'<div class="info"><div class="br">{e(b.get("name", d["brand"]))}</div>'
        f'<div class="ti">{e(d["title"])}</div>'
        f'<div class="pr"><b>Rs {plain(d["price"])}</b><s>{plain(d["was"])}</s></div>'
        f'<div class="sv">Save Rs {plain(d["was"] - d["price"])}</div></div></a>'
    )


def logo(b, base, size=44):
    if b.get("logo"):
        return f'<img class="logo-img" src="{base}logos/{e(b["id"])}.png" alt="" width="{size}" height="{size}" loading="lazy">'
    letters = "".join(w[0] for w in b["name"].split()[:2]).upper()
    return f'<span class="logo-txt" aria-hidden="true">{e(letters)}</span>'


def page(base, title, desc, body, *, canonical="", og_image="", config=None, active=""):
    config = {"base": base, **(config or {}), "fb": FIREBASE}
    cfg = json.dumps(config, separators=(",", ":")).replace("</", "<\\/")
    nav = "".join(
        f'<a href="{base}sale/{s}/"{" aria-current=page" if s == active else ""}>{e(COLLECTIONS[s][1])}</a>'
        for s in NAV)
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<meta name="theme-color" content="#D4246B">
<meta property="og:type" content="website">
<meta property="og:site_name" content="{SITE_NAME}">
<meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}">
{f'<meta property="og:image" content="{e(og_image)}">' if og_image else ''}
<meta name="twitter:card" content="summary_large_image">
{f'<link rel="canonical" href="{e(canonical)}">' if canonical else ''}
<link rel="icon" href="{base}assets/icon.png">
<link rel="apple-touch-icon" href="{base}assets/icon.png">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="preconnect" href="https://cdn.shopify.com">
<link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<link rel="stylesheet" href="{base}assets/site.css?v={VERSION}">
<script>try{{const t=localStorage.getItem('sm-theme');if(t)document.documentElement.dataset.theme=t}}catch(e){{}}</script>
</head>
<body>
<a class="skip" href="#main">Skip to deals</a>
<header class="top">
  <div class="top-in">
    <a class="brand" href="{base}" aria-label="{SITE_NAME} home"><img src="{base}assets/icon.png" alt="" width="34" height="34"><span>Sale<b>Mela</b></span></a>
    <form class="search" action="{base}search/" role="search">
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10.5 3a7.5 7.5 0 0 1 5.9 12.1l4.2 4.2-1.4 1.4-4.2-4.2A7.5 7.5 0 1 1 10.5 3Zm0 2a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11Z"/></svg>
      <input name="q" type="search" autocomplete="off" placeholder="Search lawn, kurta, a brand…" aria-label="Search deals">
      <kbd>/</kbd>
    </form>
    <nav class="actions">
      <a class="act hide-sm" href="{base}brands/">Brands</a>
      <button class="act saved-btn" type="button" aria-label="Saved items"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 21s-7.5-4.6-9.6-9.2C.9 8.3 3 4.5 6.7 4.5c2.1 0 3.5 1.1 4.3 2.4.8-1.3 2.2-2.4 4.3-2.4 3.7 0 5.8 3.8 4.3 7.3C19.5 16.4 12 21 12 21Z"/></svg><span class="hide-sm">Saved</span><i class="sbadge" hidden></i></button>
      <button class="act acct-btn" type="button" aria-label="Your account"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 12a4.5 4.5 0 1 0 0-9 4.5 4.5 0 0 0 0 9Zm0 2c-4.4 0-8 2.2-8 5v2h16v-2c0-2.8-3.6-5-8-5Z"/></svg><span class="hide-sm acct-label">Sign in</span></button>
      <button class="act theme-btn" type="button" aria-label="Switch light or dark"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3a9 9 0 1 0 9 9 7 7 0 0 1-9-9Z"/></svg></button>
      <a class="cta hide-sm" href="{APK_URL}">Get the app</a>
    </nav>
  </div>
  <nav class="cats" aria-label="Collections">{nav}<a href="{base}brands/">All brands</a></nav>
</header>
<main id="main">
{body}
</main>
<footer class="foot">
  <div class="foot-in">
    <div class="foot-brand"><a class="brand" href="{base}"><img src="{base}assets/icon.png" alt="" width="30" height="30"><span>Sale<b>Mela</b></span></a>
      <p>Every sale from Pakistan's clothing brands, in one place.</p></div>
    <div><h4>Shop</h4><a href="{base}sale/women/">Women</a><a href="{base}sale/men/">Men</a><a href="{base}sale/boys/">Boys</a><a href="{base}sale/girls/">Girls</a></div>
    <div><h4>Popular</h4><a href="{base}sale/lawn/">Lawn sale</a><a href="{base}sale/unstitched/">Unstitched</a><a href="{base}sale/kurta/">Kurtas</a><a href="{base}sale/70-off/">70%+ off</a></div>
    <div><h4>Sale Mela</h4><a href="{base}brands/">All brands</a><a href="{APK_URL}">Android app</a><a href="https://masabomair.github.io/pkdeals/privacy.html">Privacy</a><a href="mailto:salemela.app@gmail.com">Contact</a></div>
  </div>
  <p class="fine">Sale Mela is independent and not affiliated with any brand shown. Brand names, logos and product photos belong to their owners. Prices and stock come from each brand's own website; always check the final price there.</p>
</footer>
<div class="drawer" id="saved" hidden><div class="drawer-bg" data-close></div><aside class="drawer-panel" role="dialog" aria-modal="true" aria-labelledby="saved-h"><header><h2 id="saved-h">Saved</h2><button class="x" type="button" data-close aria-label="Close">×</button></header><div class="saved-list"></div></aside></div>
<div class="qv" id="qv" hidden><div class="qv-bg" data-close></div><div class="qv-panel" role="dialog" aria-modal="true" aria-label="Product"></div></div>
<div class="drawer" id="acct" hidden><div class="drawer-bg" data-close></div><aside class="drawer-panel" role="dialog" aria-modal="true" aria-labelledby="acct-h"><header><h2 id="acct-h">Your account</h2><button class="x" type="button" data-close aria-label="Close">×</button></header><div class="acct-body"></div></aside></div>
<div class="dlg" id="dlg" hidden><div class="qv-bg" data-close></div><div class="dlg-panel" role="dialog" aria-modal="true"></div></div>
<div class="deck" id="deck" hidden><div class="qv-bg" data-close></div><div class="deck-panel" role="dialog" aria-modal="true" aria-label="Your picks for today"></div></div>
<button class="ask-fab" type="button" aria-label="Ask Sale Mela"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2l1.8 4.9L18.7 8.7 13.8 10.5 12 15.4 10.2 10.5 5.3 8.7l4.9-1.8L12 2Zm7 11 .9 2.4 2.4.9-2.4.9L19 19.6l-.9-2.4-2.4-.9 2.4-.9L19 13ZM6 14l1.2 3.3L10.5 18.5 7.2 19.7 6 23l-1.2-3.3L1.5 18.5l3.3-1.2L6 14Z"/></svg><span>Ask</span></button>
<div class="ask" id="ask" hidden><div class="ask-panel" role="dialog" aria-modal="true" aria-labelledby="ask-h">
  <header><div class="ask-ic"><svg viewBox="0 0 24 24"><path d="M12 2l1.8 4.9L18.7 8.7 13.8 10.5 12 15.4 10.2 10.5 5.3 8.7l4.9-1.8L12 2Z"/></svg></div><div><h2 id="ask-h">Ask Sale Mela</h2><small>Searches every sale for you</small></div><button class="x" type="button" data-close aria-label="Close">×</button></header>
  <div class="ask-log" aria-live="polite"></div>
  <form class="ask-form"><input type="text" autocomplete="off" placeholder="e.g. lawn suit under 3000" aria-label="Ask"><button class="btn pink" type="submit" aria-label="Send"><svg viewBox="0 0 24 24"><path d="M3 20.5 21 12 3 3.5v6.6L15 12 3 13.9z"/></svg></button></form>
</div></div>
<div class="toast" role="status" aria-live="polite"></div>
<script>window.SM={cfg};</script>
<script src="{base}assets/site.js?v={VERSION}" defer></script>
</body>
</html>"""


VERSION = str(int(time.time()))


def write(out, rel, text):
    p = out / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")


def write_chunks(out, key, items):
    write(out, f"d/{key}/meta.json", json.dumps({"total": len(items), "chunks": (len(items) + CHUNK - 1) // CHUNK}))
    for i in range(0, max(len(items), 1), CHUNK):
        write(out, f"d/{key}/{i // CHUNK}.json", json.dumps(items[i:i + CHUNK], separators=(",", ":"), ensure_ascii=False))
    return (len(items) + CHUNK - 1) // CHUNK


def ago(t_gen, iso):
    if not iso:
        return ""
    h = (t_gen - datetime.fromisoformat(iso)).total_seconds() / 3600
    if h < 1:
        return "started within the hour"
    if h < 48:
        return f"started {int(h)} h ago"
    return f"on since {datetime.fromisoformat(iso).strftime('%d %b').lstrip('0')}"


def listing(base, out, key, title, h1, sub, desc, items, brands, bidx, hour, *, crumbs, head_extra="",
            lock=None, active="", site=""):
    items = sorted(items, key=lambda d: (-d["off"], -(d["was"] - d["price"])))
    chunks = write_chunks(out, key, [compact(d, bidx, hour) for d in items])
    cards = "".join(card(d, brands, hour, lazy=i > 7) for i, d in enumerate(items[:FIRST]))
    crumb = " <span>/</span> ".join(crumbs)
    body = f"""
<section class="head">
  <div class="wrap">
    <nav class="crumbs" aria-label="Breadcrumb">{crumb}</nav>
    <div class="head-row">{head_extra}<div><h1>{e(h1)}</h1><p class="sub">{sub}</p></div></div>
  </div>
</section>
<section class="wrap shop">
  <aside class="filters" aria-label="Filters"><div class="f-in"></div></aside>
  <div class="results">
    <div class="toolbar">
      <button class="btn f-open" type="button"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 5h18v2H3zm4 6h10v2H7zm3 6h4v2h-4z"/></svg>Filters<i class="fcount" hidden></i></button>
      <p class="count"><b>{plain(len(items))}</b> deals</p>
      <div class="chips"></div>
      <label class="sort"><span>Sort</span><select aria-label="Sort by">
        <option value="foryou" hidden>For you</option><option value="off">Biggest discount</option><option value="save">Most money saved</option>
        <option value="low">Price: low to high</option><option value="high">Price: high to low</option><option value="new">Newest</option>
      </select></label>
    </div>
    <div class="grid" aria-live="polite">{cards}</div>
    <div class="more" aria-hidden="true"></div>
    <div class="empty" hidden><h3>No deals match</h3><p>Try fewer filters.</p><button class="btn pink clear-all" type="button">Clear filters</button></div>
  </div>
</section>"""
    og = img_src(items[0]["image"], 800) if items else ""
    cfg = {"base": base, "key": key, "total": len(items), "chunks": chunks, "lock": lock or {}, "first": FIRST,
           "hour": hour, "site": site}
    return page(base, title, desc, body, og_image=og, config=cfg, active=active)


def build(data_dir, out, base):
    generated, deals, brands = load(data_dir)
    hour, t_gen = now_hour(generated)
    if out.exists():
        shutil.rmtree(out)
    (out / "assets").mkdir(parents=True)
    for f in (HERE / "assets").iterdir():
        if f.suffix in (".css", ".js"):
            shutil.copy(f, out / "assets" / f.name)
    shutil.copy(HERE.parent / "app" / "assets" / "icon" / "icon.png", out / "assets" / "icon.png")
    if (data_dir / "logos").exists():
        shutil.copytree(data_dir / "logos", out / "logos")
    # the product pages' extra photos (up to 2 more per product), from the collector
    if (data_dir / "g").exists():
        shutil.copytree(data_dir / "g", out / "d" / "g")

    # brands that have deals, in data order; index for the compact files
    by_brand = {}
    for d in deals:
        by_brand.setdefault(d["brand"], []).append(d)
    blist = sorted(brands.values(), key=lambda b: -len(by_brand.get(b["id"], [])))
    bidx = {b["id"]: i for i, b in enumerate(blist)}
    for d in deals:
        if d["brand"] not in bidx:
            bidx[d["brand"]] = len(blist)
            blist.append({"id": d["brand"], "name": d["brand"].title(), "domain": ""})
    # [id, name, domain, logo, items on sale, max %, set by hand, sale live (hand-set brands)]
    write(out, "d/brands.json", json.dumps(
        [[b["id"], b["name"], b.get("domain", ""), 1 if b.get("logo") else 0, len(by_brand.get(b["id"], [])),
          max((d["off"] for d in by_brand.get(b["id"], [])), default=b.get("max_off") or 0),
          1 if b.get("type") == "manual" else 0, 1 if b.get("sale_live") else 0] for b in blist],
        separators=(",", ":"), ensure_ascii=False))
    # search suggestions, as the app makes them (app/lib/search.dart): title words and
    # two-word phrases with their deal counts, plus who / type / garment / fabric with counts
    stop = set(dart_tables((HERE.parent / "app" / "lib" / "search.dart").read_text(encoding="utf-8")).get("_stop", []))
    counts = {}
    for d in deals:
        w = re.findall(r"[a-z]+", d["title"].lower())
        seen = set()
        for i, x in enumerate(w):
            if len(x) >= 3 and x not in stop:
                seen.add(x)
            if i + 1 < len(w) and len(x) >= 3 and len(w[i + 1]) >= 3 and x not in stop and w[i + 1] not in stop:
                seen.add(f"{x} {w[i + 1]}")
        for t in seen:
            counts[t] = counts.get(t, 0) + 1
    terms = sorted(((t, n) for t, n in counts.items() if n >= 3), key=lambda x: -x[1])[:5000]
    cats = []
    for label, val, test in (("Women", "W", lambda d: d["gender"] == "W"), ("Men", "M", lambda d: d["gender"] == "M"),
                             ("Boys", "B", lambda d: d["gender"] == "K" and d.get("kid") != "G"),
                             ("Girls", "G", lambda d: d["gender"] == "K" and d.get("kid") != "B")):
        cats.append([label, "Shopping for", "g", val, sum(1 for d in deals if test(d))])
    cats.append(["Ready to Wear", "Type", "t", "r", sum(1 for d in deals if d["category"] != "Unstitched")])
    cats.append(["Unstitched", "Type", "t", "u", sum(1 for d in deals if d["category"] == "Unstitched")])
    for key, group, p in (("kind", "Garment", "k"), ("fabric", "Fabric", "f")):
        c = {}
        for d in deals:
            if d.get(key):
                c[d[key]] = c.get(d[key], 0) + 1
        cats += [[v, group, p, v, n] for v, n in sorted(c.items(), key=lambda x: -x[1]) if v != "Other"]
    write(out, "d/suggest.json", json.dumps({"terms": terms, "cats": cats,
                                              "popular": [t for t, _ in terms if " " not in t][:12]},
                                             separators=(",", ":"), ensure_ascii=False))
    # the app's assistant word lists, read straight from its code so both understand the same words
    write(out, "d/ask.json", json.dumps(assistant_tables(), separators=(",", ":"), ensure_ascii=False))
    # a mixed sample for the swipe deck: good discounts, every kind of shopper
    import random
    rnd = random.Random(generated)
    pool = [d for d in deals if d["off"] >= 20]
    deck = []
    for g in ("W", "M", "K"):
        part = [d for d in pool if d["gender"] == g]
        deck += rnd.sample(part, min(len(part), {"W": 900, "M": 450, "K": 450}[g]))
    write(out, "d/deck.json", json.dumps([compact(d, bidx, hour) for d in deck], separators=(",", ":"), ensure_ascii=False))

    on_sale = [b for b in blist if by_brand.get(b["id"])]
    n_brands = len(on_sale)
    stamp = t_gen.strftime("%d %b, %H:%M UTC").lstrip("0")

    # ---- collections
    counts = {}
    for slug, (title, label, desc, test) in COLLECTIONS.items():
        items = [d for d in deals if test(d, hour)]
        counts[slug] = len(items)
        top = max((d["off"] for d in items), default=0)
        lock = {"g": {"women": "W", "men": "M", "boys": "K", "girls": "K"}.get(slug)}
        write(out, f"sale/{slug}/index.html", listing(
            base, out, f"c-{slug}", f"{title}: {plain(len(items))} deals, up to {top}% off | {SITE_NAME}",
            title, f"{plain(len(items))} deals, up to <b>{top}% off</b> · from {len({d['brand'] for d in items})} brands",
            f"{desc} {plain(len(items))} deals, up to {top}% off, updated {stamp}.", items, brands, bidx, hour,
            crumbs=[f'<a href="{base}">Home</a>', e(label)], lock={k: v for k, v in lock.items() if v}, active=slug))

    # ---- brand pages
    for b in blist:
        items = by_brand.get(b["id"], [])
        site = f"https://{b['domain']}" if b.get("domain") else ""
        visit = (f'<a class="btn" href="{e(site)}?utm_source=salemela&utm_medium=web&utm_campaign=deals" '
                 f'target="_blank" rel="noopener">Visit {e(b["name"])} ↗</a>') if site else ""
        if items:
            top = max(d["off"] for d in items)
            since = ago(t_gen, b.get("sale_since"))
            head = f'<div class="blogo">{logo(b, base, 64)}</div>'
            follow = f'<button class="btn follow" type="button" data-brand="{e(b["id"])}">Follow</button>'
            sub = (f'{plain(len(items))} items on sale, up to <b>{top}% off</b>'
                   f'{" · " + e(since) if since else ""} {visit}{follow}')
            write(out, f"brand/{b['id']}/index.html", listing(
                base, out, f"b-{b['id']}", f"{b['name']} sale: {plain(len(items))} items, up to {top}% off | {SITE_NAME}",
                f"{b['name']} sale", sub,
                f"Everything on sale at {b['name']} right now: {plain(len(items))} items, up to {top}% off. "
                f"Prices checked with {b['name']} about every 12 minutes.", items, brands, bidx, hour,
                crumbs=[f'<a href="{base}">Home</a>', f'<a href="{base}brands/">Brands</a>', e(b["name"])],
                head_extra=head, site=site))
        else:
            live = b.get("sale_live")
            status = "Sale is live on their website" if live else "No sale right now"
            body = f"""
<section class="head"><div class="wrap">
  <nav class="crumbs"><a href="{base}">Home</a> <span>/</span> <a href="{base}brands/">Brands</a> <span>/</span> {e(b['name'])}</nav>
  <div class="head-row"><div class="blogo">{logo(b, base, 64)}</div><div><h1>{e(b['name'])} sale</h1>
  <p class="sub"><span class="pill {'on' if live else ''}">{status}</span> {visit}<button class="btn follow" type="button" data-brand="{e(b['id'])}">Follow</button></p></div></div>
</div></section>
<section class="wrap nosale">
  <h2>Know the moment {e(b['name'])}'s sale starts</h2>
  <p>We check {e(b['name'])} every few hours. Follow {e(b['name'])} here, sign in with the same account in the Sale Mela app, and you'll get a notification as soon as the sale is on.</p>
  <a class="btn pink" href="{APK_URL}">Get the Android app</a> <a class="btn" href="{base}">See today's other sales</a>
</section>"""
            write(out, f"brand/{b['id']}/index.html", page(
                base, f"{b['name']} sale: is it on? | {SITE_NAME}",
                f"Is {b['name']} on sale? {status}. Get a notification when {b['name']}'s sale starts.", body))

    # ---- brands A-Z
    rows = []
    for b in sorted(blist, key=lambda b: (not by_brand.get(b["id"]), b["name"].lower())):
        items = by_brand.get(b["id"], [])
        info = (f'{plain(len(items))} on sale · up to {max(d["off"] for d in items)}%' if items
                else ("Sale live on their site" if b.get("sale_live") else "No sale right now"))
        rows.append(f'<div class="brow{" off" if not items else ""}" data-name="{e(b["name"].lower())}"><a class="brow-a" href="{base}brand/{b["id"]}/">'
                    f'{logo(b, base)}<span><b>{e(b["name"])}</b><small>{info}</small></span></a>'
                    f'<button class="bell" type="button" data-brand="{e(b["id"])}" aria-label="Follow {e(b["name"])}"></button></div>')
    body = f"""
<section class="head"><div class="wrap"><nav class="crumbs"><a href="{base}">Home</a> <span>/</span> Brands</nav>
<div class="head-row"><div><h1>All brands</h1><p class="sub"><b>{n_brands}</b> of {len(blist)} brands have a sale on right now</p></div></div>
<label class="bfind"><input type="search" placeholder="Find a brand" aria-label="Find a brand"></label></div></section>
<section class="wrap brands-grid">{''.join(rows)}</section>"""
    write(out, "brands/index.html", page(base, f"All {len(blist)} brands on sale in Pakistan | {SITE_NAME}",
                                           f"{n_brands} Pakistani clothing brands have a sale on right now.", body,
                                           config={"base": base, "page": "brands"}))

    # ---- search
    allk = sorted(deals, key=lambda d: (-d["off"], -(d["was"] - d["price"])))
    chunks = write_chunks(out, "all", [compact(d, bidx, hour) for d in allk])
    body = f"""
<section class="head"><div class="wrap"><nav class="crumbs"><a href="{base}">Home</a> <span>/</span> Search</nav>
<div class="head-row"><div><h1 class="q-title">Search</h1><p class="sub q-sub">Searching {plain(len(allk))} deals</p></div></div></div></section>
<section class="wrap shop">
  <aside class="filters" aria-label="Filters"><div class="f-in"></div></aside>
  <div class="results">
    <div class="toolbar">
      <button class="btn f-open" type="button"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 5h18v2H3zm4 6h10v2H7zm3 6h4v2h-4z"/></svg>Filters<i class="fcount" hidden></i></button>
      <p class="count"></p><div class="chips"></div>
      <label class="sort"><span>Sort</span><select aria-label="Sort by"><option value="off">Biggest discount</option><option value="save">Most money saved</option><option value="low">Price: low to high</option><option value="high">Price: high to low</option><option value="new">Newest</option></select></label>
    </div>
    <div class="grid" aria-live="polite"></div><div class="more" aria-hidden="true"></div>
    <div class="empty" hidden><h3>Nothing found</h3><p>Try another word, or a brand name.</p></div>
  </div>
</section>"""
    write(out, "search/index.html", page(base, f"Search deals | {SITE_NAME}", "Search every sale in Pakistan.", body,
                                          config={"base": base, "key": "all", "total": len(allk), "chunks": chunks,
                                                  "search": True, "first": 0, "hour": hour}))

    # ---- home
    write(out, "index.html", home(base, deals, brands, blist, by_brand, counts, hour, t_gen, generated, bidx))

    # ---- sitemap and robots
    urls = [""] + [f"sale/{s}/" for s in COLLECTIONS] + ["brands/"] + [f"brand/{b['id']}/" for b in blist]
    write(out, "sitemap.xml", '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'
          + "".join(f"<url><loc>{SITE}{base}{u}</loc></url>" for u in urls) + "</urlset>\n")
    write(out, "robots.txt", "User-agent: *\nAllow: /\n")
    write(out, "404.html", page(base, f"Page not found | {SITE_NAME}", "", f"""
<section class="wrap nosale"><h1>That page is on sale… somewhere else</h1><p>We couldn't find it. Try the home page or search.</p>
<a class="btn pink" href="{base}">Go to today's sales</a></section>"""))
    print(f"built {len(deals):,} deals, {len(blist)} brands, {len(COLLECTIONS)} collections -> {out}")


def rail(title, more, items, brands, hour, sub=""):
    cards = "".join(card(d, brands, hour) for d in items)
    return f"""
<section class="rail wrap">
  <div class="rail-head"><div><h2>{title}</h2>{f'<p>{sub}</p>' if sub else ''}</div>
    <div class="rail-nav"><a class="see" href="{more}">See all</a>
    <button class="arrow prev" type="button" aria-label="Scroll left">‹</button><button class="arrow next" type="button" aria-label="Scroll right">›</button></div></div>
  <div class="track">{cards}</div>
</section>"""


def home(base, deals, brands, blist, by_brand, counts, hour, t_gen, generated, bidx):
    def pick(test, n=16, per_brand=2, key=lambda d: (-d["off"], -(d["was"] - d["price"]))):
        out, seen = [], {}
        for d in sorted((d for d in deals if test(d)), key=key):
            if seen.get(d["brand"], 0) >= per_brand:
                continue
            seen[d["brand"]] = seen.get(d["brand"], 0) + 1
            out.append(d)
            if len(out) >= n:
                break
        return out

    on = [b for b in blist if by_brand.get(b["id"])]
    total = len(deals)
    top_off = max(d["off"] for d in deals)
    fresh = sorted((b for b in on if b.get("sale_since")), key=lambda b: b["sale_since"], reverse=True)
    brand_chips = "".join(
        f'<a class="bchip" href="{base}brand/{b["id"]}/">{logo(b, base, 52)}<b>{e(b["name"])}</b>'
        f'<small>up to {max(d["off"] for d in by_brand[b["id"]])}%</small>'
        f'{"<i>NEW SALE</i>" if b.get("sale_since") and (t_gen - datetime.fromisoformat(b["sale_since"])).total_seconds() < 72 * 3600 else ""}</a>'
        for b in on[:24])
    who = "".join(
        f'<a class="who who-{s}" href="{base}sale/{s}/"><span>{COLLECTIONS[s][1]}</span><small>{plain(counts[s])} deals</small></a>'
        for s in ("women", "men", "boys", "girls"))
    tiles = "".join(
        f'<a class="tile" href="{base}sale/{s}/"><b>{e(COLLECTIONS[s][1])}</b><small>{plain(counts[s])}</small></a>'
        for s in ("lawn", "unstitched", "kurta", "formal", "under-2000", "70-off", "last-chance", "new-today"))
    home_items = []
    rails = []
    # newest sales first: the script turns seen_min into "12 min ago"
    dropped = pick(lambda d: d.get("seen_min"), n=16, per_brand=2, key=lambda d: -(d.get("seen_min") or 0))
    home_items += dropped
    drop_rail = rail("Just dropped", f"{base}search/?sort=new", dropped, brands, hour,
                     "Went on sale in the last few hours").replace('class="rail wrap"', 'class="rail wrap dropped"')
    for title, slug, test, sub in [
        ("Biggest drops right now", "70-off", lambda d: True, "The deepest discounts across every brand"),
        ("New on sale today", "new-today", lambda d: is_new(d, hour), "Went on sale in the last 24 hours"),
        ("Last chance", "last-chance", low_stock, "One or two sizes left"),
        ("Lawn under Rs 3,000", "lawn", lambda d: d.get("fabric") == "Lawn" and d["price"] < 3000, ""),
        ("For him", "men", lambda d: d["gender"] == "M", "Kurtas, shirts and suiting"),
        ("For the kids", "boys", lambda d: d["gender"] == "K", "Boys and girls"),
    ]:
        items = pick(test)
        if items:
            home_items += items
            rails.append(rail(title, f"{base}sale/{slug}/", items, brands, hour, sub))
    # three of the best deals, from three brands, for the collage beside the headline
    hero = pick(lambda d: d["off"] >= 60 and d["gender"] == "W", n=3, per_brand=1)
    home_items += hero
    art = '<div class="hero-art" aria-hidden="true">' + "".join(
        f'<a href="#p={e(d["id"])}" data-id="{e(d["id"])}" class="card-lite" tabindex="-1"><img src="{e(img_src(d["image"], 500))}" alt="">'
        f'<span class="off">-{d["off"]}%</span><div class="ha-info"><div class="br">{e(brands.get(d["brand"], {}).get("name", ""))}</div>'
        f'<b>Rs {plain(d["price"])}</b><s>{plain(d["was"])}</s></div></a>' for d in hero) + "</div>"
    data = {d["id"]: compact(d, bidx, hour) for d in home_items}
    body = f"""
<section class="hero">
  <div class="wrap hero-in">
    <h1>Every sale in Pakistan.<br><span>One place.</span></h1>
    <form class="hero-search" action="{base}search/" role="search">
      <input name="q" type="search" autocomplete="off" placeholder="Try “lawn 3 piece”, “kurta” or “Gul Ahmed”" aria-label="Search deals">
      <button class="btn pink" type="submit">Search</button>
    </form>
    <div class="who-row">{who}</div>
    {art}
  </div>
</section>
<section class="wrap block">
  <div class="rail-head"><div><h2>Sales on right now</h2><p>{len(on)} brands have a sale on. Tap one to see everything.</p></div><div class="rail-nav"><a class="see" href="{base}brands/">All brands</a></div></div>
  <div class="bchips">{brand_chips}</div>
</section>
<section class="wrap block picks-wrap">
  <div class="picks">
    <div class="picks-art" aria-hidden="true">{''.join(f'<img src="{e(img_src(d["image"], 300))}" alt="">' for d in dropped[:3])}</div>
    <div class="picks-txt"><h2>Your 10 picks for today</h2><p>Swipe a few. Home then shows more of what you like, first.</p></div>
    <button class="btn pink deck-open" type="button">Start swiping</button>
  </div>
</section>
<section class="wrap block mine" hidden><div class="rail-head"><div><h2>Your brands</h2><p>Brands you follow</p></div></div><div class="bchips mine-chips"></div></section>
<section class="rail wrap foryou" hidden><div class="rail-head"><div><h2>Picked for you</h2><p class="foryou-why">From what you liked and saved</p></div>
  <div class="rail-nav"><button class="arrow prev" type="button" aria-label="Scroll left">‹</button><button class="arrow next" type="button" aria-label="Scroll right">›</button></div></div><div class="track"></div></section>
<section class="wrap block"><div class="tiles">{tiles}</div></section>
{drop_rail}
{''.join(rails[:3])}
<section class="wrap promo">
  <div class="promo-in">
    <div><h2>Never miss your brand's sale</h2>
    <p>Follow your favourite brands and save items. The Sale Mela app tells you the moment a sale starts, a price drops, or your size is about to sell out.</p></div>
    <div class="promo-cta"><a class="btn white" href="{APK_URL}">Get the Android app</a><span>Free, and your saved items and brands come with you.</span></div>
  </div>
</section>
{''.join(rails[3:])}"""
    fresh_name = fresh[0]["name"] if fresh else ""
    desc = (f"{plain(total)} items on sale from {len(on)} Pakistani clothing brands, up to {top_off}% off. "
            f"Lawn, kurtas, unstitched, kids and more, updated every 12 minutes.")
    return page(base, f"{SITE_NAME}: every sale in Pakistan, one place", desc, body,
                og_image=img_src(home_items[0]["image"], 800) if home_items else "",
                config={"base": base, "page": "home", "items": data, "hour": hour,
                        "brands_inline": True})


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    base = "/"
    if "--base" in sys.argv:
        base = sys.argv[sys.argv.index("--base") + 1]
        args = [a for a in args if a != base]
    if "--site" in sys.argv:
        SITE = sys.argv[sys.argv.index("--site") + 1].rstrip("/")
        args = [a for a in args if a.rstrip("/") != SITE]
    FIREBASE = firebase_config()
    build(Path(args[0]), Path(args[1]), base)
