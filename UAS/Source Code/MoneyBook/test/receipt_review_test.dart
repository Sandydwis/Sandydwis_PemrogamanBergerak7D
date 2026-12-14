import 'package:flutter_test/flutter_test.dart';
import 'package:moneybook_personal/domain/receipt_parser.dart';

void main() {
  test('separates merchant, store address, date label and final total', () {
    final draft = parseReceipt('''
NOTA PENJUALAN
Kedai Contoh
J. Cilik Riwut Km. 7,5 Gang Botol 1    Tgl. 1 Des 2026
BARANG  QTY  HARGA  TOTAL
Nasi goreng 2 x Rp 25.000
Subtotal Rp 50.000
T0TAL BAYAR
Rp 50.000,00
TUNAI Rp 100.000
KEMBALI Rp 50.000
''');
    expect(draft.merchant, 'Kedai Contoh');
    expect(draft.address, 'J. Cilik Riwut Km. 7,5 Gang Botol 1');
    expect(draft.date, DateTime(2026, 12, 1));
    expect(draft.amount, 50000);
    expect(draft.items.single.label, 'Nasi goreng');
  });

  test('flags two plausible final totals for manual review', () {
    final draft = parseReceipt('''
Kedai Contoh
TOTAL 150.000
TOTAL 250.000
''');
    expect(draft.amount, isNull);
    expect(draft.ambiguous, isTrue);
  });
}
