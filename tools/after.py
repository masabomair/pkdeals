import json, urllib.request, collections, re
d = json.load(urllib.request.urlopen("https://masabomair.github.io/pkdeals/data/all.json", timeout=60))
c = d['cols']; ix = {k: c.index(k) for k in c}; rows = d['rows']
print("generated", d['generated'])
cl = [r for r in rows if r[ix['category']] in ('Ready to Wear', 'Unstitched')]
kind = collections.Counter(r[ix['kind']] for r in cl)
print("CLOTHING", len(cl), "| untyped", kind[None] + kind['Other'], "| KIND", dict(kind))
WOMEN = re.compile(r"\b(women|womens|woman|ladies|lady|kurti|kurtis|frock|dupatta|lehenga|saree|abaya|blouse|maxi|skirt|gown|bridal|peplum)\b", re.I)
MEN = re.compile(r"\b(men|mens|man|gents|sherwani|waist ?coat|kurta shalwar|kameez shalwar|polo|boxers?)\b", re.I)
KIDS = re.compile(r"\b(kids?|boys?|girls?|infants?|baby(?!\s*(pink|blue))|toddler|junior)\b", re.I)
G = {'W': 'Women', 'M': 'Men', 'K': 'Kids'}
bad = collections.Counter()
for r in cl:
    t = r[ix['title']]; g = G.get(r[ix['gender']])
    if g == 'Men' and WOMEN.search(t) and not MEN.search(t): bad['Men but women'] += 1
    if g == 'Women' and MEN.search(t) and not WOMEN.search(t) and not KIDS.search(t): bad['Women but men'] += 1
print("MISGENDERED", sum(bad.values()), dict(bad))
for t in ['slides', 'pocket square', 'under eye gel']:
    print("NONCLOTHING", t, sum(1 for r in cl if t in r[ix['title']].lower()))
kids = [r for r in cl if r[ix['gender']] == 'K']
print("KIDS", len(kids), dict(collections.Counter(r[ix['kid']] for r in kids)))
