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
  'stock' => l.kindStock,
  'rent' => l.kindRent,
  'salaries' => l.kindSalaries,
  'transport' => l.kindTransport,
  'food' => l.kindFood,
  'stationery' => l.kindStationery,
  'phone' => l.kindPhone,
  'travel' => l.kindTravel,
  'stay' => l.kindStay,
  'tickets' => l.kindTickets,
  'gifts' => l.kindGifts,
  'shopping' => l.kindShopping,
  'health' => l.kindHealth,
  'fun' => l.kindFun,
  'salary' => l.kindSalary,
  'refund' => l.kindRefund,
  null || '' || 'other' => l.kindOther,
  _ => kind,
};

/// "December 2026" in the app language.
String monthName(AppLocalizations l, DateTime m) =>
    DateFormat.yMMMM(l.localeName).format(monthOf(m));

String presetLabel(AppLocalizations l, KindPreset p) => switch (p) {
  KindPreset.home => l.presetHome,
  KindPreset.shop => l.presetShop,
  KindPreset.office => l.presetOffice,
  KindPreset.personal => l.presetPersonal,
  KindPreset.trip => l.presetTrip,
  KindPreset.empty => l.presetEmpty,
};
