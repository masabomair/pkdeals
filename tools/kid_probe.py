import json, sys, collections, concurrent.futures as cf
sys.path.insert(0, 'collector')
import collect
brands = json.load(open('collector/brands.json'))
brands = [b for b in brands if b.get('type') != 'manual']
def run(b):
    try:
        deals, _, _ = collect.collect_brand(b)
    except Exception as e:
        return b['id'], None, str(e)[:60]
    return b['id'], [d for d in deals if d['gender'] == 'Kids'], None
raw = {}
orig = collect.to_deal
def spy(brand, p):
    d = orig(brand, p)
    if d and d['gender'] == 'Kids' and d['kid'] is None:
        raw.setdefault(brand['id'], []).append((p.get('title','')[:45], p.get('product_type',''), [t for t in (p.get('tags') or [])][:8]))
    return d
collect.to_deal = spy
with cf.ThreadPoolExecutor(8) as ex:
    res = list(ex.map(run, brands))
tot = collections.Counter()
for bid, kids, err in res:
    if err: print("ERR", bid, err)
    if not kids: continue
    c = collections.Counter(d['kid'] for d in kids); tot.update(c)
    print(f"BRAND {bid:16} kids={len(kids):5} boys={c['B']:5} girls={c['G']:5} unclear={c[None]:5}")
    for t in raw.get(bid, [])[:4]: print("   ?", t)
print("TOTAL", dict(tot))
