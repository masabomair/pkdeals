import json, urllib.request, re, time, collections
UA = {'User-Agent': 'Mozilla/5.0 PKDealsBot/1.0'}
def get(u): return urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=30).read().decode('utf-8', 'ignore')
found = None
for page in range(1, 6):
    ps = json.loads(get(f"https://sadaffawadkhan.com/products.json?limit=250&page={page}"))['products']
    if not ps: break
    for x in ps:
        if x['title'].strip().lower() == 'amaryllis': found = x
    if found: break
    time.sleep(2)
p = found
print('AMARYLLIS handle', p['handle'], '| type:', p.get('product_type'), '| tags:', p.get('tags'), '| variants', [(v['title'], v['price'], v.get('compare_at_price'), v.get('available')) for v in p['variants']][:4])
html = get(f"https://sadaffawadkhan.com/products/{p['handle']}")
for pat in ['385,000', '385000', '850,000', 'price on request', 'on request', 'appointment', 'enquire', 'inquire', 'book', 'whatsapp']:
    print('PAGE has', repr(pat), pat.lower() in html.lower())
time.sleep(2)
for dom in ['sadaffawadkhan.com', 'kanwalmalik.com', 'pk.zainabchottani.com', 'pk.saniamaskatiya.com', 'minahasan.com', 'shizahassan.com', 'www.ammarakhan.com', 'jeem.pk', 'republicwomenswear.com', 'faizasaqlain.pk']:
    try:
        ps = json.loads(get(f"https://{dom}/products.json?limit=250"))['products']
    except Exception as e:
        print('DOM', dom, 'ERR', e); continue
    sale = [x for x in ps if any(v.get('available') and v.get('compare_at_price') and float(v['compare_at_price']) > float(v['price']) for v in x['variants'])]
    tags = collections.Counter(t.lower() for x in sale for t in x.get('tags', []))
    types = collections.Counter((x.get('product_type') or '-') for x in sale)
    print('DOM', dom, 'on sale', len(sale), '| types', types.most_common(4), '| tags', [t for t, _ in tags.most_common(20)])
    time.sleep(3)
