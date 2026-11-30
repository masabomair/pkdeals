import json, urllib.request, re, time, sys
sys.path.insert(0, 'collector')
import robots
UA = 'Mozilla/5.0 (Linux; Android 13) PKDealsBot/1.0'
req = urllib.request.Request("https://www.sanaullastore.com/products.json?limit=250&page=1", headers={'User-Agent': UA})
ps = [p for p in json.load(urllib.request.urlopen(req, timeout=30))['products'] if 'kids_clothing' in p.get('tags', [])][:3]
r = robots.rules_for('www.sanaullastore.com', UA)
for p in ps:
    path = f"/products/{p['handle']}"
    print('ALLOWED', robots.allowed(r, path), path)
    html = urllib.request.urlopen(urllib.request.Request('https://www.sanaullastore.com' + path, headers={'User-Agent': UA}), timeout=30).read().decode('utf-8', 'ignore')
    text = re.sub(r'<[^>]+>', ' ', html); text = re.sub(r'\s+', ' ', text)
    m = re.search(r'Gender\s*:?\s*(Girls?|Boys?|Unisex|Kids)', text, re.I)
    print('PAGE', p['title'][:50], '| gender field:', m.group(0) if m else None, '| size KB', len(html) // 1024)
    time.sleep(3)
