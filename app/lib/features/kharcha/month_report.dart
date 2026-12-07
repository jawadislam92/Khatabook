import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/money.dart';
import '../../core/utils/pdf_fonts.dart';
import '../../l10n/app_localizations.dart';
import '../ledger/ledger_models.dart';
import '../ledger/ledger_repository.dart';
import 'kharcha_labels.dart';
import 'kharcha_models.dart';
import 'kharcha_repository.dart';

/// What one person had this month: things bought for them, money they paid
/// back, and what they owe now in total.
class PersonMonth {
  const PersonMonth({
    required this.party,
    required this.bought,
    required this.paidBackPaisa,
    required this.owesPaisa,
  });
  final Party party;
  final List<Entry> bought;
  final int paidBackPaisa;

  /// Positive: they owe. Negative: you owe them.
  final int owesPaisa;
  int get boughtPaisa => bought.fold(0, (s, e) => s + e.amountPaisa);
}

/// One line of the family book: a house row or a person's entry.
class BookRow {
  BookRow.house(Kharcha k) : house = k, entry = null, party = null;
  BookRow.person(Entry e, Party p) : house = null, entry = e, party = p;

  final Kharcha? house;
  final Entry? entry;
  final Party? party;

  bool get isHouse => house != null;
  String get id => house?.id ?? entry!.id;
  DateTime get date => house?.date ?? entry!.entryDate;
  DateTime get createdAt => house?.createdAt ?? entry!.createdAt;
  int get amountPaisa => house?.amountPaisa ?? entry!.amountPaisa;
  bool get isIn => house?.isIn ?? entry!.direction == EntryDirection.got;
  String? get kind => house != null ? house!.kind : entry!.kind;
  bool get hasReceipt => house?.hasReceipt ?? entry!.hasReceipt;
  String? get createdByName =>
      house != null ? house!.createdByName : entry!.createdByName;

  /// What the line is about: the item, or the person's note.
  String get title {
    if (house != null) return house!.item;
    final n = entry!.note?.trim();
    return (n == null || n.isEmpty) ? party!.name : n;
  }
}

class MonthReport {
  const MonthReport({
    required this.summary,
    required this.people,
    this.rows = const [],
  });
  final MonthSummary summary;
  final List<PersonMonth> people;

  /// Every house row and person entry of the month, newest first.
  final List<BookRow> rows;
}

/// House rows and person entries of a month in one list, newest first.
List<BookRow> bookRows(
  MonthSummary summary,
  List<Entry> monthEntries,
  List<Party> people,
) {
  final byId = {for (final p in people) p.id: p};
  final out = <BookRow>[
    for (final k in summary.rows) BookRow.house(k),
    for (final e in monthEntries)
      if (_counts(e) && byId.containsKey(e.partyId))
        BookRow.person(e, byId[e.partyId]!),
  ];
  out.sort((a, b) {
    final d = b.date.compareTo(a.date);
    return d != 0 ? d : b.createdAt.compareTo(a.createdAt);
  });
  return out;
}

bool _counts(Entry e) => !e.isVoided && !e.isReversal;

/// Builds the person part of the month from the ledger.
List<PersonMonth> peopleForMonth(
  List<Entry> monthEntries,
  List<PartyBalance> balances,
) {
  final out = <PersonMonth>[];
  for (final pb in balances) {
    final mine = monthEntries
        .where((e) => e.partyId == pb.party.id && _counts(e))
        .toList();
    final bought =
        mine.where((e) => e.direction == EntryDirection.gave).toList()
          ..sort((a, b) => a.entryDate.compareTo(b.entryDate));
    final paid = mine
        .where((e) => e.direction == EntryDirection.got)
        .fold(0, (s, e) => s + e.amountPaisa);
    if (bought.isEmpty && paid == 0 && pb.balancePaisa <= 0) continue;
    out.add(
      PersonMonth(
        party: pb.party,
        bought: bought,
        paidBackPaisa: paid,
        owesPaisa: pb.balancePaisa,
      ),
    );
  }
  out.sort((a, b) => b.owesPaisa.compareTo(a.owesPaisa));
  return out;
}

/// (spaceId, month) → the book for the month plus the people part.
final kharchaReportProvider =
    FutureProvider.family<MonthReport, (String, DateTime)>((ref, key) async {
      final summary = await ref.watch(kharchaMonthProvider(key).future);
      ref.watch(ledgerVersionProvider(key.$1));
      final repo = ref.watch(ledgerRepositoryProvider);
      final m = key.$2;
      final entries = await repo.entriesForSpace(
        key.$1,
        from: m,
        to: DateTime(m.year, m.month + 1, 0),
      );
      final balances = await ref.watch(partyBalancesProvider(key.$1).future);
      final people = [
        for (final pb in balances)
          if (!pb.party.isCustomer) pb,
      ];
      return MonthReport(
        summary: summary,
        people: peopleForMonth(entries, people),
        rows: bookRows(summary, entries, [for (final pb in people) pb.party]),
      );
    });

String _rs(int paisa) => 'Rs ${Money.format(paisa)}';

/// A short message with the month's totals, for WhatsApp or any chat.
String monthMessage(AppLocalizations l, MonthReport r, String spaceName) {
  final s = r.summary;
  final b = StringBuffer()
    ..writeln('${l.kharchaReportTitle}: ${monthName(l, s.month)}')
    ..writeln(spaceName)
    ..writeln();
  if (s.budgetPaisa != null) {
    b.writeln('${l.kharchaBudget}: ${_rs(s.budgetPaisa!)}');
  }
  if (s.inPaisa > 0) b.writeln('${l.kharchaMoneyIn}: ${_rs(s.inPaisa)}');
  b.writeln('${l.kharchaTotalSpent}: ${_rs(s.spentPaisa)}');
  if (s.budgetPaisa != null) {
    b.writeln(
      '${s.over ? l.kharchaOver : l.kharchaLeft}: ${_rs(s.leftPaisa.abs())}',
    );
  }
  final kinds = s.byKind;
  if (kinds.isNotEmpty) {
    b
      ..writeln()
      ..writeln('${l.kharchaByType}:');
    for (final k in kinds) {
      b.writeln('• ${kindLabel(l, k.key)}: ${_rs(k.value)}');
    }
  }
  if (r.people.isNotEmpty) {
    b
      ..writeln()
      ..writeln('${l.kharchaForOthers}:');
    for (final p in r.people) {
      final parts = [
        if (p.boughtPaisa > 0) '${l.kharchaBoughtFor} ${_rs(p.boughtPaisa)}',
        if (p.owesPaisa > 0) '${l.kharchaToReceive} ${_rs(p.owesPaisa)}',
      ];
      if (parts.isEmpty) continue;
      b.writeln('• ${p.party.name}: ${parts.join(', ')}');
    }
  }
  return b.toString().trim();
}

/// The month as a PDF: every row, the totals, types and the people part.
Future<Uint8List> monthPdf({
  required AppLocalizations l,
  required MonthReport report,
  required String spaceName,
  required bool rtl,
}) async {
  final f = await PdfFonts.load();
  final dir = rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  final s = report.summary;
  final teal = PdfColor.fromHex('#0E8C7F');
  const cell = pw.TextStyle(fontSize: 10);
  final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11);
  final dateFmt = DateFormat('d MMM');

  pw.Widget heading(String t) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
    child: f.text(
      t,
      style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
    ),
  );

  pw.Widget line(String a, String b, {bool strong = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        f.text(a, style: strong ? bold : const pw.TextStyle(fontSize: 11)),
        f.text(b, style: strong ? bold : const pw.TextStyle(fontSize: 11)),
      ],
    ),
  );

  pw.Widget table(List<String> headers, List<List<String>> rows) =>
      pw.TableHelper.fromTextArray(
        headers: [
          for (final h in headers)
            f.text(
              h,
              style: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
                fontSize: 10,
              ),
            ),
        ],
        data: [
          for (final r in rows) [for (final c in r) f.text(c, style: cell)],
        ],
        headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#213A5C')),
        cellStyle: cell,
        columnWidths: {
          0: const pw.FlexColumnWidth(1.1),
          1: const pw.FlexColumnWidth(3),
          2: const pw.FlexColumnWidth(1.6),
          3: const pw.FlexColumnWidth(1.4),
        },
        oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
      );

  final ordered = s.rows.toList()
    ..sort((a, b) {
      final d = a.date.compareTo(b.date);
      return d != 0 ? d : a.createdAt.compareTo(b.createdAt);
    });

  final doc = pw.Document(
    theme: f.theme(rtl: rtl),
    title: '${l.kharchaReportTitle} ${monthName(l, s.month)}',
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: dir,
      margin: const pw.EdgeInsets.all(36),
      header: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              f.text(
                '${l.kharchaReportTitle}: ${monthName(l, s.month)}',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                  color: teal,
                ),
              ),
              f.text(
                spaceName,
                style: const pw.TextStyle(
                  fontSize: 11,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Container(height: 1.5, color: teal),
          pw.SizedBox(height: 8),
        ],
      ),
      footer: (ctx) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          f.text(
            l.kharchaGenerated(DateFormat('d MMM yyyy').format(DateTime.now())),
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
          f.text(
            '${ctx.pageNumber} / ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
          ),
        ],
      ),
      build: (ctx) => [
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: PdfColors.grey100,
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            children: [
              if (s.budgetPaisa != null)
                line(l.kharchaBudget, _rs(s.budgetPaisa!)),
              if (s.inPaisa > 0) line(l.kharchaMoneyIn, _rs(s.inPaisa)),
              line(l.kharchaTotalSpent, _rs(s.spentPaisa)),
              if (s.budgetPaisa != null)
                line(
                  s.over ? l.kharchaOver : l.kharchaLeft,
                  _rs(s.leftPaisa.abs()),
                  strong: true,
                ),
            ],
          ),
        ),
        heading(l.kharchaSummary),
        if (ordered.isEmpty)
          f.text(l.kharchaNothing, style: cell)
        else
          table(
            [l.date, l.kharchaItemCol, l.kharchaType, 'Rs'],
            [
              for (final k in ordered)
                [
                  dateFmt.format(k.date),
                  k.item,
                  k.isIn ? l.kharchaMoneyIn : kindLabel(l, k.kind),
                  k.isIn
                      ? '+${Money.format(k.amountPaisa)}'
                      : Money.format(k.amountPaisa),
                ],
            ],
          ),
        if (s.byKind.isNotEmpty) ...[
          heading(l.kharchaByType),
          for (final k in s.byKind) line(kindLabel(l, k.key), _rs(k.value)),
        ],
        if (report.people.isNotEmpty) ...[
          heading(l.kharchaForOthers),
          for (final p in report.people) ...[
            pw.SizedBox(height: 4),
            line(
              p.party.name,
              p.owesPaisa > 0
                  ? '${l.kharchaToReceive}: ${_rs(p.owesPaisa)}'
                  : '',
              strong: true,
            ),
            if (p.bought.isNotEmpty)
              table(
                [l.date, l.kharchaItemCol, '', 'Rs'],
                [
                  for (final e in p.bought)
                    [
                      dateFmt.format(e.entryDate),
                      e.note ?? '',
                      '',
                      Money.format(e.amountPaisa),
                    ],
                ],
              ),
          ],
        ],
      ],
    ),
  );
  return doc.save();
}
