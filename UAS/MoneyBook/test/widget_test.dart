import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:moneybook_personal/app.dart';
import 'package:moneybook_personal/main.dart' as application;
import 'package:moneybook_personal/l10n/language.dart';
import 'package:moneybook_personal/data/ledger_repository.dart';
import 'package:moneybook_personal/data/receipt_service.dart';
import 'package:moneybook_personal/domain/ledger.dart';
import 'package:moneybook_personal/domain/receipt_parser.dart';

class FakeReceipts implements ReceiptService {
  ReceiptCapture? next;
  bool fail = false;
  @override
  Future<ReceiptCapture?> capture(ReceiptSource source) async {
    if (fail) throw const FormatException('Teks belum terbaca.');
    return next;
  }

  @override
  Future<ReceiptCapture?> recover() async => null;
}

class FailingRepository extends MemoryLedgerRepository {
  @override
  Future<void> save(LedgerEntry entry, {bool allowDuplicate = false}) async {
    throw Exception('disk full');
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  Future<void> open(
    WidgetTester tester,
    LedgerRepository repo,
    FakeReceipts receipts, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MoneyBookApp(repository: repo, receipts: receipts));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester t) async {
    await t.ensureVisible(find.byKey(const Key('save-entry')));
    await t.tap(find.byKey(const Key('save-entry')));
    await t.pumpAndSettle();
  }

  Future<void> menu(WidgetTester tester, String item) async {
    await tester.tap(find.byKey(const Key('main-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('menu-$item')));
    await tester.pumpAndSettle();
  }

  testWidgets('instalasi baru membuka login dan menyediakan reset kata sandi', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await Language.initialize();
    await t.pumpWidget(const application.MoneyBookBootstrap());
    await t.pumpAndSettle();
    expect(find.text('Masuk'), findsOneWidget);
    expect(find.text('Lanjut tanpa akun'), findsNothing);
    expect(find.byKey(const Key('main-menu')), findsNothing);
    await t.tap(find.text('Lupa kata sandi?'));
    await t.pumpAndSettle();
    expect(find.text('Kirim tautan reset'), findsOneWidget);
  });

  testWidgets('bahasa dapat diganti di login dan tersimpan saat dibuka ulang', (
    t,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await Language.initialize();
    await t.pumpWidget(const application.MoneyBookBootstrap());
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Bahasa'));
    await t.pumpAndSettle();
    await t.tap(find.text('English'));
    await t.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await Language.initialize();
    await t.pumpWidget(const application.MoneyBookBootstrap());
    await t.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    await t.tap(find.byTooltip('Language'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bahasa Melayu'));
    await t.pumpAndSettle();
    expect(find.text('Log masuk'), findsOneWidget);
    expect(find.text('Lupa kata laluan?'), findsOneWidget);
    await t.tap(find.byTooltip('Bahasa'));
    await t.pumpAndSettle();
    await t.tap(find.text('Bahasa Indonesia'));
    await t.pumpAndSettle();
    expect(find.text('Masuk'), findsOneWidget);
  });

  testWidgets('foto nota dan transaksi dapat dibuka dari kedua arah', (
    t,
  ) async {
    final repo = MemoryLedgerRepository();
    final image = File('android/app/src/main/res/mipmap-hdpi/ic_launcher.png')
        .readAsBytesSync();
    final entry = LedgerEntry(
      id: 'nota-foto',
      kind: EntryKind.expense,
      amount: 42500,
      category: 'Belanja',
      merchant: 'Toko Nota',
      date: DateTime.now(),
      wallet: LedgerWallet.cash,
    );
    await repo.saveWithReceipt(entry, image);
    await open(t, repo, FakeReceipts());
    await menu(t, 'receiptBook');
    await t.tap(find.text('Toko Nota'));
    await t.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await t.tap(find.text('Lihat transaksi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lihat foto nota'));
    await t.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('beranda putih dengan menu dropdown dan tanpa tab bawah', (
    t,
  ) async {
    await open(t, MemoryLedgerRepository(), FakeReceipts());
    expect(find.text('MoneyBook'), findsOneWidget);
    expect(find.text('Bisnis'), findsNothing);
    expect(find.byType(NavigationDestination), findsNothing);
    await menu(t, 'history');
    expect(find.byKey(const Key('search')), findsOneWidget);
    expect(find.text('Riwayat transaksi'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('ikon mata hanya menyembunyikan tiga nominal Cash Flow', (t) async {
    final repository = MemoryLedgerRepository();
    final now = DateTime.now();
    await repository.save(
      LedgerEntry(
        id: 'income',
        kind: EntryKind.income,
        amount: 8000000,
        date: now,
        category: 'Gaji',
        wallet: LedgerWallet.bank,
      ),
    );
    await repository.save(
      LedgerEntry(
        id: 'expense',
        kind: EntryKind.expense,
        amount: 300000,
        date: now,
        category: 'Belanja',
        wallet: LedgerWallet.bank,
      ),
    );
    await open(t, repository, FakeReceipts());
    final eye = find.byTooltip('Sembunyikan saldo');
    expect(find.text('Saldo dan dompet'), findsNothing);
    await t.tap(eye);
    await t.pumpAndSettle();
    final balance = find.byKey(const Key('dashboard-balance'));
    expect(t.widget<Text>(balance).data, '••••••');
    expect(find.text('••••••'), findsNWidgets(3));
    expect(find.text('Rp8.000.000'), findsNothing);
    expect(find.text('Rp300.000'), findsNothing);
    expect(await repository.readHideBalance(), isTrue);
    // The bank wallet still shows its balance while the Cash Flow panel is hidden.
    final walletBalance = find.text('Rp7.700.000');
    await t.scrollUntilVisible(walletBalance, 150);
    expect(walletBalance, findsOneWidget);
    // Individual history rows are not part of the private balance panel.
    await t.scrollUntilVisible(find.text('−Rp300.000'), 150);
    expect(find.text('−Rp300.000'), findsOneWidget);
    await t.scrollUntilVisible(find.byTooltip('Tampilkan saldo'), -150);
    await t.tap(find.byTooltip('Tampilkan saldo'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(balance).data, 'Rp7.700.000');
    expect(await repository.readHideBalance(), isFalse);
  });

  testWidgets('pemasukan tersimpan dan saldo berubah', (t) async {
    final r = MemoryLedgerRepository();
    await open(t, r, FakeReceipts());
    await t.tap(find.byKey(const Key('add-income')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('amount')), '100000');
    await save(t);
    expect((await r.readAll()).single.kind, EntryKind.income);
    expect(LedgerSummary(await r.readAll()).balance, 100000);
    expect(find.text('Catatan berhasil disimpan.'), findsOneWidget);
  });
  testWidgets('nominal nol ditolak', (t) async {
    final r = MemoryLedgerRepository();
    await open(t, r, FakeReceipts());
    await t.tap(find.byKey(const Key('add-expense')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('amount')), '0');
    await save(t);
    expect(await r.readAll(), isEmpty);
    expect(
      find.text('Masukkan nominal Rp1 sampai Rp9 triliun.'),
      findsOneWidget,
    );
  });
  testWidgets('scan harus dikonfirmasi sebelum menjadi pengeluaran', (t) async {
    final r = MemoryLedgerRepository();
    final f = FakeReceipts()
      ..next = ReceiptCapture(
        parseReceipt('TOKO CONTOH\n23/10/2026\nTOTAL 42500'),
      );
    await open(t, r, f);
    await menu(t, 'scan');
    await t.tap(find.byKey(const Key('scan-camera')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('amount')), findsOneWidget);
    expect(await r.readAll(), isEmpty);
    await save(t);
    expect((await r.readAll()).single.amount, 42500);
    expect((await r.readAll()).single.receiptHash, isNotNull);
  });
  testWidgets('pembatalan pemilih foto tidak membuat transaksi', (t) async {
    final r = MemoryLedgerRepository();
    await open(t, r, FakeReceipts());
    await menu(t, 'scan');
    await t.tap(find.byKey(const Key('scan-gallery')));
    await t.pumpAndSettle();
    expect(await r.readAll(), isEmpty);
    expect(find.byKey(const Key('scan-camera')), findsOneWidget);
  });
  testWidgets('OCR gagal menyediakan coba lagi dan input manual', (t) async {
    final f = FakeReceipts()..fail = true;
    await open(t, MemoryLedgerRepository(), f);
    await menu(t, 'scan');
    await t.tap(find.byKey(const Key('scan-camera')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Foto belum dapat diproses. Periksa akses kamera/foto, lalu coba lagi atau catat manual.'),
      150,
    );
    expect(find.text('Foto belum dapat diproses. Periksa akses kamera/foto, lalu coba lagi atau catat manual.'), findsOneWidget);
    expect(find.text('Coba lagi'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Catat manual'), 200);
    expect(find.text('Catat manual'), findsOneWidget);
  });
  testWidgets('simpan gagal tidak menampilkan sukses', (t) async {
    final r = FailingRepository();
    await open(t, r, FakeReceipts());
    await t.tap(find.byKey(const Key('add-expense')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('amount')), '25000');
    await save(t);
    expect(await r.readAll(), isEmpty);
    expect(
      find.text('Catatan belum tersimpan. Coba lagi; saldo belum berubah.'),
      findsOneWidget,
    );
    expect(find.text('Catatan berhasil disimpan.'), findsNothing);
  });
  testWidgets('tanggal OCR yang tidak terbaca wajib dipilih', (t) async {
    final r = MemoryLedgerRepository();
    final f = FakeReceipts()
      ..next = ReceiptCapture(parseReceipt('TOKO\nTOTAL 25000'));
    await open(t, r, f);
    await menu(t, 'scan');
    await t.tap(find.byKey(const Key('scan-camera')));
    await t.pumpAndSettle();
    await save(t);
    expect(await r.readAll(), isEmpty);
    expect(
      find.text('Tanggal belum terbaca. Pilih tanggal nota terlebih dahulu.'),
      findsOneWidget,
    );
  });
  testWidgets('edit dan hapus melalui riwayat mengubah rekap', (t) async {
    final r = MemoryLedgerRepository();
    await r.save(
      LedgerEntry(
        id: 'e',
        kind: EntryKind.expense,
        amount: 25000,
        category: 'Belanja',
        date: DateTime.now(),
        merchant: 'Toko Contoh',
      ),
    );
    await open(t, r, FakeReceipts());
    await menu(t, 'history');
    await t.tap(find.text('Toko Contoh'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Opsi transaksi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ubah catatan'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('amount')), '30000');
    await save(t);
    expect(LedgerSummary(await r.readAll()).expense, 30000);
    await t.tap(find.byTooltip('Opsi transaksi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hapus catatan'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await t.pumpAndSettle();
    expect(await r.readAll(), isEmpty);
  });
  testWidgets('pencarian riwayat menyaring toko', (t) async {
    final r = MemoryLedgerRepository();
    await r.save(
      LedgerEntry(
        id: 'e',
        kind: EntryKind.expense,
        amount: 25000,
        category: 'Belanja',
        date: DateTime.now(),
        merchant: 'Toko Contoh',
      ),
    );
    await open(t, r, FakeReceipts());
    await menu(t, 'history');
    await t.enterText(find.byKey(const Key('search')), 'tidakada');
    await t.pumpAndSettle();
    expect(find.text('Toko Contoh'), findsNothing);
    expect(find.text('Tidak ada transaksi yang cocok.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('search')), 'contoh');
    await t.pumpAndSettle();
    expect(find.text('Toko Contoh'), findsOneWidget);
  });
  testWidgets(
    'peringatan duplikat tidak menggandakan catatan tanpa persetujuan',
    (t) async {
      final r = MemoryLedgerRepository();
      final d = parseReceipt('TOKO\n23/10/2026\nTOTAL 25000');
      await r.save(
        LedgerEntry(
          id: 'e',
          kind: EntryKind.expense,
          amount: 25000,
          category: 'Belanja',
          date: DateTime.now(),
          receiptHash: d.hash,
        ),
      );
      final f = FakeReceipts()..next = ReceiptCapture(d);
      await open(t, r, f);
      await menu(t, 'scan');
      await t.tap(find.byKey(const Key('scan-camera')));
      await t.pumpAndSettle();
      await save(t);
      expect(find.text('Nota mungkin sudah dicatat'), findsOneWidget);
      expect((await r.readAll()).length, 1);
      await t.tap(find.text('Periksa kembali'));
      await t.pumpAndSettle();
      expect((await r.readAll()).length, 1);
    },
  );
  testWidgets('kembali dari form yang berubah meminta konfirmasi', (t) async {
    await open(t, MemoryLedgerRepository(), FakeReceipts());
    await t.tap(find.byKey(const Key('add-income')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('amount')), '25000');
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Keluar tanpa menyimpan?'), findsOneWidget);
    await t.tap(find.text('Lanjut isi'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('amount')), findsOneWidget);
  });
  testWidgets('simpan anggaran dan hitung sisa dari pengeluaran', (t) async {
    final repository = MemoryLedgerRepository();
    await repository.save(
      LedgerEntry(
        id: 'expense',
        kind: EntryKind.expense,
        amount: 20000,
        category: 'Belanja',
        date: DateTime.now(),
        wallet: LedgerWallet.cash,
      ),
    );
    await open(t, repository, FakeReceipts());
    await menu(t, 'budget');
    await t.tap(find.text('Atur anggaran'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('budget-amount')), '100000');
    await t.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await t.pumpAndSettle();
    expect((await repository.readBudgets()).values.single, 100000);
    expect(find.text('Rp80.000'), findsOneWidget);
  });

  testWidgets('dompet tunai membuka riwayat yang sudah difilter', (t) async {
    final repository = MemoryLedgerRepository();
    for (final wallet in [LedgerWallet.cash, LedgerWallet.bank]) {
      await repository.save(
        LedgerEntry(
          id: wallet.id,
          kind: EntryKind.expense,
          amount: 20000,
          category: 'Belanja',
          date: DateTime.now(),
          merchant: 'Toko ${wallet.label}',
          wallet: wallet,
        ),
      );
    }
    await open(t, repository, FakeReceipts());
    await t.tap(find.text('Tunai'));
    await t.pumpAndSettle();
    expect(find.text('Toko Tunai'), findsOneWidget);
    expect(find.text('Toko Rekening bank'), findsNothing);
  });

  testWidgets('tambah dompet dari tampilan dompet dan buka detailnya', (
    t,
  ) async {
    final repository = MemoryLedgerRepository();
    await open(t, repository, FakeReceipts());
    await menu(t, 'wallets');
    await t.tap(find.text('Tambah dompet'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('wallet-name')), 'Tabungan kuliah');
    await t.tap(find.text('Simpan dompet'));
    await t.pumpAndSettle();
    expect((await repository.readWallets()).last.label, 'Tabungan kuliah');
    await t.tap(find.text('Tabungan kuliah'));
    await t.pumpAndSettle();
    expect(find.text('Saldo tercatat'), findsOneWidget);
  });

  testWidgets('rekap kategori membuka rincian transaksi periode tersebut', (
    t,
  ) async {
    final repository = MemoryLedgerRepository();
    await repository.save(
      LedgerEntry(
        id: 'coffee',
        kind: EntryKind.expense,
        amount: 28000,
        category: 'Makan & Minum',
        date: DateTime.now(),
        merchant: 'Kopi Kecil',
      ),
    );
    await open(t, repository, FakeReceipts());
    await menu(t, 'reports');
    await t.tap(find.text('Makan & Minum'));
    await t.pumpAndSettle();
    expect(find.text('100% dari total pengeluaran'), findsOneWidget);
    expect(find.text('Kopi Kecil'), findsOneWidget);
  });

  for (final width in [360.0, 390.0, 430.0]) {
    testWidgets('layar dropdown tanpa overflow pada lebar $width', (t) async {
      await open(
        t,
        MemoryLedgerRepository(),
        FakeReceipts(),
        size: Size(width, 844),
      );
      for (final item in [
        'history',
        'scan',
        'reports',
        'wallets',
        'budget',
        'home',
      ]) {
        await menu(t, item);
        expect(t.takeException(), isNull);
      }
    });
  }
}
