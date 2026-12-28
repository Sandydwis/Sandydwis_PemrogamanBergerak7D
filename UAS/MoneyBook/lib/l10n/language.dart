import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../domain/ledger.dart';
import '../presentation/palette.dart';
import 'catalog.dart';

enum AppLanguage {
  indonesian('id', 'id_ID', 'Bahasa Indonesia'),
  english('en', 'en_US', 'English'),
  malay('ms', 'ms_MY', 'Bahasa Melayu');

  const AppLanguage(this.code, this.dateLocale, this.nameInLanguage);
  final String code, dateLocale, nameInLanguage;
}

class Language {
  static final current = ValueNotifier(AppLanguage.indonesian);
  static const _storage = FlutterSecureStorage();
  static const _key = 'moneybook_language';
  static const supported = [Locale('id'), Locale('en'), Locale('ms')];
  static const delegates = [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  static Locale get locale => Locale(current.value.code);
  static String get dateLocale => current.value.dateLocale;

  static Future<void> initialize() async {
    await Future.wait(
      AppLanguage.values.map(
        (language) => initializeDateFormatting(language.dateLocale),
      ),
    );
    try {
      final code = await _storage.read(key: _key);
      current.value = AppLanguage.values.firstWhere(
        (language) => language.code == code,
        orElse: () => AppLanguage.indonesian,
      );
    } catch (_) {
      current.value = AppLanguage.indonesian;
    }
  }

  static Future<void> set(AppLanguage language) async {
    await _storage.write(key: _key, value: language.code);
    current.value = language;
  }

  static Future<void> choose(BuildContext context) async {
    final language = await showDialog<AppLanguage>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(tr('Pilih bahasa')),
        children: [
          for (final option in AppLanguage.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, option),
              child: Row(
                children: [
                  Expanded(child: Text(option.nameInLanguage)),
                  if (option == current.value)
                    const Icon(Icons.check_rounded, color: ochre, size: 19),
                ],
              ),
            ),
        ],
      ),
    );
    if (language == null || language == current.value) return;
    try {
      await set(language);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('Bahasa belum tersimpan. Coba lagi.'))),
        );
      }
    }
  }
}

String tr(String source, [List<Object?> args = const []]) {
  final pair = translations[source];
  final text = switch (Language.current.value) {
    AppLanguage.indonesian => source,
    AppLanguage.english => pair?.$1 ?? source,
    AppLanguage.malay => pair?.$2 ?? source,
  };
  return args.isEmpty
      ? text
      : text.replaceAllMapped(RegExp(r'\{(\d+)\}'), (match) {
          final index = int.parse(match[1]!);
          return index < args.length ? '${args[index] ?? ''}' : match[0]!;
        });
}

String walletLabel(LedgerWallet wallet) =>
    LedgerWallet.values.contains(wallet) ? tr(wallet.label) : wallet.label;

String localizedError(Object? error) =>
    error?.toString().split('\n').map(tr).join('\n') ?? '';
