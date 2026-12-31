// Monthly kharcha book: house spending against a monthly budget. Money is
// always integer paisa.

/// Built in types. Stored by code so each person reads them in their own
/// language; anything else is the person's own text.
const kharchaKinds = [
  'grocery',
  'vegetables',
  'milk',
  'meat',
  'bills',
  'fuel',
  'medicine',
  'school',
  'repairs',
  'stock',
  'rent',
  'salaries',
  'transport',
  'food',
  'stationery',
  'phone',
  'travel',
  'stay',
  'tickets',
  'gifts',
  'shopping',
  'health',
  'fun',
  'other',
];

/// Starting lists offered when a book's type list is empty.
enum KindPreset { home, shop, office, personal, trip, empty }

const kindPresets = <KindPreset, List<String>>{
  KindPreset.home: [
    'grocery',
    'vegetables',
    'milk',
    'meat',
    'bills',
    'fuel',
    'medicine',
    'school',
    'repairs',
    'other',
  ],
  KindPreset.shop: [
    'stock',
    'rent',
    'bills',
    'salaries',
    'transport',
    'food',
    'repairs',
    'other',
  ],
  KindPreset.office: [
    'rent',
    'salaries',
    'bills',
    'phone',
    'stationery',
    'travel',
    'food',
    'other',
  ],
  KindPreset.personal: [
    'food',
    'shopping',
    'transport',
    'bills',
    'health',
    'fun',
    'gifts',
    'other',
  ],
  KindPreset.trip: [
    'travel',
    'stay',
    'food',
    'tickets',
    'shopping',
    'gifts',
    'other',
  ],
  KindPreset.empty: [],
};

/// One type in a book's own list.
class KharchaType {
  const KharchaType({
    required this.id,
    required this.spaceId,
    required this.name,
    this.sort = 0,
  });
  final String id;
  final String spaceId;

  /// A built in code or the person's own text.
  final String name;
  final int sort;

  factory KharchaType.fromRow(Map<String, dynamic> r) => KharchaType(
    id: r['id'] as String,
    spaceId: r['space_id'] as String,
    name: r['name'] as String,
    sort: (r['sort'] as num?)?.toInt() ?? 0,
  );
}

/// An invoice or receipt picked on the phone, waiting to be attached.
class ReceiptFile {
  const ReceiptFile({required this.bytes, required this.name});
  final List<int> bytes;
  final String name;

  bool get isPdf => name.toLowerCase().endsWith('.pdf');
  String get ext => isPdf ? 'pdf' : 'jpg';
  String get mime => isPdf ? 'application/pdf' : 'image/jpeg';
}

class Kharcha {
  const Kharcha({
    required this.id,
    required this.spaceId,
    required this.isIn,
    required this.amountPaisa,
    required this.date,
    required this.item,
    required this.createdBy,
    required this.createdAt,
    this.kind,
    this.note,
    this.createdByName,
    this.voidedAt,
    this.receiptPath,
  });

  final String id;
  final String spaceId;

  /// Money that came in for the house (Paisa aaya). Otherwise spent.
  final bool isIn;
  final int amountPaisa;
  final DateTime date;
  final String item;
  final String? kind;
  final String? note;
  final String createdBy;
  final String? createdByName;
  final DateTime createdAt;
  final DateTime? voidedAt;

  /// Storage path of the attached invoice or receipt, if any.
  final String? receiptPath;
  bool get hasReceipt => receiptPath != null;
  bool get receiptIsPdf => receiptPath?.toLowerCase().endsWith('.pdf') ?? false;

  bool get isVoided => voidedAt != null;

  factory Kharcha.fromRow(Map<String, dynamic> r) => Kharcha(
    id: r['id'] as String,
    spaceId: r['space_id'] as String,
    isIn: r['direction'] == 'in',
    amountPaisa: (r['amount_paisa'] as num).toInt(),
    date: DateTime.parse(r['entry_date'] as String),
    item: r['item'] as String,
    kind: r['kind'] as String?,
    note: r['note'] as String?,
    createdBy: r['created_by'] as String,
    createdByName:
        ((r['profiles'] as Map?)?['display_name'] ?? r['created_by_name'])
            as String?,
    createdAt: DateTime.parse(r['created_at'] as String),
    voidedAt: r['voided_at'] == null
        ? null
        : DateTime.parse(r['voided_at'] as String),
    receiptPath: r['receipt_path'] as String?,
  );
}

/// Amount typed on the pad ("1250.5") to paisa. Null when it is not a number.
int? paisaFromTyped(String s) {
  final m = RegExp(r'^(\d{0,9})(?:\.(\d{0,2}))?$').firstMatch(s);
  if (m == null || s.isEmpty || s == '.') return null;
  final rupees = int.tryParse(m.group(1)!.isEmpty ? '0' : m.group(1)!) ?? 0;
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return rupees * 100 + int.parse(frac);
}

/// Paisa back to what the pad shows: 125050 → "1250.5", 125000 → "1250".
String typedFromPaisa(int paisa) {
  final r = paisa ~/ 100;
  final p = paisa % 100;
  if (p == 0) return '$r';
  final f = p.toString().padLeft(2, '0');
  return '$r.${f.endsWith('0') ? f[0] : f}';
}

/// What is being added or changed.
class KharchaInput {
  const KharchaInput({
    required this.isIn,
    required this.amountPaisa,
    required this.date,
    required this.item,
    this.kind,
    this.note,
  });
  final bool isIn;
  final int amountPaisa;
  final DateTime date;
  final String item;
  final String? kind;
  final String? note;
}

/// First day of the month [d] is in.
DateTime monthOf(DateTime d) => DateTime(d.year, d.month);

/// "2026-12" for routes and cache keys.
String monthKey(DateTime m) =>
    '${m.year.toString().padLeft(4, '0')}-${m.month.toString().padLeft(2, '0')}';

DateTime? parseMonthKey(String? s) {
  final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(s ?? '');
  if (m == null) return null;
  final month = int.parse(m.group(2)!);
  if (month < 1 || month > 12) return null;
  return DateTime(int.parse(m.group(1)!), month);
}

/// One month of the book with its totals.
class MonthSummary {
  MonthSummary({
    required this.month,
    required this.budgetPaisa,
    required List<Kharcha> rows,
  }) : rows = rows.where((k) => !k.isVoided).toList()
         ..sort((a, b) {
           final d = b.date.compareTo(a.date);
           return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
         });

  final DateTime month;

  /// Null when no budget is set for this month.
  final int? budgetPaisa;

  /// Newest first, deleted rows left out.
  final List<Kharcha> rows;

  int get spentPaisa =>
      rows.where((k) => !k.isIn).fold(0, (s, k) => s + k.amountPaisa);
  int get inPaisa =>
      rows.where((k) => k.isIn).fold(0, (s, k) => s + k.amountPaisa);

  /// The budget is a spending limit: left is the budget less what was spent.
  /// Money in is shown on its own and does not raise the limit. With no
  /// budget, left is money in less spending.
  int get leftPaisa =>
      budgetPaisa == null ? inPaisa - spentPaisa : budgetPaisa! - spentPaisa;
  bool get over => leftPaisa < 0;

  /// Spent as a share of the budget, in whole percent; null with no budget.
  int? get usedPercent {
    final b = budgetPaisa;
    if (b == null) return null;
    if (b <= 0) return spentPaisa > 0 ? 100 : 0;
    return (spentPaisa * 100 / b).round();
  }

  /// Spending per type, largest first. Rows without a type count as other.
  List<MapEntry<String, int>> get byKind {
    final m = <String, int>{};
    for (final k in rows.where((k) => !k.isIn)) {
      final key = (k.kind == null || k.kind!.trim().isEmpty)
          ? 'other'
          : k.kind!;
      m[key] = (m[key] ?? 0) + k.amountPaisa;
    }
    return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  /// Share of the budget used, 0 to 1, for the bar.
  double get used => ((usedPercent ?? 0) / 100).clamp(0, 1).toDouble();
}
