import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:moneybook_personal/app.dart';
import 'package:moneybook_personal/data/ledger_repository.dart';
import 'package:moneybook_personal/data/receipt_service.dart';
import 'package:moneybook_personal/domain/ledger.dart';
import 'package:moneybook_personal/domain/receipt_parser.dart';

class ScreenshotReceipts implements ReceiptService {
  @override
  Future<ReceiptCapture?> capture(ReceiptSource source) async => ReceiptCapture(
    parseReceipt(
      'TOKO CONTOH\n23/10/2026\nMakanan 25.000\nMinuman 7.500\nTOTAL 32.500\nTUNAI 50.000\nKEMBALI 17.500',
    ),
  );
  @override
  Future<ReceiptCapture?> recover() async => null;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    FlutterSecureStorage.setMockInitialValues({});
    final loader = FontLoader('MoneySans')
      ..addFont(rootBundle.load('assets/fonts/DejaVuSans.ttf'))
      ..addFont(rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'));
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  testWidgets('render layar antarmuka dengan data contoh', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = MemoryLedgerRepository();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, 9);
    for (final e in [
      LedgerEntry(
        id: 'cash',
        kind: EntryKind.income,
        amount: 338000,
        category: 'Gaji',
        date: today.subtract(const Duration(days: 1)),
        wallet: LedgerWallet.cash,
      ),
      LedgerEntry(
        id: 'bank',
        kind: EntryKind.income,
        amount: 1900000,
        category: 'Gaji',
        date: today.subtract(const Duration(days: 1)),
        wallet: LedgerWallet.bank,
      ),
      LedgerEntry(
        id: 'ewallet',
        kind: EntryKind.income,
        amount: 862000,
        category: 'Gaji',
        date: today.subtract(const Duration(days: 1)),
        wallet: LedgerWallet.ewallet,
      ),
      LedgerEntry(
        id: 'belanja',
        kind: EntryKind.expense,
        amount: 612000,
        category: 'Belanja',
        date: today.subtract(const Duration(days: 1)),
        merchant: 'Minimarket',
        wallet: LedgerWallet.ewallet,
      ),
      LedgerEntry(
        id: 'kopi',
        kind: EntryKind.expense,
        amount: 28000,
        category: 'Makan & Minum',
        date: today,
        merchant: 'Kopi Kecil',
        wallet: LedgerWallet.cash,
      ),
    ]) {
      await repo.save(e);
    }
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('capture'),
        child: MoneyBookApp(repository: repo, receipts: ScreenshotReceipts()),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).last))
          .clearSnackBars();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('capture')),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final d = Directory('../uts-uiux/screenshots');
        await d.create(recursive: true);
        await File('${d.path}/$name.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> menu(String item) async {
      await tester.tap(find.byKey(const Key('main-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('menu-$item')));
      await tester.pump();
      if (item == 'profile') {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      await tester.pumpAndSettle();
    }

    await capture('01-beranda');
    await tester.tap(find.byKey(const Key('main-menu')));
    await tester.pumpAndSettle();
    await capture('09-dropdown');
    await tester.tap(find.byKey(const Key('menu-home')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-balance')));
    await tester.pumpAndSettle();
    await capture('10-saldo-tersembunyi');
    await tester.tap(find.byKey(const Key('toggle-balance')));
    await tester.pumpAndSettle();
    await menu('history');
    await capture('02-riwayat');
    await tester.tap(find.text('Kopi Kecil'));
    await tester.pumpAndSettle();
    await capture('11-detail-transaksi');
    await menu('wallets');
    await capture('12-daftar-dompet');
    await menu('scan');
    await capture('03-scan-nota');
    await tester.tap(find.byKey(const Key('scan-camera')));
    await tester.pumpAndSettle();
    await capture('04-konfirmasi-nota');
    await tester.ensureVisible(find.byKey(const Key('save-entry')));
    await tester.tap(find.byKey(const Key('save-entry')));
    await tester.pumpAndSettle();
    await menu('reports');
    await capture('05-rekap');
    await menu('budget');
    await capture('07-anggaran');
    await menu('insights');
    await capture('13-asisten-keuangan');
    await tester.tap(find.text('Pengeluaran terbesar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pengeluaran terbesar'), findsWidgets);
    await menu('scan');
    await tester.ensureVisible(find.text('Impor mutasi rekening'));
    await tester.tap(find.text('Impor mutasi rekening'));
    await tester.pumpAndSettle();
    await capture('14-impor-mutasi');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await menu('profile');
    await capture('08-profil');
    await menu('home');
    await tester.tap(find.byKey(const Key('add-income')));
    await tester.pumpAndSettle();
    await capture('06-form-manual');
  });
}
