import 'l10n/language.dart';
import 'data/auth_service.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'data/ledger_repository.dart';
import 'data/receipt_service.dart';
import 'domain/ledger.dart';
import 'domain/savings.dart';
import 'presentation/busy_layer.dart';
import 'presentation/password_page.dart';
import 'presentation/receipt_photo_page.dart';
import 'presentation/savings_page.dart';
import 'presentation/auth_gate.dart';
import 'presentation/palette.dart';
import 'presentation/notification_pages.dart';
import 'presentation/entry_editor.dart';
import 'presentation/formatters.dart';
import 'data/notification_import.dart';
import 'presentation/statement_import_page.dart';

class MoneyBookApp extends StatelessWidget {
  const MoneyBookApp({
    super.key,
    required this.repository,
    required this.receipts,
    this.auth,
    this.preview = false,
  });

  final LedgerRepository repository;
  final ReceiptService receipts;
  final AuthService? auth;
  final bool preview;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: Language.current,
    builder: (context, _, child) => MaterialApp(
      title: 'MoneyBook',
      locale: Language.locale,
      supportedLocales: Language.supported,
      localizationsDelegates: Language.delegates,
      debugShowCheckedModeBanner: false,
      theme: moneyBookTheme(),
      home: LedgerHome(
        repository: repository,
        receipts: receipts,
        preview: preview,
        auth: auth,
      ),
    ),
  );
}

enum _View {
  home('Beranda', Icons.home_outlined),
  profile('Profil akun', Icons.person_outline),
  wallets('Dompet', Icons.account_balance_wallet_outlined),
  history('Riwayat transaksi', Icons.history_rounded),
  scan('Scan nota', Icons.document_scanner_rounded),
  receiptBook('Buku nota', Icons.receipt_long_outlined),
  savings('Target tabungan', Icons.savings_outlined),
  savingsDetail('Target', Icons.flag_outlined),
  reports('Rekap', Icons.bar_chart_rounded),
  budget('Anggaran bulanan', Icons.donut_small_rounded),
  insights('Asisten keuangan', Icons.auto_awesome_outlined),
  settings('Pengaturan data', Icons.settings_outlined),
  transaction('Detail', Icons.receipt_long_outlined),
  walletDetail('Isi dompet', Icons.wallet_outlined),
  addWallet('Tambah dompet', Icons.add),
  categoryDetail('Rincian kategori', Icons.bar_chart_outlined);

  const _View(this.label, this.icon);
  final String label;
  final IconData icon;
}

class LedgerHome extends StatefulWidget {
  const LedgerHome({
    super.key,
    required this.repository,
    required this.receipts,
    required this.preview,
    this.auth,
    this.onReturnToLogin,
  });

  final LedgerRepository repository;
  final ReceiptService receipts;
  final bool preview;
  final AuthService? auth;
  final ValueChanged<String?>? onReturnToLogin;

  @override
  State<LedgerHome> createState() => _LedgerHomeState();
}

class _LedgerHomeState extends State<LedgerHome> {
  List<LedgerEntry> _entries = [];
  bool _loading = true;
  String? _error;
  _View _view = _View.home;
  final _trail = <_View>[];
  List<LedgerWallet> _walletsList = LedgerWallet.values;
  LedgerWallet? _selectedWallet;
  LedgerEntry? _selectedEntry;
  String? _categoryDetailName;
  bool _privacyBusy = false;
  String? _working;
  Set<String> _receiptIds = {};
  List<SavingsGoal> _goals = [];
  List<SavingsDeposit> _deposits = [];
  SavingsGoal? _selectedGoal;
  bool get _blocking => _scanning || _working != null || _accountBusy;

  void _startWork(String label) => setState(() => _working = label);
  void _finishWork() {
    if (mounted) setState(() => _working = null);
  }

  final _notificationImport = NotificationImport();
  LedgerWallet? _wallet;
  bool _hideBalance = false;
  Map<String, int> _budgets = {};
  Map<String, dynamic>? _profile;
  bool _accountBusy = false;
  String? _accountError;
  late final AuthService _auth = widget.auth ?? AuthService();

  String get _monthKey => dayKey(DateTime(_month.year, _month.month, 1));
  String _privateAmount(int amount) => _hideBalance ? '••••••' : money(amount);
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  EntryKind? _kind;
  String _search = '';
  final _searchController = TextEditingController();
  final _assistantController = TextEditingController();
  String? _assistantReply;

  @override
  void dispose() {
    _searchController.dispose();
    _assistantController.dispose();
    super.dispose();
  }

  bool _scanning = false;
  String? _scanError;
  ReceiptSource _lastSource = ReceiptSource.camera;

  @override
  void initState() {
    super.initState();
    _reload();
    _recover();
    _syncIfSignedIn();
  }

  Future<void> _reload() async {
    try {
      final values = await widget.repository.readAll();
      final budgets = await widget.repository.readBudgets();
      final wallets = await widget.repository.readWallets();
      final hidden = await widget.repository.readHideBalance();
      final photos = await widget.repository.readReceiptIds();
      final goals = await widget.repository.readGoals();
      final deposits = await widget.repository.readDeposits();
      if (mounted) {
        setState(() {
          _entries = values;
          _walletsList = wallets;
          if (!_privacyBusy) _hideBalance = hidden;
          if (_selectedEntry != null) {
            _selectedEntry =
                values
                    .where((entry) => entry.id == _selectedEntry!.id)
                    .firstOrNull ??
                _selectedEntry;
          }
          _budgets = budgets;
          _receiptIds = photos;
          _goals = goals;
          _deposits = deposits;
          _loading = false;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = tr(
            "Catatan belum dapat dibaca. Coba lagi; data tidak dihapus.",
          );
        });
      }
    }
  }

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _recover() async {
    try {
      final capture = await widget.receipts.recover();
      if (capture == null || !mounted) return;
      if (_loading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _edit(capture: capture);
        });
      } else {
        await _edit(capture: capture);
      }
    } catch (_) {
      _message(
        tr(
          "Pemulihan foto belum berhasil. Buka Scan Nota untuk memilih ulang.",
        ),
      );
    }
  }

  Future<void> _edit({
    EntryKind kind = EntryKind.expense,
    LedgerEntry? existing,
    ReceiptCapture? capture,
    LedgerWallet? wallet,
  }) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EntryEditor(
          repository: widget.repository,
          kind: existing?.kind ?? kind,
          existing: existing,
          capture: capture,
          initialWallet: wallet ?? (_view == _View.history ? _wallet : null),
          wallets: _walletsList,
        ),
      ),
    );
    if (saved == true && mounted) {
      await _reload();
      _message(
        existing == null
            ? tr("Catatan berhasil disimpan.")
            : tr("Perubahan berhasil disimpan."),
      );
      await _syncIfSignedIn();
    }
  }

  Future<void> _scan(ReceiptSource source) async {
    if (_scanning) return;
    setState(() {
      _scanning = true;
      _scanError = null;
      _lastSource = source;
    });
    try {
      final capture = await widget.receipts.capture(source);
      if (!mounted) return;
      setState(() => _scanning = false);
      if (capture != null) await _edit(capture: capture);
    } catch (error) {
      if (mounted) {
        setState(() {
          _scanning = false;
          _scanError = error is FormatException
              ? localizedError(error.message)
              : tr(
                  "Foto belum dapat diproses. Periksa akses kamera/foto, lalu coba lagi atau catat manual.",
                );
        });
      }
    }
  }

  Future<void> _delete(LedgerEntry entry) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr("Hapus catatan ini?")),
        content: Text(
          tr("{0} • {1}\nRekap akan dihitung ulang.", [
            money(entry.amount),
            tr(entry.category),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr("Batal")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: expenseInk),
            child: Text(tr("Hapus")),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    _startWork(tr("Menghapus catatan"));
    try {
      await widget.repository.delete(entry.id);
      await _reload();
      _finishWork();
      if (mounted && _view == _View.transaction) _back();
      _message(tr("Catatan dihapus."));
      await _syncIfSignedIn();
    } catch (error) {
      _message(
        error is FormatException
            ? localizedError(error.message)
            : tr("Catatan belum terhapus. Coba lagi."),
      );
    } finally {
      _finishWork();
    }
  }

  void _open(_View view, {LedgerWallet? wallet}) {
    if (_blocking) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (view == _View.history && (_view != view || wallet != null)) {
        _wallet = wallet;
        _kind = null;
        _search = '';
        _searchController.clear();
      }
      if (view == _View.home) {
        _trail.clear();
      } else if (view != _view) {
        _trail.add(_view);
      }
      _view = view;
    });
    if (view == _View.profile) _loadAccount();
  }

  Future<void> _syncIfSignedIn() async {
    try {
      if (!_auth.isLoggedIn) return;
      final repository = widget.repository;
      if (repository is SqliteLedgerRepository) {
        final count = await _auth.syncPending(repository);
        if (count > 0 && mounted) {
          _message(tr("{0} perubahan berhasil disinkronkan.", [count]));
        }
      }
    } catch (_) {
      // Keep local data and pending outbox rows for a later retry.
      if (mounted) {
        _message(
          tr("Sinkronisasi tertunda. Catatan tetap tersimpan di perangkat."),
        );
      }
    }
  }

  Future<void> _loadAccount() async {
    if (_accountBusy) return;
    setState(() {
      _accountBusy = true;
      _accountError = null;
    });
    Map<String, dynamic>? profile;
    String? error;
    try {
      if (_auth.isLoggedIn) {
        final result = await _auth.getMe();
        profile = (result['user'] as Map?)?.cast<String, dynamic>();
      }
    } catch (_) {
      if (_auth.isLoggedIn) error = tr("Profil belum bisa dimuat.");
    }
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _accountError = error;
      _accountBusy = false;
    });
  }

  Future<void> _signIn() async {
    final onLogin = widget.onReturnToLogin;
    if (onLogin != null) {
      onLogin(null);
      return;
    }
    final signedIn = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => AuthGate(auth: _auth)));
    if (signedIn == true && mounted) {
      await _loadAccount();
      await _syncIfSignedIn();
    }
  }

  Future<void> _signOut({bool switching = false}) async {
    if (_accountBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(switching ? tr("Ganti akun?") : tr("Keluar dari akun?")),
        content: Text(tr("Catatan lokal tetap tersimpan di perangkat ini.")),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr("Batal")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(switching ? tr("Pilih akun") : tr("Keluar")),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _accountBusy = true);
    String? message;
    try {
      await _auth.logout();
    } catch (_) {
      if (!mounted) return;
      if (_auth.isLoggedIn) {
        setState(() => _accountBusy = false);
        _message(tr('Sesi di perangkat belum bisa ditutup. Coba lagi.'));
        return;
      }
      message = tr(
        "Server belum dapat dihubungi. Sesi di perangkat sudah ditutup.",
      );
    }
    if (!mounted) return;
    setState(() {
      _profile = null;
      _accountError = null;
      _accountBusy = false;
    });
    widget.onReturnToLogin?.call(message);
  }

  Future<void> _changePassword() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PasswordPage(auth: _auth, change: true),
      ),
    );
    if (changed == true && mounted) {
      widget.onReturnToLogin?.call(
        tr("Kata sandi diperbarui. Silakan masuk kembali."),
      );
    }
  }

  String get _profileInitials {
    final parts = (_profile?['name']?.toString() ?? '').trim().split(
      RegExp(r'\s+'),
    );
    return parts
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part.characters.first.toUpperCase())
        .join();
  }

  List<Widget> _account() => [
    const SizedBox(height: 12),
    Center(
      child: CircleAvatar(
        radius: 34,
        backgroundColor: cream,
        child: _profileInitials.isEmpty
            ? const Icon(Icons.person_outline, color: ochre, size: 30)
            : Text(
                _profileInitials,
                style: const TextStyle(
                  color: ochre,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    ),
    const SizedBox(height: 14),
    Text(
      _profile?['name']?.toString() ??
          (_auth.isLoggedIn ? 'MoneyBook' : tr("Mode lokal")),
      style: Theme.of(context).textTheme.headlineMedium,
      textAlign: TextAlign.center,
    ),
    const SizedBox(height: 8),
    Text(
      _profile?['email']?.toString() ??
          (_auth.isLoggedIn
              ? tr("Akun MoneyBook")
              : tr("Catatan tersedia di perangkat ini.")),
      style: const TextStyle(color: muted),
      textAlign: TextAlign.center,
    ),
    const SizedBox(height: 24),
    if (_accountError != null) ...[
      Text(_accountError!, style: const TextStyle(color: expenseInk)),
      TextButton(onPressed: _loadAccount, child: Text(tr("Coba lagi"))),
    ],
    const Divider(),
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.language_rounded),
      title: Text(tr('Bahasa')),
      subtitle: Text(Language.current.value.nameInLanguage),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final before = Language.current.value;
        await Language.choose(context);
        if (mounted && before != Language.current.value) {
          setState(() => _assistantReply = null);
        }
      },
    ),
    const Divider(),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: const Icon(Icons.visibility_outlined),
      title: Text(tr("Sembunyikan total saldo di Beranda")),
      value: _hideBalance,
      onChanged: _privacyBusy ? null : _setHideBalance,
    ),
    const Divider(),
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.settings_outlined),
      title: Text(tr("Pengaturan data")),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _open(_View.settings),
    ),
    const Divider(),
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.lock_outline),
      title: Text(tr("Perlindungan data")),
      subtitle: Text(tr("Catatan lokal")),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr("Perlindungan data")),
          content: Text(
            tr(
              "Foto nota dan target tabungan tersimpan di perangkat ini. Ikon mata di Beranda menyembunyikan total saldo.",
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr("Tutup")),
            ),
          ],
        ),
      ),
    ),
    const Divider(),
    if (_auth.isLoggedIn) ...[
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.switch_account_outlined),
        title: Text(tr("Ganti akun")),
        trailing: const Icon(Icons.chevron_right),
        onTap: _accountBusy ? null : () => _signOut(switching: true),
      ),
      const Divider(),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.password_outlined),
        title: Text(tr("Ganti kata sandi")),
        trailing: const Icon(Icons.chevron_right),
        onTap: _accountBusy ? null : _changePassword,
      ),
      const Divider(),
    ],
    ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(_auth.isLoggedIn ? Icons.logout : Icons.login),
      title: Text(
        _auth.isLoggedIn ? tr("Keluar dari akun") : tr("Masuk atau daftar"),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: _accountBusy ? null : (_auth.isLoggedIn ? _signOut : _signIn),
    ),
  ];

  Future<void> _clearEntries() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr("Hapus semua catatan?")),
        content: Text(
          tr(
            "Tindakan ini tidak dapat dibatalkan. Salin catatan terlebih dahulu jika masih diperlukan.",
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _copy(
              exportJson(_entries, wallets: _walletsList),
              tr("Salinan JSON catatan disalin."),
            ),
            child: Text(tr("Salin catatan")),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr("Batal")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: expenseInk),
            child: Text(tr("Hapus semua")),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    _startWork(tr("Menghapus catatan"));
    try {
      await widget.repository.clear();
      await _reload();
      _message(tr("Semua catatan dihapus."));
      await _syncIfSignedIn();
    } catch (error) {
      _message(
        error is FormatException
            ? localizedError(error.message)
            : tr("Data belum dihapus. Coba lagi."),
      );
    } finally {
      _finishWork();
    }
  }

  List<Widget> _settings() => [
    const SizedBox(height: 14),
    Text(
      tr("Kelola salinan catatan dan data yang tersimpan di perangkat ini."),
      style: TextStyle(color: muted, height: 1.6),
    ),
    const SizedBox(height: 20),
    const Divider(height: 1),
    _settingsRow(
      Icons.copy_all_outlined,
      tr("Salin catatan (JSON)"),
      tr("Seluruh transaksi"),
      () => _copy(
        exportJson(_entries, wallets: _walletsList),
        tr("Salinan JSON catatan disalin."),
      ),
    ),
    _settingsRow(
      Icons.bar_chart_outlined,
      tr("Salin rekap (CSV)"),
      tr("Pilih periode dari rekap"),
      () => _open(_View.reports),
    ),
    _settingsRow(
      Icons.delete_outline,
      tr("Hapus semua catatan"),
      tr("Perlu konfirmasi"),
      _clearEntries,
      color: expenseInk,
    ),
    if (_notificationImport.supported)
      _settingsRow(
        Icons.notifications_none,
        tr("Impor dari notifikasi"),
        tr("Pengaturan Android dan draf transaksi"),
        _openNotificationImport,
      ),
  ];

  Widget _settingsRow(
    IconData icon,
    String label,
    String detail,
    VoidCallback onTap, {
    Color color = ochre,
  }) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: MoneyIconTile(
          icon,
          color: color,
          fill: color == expenseInk ? blush : cream,
        ),
        title: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: color == expenseInk ? color : ink,
          ),
        ),
        subtitle: Text(
          detail,
          style: const TextStyle(color: muted, fontSize: 11),
        ),
        trailing: const Icon(Icons.chevron_right, color: muted, size: 17),
        onTap: onTap,
      ),
      const Divider(height: 1),
    ],
  );

  Future<void> _openNotificationImport() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => NotificationImportPage(
        service: _notificationImport,
        onReview: (draft) async {
          final result = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => EntryEditor(
                repository: widget.repository,
                kind: draft.kind,
                wallets: _walletsList,
                initialWallet: LedgerWallet.ewallet,
                notification: draft,
              ),
            ),
          );
          if (result == true && mounted) await _reload();
          return result;
        },
      ),
    ),
  );

  Widget _title(String text) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );

  Widget _empty(String title, String detail, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 22),
    child: Column(
      children: [
        CircleAvatar(
          radius: 30,
          backgroundColor: cream,
          child: Icon(icon, size: 27, color: ochre),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          detail,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted),
        ),
      ],
    ),
  );

  List<Widget> _groupedEntries(List<LedgerEntry> entries) {
    final rows = <Widget>[];
    String? previousDate;
    for (final entry in entries) {
      final date = dayKey(entry.date);
      if (previousDate != date) {
        previousDate = date;
        rows.add(
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 7),
            child: Text(
              DateFormat(
                'dd MMMM',
                Language.dateLocale,
              ).format(entry.date).toUpperCase(),
              style: const TextStyle(
                color: muted,
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
      }
      rows.add(_entry(entry));
    }
    return rows;
  }

  Widget _entry(LedgerEntry entry) {
    final incoming = entry.kind == EntryKind.income;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 59,
          minVerticalPadding: 4,
          leading: MoneyIconTile(
            incoming ? Icons.call_received_rounded : Icons.call_made_rounded,
            fill: incoming ? cream : blush,
            color: incoming ? ochre : expenseInk,
          ),
          title: Text(
            entry.merchant.isEmpty ? tr(entry.category) : entry.merchant,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
          subtitle: Text(
            _view == _View.home
                ? '${DateFormat('d MMM', Language.dateLocale).format(entry.date)} · ${walletLabel(entry.wallet)}'
                : '${tr(entry.category)} · ${walletLabel(entry.wallet)}${entry.receiptHash == null ? '' : tr(" · Nota")}',
            maxLines: 2,
            style: const TextStyle(color: muted, fontSize: 11),
          ),
          trailing: Text(
            '${incoming ? '+' : '−'}${money(entry.amount)}',
            style: TextStyle(
              color: incoming ? ochre : expenseInk,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          onTap: () {
            _selectedEntry = entry;
            _open(_View.transaction);
          },
        ),
        const Divider(height: 1),
      ],
    );
  }

  Widget _valueRow(String label, String value) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: const TextStyle(color: muted)),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
      const Divider(height: 1),
    ],
  );

  List<Widget> _transaction() {
    final entry = _selectedEntry!;
    final incoming = entry.kind == EntryKind.income;
    return [
      const SizedBox(height: 12),
      Center(
        child: CircleAvatar(
          radius: 33,
          backgroundColor: incoming ? cream : blush,
          child: Icon(
            incoming ? Icons.south_west : Icons.north_east,
            size: 30,
            color: incoming ? ochre : expenseInk,
          ),
        ),
      ),
      const SizedBox(height: 18),
      Text(
        '${incoming ? '+' : '−'}${money(entry.amount)}',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 8),
      Text(
        entry.merchant.isEmpty ? tr(entry.category) : entry.merchant,
        textAlign: TextAlign.center,
        style: const TextStyle(color: muted, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 24),
      _valueRow(tr("Tanggal"), dateLabel(entry.date)),
      _valueRow(tr("Kategori"), tr(entry.category)),
      _valueRow(tr("Dompet"), walletLabel(entry.wallet)),
      if (entry.note.isNotEmpty) _valueRow(tr("Catatan"), entry.note),
      if (_receiptIds.contains(entry.id))
        _settingsRow(
          Icons.image_outlined,
          tr("Lihat foto nota"),
          tr("Bukti pengeluaran"),
          () => _openPhoto(entry),
        ),
      if (entry.items.isNotEmpty) ...[
        _title(tr("Rincian item struk")),
        for (final item in entry.items)
          _valueRow('${item.quantity} × ${item.label}', money(item.total)),
      ],
      const SizedBox(height: 20),
      OutlinedButton(
        onPressed: () => _edit(existing: entry),
        child: Text(tr("Ubah catatan")),
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: paper,
          foregroundColor: ink,
        ),
        onPressed: () => _delete(entry),
        icon: const Icon(Icons.delete_outline),
        label: Text(tr("Hapus catatan")),
      ),
    ];
  }

  Future<void> _openPhoto(LedgerEntry entry, {bool fromBook = false}) async {
    final openEntry = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReceiptPhotoPage(
          repository: widget.repository,
          entry: entry,
          linkToTransaction: fromBook,
        ),
      ),
    );
    if (openEntry == true && mounted) {
      _selectedEntry = entry;
      _open(_View.transaction);
    }
  }

  List<Widget> _receiptBook() {
    final receipts = _entries
        .where((entry) => _receiptIds.contains(entry.id))
        .toList();
    return [
      if (receipts.isEmpty) ...[
        _empty(
          tr("Belum ada foto nota"),
          tr(
            "Foto akan muncul di sini setelah kamu menyimpan pengeluaran dari hasil scan.",
          ),
          Icons.receipt_long_outlined,
        ),
        FilledButton.icon(
          onPressed: () => _open(_View.scan),
          icon: const Icon(Icons.document_scanner_rounded),
          label: Text(tr("Scan nota")),
        ),
      ],
      for (final entry in receipts) ...[
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const MoneyIconTile(Icons.receipt_long_outlined),
          title: Text(
            entry.merchant.isEmpty ? tr(entry.category) : entry.merchant,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          subtitle: Text(
            dateLabel(entry.date),
            style: const TextStyle(color: muted),
          ),
          trailing: Text(
            money(entry.amount),
            style: const TextStyle(color: ochre, fontWeight: FontWeight.w800),
          ),
          onTap: () => _openPhoto(entry, fromBook: true),
        ),
        const Divider(height: 1),
      ],
    ];
  }

  int _savedFor(SavingsGoal goal) => _deposits
      .where((item) => item.goalId == goal.id)
      .fold(0, (sum, item) => sum + item.amount);

  Future<void> _savingsForm({SavingsGoal? goal}) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SavingsForm(
          repository: widget.repository,
          goal: goal,
          wallets: _walletsList,
          entries: _entries,
          deposits: _deposits,
        ),
      ),
    );
    if (changed == true && mounted) {
      await _reload();
      _message(goal == null ? tr("Target dibuat.") : tr("Setoran tercatat."));
    }
  }

  List<Widget> _savings() => [
    if (_goals.isEmpty)
      _empty(
        tr("Belum ada target"),
        tr("Buat target dan sisihkan uang dari dompetmu."),
        Icons.savings_outlined,
      ),
    for (final goal in _goals)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: white,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: line),
            borderRadius: BorderRadius.circular(14),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              _selectedGoal = goal;
              _open(_View.savingsDetail);
            },
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MoneyIconTile(savingsIcon(goal.category)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          goal.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          tr(goal.category),
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        SavingsProgress(goal: goal, saved: _savedFor(goal)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: ochre),
                ],
              ),
            ),
          ),
        ),
      ),
    const SizedBox(height: 8),
    FilledButton.icon(
      onPressed: () => _savingsForm(),
      icon: const Icon(Icons.add_rounded),
      label: Text(tr("Buat target")),
    ),
  ];

  Future<void> _deleteGoal(SavingsGoal goal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr("Hapus target?")),
        content: Text(
          tr("Alokasi target kembali menjadi saldo tersedia di dompet asal."),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr("Batal")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr("Hapus target")),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _startWork(tr("Menghapus target"));
    try {
      await widget.repository.deleteGoal(goal.id);
      await _reload();
      _message(tr("Target dihapus."));
      _finishWork();
      if (mounted) _back();
    } catch (_) {
      _message(tr("Target belum dapat dihapus. Coba lagi."));
    } finally {
      _finishWork();
    }
  }

  List<Widget> _savingsDetail() {
    final goal = _selectedGoal;
    if (goal == null) return [];
    final deposits = _deposits.where((item) => item.goalId == goal.id);
    final due = goal.due;
    return [
      Row(
        children: [
          MoneyIconTile(savingsIcon(goal.category), size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  goal.name,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(tr(goal.category), style: const TextStyle(color: muted)),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      SavingsProgress(goal: goal, saved: _savedFor(goal)),
      if (due != null) _valueRow(tr("Tenggat"), dateLabel(due)),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: () => _savingsForm(goal: goal),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr("Tambah setoran")),
      ),
      const SizedBox(height: 12),
      const Divider(height: 1),
      if (deposits.isEmpty)
        Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text(tr("Belum ada setoran.")),
        ),
      for (final item in deposits)
        _valueRow(
          '${walletLabel(_walletsList.where((w) => w.id == item.walletId).firstOrNull ?? LedgerWallet(item.walletId, item.walletId, WalletKind.general))} · ${dateLabel(item.date)}',
          money(item.amount),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => _deleteGoal(goal),
          child: Text(tr("Hapus target"), style: TextStyle(color: expenseInk)),
        ),
      ),
    ];
  }

  Widget _period() => Row(
    children: [
      IconButton(
        tooltip: tr("Bulan sebelumnya"),
        onPressed: _month.year <= 2000 && _month.month == 1
            ? null
            : () => setState(
                () => _month = DateTime(_month.year, _month.month - 1),
              ),
        icon: const Icon(Icons.chevron_left),
      ),
      Expanded(
        child: Text(
          monthLabel(_month),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      IconButton(
        tooltip: tr("Bulan berikutnya"),
        onPressed: _month.year >= 2100 && _month.month == 12
            ? null
            : () => setState(
                () => _month = DateTime(_month.year, _month.month + 1),
              ),
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
  Widget _metric(String label, int value, Color color) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 6),
        Text(
          money(value),
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
      ],
    ),
  );
  Widget _shortcut(Key key, IconData icon, String label, VoidCallback onTap) =>
      Expanded(
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Column(
              children: [
                MoneyIconTile(
                  icon,
                  size: 49,
                  fill: key == const Key('open-scan') ? gold : cream,
                  color: brown,
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _sectionHeader(String title, String action, VoidCallback onTap) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          textStyle: const TextStyle(
            fontFamily: 'MoneySans',
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        child: Text(action),
      ),
    ],
  );

  IconData _walletIcon(LedgerWallet wallet) => switch (wallet.kind) {
    WalletKind.general => Icons.account_balance_wallet_outlined,
    WalletKind.cash => Icons.payments_outlined,
    WalletKind.bank => Icons.account_balance_outlined,
    WalletKind.ewallet => Icons.phone_android_rounded,
  };

  Widget _walletRow(LedgerWallet wallet) {
    final entries = filterEntries(_entries, wallet: wallet);
    final balance = LedgerSummary(entries).balance;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          minTileHeight: 54,
          minVerticalPadding: 4,
          leading: MoneyIconTile(_walletIcon(wallet)),
          title: Text(
            walletLabel(wallet),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          subtitle: _view == _View.home
              ? null
              : Text(
                  tr("{0} catatan", [entries.length]),
                  style: const TextStyle(color: muted, fontSize: 11),
                ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                money(balance),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: muted, size: 16),
            ],
          ),
          onTap: () {
            _selectedWallet = wallet;
            _open(_View.walletDetail);
          },
        ),
        const Divider(height: 1),
      ],
    );
  }

  List<Widget> _wallets() => [
    const SizedBox(height: 8),
    Text(tr("Saldo semua dompet"), style: TextStyle(color: muted)),
    const SizedBox(height: 6),
    Text(
      money(LedgerSummary(_entries).balance),
      style: Theme.of(context).textTheme.headlineMedium,
    ),
    const SizedBox(height: 22),
    const Divider(height: 1),
    for (final wallet in _walletsList) _walletRow(wallet),
    const SizedBox(height: 24),
    FilledButton.icon(
      onPressed: () => _open(_View.addWallet),
      icon: const Icon(Icons.add),
      label: Text(tr("Tambah dompet")),
    ),
    const SizedBox(height: 16),
    Text(
      tr("Saldo berasal dari transaksi yang kamu catat."),
      style: TextStyle(color: muted),
    ),
  ];

  List<Widget> _walletDetail() {
    final wallet = _selectedWallet!;
    final all = filterEntries(_entries, wallet: wallet);
    final list = filterEntries(all, month: _month);
    return [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: MoneyIconTile(_walletIcon(wallet), size: 48),
        title: Text(
          walletLabel(wallet),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        subtitle: Text(tr("Saldo tercatat"), style: TextStyle(color: muted)),
      ),
      const SizedBox(height: 12),
      Text(
        money(LedgerSummary(all).balance),
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      if (reservedIn(_deposits, wallet.id) > 0)
        _valueRow(
          tr("Saldo tersedia"),
          money(availableIn(_entries, _deposits, wallet.id)),
        ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => _edit(kind: EntryKind.income, wallet: wallet),
              child: Text(tr("+ Catat pemasukan"), textAlign: TextAlign.center),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton(
              onPressed: () => _edit(wallet: wallet),
              child: Text(tr("− Pengeluaran"), textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      _period(),
      const Divider(height: 1),
      if (list.isEmpty)
        Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Text(tr("Belum ada catatan.")),
        ),
      ..._groupedEntries(list),
      const SizedBox(height: 12),
      TextButton(
        onPressed: () => _open(_View.history, wallet: wallet),
        child: Text(tr("Lihat semua catatan")),
      ),
    ];
  }

  List<Widget> _dashboard() {
    final all = LedgerSummary(_entries);
    final period = LedgerSummary(
      filterEntries(_entries, month: DateTime.now()),
    );
    return [
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: [Color(0xFF30220F), Color(0xFF5A3B11), Color(0xFF7D5417)],
              stops: [0, .69, 1],
            ),
          ),
          child: CustomPaint(
            painter: const _BalanceRings(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        tr("TOTAL SALDO"),
                        style: TextStyle(
                          color: Color(0xFFF3D18B),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      IconButton(
                        key: const Key('toggle-balance'),
                        tooltip: _hideBalance
                            ? tr("Tampilkan saldo")
                            : tr("Sembunyikan saldo"),
                        onPressed: () => _setHideBalance(!_hideBalance),
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 30,
                        ),
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          _hideBalance
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: const Color(0xFFF3D18B),
                          size: 17,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    _privateAmount(all.balance),
                    key: const Key('dashboard-balance'),
                    style: const TextStyle(
                      color: white,
                      fontSize: 33,
                      height: 1.06,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: Color(0xFF967344)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _balanceMetric(
                        Icons.south_west,
                        tr("Masuk bulan ini"),
                        period.income,
                      ),
                      _balanceMetric(
                        Icons.north_east,
                        tr("Keluar bulan ini"),
                        period.expense,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _shortcut(
            const Key('add-income'),
            Icons.call_received_rounded,
            tr("Pemasukan"),
            () => _edit(kind: EntryKind.income),
          ),
          _shortcut(
            const Key('add-expense'),
            Icons.call_made_rounded,
            tr("Pengeluaran"),
            _edit,
          ),
          _shortcut(
            const Key('open-scan'),
            _View.scan.icon,
            tr("Scan nota"),
            () => _open(_View.scan),
          ),
          _shortcut(
            const Key('open-budget'),
            _View.budget.icon,
            tr("Anggaran"),
            () => _open(_View.budget),
          ),
        ],
      ),
      const SizedBox(height: 12),
      const Divider(height: 1),
      _settingsRow(
        Icons.savings_outlined,
        tr("Target tabungan"),
        _goals.isEmpty
            ? tr("Mulai menabung untuk rencanamu")
            : tr("{0} target", [_goals.length]),
        () => _open(_View.savings),
      ),
      if (_deposits.isNotEmpty)
        _valueRow(
          tr("Dialokasikan ke target"),
          money(_deposits.fold(0, (sum, item) => sum + item.amount)),
        ),
      _sectionHeader(
        tr("Dompet"),
        tr("Lihat semua"),
        () => _open(_View.wallets),
      ),
      ..._walletsList
          .where(
            (wallet) =>
                wallet != LedgerWallet.general ||
                _entries.any((entry) => entry.wallet == wallet),
          )
          .take(3)
          .map(_walletRow),
      const SizedBox(height: 5),
      _sectionHeader(
        tr("Terbaru"),
        tr("Lihat semua"),
        () => _open(_View.history),
      ),
      if (_entries.isEmpty)
        Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text(tr("Belum ada catatan."), style: TextStyle(color: muted)),
        )
      else
        ..._entries.take(5).map(_entry),
    ];
  }

  Widget _balanceMetric(IconData icon, String label, int amount) => Expanded(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: const Color(0xFFF4C977), size: 15),
        const SizedBox(width: 6),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFFFAE8C6),
                  fontSize: 10.5,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                money(amount),
                style: const TextStyle(
                  color: white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> _editBudget(int? current) async {
    final month = _monthKey;
    final result = await showDialog<int>(
      context: context,
      builder: (_) =>
          _BudgetDialog(month: monthLabel(_month), current: current),
    );
    if (result == null || !mounted) return;
    _startWork(tr("Menyimpan anggaran"));
    try {
      await widget.repository.saveBudget(month, result == 0 ? null : result);
      await _reload();
    } catch (_) {
      _message(tr("Anggaran belum tersimpan. Coba lagi."));
    } finally {
      _finishWork();
    }
  }

  List<Widget> _budget() {
    final limit = _budgets[_monthKey];
    final spent = LedgerSummary(filterEntries(_entries, month: _month)).expense;
    final remaining = limit == null ? 0 : limit - spent;
    final share = limit == null ? 0.0 : spent / limit;
    return [
      _period(),
      const Divider(height: 1),
      const SizedBox(height: 22),
      Text(tr("Pengeluaran bulan ini"), style: TextStyle(color: muted)),
      const SizedBox(height: 8),
      Text(money(spent), style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 22),
      const Divider(height: 1),
      if (limit == null)
        _empty(
          tr("Tetapkan batas belanja"),
          tr("Pilih nominal batas pengeluaran untuk bulan ini."),
          Icons.track_changes_rounded,
        )
      else ...[
        _title(tr("Pemakaian anggaran")),
        _amountBar(
          tr("Terpakai"),
          '${(share * 100).round()}%',
          share,
          color: remaining < 0 ? expenseInk : ochre,
        ),
        const SizedBox(height: 18),
        _valueRow(tr("Batas bulanan"), money(limit)),
        _valueRow(
          remaining < 0 ? tr("Melebihi batas") : tr("Sisa anggaran"),
          money(remaining.abs()),
        ),
      ],
      const SizedBox(height: 22),
      if (limit == null)
        FilledButton.icon(
          onPressed: () => _editBudget(null),
          icon: const Icon(Icons.add),
          label: Text(tr("Atur anggaran")),
        )
      else
        OutlinedButton(
          onPressed: () => _editBudget(limit),
          child: Text(tr("Ubah anggaran")),
        ),
    ];
  }

  List<Widget> _history() {
    final query = _search.trim().toLowerCase();
    final list =
        filterEntries(_entries, month: _month, kind: _kind, wallet: _wallet)
            .where(
              (entry) =>
                  query.isEmpty ||
                  [
                    entry.merchant,
                    entry.category,
                    tr(entry.category),
                    entry.note,
                  ].any((value) => value.toLowerCase().contains(query)),
            )
            .toList();
    return [
      _period(),
      const SizedBox(height: 12),
      TextField(
        key: const Key('search'),
        decoration: InputDecoration(
          hintText: tr("Cari toko, kategori, atau catatan"),
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _search.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: tr("Hapus kata pencarian"),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _search = '');
                  },
                ),
        ),
        controller: _searchController,
        onChanged: (v) => setState(() => _search = v),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ChoiceChip(
            label: Text(tr("Semua")),
            selected: _kind == null,
            onSelected: (_) => setState(() => _kind = null),
          ),
          ...EntryKind.values.map(
            (k) => ChoiceChip(
              label: Text(
                k == EntryKind.income ? tr("Pemasukan") : tr("Pengeluaran"),
              ),
              selected: _kind == k,
              onSelected: (_) => setState(() => _kind = k),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: PopupMenuButton<String>(
          tooltip: tr("Filter dompet"),
          position: PopupMenuPosition.under,
          onSelected: (id) => setState(
            () => _wallet = _walletsList
                .where((wallet) => wallet.id == id)
                .firstOrNull,
          ),
          itemBuilder: (_) => [
            PopupMenuItem(value: '', child: Text(tr("Semua dompet"))),
            for (final wallet in _walletsList)
              PopupMenuItem(value: wallet.id, child: Text(walletLabel(wallet))),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: _wallet == null ? white : cream,
              border: Border.all(color: line),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 14,
                  color: ochre,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    _wallet == null
                        ? tr("Semua dompet")
                        : walletLabel(_wallet!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.expand_more, size: 14, color: muted),
              ],
            ),
          ),
        ),
      ),
      if (list.isEmpty)
        _empty(
          _search.isEmpty
              ? tr("Belum ada catatan")
              : tr("Belum ada catatan yang cocok"),
          tr("Pilih bulan lain atau tambahkan transaksi."),
          Icons.manage_search,
        )
      else
        ..._groupedEntries(list),
      if (list.isEmpty)
        FilledButton.icon(
          onPressed: () => _edit(),
          icon: const Icon(Icons.add),
          label: Text(tr("Tambah pengeluaran")),
        ),
    ];
  }

  Future<void> _setHideBalance(bool value) async {
    if (_privacyBusy) return;
    setState(() {
      _privacyBusy = true;
      _hideBalance = value;
    });
    try {
      await widget.repository.saveHideBalance(value);
    } catch (_) {
      if (mounted) setState(() => _hideBalance = !value);
      _message(tr("Pengaturan saldo belum tersimpan."));
    } finally {
      if (mounted) setState(() => _privacyBusy = false);
    }
  }

  List<Widget> _walletForm() => [
    _WalletForm(
      onSave: (label, kind) async {
        _startWork(tr("Menyimpan dompet"));
        try {
          await widget.repository.addWallet(label, kind);
          await _reload();
        } finally {
          _finishWork();
        }
        if (mounted && _view == _View.addWallet) _back();
      },
    ),
  ];

  List<Widget> _categoryDetail() {
    final all = filterEntries(_entries, month: _month, kind: EntryKind.expense);
    final list = filterEntries(all, category: _categoryDetailName);
    final amount = LedgerSummary(list).expense;
    final total = LedgerSummary(all).expense;
    final share = total == 0 ? 0.0 : amount / total;
    return [
      _period(),
      const Divider(height: 1),
      const SizedBox(height: 20),
      Text(
        tr(_categoryDetailName!),
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      Text(money(amount), style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      Text(
        tr("{0}% dari total pengeluaran", [(share * 100).round()]),
        style: const TextStyle(color: muted),
      ),
      const SizedBox(height: 20),
      _amountBar(
        tr("Bagian dari pengeluaran"),
        '${(share * 100).round()}%',
        share,
      ),
      const SizedBox(height: 12),
      const Divider(height: 1),
      if (list.isEmpty)
        Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Text(tr("Belum ada pengeluaran pada kategori ini.")),
        ),
      ..._groupedEntries(list),
    ];
  }

  Widget _amountBar(
    String label,
    String value,
    double share, {
    Color color = ochre,
  }) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700, color: muted),
          ),
        ],
      ),
      const SizedBox(height: 9),
      LinearProgressIndicator(
        value: share.clamp(0.0, 1.0).toDouble(),
        minHeight: 6,
        color: color,
        backgroundColor: cream,
        borderRadius: BorderRadius.circular(6),
        semanticsLabel: label,
      ),
    ],
  );

  Future<void> _copy(String data, String success) async {
    try {
      await Clipboard.setData(ClipboardData(text: data));
      _message(success);
    } catch (_) {
      _message(tr("Data belum tersalin. Coba lagi."));
    }
  }

  void _back() {
    if (_blocking || _view == _View.home) return;
    setState(() => _view = _trail.isEmpty ? _View.home : _trail.removeLast());
  }

  Future<void> _openStatementImport() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => StatementImportPage(
          repository: widget.repository,
          wallets: _walletsList,
          onSaved: _reload,
        ),
      ),
    );
    if (mounted) {
      await _reload();
      await _syncIfSignedIn();
    }
  }

  List<Widget> _scanView() => [
    const SizedBox(height: 20),
    Text(
      tr("Pindai nota belanja"),
      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
    ),
    const SizedBox(height: 9),
    Text(
      tr("Siapkan foto nota yang terang dan utuh."),
      style: TextStyle(color: muted),
    ),
    const SizedBox(height: 20),
    Container(
      height: 192,
      decoration: BoxDecoration(
        color: const Color(0xFFFAF7EF),
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(17),
      ),
      child: const CustomPaint(painter: _ScanGuide()),
    ),
    const SizedBox(height: 26),
    Row(
      children: [
        _scanAction(
          const Key('scan-camera'),
          Icons.camera_alt_outlined,
          'Foto nota',
          ReceiptSource.camera,
        ),
        const SizedBox(width: 14),
        _scanAction(
          const Key('scan-gallery'),
          Icons.photo_library_outlined,
          'Dari galeri',
          ReceiptSource.gallery,
        ),
      ],
    ),
    const SizedBox(height: 12),
    OutlinedButton.icon(
      onPressed: _openStatementImport,
      icon: const Icon(Icons.account_balance_outlined),
      label: Text(tr("Impor mutasi rekening")),
    ),
    if (_scanError != null) ...[
      const SizedBox(height: 14),
      Text(_scanError!, style: const TextStyle(color: expenseInk)),
      TextButton(
        onPressed: () => _scan(_lastSource),
        child: Text(tr("Coba lagi")),
      ),
    ],
    const SizedBox(height: 19),
    TextButton(onPressed: _edit, child: Text(tr("Catat manual"))),
    const SizedBox(height: 14),
    const Divider(height: 1),
    const SizedBox(height: 24),
    Text(
      tr("Periksa nominal dan tanggal sebelum menyimpan."),
      textAlign: TextAlign.center,
      style: TextStyle(color: muted, fontSize: 11),
    ),
  ];

  Widget _scanAction(
    Key key,
    IconData icon,
    String label,
    ReceiptSource source,
  ) {
    final content = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 24),
        const SizedBox(height: 9),
        Text(label, textAlign: TextAlign.center),
      ],
    );
    return Expanded(
      child: SizedBox(
        height: 92,
        child: source == ReceiptSource.camera
            ? FilledButton(
                key: key,
                style: FilledButton.styleFrom(
                  backgroundColor: gold,
                  foregroundColor: brown,
                ),
                onPressed: () => _scan(source),
                child: content,
              )
            : OutlinedButton(
                key: key,
                style: OutlinedButton.styleFrom(foregroundColor: brown),
                onPressed: () => _scan(source),
                child: content,
              ),
      ),
    );
  }

  void _askAssistant([String? preset]) {
    final question = (preset ?? _assistantController.text).trim();
    if (question.isEmpty) return;
    final summary = LedgerSummary(filterEntries(_entries, month: _month));
    final ranked = summary.categories.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = ranked.isEmpty ? null : ranked.first;
    final q = question.toLowerCase();
    String answer;
    if (const [
      'hemat',
      'kurangi',
      'boros',
      'jimat',
      'save',
      'spend less',
    ].any(q.contains)) {
      answer = top == null
          ? tr(
              "Belum ada pengeluaran pada periode ini. Catat transaksi terlebih dahulu agar saya bisa memberi saran yang lebih tepat.",
            )
          : tr(
              "Kategori dengan pengeluaran terbesar adalah {0}, sebesar {1}. Coba periksa transaksi di kategori ini dan tentukan batas yang realistis untuk bulan berikutnya.",
              [tr(top.key), money(top.value)],
            );
    } else if (const ['anggaran', 'budget', 'bajet'].any(q.contains)) {
      final limit = _budgets[_monthKey];
      if (limit == null) {
        answer = tr(
          "Kamu belum mengatur anggaran untuk {0}. Buka menu Anggaran bulanan untuk menetapkan batas pengeluaran.",
          [monthLabel(_month)],
        );
      } else {
        final rest = limit - summary.expense;
        answer = rest >= 0
            ? tr("Anggaran {0}. Pengeluaran {1}. Sisa anggaran {2}.", [
                money(limit),
                money(summary.expense),
                money(rest),
              ])
            : tr(
                "Pengeluaran sudah melewati anggaran sebesar {0}. Periksa kembali transaksi dan kurangi pengeluaran yang tidak mendesak.",
                [money(rest.abs())],
              );
      }
    } else if (const [
      'saldo',
      'uang',
      'sisa',
      'balance',
      'cash flow',
      'baki',
      'aliran tunai',
    ].any(q.contains)) {
      answer = tr(
        "Arus kas periode {0} adalah {1}. Pemasukan tercatat {2} dan pengeluaran {3}.",
        [
          monthLabel(_month),
          money(summary.balance),
          money(summary.income),
          money(summary.expense),
        ],
      );
    } else if (const [
      'kategori',
      'terbesar',
      'tertinggi',
      'category',
      'biggest',
      'top spending',
    ].any(q.contains)) {
      answer = top == null
          ? tr("Belum ada kategori pengeluaran yang tercatat pada periode ini.")
          : tr(
              "Pengeluaran terbesar ada pada kategori {0}, yaitu {1}. Kategori ini menyumbang {2}% dari total pengeluaran.",
              [
                tr(top.key),
                money(top.value),
                (top.value / (summary.expense == 0 ? 1 : summary.expense) * 100)
                    .round(),
              ],
            );
    } else {
      answer = tr(
        "Saya bisa membantu membaca saldo, pengeluaran terbesar, anggaran, dan peluang penghematan dari catatan {0}. Coba tanyakan salah satu topik tersebut.",
        [monthLabel(_month)],
      );
    }
    setState(() {
      _assistantReply = answer;
      _assistantController.clear();
    });
  }

  List<Widget> _insights() {
    final current = LedgerSummary(filterEntries(_entries, month: _month));
    final previousMonth = DateTime(_month.year, _month.month - 1);
    final previous = LedgerSummary(
      filterEntries(_entries, month: previousMonth),
    );
    final ranked = current.categories.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = ranked.isEmpty ? null : ranked.first;
    final limit = _budgets[_monthKey];
    final remaining = limit == null ? null : limit - current.expense;
    final expenseChange = previous.expense == 0
        ? null
        : ((current.expense - previous.expense) / previous.expense * 100);
    final advice = <({IconData icon, String title, String detail})>[];
    if (_entries.isEmpty) {
      advice.add((
        icon: Icons.edit_note_rounded,
        title: tr("Mulai dari satu catatan"),
        detail: tr(
          "Tambahkan pemasukan atau pengeluaran agar MoneyBook bisa membaca pola keuanganmu.",
        ),
      ));
    } else {
      if (current.income == 0 && current.expense > 0) {
        advice.add((
          icon: Icons.info_outline_rounded,
          title: tr("Belum ada pemasukan bulan ini"),
          detail: tr(
            "Catat pemasukan agar ringkasan arus kas bulan ini lebih lengkap.",
          ),
        ));
      }
      if (top != null) {
        advice.add((
          icon: Icons.category_outlined,
          title: tr("Kategori terbesar: {0}", [tr(top.key)]),
          detail: tr(
            "Pengeluaran kategori ini mencapai {0} atau {1}% dari total pengeluaran bulan ini.",
            [
              money(top.value),
              (top.value / (current.expense == 0 ? 1 : current.expense) * 100)
                  .round(),
            ],
          ),
        ));
      }
      if (remaining != null && remaining < 0) {
        advice.add((
          icon: Icons.warning_amber_rounded,
          title: tr("Anggaran sudah terlampaui"),
          detail: tr(
            "Pengeluaran melewati batas sebesar {0}. Tinjau transaksi yang belum penting.",
            [money(remaining.abs())],
          ),
        ));
      } else if (remaining != null) {
        advice.add((
          icon: Icons.savings_outlined,
          title: tr("Anggaran masih tersedia"),
          detail: tr(
            "Sisa anggaran bulan ini {0}. Gunakan batas ini sebagai panduan belanja.",
            [money(remaining)],
          ),
        ));
      }
      if (expenseChange != null) {
        advice.add((
          icon: expenseChange > 0 ? Icons.trending_up : Icons.trending_down,
          title: expenseChange > 0
              ? tr("Pengeluaran meningkat")
              : tr("Pengeluaran menurun"),
          detail: tr("Pengeluaran {0}% {1} dibanding bulan sebelumnya.", [
            expenseChange.abs().toStringAsFixed(0),
            expenseChange > 0 ? tr("lebih tinggi") : tr("lebih rendah"),
          ]),
        ));
      }
      if (advice.isEmpty) {
        advice.add((
          icon: Icons.check_circle_outline_rounded,
          title: tr("Catatanmu sudah mulai terbaca"),
          detail: tr(
            "Terus catat transaksi agar analisis bulanan semakin berguna.",
          ),
        ));
      }
    }
    return [
      _period(),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF30220F), Color(0xFF80530B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: Color(0x33FFFFFF),
              child: Icon(Icons.auto_awesome, color: Color(0xFFFFE3A3)),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr("Asisten MoneyBook"),
                    style: TextStyle(
                      color: white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    tr(
                      "Analisis berdasarkan catatan yang tersimpan di perangkat.",
                    ),
                    style: TextStyle(color: Color(0xFFF4E5C8), fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          _metric(tr("Pemasukan"), current.income, ochre),
          _metric(tr("Pengeluaran"), current.expense, expenseInk),
        ],
      ),
      const SizedBox(height: 8),
      _valueRow(tr("Arus kas bulan ini"), money(current.balance)),
      _title(tr("Insight untukmu")),
      for (final item in advice)
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: white,
            border: Border.all(color: line),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MoneyIconTile(item.icon, size: 38),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      item.detail,
                      style: const TextStyle(
                        color: muted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      _title(tr("Tanya MoneyBook")),
      TextField(
        controller: _assistantController,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _askAssistant(),
        decoration: InputDecoration(
          hintText: tr("Contoh: bagaimana cara menghemat?"),
          suffixIcon: IconButton(
            tooltip: tr("Kirim pertanyaan"),
            onPressed: _askAssistant,
            icon: const Icon(Icons.send_rounded),
          ),
        ),
      ),
      const SizedBox(height: 9),
      Wrap(
        spacing: 7,
        runSpacing: 7,
        children: [
          ActionChip(
            label: Text(tr("Pengeluaran terbesar")),
            onPressed: () =>
                _askAssistant('Apa kategori pengeluaran terbesar?'),
          ),
          ActionChip(
            label: Text(tr("Sisa anggaran")),
            onPressed: () => _askAssistant('Berapa sisa anggaran saya?'),
          ),
          ActionChip(
            label: Text(tr("Cara menghemat")),
            onPressed: () => _askAssistant('Bagaimana cara menghemat?'),
          ),
        ],
      ),
      if (_assistantReply != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cream,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.auto_awesome, color: ochre, size: 18),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  _assistantReply!,
                  style: const TextStyle(fontSize: 12, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 12),
      Text(
        tr(
          "Catatan: jawaban asisten dihitung dari data lokal menggunakan aturan analisis sederhana. MoneyBook tidak mengirim data transaksi ke layanan AI eksternal.",
        ),
        style: TextStyle(color: muted, fontSize: 10, height: 1.4),
      ),
    ];
  }

  List<Widget> _reports() {
    final list = filterEntries(_entries, month: _month);
    final summary = LedgerSummary(list);
    final categories = summary.categories.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      _period(),
      const Divider(height: 1),
      const SizedBox(height: 18),
      Text(tr("Selisih bulan ini"), style: TextStyle(color: muted)),
      const SizedBox(height: 8),
      Text(
        money(summary.balance),
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          _metric(tr("Pemasukan"), summary.income, ochre),
          _metric(tr("Pengeluaran"), summary.expense, expenseInk),
        ],
      ),
      const SizedBox(height: 18),
      const Divider(height: 1),
      _title(tr("Pengeluaran per kategori")),
      if (categories.isEmpty)
        _empty(
          tr("Belum ada pengeluaran"),
          tr("Rekap akan terisi dari transaksi pada bulan yang dipilih."),
          Icons.pie_chart_outline,
        ),
      for (final category in categories)
        InkWell(
          onTap: () {
            _categoryDetailName = category.key;
            _open(_View.categoryDetail);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: _amountBar(
              tr(category.key),
              money(category.value),
              category.value / summary.expense,
            ),
          ),
        ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: list.isEmpty
            ? null
            : () => _copy(exportCsv(list), tr("Rekap CSV disalin")),
        icon: const Icon(Icons.copy_outlined),
        label: Text(tr("Salin rekap CSV")),
      ),
    ];
  }

  Future<void> _openMenu() async {
    final top = MediaQuery.paddingOf(context).top + 58;
    final width = MediaQuery.sizeOf(context).width;
    final selection = await showGeneralDialog<_View>(
      context: context,
      barrierDismissible: true,
      barrierLabel: tr("Tutup menu"),
      barrierColor: const Color(0x3037270F),
      transitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (ctx, _, _) => SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, top, 20, 16),
            child: SizedBox(
              width: width < 310 ? width - 36 : 280,
              child: Material(
                color: white,
                elevation: 0,
                surfaceTintColor: Colors.transparent,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        key: const Key('menu-profile'),
                        minTileHeight: 52,
                        leading: const CircleAvatar(
                          radius: 17,
                          backgroundColor: cream,
                          child: Icon(
                            Icons.person_outline,
                            color: ochre,
                            size: 17,
                          ),
                        ),
                        title: Text(
                          tr("Profil akun"),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          tr("Lihat dan kelola akun"),
                          style: TextStyle(fontSize: 10, color: muted),
                        ),
                        onTap: () => Navigator.pop(ctx, _View.profile),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 15),
                        child: Divider(height: 1),
                      ),
                      for (final view in const [
                        _View.home,
                        _View.wallets,
                        _View.history,
                        _View.scan,
                        _View.receiptBook,
                        _View.savings,
                        _View.reports,
                        _View.budget,
                        _View.insights,
                        _View.settings,
                      ])
                        ListTile(
                          key: ValueKey('menu-${view.name}'),
                          minTileHeight: 58,
                          leading: Icon(view.icon, color: ochre, size: 19),
                          title: Text(
                            tr(view.label),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          onTap: () => Navigator.pop(ctx, view),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (selection == null || !mounted) return;
    _open(selection);
    _trail.clear();
    if (selection != _View.home) _trail.add(_View.home);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _view == _View.home && !_blocking,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: _view == _View.home
              ? null
              : IconButton(
                  tooltip: tr("Kembali"),
                  onPressed: _blocking ? null : _back,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
          titleSpacing: 22,
          title: _view == _View.home
              ? const Row(
                  children: [
                    MoneyIconTile(
                      Icons.account_balance_wallet_outlined,
                      size: 33,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'MoneyBook',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 19,
                      ),
                    ),
                  ],
                )
              : null,
          actions: [
            IconButton(
              key: const Key('main-menu'),
              tooltip: tr("Buka menu MoneyBook"),
              onPressed: _blocking || _loading || _error != null
                  ? null
                  : _openMenu,
              icon: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: cream,
                    child: Icon(Icons.person_outline, color: ochre, size: 20),
                  ),
                  SizedBox(width: 5),
                  Icon(Icons.keyboard_arrow_down_rounded, size: 16),
                ],
              ),
            ),
            const SizedBox(width: 12),
          ],
        ),
        body: BusyLayer(
          busy: _blocking,
          label:
              _working ??
              (_scanning ? tr("Membaca nota") : tr("Memproses akun")),
          child: SafeArea(
            top: false,
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!),
                          FilledButton(
                            onPressed: _reload,
                            child: Text(tr("Coba lagi")),
                          ),
                        ],
                      ),
                    ),
                  )
                : Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        child: ListView(
                          key: ValueKey('view-${_view.name}'),
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                          children: [
                            if (widget.preview && _view == _View.home)
                              Padding(
                                padding: EdgeInsets.only(top: 8, bottom: 6),
                                child: Text(
                                  tr("Pratinjau browser · catatan sementara"),
                                  style: TextStyle(color: muted, fontSize: 12),
                                ),
                              ),
                            ...switch (_view) {
                              _View.home => _dashboard(),
                              _View.history => _history(),
                              _View.scan => _scanView(),
                              _View.receiptBook => _receiptBook(),
                              _View.savings => _savings(),
                              _View.savingsDetail => _savingsDetail(),
                              _View.reports => _reports(),
                              _View.profile => _account(),
                              _View.wallets => _wallets(),
                              _View.budget => _budget(),
                              _View.insights => _insights(),
                              _View.settings => _settings(),
                              _View.transaction => _transaction(),
                              _View.walletDetail => _walletDetail(),
                              _View.addWallet => _walletForm(),
                              _View.categoryDetail => _categoryDetail(),
                            },
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _BalanceRings extends CustomPainter {
  const _BalanceRings();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFA87525)
      ..strokeWidth = .75
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(Offset(size.width - 17, 41), 38 + i * 12.0, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BalanceRings oldDelegate) => false;
}

class _ScanGuide extends CustomPainter {
  const _ScanGuide();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final stroke = Paint()
      ..color = ochre
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    for (final dx in [-1, 1]) {
      for (final dy in [-1, 1]) {
        final corner = center + Offset(70.0 * dx, 67.0 * dy);
        canvas.drawLine(corner, corner - Offset(20.0 * dx, 0), stroke);
        canvas.drawLine(corner, corner - Offset(0, 20.0 * dy), stroke);
      }
    }
    final receipt = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 69, height: 112),
      const Radius.circular(8),
    );
    canvas.drawRRect(receipt, Paint()..color = white);
    canvas.drawRRect(
      receipt,
      Paint()
        ..color = const Color(0xFFD3B571)
        ..style = PaintingStyle.stroke,
    );
    final label = TextPainter(
      text: const TextSpan(
        text: 'NOTA',
        style: TextStyle(
          fontFamily: 'MoneySans',
          color: ochre,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, center + Offset(-label.width / 2, -42));
    for (var i = 0; i < 5; i++) {
      canvas.drawLine(
        center + Offset(-25, -20 + i * 11.0),
        center + Offset(i.isEven ? 24 : 15, -20 + i * 11.0),
        Paint()
          ..color = line
          ..strokeWidth = 1.5,
      );
    }
    canvas.drawLine(
      center - const Offset(56, 0),
      center + const Offset(56, 0),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ScanGuide oldDelegate) => false;
}

class _WalletForm extends StatefulWidget {
  const _WalletForm({required this.onSave});
  final Future<void> Function(String, WalletKind) onSave;

  @override
  State<_WalletForm> createState() => _WalletFormState();
}

class _WalletFormState extends State<_WalletForm> {
  final _form = GlobalKey<FormState>();
  final _label = TextEditingController();
  WalletKind _kind = WalletKind.bank;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(_label.text, _kind);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is FormatException
              ? localizedError(error.message)
              : tr("Dompet belum tersimpan. Coba lagi."),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr("Nama dompet"),
          style: TextStyle(color: muted, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        TextFormField(
          key: const Key('wallet-name'),
          controller: _label,
          maxLength: 36,
          decoration: InputDecoration(
            hintText: tr("Tabungan kuliah"),
            counterText: '',
          ),
          validator: (value) => value == null || value.trim().isEmpty
              ? tr("Isi nama dompet.")
              : null,
        ),
        const SizedBox(height: 24),
        Text(
          tr("Jenis"),
          style: TextStyle(color: muted, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<WalletKind>(
          initialValue: _kind,
          items: [
            for (final wallet in [
              LedgerWallet.bank,
              LedgerWallet.cash,
              LedgerWallet.ewallet,
            ])
              DropdownMenuItem(
                value: wallet.kind,
                child: Text(walletLabel(wallet)),
              ),
          ],
          onChanged: _saving ? null : (value) => setState(() => _kind = value!),
        ),
        const SizedBox(height: 42),
        Text(
          tr(
            "Dompet mengelompokkan catatan berdasarkan sumber dana. Tambahkan transaksi untuk mengisi saldo.",
          ),
          style: TextStyle(color: muted),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: expenseInk)),
        ],
        const SizedBox(height: 22),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: const Icon(Icons.check),
          label: Text(_saving ? tr("Menyimpan…") : tr("Simpan dompet")),
        ),
      ],
    ),
  );
}

class _BudgetDialog extends StatefulWidget {
  const _BudgetDialog({required this.month, this.current});
  final String month;
  final int? current;

  @override
  State<_BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<_BudgetDialog> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.current?.toString());

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.month),
    content: Form(
      key: _form,
      child: TextFormField(
        key: const Key('budget-amount'),
        controller: _amount,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(13),
        ],
        decoration: InputDecoration(labelText: tr("Batas pengeluaran (Rp)")),
        validator: (value) {
          final amount = int.tryParse(value ?? '');
          return amount == null || amount <= 0 || amount > 9000000000000
              ? tr("Masukkan nominal Rp1 sampai Rp9 triliun.")
              : null;
        },
      ),
    ),
    actions: [
      if (widget.current != null)
        TextButton(
          onPressed: () => Navigator.pop(context, 0),
          child: Text(tr("Hapus batas")),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr("Batal")),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, int.parse(_amount.text));
          }
        },
        child: Text(tr("Simpan")),
      ),
    ],
  );
}
