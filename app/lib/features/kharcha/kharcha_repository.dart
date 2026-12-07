import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';
import '../../core/offline/offline_sync.dart';
import 'kharcha_models.dart';

abstract class KharchaRepository {
  /// The budget in force for [month], or null when none is set.
  Future<int?> budget(String spaceId, DateTime month);

  /// Sets the budget from this month on. Null switches the book off.
  Future<void> setBudget(String spaceId, int? amountPaisa);
  Future<List<Kharcha>> month(String spaceId, DateTime month);
  Future<Kharcha> add(String spaceId, KharchaInput input);
  Future<void> edit(String id, KharchaInput input);
  Future<void> delete(String id);

  /// The book's own list of types, in order.
  Future<List<KharchaType>> kinds(String spaceId);
  Future<KharchaType> addKind(String spaceId, String name);
  Future<void> renameKind(KharchaType kind, String name);
  Future<void> removeKind(KharchaType kind);

  /// Fills an empty list with a starting set of built in types.
  Future<void> seedKinds(String spaceId, List<String> codes);

  /// Attaches (or replaces) the invoice or receipt of a row. Online only.
  Future<void> attachReceipt(Kharcha k, ReceiptFile file);
  Future<void> removeReceipt(Kharcha k);

  /// Uploads an invoice for a person entry and returns its storage path.
  Future<String> uploadEntryReceipt(
    String spaceId,
    String entryId,
    ReceiptFile file,
  );
  Future<Uint8List> receiptBytes(String path);
  Stream<void> changes(String spaceId);
}

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String? _clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();

Map<String, dynamic> _fields(KharchaInput i) => {
  'direction': i.isIn ? 'in' : 'out',
  'amount_paisa': i.amountPaisa,
  'entry_date': _date(i.date),
  'item': i.item.trim(),
  'kind': _clean(i.kind),
  'note': _clean(i.note),
};

/// Shows kharcha that is still waiting to be sent in the saved month lists.
Object? kharchaOverlay(String key, Object? data, PendingChange c) {
  if (c.kind != 'kharcha.add') return data;
  final p = c.params;
  final m = monthKey(monthOf(DateTime.parse(p['entry_date'] as String)));
  if (key != 'kharcha:${p['space_id']}:$m') return data;
  final rows = offlineRows(data);
  if (rows.any((r) => r['id'] == p['id'])) return rows;
  return [...rows, p];
}

class SupabaseKharchaRepository implements KharchaRepository {
  SupabaseKharchaRepository(this._c, this._off) {
    _off.registerSender('kharcha.add', _sendAdd, done: isDuplicateKey);
    _off.registerOverlay(kharchaOverlay);
    _off.onSent(() => _local.add('*'));
  }
  final sb.SupabaseClient _c;
  final OfflineSync _off;
  final _local = StreamController<String>.broadcast();

  static const _select = '*, profiles:created_by(display_name)';
  String get _me => _c.auth.currentUser?.id ?? '';

  @override
  Future<int?> budget(String spaceId, DateTime month) async {
    final r = await _off.read(
      'budget:$spaceId:${monthKey(month)}',
      () => _c.rpc(
        'budget_for',
        params: {'p_space': spaceId, 'p_month': _date(month)},
      ),
    );
    return (r as num?)?.toInt();
  }

  @override
  Future<void> setBudget(String spaceId, int? amountPaisa) async {
    await _c.rpc(
      'set_budget',
      params: {'p_space': spaceId, 'p_amount_paisa': amountPaisa},
    );
    _local.add(spaceId);
  }

  @override
  Future<List<Kharcha>> month(String spaceId, DateTime month) async {
    final next = DateTime(month.year, month.month + 1);
    final rows = offlineRows(
      await _off.read(
        'kharcha:$spaceId:${monthKey(month)}',
        () => _c
            .from('kharcha')
            .select(_select)
            .eq('space_id', spaceId)
            .gte('entry_date', _date(month))
            .lt('entry_date', _date(next))
            .isFilter('voided_at', null)
            .order('entry_date', ascending: false)
            .order('created_at', ascending: false),
      ),
    );
    return [for (final r in rows) Kharcha.fromRow(r)];
  }

  @override
  Future<Kharcha> add(String spaceId, KharchaInput input) async {
    final params = {
      'id': const Uuid().v4(),
      'space_id': spaceId,
      ..._fields(input),
      'created_by': _me,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'created_by_name':
          _c.auth.currentUser?.userMetadata?['display_name'] as String?,
      'voided_at': null,
    };
    final k = await _off.write<Kharcha>(
      kind: 'kharcha.add',
      params: params,
      now: () async => Kharcha.fromRow(
        await _c
            .from('kharcha')
            .insert(_insert(params))
            .select(_select)
            .single(),
      ),
      later: () => Kharcha.fromRow(params),
    );
    _local.add(spaceId);
    return k;
  }

  static Map<String, dynamic> _insert(Map<String, dynamic> p) => {
    for (final k in const [
      'id',
      'space_id',
      'direction',
      'amount_paisa',
      'entry_date',
      'item',
      'kind',
      'note',
      'created_by',
    ])
      k: p[k],
  };

  Future<void> _sendAdd(Map<String, dynamic> p) =>
      _c.from('kharcha').insert(_insert(p));

  @override
  Future<void> edit(String id, KharchaInput input) async {
    final r = await _c
        .from('kharcha')
        .update(_fields(input))
        .eq('id', id)
        .select('space_id')
        .single();
    _local.add(r['space_id'] as String);
  }

  @override
  Future<void> delete(String id) async {
    final r = await _c
        .from('kharcha')
        .update({'voided_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id)
        .select('space_id')
        .single();
    _local.add(r['space_id'] as String);
  }

  @override
  Future<List<KharchaType>> kinds(String spaceId) async {
    final rows = offlineRows(
      await _off.read(
        'kharcha_kinds:$spaceId',
        () => _c
            .from('kharcha_kinds')
            .select()
            .eq('space_id', spaceId)
            .order('sort')
            .order('created_at'),
      ),
    );
    return [for (final r in rows) KharchaType.fromRow(r)];
  }

  Future<int> _nextSort(String spaceId) async {
    final r = await _c
        .from('kharcha_kinds')
        .select('sort')
        .eq('space_id', spaceId)
        .order('sort', ascending: false)
        .limit(1);
    return r.isEmpty ? 1 : ((r.first['sort'] as num).toInt() + 1);
  }

  @override
  Future<KharchaType> addKind(String spaceId, String name) async {
    final r = await _c
        .from('kharcha_kinds')
        .insert({
          'space_id': spaceId,
          'name': name.trim(),
          'sort': await _nextSort(spaceId),
          'created_by': _me,
        })
        .select()
        .single();
    _local.add(spaceId);
    return KharchaType.fromRow(r);
  }

  @override
  Future<void> renameKind(KharchaType kind, String name) async {
    await _c.rpc(
      'rename_kharcha_kind',
      params: {'p_id': kind.id, 'p_name': name.trim()},
    );
    _local.add(kind.spaceId);
  }

  @override
  Future<void> removeKind(KharchaType kind) async {
    await _c.from('kharcha_kinds').delete().eq('id', kind.id);
    _local.add(kind.spaceId);
  }

  @override
  Future<void> seedKinds(String spaceId, List<String> codes) async {
    if (codes.isEmpty) return;
    await _c.from('kharcha_kinds').upsert([
      for (var i = 0; i < codes.length; i++)
        {
          'space_id': spaceId,
          'name': codes[i],
          'sort': i + 1,
          'created_by': _me,
        },
    ], ignoreDuplicates: true);
    _local.add(spaceId);
  }

  @override
  Future<void> attachReceipt(Kharcha k, ReceiptFile file) async {
    final path = '${k.spaceId}/${k.id}/${const Uuid().v4()}.${file.ext}';
    final bucket = _c.storage.from('receipts');
    await bucket.uploadBinary(
      path,
      Uint8List.fromList(file.bytes),
      fileOptions: sb.FileOptions(contentType: file.mime),
    );
    await _c.from('kharcha').update({'receipt_path': path}).eq('id', k.id);
    if (k.receiptPath != null) {
      try {
        await bucket.remove([k.receiptPath!]);
      } catch (_) {}
    }
    _local.add(k.spaceId);
  }

  @override
  Future<void> removeReceipt(Kharcha k) async {
    if (k.receiptPath == null) return;
    await _c.from('kharcha').update({'receipt_path': null}).eq('id', k.id);
    try {
      await _c.storage.from('receipts').remove([k.receiptPath!]);
    } catch (_) {}
    _local.add(k.spaceId);
  }

  @override
  Future<String> uploadEntryReceipt(
    String spaceId,
    String entryId,
    ReceiptFile file,
  ) async {
    final path = '$spaceId/e-$entryId/${const Uuid().v4()}.${file.ext}';
    await _c.storage
        .from('receipts')
        .uploadBinary(
          path,
          Uint8List.fromList(file.bytes),
          fileOptions: sb.FileOptions(contentType: file.mime),
        );
    return path;
  }

  @override
  Future<Uint8List> receiptBytes(String path) =>
      _c.storage.from('receipts').download(path);

  @override
  Stream<void> changes(String spaceId) {
    final controller = StreamController<void>.broadcast();
    final sub = _local.stream
        .where((s) => s == '*' || s == spaceId)
        .listen((_) => controller.add(null));
    final filter = sb.PostgresChangeFilter(
      type: sb.PostgresChangeFilterType.eq,
      column: 'space_id',
      value: spaceId,
    );
    final channel = _c
        .channel('kharcha-$spaceId')
        .onPostgresChanges(
          event: sb.PostgresChangeEvent.all,
          schema: 'public',
          table: 'kharcha',
          filter: filter,
          callback: (_) => controller.add(null),
        )
        .onPostgresChanges(
          event: sb.PostgresChangeEvent.all,
          schema: 'public',
          table: 'budgets',
          filter: filter,
          callback: (_) => controller.add(null),
        )
        .onPostgresChanges(
          event: sb.PostgresChangeEvent.all,
          schema: 'public',
          table: 'kharcha_kinds',
          filter: filter,
          callback: (_) => controller.add(null),
        )
        .subscribe();
    controller.onCancel = () {
      sub.cancel();
      _c.removeChannel(channel);
    };
    return controller.stream;
  }
}

/// In memory, with a sample month in the preview family group.
class PreviewKharchaRepository implements KharchaRepository {
  PreviewKharchaRepository() {
    final now = DateTime.now();
    _budgets['f'] = {monthKey(DateTime(now.year, now.month - 1)): 10000000};
    var n = 0;
    void add(
      int day,
      String item,
      String kind,
      int rupees, {
      bool isIn = false,
    }) {
      final d = DateTime(now.year, now.month, day.clamp(1, now.day));
      _rows.add(
        Kharcha(
          id: 'k${n++}',
          spaceId: 'f',
          isIn: isIn,
          amountPaisa: rupees * 100,
          date: d,
          item: item,
          kind: kind,
          createdBy: 'preview-user',
          createdByName: 'You',
          createdAt: d,
        ),
      );
    }

    add(1, 'Atta 20 kg', 'grocery', 3200);
    add(1, 'Milk, whole month', 'milk', 9000);
    add(2, 'Electricity bill', 'bills', 14500);
    add(3, 'Sabzi and fruit', 'vegetables', 2400);
    add(3, 'From Ammi', 'other', 5000, isIn: true);
    final home = kindPresets[KindPreset.home]!;
    for (var i = 0; i < home.length; i++) {
      _kinds.add(KharchaType(id: 'h$i', spaceId: 'f', name: home[i], sort: i));
    }
  }

  final _budgets = <String, Map<String, int?>>{};
  final _rows = <Kharcha>[];
  final _changes = StreamController<String>.broadcast();
  var _n = 100;

  @override
  Future<int?> budget(String spaceId, DateTime month) async {
    final b = _budgets[spaceId];
    if (b == null) return null;
    final keys = b.keys.where((k) => k.compareTo(monthKey(month)) <= 0).toList()
      ..sort();
    return keys.isEmpty ? null : b[keys.last];
  }

  @override
  Future<void> setBudget(String spaceId, int? amountPaisa) async {
    (_budgets[spaceId] ??= {})[monthKey(monthOf(DateTime.now()))] = amountPaisa;
    _changes.add(spaceId);
  }

  @override
  Future<List<Kharcha>> month(String spaceId, DateTime month) async => [
    for (final k in _rows)
      if (k.spaceId == spaceId &&
          !k.isVoided &&
          k.date.year == month.year &&
          k.date.month == month.month)
        k,
  ];

  @override
  Future<Kharcha> add(String spaceId, KharchaInput i) async {
    final k = Kharcha(
      id: 'k${_n++}',
      spaceId: spaceId,
      isIn: i.isIn,
      amountPaisa: i.amountPaisa,
      date: i.date,
      item: i.item.trim(),
      kind: _clean(i.kind),
      note: _clean(i.note),
      createdBy: 'preview-user',
      createdByName: 'You',
      createdAt: DateTime.now(),
    );
    _rows.add(k);
    _changes.add(spaceId);
    return k;
  }

  Kharcha _copy(
    Kharcha o,
    KharchaInput i, {
    DateTime? voided,
    String? receipt,
    bool setReceipt = false,
  }) => Kharcha(
    id: o.id,
    spaceId: o.spaceId,
    isIn: i.isIn,
    amountPaisa: i.amountPaisa,
    date: i.date,
    item: i.item.trim(),
    kind: _clean(i.kind),
    note: _clean(i.note),
    createdBy: o.createdBy,
    createdByName: o.createdByName,
    createdAt: o.createdAt,
    voidedAt: voided ?? o.voidedAt,
    receiptPath: setReceipt ? receipt : o.receiptPath,
  );

  KharchaInput _input(Kharcha k) => KharchaInput(
    isIn: k.isIn,
    amountPaisa: k.amountPaisa,
    date: k.date,
    item: k.item,
    kind: k.kind,
    note: k.note,
  );

  @override
  Future<void> edit(String id, KharchaInput input) async {
    final i = _rows.indexWhere((k) => k.id == id);
    if (i < 0) throw StateError('not found');
    _rows[i] = _copy(_rows[i], input);
    _changes.add(_rows[i].spaceId);
  }

  @override
  Future<void> delete(String id) async {
    final i = _rows.indexWhere((k) => k.id == id);
    if (i < 0) throw StateError('not found');
    _rows[i] = _copy(_rows[i], _input(_rows[i]), voided: DateTime.now());
    _changes.add(_rows[i].spaceId);
  }

  final _kinds = <KharchaType>[];
  final _files = <String, Uint8List>{};

  @override
  Future<List<KharchaType>> kinds(String spaceId) async => [
    for (final k in _kinds)
      if (k.spaceId == spaceId) k,
  ]..sort((a, b) => a.sort.compareTo(b.sort));

  @override
  Future<KharchaType> addKind(String spaceId, String name) async {
    final t = name.trim();
    if (_kinds.any(
      (k) => k.spaceId == spaceId && k.name.toLowerCase() == t.toLowerCase(),
    )) {
      throw StateError('duplicate');
    }
    final k = KharchaType(id: 't${_n++}', spaceId: spaceId, name: t, sort: _n);
    _kinds.add(k);
    _changes.add(spaceId);
    return k;
  }

  @override
  Future<void> renameKind(KharchaType kind, String name) async {
    final i = _kinds.indexWhere((k) => k.id == kind.id);
    if (i < 0) throw StateError('not found');
    final old = _kinds[i].name;
    _kinds[i] = KharchaType(
      id: kind.id,
      spaceId: kind.spaceId,
      name: name.trim(),
      sort: kind.sort,
    );
    for (var j = 0; j < _rows.length; j++) {
      final r = _rows[j];
      if (r.spaceId == kind.spaceId && r.kind == old && !r.isVoided) {
        _rows[j] = _copy(
          r,
          KharchaInput(
            isIn: r.isIn,
            amountPaisa: r.amountPaisa,
            date: r.date,
            item: r.item,
            kind: name.trim(),
            note: r.note,
          ),
        );
      }
    }
    _changes.add(kind.spaceId);
  }

  @override
  Future<void> removeKind(KharchaType kind) async {
    _kinds.removeWhere((k) => k.id == kind.id);
    _changes.add(kind.spaceId);
  }

  @override
  Future<void> seedKinds(String spaceId, List<String> codes) async {
    for (var i = 0; i < codes.length; i++) {
      if (_kinds.any((k) => k.spaceId == spaceId && k.name == codes[i])) {
        continue;
      }
      _kinds.add(
        KharchaType(
          id: 't${_n++}',
          spaceId: spaceId,
          name: codes[i],
          sort: i + 1,
        ),
      );
    }
    _changes.add(spaceId);
  }

  void _setReceipt(String id, String? path) {
    final i = _rows.indexWhere((k) => k.id == id);
    if (i < 0) throw StateError('not found');
    _rows[i] = _copy(
      _rows[i],
      _input(_rows[i]),
      receipt: path,
      setReceipt: true,
    );
    _changes.add(_rows[i].spaceId);
  }

  @override
  Future<void> attachReceipt(Kharcha k, ReceiptFile file) async {
    final path = '${k.spaceId}/${k.id}/r${_n++}.${file.ext}';
    _files[path] = Uint8List.fromList(file.bytes);
    _setReceipt(k.id, path);
  }

  @override
  Future<void> removeReceipt(Kharcha k) async => _setReceipt(k.id, null);

  @override
  Future<String> uploadEntryReceipt(
    String spaceId,
    String entryId,
    ReceiptFile file,
  ) async {
    final path = '$spaceId/e-$entryId/r${_n++}.${file.ext}';
    _files[path] = Uint8List.fromList(file.bytes);
    return path;
  }

  @override
  Future<Uint8List> receiptBytes(String path) async {
    final b = _files[path];
    if (b == null) throw StateError('not found');
    return b;
  }

  @override
  Stream<void> changes(String spaceId) =>
      _changes.stream.where((s) => s == '*' || s == spaceId);
}

final kharchaRepositoryProvider = Provider<KharchaRepository>((ref) {
  if (AppConfig.isConfigured) {
    return SupabaseKharchaRepository(
      sb.Supabase.instance.client,
      ref.read(offlineSyncProvider),
    );
  }
  return PreviewKharchaRepository();
});

final kharchaVersionProvider = StreamProvider.family<int, String>((
  ref,
  spaceId,
) {
  var n = 0;
  final controller = StreamController<int>();
  controller.add(0);
  final sub = ref
      .watch(kharchaRepositoryProvider)
      .changes(spaceId)
      .listen((_) => controller.add(++n));
  ref.onDispose(() {
    sub.cancel();
    controller.close();
  });
  return controller.stream;
});

/// (spaceId, month) → the month with its budget and rows.
final kharchaMonthProvider =
    FutureProvider.family<MonthSummary, (String, DateTime)>((ref, key) async {
      ref.watch(kharchaVersionProvider(key.$1));
      final repo = ref.watch(kharchaRepositoryProvider);
      final r = await Future.wait<Object?>([
        repo.budget(key.$1, key.$2),
        repo.month(key.$1, key.$2),
      ]);
      return MonthSummary(
        month: key.$2,
        budgetPaisa: r[0] as int?,
        rows: r[1]! as List<Kharcha>,
      );
    });

/// Whether the book is on for this month (a budget is set).
final kharchaOnProvider = FutureProvider.family<bool, String>((ref, spaceId) {
  ref.watch(kharchaVersionProvider(spaceId));
  return ref
      .watch(kharchaRepositoryProvider)
      .budget(spaceId, monthOf(DateTime.now()))
      .then((b) => b != null);
});

/// The book's own list of types.
final kharchaKindsProvider = FutureProvider.family<List<KharchaType>, String>((
  ref,
  spaceId,
) {
  ref.watch(kharchaVersionProvider(spaceId));
  return ref.watch(kharchaRepositoryProvider).kinds(spaceId);
});
