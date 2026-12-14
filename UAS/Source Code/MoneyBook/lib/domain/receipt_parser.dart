import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'ledger.dart';

class ReceiptDraft {
  const ReceiptDraft({
    required this.rawText,
    required this.hash,
    this.merchant = '',
    this.address = '',
    this.amount,
    this.date,
    this.ambiguous = false,
    this.items = const [],
  });
  final String rawText;
  final String hash;
  final String merchant;
  final String address;
  final int? amount;
  final DateTime? date;
  final bool ambiguous;
  final List<ReceiptItem> items;
}

// Whole Indonesian rupiah only. Fractional values require manual confirmation.
int? parseReceiptAmount(String input) {
  var s = input
      .replaceAll(RegExp(r'^rp\.?', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), '');
  if (!RegExp(r'^\d[\d.,]*$').hasMatch(s)) return null;
  if (s.contains(',') && s.contains('.')) {
    final decimal = s.lastIndexOf(',') > s.lastIndexOf('.') ? ',' : '.';
    final split = s.split(decimal);
    if (split.last != '00' || split.length != 2) return null;
    s = split.first.replaceAll(RegExp(r'[.,]'), '');
  } else if (s.contains(',') || s.contains('.')) {
    final separator = s.contains(',') ? ',' : '.';
    final parts = s.split(separator);
    if (parts.length == 2 && parts.last == '00') {
      s = parts.first;
    } else if (parts.first.length <= 3 &&
        parts.skip(1).every((p) => p.length == 3)) {
      s = parts.join();
    } else {
      return null;
    }
  }
  final n = int.tryParse(s);
  return n != null && n > 0 && n <= 9000000000000 ? n : null;
}

DateTime? _validDate(int y, int m, int d) {
  if (y < 2000 || y > 2100) return null;
  final date = DateTime(y, m, d);
  return date.year == y && date.month == m && date.day == d ? date : null;
}

final _addressMarker = RegExp(
  r'^(?:(?:alamats*[:.]?s*)|(?:j(?:l[n]?|[.]?s*l)?[.]|jalan|gang|gg.?)s+)',
  caseSensitive: false,
);
final _addressHints = RegExp(
  r'(?:jalan|km|gang|komplek|kompleks|blok|ruko|kelurahan|kecamatan|kode pos)|(?:rt|rw|no).?s*d',
  caseSensitive: false,
);
final _headingNoise = RegExp(
  r'(?:nota|struk|invoice|kuitansi|receipt|customer|pelanggan|pembeli|tanggal|kasir|telp|telepon|instagram|npwp|terima kasih|alamat|mobiles|myus|browser)|https?://|www.',
  caseSensitive: false,
);
final _dayFirst = RegExp(r'(d{1,2})s*[./-]s*(d{1,2})s*[./-]s*(d{4}|d{2})(?!d)');
final _yearFirst = RegExp(r'(20d{2})s*[-/]s*(d{1,2})s*[-/]s*(d{1,2})(?!d)');
const _months = {
  'jan': 1, 'januari': 1, 'january': 1,
  'feb': 2, 'februari': 2, 'february': 2,
  'mar': 3, 'maret': 3, 'mac': 3, 'march': 3,
  'apr': 4, 'april': 4, 'mei': 5, 'may': 5,
  'jun': 6, 'juni': 6, 'june': 6,
  'jul': 7, 'juli': 7, 'july': 7,
  'agu': 8, 'ags': 8, 'agustus': 8, 'ogos': 8, 'aug': 8, 'august': 8,
  'sep': 9, 'sept': 9, 'september': 9,
  'okt': 10, 'oktober': 10, 'oct': 10, 'october': 10,
  'nov': 11, 'november': 11,
  'des': 12, 'desember': 12, 'disember': 12, 'dec': 12, 'december': 12,
};

DateTime? _readDate(String line) {
  final iso = _yearFirst.firstMatch(line);
  if (iso != null) {
    return _validDate(int.parse(iso[1]!), int.parse(iso[2]!), int.parse(iso[3]!));
  }
  final local = _dayFirst.firstMatch(line);
  final named = RegExp(r'(d{1,2})[s./-]+([a-z]{3,10})[s./-]+(d{4}|d{2})(?!d)',
    caseSensitive: false).firstMatch(line);
  final match = local ?? named;
  if (match == null) return null;
  final month = local != null ? int.parse(match[2]!) : _months[match[2]!.toLowerCase()];
  if (month == null) return null;
  final year = int.parse(match[3]!);
  return _validDate(year < 100 ? 2000 + year : year, month, int.parse(match[1]!));
}

ReceiptDraft parseReceipt(String text) {
  final lines = text.split(RegExp(r'[\r\n]+'))
      .map((s) => s.trim().replaceAll(RegExp(r'[ 	]+'), ' '))
      .where((s) => s.isNotEmpty).toList();
  final normalized = text.toLowerCase().replaceAll(RegExp(r's+'), ' ').trim();
  final dates = <({DateTime day, int score})>[];
  final candidates = <({int amount, int score})>[];
  final amountPattern = RegExp(r'(?:RP.?s*)?d+(?:s*[.,]s*d+)*');
  final totalLabel = RegExp(
    r'(?:SUBs*TOTAL|GRANDs*T[O0]TAL|NETs*T[O0]TAL|T[O0]TALs*(?:BAYAR|BELANJA|PEMBAYARAN|AKHIR)|JUMLAHs*(?:BAYAR|PEMBAYARAN)|T[O0]TAL|JUMLAH)',
  );
  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    final line = raw.toUpperCase();
    final dateLabel = RegExp(r'\b(?:TGL|TANGGAL|DATE)\b').firstMatch(line);
    final excludedDate = RegExp(r'\b(?:BERLAKU|EXPIRED|JATUH TEMPO)\b').hasMatch(line);
    final ordinaryDateLine = !_addressMarker.hasMatch(raw) && !_addressHints.hasMatch(raw);
    final day = excludedDate ? null : dateLabel != null
        ? _readDate(raw.substring(dateLabel.end))
        : ordinaryDateLine ? _readDate(raw) : null;
    if (day != null) {
      final score = dateLabel != null ? 2 : 1;
      dates.add((day: day, score: score));
    }
    if (RegExp(r'(?:SUBs*TOTAL|KEMBALI|KEMBALIAN|TUNAI|CASH|PAJAK|DISKON|DISCOUNT|PPN)|TOTALs*(?:ITEM|QTY|BARANG)').hasMatch(line)) continue;
    final label = totalLabel.firstMatch(line);
    if (label == null || (label[0] == 'JUMLAH' && line.contains('HARGA'))) continue;
    final remainder = line.substring(label.end).trim();
    // Keep the heading in a receipt table from supplying an item-row amount.
    if (remainder.isEmpty &&
        RegExp(r'(?:QTY|HARGA|BARANG|ITEM|SATUAN)').hasMatch(line)) continue;
    final amountsText = remainder.isEmpty && i + 1 < lines.length &&
            RegExp(r'^(?:RP.?s*)?[d.,s]+$', caseSensitive: false).hasMatch(lines[i + 1])
        ? lines[i + 1] : remainder;
    final values = amountPattern.allMatches(amountsText)
        .map((match) => parseReceiptAmount(match[0]!)).whereType<int>().toSet();
    if (values.length != 1) continue;
    final score = switch (label[0]) {
      'TOTAL' || 'T0TAL' => 3,
      'JUMLAH' => 1,
      _ => 5,
    };
    candidates.add((amount: values.single, score: score + (remainder.isEmpty ? 0 : 1)));
  }

  final topTotalScore = candidates.fold(0, (score, item) => item.score > score ? item.score : score);
  final totals = candidates.where((item) => item.score == topTotalScore).map((item) => item.amount).toSet();
  final topDateScore = dates.fold(0, (score, item) => item.score > score ? item.score : score);
  final validDays = dates.where((item) => item.score == topDateScore).map((item) => item.day).toSet();

  String address = '';
  String merchant = '';
  for (final raw in lines.take(10)) {
    // OCR can place a date label from the next column on the address line.
    final header = raw.split(RegExp(r's+(?:TGL.?|TANGGAL|DATE|NO.?s+NOTA)s*[:.]?', caseSensitive: false)).first.trim();
    final isAddress = _addressMarker.hasMatch(header) || _addressHints.hasMatch(header);
    if (isAddress && address.isEmpty) {
      address = header.replaceFirst(RegExp(r'^alamats*[:.]?s*', caseSensitive: false), '').trim();
    }
    if (merchant.isNotEmpty || isAddress || _headingNoise.hasMatch(header) ||
        _readDate(header) != null ||
        !RegExp(r'(?:[a-zA-Z]{4,}|[a-zA-Z]{2,}s+[a-zA-Z]{2,})').hasMatch(header) ||
        RegExp(r'(?:.{2,}|…)$').hasMatch(header) ||
        RegExp(r'(?:harga|jumlah|total|qty|satuan)', caseSensitive: false).hasMatch(header)) continue;
    merchant = header;
  }

  return ReceiptDraft(
    rawText: text,
    hash: sha256.convert(utf8.encode(normalized)).toString(),
    merchant: merchant.length > 100 ? merchant.substring(0, 100) : merchant,
    address: address.length > 250 ? address.substring(0, 250) : address,
    amount: totals.length == 1 ? totals.single : null,
    date: validDays.length == 1 ? validDays.single : null,
    ambiguous: totals.length > 1 || validDays.length > 1,
    items: _readItems(lines, merchant, address),
  );
}

// Common receipt rows such as "Es kopi 2 x 23.000" or "Roti 5.000".
List<ReceiptItem> _readItems(List<String> lines, String merchant, String address) {
  final items = <ReceiptItem>[];
  final pattern = RegExp(
    r'^(.+?[a-zA-Z].*?)\s+(?:(\d{1,3})\s*[x×]\s*)?(?:Rp\.?\s*)?(\d[\d.,]*)$',
    caseSensitive: false,
  );
  for (final line in lines) {
    if (RegExp(
      r'\b(subtotal|total|jumlah|tunai|cash|pajak|ppn|diskon|discount|kembali|bayar|payment|qr|npwp|tel|tanggal|nota|kasir|jl|jalan|trx|ref|jam)\b',
      caseSensitive: false,
    ).hasMatch(line)) {
      if (RegExp(
        r'\b(grand\s*total|total|subtotal)\b',
        caseSensitive: false,
      ).hasMatch(line) && !RegExp(r'\b(?:qty|harga|barang|item|satuan)\b', caseSensitive: false).hasMatch(line)) {
        break;
      }
      continue;
    }
    if (line == merchant || line == address || _addressMarker.hasMatch(line) ||
        _addressHints.hasMatch(line) || _headingNoise.hasMatch(line)) continue;
    final match = pattern.firstMatch(line);
    if (match == null) continue;
    final label = match[1]!.trim();
    final count = int.tryParse(match[2] ?? '1') ?? 1;
    final price = parseReceiptAmount(match[3]!);
    if (label.length <= 100 && count > 0 && price != null) {
      items.add(ReceiptItem(label, count, price));
    }
    if (items.length >= 100) break;
  }
  return items;
}
