import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:moneybook_personal/data/ledger_repository.dart';
import 'package:moneybook_personal/domain/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('guest storage preserves entries and protects wallets in use', () async {
    final repo = await SqliteLedgerRepository.open(
      factory: databaseFactoryFfi, path: inMemoryDatabasePath,
    );
    addTearDown(repo.close);
    final receipt = LedgerEntry(
      id: 'receipt', kind: EntryKind.expense, amount: 150000,
      category: 'Makan & Minum', date: DateTime(2026, 12, 1),
      merchant: 'Kedai', address: 'Jalan Contoh 1', wallet: LedgerWallet.cash,
    );
    await repo.save(receipt);
    expect((await repo.readAll()).single.address, 'Jalan Contoh 1');
    await expectLater(repo.deleteWallet(LedgerWallet.cash.id), throwsFormatException);
    await repo.deleteWallet(LedgerWallet.bank.id);
    expect(await repo.readWallets(), isNot(contains(LedgerWallet.bank)));
    expect((await repo.readAll()).single.id, receipt.id);
    await repo.addWallet('Rekening', WalletKind.bank);
    expect(await repo.readWallets(), contains(LedgerWallet.bank));
  });

  test('SQLite v5 upgrade keeps existing entries and defaults old addresses', () async {
    final directory = await Directory.systemTemp.createTemp('moneybook-v5');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}${Platform.pathSeparator}guest.db';
    final db = await databaseFactoryFfi.openDatabase(path);
    await db.execute('CREATE TABLE entries (id TEXT PRIMARY KEY)');
    await db.insert('entries', {'id': 'existing'});
    await db.setVersion(5);
    await db.close();

    final repo = await SqliteLedgerRepository.open(
      factory: databaseFactoryFfi, path: path,
    );
    addTearDown(repo.close);
    final row = (await repo.db.query('entries')).single;
    expect(row['id'], 'existing');
    expect(row['address'], '');
    expect(await repo.db.query('removed_wallets'), isEmpty);
  });
}
