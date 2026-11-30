import json, urllib.request, collections, re, random
d = json.load(urllib.request.urlopen("https://masabomair.github.io/pkdeals/data/all.json", timeout=60))
c = d['cols']; ix = {k: c.index(k) for k in c}; rows = d['rows']
WOMEN = re.compile(r"\b(women|womens|woman|ladies|lady|kurti|kurtis|frock|dupatta|lehenga|saree|abaya|blouse|maxi|skirt|gown|bridal|peplum)\b", re.I)
MEN = re.compile(r"\b(men|mens|man|gents|sherwani|waist ?coat|kurta shalwar|kameez shalwar|polo|boxers?)\b", re.I)
KIDS = re.compile(r"\b(kids?|boys?|girls?|infants?|baby(?!\s*(pink|blue))|toddler|junior)\b", re.I)
GIRL = re.compile(r"\b(girls?|frock|dupatta|kurti|lehenga|skirt|tights)\b", re.I)
BOY = re.compile(r"\b(boys?|waist ?coat|sherwani)\b", re.I)
clothing = [r for r in rows if r[ix['category']] in ('Ready to Wear', 'Unstitched')]
G = {'W': 'Women', 'M': 'Men', 'K': 'Kids'}
issues = collections.defaultdict(list)
for r in clothing:
    t = r[ix['title']]; g = G.get(r[ix['gender']]); kid = r[ix['kid']] if 'kid' in ix else None
    if g == 'Men' and WOMEN.search(t) and not MEN.search(t): issues['labelled Men, name says women'].append(r)
    if g == 'Women' and MEN.search(t) and not WOMEN.search(t) and not KIDS.search(t): issues['labelled Women, name says men'].append(r)
    if g in ('Women', 'Men') and KIDS.search(t): issues[f'labelled {g}, name says kids'].append(r)
    if g == 'Kids' and kid == 'B' and GIRL.search(t) and not BOY.search(t): issues['labelled Boys, name says girls'].append(r)
    if g == 'Kids' and kid == 'G' and BOY.search(t) and not GIRL.search(t): issues['labelled Girls, name says boys'].append(r)
print("clothing", len(clothing))
tot = set()
for k, v in sorted(issues.items(), key=lambda x: -len(x[1])):
    tot.update(id(x) for x in v)
    br = collections.Counter(x[ix['brand']] for x in v).most_common(5)
    print(f"ISSUE {len(v):5} | {k} | {br}")
    random.seed(1)
    for x in random.sample(v, min(5, len(v))): print("      ", x[ix['brand']], '|', x[ix['title']][:70])
print("TOTAL suspicious", len(tot))
