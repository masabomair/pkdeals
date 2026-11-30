import json, urllib.request, time
out = []
for page in range(1, 6):
    req = urllib.request.Request(f"https://www.sanaullastore.com/collections.json?limit=250&page={page}", headers={'User-Agent': 'Mozilla/5.0 PKDealsBot/1.0'})
    cs = json.load(urllib.request.urlopen(req, timeout=30))['collections']
    if not cs: break
    out += cs; time.sleep(2)
print('COLLECTIONS', len(out))
for c in out:
    h = c['handle']
    if any(k in h for k in ('girl', 'boy', 'kid', 'junior', 'infant', 'baby')):
        print('C', c.get('products_count'), h, '|', c['title'])
