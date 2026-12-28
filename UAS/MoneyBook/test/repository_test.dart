import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:moneybook_personal/data/ledger_repository.dart';
import 'package:moneybook_personal/domain/ledger.dart';
import 'package:moneybook_personal/domain/savings.dart';
import 'package:moneybook_personal/domain/receipt_parser.dart';

void main() {
  sqfliteFfiInit();
  late Directory temp;
  late SqliteLedgerRepository repo;
  LedgerEntry e(
    String id,
    int amount, {
    String? hash,
    EntryKind kind = EntryKind.expense,
  }) => LedgerEntry(
    id: id,
    kind: kind,
    amount: amount,
    category: kind == EntryKind.income ? 'Gaji' : 'Belanja',
    date: DateTime(2026, 10, 23),
    receiptHash: hash,
  );
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('mb_test_');
    repo = await SqliteLedgerRepository.open(
      factory: databaseFactoryFfi,
      path: '${temp.path}/test.db',
    );
  });
  tearDown(() async {
    await repo.close();
    await temp.delete(recursive: true);
  });
  test(
    'penyimpanan baru kosong',
    () async => expect(await repo.readAll(), isEmpty),
  );
  test('tambah, ubah dan hapus menghitung ulang saldo', () async {
    await repo.save(e('income', 100000, kind: EntryKind.income));
    await repo.save(e('expense', 30000));
    expect(LedgerSummary(await repo.readAll()).balance, 70000);
    await repo.save(e('expense', 40000));
    expect(LedgerSummary(await repo.readAll()).balance, 60000);
    await repo.delete('expense');
    expect(LedgerSummary(await repo.readAll()).balance, 100000);
  });
  test('bertahan setelah database ditutup dan dibuka', () async {
    await repo.save(e('a', 25000));
    await repo.close();
    repo = await SqliteLedgerRepository.open(
      factory: databaseFactoryFfi,
      path: '${temp.path}/test.db',
    );
    expect((await repo.readAll()).single.amount, 25000);
  });
  test(
    'nota ganda diblokir dan hanya bisa dilanjutkan secara eksplisit',
    () async {
      final hash = parseReceipt('TOKO\nTOTAL 25000').hash;
      await repo.save(e('a', 25000, hash: hash));
      await expectLater(
        repo.save(e('b', 25000, hash: hash)),
        throwsA(isA<DuplicateReceipt>()),
      );
      expect((await repo.readAll()).length, 1);
      await repo.save(e('b', 25000, hash: hash), allowDuplicate: true);
      expect((await repo.readAll()).length, 2);
    },
  );
  test('edit nota sendiri tidak dianggap duplikat', () async {
    final h = parseReceipt('TOTAL 25000').hash;
    await repo.save(e('a', 25000, hash: h));
    await repo.save(e('a', 27000, hash: h));
    expect((await repo.readAll()).single.amount, 27000);
  });
  test('validasi gagal tidak mengubah database', () async {
    await repo.save(e('a', 10));
    await expectLater(repo.save(e('b', 0)), throwsFormatException);
    expect((await repo.readAll()).length, 1);
  });
  test('database menolak nominal negatif di luar repository', () async {
    await expectLater(
      repo.db.insert('entries', e('a', -10).toMap()),
      throwsA(isA<DatabaseException>()),
    );
    expect(await repo.readAll(), isEmpty);
  });
  test('hapus semua membersihkan data dan rekap', () async {
    await repo.save(e('a', 25000));
    await repo.clear();
    expect(LedgerSummary(await repo.readAll()).expense, 0);
  });
  test('anggaran dan dompet bertahan setelah database dibuka ulang', () async {
    await repo.save(
      LedgerEntry(
        id: 'cash',
        kind: EntryKind.expense,
        amount: 25000,
        category: 'Belanja',
        date: DateTime(2026, 11, 9),
        wallet: LedgerWallet.cash,
      ),
    );
    await repo.saveBudget('2026-11-01', 100000);
    await repo.close();
    repo = await SqliteLedgerRepository.open(
      factory: databaseFactoryFfi,
      path: "${temp.path}/test.db",
    );
    expect((await repo.readAll()).single.wallet, LedgerWallet.cash);
    expect(await repo.readBudgets(), {'2026-11-01': 100000});
    await repo.saveBudget('2026-11-01', null);
    expect(await repo.readBudgets(), isEmpty);
  });

  test(
    'dompet kustom, item OCR, dan privasi saldo bertahan di SQLite',
    () async {
      await repo.addWallet('Tabungan kuliah', WalletKind.bank);
      await expectLater(
        repo.addWallet('tabungan kuliah', WalletKind.bank),
        throwsFormatException,
      );
      final wallet = (await repo.readWallets()).last;
      await repo.save(
        LedgerEntry(
          id: 'nota',
          kind: EntryKind.expense,
          amount: 28000,
          category: 'Makan & Minum',
          date: DateTime(2026, 11, 9),
          wallet: wallet,
          items: const [
            ReceiptItem('Es kopi susu', 1, 23000),
            ReceiptItem('Roti bakar', 1, 5000),
          ],
        ),
      );
      await repo.saveHideBalance(true);
      await repo.close();
      repo = await SqliteLedgerRepository.open(
        factory: databaseFactoryFfi,
        path: '${temp.path}/test.db',
      );
      final saved = (await repo.readAll()).single;
      expect(saved.wallet.id, wallet.id);
      expect(saved.wallet.label, 'Tabungan kuliah');
      expect(saved.items.map((item) => item.total), [23000, 5000]);
      expect(await repo.readHideBalance(), isTrue);
    },
  );
  test(
    'nota tetap terhubung setelah edit, buka ulang, dan hilang ketika dihapus',
    () async {
      final photo = Uint8List.fromList(List.generate(640000, (i) => i % 256));
      await repo.saveWithReceipt(e('nota', 25000), photo);
      await repo.save(e('nota', 27000));
      await repo.close();
      repo = await SqliteLedgerRepository.open(
        factory: databaseFactoryFfi,
        path: '${temp.path}/test.db',
      );
      expect(await repo.readReceiptIds(), {'nota'});
      expect(await repo.readReceipt('nota'), photo);
      expect((await repo.readAll()).single.amount, 27000);
      await repo.delete('nota');
      expect(await repo.readReceipt('nota'), isNull);
      expect(await repo.readReceiptIds(), isEmpty);
    },
  );

  test(
    'alokasi target menggunakan saldo yang ada dan melindungi setoran',
    () async {
      final date = DateTime(2026, 11, 12);
      const goal = SavingsGoal(
        'motor',
        'Beli motor',
        'Kendaraan',
        12000000,
        null,
      );
      await repo.save(e('gaji', 8000000, kind: EntryKind.income));
      await repo.addGoal(goal);
      await repo.addDeposit(
        SavingsDeposit(goal.id, LedgerWallet.general.id, 7000000, date),
      );
      final entries = await repo.readAll();
      final deposits = await repo.readDeposits();
      expect(LedgerSummary(entries).balance, 8000000);
      expect(availableIn(entries, deposits, LedgerWallet.general.id), 1000000);
      expect(goal.target - deposits.single.amount, 5000000);
      await expectLater(
        repo.save(e('belanja', 1500000)),
        throwsFormatException,
      );
      await expectLater(repo.delete('gaji'), throwsFormatException);
      await expectLater(
        repo.addDeposit(
          SavingsDeposit(goal.id, LedgerWallet.general.id, 1500000, date),
        ),
        throwsFormatException,
      );
      expect((await repo.readAll()).length, 1);
      await repo.deleteGoal(goal.id);
      expect(await repo.readDeposits(), isEmpty);
      await repo.save(e('belanja', 1500000));
    },
  );

  test('akun memakai penyimpanan dan antrean sinkronisasi terpisah', () async {
    final factory = databaseFactoryFfi;
    await factory.setDatabasesPath(temp.path);
    final a = await SqliteLedgerRepository.open(factory: factory, accountId: 7);
    final b = await SqliteLedgerRepository.open(factory: factory, accountId: 8);
    try {
      await a.saveWithReceipt(e('a', 25000), Uint8List.fromList([1, 2, 3]));
      expect(await b.readAll(), isEmpty);
      expect(await b.readReceipt('a'), isNull);
      expect(await b.pendingSyncChanges(), isEmpty);
      expect((await a.pendingSyncChanges()).single.entryId, 'a');
    } finally {
      await a.close();
      await b.close();
    }
  });
}
