import json, urllib.request, re, time, collections
UA = {'User-Agent': 'Mozilla/5.0 PKDealsBot/1.0'}
def get(u): return urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=30).read().decode('utf-8', 'ignore')
p = json.loads(get("https://sadaffawadkhan.com/products/amaryllis.js"))
print('AMARYLLIS type:', p.get('type'), '| tags:', p.get('tags'), '| price', p['price'], 'compare', p.get('compare_at_price'), '| available', p.get('available'))
html = get("https://sadaffawadkhan.com/products/amaryllis")
for pat in ['385,000', '385000', '850,000', 'price on request', 'request', 'appointment', 'enquire', 'inquire', 'whatsapp', 'sold-out', 'hide']:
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
    print('DOM', dom, 'on sale', len(sale), '| types', types.most_common(5), '| tags', [t for t, _ in tags.most_common(25)])
    time.sleep(3)
