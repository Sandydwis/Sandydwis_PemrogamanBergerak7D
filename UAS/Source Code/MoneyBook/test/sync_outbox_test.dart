import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:moneybook_personal/data/ledger_repository.dart';
import 'package:moneybook_personal/domain/ledger.dart';

void main() {
  sqfliteFfiInit();
  late Directory tmp;
  late SqliteLedgerRepository repo;
  late String dbPath;
  LedgerEntry entry(int value) => LedgerEntry(
    id: 'entry-1',
    kind: EntryKind.expense,
    amount: value,
    category: 'Belanja',
    date: DateTime(2026, 11, 8),
  );

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('moneybook_sync_');

    dbPath = '${tmp.path}/moneybook.db';

    repo = await SqliteLedgerRepository.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
  });
  tearDown(() async {
    await repo.close();
    await tmp.delete(recursive: true);
  });

  test('save, update, delete enqueue ordered offline changes', () async {
    await repo.save(entry(20000));
    await repo.save(entry(30000));
    await repo.delete('entry-1');
    final pending = await repo.pendingSyncChanges();
    expect(pending.map((e) => e.action), ['upsert', 'upsert', 'delete']);
    expect(pending[0].payload?['amount'], 20000);
    expect(pending[1].payload?['amount'], 30000);
    expect(pending[2].payload, isNull);
    expect(pending.map((e) => e.operationId).toSet().length, 3);
  });

  test('acks only exact server confirmed operations', () async {
    await repo.save(entry(20000));
    await repo.save(entry(30000));
    final all = await repo.pendingSyncChanges();
    await repo.acknowledgeSyncChanges([all.first.operationId]);
    final pending = await repo.pendingSyncChanges();
    expect(pending.length, 1);
    expect(pending.single.operationId, all.last.operationId);
  });

  test('clear enqueues tombstones for offline deletes', () async {
    await repo.save(entry(20000));
    await repo.clear();
    expect(await repo.readAll(), isEmpty);
    expect((await repo.pendingSyncChanges()).last.action, 'delete');
  });

  test('upgrade from v1 preserves transaction', () async {
    await repo.close();
    await File(dbPath).delete();
    final v1 = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''CREATE TABLE entries (
            id TEXT PRIMARY KEY NOT NULL,
            kind TEXT NOT NULL, amount INTEGER NOT NULL,
            category TEXT NOT NULL, date TEXT NOT NULL,
            note TEXT NOT NULL, merchant TEXT NOT NULL,
            receipt_hash TEXT
          )''');
        },
      ),
    );
    await v1.insert('entries', entry(12345).toMap()..remove('wallet'));
    await v1.close();
    repo = await SqliteLedgerRepository.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    expect((await repo.readAll()).single.amount, 12345);
    expect((await repo.readAll()).single.wallet, LedgerWallet.general);
    expect(await repo.pendingSyncChanges(), isEmpty);
  });
}
