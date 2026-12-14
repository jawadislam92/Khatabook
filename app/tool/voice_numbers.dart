import 'dart:convert';
import 'dart:io';

import 'package:duebook/core/utils/number_words.dart';

// Benchmark prototype. Only rewrite a supported number followed by a scale.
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
final _phrase = RegExp(
  r'(?<![\p{L}\p{M}\d])(' +
      _values.keys.map(RegExp.escape).join('|') +
      r')\s+(' +
      _scales.keys.join('|') +
      r')(?![\p{L}\p{M}\d])',
  caseSensitive: false,
  unicode: true,
);

String normalize(String text) => text
    .replaceAllMapped(
      RegExp('[۰-۹٠-٩]'),
      (m) => (m[0]!.codeUnitAt(0) % 16).toString(),
    )
    .replaceAllMapped(
      _phrase,
      (m) => (_values[m[1]!.toLowerCase()]! * _scales[m[2]!.toLowerCase()]!)
          .toInt()
          .toString(),
    );

void main() {
  const cases = {
    'Aaj maine dedh hazaar ka petrol dalwaya, 500 ki sabzi li aur 200 ki chai pi.':
        [1500, 500, 200],
    'Dhai sau ki chai aur do hazaar ka petrol liya': [250, 2000],
    'آج پانچ سو روپے کا دودھ لیا': [500],
    'آج میں نے ڈیڑھ ہزار کا پیٹرول ڈلوایا، ۵۰۰ کی سبزی لی اور ۲۰۰ کی چائے پی۔':
        [1500, 500, 200],
    'ڈھائی سو کی چائے اور دو ہزار کا پیٹرول لیا': [250, 2000],
    'Aaj paanch sau rupay ka doodh liya': [500],
  };
  final lines = <String>[];
  for (final entry in cases.entries) {
    final line = normalize(entry.key);
    final amounts = RegExp(r'\d+').allMatches(line).map((m) => m[0]).join(',');
    if (amounts != entry.value.join(',')) throw StateError(line);
    lines.add(line);
  }
  stdout.writeln(jsonEncode(lines));
}
