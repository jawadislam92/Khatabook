import 'package:duebook/features/kharcha/voice_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 1, 1);
  for (final sample in {
    'I have given 2000 rupees to Awais Islam': false,
    'Awais Islam ko do hazaar rupay diye': false,
    'اویس اسلام سے دو ہزار روپے ملے': true,
    'I received 2000 from Awais Islam': true,
  }.entries) {
    test(sample.key, () {
      final row = parseVoice(sample.key, now: now)!.single;
      expect(row.transfer, isTrue);
      expect(row.isIn, sample.value);
      expect(row.paisa, 200000);
    });
  }
  for (final e in <String, List<int>>{
    'Aaj maine dedh hazaar ka petrol dalwaya, 500 ki sabzi li aur 200 ki chai pi.':
        [150000, 50000, 20000],
    'Dhai sau ki chai aur do hazaar ka petrol liya': [25000, 200000],
    'آج پانچ سو روپے کا دودھ لیا': [50000],
    'آج میں نے ڈیڑھ ہزار کا پیٹرول ڈلوایا، ۵۰۰ کی سبزی لی اور ۲۰۰ کی چائے پی۔':
        [150000, 50000, 20000],
    'ڈھائی سو کی چائے اور دو ہزار کا پیٹرول لیا': [25000, 200000],
    'Aaj paanch sau rupay ka doodh liya': [50000],
    'I spent one thousand five hundred on petrol and two hundred and fifty on tea':
        [150000, 25000],
    'Rs. 1,250.75 groceries': [125075],
    'ساڑھے تین ہزار کا دودھ': [350000],
    'paunay teen hazaar shopping': [275000],
    'sawa lakh rent': [12500000],
    'saadhe teen hazaar petrol': [350000],
  }.entries) {
    test(e.key, () {
      final rows = parseVoice(e.key, now: now)!;
      expect(rows.map((e) => e.paisa), e.value);
      expect(rows.every((e) => !e.isIn), isTrue);
    });
  }
  test('income and relative dates', () {
    final r = parseVoice('kal salary 80 hazaar mili', now: now)!.single;
    expect(r.isIn, true);
    expect(r.date, DateTime(2025, 12, 31));
    expect(r.kind, 'salaries');
    expect(r.paisa, 8000000);
  });
  test('reject incomplete or ambiguous batches', () {
    for (final s in [
      'milk',
      '500',
      '500 milk and tea',
      'milk 2 litre 400',
      'tomorrow 500 food',
      'Ali 500 udhaar',
      'Ali ko 500 udhaar dunga',
      '-500 milk',
      '0 tea',
      '500.999 tea',
    ]) {
      expect(parseVoice(s, now: now), isNull, reason: s);
    }
  });
  test('keeps the clear parts and lists the unclear ones', () {
    final r = parseVoiceAll('500 milk and tea, kal 300 sabzi', now: now);
    expect(r.entries.map((e) => e.paisa), [50000, 30000]);
    expect(r.entries.last.date, DateTime(2025, 12, 31));
    expect(r.unclear, ['tea']);
    expect(parseVoice('500 milk and tea', now: now), isNull);
    final lines = parseVoiceAll('doodh 300\nsabzi 450', now: now);
    expect(lines.entries.length, 2);
    expect(lines.unclear, isEmpty);
  });
  test('udhaar already given or taken is a person entry', () {
    for (final (said, isIn) in [
      ('Ali ko 500 udhaar diye', false),
      ('ali ko 500 qarz diya', false),
      ('Ali se 500 udhaar liye', true),
      ('علی کو 500 ادھار دیے', false),
      ('علی سے پانچ سو ادھار لیے', true),
      ('lent 500 to Ali', false),
      ('borrowed 500 from Ali', true),
    ]) {
      final r = parseVoice(said, now: now)!.single;
      expect(r.transfer, true, reason: said);
      expect(r.isIn, isIn, reason: said);
      expect(r.paisa, 50000, reason: said);
      expect(r.item, anyOf('ali', 'علی'), reason: said);
    }
  });
  test('a long spoken sentence without commas becomes several entries', () {
    final r = parseVoiceAll(
      'okay so I have given 5000 to awais in my monthly budget '
      'I spend 500 rupees on milk',
      now: now,
    );
    expect(r.unclear, isEmpty);
    expect(r.entries.length, 2);
    expect(r.entries[0].transfer, true);
    expect(r.entries[0].isIn, false);
    expect(r.entries[0].item, 'awais');
    expect(r.entries[0].paisa, 500000);
    expect(r.entries[1].transfer, false);
    expect(r.entries[1].item, 'milk');
    expect(r.entries[1].paisa, 50000);
    expect(r.entries[1].kind, 'milk');
  });
}
