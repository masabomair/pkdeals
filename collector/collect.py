#!/usr/bin/env python3
"""Collect discounted products from Pakistani clothing brands.

Each brand runs on Shopify, which publishes a public product feed at
https://<domain>/products.json. A product is "on sale" when a variant's
compare_at_price (old price) is higher than its price.

Output (in ../docs/data, served by GitHub Pages):
  deals/<brand>.json - that brand's in-stock discounted products, best first
  top.json           - the 2000 best deals across all brands (home screen)
  brands.json        - per-brand summary (sale count, max % off, last checked)

Price history (in ../history, or $HISTORY_DIR, only if that folder exists):
  <brand>.jsonl      - every product's price over time, one line per product
"""
import calendar
import html
import json
import statistics
from collections import Counter
import os
import re
import sys
import time

import robots
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / "docs" / "data"
UA = "Mozilla/5.0 (Linux; Android 13) PKDealsBot/1.0"
PAGE_SIZE = 250
MAX_PAGES = 100         # Shopify's own ceiling: 100 pages = 25,000 products per brand
DELAY = 1.0             # seconds between one brand's page requests, to be polite
WORKERS = 8             # brands read at the same time

KIDS = re.compile(r"\b(kids?|boys?|girls?|junior|infants?|baby(?!\s*(?:pink|blue|doll|grey|gray))|toddler|newborn)\b", re.I)
MEN = re.compile(r"\b(men|mens|men's|male|gents|man)\b", re.I)
WOMEN = re.compile(r"\b(women|womens|women's|ladies|female|woman)\b", re.I)
NON_CLOTHING = [
    ("Footwear", re.compile(r"shoe|footwear|sandal|slipper|sneaker|heels|loafer|chappal|khussa|\bslides?\b|clogs?\b|flip ?flops?|crocs\b|\bboots?\b(?![\s-]*cut)|peshawari", re.I)),
    ("Bags & Accessories", re.compile(r"\bbags?\b|accessor|jewel|wallet|belt|\bcaps?\b(?![\s-]*sleeves?)|scrunch|scarf|scarv|head ?wear|sock|watch|sunglass|stitching|pocket ?squares?|cuff ?links?|neck ?ties?|bow ?ties?|\bties?\b(?![\s-]*(?:dye|&\s*dye|and\s*dye))|hair ?(?:band|clip|pin)|bracelet|earrings?|necklace|keychain|mask\b", re.I)),
    ("Fragrance & Beauty", re.compile(r"fragrance|perfume|scent|beauty|cosmetic|makeup|salt\b|body mist|nail|lipstick|lotion|deodorant|\bgel\b|serum|(?:face|hand|night|day|eye|skin)\s*cream|face ?wash|shampoo|\bsoap\b|\battar\b|cologne|body spray", re.I)),
    ("Home", re.compile(r"\bhome\b|bed ?sheet|bedding|duvet|cushion|towel|curtain|quilt|prayer ?mats?|janamaz", re.I)),
    # baby extras sold with kids' clothes; skipped when the title names a
    # garment ("Romper With Bib", "Bib Frock" stay)
    ("Baby extras", re.compile(r"\bbibs?\b|wrapping sheets?|swaddle|mittens?|\bbooties\b", re.I)),
    # not products: a tailoring add-on, gift cards
    ("Add-ons", re.compile(r"\bcustom(?:ised|ized)? siz(?:e|ing)\b|customi[sz]ation charges?|gift ?cards?|gift ?wrap", re.I)),
]
# clothes that, for grown-ups, are women's or men's things
WOMEN_ITEM = re.compile(r"\b(dupattas?|kurtis?|frocks?|lehn?gas?|lehengas?|sarees?|saris?|abayas?|gowns?|skirts?|peplum|maxi|ladies)\b", re.I)
MEN_ITEM = re.compile(r"\b(polos?|kurta ?(?:shalwar|pajama|pyjama)|sherwanis?|waist ?coats?|boxers?)\b", re.I)
KID_TAGS = {"kids", "kid", "boys", "girls", "boy", "girl", "junior", "juniors", "baby", "infant", "infants"}
UNSTITCHED = re.compile(r"un[\s-]?stitch|\bfabrics?\b|\brts\b|ready[\s-]?to[\s-]?stitch", re.I)
STITCHED = re.compile(r"(?<!un)(?<!un-)(?<!un )stitched|\bpret\b|\brtw\b|ready[\s-]?to[\s-]?wear|\bready[\s-]?made", re.I)
UNSTITCHED_TAGS = {"unstitched", "un-stitched", "unstitch", "ready to stitch", "rts", "fabric", "fabrics"}
SIZE_OPT = re.compile(r"size|\bage\b|waist", re.I)
NOT_SIZE_OPT = re.compile(r"colou?r|shade|fabric|material|title|style|piece", re.I)
DROP = {"Footwear", "Bags & Accessories", "Home", "Baby extras", "Add-ons"}   # not shown in the app
# grown-up clothes never cost this little: below it is an add-on, a sample or
# a price in another currency (Qalamkar lists some items in dollars)
MIN_ADULT_PRICE = 300
GALLERY = 3          # photos per product at most (the first is in all.json)
GALLERY_SHARDS = 251 # the extra photos are split into this many small files (data/g/<n>.json); a prime spreads Shopify ids evenly
# clearly a garment: words like "Beauty" or "Salt" in its name (a frock
# called "Beauty", a "Salt & Pepper" tee) don't make it a beauty product
GARMENT = re.compile(r"shirt|\btees?\b|kurta|kurti|\bsuit|frock|pa?jama|pyjama|trouser|jeans|dress|jumpsuit|"
                     r"co-?ord|romper|sweater|jacket|hoodie|\btops?\b|shalwar|kameez|dupatta|\bpants?\b|"
                     r"shorts?\b|abaya|waistcoat|sando|nightwear|\b\dpc|\d ?piece", re.I)

# Shade names -> 14 simple colours. Order matters: first match wins
# ("rani pink" -> Pink, "khaki olive" -> Green, "off white" -> White).
COLOURS = [
    ("Multi", r"multi"),
    ("Pink", r"pink|peach|magenta|fuch?sia|gulabi|rose|blush|salmon"),
    ("Purple", r"purple|lilac|lavender|mauve|grape|plum|violet|aubergine"),
    ("Maroon", r"maroon|burgundy|wine|oxblood"),
    ("Red", r"\bred\b|cherry|crimson|scarlet"),
    ("Orange", r"orange|rust|coral|tangerine|apricot"),
    ("Yellow", r"yellow|mustard|lemon|\bgold"),
    ("Green", r"green|olive|mehndi|mint|emerald|pistachio|\bsage|\blime"),
    ("Blue", r"blue|navy|teal|\bsky|indigo|denim|aqua|turquoise|ferozi|cyan"),
    ("Brown", r"brown|coffee|chocolate|\btan\b|copper|mocha|camel|cinnamon"),
    ("Grey", r"gr[ae]y|charcoal|silver|ash\b|slate"),
    ("White", r"white|ivory|coconut milk|\bchalk"),
    ("Beige", r"beige|cream|\bsand|fawn|khaki|stone|nude|\bskin|ecru|champagne|oat|biscuit|off-white"),
    ("Black", r"black|\bjet\b"),
]
COLOURS = [(n, re.compile(rx, re.I)) for n, rx in COLOURS]
WORDS = {"one": 1, "two": 2, "three": 3, "four": 4}
PIECES = re.compile(r"\b(\d|one|two|three|four)\s*-?\s*(?:pc|pcs|piece|pieces)\b", re.I)
CODE_PIECES = re.compile(r"[A-Z]\d{2,}P([1-4])T?\b")   # article codes like SS26FOR430P3
JUNK = re.compile(r"free delivery|gift ?card|threshold|shipping|insurance", re.I)
# bridal couture is sold by appointment: the shop's page shows no price even
# when its data has one (Sadaf Fawad Khan "Amaryllis", type "Bridals")
APPOINTMENT_ONLY = re.compile(r"^\s*(bridals?|bridal couture|couture)\s*$", re.I)
KINDS = [
    ("Outerwear", re.compile(r"jacket|shacket|coat\b|\bcape\b|sweater|sweatshirt|hoodie|cardigan|blazer|shrug|puffer|gilet|jumper|pullover|waistcoat|poncho|sherwani", re.I)),
    ("Bottoms", re.compile(r"trouser|\bpants?\b|jeans|shalwar|salwar|culotte|palazzo|skirt|tights|shorts?\b|jogger|cargo|chino|legging|sharara|gharara|pajama|pyjama|bottoms?\b|capri|dhoti|jegging|track ?pants?", re.I)),
    ("Dupattas & Shawls", re.compile(r"dupatta|shawl|stole\b", re.I)),
    ("Shirts & Tops", re.compile(r"shirt|kurta|kurti|kameez|\btops?\b|\btee|polo|tunic|blouse|frock|kaftan|peplum|henley|vest\b|camisole|tank\b|angrakha|dress|jalabiya|jubba|abaya|gown|maxi|sando|mock ?neck|high ?neck|turtle ?neck|crop\b|bodysuit|thermal", re.I)),
]
FABRICS = [
    ("Lawn", r"lawn"),
    ("Cambric", r"cambric"),
    ("Khaddar", r"khaddar|khadar|khaddi|khadder"),
    ("Karandi", r"karandi"),
    ("Linen", r"linen"),
    ("Cotton", r"cotton"),
    ("Chiffon", r"chiffon"),
    ("Silk", r"silk"),
    ("Velvet", r"velvet"),
    ("Organza", r"organza"),
    ("Net", r"\bnet\b"),
    ("Jacquard", r"jacquard|jaquard"),
    ("Marina", r"marina"),
    ("Wool", r"wool|pashmina|cashmere|tweed"),
    ("Denim", r"denim|jeans"),
    ("Jersey", r"jersey"),
    ("Viscose", r"viscose|rayon|modal"),
    ("Dobby", r"dobby"),
    ("Slub", r"slub"),
    ("Poplin", r"poplin"),
    ("Georgette", r"georgette"),
    ("Crepe", r"crepe|crêpe"),
    ("Fleece", r"fleece"),
    ("Corduroy", r"corduroy|cord\b"),
    ("Satin", r"satin"),
    ("Twill", r"twill"),
    ("Muslin", r"muslin|voile"),
    ("Wash & Wear", r"wash\s*(?:n|&|and|'n')\s*wear"),
    ("Cross Hatch", r"cross\s*-?hatch"),
    ("Blended", r"blended|polyester|\bpoly\b"),
    ("Interlock", r"interlock"),
]
FABRICS = [(n, re.compile(rx, re.I)) for n, rx in FABRICS]
SUIT = re.compile(r"\bsuits?\b|co-?ord|\bsets?\b|ensemble|jump ?suit|romper|onesie|body ?suit|play ?suit|dungaree|overalls?|sleep ?suit|night ?suit|track ?suit|lehn?ga|lehenga|jhabla", re.I)
# a name with only a fabric and "formal"/"bridal" (EMBROIDERED CHIFFON SF-417) is a suit
FORMAL = re.compile(r"\b(formal|formals|bridal|festive|luxury|wedding|party ?wear)\b", re.I)


def base_colour(name):
    for base, rx in COLOURS:
        if rx.search(name):
            return base
    return None


def colours(p):
    """Simple colours of the product's in-stock variants (or from its text)."""
    idx = next((i for i, o in enumerate(p.get("options") or [])
                if re.search(r"colou?r|shade", o.get("name", ""), re.I)), None)
    found = []
    if idx is not None:
        for v in p.get("variants", []):
            if v.get("available", True):
                c = base_colour(v.get(f"option{idx + 1}") or "")
                if c and c not in found:
                    found.append(c)
    if not found:   # brands without a colour option: description "Color:" line
        m = re.search(r"colou?r\s*:\s*([A-Za-z][A-Za-z \-]{1,25})", description(p), re.I)
        if not m:   # e.g. "in a warm rust shade"
            m = re.search(r"((?:[a-z]+ ){0,2}[a-z]+) (?:shade|colou?r|tone|hue)\b", description(p), re.I)
        c = base_colour(m.group(1)) if m else None
        if c:
            found.append(c)
    if not found:   # else the title and tags
        text = " ".join([p.get("title") or ""] + list(p.get("tags") or []))
        hits = [(m.start(), base) for base, rx in COLOURS for m in [rx.search(text)] if m]
        if hits:
            found.append(min(hits)[1])
    return found


def description(p):
    text = re.sub(r"<[^>]+>", " ", html.unescape(p.get("body_html") or ""))
    return re.sub(r"\s+", " ", text)


def fabric(p, brand_name=""):
    """Main fabric: named first in the title, else the description's
    "Fabric:" line, else product type, tags, or anywhere in the description."""
    brand_rx = re.compile(re.escape(brand_name), re.I) if brand_name else None
    desc = description(p)
    field = re.search(r"(?:fabric|material|composition)\s*(?:&\s*care)?\s*:?\s*([^:]{0,60})", desc, re.I)
    sources = [p.get("title") or "", field.group(1) if field else "",
               p.get("product_type") or "", " ".join(p.get("tags") or []), desc]
    for text in sources:
        if brand_rx:
            text = brand_rx.sub(" ", text)   # "Nishat Linen" is a brand, not a fabric
        hits = [(m.start(), name) for name, rx in FABRICS for m in [rx.search(text)] if m]
        if hits:
            return min(hits)[1]
    return None


def pieces_and_kind(p, category):
    text = f"{p.get('product_type') or ''} {p.get('title') or ''}"
    every = f"{text} {' '.join(p.get('tags') or [])}"
    m = PIECES.search(text) or PIECES.search(every) or CODE_PIECES.search(p.get("title") or "")
    n = None
    if m:
        g = m.group(1).lower()
        n = int(g) if g.isdigit() else WORDS[g]
        n = min(n, 3)
    if category not in ("Ready to Wear", "Unstitched"):
        return n, None
    if (n and n >= 2) or SUIT.search(text):
        return n, "Suits & Sets"
    if category == "Unstitched":
        # single unstitched pieces are fabric, not ready-made shirts/bottoms
        if KINDS[2][1].search(text):
            return n, "Dupattas & Shawls"
        return n, None
    for kind, rx in KINDS:
        if rx.search(text):
            return n, kind
    # names that say nothing ("PLC-05"): the shop's tags often do
    tags = " ".join(p.get("tags") or [])
    if SUIT.search(tags):
        return n, "Suits & Sets"
    for kind, rx in KINDS:
        if rx.search(tags):
            return n, kind
    if re.search(r"\bdenim\b", text, re.I):
        return n, "Bottoms"           # "Men Regular Fit Denim" = jeans
    if FORMAL.search(f"{text} {tags}"):
        return n, "Suits & Sets"      # "Embroidered Velvet Formal"
    return n, "Other"


def fetch_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


GIRL = re.compile(r"\b(girls?|baby ?girls?|daughters?|frocks?)\b", re.I)
BOY = re.compile(r"\b(boys?|baby ?boys?|sons?)\b", re.I)


# clothes that, for kids in Pakistan, are girls' or boys' things
GIRL_ITEM = re.compile(r"\b(frocks?|dupattas?|kurtis?|lehn?gas?|lehengas?|ghararas?|shararas?|skirts?|tights|"
                       r"leggings|peplum|gowns?|maxi|capes?|cape-style|angrakha|long scarf)\b", re.I)
BOY_ITEM = re.compile(r"\b(waist ?coats?|sherwanis?|prince ?coat|kurta ?(?:shalwar|pajama|pyjama))\b", re.I)


def kid_of(p):
    """For kids' items: "B" (boys), "G" (girls) or None (both / can't tell).
    Decided by, in order: the title, then the product type, saying boys or
    girls; the tags (those naming only boys against those naming only girls);
    clothes that are girls' or boys' things (frock, dupatta / waistcoat...).
    A brand's own pattern fills in the rest later (settle_kids)."""
    title, ptype = p.get("title") or "", p.get("product_type") or ""
    tags = [str(t) for t in (p.get("tags") or [])]
    for text in (title, ptype):
        g, b = GIRL.search(text), BOY.search(text)
        if g and not b:
            return "G"
        if b and not g:
            return "B"
    gv = sum(1 for t in tags if GIRL.search(t) and not BOY.search(t))
    bv = sum(1 for t in tags if BOY.search(t) and not GIRL.search(t))
    if gv != bv:
        return "G" if gv > bv else "B"
    text = " ".join([title, ptype, *tags])
    g, b = GIRL_ITEM.search(text), BOY_ITEM.search(text)
    if g and not b:
        return "G"
    if b and not g:
        return "B"
    return None


def settle_kids(deals, brand):
    """Kids' items a brand doesn't label: a brand that sells only girls' (or
    only boys') kids clothes - set in brands.json as kid_default, or seen
    from 90%+ of its labelled items when those are at least half - gets
    that for the rest."""
    kids = [d for d in deals if d["gender"] == "Kids"]
    default = brand.get("kid_default")
    clear = Counter(d["kid"] for d in kids if d["kid"])
    unclear = sum(1 for d in kids if d["kid"] is None)
    # only when the brand labels at least as many as it leaves unlabelled
    # (Saya labels its boys' suits and not its girls' lawn shirts)
    if not default and sum(clear.values()) >= 20 and sum(clear.values()) >= unclear:
        top, n = clear.most_common(1)[0]
        if n / sum(clear.values()) >= 0.9:
            default = top
    if default:
        for d in kids:
            if d["kid"] is None:
                d["kid"] = default


def classify(p, default_gender="Women"):
    """Return (gender, category) from title, product_type and tags."""
    title = p.get("title") or ""
    ptype = p.get("product_type") or ""
    tag_list = [t.strip().lower() for t in (p.get("tags") or [])]
    tags = " ".join(tag_list)
    main = f"{ptype} {title}"
    every = f"{main} {tags}"

    if KIDS.search(main):
        gender = "Kids"
    elif MEN.search(main) and not WOMEN.search(main):
        gender = "Men"
    elif WOMEN.search(main):
        gender = "Women"
    elif any(t in KID_TAGS for t in tag_list):   # exact tags only: "all-girls" means women
        gender = "Kids"
    elif MEN.search(tags) and not WOMEN.search(tags):
        gender = "Men"
    elif WOMEN.search(tags) and not MEN.search(tags):
        gender = "Women"
    elif WOMEN_ITEM.search(main) and not MEN_ITEM.search(main):
        gender = "Women"          # a kurti or dupatta at a menswear brand (Diners)
    elif MEN_ITEM.search(main) and not WOMEN_ITEM.search(main):
        gender = "Men"            # a polo or waistcoat at a womenswear brand
    else:
        gender = default_gender   # most brands are womenswear; menswear brands set "gender"

    for name, rx in NON_CLOTHING:
        if rx.search(main):
            if name in ("Fragrance & Beauty", "Baby extras", "Add-ons") and GARMENT.search(title):
                continue
            return gender, name
    # the product's own title decides first, then its type, then exact tags
    # (tags like "hide-fabric" on ready-made items must not count)
    for text in (title, ptype):
        if UNSTITCHED.search(text):
            return gender, "Unstitched"
        if STITCHED.search(text):
            return gender, "Ready to Wear"
    if any(t in UNSTITCHED_TAGS for t in tag_list):
        return gender, "Unstitched"
    return gender, "Ready to Wear"


def typo_was(was, p):
    """A size whose old price is far above the item's usual old price is a
    typo in the brand's shop (Limelight once listed one size of a Rs 3,699
    shirt as Rs 377,638), not a real discount."""
    olds = []   # a size with no old price counts at its normal price
    for v in p.get("variants", []):
        try:
            olds.append(max(float(v.get("compare_at_price") or 0), float(v.get("price") or 0)))
        except ValueError:
            pass
    olds = [o for o in olds if o > 0]
    return bool(olds) and was > 2 * statistics.median_low(olds)


def snapshot(p):
    """The item's usual price and old price right now (the most common across
    its sizes, sold out or not), for the price history. was is 0 when the
    item isn't discounted."""
    vs = p.get("variants") or []
    try:
        price = Counter(round(float(v.get("price") or 0)) for v in vs).most_common(1)[0][0]
        was = Counter(round(float(v.get("compare_at_price") or 0)) for v in vs).most_common(1)[0][0]
    except (ValueError, IndexError):
        return None
    if price <= 0:
        return None
    return price, (was if was > price else 0), (p.get("created_at") or "")[:10] or None


def to_deal(brand, p):
    if JUNK.search(p.get("title") or ""):
        return None
    if APPOINTMENT_ONLY.search(p.get("product_type") or ""):
        return None
    # some shops sell much more than clothes (toys, crockery...): a brand can
    # list the product types to keep, exactly as the shop names them
    keep = brand.get("keep_types")
    if keep and (p.get("product_type") or "").strip() not in keep:
        return None
    best = None
    sizes = []
    opts = p.get("options") or []
    size_idx = next((i for i, o in enumerate(opts) if SIZE_OPT.search(o.get("name", ""))), None)
    if size_idx is None and len(opts) == 1 and not NOT_SIZE_OPT.search(opts[0].get("name", "")):
        size_idx = 0
    all_sizes = set()   # every size the item comes in, sold out or not
    for v in p.get("variants", []):
        if size_idx is not None:
            sz = (v.get(f"option{size_idx + 1}") or "").strip()
            if sz and sz != "Default Title":
                all_sizes.add(sz)
        try:
            price = float(v.get("price") or 0)
            was = float(v.get("compare_at_price") or 0)
        except ValueError:
            continue
        if not v.get("available", True):
            continue
        if price > 0 and was > price and not typo_was(was, p):
            if best is None or (was - price) / was > (best[1] - best[0]) / best[1]:
                best = (price, was)
            if size_idx is not None:
                sz = (v.get(f"option{size_idx + 1}") or "").strip()
                if sz and sz != "Default Title" and sz not in sizes:
                    sizes.append(sz)
    if not best:
        return None
    price, was = best
    off = round((was - price) / was * 100)
    if off < 1:
        return None
    img = (p.get("images") or [{}])[0].get("src")
    if img:
        img += ("&" if "?" in img else "?") + "width=500"
    gender, category = classify(p, brand.get("gender", "Women"))
    if category in DROP:
        return None
    if gender != "Kids" and price < MIN_ADULT_PRICE:
        return None
    pieces, kind = pieces_and_kind(p, category)
    # up to 2 more photos (3 in all) for the product page's gallery
    more = []
    for i in (p.get("images") or [])[1:]:
        src = i.get("src") if isinstance(i, dict) else None
        if src and len(more) < GALLERY - 1:
            more.append(src + ("&" if "?" in src else "?") + "width=900")
    deal = {
        "id": f"{brand['id']}-{p['id']}",
        "brand": brand["id"],
        "title": p.get("title", "").strip(),
        "url": f"https://{brand['domain']}/products/{p['handle']}",
        "image": img,
        "price": round(price),
        "was": round(was),
        "off": off,
        "gender": gender,
        "category": category,
        "sizes": sizes[:12],
        "size_total": len(all_sizes),
        "colors": colours(p),
        "pieces": pieces,
        "kind": kind,
        "fabric": fabric(p, brand["name"]) if category in ("Ready to Wear", "Unstitched") else None,
        "kid": kid_of(p) if gender == "Kids" else None,
    }
    if more:
        deal["more"] = more
    return deal


def fetch_text(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=30) as r:
        return r.read().decode("utf-8", "ignore")


def feed_path(brand, page=1):
    # a brand can be read from one collection (e.g. only its clothing)
    coll = f"/collections/{brand['collection']}" if brand.get("collection") else ""
    return f"{coll}/products.json?limit={PAGE_SIZE}&page={page}"


def shop_allows(brand):
    """Does the shop's robots.txt allow reading its product feed?"""
    return robots.allowed(robots.rules_for(brand["domain"], UA), feed_path(brand))


def collect_brand(brand):
    if brand.get("type") == "manual":   # never read: sale status is set by hand
        return [], 0, {}
    deals, total, seen, prices = [], 0, set(), {}
    for page in range(1, MAX_PAGES + 1):
        url = f"https://{brand['domain']}{feed_path(brand, page)}"
        try:
            products = fetch_json(url).get("products", [])
        except urllib.error.HTTPError as e:
            if e.code == 400 and page > 1:
                break  # past the last page Shopify allows
            raise
        fresh = [p for p in products if p.get("id") not in seen]
        if products and not fresh:
            break  # some stores repeat the last page for ever past the real end
        seen.update(p.get("id") for p in fresh)
        total += len(fresh)
        for p in fresh:
            snap = snapshot(p)
            if snap:
                prices[str(p["id"])] = snap
            d = to_deal(brand, p)
            if d:
                deals.append(d)
        if len(products) < PAGE_SIZE:
            break
        time.sleep(DELAY)
    settle_kids(deals, brand)
    if brand.get("kid_page") and KID_PAGES:
        kids_from_pages(brand, deals)
    return deals, total, prices


HISTORY = Path(os.environ.get("HISTORY_DIR") or ROOT.parent / "history")

# Some shops (Sanaulla) show "Gender: Girls/Boys" only on the product page.
# For their unlabelled kids' items the page is read, politely: at most
# KID_PAGE_LIMIT pages a round, a pause between them, and every answer kept
# (with the price history), so each product is read once. Off in the quick
# sale check.
KID_PAGES = False
KID_PAGE_LIMIT = 30
KID_FIELD = re.compile(r"Gender\s*:?\s*(?:<[^>]*>\s*)*(Girls?|Boys?)\b", re.I)


def kids_from_pages(brand, deals):
    f = HISTORY / f"kids-{brand['id']}.json"
    try:
        known = json.loads(f.read_text()) if f.exists() else {}
    except ValueError:
        known = {}
    rules = robots.rules_for(brand["domain"], UA)
    asked = 0
    for d in deals:
        if d["gender"] != "Kids" or d["kid"] is not None:
            continue
        pid = d["id"].split("-", 1)[1]
        if pid not in known and asked < KID_PAGE_LIMIT:
            path = d["url"].split(brand["domain"], 1)[-1]
            if not robots.allowed(rules, path):
                continue
            asked += 1
            try:
                page = fetch_text(d["url"])
                m = KID_FIELD.search(page)
                known[pid] = m.group(1)[0].upper() if m else "U"   # U: page doesn't say
            except Exception:  # noqa: BLE001 - try again next round
                pass
            time.sleep(2)
        if known.get(pid) in ("G", "B"):
            d["kid"] = known[pid]
    if HISTORY.is_dir():
        f.write_text(json.dumps(known, sort_keys=True))


def update_history(old_lines, prices, stamp):
    """Price history of one brand: one line per product, in id order,
    {"id", "listed", "p": [[when, price, was], ...]}. A new entry is added only
    when the price or old price changes, so the file stays small and git
    diffs stay a few lines. Products that left the shop keep their history."""
    items = {}
    for line in old_lines:
        if line.strip():
            h = json.loads(line)
            items[h["id"]] = h
    for pid, (price, was, listed) in prices.items():
        h = items.setdefault(pid, {"id": pid, "listed": listed, "p": []})
        if listed and not h.get("listed"):
            h["listed"] = listed
        if not h["p"] or h["p"][-1][1:] != [price, was]:
            h["p"].append([stamp, price, was])
    return [json.dumps(items[k], separators=(",", ":")) for k in sorted(items)]


def write_history(brand_id, prices, stamp):
    f = HISTORY / f"{brand_id}.jsonl"
    old = f.read_text().splitlines() if f.exists() else []
    lines = update_history(old, prices, stamp)
    f.write_text("\n".join(lines) + "\n")
    return {h["id"]: h["p"] for h in map(json.loads, lines)}


def _hours(stamp):
    return calendar.timegm(time.strptime(stamp[:13], "%Y-%m-%dT%H")) // 3600


FULL_PRICE_HOURS = 72   # seen at full price this long before the sale: trust that price
LOWEST_AFTER_HOURS = 14 * 24


def price_check(points, price, was, now_stamp):
    """What the price history says about a discount, or None if it can't
    tell yet. points: [[stamp, price, was], ...] (was 0 = full price), oldest
    first, one entry per change. Returns [kind, rupees]:
      "x"  old price was raised: before the sale it really sold for rupees
      "r"  real discount: it sold for the old price (rupees) before the sale
      "d"  price dropped further during the sale, from rupees
      "l"  lowest price seen in 2+ weeks of tracking (rupees = price)
    """
    if not points:
        return None
    now_h = _hours(now_stamp)
    # the last full-price stretch before the current sale
    last_full = None
    for i, (st, p, w) in enumerate(points):
        if not w:
            end = _hours(points[i + 1][0]) if i + 1 < len(points) else now_h
            last_full = (p, end - _hours(st), i)
    sale = points[last_full[2] + 1:] if last_full else points
    if last_full and last_full[1] >= FULL_PRICE_HOURS and sale:
        reg = last_full[0]
        if was > reg * 1.05:
            return ["x", reg]
    # the sale price went down during this sale
    sale_prices = [p for _, p, w in sale if w]
    if len(sale_prices) >= 2 and max(sale_prices[:-1]) > price:
        return ["d", max(sale_prices[:-1])]
    if last_full and last_full[1] >= FULL_PRICE_HOURS and sale:
        return ["r", last_full[0]]
    if now_h - _hours(points[0][0]) >= LOWEST_AFTER_HOURS and price <= min(p for _, p, _ in points):
        return ["l", price]
    return None


ALL_COLS = ["id", "brand", "title", "path", "image", "price", "was", "off", "gender",
            "category", "kind", "pieces", "fabric", "colors", "sizes", "first_seen",
            "size_total", "seen_min", "check", "kid"]


def write_all(deals, brands, now):
    """One compact file with every deal, for app-wide search and filters.
    Rows are arrays in ALL_COLS order; the url is stored without the brand's
    domain and the id without the brand prefix to keep the download small."""
    domains = {b["id"]: b["domain"] for b in brands}
    rows = []
    for d in sorted(deals, key=lambda d: (-d["off"], d["price"])):
        prefix = f"https://{domains.get(d['brand'], '')}"
        path = d["url"][len(prefix):] if d["url"].startswith(prefix) else d["url"]
        rows.append([d["id"].split("-", 1)[-1], d["brand"], d["title"], path, d.get("image"),
                     d["price"], d["was"], d["off"], d["gender"][0], d["category"], d.get("kind"),
                     d.get("pieces"), d.get("fabric"), d.get("colors") or [], d.get("sizes") or [],
                     d.get("first_seen"), d.get("size_total") or 0, d.get("seen_min"), d.get("check"), d.get("kid")])
    (OUT / "all.json").write_text(json.dumps({"generated": now, "cols": ALL_COLS, "rows": rows},
                                             ensure_ascii=False, separators=(",", ":")))


def write_gallery(deals):
    """The extra photos of each deal, for the website's product page, in small
    files so opening a product downloads only one of them: g/<product id % 251>.json
    holds {product id: [photo 2, photo 3]}. all.json stays as small as before."""
    shards = [{} for _ in range(GALLERY_SHARDS)]
    for d in deals:
        pid = d["id"].split("-", 1)[-1]
        if d.get("more") and pid.isdigit():
            shards[int(pid) % GALLERY_SHARDS][pid] = d["more"][:GALLERY - 1]
    g = OUT / "g"
    g.mkdir(exist_ok=True)
    for n, s in enumerate(shards):
        (g / f"{n}.json").write_text(json.dumps(s, separators=(",", ":")))


def main():
    brands = json.loads((ROOT / "brands.json").read_text())
    OUT.mkdir(parents=True, exist_ok=True)
    prev = {}
    if (OUT / "brands.json").exists():
        prev = {b["id"]: b for b in json.loads((OUT / "brands.json").read_text())["brands"]}

    now = datetime.now(timezone.utc).isoformat(timespec="seconds")
    all_deals, summary, failures = [], [], 0
    # Read up to WORKERS brands at the same time. Each brand's own pages are
    # still fetched one by one with a pause, so no single site is hammered.
    global KID_PAGES
    KID_PAGES = True   # full rounds only (the quick sale check leaves it off)
    # brands whose websites don't allow automated reading: only a sale status
    # set by hand (manual_sales.json), never their products
    manual = json.loads((ROOT / "manual_sales.json").read_text())
    for b in brands:
        if b.get("type") != "manual" and not shop_allows(b):
            print(f"  ! {b['name']}: robots.txt doesn't allow reading its products; skipped")
            b["type"], b["blocked"] = "manual", "robots.txt"

    def run(b):
        try:
            return collect_brand(b)
        except Exception as e:  # noqa: BLE001 - reported below
            return e

    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        results = dict(zip((b["id"] for b in brands), pool.map(run, brands)))

    for b in brands:
        old = prev.get(b["id"], {})
        try:
            res = results[b["id"]]
            if isinstance(res, Exception):
                raise res
            deals, total, prices = res
        except Exception as e:  # keep the last good data for this brand
            failures += 1
            print(f"  ! {b['name']}: {e}", file=sys.stderr)
            summary.append({**old, **b, "error": str(e)[:200]} if old else {**b, "error": str(e)[:200]})
            continue
        all_deals += deals
        if HISTORY.is_dir():
            hist = write_history(b["id"], prices, now[:13])   # e.g. 2026-11-28T21 (UTC hour)
            for d in deals:
                c = price_check(hist.get(d["id"].split("-", 1)[1]), d["price"], d["was"], now[:13])
                if c:
                    d["check"] = c
        info = {
            **b,
            "products": total,
            "on_sale": len(deals),
            "max_off": max((d["off"] for d in deals), default=0),
            "checked": now,
            # when this brand's sale started (first run with deals after a run without)
            "sale_since": (old.get("sale_since") or now) if deals else None,
        }
        if b.get("type") == "manual":
            m = manual.get(b["id"]) or {}
            live = bool(m.get("live"))
            info.update(manual=True, sale_live=live, max_off=int(m.get("max_off") or 0) if live else 0,
                        sale_since=(old.get("sale_since") or now) if live else None)
        summary.append(info)
        print(f"{b['name']:22} {total:5} products  {len(deals):5} on sale  up to {info['max_off']}% off")

    deals_dir = OUT / "deals"
    deals_dir.mkdir(exist_ok=True)
    failed = {s["id"] for s in summary if s.get("error")}

    # "New today": remember when each deal was first seen. A brand seen for the
    # first time has no history, so its deals get no date (not shown as new).
    hour = int(time.time() // 3600)
    minute = int(time.time() // 60)
    for b in brands:
        f = deals_dir / f"{b['id']}.json"
        if b["id"] in failed:
            continue
        seen = None
        if f.exists():
            try:
                seen = {d["id"]: (d.get("first_seen"), d.get("seen_min"))
                        for d in json.loads(f.read_text())["deals"]}
            except (ValueError, KeyError):
                seen = None
        for d in all_deals:
            if d["brand"] == b["id"]:
                if seen is None:
                    d["first_seen"] = d["seen_min"] = None
                elif d["id"] in seen:
                    fs, sm = seen[d["id"]]
                    d["first_seen"] = fs
                    # minutes for "Just dropped"; older entries only knew the hour
                    d["seen_min"] = sm if sm is not None else (fs * 60 if fs is not None else None)
                else:
                    d["first_seen"], d["seen_min"] = hour, minute
    for b in brands:
        f = deals_dir / f"{b['id']}.json"
        if b["id"] in failed:   # keep the last good file, and use it for top.json
            if f.exists():
                all_deals += json.loads(f.read_text())["deals"]
            continue
        mine = sorted((d for d in all_deals if d["brand"] == b["id"]), key=lambda d: (-d["off"], d["price"]))
        f.write_text(json.dumps({"generated": now, "deals": mine}, ensure_ascii=False, separators=(",", ":")))

    # top deals: best discounts, at most 200 per brand so one brand can't fill the list
    per, top = {}, []
    for d in sorted(all_deals, key=lambda d: (-d["off"], d["price"])):
        if per.get(d["brand"], 0) < 200 and d["category"] in ("Ready to Wear", "Unstitched"):
            per[d["brand"]] = per.get(d["brand"], 0) + 1
            top.append(d)
        if len(top) >= 2000:
            break
    write_all(all_deals, brands, now)
    write_gallery(all_deals)
    (OUT / "top.json").write_text(json.dumps({"generated": now, "deals": top}, ensure_ascii=False, separators=(",", ":")))
    (OUT / "brands.json").write_text(json.dumps({"generated": now,
                                                 # tells phones that push alerts are live, so their own check stays quiet
                                                 "push_alerts": bool(os.environ.get("FIREBASE_SERVICE_ACCOUNT", "").strip()),
                                                 "brands": summary}, ensure_ascii=False, indent=1))
    print(f"\n{len(all_deals)} deals from {len(brands) - failures}/{len(brands)} brands -> {OUT}")
    return 1 if failures == len(brands) else 0


if __name__ == "__main__":
    sys.exit(main())
