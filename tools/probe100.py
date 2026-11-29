import json, sys, urllib.request, concurrent.futures as cf
sys.path.insert(0, 'collector')
import robots
UA = "Mozilla/5.0 (Linux; Android 13) PKDealsBot/1.0"
C = {
 "Ala Rasi":["alarasi.pk","www.alarasi.pk"], "Cerese":["www.ceresestore.com","ceresestore.com"], "Change":["www.changeclothings.com.pk","changeclothings.com.pk"],
 "Charizma":["www.houseofcharizma.com","houseofcharizma.com","charizma.pk"], "Deepak Perwani":["www.deepakperwani.com","deepakperwani.com"],
 "EBH":["ebhfashion.com"], "Faraz Manan":["www.farazmanan.com","farazmanan.com","pk.farazmanan.com"], "Flossie":["www.flossieclothing.com.pk","flossieclothing.com.pk"],
 "Image":["image.net.pk","www.image.net.pk"], "Ittehad":["www.ittehadtextiles.com","ittehadtextiles.com"], "Kapray":["www.kaprayonline.com","kaprayonline.com","kapray.com.pk"],
 "Lajwanti":["lajwanti.com.pk"], "Leisure Club":["www.leisureclub.pk","leisureclub.pk"], "Lexception":["www.lexception.pk","lexception.pk"],
 "LSM Lakhany":["lakhanyonline.com"], "Misha Lakhani":["www.mishalakhani.com","mishalakhani.com"], "Nayna":["www.naynaonline.com","naynaonline.com"],
 "Needle Impressions":["needleimpressions.com.pk","www.needleimpressions.com.pk"], "Nida Azwer":["www.nidaazwer.com","nidaazwer.com"],
 "Nomi Ansari":["www.nomiansari.com.pk","nomiansari.com.pk"], "Oaks":["www.oaks.pk","oaks.pk"], "BeOne":["www.beoneshopone.com","beoneshopone.com"],
 "Popular Style":["popularstyle.com.pk"], "Portia":["portia.pk","www.portia.pk"], "Rang Ja":["myrangja.com","www.myrangja.com"],
 "Rangoli":["www.rangolifabric.com","rangolifabric.com"], "Rangreza":["rang-reza.com","www.rang-reza.com"], "Royal Fashion":["royalfashion.pk"],
 "Samsara":["samsaracouturehouse.com"], "Sanaulla":["www.sanaullastore.com","sanaullastore.com"], "Shaposh":["shaposh.pk","www.shaposh.pk"],
 "Shamrafs":["www.shamrafs.com","shamrafs.com"], "Shariq":["shariqtex.com","www.shariqtex.com"], "Sheep":["sheepofficial.com","www.sheepofficial.com"],
 "Suffuse":["suffuse.pk","www.suffuse.pk"], "Tarzz":["www.tarzz.com.pk","tarzz.com.pk"], "Tena Durrani":["tenadurrani.com"],
 "Threads and Motifs":["www.threadsandmotifs.com","threadsandmotifs.com"], "Thredz":["www.thredzonline.com","thredzonline.com"],
 "Warda":["www.warda.com.pk","warda.com.pk","wardadesigner.com"], "Hopscotch":["www.hopscotch.pk","hopscotch.pk","hopscotch.com.pk"],
 "ChenOne":["chenone.com"], "Bin Saeed":["binsaeedfabric.com","binsaeed.pk"], "Lulusar":["lulusar.com","www.lulusar.com"],
 "Brumano":["brumano.com","www.brumano.com"], "Mohsin Naveed Ranjha":["mohsinnaveedranjha.com","www.mohsinnaveedranjha.com"],
 "Emaan Adeel":["emaanadeel.com","www.emaanadeel.com"], "Farah Talib Aziz":["farahtalibaziz.com"], "Rouche":["rouche.com.pk","www.rouche.com.pk"],
 "Asifa & Nabeel":["asifaandnabeel.com","asifanabeel.com"], "Tawakkal":["tawakkalfabrics.com","tawakkalfabrics.pk"], "Gul Warin":["gulwarin.com"],
 "Humdum":["humdum.pk","humdum.com.pk"], "Johra":["johra.pk","www.johra.pk"], "Daaman":["daaman.pk"], "Salitex":["salitex.com.pk","www.salitex.com.pk"],
 "Baby Planet":["babyplanet.pk","www.babyplanet.pk"], "Little Lords":["littlelords.pk"], "Mahnur":["mahnur.pk","mahnurofficial.com"],
 "Zaib un Nisa":["zaibunnisa.pk"], "Jahanara":["jahanara.pk"], "The Pink Tree Company":["thepinktreecompany.com"], "Saira Shakira":["sairashakira.com"],
 "Erum Khan":["erumkhan.com"], "Riaz Arts":["riazarts.com"], "Pakeeza":["pakeeza.com.pk"], "Sahar":["saharpret.com"], "Ayzel":["ayzelbyafrozeh.com"],
 "Maryam Hussain":["maryamhussain.com"], "Rizwan Beyg":["rizwanbeyg.com"], "Turk":["turkofficial.pk","turk.com.pk"], "Taana Baana":["taanabaana.com"],
 "Sanaya":["sanaya.pk"], "Mina Hasan":["minahasan.com"], "Kanwal Malik":["kanwalmalik.com"], "Senorita":["senorita.pk"], "Garnet":["garnet.com.pk"],
}
def one(name, dom):
    try:
        req = urllib.request.Request(f"https://{dom}/products.json?limit=250", headers={"User-Agent": UA, "Accept": "application/json", "Accept-Encoding": "identity"})
        with urllib.request.urlopen(req, timeout=20) as r:
            host = r.geturl().split('/')[2]; ps = json.load(r).get('products', [])
        sale = sum(1 for p in ps if any(v.get('available') and v.get('compare_at_price') and float(v['compare_at_price']) > float(v['price']) for v in p['variants']))
        cur = '?'
        try:
            with urllib.request.urlopen(urllib.request.Request(f"https://{dom}/cart.js", headers={"User-Agent": UA}), timeout=15) as c:
                cur = json.load(c).get('currency', '?')
        except Exception: pass
        ok = robots.allowed(robots.rules_for(dom, UA), "/products.json?limit=250&page=1")
        types = {}
        for p in ps: types[p.get('product_type') or '-'] = types.get(p.get('product_type') or '-', 0) + 1
        top = sorted(types.items(), key=lambda x: -x[1])[:4]
        return name, dom, f"OK host={host} p1={len(ps)} sale={sale} {cur} robots={ok} types={top}"
    except Exception as e:
        return name, dom, f"no ({str(e)[:50]})"
jobs = [(n, d) for n, ds in C.items() for d in ds]
with cf.ThreadPoolExecutor(12) as ex:
    res = list(ex.map(lambda a: one(*a), jobs))
best = {}
for n, d, r in res:
    if r.startswith("OK") and n not in best: best[n] = (d, r)
for n in C:
    print(f"{n:22} " + (f"{best[n][0]:28} {best[n][1]}" if n in best else "-- none"))
