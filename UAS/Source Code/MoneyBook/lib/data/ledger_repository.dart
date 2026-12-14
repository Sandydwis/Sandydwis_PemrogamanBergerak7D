import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../domain/ledger.dart';
import '../domain/savings.dart';

class DuplicateReceipt implements Exception {
  @override
  String toString() =>
      'Nota yang sama sudah pernah dicatat. Periksa riwayat sebelum menyimpan lagi.';
}

abstract class LedgerRepository {
  Future<List<LedgerEntry>> readAll();
  Future<void> save(LedgerEntry entry, {bool allowDuplicate = false});
  Future<void> saveWithReceipt(
    LedgerEntry entry,
    Uint8List photo, {
    bool allowDuplicate = false,
  });
  Future<Uint8List?> readReceipt(String id);
  Future<Set<String>> readReceiptIds();
  Future<List<SavingsGoal>> readGoals();
  Future<List<SavingsDeposit>> readDeposits();
  Future<void> addGoal(SavingsGoal goal);
  Future<void> addDeposit(SavingsDeposit deposit);
  Future<void> deleteGoal(String id);
  Future<void> delete(String id);
  Future<void> clear();
  Future<void> close();
  Future<Map<String, int>> readBudgets();
  Future<void> saveBudget(String month, int? amount);
  Future<List<LedgerWallet>> readWallets();
  Future<void> addWallet(String name, WalletKind kind);
  Future<void> deleteWallet(String id);
  Future<bool> readHideBalance();
  Future<void> saveHideBalance(bool hidden);
}

String _validateWallet(String name, WalletKind kind) {
  final label = name.trim();
  if (label.isEmpty || label.length > 36 || kind == WalletKind.general) {
    throw const FormatException(
      'Isi nama dompet hingga 36 karakter dan pilih jenisnya.',
    );
  }
  return label;
}

/// An offline change awaiting upload to the authenticated backend.
///
/// Queue order is important. A server must deduplicate by [operationId] so
/// retrying after an interrupted response never applies the event twice.
class PendingSyncChange {
  const PendingSyncChange({
    required this.sequence,
    required this.operationId,
    required this.entryId,
    required this.action,
    required this.payload,
    required this.createdAt,
  });

  final int sequence;
  final String operationId;
  final String entryId;
  final String action; // 'upsert' or 'delete'
  final Map<String, Object?>? payload;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
    'operation_id': operationId,
    'entry_id': entryId,
    'action': action,
    'payload': payload,
    'created_at': createdAt.toUtc().toIso8601String(),
  };
}

class SqliteLedgerRepository implements LedgerRepository {
  SqliteLedgerRepository._(this.db, this.accountId);
  final int? accountId;
  final Database db;

  static Future<SqliteLedgerRepository> open({
    DatabaseFactory? factory,
    String? path,
    int? accountId,
    String? accountNamespace,
  }) async {
    final f = factory ?? databaseFactory;
    final prefix = accountNamespace == null ? '' : '${accountNamespace}_';
    final filename = accountId == null
        ? 'moneybook_personal_v1'
        : 'moneybook_account_$prefix$accountId';
    final location = path ?? '${await f.getDatabasesPath()}/$filename.db';
    final db = await f.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 6,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onUpgrade: (db, oldVersion, newVersion) async {
          // Non-destructive upgrade: do not drop the existing entries table.
          if (oldVersion < 2) await _createSyncOutbox(db);
          if (oldVersion < 3) {
            await db.execute(
              "ALTER TABLE entries ADD COLUMN wallet TEXT NOT NULL DEFAULT 'general'",
            );
            await _createBudgets(db);
          }
          if (oldVersion < 4) {
            await db.execute(
              "ALTER TABLE entries ADD COLUMN receipt_items TEXT NOT NULL DEFAULT '[]'",
            );
            await _createWalletsAndPreferences(db);
          }
          if (oldVersion < 5) await _createExtras(db);
          if (oldVersion < 6) {
            await db.execute("ALTER TABLE entries ADD COLUMN address TEXT NOT NULL DEFAULT ''");
            await _createRemovedWallets(db);
          }
        },
        onCreate: (db, version) async {
          await db.execute('''CREATE TABLE entries (
        id TEXT PRIMARY KEY NOT NULL,
        kind TEXT NOT NULL CHECK(kind IN ('income','expense')),
        amount INTEGER NOT NULL CHECK(amount > 0 AND amount <= 9000000000000),
        category TEXT NOT NULL, date TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '', merchant TEXT NOT NULL DEFAULT '',
        receipt_hash TEXT, wallet TEXT NOT NULL DEFAULT 'general',
        address TEXT NOT NULL DEFAULT '',
        receipt_items TEXT NOT NULL DEFAULT '[]'
      )''');
          await db.execute('CREATE INDEX entries_date ON entries(date DESC)');
          await db.execute(
            'CREATE INDEX entries_receipt ON entries(receipt_hash)',
          );
          await _createSyncOutbox(db);
          await _createBudgets(db);
          await _createWalletsAndPreferences(db);
          await _createExtras(db);
          await _createRemovedWallets(db);
        },
      ),
    );
    return SqliteLedgerRepository._(db, accountId);
  }

  static Future<void> _createExtras(DatabaseExecutor db) async {
    await db.execute("""
      CREATE TABLE receipt_chunks (
        entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
        part INTEGER NOT NULL, bytes BLOB NOT NULL,
        PRIMARY KEY (entry_id, part)
      )
    """);
    await db.execute("""
      CREATE TABLE savings_goals (
        id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, category TEXT NOT NULL,
        target INTEGER NOT NULL CHECK(target > 0), due TEXT
      )
    """);
    await db.execute("""
      CREATE TABLE savings_deposits (
        goal_id TEXT NOT NULL REFERENCES savings_goals(id) ON DELETE CASCADE,
        wallet_id TEXT NOT NULL, amount INTEGER NOT NULL CHECK(amount > 0),
        date TEXT NOT NULL
      )
    """);
    await db.execute(
      'CREATE INDEX deposits_wallet ON savings_deposits(wallet_id)',
    );
    await db.execute('CREATE INDEX deposits_goal ON savings_deposits(goal_id)');
  }

  @override
  Future<Set<String>> readReceiptIds() async => {
    for (final row in await db.rawQuery(
      'SELECT DISTINCT entry_id FROM receipt_chunks',
    ))
      row['entry_id'] as String,
  };

  @override
  Future<Uint8List?> readReceipt(String id) async {
    final rows = await db.query(
      'receipt_chunks',
      columns: ['bytes'],
      where: 'entry_id = ?',
      whereArgs: [id],
      orderBy: 'part',
    );
    if (rows.isEmpty) return null;
    final bytes = BytesBuilder(copy: false);
    for (final row in rows) {
      bytes.add(row['bytes'] as Uint8List);
    }
    return bytes.takeBytes();
  }

  @override
  Future<List<SavingsGoal>> readGoals() async => (await db.query(
    'savings_goals',
    orderBy: 'rowid DESC',
  )).map(SavingsGoal.fromMap).toList();

  @override
  Future<List<SavingsDeposit>> readDeposits() async => (await db.query(
    'savings_deposits',
    orderBy: 'date DESC, rowid DESC',
  )).map(SavingsDeposit.fromMap).toList();

  @override
  Future<void> addGoal(SavingsGoal goal) async {
    goal.validate();
    await db.insert('savings_goals', goal.toMap());
  }

  @override
  Future<void> deleteGoal(String id) async {
    await db.delete('savings_goals', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> _walletBalance(DatabaseExecutor txn, String id) async =>
      (await txn.rawQuery(
            "SELECT COALESCE(SUM(CASE kind WHEN 'income' THEN amount ELSE -amount END), 0) AS value FROM entries WHERE wallet = ?",
            [id],
          )).single['value']
          as int;

  Future<int> _reserved(DatabaseExecutor txn, String id) async =>
      (await txn.rawQuery(
            'SELECT COALESCE(SUM(amount), 0) AS value FROM savings_deposits WHERE wallet_id = ?',
            [id],
          )).single['value']
          as int;

  @override
  Future<void> addDeposit(SavingsDeposit deposit) async {
    deposit.validate();
    await db.transaction((txn) async {
      await _requireWallet(txn, deposit.walletId);
      final balance = await _walletBalance(txn, deposit.walletId);
      final reserved = await _reserved(txn, deposit.walletId);
      checkReserved(balance, reserved + deposit.amount);
      await txn.insert('savings_deposits', deposit.toMap());
    });
  }

  Future<void> _checkWallets(DatabaseExecutor txn, Set<String> wallets) async {
    for (final wallet in wallets) {
      final reserved = await _reserved(txn, wallet);
      if (reserved > 0) {
        checkReserved(await _walletBalance(txn, wallet), reserved);
      }
    }
  }

  static Future<void> _createWalletsAndPreferences(DatabaseExecutor db) async {
    await db.execute(
      'CREATE TABLE wallets (id TEXT PRIMARY KEY, label TEXT NOT NULL, name_key TEXT NOT NULL UNIQUE, kind TEXT NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE preferences (key TEXT PRIMARY KEY, value INTEGER NOT NULL)',
    );
  }

  static Future<void> _createRemovedWallets(DatabaseExecutor db) => db.execute(
    'CREATE TABLE removed_wallets (id TEXT PRIMARY KEY NOT NULL)',
  );

  @override
  Future<List<LedgerWallet>> readWallets() async {
    final removed = {
      for (final row in await db.query('removed_wallets')) row['id'] as String,
    };
    return [
      for (final wallet in LedgerWallet.values)
        if (!removed.contains(wallet.id)) wallet,
      for (final row in await db.query('wallets', orderBy: 'rowid'))
        LedgerWallet(
          row['id'] as String,
          row['label'] as String,
          WalletKind.values.byName(row['kind'] as String),
        ),
    ];
  }

  @override
  Future<void> addWallet(String name, WalletKind kind) async {
    final label = _validateWallet(name, kind);
    try {
      await db.transaction((txn) async {
        final builtIn = LedgerWallet.values.where(
          (wallet) => wallet.label.toLowerCase() == label.toLowerCase(),
        ).firstOrNull;
        if (builtIn != null) {
          final restored = await txn.delete('removed_wallets',
              where: 'id = ?', whereArgs: [builtIn.id]);
          if (restored == 0) throw const FormatException('Nama dompet sudah dipakai.');
          return;
        }
        await txn.insert('wallets', {
          'id': const Uuid().v4(),
          'label': label,
          'name_key': label.toLowerCase(),
          'kind': kind.name,
        });
      });
    } on DatabaseException catch (error) {
      if (error.isUniqueConstraintError()) {
        throw const FormatException('Nama dompet sudah dipakai.');
      }
      rethrow;
    }
  }

  @override
  Future<void> deleteWallet(String id) async {
    if (id == LedgerWallet.general.id) {
      throw const FormatException('Dompet Umum diperlukan untuk transaksi.');
    }
    await db.transaction((txn) async {
      final entries = await txn.query('entries', columns: ['id'],
          where: 'wallet = ?', whereArgs: [id], limit: 1);
      final deposits = await txn.query('savings_deposits', columns: ['goal_id'],
          where: 'wallet_id = ?', whereArgs: [id], limit: 1);
      if (entries.isNotEmpty || deposits.isNotEmpty) {
        throw const FormatException('Pindahkan transaksi atau alokasi tabungan sebelum menghapus dompet.');
      }
      if (LedgerWallet.values.any((wallet) => wallet.id == id)) {
        await txn.insert('removed_wallets', {'id': id},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      } else {
        await txn.delete('wallets', where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  Future<void> _requireWallet(DatabaseExecutor txn, String id) async {
    final builtIn = LedgerWallet.values.any((wallet) => wallet.id == id);
    final rows = await txn.query(builtIn ? 'removed_wallets' : 'wallets',
        where: 'id = ?', whereArgs: [id], limit: 1);
    if (builtIn ? rows.isNotEmpty : rows.isEmpty) {
      throw const FormatException('Dompet sudah dihapus. Pilih dompet lain.');
    }
  }

  @override
  Future<bool> readHideBalance() async {
    final rows = await db.query(
      'preferences',
      where: 'key = ?',
      whereArgs: ['hide_balance'],
    );
    return rows.isNotEmpty && rows.single['value'] == 1;
  }

  @override
  Future<void> saveHideBalance(bool hidden) async {
    await db.insert('preferences', {
      'key': 'hide_balance',
      'value': hidden ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> _createBudgets(DatabaseExecutor db) => db.execute(
    'CREATE TABLE budgets (month TEXT PRIMARY KEY NOT NULL, amount INTEGER NOT NULL CHECK(amount > 0 AND amount <= 9000000000000))',
  );

  @override
  Future<Map<String, int>> readBudgets() async => {
    for (final row in await db.query('budgets'))
      row['month'] as String: row['amount'] as int,
  };

  @override
  Future<void> saveBudget(String month, int? amount) async {
    if (amount == null) {
      await db.delete('budgets', where: 'month = ?', whereArgs: [month]);
      return;
    }
    await db.insert('budgets', {
      'month': month,
      'amount': amount,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> _createSyncOutbox(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE sync_outbox (
    sequence INTEGER PRIMARY KEY AUTOINCREMENT,
    operation_id TEXT NOT NULL UNIQUE,
    entry_id TEXT NOT NULL,
    action TEXT NOT NULL CHECK(action IN ('upsert', 'delete')),
    payload_json TEXT,
    created_at TEXT NOT NULL
  )''');
    await db.execute('CREATE INDEX sync_outbox_entry ON sync_outbox(entry_id)');
  }

  /// Called only within the same transaction as the local data change.
  Future<void> _enqueue(
    Transaction txn,
    String entryId,
    String action, {
    Map<String, Object?>? payload,
  }) async {
    await txn.insert('sync_outbox', {
      'operation_id': const Uuid().v4(),
      'entry_id': entryId,
      'action': action,
      'payload_json': payload == null ? null : jsonEncode(payload),
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Never clear pending rows before the server confirms these operation IDs.
  Future<List<PendingSyncChange>> pendingSyncChanges({int limit = 50}) async {
    if (limit < 1 || limit > 500) {
      throw ArgumentError.value(limit, 'limit', 'Use 1–500');
    }
    final rows = await db.query(
      'sync_outbox',
      orderBy: 'sequence ASC',
      limit: limit,
    );
    return rows.map((row) {
      final encoded = row['payload_json'] as String?;
      return PendingSyncChange(
        sequence: row['sequence'] as int,
        operationId: row['operation_id'] as String,
        entryId: row['entry_id'] as String,
        action: row['action'] as String,
        payload: encoded == null
            ? null
            : (jsonDecode(encoded) as Map<String, dynamic>)
                  .cast<String, Object?>(),
        createdAt: DateTime.parse(row['created_at'] as String),
      );
    }).toList();
  }

  /// Acknowledge only exact IDs returned as accepted by the server.
  Future<void> acknowledgeSyncChanges(Iterable<String> operationIds) async {
    final ids = operationIds.toSet().toList();
    if (ids.isEmpty) return;
    await db.transaction((txn) async {
      for (final operationId in ids) {
        await txn.delete(
          'sync_outbox',
          where: 'operation_id = ?',
          whereArgs: [operationId],
        );
      }
    });
  }

  @override
  Future<List<LedgerEntry>> readAll() async {
    final wallets = {
      for (final wallet in await readWallets()) wallet.id: wallet,
    };
    final rows = await db.query('entries', orderBy: 'date DESC, rowid DESC');
    return rows
        .map(
          (row) => LedgerEntry.fromMap({
            ...row,
            'receipt_items': jsonDecode(row['receipt_items'] as String),
          }, wallet: wallets[row['wallet']]),
        )
        .toList();
  }

  @override
  Future<void> save(LedgerEntry entry, {bool allowDuplicate = false}) =>
      _save(entry, allowDuplicate: allowDuplicate);

  @override
  Future<void> saveWithReceipt(
    LedgerEntry entry,
    Uint8List photo, {
    bool allowDuplicate = false,
  }) {
    _validatePhoto(entry, photo);
    return _save(entry, photo: photo, allowDuplicate: allowDuplicate);
  }

  Future<void> _save(
    LedgerEntry entry, {
    Uint8List? photo,
    required bool allowDuplicate,
  }) async {
    entry.validate();
    await db.transaction((txn) async {
      await _requireWallet(txn, entry.wallet.id);
      if (entry.receiptHash != null && !allowDuplicate) {
        final matches = await txn.query(
          'entries',
          columns: ['id'],
          where: 'receipt_hash = ? AND id != ?',
          whereArgs: [entry.receiptHash, entry.id],
          limit: 1,
        );
        if (matches.isNotEmpty) throw DuplicateReceipt();
      }
      final before = await txn.query(
        'entries',
        columns: ['wallet'],
        where: 'id = ?',
        whereArgs: [entry.id],
      );
      final row = {
        ...entry.toMap(),
        'address': entry.address.trim(),
        'receipt_items': jsonEncode(
          entry.items.map((item) => item.toMap()).toList(),
        ),
      };
      if (before.isEmpty) {
        await txn.insert('entries', row);
      } else {
        await txn.update(
          'entries',
          row,
          where: 'id = ?',
          whereArgs: [entry.id],
        );
      }
      await _checkWallets(txn, {
        entry.wallet.id,
        if (before.isNotEmpty) before.single['wallet'] as String,
      });
      if (photo != null) {
        await txn.delete(
          'receipt_chunks',
          where: 'entry_id = ?',
          whereArgs: [entry.id],
        );
        const chunkSize = 256 * 1024;
        for (var offset = 0; offset < photo.length; offset += chunkSize) {
          final end = offset + chunkSize;
          await txn.insert('receipt_chunks', {
            'entry_id': entry.id,
            'part': offset ~/ chunkSize,
            'bytes': Uint8List.sublistView(
              photo,
              offset,
              end < photo.length ? end : photo.length,
            ),
          });
        }
      }
      await _enqueue(txn, entry.id, 'upsert', payload: entry.toMap());
    });
  }

  @override
  Future<void> delete(String id) async {
    await db.transaction((txn) async {
      final rows = await txn.query(
        'entries',
        columns: ['wallet'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return;
      await txn.delete('entries', where: 'id = ?', whereArgs: [id]);
      await _checkWallets(txn, {rows.single['wallet'] as String});
      await _enqueue(txn, id, 'delete');
    });
  }

  @override
  Future<void> clear() async {
    await db.transaction((txn) async {
      if ((Sqflite.firstIntValue(
                await txn.rawQuery('SELECT COUNT(*) FROM savings_deposits'),
              ) ??
              0) >
          0) {
        throw const FormatException(
          'Lepaskan alokasi target tabungan sebelum menghapus semua catatan.',
        );
      }
      final rows = await txn.query('entries', columns: ['id']);
      for (final row in rows) {
        await _enqueue(txn, row['id'] as String, 'delete');
      }
      await txn.delete('entries');
    });
  }

  @override
  Future<void> close() => db.close();
}

void _validatePhoto(LedgerEntry entry, Uint8List photo) {
  if (entry.kind != EntryKind.expense ||
      photo.isEmpty ||
      photo.length > 20 * 1024 * 1024) {
    throw const FormatException('Gunakan foto nota pengeluaran hingga 20 MB.');
  }
}

// Explicitly temporary storage for UI tests and browser preview; Android uses SQLite.
class MemoryLedgerRepository implements LedgerRepository {
  final Map<String, LedgerEntry> _entries = {};
  final Map<String, Uint8List> _photos = {};
  final Map<String, SavingsGoal> _goals = {};
  final List<SavingsDeposit> _deposits = [];

  @override
  Future<void> saveWithReceipt(
    LedgerEntry entry,
    Uint8List photo, {
    bool allowDuplicate = false,
  }) async {
    _validatePhoto(entry, photo);
    await save(entry, allowDuplicate: allowDuplicate);
    _photos[entry.id] = Uint8List.fromList(photo);
  }

  @override
  Future<Uint8List?> readReceipt(String id) async {
    final photo = _photos[id];
    return photo == null ? null : Uint8List.fromList(photo);
  }

  @override
  Future<Set<String>> readReceiptIds() async => _photos.keys.toSet();

  @override
  Future<List<SavingsGoal>> readGoals() async =>
      _goals.values.toList().reversed.toList();

  @override
  Future<List<SavingsDeposit>> readDeposits() async =>
      List.of(_deposits.reversed);

  @override
  Future<void> addGoal(SavingsGoal goal) async {
    goal.validate();
    if (_goals.containsKey(goal.id)) throw StateError('Target sudah ada.');
    _goals[goal.id] = goal;
  }

  @override
  Future<void> deleteGoal(String id) async {
    _deposits.removeWhere((deposit) => deposit.goalId == id);
    _goals.remove(id);
  }

  @override
  Future<void> addDeposit(SavingsDeposit deposit) async {
    deposit.validate();
    if (!_wallets.any((wallet) => wallet.id == deposit.walletId)) {
      throw const FormatException('Dompet sudah dihapus. Pilih dompet lain.');
    }
    if (!_goals.containsKey(deposit.goalId)) {
      throw StateError('Target tidak ditemukan.');
    }
    final balance = LedgerSummary(
      _entries.values.where((entry) => entry.wallet.id == deposit.walletId),
    ).balance;
    checkReserved(
      balance,
      reservedIn(_deposits, deposit.walletId) + deposit.amount,
    );
    _deposits.add(deposit);
  }

  void _checkEntries(Iterable<LedgerEntry> entries, Set<String> wallets) {
    for (final wallet in wallets) {
      checkReserved(
        LedgerSummary(entries.where((e) => e.wallet.id == wallet)).balance,
        reservedIn(_deposits, wallet),
      );
    }
  }

  @override
  Future<List<LedgerEntry>> readAll() async =>
      _entries.values.toList()..sort((a, b) => b.date.compareTo(a.date));
  @override
  Future<void> save(LedgerEntry entry, {bool allowDuplicate = false}) async {
    entry.validate();
    if (!_wallets.contains(entry.wallet)) {
      throw const FormatException('Dompet sudah dihapus. Pilih dompet lain.');
    }
    if (!allowDuplicate &&
        entry.receiptHash != null &&
        _entries.values.any(
          (e) => e.id != entry.id && e.receiptHash == entry.receiptHash,
        )) {
      throw DuplicateReceipt();
    }
    final old = _entries[entry.id];
    _checkEntries(
      [..._entries.values.where((e) => e.id != entry.id), entry],
      {entry.wallet.id, if (old != null) old.wallet.id},
    );
    _entries[entry.id] = entry;
  }

  @override
  Future<void> delete(String id) async {
    final entry = _entries[id];
    if (entry == null) return;
    _checkEntries(_entries.values.where((e) => e.id != id), {entry.wallet.id});
    _entries.remove(id);
    _photos.remove(id);
  }

  @override
  Future<void> clear() async {
    if (_deposits.isNotEmpty) {
      throw const FormatException(
        'Lepaskan alokasi target tabungan sebelum menghapus semua catatan.',
      );
    }
    _entries.clear();
    _photos.clear();
  }

  final List<LedgerWallet> _wallets = [...LedgerWallet.values];
  bool _hideBalance = false;

  @override
  Future<List<LedgerWallet>> readWallets() async => List.of(_wallets);

  @override
  Future<void> addWallet(String name, WalletKind kind) async {
    final label = _validateWallet(name, kind);
    if (_wallets.any(
      (wallet) => wallet.label.toLowerCase() == label.toLowerCase(),
    )) {
      throw const FormatException('Nama dompet sudah dipakai.');
    }
    final builtIn = LedgerWallet.values.where(
      (wallet) => wallet.label.toLowerCase() == label.toLowerCase(),
    ).firstOrNull;
    _wallets.add(builtIn ?? LedgerWallet(const Uuid().v4(), label, kind));
  }

  @override
  Future<void> deleteWallet(String id) async {
    if (id == LedgerWallet.general.id) {
      throw const FormatException('Dompet Umum diperlukan untuk transaksi.');
    }
    if (_entries.values.any((entry) => entry.wallet.id == id) ||
        _deposits.any((deposit) => deposit.walletId == id)) {
      throw const FormatException('Pindahkan transaksi atau alokasi tabungan sebelum menghapus dompet.');
    }
    _wallets.removeWhere((wallet) => wallet.id == id);
  }

  @override
  Future<bool> readHideBalance() async => _hideBalance;

  @override
  Future<void> saveHideBalance(bool hidden) async => _hideBalance = hidden;

  final Map<String, int> _budgets = {};

  @override
  Future<Map<String, int>> readBudgets() async => Map.of(_budgets);

  @override
  Future<void> saveBudget(String month, int? amount) async {
    if (amount == null) {
      _budgets.remove(month);
    } else {
      _budgets[month] = amount;
    }
  }

  @override
  Future<void> close() async {}
}
