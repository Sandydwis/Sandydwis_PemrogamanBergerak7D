import 'transaction_period.dart';
import 'dart:convert';

enum EntryKind { income, expense }

enum WalletKind { general, cash, bank, ewallet }

class LedgerWallet {
  const LedgerWallet(this.id, this.label, this.kind);

  static const general = LedgerWallet('general', 'Umum', WalletKind.general);
  static const cash = LedgerWallet('cash', 'Tunai', WalletKind.cash);
  static const bank = LedgerWallet('bank', 'Rekening', WalletKind.bank);
  static const ewallet = LedgerWallet(
    'ewallet',
    'E-wallet',
    WalletKind.ewallet,
  );
  static const values = [cash, bank, ewallet, general];

  final String id;
  final String label;
  final WalletKind kind;

  static LedgerWallet fromValue(Object? value) =>
      values.firstWhere((wallet) => wallet.id == value, orElse: () => general);

  @override
  bool operator ==(Object other) => other is LedgerWallet && id == other.id;

  @override
  int get hashCode => id.hashCode;
}

class ReceiptItem {
  const ReceiptItem(this.label, this.quantity, this.unitPrice);

  final String label;
  final int quantity;
  final int unitPrice;
  int get total => quantity * unitPrice;

  Map<String, Object> toMap() => {
    'label': label,
    'quantity': quantity,
    'unit_price': unitPrice,
  };

  factory ReceiptItem.fromMap(Map<String, dynamic> map) => ReceiptItem(
    map['label'] as String,
    map['quantity'] as int,
    map['unit_price'] as int,
  );
}

const expenseCategories = [
  'Makan & Minum',
  'Belanja',
  'Transportasi',
  'Tagihan',
  'Kesehatan',
  'Pendidikan',
  'Hiburan',
  'Lainnya',
];
const incomeCategories = ['Gaji', 'Uang Saku', 'Hadiah', 'Lainnya'];

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.kind,
    required this.amount,
    required this.category,
    required this.date,
    this.note = '',
    this.merchant = '',
    this.address = '',
    this.receiptHash,
    this.wallet = LedgerWallet.general,
    this.items = const [],
  });
  final String id;
  final EntryKind kind;
  final int amount;
  final String category;
  final DateTime date;
  final String note;
  final String merchant;
  final String address;
  final String? receiptHash;
  final LedgerWallet wallet;
  final List<ReceiptItem> items;

  void validate() {
    if (items.length > 100 ||
        items.any(
          (item) =>
              item.label.trim().isEmpty ||
              item.label.length > 100 ||
              item.quantity < 1 ||
              item.quantity > 999 ||
              item.unitPrice < 1 ||
              item.unitPrice > 9000000000000,
        )) {
      throw const FormatException('Periksa nama, jumlah, dan harga item nota.');
    }
    if (id.isEmpty || amount <= 0 || amount > 9000000000000) {
      throw const FormatException(
        'Nominal harus Rp1 sampai Rp9.000.000.000.000.',
      );
    }
    if (!(kind == EntryKind.income ? incomeCategories : expenseCategories)
        .contains(category)) {
      throw const FormatException('Pilih kategori yang sesuai.');
    }
    if (date.year < 2000 || date.year > 2100) {
      throw const FormatException('Tanggal tidak valid.');
    }
    if (note.length > 500 || merchant.length > 100 || address.length > 250) {
      throw const FormatException('Keterangan terlalu panjang.');
    }
    if (receiptHash != null &&
        (kind != EntryKind.expense ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(receiptHash!))) {
      throw const FormatException('Referensi nota tidak valid.');
    }
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'kind': kind.name,
    'amount': amount,
    'category': category,
    'date': dayKey(date),
    'note': note.trim(),
    'merchant': merchant.trim(),
    if (address.isNotEmpty) 'address': address.trim(),
    'receipt_hash': receiptHash,
    'wallet': wallet.id,
    if (items.isNotEmpty)
      'receipt_items': items.map((item) => item.toMap()).toList(),
  };
  factory LedgerEntry.fromMap(Map<String, Object?> m, {LedgerWallet? wallet}) =>
      LedgerEntry(
        id: m['id'] as String,
        kind: EntryKind.values.byName(m['kind'] as String),
        amount: m['amount'] as int,
        category: m['category'] as String,
        date: DateTime.parse(m['date'] as String),
        note: m['note'] as String,
        merchant: m['merchant'] as String,
        address: m['address'] as String? ?? '',
        receiptHash: m['receipt_hash'] as String?,
        wallet: wallet ?? LedgerWallet.fromValue(m['wallet']),
        items: ((m['receipt_items'] as List?) ?? const [])
            .map(
              (item) =>
                  ReceiptItem.fromMap(Map<String, dynamic>.from(item as Map)),
            )
            .toList(growable: false),
      );
}

class LedgerSummary {
  LedgerSummary(Iterable<LedgerEntry> entries) {
    for (final e in entries) {
      if (e.kind == EntryKind.income) {
        income += e.amount;
      } else {
        expense += e.amount;
        categories.update(
          e.category,
          (v) => v + e.amount,
          ifAbsent: () => e.amount,
        );
      }
    }
  }
  int income = 0;
  int expense = 0;
  int get balance => income - expense;
  final Map<String, int> categories = {};
}

List<LedgerEntry> filterEntries(
  Iterable<LedgerEntry> entries, {
  DateTime? month,
  TransactionPeriod? period,
  EntryKind? kind,
  LedgerWallet? wallet,
  String? category,
  String search = '',
}) {
  final q = search.trim().toLowerCase();
  return entries
      .where(
        (e) =>
            (month == null ||
                (e.date.year == month.year && e.date.month == month.month)) &&
            (period == null || period.contains(e.date)) &&
            (kind == null || e.kind == kind) &&
            (wallet == null || e.wallet == wallet) &&
            (category == null || e.category == category) &&
            (q.isEmpty ||
                '${e.category} ${e.note} ${e.merchant}'.toLowerCase().contains(
                  q,
                )),
      )
      .toList();
}

String exportCsv(Iterable<LedgerEntry> entries) {
  String cell(Object? s) => '"${'$s'.replaceAll('"', '""')}"';
  // Prefix text fields that could be interpreted as spreadsheet formulas.
  String safe(String s) => RegExp(r'^[=+@\-\t\r]').hasMatch(s) ? "'$s" : s;
  return [
    'tanggal,jenis,kategori,nominal,toko,catatan,dompet',
    ...entries.map(
      (e) => [
        dayKey(e.date),
        e.kind.name,
        safe(e.category),
        e.amount,
        safe(e.merchant),
        safe(e.note),
        safe(e.wallet.label),
      ].map(cell).join(','),
    ),
  ].join('\r\n');
}

String exportJson(
  Iterable<LedgerEntry> entries, {
  Iterable<LedgerWallet> wallets = const [],
}) => const JsonEncoder.withIndent('  ').convert({
  'schema': 1,
  'application': 'MoneyBook Personal',
  'entries': entries.map((e) => e.toMap()).toList(),
  if (wallets.isNotEmpty)
    'wallets': wallets
        .map(
          (wallet) => {
            'id': wallet.id,
            'label': wallet.label,
            'kind': wallet.kind.name,
          },
        )
        .toList(),
});
