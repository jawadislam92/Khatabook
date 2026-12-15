import '../../core/utils/number_words.dart';
import '../../core/utils/money.dart';

typedef VoiceEntry = ({
  bool transfer,
  String item,
  int paisa,
  DateTime date,
  bool isIn,
  String? kind,
});
// Reuse the Urdu and English spellings already shown by the amount pad.
final _values = <String, num>{
  for (var n = 1; n < 100; n++) NumberWords.rupees(n, 'ur'): n,
  for (var n = 1; n < 100; n++) NumberWords.rupees(n, 'en'): n,
  'ek': 1,
  'aik': 1,
  'do': 2,
  'teen': 3,
  'char': 4,
  'chaar': 4,
  'panch': 5,
  'paanch': 5,
  'chhe': 6,
  'saat': 7,
  'aath': 8,
  'nau': 9,
  'das': 10,
  'gyarah': 11,
  'barah': 12,
  'terah': 13,
  'chaudah': 14,
  'pandrah': 15,
  'solah': 16,
  'satrah': 17,
  'atharah': 18,
  'unnees': 19,
  'bees': 20,
  'tees': 30,
  'chalis': 40,
  'chaalis': 40,
  'pachas': 50,
  'pachaas': 50,
  'saath': 60,
  'sattar': 70,
  'assi': 80,
  'nabbe': 90,
  'pachees': 25,
  'pachis': 25,
  'dedh': 1.5,
  'derh': 1.5,
  'ڈیڑھ': 1.5,
  'dhai': 2.5,
  'ڈھائی': 2.5,
  'sawa': 1.25,
  'سوا': 1.25,
};
const _scales = {
  'sau': 100,
  'سو': 100,
  'hundred': 100,
  'hazaar': 1000,
  'hazar': 1000,
  'ہزار': 1000,
  'thousand': 1000,
  'lakh': 100000,
  'لاکھ': 100000,
  'crore': 10000000,
  'کروڑ': 10000000,
};

const _offset = {
  'sawa': 1,
  'سوا': 1,
  'saadhe': 2,
  'sadhe': 2,
  'ساڑھے': 2,
  'paunay': -1,
  'paune': -1,
  'پونے': -1,
};
const _categories = {
  'milk': 'doodh dudh milk دودھ',
  'fuel': 'petrol diesel fuel پیٹرول پٹرول ڈیزل',
  'vegetables': 'sabzi sabziyan vegetables سبزی سبزیاں',
  'food': 'chai tea coffee food lunch dinner چائے کھانا',
  'grocery': 'atta rice groceries grocery ration راشن آٹا چاول',
  'bills': 'bill bills bijli بل بجلی',
  'rent': 'rent kiraya کرایہ',
  'salaries': 'salary tankhwa tankhwah تنخواہ',
  'medicine': 'medicine dawai دوا دوائی',
  'transport': 'taxi bus uber ٹیکسی بس',
  'school': 'school fees فیس سکول',
  'shopping': 'shopping شاپنگ',
};

/// Reject an entire batch if any clause has no clear price or item.
List<VoiceEntry>? parseVoice(
  String raw, {
  required DateTime now,
  bool moneyIn = false,
}) {
  final r = parseVoiceAll(raw, now: now, moneyIn: moneyIn);
  return r.unclear.isEmpty && r.entries.isNotEmpty ? r.entries : null;
}

/// Reads every clause it can. A clause with no clear price or item, or one
/// about the future or a refusal, is returned in [unclear] as text
/// so the person can fix it; it never becomes an entry.
({List<VoiceEntry> entries, List<String> unclear}) parseVoiceAll(
  String raw, {
  required DateTime now,
  bool moneyIn = false,
}) {
  final none = (entries: <VoiceEntry>[], unclear: [raw.trim()]);
  if (raw.trim().isEmpty) return (entries: <VoiceEntry>[], unclear: <String>[]);
  if (raw.length > 600) return none;
  var text = raw
      .toLowerCase()
      .replaceAllMapped(
        RegExp('[۰-۹٠-٩]'),
        (m) => (m[0]!.codeUnitAt(0) % 16).toString(),
      )
      .replaceAll('٫', '.')
      .replaceAll('٬', ',')
      .replaceAll(RegExp('[َُِّْ]'), '')
      .replaceAll(RegExp(r'\ba (?=hundred|thousand|lakh|crore)'), 'one ')
      .replaceAll(RegExp(r'[,،]\s*(?:and|aur|اور)\s+'), ', ')
      .replaceAll(RegExp(r'[!?؟]'), ' ')
      .trim();
  if (RegExp(r'[-−]\s*\d|\d\s*[/:%]|\d\.\d{3}|(?:^|\s)\.\d').hasMatch(text)) {
    return none;
  }
  text = text
      .replaceAllMapped(RegExp(r'\b(rs|pkr)\.?\s*(?=\d)'), (m) => 'rs ')
      .replaceAllMapped(
        RegExp(r'(\d)(?=روپے|rupay|rupees)'),
        (m) => '${m[0]!} ',
      )
      .replaceAllMapped(
        RegExp(
          r'\b(twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)[ -](one|two|three|four|five|six|seven|eight|nine)\b',
        ),
        (m) => (_values[m[1]]! + _values[m[2]]!).toString(),
      )
      .replaceAllMapped(
        RegExp(r'(?<!\d)\d{1,3}(?:,\d{2})*,\d{3}(?!\d)'),
        (m) => m[0]!.replaceAll(',', ''),
      )
      .replaceAll(RegExp(r'(?<!\d)\.|\.(?!\d)|۔'), ' ')
      .replaceAllMapped(
        RegExp(
          r'\b(hundred|thousand) and (?=one|two|three|four|five|six|seven|eight|nine|ten|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|\d)',
        ),
        (m) => '${m[1]!} ',
      );
  final parts = [
    for (final p in text.split(RegExp(r'\s+(?:and|aur|اور|&)\s+|[,،;؛\n]+')))
      ..._sentences(p),
  ];
  final out = <VoiceEntry>[];
  final unclear = <String>[];
  var date = now;
  parts:
  for (final part in parts) {
    if (part.trim().isEmpty) continue;
    final words = part.trim().split(RegExp(r'\s+'));
    // "okay so" between two entries is just talk.
    if (words.every(_fillers.contains)) continue;
    // "saath" also means "with". Do not count it as 60 in a phrase.
    if (words.contains('saath') &&
        !RegExp(r'\bsaath\s+(sau|hazaar|hazar|lakh|rupay|rupees)\b')
            .hasMatch(part)) {
      {
        unclear.add(part.trim());
        continue parts;
      }
    }
    bool has(String options) => options.split(' ').any(words.contains);
    if (has(
      'nahi nahin karunga karungi tomorrow will plan future گا گی گے نہیں not never minus parson پرسوں million billion',
    )) {
      {
        unclear.add(part.trim());
        continue parts;
      }
    }
    if (has('yesterday kal کل')) {
      date = DateTime(now.year, now.month, now.day - 1);
    }
    if (has('today aaj aj آج')) date = now;
    final given =
        has(
          'gave given give sent transferred lent diya diye diyein دیا دیے دیئے',
        ) ||
        (has('paid') && has('to'));
    final received =
        has('borrowed') ||
        (has('received got') && has('from')) ||
        (has('se سے') && has('liye liya mile mila لیے لیا ملے ملا'));
    if (given && received) {
      unclear.add(part.trim());
      continue parts;
    }
    final transfer = given || received;
    // Udhaar is money that already moved to or from a person. Without a
    // "gave" or "took" word the direction is unknown, so ask.
    if (!transfer &&
        has('udhar udhaar qarz karz loan lent borrowed ادھار قرض')) {
      unclear.add(part.trim());
      continue parts;
    }
    final income = has(
      'salary tankhwa tankhwah تنخواہ income received earned آمدنی کمائے ملی ملے mili mile',
    );
    final spent = has(
      'spent spend spending paid bought expense kharch kharcha خرچ خریدا خریدی dalwaya kharida kharidi',
    );
    int total = 0, lastScale = 100000000;
    bool ended = false;
    final item = <String>[];
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      var value = _values[w];
      final off = _offset[w];
      if (off != null) {
        final n = i + 1 < words.length
            ? (_values[words[i + 1]] ?? int.tryParse(words[i + 1]))
            : null;
        if (n != null && n > 0 && n < 100) {
          value = n + off / 4;
          i++;
        } else if (off != 1) {
          {
            unclear.add(part.trim());
            continue parts;
          }
        }
      }
      final numeric = RegExp(r'^\d{1,9}(?:\.\d{1,2})?$').hasMatch(w);
      if (value != null || numeric) {
        final amount = value != null ? (value * 100).round() : Money.parse(w)!;
        final scale = i + 1 < words.length ? _scales[words[i + 1]] ?? 1 : 1;
        if (ended || scale >= lastScale || amount <= 0) {
          unclear.add(part.trim());
          continue parts;
        }
        if (scale > 1) i++;
        if (total > 0 && amount * scale >= lastScale * 100) {
          unclear.add(part.trim());
          continue parts;
        }
        total += amount * scale;
        lastScale = scale;
        continue;
      }
      if (RegExp(r'\d').hasMatch(w) || _scales.containsKey(w)) {
        unclear.add(part.trim());
        continue parts;
      }
      if (total > 0) ended = true;
      if (_fillers.contains(w)) continue;
      if (!'spend spending in aaj aj today yesterday kal آج کل maine mein main میں نے i my spent paid bought received earned on for at of the a an was got ka ki ke ko mein se par pe aur rs pkr rupees rupee rupay rupaye روپے روپیہ کا کی کے کو سے پر میں li liya liye pi khaya dalwaya dalvaya kharch kharcha kiya kiye kharida kharidi mila mili mile aayi ayi hai hain لیا لی لیے پی ڈلوایا خرچ کیا کیے خریدا خریدی ملی ملے آئی ہے ہیں'
          .split(' ')
          .contains(w)) {
        if (!transfer ||
            !'have gave given give sent transferred lent borrowed loan udhar udhaar qarz karz ادھار قرض me diya diye diyein دیا دیے دیئے to from'
                .split(' ')
                .contains(w)) {
          item.add(w);
        }
      }
    }
    final name = transfer ? _personName(words) : '';
    final label = name.isNotEmpty ? name : item.join(' ').trim();
    if (total <= 0 ||
        total > 99999999999 ||
        label.isEmpty ||
        label.length > 120) {
      {
        unclear.add(part.trim());
        continue parts;
      }
    }
    final kind = _categories.entries
        .where((e) => has(e.value))
        .firstOrNull
        ?.key;
    out.add((
      item: label,
      paisa: total,
      date: date,
      transfer: transfer,
      isIn: transfer
          ? received
          : spent
          ? false
          : income || moneyIn,
      kind: transfer ? null : kind,
    ));
  }
  return (entries: out, unclear: unclear);
}

/// Words people say between entries that carry no meaning.
const _fillers = {
  'okay',
  'ok',
  'so',
  'um',
  'uh',
  'hmm',
  'well',
  'then',
  'also',
  'phir',
  'acha',
  'achha',
  'accha',
  'theek',
  'haan',
  'yes',
  'and',
  'i',
  'maine',
  'main',
  'have',
  'has',
  'had',
};

bool _isAmount(String w) =>
    RegExp(r'^\d').hasMatch(w) ||
    _values.containsKey(w) ||
    _scales.containsKey(w);

/// Speech has no commas: "I gave 5000 to Awais I spent 500 on milk" is two
/// entries. A new entry starts at "I", "then", "phir" and the like when
/// both sides have an amount.
List<String> _sentences(String part) {
  final words = part.trim().split(RegExp(r'\s+'));
  const starters = {'i', 'maine', 'then', 'phir', 'also', 'okay', 'ok'};
  final out = <String>[];
  var start = 0;
  for (var i = 1; i < words.length; i++) {
    if (!starters.contains(words[i])) continue;
    final before = words.sublist(start, i);
    final after = words.sublist(i);
    if (before.any(_isAmount) && after.any(_isAmount)) {
      out.add(before.join(' '));
      start = i;
    }
  }
  out.add(words.sublist(start).join(' '));
  return out;
}

/// The person in "gave 5000 to Awais in my budget" or "Ali ko 500 diye":
/// the words after "to"/"from", or before "ko"/"se". Empty when unclear.
String _personName(List<String> words) {
  const stop = {
    'in',
    'on',
    'for',
    'at',
    'my',
    'the',
    'a',
    'of',
    'as',
    'today',
    'yesterday',
    'rs',
    'rupees',
    'rupay',
    'rupaye',
    'udhaar',
    'udhar',
    'loan',
    'qarz',
    'back',
    'kal',
    'aaj',
  };
  bool ok(String w) => !_isAmount(w) && !stop.contains(w);
  final to = words.indexWhere((w) => w == 'to' || w == 'from');
  if (to >= 0) {
    final name = <String>[];
    for (final w in words.skip(to + 1)) {
      if (!ok(w) || name.length == 3) break;
      name.add(w);
    }
    if (name.isNotEmpty) return name.join(' ');
  }
  final ko = words.indexWhere(
    (w) => w == 'ko' || w == 'se' || w == 'کو' || w == 'سے',
  );
  if (ko > 0) {
    final name = <String>[];
    for (final w in words.take(ko).toList().reversed) {
      if (!ok(w) || _fillers.contains(w) || name.length == 2) break;
      name.insert(0, w);
    }
    if (name.isNotEmpty) return name.join(' ');
  }
  return '';
}
