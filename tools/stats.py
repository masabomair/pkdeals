import json, urllib.request, collections
d = json.load(urllib.request.urlopen("https://masabomair.github.io/pkdeals/data/all.json", timeout=60))
c = d['cols']; ix = {k: c.index(k) for k in c}; rows = d['rows']
print("generated", d['generated'], "rows", len(rows))
clothing = [r for r in rows if r[ix['category']] in ('Ready to Wear', 'Unstitched')]
print("clothing", len(clothing), "category", dict(collections.Counter(r[ix['category']] for r in rows)))
kind = collections.Counter(r[ix['kind']] for r in clothing)
print("KIND", dict(kind))
print("no kind (None/Other):", kind[None] + kind['Other'])
print("no fabric:", sum(1 for r in clothing if not r[ix['fabric']]))
print("no colour:", sum(1 for r in clothing if not r[ix['colors']]))
print("no pieces:", sum(1 for r in clothing if r[ix['pieces']] is None))
per = collections.Counter(r[ix['brand']] for r in clothing if r[ix['kind']] in (None, 'Other'))
print("BRANDS no kind:", per.most_common(15))
import random; random.seed(1)
sample = random.sample([r for r in clothing if r[ix['kind']] in (None, 'Other')], 25)
for r in sample: print("  ?", r[ix['brand']], '|', r[ix['title']][:60], '|', r[ix['kind']])
