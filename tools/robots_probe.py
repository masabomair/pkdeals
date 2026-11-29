import json, sys, urllib.request
sys.path.insert(0, 'collector')
import robots
UA = "Mozilla/5.0 (Linux; Android 13) PKDealsBot/1.0"
brands = json.load(open('collector/brands.json'))
print("== current brands")
for b in brands:
    if b.get("type") == "sfcc":
        path = f"/on/demandware.store/Sites-{b['site']}/default/Search-UpdateGrid?cgid={b['cgid']}&start=0&sz=48"
    else:
        coll = f"/collections/{b['collection']}" if b.get("collection") else ""
        path = f"{coll}/products.json?limit=250&page=1"
    r = robots.rules_for(b["domain"], UA)
    feed = robots.allowed(r, path); js = robots.allowed(r, "/products/some-item.js")
    print(f"{'OK ' if feed and js else 'NO '} {b['id']:16} feed={feed} live={js}")
print("== candidates")
cands = ["pk.ethnc.com","www.ethnc.com","ethnic.pk","www.aghanoor.com","aghanoorofficial.com","www.bareeze.com","bareeze.com",
         "www.hopscotch.pk","hopscotch.pk","rangja.com","www.rangja.com","www.royaltag.com","royaltag.com.pk","www.royaltag.com.pk",
         "forecast.com.pk","www.forecast.com.pk","alnasser.pk","www.alnasser.pk","beone.com.pk","www.beone.com.pk","hangten.com.pk","www.hangten.com.pk",
         "www.chenone.com","pk.khaadi.com"]
for d in cands:
    try:
        req = urllib.request.Request(f"https://{d}/products.json?limit=5", headers={"User-Agent": UA, "Accept": "application/json"})
        with urllib.request.urlopen(req, timeout=20) as resp:
            host = resp.geturl().split('/')[2]; j = json.load(resp); n = len(j.get('products', []))
        cur = '?'
        try:
            with urllib.request.urlopen(urllib.request.Request(f"https://{d}/cart.js", headers={"User-Agent": UA}), timeout=15) as c:
                cur = json.load(c).get('currency', '?')
        except Exception: pass
        r = robots.rules_for(d, UA)
        print(f"{d:24} shopify host={host} products={n} {cur} feed_allowed={robots.allowed(r, '/products.json?limit=250&page=1')}")
    except Exception as e:
        print(f"{d:24} no: {str(e)[:70]}")
