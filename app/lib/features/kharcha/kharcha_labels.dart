import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import 'kharcha_models.dart';

/// The name shown for a type: built in codes are translated, own types are
/// shown as written.
String kindLabel(AppLocalizations l, String? kind) => switch (kind) {
  'grocery' => l.kindGrocery,
  'vegetables' => l.kindVegetables,
  'milk' => l.kindMilk,
  'meat' => l.kindMeat,
  'bills' => l.kindBills,
  'fuel' => l.kindFuel,
  'medicine' => l.kindMedicine,
  'school' => l.kindSchool,
  'repairs' => l.kindRepairs,
  null || '' || 'other' => l.kindOther,
  _ => kind,
};

/// "December 2026" in the app language.
String monthName(AppLocalizations l, DateTime m) =>
    DateFormat.yMMMM(l.localeName).format(monthOf(m));
