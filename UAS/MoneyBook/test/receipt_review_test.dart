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
  test('total berjarak dan tanggal bernama', () {
    final draft = parseReceipt('TOKO SEJAHTERA\nJl Merdeka 10\nTanggal 21 Desember 2026\nTOTAL BAYAR Rp 125 000\nKEMBALIAN 25.000');
    expect(draft.amount, 125000);
    expect(draft.date, DateTime(2026, 12, 21));
    expect(draft.address, 'Jl Merdeka 10');
  });

  test('tabel barang dan total negatif tidak diambil sebagai nominal', () {
    expect(parseReceipt('BARANG QTY HARGA TOTAL\n1000\nTUNAI 2000').amount, isNull);
    expect(parseReceipt('TOTAL -12.000').amount, isNull);
  });

  test('nama hari dan tanggal bukan item belanja', () {
    final draft = parseReceipt('TOKO CONTOH\n21 Desember 2026\nRoti 5.000\nTOTAL 5.000');
    expect(draft.items.single.label, 'Roti');
  });

}
