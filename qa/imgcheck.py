import json, urllib.request, urllib.error
B = "https://masabomair.github.io/pkdeals/data"
d = json.load(urllib.request.urlopen(B + "/all.json", timeout=60))
brands = {b["id"]: b for b in json.load(urllib.request.urlopen(B + "/brands.json", timeout=60))["brands"]} if isinstance(json.load(urllib.request.urlopen(B + "/brands.json", timeout=60)), dict) else {b["id"]: b for b in json.load(urllib.request.urlopen(B + "/brands.json", timeout=60))}
cols = d["cols"] if "cols" in d else d.get("columns")
print("COLS", cols)
iB, iP = cols.index("brand"), cols.index("path")
seen = {}
for r in d["rows"]:
    seen.setdefault(r[iB], r)
for brand, r in sorted(seen.items()):
    path = r[iP]
    dom = brands.get(brand, {}).get("domain", "")
    url = path if path.startswith("http") else f"https://{dom}{path}"
    js = url.split("?")[0] + ".js?"
    for ua in ("Dart/3.9 (dart:io)", "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/131 Mobile Safari/537.36"):
        try:
            req = urllib.request.Request(js, headers={"Accept": "application/json", "User-Agent": ua})
            resp = urllib.request.urlopen(req, timeout=15); raw = resp.read()
            j = json.loads(raw); imgs = [i for i in j.get("images", []) if isinstance(i, str)]
            out = f"200 imgs={len(imgs)}"
        except urllib.error.HTTPError as e: out = f"HTTP {e.code}"
        except Exception as e: out = f"ERR {type(e).__name__}: {str(e)[:60]}"
        print("LIVE", brand, ua[:4], out, js[:90])
