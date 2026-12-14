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
  if (raw.length > 600) return null;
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
    return null;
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
  final parts = text.split(RegExp(r'\s+(?:and|aur|اور|&)\s+|[,،;؛\n]+'));
  final out = <VoiceEntry>[];
  var date = now;
  for (final part in parts) {
    final words = part.trim().split(RegExp(r'\s+'));
    // "saath" also means "with". Do not count it as 60 in a phrase.
    if (words.contains('saath') &&
        !RegExp(r'\bsaath\s+(sau|hazaar|hazar|lakh|rupay|rupees)\b')
            .hasMatch(part)) {
      return null;
    }
    bool has(String options) => options.split(' ').any(words.contains);
    if (has(
      'nahi nahin karunga karungi tomorrow will plan future udhar udhaar loan borrowed lent قرض ادھار گا گی گے نہیں not never minus parson پرسوں million billion',
    )) {
      return null;
    }
    if (has('yesterday kal کل')) {
      date = DateTime(now.year, now.month, now.day - 1);
    }
    if (has('today aaj aj آج')) date = now;
    final given =
        has('gave given give sent transferred diya diye diyein دیا دیے دیئے') ||
        (has('paid') && has('to'));
    final received =
        (has('received got') && has('from')) ||
        (has('se سے') && has('liye liya mile mila لیے لیا ملے ملا'));
    if (given && received) return null;
    final transfer = given || received;
    final income = has(
      'salary tankhwa tankhwah تنخواہ income received earned آمدنی کمائے ملی ملے mili mile',
    );
    final spent = has(
      'spent paid bought expense kharch kharcha خرچ خریدا خریدی dalwaya kharida kharidi',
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
          return null;
        }
      }
      final numeric = RegExp(r'^\d{1,9}(?:\.\d{1,2})?$').hasMatch(w);
      if (value != null || numeric) {
        final amount = value != null ? (value * 100).round() : Money.parse(w)!;
        final scale = i + 1 < words.length ? _scales[words[i + 1]] ?? 1 : 1;
        if (ended || scale >= lastScale || amount <= 0) return null;
        if (scale > 1) i++;
        if (total > 0 && amount * scale >= lastScale * 100) return null;
        total += amount * scale;
        lastScale = scale;
        continue;
      }
      if (RegExp(r'\d').hasMatch(w) || _scales.containsKey(w)) return null;
      if (total > 0) ended = true;
      if (!'aaj aj today yesterday kal آج کل maine mein main میں نے i my spent paid bought received earned on for at of the a an was got ka ki ke ko mein se par pe aur rs pkr rupees rupee rupay rupaye روپے روپیہ کا کی کے کو سے پر میں li liya liye pi khaya dalwaya dalvaya kharch kharcha kiya kiye kharida kharidi mila mili mile aayi ayi hai hain لیا لی لیے پی ڈلوایا خرچ کیا کیے خریدا خریدی ملی ملے آئی ہے ہیں'
          .split(' ')
          .contains(w)) {
        if (!transfer ||
            !'have gave given give sent transferred diya diye diyein دیا دیے دیئے to from'
                .split(' ')
                .contains(w)) {
          item.add(w);
        }
      }
    }
    final label = item.join(' ').trim();
    if (total <= 0 ||
        total > 99999999999 ||
        label.isEmpty ||
        label.length > 120) {
      return null;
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
  return out;
}
