import json, sys, urllib.request, collections
dom = sys.argv[1]
types = collections.Counter(); ex = collections.defaultdict(list); n = 0
for page in range(1, 100):
    req = urllib.request.Request(f"https://{dom}/products.json?limit=250&page={page}", headers={'User-Agent': 'Mozilla/5.0 PKDealsBot/1.0'})
    ps = json.load(urllib.request.urlopen(req, timeout=30))['products']
    if not ps: break
    n += len(ps)
    for p in ps:
        t = (p.get('product_type') or '(none)').strip(); types[t] += 1
        if len(ex[t]) < 3: ex[t].append(p['title'][:40])
print('products', n)
for t, c in types.most_common(): print(f"TYPE {c:5} | {t} | {ex[t]}")
