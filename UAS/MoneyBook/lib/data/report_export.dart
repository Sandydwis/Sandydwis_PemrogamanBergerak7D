import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/ledger.dart';
import '../domain/transaction_period.dart';
import '../l10n/language.dart';
import '../presentation/formatters.dart';
import '../presentation/period_filter.dart';

enum ReportFormat { pdf, xlsx }

class ReportExporter {
  static const _channel = MethodChannel('moneybook/report_export');

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> save(
    ReportFormat format,
    TransactionPeriod? period,
    List<LedgerEntry> entries,
  ) async {
    final summary = LedgerSummary(entries);
    final ordered = [...entries]..sort((a, b) => b.date.compareTo(a.date));
    final title = tr("Rekap MoneyBook");
    final dates = transactionPeriodLabel(period);
    final stem = period == null
        ? 'MoneyBook_Semua_Tanggal'
        : 'MoneyBook_${dayKey(period.start)}_${dayKey(period.lastDay)}';
    final headings = [
      tr("Tanggal"),
      tr("Jenis"),
      tr("Kategori"),
      tr("Nominal"),
      tr("Dompet"),
      tr("Toko atau sumber"),
      tr("Catatan"),
    ];
    final totals = [
      (tr("Pemasukan"), summary.income),
      (tr("Pengeluaran"), summary.expense),
      (tr("Selisih"), summary.balance),
    ];
    final categoryTotals = summary.categories.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final rows = [
      for (final entry in ordered)
        <Object>[
          dayKey(entry.date),
          tr(entry.kind == EntryKind.income ? "Pemasukan" : "Pengeluaran"),
          tr(entry.category),
          entry.amount,
          walletLabel(entry.wallet),
          entry.merchant,
          entry.note,
        ],
    ];
    if (format == ReportFormat.pdf) {
      return await _channel.invokeMethod<bool>('savePdf', {
        'name': '$stem.pdf',
        'title': title,
        'period': dates,
        'totals': [for (final (label, value) in totals) '$label  ${money(value)}'],
        'categoryTitle': tr("Pengeluaran per kategori"),
        'categories': [
          for (final entry in categoryTotals) '${tr(entry.key)}  ${money(entry.value)}',
        ],
        'headings': headings,
        'rows': [
          for (final row in rows)
            [
              for (final cell in row) cell is int ? money(cell) : cell.toString(),
            ],
        ],
      }) ?? false;
    }

    final workbook = await compute(_xlsx, <String, List<List<Object>>>{
      'Ringkasan': [
        [title],
        [dates],
        for (final (label, value) in totals) [label, value],
        if (categoryTotals.isNotEmpty) [tr("Pengeluaran per kategori")],
        for (final entry in categoryTotals) [tr(entry.key), entry.value],
      ],
      'Transaksi': [headings, ...rows],
    });
    return await _channel.invokeMethod<bool>('save', {
      'name': '$stem.xlsx',
      'mime': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'bytes': workbook,
    }) ?? false;
  }
}

Uint8List _xlsx(Map<String, List<List<Object>>> sheets) {
  final book = Excel.createExcel();
  book.rename(book.getDefaultSheet()!, sheets.keys.first);
  book.setDefaultSheet(sheets.keys.first);
  for (final entry in sheets.entries) {
    final sheet = book[entry.key];
    for (final row in entry.value) {
      sheet.appendRow([
        for (final value in row)
          if (value is int) IntCellValue(value) else TextCellValue(value.toString()),
      ]);
    }
  }
  final bytes = book.encode();
  if (bytes == null) throw StateError('Excel workbook could not be encoded.');
  return Uint8List.fromList(bytes);
}
