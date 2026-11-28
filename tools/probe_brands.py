import json, sys, urllib.request, concurrent.futures as cf
cands = {
 'Ethnic':['www.ethnc.com'],'Agha Noor':['aghanoorofficial.com','www.aghanoor.com'],
 'Elan':['www.elan.pk'],'Faiza Saqlain':['faizasaqlain.pk','www.faizasaqlain.com'],
 'Sobia Nazir':['www.sobianazir.net'],'Bareeze':['bareeze.com','www.bareeze.com'],
 'Kayseria':['www.kayseria.com'],'Warda':['wardadesigner.com','www.warda.com.pk'],
 'Khas':['www.khasstores.com'],'Ideas':['www.gulahmedshop.com'],
 'Uniworth':['www.uniworthshop.com'],'Cambridge':['thecambridgeshop.com','www.thecambridgeshop.com'],
 'Leisure Club':['leisureclub.pk','www.leisureclub.pk'],'Jazmin':['jazmin.pk','www.jazmin.pk'],
 'Charizma':['www.charizma.pk','charizma.pk'],'Ramsha':['ramsha.pk'],'Iznik':['iznikfashions.com'],
 'Nureh':['nureh.pk','www.nureh.pk'],'Rang Rasiya':['www.rangrasiya.com.pk','rangrasiya.com.pk'],
 'Al Zohaib':['www.alzohaib.com'],'Lakhany':['lakhanyonline.com','www.lsmlakhany.com'],
 'Amir Adnan':['amiradnan.com','www.amiradnan.com'],'Hopscotch':['hopscotch.pk','www.hopscotch.pk'],
 'Ammara Khan':['www.ammarakhan.com'],'Maryum N Maria':['maryumnmaria.com'],
 'Gulaal':['gulaal.pk'],'Mushq':['www.mushq.pk'],'Zaha':['zaha.pk'],
 'Nishat Kids':[],'Sapphire Kids':[],'Bin Saeed':['binsaeedfabric.com'],
 'Riwaj':['riwajonline.com'],'Rang Ja':['rangja.com'],'Furor':['furorjeans.com'],
 'Pepperland':['pepperland.pk'],'Polo Republica':[],'Cougar':['cougar.com.pk','www.cougar.com.pk'],
 'Republic Womenswear':['republicwomenswear.com'],'Sadaf Fawad Khan':['sadaffawadkhan.com'],
 'Mahgul':['mahgul.com'],'Image':['imageclothing.com','www.imagewear.pk'],
 'Aghanoor':[],'Gul Ahmed':[],'Chinyere':['chinyere.pk'],'Kross Kulture':['krosskulture.com'],
 'Daraz':[],'One Degree':['onedegree.pk'],'Johnny & Jugnu':['www.johnnyandjugnu.com'],
 'Gul Warin':[],'Senorita':['senorita.pk'],'Insignia':['insignia.com.pk'],'Stylo':['stylo.pk'],
 'Borjan':['www.borjan.com.pk'],'Ndure':['ndure.com'],'Hush Puppies':[],'Bata':['www.bata.com.pk'],
 'Nakoosh':['nakoosh.pk'],'Aik Atelier':['aikatelier.com'],'Zainab Chottani':['zainabchottani.com'],
 'Mina Hasan':['minahasan.com'],'Sania Maskatiya':['www.saniamaskatiya.com'],
 'Tena Durrani':['tenadurrani.com'],'Rozina Munib':[],'Kanwal Malik':['kanwalmalik.com'],
 'Crimson':['crimsonclothing.pk'],'Panache':['panache.pk'],'Sheep':['sheep.pk'],'Ego':[],
 'Breakout':[],'Zubaida':[],'Nausheen Wamiq':[],'Almirah':['almirah.com.pk','www.almirah.com.pk'],
 'Zahra Ahmad':['zahraahmad.com'],'Ittehad':['ittehadtextiles.com'],'Nisa':['nisahijab.com'],
 'Asim Jofa':[],'Tawakkal':['tawakkalfabrics.pk'],'Sahar':['saharclothing.com','sahar.pk'],
 'Shiza Hassan':['shizahassan.com'],'Gul Mohar':[],'Rajbari':['rajbari.pk'],
 'Garnet':['garnetstore.com.pk'],'Jeem':['jeem.pk','www.jeem.pk'],'Ayesha Somaya':['ayeshasomaya.com'],
 'Elegance':[],'Thredz':['thredz.pk','www.thredz.com.pk'],'ChenOne':['www.chenone.com'],
 'Ammar':[],'Mantra':['mantra.com.pk'],'Kurta Club':[],'Nishat Men':[],'Firdous':['firdouscloth.com'],
}
def probe(dom):
    try:
        req=urllib.request.Request(f'https://{dom}/products.json?limit=250',headers={'User-Agent':'Mozilla/5.0','Accept':'application/json'})
        with urllib.request.urlopen(req,timeout=20) as r:
            final=r.geturl(); j=json.load(r)
        ps=j.get('products',[])
        sale=sum(1 for p in ps if any(v.get('available') and v.get('compare_at_price') and float(v['compare_at_price'])>float(v['price']) for v in p['variants']))
        prices=[float(v['price']) for p in ps for v in p['variants']][:50]
        med=sorted(prices)[len(prices)//2] if prices else 0
        cur='?'
        try:
            req=urllib.request.Request(f'https://{dom}/cart.js',headers={'User-Agent':'Mozilla/5.0'})
            with urllib.request.urlopen(req,timeout=15) as r: cur=json.load(r).get('currency','?')
        except Exception: pass
        return dom, len(ps), sale, med, final.split('/')[2]+' '+cur
    except Exception as e:
        return dom, None, str(e)[:50], 0, ''
for k,v in cands.items():
    base=k.lower().replace(' ','').replace('&','and').replace('.','')
    for g in [base+'.pk','www.'+base+'.pk',base+'.com','www.'+base+'.com',base+'.com.pk','www.'+base+'.com.pk','pk.'+base+'.com']:
        if g not in v: v.append(g)
doms=[d for v in cands.values() for d in v]
with cf.ThreadPoolExecutor(16) as ex:
    res={r[0]:r for r in ex.map(probe,doms)}
for name,ds in cands.items():
    for d in ds:
        r=res[d]
        if r[1] is not None: print(f'OK   {name:22} {d:28} products={r[1]:3} sale_on_p1={r[2]:3} median_price={r[3]:.0f} host={r[4]}')
for name,ds in cands.items():
    if not any(res[d][1] for d in ds): print('NONE', name)
