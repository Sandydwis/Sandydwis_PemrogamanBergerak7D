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

// Membaca nominal dalam rupiah.
int? parseReceiptAmount(String input) {
  var s = input
      .trim()
      .replaceAll(RegExp(r'^rp\.?', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), '');

  if (!RegExp(r'^\d[\d.,]*$').hasMatch(s)) {
    return null;
  }

  if (s.contains(',') && s.contains('.')) {
    final decimal = s.lastIndexOf(',') > s.lastIndexOf('.') ? ',' : '.';

    final split = s.split(decimal);

    if (split.last != '00' || split.length != 2) {
      return null;
    }

    final thousands = decimal == ',' ? '.' : ',';
    final groups = split.first.split(thousands);

    if (groups.length < 2 ||
        groups.first.length > 3 ||
        groups.skip(1).any((part) => part.length != 3)) {
      return null;
    }

    s = groups.join();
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
  if (y < 2000 || y > 2100) {
    return null;
  }

  final date = DateTime(y, m, d);

  return date.year == y && date.month == m && date.day == d ? date : null;
}

final _addressMarker = RegExp(
  r'^(?:(?:alamat\s*[:.]?\s*)|(?:j(?:l[n]?\.?|\.)|jalan|gang|gg\.?)\s+)',
  caseSensitive: false,
);

final _addressHints = RegExp(
  r'\b(?:jalan|km|gang|komplek|kompleks|blok|ruko|kelurahan|kecamatan|kode pos)\b|\b(?:rt|rw|no)\.?\s*\d',
  caseSensitive: false,
);

// Mencegah nomor telepon menjadi harga barang.
final _phonePattern = RegExp(
  r'\b(?:telp|telepon|phone|whatsapp|wa|sms|call)\b|(?:[0O][0-9OS]{2,4}|\+62)\s*[- ]?\d{3,4}\s*[- ]?\d{3,4}\b',
  caseSensitive: false,
);

final _phoneSuffix = RegExp(
  r'\s+(?:H\s+)?(?:[0O][0-9OS]{2,4}|\+62)\s*[- ]?\d{3,4}\s*[- ]?\d{3,4}\b.*$',
  caseSensitive: false,
);

final _headingNoise = RegExp(
  r'\b(?:nota|struk|invoice|kuitansi|receipt|customer|pelanggan|pembeli|tanggal|kasir|telp|telepon|instagram|npwp|terima kasih|alamat|mobiles|myus|browser|kepada|yth|sedia|layanan konsumen)\b|https?://|\bwww\s*\.',
  caseSensitive: false,
);

final _tableHeading = RegExp(
  r'\b(?:qty|oty|nama barang|harga satuan|satuan|harga|item)\b',
  caseSensitive: false,
);

final _dayFirst = RegExp(
  r'\b(\d{1,2})\s*[./-]\s*(\d{1,2})\s*[./-]\s*(\d{4}|\d{2})(?!\d)',
);

final _yearFirst = RegExp(
  r'\b(20\d{2})\s*[-/]\s*(\d{1,2})\s*[-/]\s*(\d{1,2})(?!\d)',
);

const _months = {
  'jan': 1,
  'januari': 1,
  'january': 1,
  'feb': 2,
  'februari': 2,
  'february': 2,
  'mar': 3,
  'maret': 3,
  'mac': 3,
  'march': 3,
  'apr': 4,
  'april': 4,
  'mei': 5,
  'may': 5,
  'jun': 6,
  'juni': 6,
  'june': 6,
  'jul': 7,
  'juli': 7,
  'july': 7,
  'agu': 8,
  'ags': 8,
  'agustus': 8,
  'ogos': 8,
  'aug': 8,
  'august': 8,
  'sep': 9,
  'sept': 9,
  'september': 9,
  'okt': 10,
  'oktober': 10,
  'oct': 10,
  'october': 10,
  'nov': 11,
  'november': 11,
  'des': 12,
  'desember': 12,
  'disember': 12,
  'dec': 12,
  'december': 12,
};

// Membaca tanggal transaksi.
DateTime? _readDate(String line) {
  final iso = _yearFirst.firstMatch(line);

  if (iso != null) {
    return _validDate(
      int.parse(iso[1]!),
      int.parse(iso[2]!),
      int.parse(iso[3]!),
    );
  }

  final local = _dayFirst.firstMatch(line);

  final named = RegExp(
    r'\b(\d{1,2})[\s./-]+([a-z]{3,10})[\s./-]+(\d{4}|\d{2})(?!\d)',
    caseSensitive: false,
  ).firstMatch(line);

  final match = local ?? named;

  if (match == null) {
    return null;
  }

  final month = local != null
      ? int.parse(match[2]!)
      : _months[match[2]!.toLowerCase()];

  if (month == null) {
    return null;
  }

  final year = int.parse(match[3]!);

  return _validDate(
    year < 100 ? 2000 + year : year,
    month,
    int.parse(match[1]!),
  );
}

// Membersihkan nama toko.
String _cleanMerchant(String input) {
  var merchant = input.trim();

  if (RegExp(r'^4(?=[A-Za-z]).*["”]$').hasMatch(merchant)) {
    merchant = merchant.substring(1);
  }

  merchant = merchant.replaceAll(RegExp(r'^[“”"\[]+|[“”"\]]+$'), '').trim();

  return merchant;
}

// Membersihkan alamat dari label lain
// dan nomor telepon.
String _cleanAddress(String input) {
  var address = input.trim();

  address = address.replaceFirst(
    RegExp(r'^alamat\s*[:.]?\s*', caseSensitive: false),
    '',
  );

  address = address.replaceFirst(
    RegExp(
      r'\s+(?:NOTA\s*NO\.?|NO\.?\s*NOTA|TGL|TANGGAL|DATE|KEPADA|YTH)\b.*$',
      caseSensitive: false,
    ),
    '',
  );

  address = address.replaceFirst(
    RegExp(r'\s+(?:TELP|TELEPON|PHONE|WA|SMS|CALL)\b.*$', caseSensitive: false),
    '',
  );

  address = address.replaceFirst(_phoneSuffix, '');

  return address.replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _isAddressContinuation(String input) {
  final value = _cleanAddress(input);

  return RegExp(
    r'^[A-Z][A-Z .]{2,40}\s*-\s*[A-Z][A-Z .]{2,40}$',
    caseSensitive: false,
  ).hasMatch(value);
}

ReceiptDraft parseReceipt(String text) {
  final lines = text
      .split(RegExp(r'[\r\n]+'))
      .map((s) => s.trim().replaceAll(RegExp(r'[ \t]+'), ' '))
      .where((s) => s.isNotEmpty)
      .toList();

  final normalized = text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  final dates = <({DateTime day, int score})>[];
  final candidates = <({int amount, int score})>[];

  final amountPattern = RegExp(
    r'(?:RP\.?\s*)?(?:\d{1,3}(?: \d{3})+|\d+)(?:\s*[.,]\s*\d+)*',
  );

  final totalLabel = RegExp(
    r'\b(?:SUB\s*TOTAL|GRAND\s*T[O0]TAL|NET\s*T[O0]TAL|T[O0]TAL\s*(?:BAYAR|BELANJA|PEMBAYARAN|AKHIR)|JUMLAH\s*(?:BAYAR|PEMBAYARAN)|T[O0]TAL|JUMLAH)\b',
  );

  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i];
    final line = raw.toUpperCase();

    if (_phonePattern.hasMatch(raw)) {
      continue;
    }

    final dateLabel = RegExp(r'\b(?:TGL|TANGGAL|DATE)\b').firstMatch(line);

    final excludedDate = RegExp(r'\b(?:BERLAKU|EXPIRED|JATUH TEMPO)\b')
        .hasMatch(line);

    final ordinaryDateLine =
        !_addressMarker.hasMatch(raw) && !_addressHints.hasMatch(raw);

    final day = excludedDate
        ? null
        : dateLabel != null
        ? _readDate(raw.substring(dateLabel.end))
        : ordinaryDateLine
        ? _readDate(raw)
        : null;

    if (day != null) {
      dates.add((day: day, score: dateLabel != null ? 2 : 1));
    }

    // Abaikan uang tunai, kembalian dan subtotal.
    if (RegExp(
      r'^(?:SUB\s*T[O0]TAL|KEMBALI|KEMBALIAN|TUNAI|CASH|PAJAK|DISKON|DISCOUNT|PPN)\b|T[O0]TAL\s*(?:ITEM|QTY|BARANG)',
    ).hasMatch(line)) {
      continue;
    }

    final label = totalLabel.firstMatch(line);

    if (label == null || (label[0] == 'JUMLAH' && line.contains('HARGA'))) {
      continue;
    }

    if (label.start > 0 &&
        !RegExp(r'^\W*$').hasMatch(line.substring(0, label.start))) {
      continue;
    }

    final remainder = line.substring(label.end).trim();

    if (remainder.isEmpty && _tableHeading.hasMatch(line)) {
      continue;
    }

    // JUMLAH sebagai judul tabel bukan total transaksi.
    if (label[0] == 'JUMLAH' && remainder.isEmpty) {
      final start = i >= 4 ? i - 4 : 0;

      final end = i + 3 < lines.length ? i + 3 : lines.length - 1;

      if (lines
          .sublist(start, end + 1)
          .any((value) => _tableHeading.hasMatch(value))) {
        continue;
      }
    }

    final amountsText =
        remainder.isEmpty &&
            i + 1 < lines.length &&
            RegExp(
              r'^(?:RP\.?\s*)?[\d.,\s]+$',
              caseSensitive: false,
            ).hasMatch(lines[i + 1])
        ? lines[i + 1]
        : remainder;

    if (_phonePattern.hasMatch(amountsText) ||
        RegExp(r'-\s*(?:RP\.?\s*)?\d').hasMatch(amountsText)) {
      continue;
    }

    final matches = amountPattern.allMatches(amountsText).toList();

    if (matches.length != 1) {
      continue;
    }

    final value = parseReceiptAmount(matches.single[0]!);

    if (value == null) {
      continue;
    }

    final score = switch (label[0]) {
      'TOTAL' || 'T0TAL' => 3,
      'JUMLAH' => 1,
      _ => 5,
    };

    candidates.add((amount: value, score: score + (remainder.isEmpty ? 0 : 1)));
  }

  final topTotalScore = candidates.fold(
    0,
    (score, item) => item.score > score ? item.score : score,
  );

  final totals = candidates
      .where((item) => item.score == topTotalScore)
      .map((item) => item.amount)
      .toSet();

  final topDateScore = dates.fold(
    0,
    (score, item) => item.score > score ? item.score : score,
  );

  final validDays = dates
      .where((item) => item.score == topDateScore)
      .map((item) => item.day)
      .toSet();

  String address = '';
  String merchant = '';

  final merchantCandidates = <({String name, int score})>[];

  final headerCount = lines.length < 10 ? lines.length : 10;

  for (var i = 0; i < headerCount; i++) {
    final raw = lines[i];

    final header = raw
        .split(
          RegExp(
            r'\s+(?:TGL\.?|TANGGAL|DATE|NO\.?\s+NOTA)\s*[:.]?',
            caseSensitive: false,
          ),
        )
        .first
        .trim();

    final isAddress =
        _addressMarker.hasMatch(header) || _addressHints.hasMatch(header);

    if (isAddress && address.isEmpty) {
      address = _cleanAddress(header);

      if (i + 1 < lines.length && _isAddressContinuation(lines[i + 1])) {
        final continuation = _cleanAddress(lines[i + 1]);

        if (!address.contains(continuation)) {
          address = '$address, $continuation';
        }
      }
    }

    if (isAddress ||
        _phonePattern.hasMatch(header) ||
        _headingNoise.hasMatch(header) ||
        _readDate(header) != null ||
        RegExp(
          r'^(?:TOKO|T U A N|TUAN|SEDIA|KEPADA)$',
          caseSensitive: false,
        ).hasMatch(header) ||
        !RegExp(r'(?:[a-zA-Z]{4,}|[a-zA-Z]{2,}\s+[a-zA-Z]{2,})')
            .hasMatch(header) ||
        RegExp(r'(?:\.{2,}|…)$').hasMatch(header) ||
        _tableHeading.hasMatch(header) ||
        RegExp(
          r'\b(?:jumlah|total)\b',
          caseSensitive: false,
        ).hasMatch(header)) {
      continue;
    }

    final cleaned = _cleanMerchant(header);

    if (cleaned.isEmpty) {
      continue;
    }

    var score = 1;

    if (RegExp(r'["“”]').hasMatch(header)) {
      score += 3;
    }

    if (RegExp(r'^TOKO\s+', caseSensitive: false).hasMatch(header)) {
      score += 2;
    }

    merchantCandidates.add((name: cleaned, score: score));
  }

  if (merchantCandidates.isNotEmpty) {
    var best = merchantCandidates.first;

    for (final candidate in merchantCandidates.skip(1)) {
      if (candidate.score > best.score) {
        best = candidate;
      }
    }

    merchant = best.name;
  }

  final items = _readItems(lines, merchant, address);

  return ReceiptDraft(
    rawText: text,
    hash: sha256.convert(utf8.encode(normalized)).toString(),
    merchant: merchant.length > 100 ? merchant.substring(0, 100) : merchant,
    address: address.length > 250 ? address.substring(0, 250) : address,
    amount: totals.length == 1 ? totals.single : null,
    date: validDays.length == 1 ? validDays.single : null,
    ambiguous: totals.length > 1 || validDays.length > 1,
    items: items,
  );
}

// Memperbaiki spasi pada format harga.
// Contoh: 8, 500 menjadi 8,500.
String _normalizeItemPrices(String line) {
  return line.replaceAllMapped(
    RegExp(r'\s*([.,])\s*(?=\d{3}(?!\d))'),
    (match) => match[1]!,
  );
}

// Membaca barang, jumlah dan harga.
List<ReceiptItem> _readItems(
  List<String> lines,
  String merchant,
  String address,
) {
  final structuredItems = <ReceiptItem>[];
  final simpleItems = <ReceiptItem>[];

  // Format barang, qty, harga satuan, total.
  // Contoh: ROTI 4 4500 18,000.
  final structuredPattern = RegExp(
    r'^(.+?[a-zA-Z].*?)\s+(\d{1,3})\s+(?:RP\.?\s*)?(\d[\d.,]*)\s+(?:RP\.?\s*)?(\d[\d.,]*)$',
    caseSensitive: false,
  );

  // Format struk sederhana.
  final simplePattern = RegExp(
    r'^(.+?[a-zA-Z].*?)\s+(?:(\d{1,3})\s*[x×]\s*)?(?:Rp\.?\s*)?(\d[\d.,]*)$',
    caseSensitive: false,
  );

  for (final raw in lines) {
    if (_phonePattern.hasMatch(raw) || _tableHeading.hasMatch(raw)) {
      continue;
    }

    if (RegExp(
      r'\b(sub\s*t[o0]tal|t[o0]tal|jumlah|tunai|cash|pajak|ppn|diskon|discount|kembali|bayar|payment|qr|npwp|tel|tanggal|nota|kasir|jl|jalan|trx|ref|jam)\b',
      caseSensitive: false,
    ).hasMatch(raw)) {
      if (RegExp(
            r'\b(grand\s*t[o0]tal|t[o0]tal|sub\s*t[o0]tal)\b',
            caseSensitive: false,
          ).hasMatch(raw) &&
          !_tableHeading.hasMatch(raw)) {
        break;
      }

      continue;
    }

    if (_readDate(raw) != null ||
        raw == merchant ||
        _cleanMerchant(raw) == merchant ||
        raw == address ||
        _addressMarker.hasMatch(raw) ||
        _addressHints.hasMatch(raw) ||
        _isAddressContinuation(raw) ||
        _headingNoise.hasMatch(raw)) {
      continue;
    }

    final line = _normalizeItemPrices(raw);

    final structuredMatch = structuredPattern.firstMatch(line);

    if (structuredMatch != null) {
      final label = structuredMatch[1]!.trim();

      final qty = int.tryParse(structuredMatch[2]!);

      final unitPrice = parseReceiptAmount(structuredMatch[3]!);

      final total = parseReceiptAmount(structuredMatch[4]!);

      if (qty != null &&
          qty > 0 &&
          unitPrice != null &&
          total != null &&
          qty * unitPrice == total &&
          label.length <= 100) {
        var item = ReceiptItem(label, qty, total);

        // Menyesuaikan dengan model ReceiptItem
        // jika properti total dihitung dari harga satuan.
        if (item.total != total) {
          item = ReceiptItem(label, qty, unitPrice);
        }

        if (item.total == total) {
          structuredItems.add(item);
        }
      }

      continue;
    }

    final match = simplePattern.firstMatch(line);

    if (match == null) {
      continue;
    }

    final label = match[1]!.trim();

    final count = int.tryParse(match[2] ?? '1') ?? 1;

    final price = parseReceiptAmount(match[3]!);

    if (label.length <= 100 &&
        count > 0 &&
        price != null &&
        !_phonePattern.hasMatch(label)) {
      simpleItems.add(ReceiptItem(label, count, price));
    }

    if (structuredItems.length + simpleItems.length >= 100) {
      break;
    }
  }

  // Utamakan hasil tabel yang telah divalidasi
  // dengan perhitungan qty × harga satuan.
  return structuredItems.isNotEmpty ? structuredItems : simpleItems;
}
