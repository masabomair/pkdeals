import json, urllib.request, collections
B = "https://masabomair.github.io/pkdeals/data"
sizes = []
for n in range(128):
    try:
        raw = urllib.request.urlopen(f"{B}/g/{n}.json", timeout=20).read(); sizes.append((n, len(json.loads(raw)), len(raw)))
    except Exception as e: sizes.append((n, -1, 0))
tot = sum(s[1] for s in sizes if s[1] > 0)
print("GALTOTAL", tot, "files", len(sizes))
print("GALBIG", sorted(sizes, key=lambda s: -s[2])[:6])
print("GALEMPTY", sum(1 for s in sizes if s[1] == 0))
d = json.load(urllib.request.urlopen(B + "/all.json", timeout=60))
ids = [int(r[0]) for r in d["rows"] if str(r[0]).isdigit()]
for m in (128, 127, 251):
    c = collections.Counter(i % m for i in ids); print("MOD", m, "max", max(c.values()), "min", min(c.values()), "buckets", len(c))
