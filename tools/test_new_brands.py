import json, sys, collections, time
sys.path.insert(0, 'collector')
import collect
NEW = sys.argv[1].split(',')
brands = json.load(open('collector/brands.json'))
brands = brands if isinstance(brands, list) else brands['brands']
for b in [x for x in brands if x['id'] in NEW]:
    t = time.time()
    try:
        deals, total, _ = collect.collect_brand(b)
    except Exception as e:
        print(f"## {b['name']}: ERROR {e}"); continue
    cat = collections.Counter((d['category'], d['gender']) for d in deals)
    print(f"## {b['name']} ({b['domain']}): {total} products, {len(deals)} deals, {time.time()-t:.0f}s")
    print('   ', dict(cat.most_common(8)))
    ex = collections.defaultdict(list)
    for d in deals:
        if len(ex[d['category']]) < 3: ex[d['category']].append(f"{d['title'][:45]} [{d['gender']}, Rs {d['price']}/{d['was']}]")
    for c, xs in ex.items(): print(f'    {c}: ' + ' | '.join(xs))
