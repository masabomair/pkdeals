import json
d = json.load(open('docs/data/brands.json'))
for b in d['brands']:
    if b.get('manual') or b.get('error') or b.get('blocked') or b['id'] in ('ethnic','aghanoor','royaltag','hangten','sapphire','khaadi','bareeze'):
        print(b['id'], {k: b.get(k) for k in ('on_sale','max_off','manual','sale_live','blocked','error')})
a = json.load(open('docs/data/all.json'))
print('total deals', len(a['rows']), 'brands', len(d['brands']))
