import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/ledger.dart';

class NotificationDraft {
  const NotificationDraft(
    this.id,
    this.source,
    this.amount,
    this.kind,
    this.date,
  );
  final String id;
  final String source;
  final int amount;
  final EntryKind kind;
  final DateTime date;

  factory NotificationDraft.fromMap(Map<dynamic, dynamic> map) =>
      NotificationDraft(
        map['id'] as String,
        map['source'] as String,
        map['amount'] as int,
        EntryKind.values.byName(map['kind'] as String),
        DateTime.fromMillisecondsSinceEpoch(map['date'] as int),
      );
}

class NotificationImport {
  static const _channel = MethodChannel('moneybook/notification_import');
  static const sources = {
    'id.dana': 'DANA',
    'com.gojek.gopay': 'GoPay',
    'ovo.id': 'OVO',
  };

  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> accessGranted() async =>
      await _channel.invokeMethod<bool>('accessGranted') ?? false;
  Future<void> openSettings() => _channel.invokeMethod<void>('openSettings');

  Future<Set<String>> selected() async =>
      (await _channel.invokeListMethod<String>('selected') ?? const []).toSet();

  Future<void> setSelected(Set<String> values) =>
      _channel.invokeMethod<void>('setSelected', values.toList());

  Future<List<NotificationDraft>> drafts() async =>
      (await _channel.invokeListMethod<Map<dynamic, dynamic>>('drafts') ??
              const [])
          .map(NotificationDraft.fromMap)
          .toList();

  Future<void> remove(String id) => _channel.invokeMethod<void>('remove', id);
}
