import json, os
d = json.load(open('docs/data/brands.json'))
bad = [b for b in d['brands'] if b.get('error') or b.get('blocked')]
for b in d['brands']:
    if b.get('manual') or b.get('error') or b.get('blocked'):
        print('  ', b['id'], {k: b.get(k) for k in ('on_sale','max_off','manual','sale_live','blocked','error')})
a = json.load(open('docs/data/all.json'))
print('brands', len(d['brands']), 'with sale', sum(1 for b in d['brands'] if b.get('on_sale')), 'deals', len(a['rows']),
      'all.json MB', round(os.path.getsize('docs/data/all.json')/1e6, 1), 'problems', len(bad))
