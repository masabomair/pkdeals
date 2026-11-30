import json, urllib.request, time, re
out = []
for page in range(1, 6):
    req = urllib.request.Request(f"https://www.sanaullastore.com/collections.json?limit=250&page={page}", headers={'User-Agent': 'Mozilla/5.0 PKDealsBot/1.0'})
    cs = json.load(urllib.request.urlopen(req, timeout=30))['collections']
    if not cs: break
    out += cs; time.sleep(2)
for word in ('girl', 'boy'):
    hits = [c for c in out if re.search(word, c['handle']) and not re.search('girl' if word == 'boy' else 'boy', c['handle'])]
    hits.sort(key=lambda c: -(c.get('products_count') or 0))
    for c in hits[:8]: print('C', word, c.get('products_count'), c['handle'], '|', c['title'])
