import json, urllib.request, random
B = "https://masabomair.github.io/pkdeals/data"
d = json.load(urllib.request.urlopen(B + "/all.json", timeout=60))
c = d["cols"]; ix = {k: c.index(k) for k in c}
brands = {b["id"]: b for b in json.load(urllib.request.urlopen(B + "/brands.json"))["brands"]}
print("DATA", d["generated"])
for n in (0, 5, 77):
    try:
        g = json.load(urllib.request.urlopen(f"{B}/g/{n}.json", timeout=20)); print("GAL shard", n, "products", len(g), list(g.items())[:1])
    except Exception as e: print("GAL shard", n, "missing", e)
seen = set(); rows = d["rows"]; random.seed(1)
for r in random.sample(rows, 400):
    b = r[ix["brand"]]
    if b in seen or len(seen) >= 12: continue
    seen.add(b)
    url = f"https://{brands[b]['domain']}{r[ix['path']]}.js"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (Linux; Android 14) Dart/3.5 (dart:io)", "Accept": "application/json"})
        j = json.load(urllib.request.urlopen(req, timeout=15))
        print("JS", b, "images:", len(j.get("images") or []), "| type:", type((j.get("images") or [None])[0]).__name__)
    except Exception as e:
        print("JS", b, "FAILED", str(e)[:80])
