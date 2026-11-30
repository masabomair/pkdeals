import 'data.dart';

/// The Sale Mela assistant: understands everyday shopping requests in
/// English and Roman Urdu ("lawn 3 piece under 3000 for my sister",
/// "bachon ke kurte", "is khaadi on sale?") and turns them into filters over
/// the deals already on the phone. No AI service, no cost, works offline.

enum AskIntent { search, brandStatus, greet, thanks, help }

class Understood {
  final AskIntent intent;
  final Filters filters;

  /// What was understood, as short labels for the reply ("Women", "Lawn").
  final List<String> labels;

  /// Words not understood that might be product words ("peshwas").
  final List<String> extra;

  /// For [AskIntent.brandStatus].
  final List<Brand> brands;

  Understood(this.intent, this.filters, this.labels, this.extra, this.brands);
}

// ---------------------------------------------------------------- vocabulary

const _women = {
  'women',
  'woman',
  'womens',
  'ladies',
  'lady',
  'female',
  'wife',
  'sister',
  'mother',
  'mom',
  'mum',
  'ammi',
  'amma',
  'behan',
  'aurat',
  'aurton',
  'khawateen',
  'bride',
  'bhabhi',
  'begum',
  'her',
  'she',
};
const _men = {
  'men',
  'man',
  'mens',
  'gents',
  'gent',
  'male',
  'husband',
  'brother',
  'father',
  'dad',
  'abbu',
  'abba',
  'bhai',
  'mard',
  'mardon',
  'shohar',
  'groom',
  'him',
  'he',
  'boyfriend',
};
const _kids = {
  'kid',
  'kids',
  'child',
  'children',
  'son',
  'daughter',
  'boy',
  'boys',
  'baby',
  'babies',
  'toddler',
  'infant',
  'bacha',
  'bachay',
  'bachon',
  'bachey',
  'bache',
  'beta',
  'beti',
  'newborn',
  'junior',
  'juniors',
};
const _ageWords = {'year', 'years', 'yr', 'yrs', 'old', 'little', 'small'};
const _girlWords = {
  'daughter',
  'daughters',
  'beti',
  'betiyan',
  'betiyon',
  'bachi',
  'bachiyan',
  'bachiyon',
  'niece',
  'granddaughter',
};
const _boyWords = {
  'son',
  'sons',
  'beta',
  'betay',
  'boy',
  'boys',
  'nephew',
  'grandson',
};

const _unstitched = {'unstitched', 'unstiched', 'unstitch', 'fabric', 'kapra'};
const _stitched = {
  'pret',
  'stitched',
  'readymade',
  'ready-made',
  'rtw',
  'silay',
  'sila',
};

/// Garments asked for by name, matched in the title ("kurta" also finds
/// "kurtas"; kurti stays separate).
const _named = <String, String>{
  'kurta': 'kurta',
  'kurtas': 'kurta',
  'kurtay': 'kurta',
  'kurte': 'kurta',
  'kurti': 'kurti',
  'kurtis': 'kurti',
};

const _kinds = <String, String>{
  'kurta': 'Shirts & Tops',
  'kurtas': 'Shirts & Tops',
  'kurti': 'Shirts & Tops',
  'kurtis': 'Shirts & Tops',
  'kurtay': 'Shirts & Tops',
  'kurte': 'Shirts & Tops',
  'shirt': 'Shirts & Tops',
  'shirts': 'Shirts & Tops',
  'top': 'Shirts & Tops',
  'tops': 'Shirts & Tops',
  'tee': 'Shirts & Tops',
  'tees': 'Shirts & Tops',
  'tshirt': 'Shirts & Tops',
  'tshirts': 'Shirts & Tops',
  'kameez': 'Shirts & Tops',
  'blouse': 'Shirts & Tops',
  'tunic': 'Shirts & Tops',
  'polo': 'Shirts & Tops',
  'trouser': 'Bottoms',
  'trousers': 'Bottoms',
  'pant': 'Bottoms',
  'pants': 'Bottoms',
  'jeans': 'Bottoms',
  'shalwar': 'Bottoms',
  'salwar': 'Bottoms',
  'culotte': 'Bottoms',
  'culottes': 'Bottoms',
  'pajama': 'Bottoms',
  'pyjama': 'Bottoms',
  'bottom': 'Bottoms',
  'bottoms': 'Bottoms',
  'tights': 'Bottoms',
  'palazzo': 'Bottoms',
  'shorts': 'Bottoms',
  'suit': 'Suits & Sets',
  'suits': 'Suits & Sets',
  'jora': 'Suits & Sets',
  'joda': 'Suits & Sets',
  'joray': 'Suits & Sets',
  'joday': 'Suits & Sets',
  'set': 'Suits & Sets',
  'sets': 'Suits & Sets',
  'coord': 'Suits & Sets',
  'co-ord': 'Suits & Sets',
  'dress': 'Suits & Sets',
  'dresses': 'Suits & Sets',
  'outfit': 'Suits & Sets',
  'outfits': 'Suits & Sets',
  'dupatta': 'Dupattas & Shawls',
  'dupattas': 'Dupattas & Shawls',
  'shawl': 'Dupattas & Shawls',
  'shawls': 'Dupattas & Shawls',
  'stole': 'Dupattas & Shawls',
  'chadar': 'Dupattas & Shawls',
  'jacket': 'Outerwear',
  'jackets': 'Outerwear',
  'coat': 'Outerwear',
  'coats': 'Outerwear',
  'sweater': 'Outerwear',
  'sweaters': 'Outerwear',
  'hoodie': 'Outerwear',
  'hoodies': 'Outerwear',
  'cardigan': 'Outerwear',
  'shrug': 'Outerwear',
  'sweatshirt': 'Outerwear',
  'waistcoat': 'Outerwear',
  'blazer': 'Outerwear',
  'puffer': 'Outerwear',
};

const _fabrics = <String, String>{
  'cotton': 'Cotton',
  'lawn': 'Lawn',
  'cambric': 'Cambric',
  'denim': 'Denim',
  'khaddar': 'Khaddar',
  'khadar': 'Khaddar',
  'khadi': 'Khaddar',
  'silk': 'Silk',
  'jacquard': 'Jacquard',
  'viscose': 'Viscose',
  'jersey': 'Jersey',
  'wool': 'Wool',
  'woollen': 'Wool',
  'woolen': 'Wool',
  'dobby': 'Dobby',
  'slub': 'Slub',
  'linen': 'Linen',
  'fleece': 'Fleece',
  'twill': 'Twill',
  'corduroy': 'Corduroy',
  'karandi': 'Karandi',
  'organza': 'Organza',
  'chiffon': 'Chiffon',
  'velvet': 'Velvet',
  'satin': 'Satin',
  'net': 'Net',
  'crepe': 'Crepe',
  'muslin': 'Muslin',
  'poplin': 'Poplin',
  'georgette': 'Georgette',
  'marina': 'Marina',
};

/// Occasions and seasons mean a group of fabrics.
const _occasions = <String, (String, Set<String>)>{
  'eid': ('Eid & formal', _formal),
  'wedding': ('Wedding & formal', _formal),
  'shaadi': ('Wedding & formal', _formal),
  'shadi': ('Wedding & formal', _formal),
  'mehndi': ('Wedding & formal', _formal),
  'barat': ('Wedding & formal', _formal),
  'walima': ('Wedding & formal', _formal),
  'formal': ('Formal', _formal),
  'party': ('Party & formal', _formal),
  'festive': ('Festive', _formal),
  'fancy': ('Formal', _formal),
  'winter': ('Winter', _winter),
  'winters': ('Winter', _winter),
  'sardi': ('Winter', _winter),
  'sardiyon': ('Winter', _winter),
  'thand': ('Winter', _winter),
  'warm': ('Winter', _winter),
  'summer': ('Summer', _summer),
  'summers': ('Summer', _summer),
  'garmi': ('Summer', _summer),
  'garmiyon': ('Summer', _summer),
};
const _formal = {
  'Chiffon',
  'Silk',
  'Organza',
  'Velvet',
  'Net',
  'Jacquard',
  'Satin',
};
const _winter = {
  'Khaddar',
  'Karandi',
  'Wool',
  'Velvet',
  'Fleece',
  'Corduroy',
  'Jacquard',
};
const _summer = {'Lawn', 'Cotton', 'Cambric', 'Linen', 'Muslin'};

const _colours = <String, String>{
  'black': 'Black',
  'kala': 'Black',
  'kaala': 'Black',
  'kali': 'Black',
  'white': 'White',
  'safaid': 'White',
  'safed': 'White',
  'offwhite': 'White',
  'red': 'Red',
  'laal': 'Red',
  'lal': 'Red',
  'blue': 'Blue',
  'neela': 'Blue',
  'nila': 'Blue',
  'navy': 'Blue',
  'green': 'Green',
  'hara': 'Green',
  'sabz': 'Green',
  'olive': 'Green',
  'yellow': 'Yellow',
  'peela': 'Yellow',
  'pila': 'Yellow',
  'mustard': 'Yellow',
  'pink': 'Pink',
  'gulabi': 'Pink',
  'maroon': 'Maroon',
  'brown': 'Brown',
  'grey': 'Grey',
  'gray': 'Grey',
  'beige': 'Beige',
  'skin': 'Beige',
  'cream': 'Beige',
  'purple': 'Purple',
  'jamni': 'Purple',
  'orange': 'Orange',
  'multi': 'Multi',
};

const _cheap = {
  'cheap',
  'cheapest',
  'sasta',
  'sasti',
  'saste',
  'budget',
  'affordable',
  'lowest',
  'kam',
};
const _new = {
  'new',
  'newest',
  'latest',
  'today',
  'naya',
  'naye',
  'nayi',
  'fresh',
};
const _lastChance = {'last', 'hurry', 'selling', 'finishing'};
const _greet = {
  'hi',
  'hello',
  'hey',
  'salam',
  'salaam',
  'aoa',
  'assalam',
  'assalamualaikum',
  'asalam',
  'slam',
  'o',
  'alaikum',
  'alaykum',
  'aleikum',
  'alikum',
  'walaikum',
  'morning',
  'evening',
};
const _thanks = {'thanks', 'thank', 'shukriya', 'shukria', 'jazakallah', 'thx'};
const _saleWords = {'sale', 'sales', 'discount', 'discounts', 'off'};

/// Small words that carry no meaning for search.
const _stop = {
  'a',
  'an',
  'the',
  'for',
  'my',
  'me',
  'i',
  'want',
  'need',
  'show',
  'find',
  'looking',
  'look',
  'some',
  'any',
  'and',
  'or',
  'with',
  'in',
  'of',
  'to',
  'on',
  'is',
  'are',
  'there',
  'please',
  'pls',
  'plz',
  'can',
  'you',
  'get',
  'buy',
  'under',
  'below',
  'less',
  'than',
  'upto',
  'up',
  'max',
  'within',
  'over',
  'above',
  'more',
  'min',
  'from',
  'between',
  'rs',
  'pkr',
  'rupees',
  'price',
  'priced',
  'ke',
  'ki',
  'ka',
  'liye',
  'lye',
  'chahiye',
  'chahye',
  'dikhao',
  'do',
  'se',
  'zyada',
  'mein',
  'mai',
  'main',
  'koi',
  'hai',
  'hain',
  'kya',
  'acha',
  'achi',
  'ache',
  'good',
  'nice',
  'best',
  'deal',
  'deals',
  'item',
  'items',
  'clothes',
  'clothing',
  'kapray',
  'kapre',
  'kapde',
  'wear',
  'piece',
  'pieces',
  'pc',
  'pcs',
  'percent',
  'at',
  'least',
  'only',
  'just',
  'dropped',
  'size',
  'sizes',
  'left',
  'fast',
  'chance',
  'sold',
  'out',
  'which',
  'what',
  'who',
  'it',
  'this',
  'that',
  'something',
  'ready',
  'k',
  'thousand',
  'hazar',
  'hazaar',
  'very',
  'too',
  'not',
  'heavy',
  'light',
  'bhi',
  'aur',
  'ya',
  'wala',
  'wali',
  'walay',
  'year',
  'years',
  'old',
};

final _word = RegExp(r"[a-z]+(?:-[a-z]+)?|\d+(?:[.,]\d+)?k?");

int? _amount(String s) {
  final k = s.endsWith('k');
  final n = double.tryParse(s.replaceAll(',', '').replaceAll('k', ''));
  if (n == null) return null;
  return (k ? n * 1000 : n).round();
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

// ---------------------------------------------------------------- Roman Urdu

/// Roman Urdu (and a few common misspellings) → the English word the rest of
/// the assistant understands. '' means a filler word to drop.
const _urdu = <String, String>{
  // who it's for
  'bacha': 'kids', 'bachay': 'kids', 'bache': 'kids', 'bachon': 'kids',
  'bachy': 'kids',
  'bachi': 'daughter',
  'bachiyan': 'daughter',
  'bachiyon': 'daughter',
  'bachu': 'kids', 'bacho': 'kids', 'bachey': 'kids', 'bachoon': 'kids',
  'bachchon': 'kids', 'bachche': 'kids', 'munna': 'kids', 'munni': 'kids',
  'chotay': 'kids', 'chote': 'kids', 'chhote': 'kids',
  'aurat': 'women', 'aurton': 'women', 'auraton': 'women', 'khawateen': 'women',
  'khawatin': 'women',
  'larki': 'women',
  'larkiyan': 'women',
  'larkiyon': 'women',
  'larkiyo': 'women', 'behen': 'women', 'behan': 'women', 'bahen': 'women',
  'biwi': 'women', 'bivi': 'women', 'begum': 'women', 'ammi': 'women',
  'amma': 'women', 'ammy': 'women', 'maa': 'women', 'khala': 'women',
  'phupho': 'women', 'phuppo': 'women', 'chachi': 'women', 'mami': 'women',
  'bhabhi': 'women', 'bahu': 'women', 'dulhan': 'women', 'nani': 'women',
  'dadi': 'women', 'zanana': 'women', 'ladies': 'women',
  'mard': 'men', 'mardon': 'men', 'mardana': 'men', 'larka': 'men',
  'larke': 'men', 'larkay': 'men', 'larkon': 'men', 'abbu': 'men',
  'abba': 'men', 'abu': 'men', 'bhai': 'men', 'bhaiya': 'men', 'shohar': 'men',
  'miyan': 'men', 'chacha': 'men', 'mamu': 'men', 'mamoo': 'men',
  'nana': 'men', 'dada': 'men', 'dulha': 'men', 'gents': 'men',
  // what
  'kurtay': 'kurta', 'kurte': 'kurta', 'kurtey': 'kurta', 'kurtiyan': 'kurti',
  'qameez': 'kameez', 'qamees': 'kameez', 'kamiz': 'kameez', 'kamees': 'kameez',
  'qamiz': 'kameez', 'shalwaar': 'shalwar', 'salwaar': 'shalwar',
  'pajamay': 'pajama', 'paijama': 'pajama', 'pyjamas': 'pajama',
  'patloon': 'trouser', 'patlun': 'trouser', 'patloon,': 'trouser',
  'dopatta': 'dupatta', 'duppata': 'dupatta', 'dupata': 'dupatta',
  'chaadar': 'shawl', 'chadar': 'shawl', 'chaddar': 'shawl',
  'jorra': 'jora', 'jore': 'jora', 'joray': 'jora', 'jory': 'jora',
  'frok': 'frock', 'frocks': 'frock', 'lehnga': 'dress', 'lehenga': 'dress',
  'gharara': 'dress', 'sharara': 'dress', 'sherwani': 'suit',
  'swetar': 'sweater',
  'sweter': 'sweater',
  'jakit': 'jacket',
  'jaket': 'jacket',
  'wascot': 'waistcoat', 'waskot': 'waistcoat',
  'kapra': 'unstitched', 'kapray': '', 'kapre': '', 'kapde': '', 'libas': '',
  // colours
  'kaala': 'black', 'kaali': 'black', 'kali': 'black', 'kala': 'black',
  'safaid': 'white', 'safed': 'white', 'sufaid': 'white', 'sufed': 'white',
  'laal': 'red', 'lal': 'red', 'neela': 'blue', 'nila': 'blue', 'neeli': 'blue',
  'hara': 'green', 'hari': 'green', 'sabz': 'green', 'peela': 'yellow',
  'pila': 'yellow', 'peeli': 'yellow', 'zard': 'yellow', 'gulabi': 'pink',
  'jamni': 'purple', 'bhoora': 'brown', 'bhura': 'brown', 'surmai': 'grey',
  'narangi': 'orange', 'mehroon': 'maroon', 'mehrun': 'maroon',
  // occasions, seasons, price, new
  'shadi': 'wedding', 'shaadi': 'wedding', 'shaadiyon': 'wedding',
  'biyah': 'wedding',
  'byah': 'wedding',
  'mehendi': 'mehndi',
  'mehndi': 'mehndi',
  'baraat': 'barat',
  'sardiyon': 'winter',
  'sardi': 'winter',
  'sardiyan': 'winter',
  'thand': 'winter',
  'thandi': 'winter',
  'garmiyon': 'summer',
  'garmi': 'summer',
  'garmiyan': 'summer', 'sasta': 'cheap', 'sasti': 'cheap', 'saste': 'cheap',
  'sasty': 'cheap', 'naya': 'new', 'naye': 'new', 'nayi': 'new', 'nai': 'new',
  'riayat': 'sale', 'rayat': 'sale', 'sel': 'sale', 'discont': 'discount',
  // fillers
  'mujhe': '', 'mjhe': '', 'muje': '', 'mje': '', 'mujhay': '', 'mujhy': '',
  'hamein': '', 'humein': '', 'hame': '', 'hume': '', 'ko': '', 'k': '',
  'ke': '', 'ki': '', 'ka': '', 'ky': '', 'kay': '', 'liye': '', 'liay': '',
  'lye': '', 'leye': '', 'keliye': '', 'kliye': '', 'bta': '', 'bata': '',
  'btao': '', 'batao': '', 'bataen': '', 'bataein': '', 'btaen': '', 'den': '',
  'dein': '', 'dain': '', 'dena': '', 'dedo': '', 'dikhao': '', 'dikha': '',
  'dikhaen': '', 'dikhayen': '', 'dikhaye': '', 'chahiye': '', 'chahye': '',
  'chaye': '', 'chahiay': '', 'chahie': '', 'kuch': '', 'koi': '', 'acha': '',
  'achay': '', 'achi': '', 'ache': '', 'wala': '', 'wali': '', 'walay': '',
  'wale': '', 'hai': '', 'hain': '', 'ha': '', 'he': '', 'kya': '', 'kia': '',
  'yar': '', 'yaar': '', 'mein': '', 'main': '', 'mai': '', 'me': '',
  'aur': '', 'ya': '', 'bhi': '', 'sab': '', 'saray': '', 'sare': '',
  'konsa': '', 'konsi': '', 'kaunsa': '', 'kaunsi': '', 'kahan': '', 'kab': '',
  'kitna': '', 'kitne': '', 'please': '', 'plz': '', 'pls': '', 'g': '',
  'ji': '', 'jee': '', 'zara': '', 'idhar': '', 'yahan': '', 'tak': '',
  'andar': '', 'se': '', 'kam': 'kam', 'zyada': 'zyada',
  'saal': '', 'sal': '', 'mahine': '', 'mahiny': '', 'month': '', 'months': '',
  'umar': '', 'umr': '',
};

/// A word by its consonants: "bachu", "bacho", "bachon" → "bch"/"bchn".
/// Roman Urdu vowels vary from person to person; consonants mostly don't.
String _skeleton(String w) {
  var s = w.replaceAll('q', 'k').replaceAll('ph', 'f');
  final first = s.isEmpty ? '' : s[0];
  s = first + s.substring(1).replaceAll(RegExp(r'[aeiouy]'), '');
  return s.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
}

final Map<String, String> _bySkeleton = () {
  final m = <String, String>{};
  for (final e in _urdu.entries) {
    final k = _skeleton(e.key);
    if (k.length >= 3) m.putIfAbsent(k, () => e.value);
  }
  return m;
}();

/// One word as the assistant understands it ('' = drop it).
String? canon(String w) {
  final exact = _urdu[w];
  if (exact != null) return exact;
  // English words the assistant knows stay as they are
  if (_known.contains(w) || RegExp(r'^\d').hasMatch(w)) return w;
  final sk = _skeleton(w);
  if (sk.length >= 3) {
    final near = _bySkeleton[sk];
    if (near != null) return near;
  }
  return w;
}

/// English words the assistant already understands.
final Set<String> _known = {
  ..._women,
  ..._men,
  ..._kids,
  ..._ageWords,
  ..._unstitched,
  ..._stitched,
  ..._kinds.keys,
  ..._fabrics.keys,
  ..._occasions.keys,
  ..._colours.keys,
  ..._cheap,
  ..._new,
  ..._lastChance,
  ..._greet,
  ..._thanks,
  ..._saleWords,
  ..._stop,
};

/// Reads a message and works out what the person wants.
Understood understand(String text, List<Brand> brands) {
  final raw = text.toLowerCase().replaceAll('’', "'");
  // join "t shirt", "off white", "co ord", "wash and wear" etc.
  final s = raw
      .replaceAll(RegExp(r't[\s-]shirt'), 'tshirt')
      .replaceAll(RegExp(r'off[\s-]white'), 'offwhite')
      .replaceAll(RegExp(r'co[\s-]ord'), 'coord')
      .replaceAll(RegExp(r'ready[\s-]to[\s-]wear'), 'rtw')
      .replaceAll(RegExp(r'ready[\s-]made'), 'readymade')
      .replaceAll(RegExp(r'un[\s-]stitch'), 'unstitch')
      .replaceAllMapped(
        RegExp(r'(\d)\s*(k|thousand|hazar|hazaar)\b'),
        (m) => '${m[1]}k',
      );
  // Roman Urdu, however it's spelled, becomes the English word it means;
  // filler words ("mujhe", "bata dein") disappear
  final words = [
    for (final m in _word.allMatches(s))
      if (canon(m.group(0)!) case final w? when w.isNotEmpty) w,
  ];
  final set = words.toSet();

  final f = Filters();
  final labels = <String>[];

  // ---- small talk
  if (words.isNotEmpty &&
      words.every((w) => _greet.contains(w) || _stop.contains(w))) {
    return Understood(AskIntent.greet, f, labels, const [], const []);
  }
  if (words.any(_thanks.contains) && words.length <= 4) {
    return Understood(AskIntent.thanks, f, labels, const [], const []);
  }
  if (set.contains('help') ||
      raw.contains('what can you do') ||
      raw.contains('how does this work')) {
    return Understood(AskIntent.help, f, labels, const [], const []);
  }

  // ---- brands ("khaadi", "gul ahmed", "j.")
  final found = <Brand>[];
  final flat = ' ${words.join(' ')} ';
  final squashed = _norm(raw);
  for (final b in brands) {
    final n = b.name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .trim();
    final multi = n.contains(' ');
    final hit = multi
        ? squashed.contains(_norm(n))
        : flat.contains(' $n ') || flat.contains(' ${b.id} ');
    if (hit && n.length >= 3) found.add(b);
  }
  if (flat.contains(' jj ') || raw.contains('junaid')) {
    final jj = brands.where((b) => b.id == 'junaidjamshed');
    found.addAll(jj.where((b) => !found.contains(b)));
  }
  final brandWords = {
    for (final b in found)
      ...b.name
          .toLowerCase()
          .split(RegExp(r'[^a-z0-9]+'))
          .where((w) => w.isNotEmpty),
    for (final b in found) b.id,
  };

  // ---- gender: women, men, or boys / girls / kids
  final kidsAge = words.any(_ageWords.contains);
  final kidish = words.any(_kids.contains);
  final girlish =
      words.any(_girlWords.contains) ||
      ((set.contains('girl') || set.contains('girls')) && (kidsAge || kidish));
  final boyish = words.any(_boyWords.contains);
  if (girlish && !boyish) {
    f.gender = 'Girls';
  } else if (boyish && !girlish) {
    f.gender = 'Boys';
  } else if (kidish || (kidsAge && set.contains('girls'))) {
    f.gender = 'Kids';
  } else if (words.any(_men.contains)) {
    f.gender = 'Men';
  } else if (words.any(_women.contains) ||
      set.contains('girls') ||
      set.contains('girl')) {
    f.gender = 'Women';
  }

  // ---- kids' age: "5 saal", "3 year old", "2-3 years", "6 months"
  final age = RegExp(
    r'\b(\d{1,2})\s*(?:-|to)?\s*(\d{1,2})?\s*(years?|yrs?|yr|saal|sal|months?|mahine|mahiny)\b',
  ).firstMatch(s);
  if (age != null) {
    final a = int.parse(age[1]!), b = int.tryParse(age[2] ?? '') ?? a;
    final months = age[3]!.startsWith('m');
    final lo = months ? a : a * 12, hi = months ? b : b * 12 + 11;
    for (var i = 0; i < ageBands.length; i++) {
      if (lo < ageBands[i].$3 && hi >= ageBands[i].$2) f.ages.add(i);
    }
    if (f.ages.isNotEmpty) {
      if (f.gender == 'All' || f.gender == 'Women' || f.gender == 'Men') {
        f.gender = 'Kids';
      }
      labels.add(
        'Age ${months ? '$a${b != a ? '–$b' : ''} months' : '$a${b != a ? '–$b' : ''} years'}',
      );
    }
  }
  if (f.gender != 'All') labels.insert(0, f.gender);

  // ---- stitched / unstitched
  if (words.any(_unstitched.contains)) {
    f.types = {'Unstitched'};
    labels.add('Unstitched');
  } else if (words.any(_stitched.contains)) {
    f.types = {'Ready to Wear'};
    labels.add('Ready to wear');
  }

  // ---- pieces: "3 piece", "2pc", "three piece"
  final pcs = RegExp(r'\b(\d|one|two|three)\s*-?\s*(pc|pcs|piece|pieces)\b')
      .firstMatch(s);
  if (pcs != null) {
    final n =
        int.tryParse(pcs.group(1)!) ??
        {'one': 1, 'two': 2, 'three': 3}[pcs.group(1)]!;
    if (n >= 1 && n <= 3) {
      f.pieces = {n};
      labels.add('$n piece');
    }
  }

  // ---- kinds, fabrics, colours, occasions
  for (final w in words) {
    final k = _kinds[w];
    if (k != null && f.kinds.add(k)) labels.add(k);
  }
  // a named garment ("kurta", "kurti") narrows Shirts & Tops to that garment
  final named = <String>{
    for (final w in words)
      if (_named[w] != null) _named[w]!,
  };
  if (named.isNotEmpty) {
    labels.remove('Shirts & Tops');
    labels.addAll(named.map((n) => n == 'kurta' ? 'Kurta' : 'Kurti'));
  }
  for (final w in words) {
    final fab = _fabrics[w];
    if (fab != null && f.fabrics.add(fab)) labels.add(fab);
  }
  if (f.fabrics.isEmpty) {
    for (final w in words) {
      final occ = _occasions[w];
      if (occ != null) {
        f.fabrics.addAll(occ.$2);
        labels.add(occ.$1);
        break;
      }
    }
  }
  for (final w in words) {
    final c = _colours[w];
    if (c != null && f.colors.add(c)) labels.add(c);
  }

  // ---- price: "under 3000", "3k se kam", "between 2000 and 4000", "2000-4000"
  final range = RegExp(r'(\d[\d,.]*k?)\s*(?:-|to|and|se)\s*(\d[\d,.]*k?)')
      .firstMatch(s);
  final under =
      RegExp(
        r'(?:under|below|less than|upto|up to|max|within|budget|kam)\s*(?:rs\.?|pkr)?\s*(\d[\d,.]*k?)',
      ).firstMatch(s) ??
      RegExp(r'(\d[\d,.]*k?)\s*(?:se kam|or less|and below|tak|max)')
          .firstMatch(s);
  final over =
      RegExp(
        r'(?:over|above|more than|min|from)\s*(?:rs\.?|pkr)?\s*(\d[\d,.]*k?)',
      ).firstMatch(s) ??
      RegExp(r'(\d[\d,.]*k?)\s*(?:se zyada|or more|and above|plus)')
          .firstMatch(s);
  int? lo, hi;
  if (range != null &&
      (s.contains('between') ||
          range.group(0)!.contains('-') ||
          range.group(0)!.contains(' to '))) {
    lo = _amount(range.group(1)!);
    hi = _amount(range.group(2)!);
  } else {
    if (under != null) hi = _amount(under.group(1)!);
    if (over != null) lo = _amount(over.group(1)!);
  }
  // a bare price with "rs" ("rs 2500") means about that or less
  if (lo == null && hi == null) {
    final bare = RegExp(r'(?:rs\.?|pkr)\s*(\d[\d,.]*k?)').firstMatch(s);
    if (bare != null) hi = _amount(bare.group(1)!);
  }
  if (hi != null && hi >= 100) {
    f.priceMax = hi;
    labels.add('Under ${rupees(hi)}');
  }
  if (lo != null && lo >= 100) {
    f.priceMin = lo;
    labels.add('From ${rupees(lo)}');
  }

  // ---- discount: "50% off", "at least 40 percent"
  final off = RegExp(r'(\d{1,2})\s*(?:%|percent)').firstMatch(s);
  if (off != null) {
    f.minOff = int.parse(off.group(1)!);
    labels.add('${f.minOff}%+ off');
  }

  // ---- order and "show only"
  if (words.any(_cheap.contains) && f.priceMax == null) {
    f.sort = SortBy.low;
    labels.add('Cheapest first');
  } else if (set.contains('expensive') || set.contains('luxury')) {
    f.sort = SortBy.high;
  }
  if (words.any(_new.contains) || raw.contains('just dropped')) {
    f.newOnly = true;
    labels.add('New today');
  }
  if ((set.contains('last') &&
          (set.contains('size') || set.contains('chance'))) ||
      raw.contains('selling fast') ||
      raw.contains('sold out') ||
      words.any(
        (w) => _lastChance.contains(w) && w != 'last' && w != 'selling',
      )) {
    f.lastChance = true;
    labels.add('Last chance');
  }

  // ---- a brand + "sale?" with nothing else: is it on sale?
  final searchy =
      f.gender != 'All' ||
      f.types.isNotEmpty ||
      f.kinds.isNotEmpty ||
      f.fabrics.isNotEmpty ||
      f.colors.isNotEmpty ||
      f.pieces.isNotEmpty ||
      f.priceMax != null ||
      f.priceMin != null;
  if (found.isNotEmpty &&
      !searchy &&
      (words.any(_saleWords.contains) ||
          raw.contains('?') ||
          words.length <= 3)) {
    return Understood(AskIntent.brandStatus, f, labels, const [], found);
  }
  if (found.isNotEmpty) {
    f.brands = {for (final b in found) b.id};
    labels.insertAll(0, found.map((b) => b.name));
  }

  // ---- words left over may be product words ("peshwas", "abaya")
  final known = {
    ..._women,
    ..._men,
    ..._kids,
    ..._ageWords,
    ..._unstitched,
    ..._stitched,
    ..._kinds.keys,
    ..._fabrics.keys,
    ..._occasions.keys,
    ..._colours.keys,
    ..._cheap,
    ..._new,
    ..._lastChance,
    ..._greet,
    ..._thanks,
    ..._saleWords,
    ..._stop,
    ...brandWords,
    'girls',
    'girl',
    'expensive',
    'luxury',
    'one',
    'two',
    'three',
    'jj',
    'junaid',
  };
  final extra = [
    ...named,
    for (final w in words)
      if (!known.contains(w) && !RegExp(r'^\d').hasMatch(w) && w.length >= 3) w,
  ];

  return Understood(AskIntent.search, f, labels, extra, const []);
}
