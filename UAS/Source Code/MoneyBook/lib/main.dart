import 'l10n/language.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/auth_service.dart';
import 'data/ledger_repository.dart';
import 'data/receipt_service.dart';
import 'presentation/auth_gate.dart';
import 'presentation/palette.dart';
import 'presentation/motion.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Language.initialize();
  runApp(const MoneyBookBootstrap());
}

class MoneyBookBootstrap extends StatefulWidget {
  const MoneyBookBootstrap({super.key});

  @override
  State<MoneyBookBootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<MoneyBookBootstrap> {
  final _auth = AuthService();
  final _receiptServices = <LedgerRepository, ReceiptService>{};
  final _repositories = <int?, LedgerRepository>{};
  LedgerRepository? _active;
  String? _loginMessage;
  bool _busy = true;
  bool _failed = false;
  bool _openingStorage = false;

  @override
  void initState() {
    super.initState();
    Language.current.addListener(_languageChanged);
    _auth.onExpired = () => _login(tr("Sesi berakhir. Silakan masuk kembali."));
    _initialize();
  }

  Future<void> _initialize() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await _auth.initialize();
      if (_auth.accountId != null) await _open(_auth.accountId);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(int? accountId) async {
    if (!mounted) return;
    _openingStorage = true;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final repo = _repositories[accountId] ??= kIsWeb
          ? MemoryLedgerRepository()
          : await SqliteLedgerRepository.open(
              accountId: accountId,
              accountNamespace: AuthService.serverScope,
            );
      if (mounted) {
        setState(() {
          _active = repo;
          _loginMessage = null;
        });
      } else {
        await repo.close();
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _login(String? message) {
    if (!mounted) return;
    setState(() {
      _active = null;
      _loginMessage = message;
    });
  }

  void _languageChanged() => setState(() {});

  @override
  void dispose() {
    Language.current.removeListener(_languageChanged);
    _auth.onExpired = null;
    for (final repo in _repositories.values) {
      repo.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = _active;
    return MaterialApp(
      title: 'MoneyBook',
      locale: Language.locale,
      supportedLocales: Language.supported,
      localizationsDelegates: Language.delegates,
      debugShowCheckedModeBanner: false,
      theme: moneyBookTheme(),
      home: Builder(builder: (context) => AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero : const Duration(milliseconds: 200),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, animation) => moneyPageTransition(child, animation),
        child: _failed
          ? Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tr("Penyimpanan belum dapat dibuka.")),
                    FilledButton(
                      onPressed: _openingStorage ? () => _open(_auth.accountId) : _initialize,
                      child: Text(tr("Coba lagi")),
                    ),
                  ],
                ),
              ),
            )
          : _busy
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : repo != null
          ? LedgerHome(
              key: ObjectKey(repo),
              repository: repo,
              receipts: _receiptServices.putIfAbsent(
                repo,
                () => NativeReceiptService(
                  owner: _auth.accountId == null
                      ? null
                      : '${AuthService.serverScope}_${_auth.accountId}',
                ),
              ),
              auth: _auth,
              preview: kIsWeb,
              onReturnToLogin: _login,
            )
          : AuthGate(
              auth: _auth,
              onAuthenticated: () => _open(_auth.accountId),
              onGuest: () => _open(null),
              message: _loginMessage,
            ),
      )),
    );
  }
}
