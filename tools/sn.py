import json, urllib.request, re, time, collections
seen = 0; stats = collections.Counter(); shown = 0
for page in range(1, 9):
    req = urllib.request.Request(f"https://www.sanaullastore.com/products.json?limit=250&page={page}", headers={'User-Agent': 'Mozilla/5.0 PKDealsBot/1.0'})
    ps = json.load(urllib.request.urlopen(req, timeout=30))['products']
    if not ps: break
    for p in ps:
        tags = [t.lower() for t in p.get('tags') or []]
        if not any('kid' in t for t in tags) and 'kids' not in p['title'].lower(): continue
        seen += 1
        body = re.sub(r'<[^>]+>', ' ', p.get('body_html') or '')
        g = re.search(r'(?i)gender\s*:?\s*(\w+)', body)
        stats['gender in description: ' + (g.group(1).lower() if g else 'none')] += 1
        if shown < 6:
            shown += 1
            print('ITEM', p['title'][:55], '| type:', p.get('product_type'), '| tags:', p.get('tags')[:10], '| body:', body.strip()[:160].replace('\n', ' '))
    time.sleep(2)
print('KIDS SEEN', seen, dict(stats))
