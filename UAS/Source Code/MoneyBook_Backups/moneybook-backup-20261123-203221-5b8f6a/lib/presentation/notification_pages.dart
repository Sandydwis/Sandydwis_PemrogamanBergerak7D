import '../l10n/language.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/notification_import.dart';
import 'palette.dart';

class NotificationImportPage extends StatefulWidget {
  const NotificationImportPage({
    super.key,
    required this.service,
    required this.onReview,
  });
  final NotificationImport service;
  final Future<bool?> Function(NotificationDraft) onReview;

  @override
  State<NotificationImportPage> createState() => _NotificationImportPageState();
}

class _NotificationImportPageState extends State<NotificationImportPage>
    with WidgetsBindingObserver {
  bool _access = false;
  bool _busy = true;
  Set<String> _selected = {};
  List<NotificationDraft> _drafts = [];
  String? _error;
  bool _reviewing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final access = await widget.service.accessGranted();
      final selected = await widget.service.selected();
      final drafts = await widget.service.drafts();
      if (mounted) {
        setState(() {
          _access = access;
          _selected = selected;
          _drafts = drafts;
          _busy = false;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = tr("Status impor belum dapat dimuat.");
        });
      }
    }
  }

  Future<void> _choose() async {
    final choice = Set.of(_selected);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, update) => AlertDialog(
          title: Text(tr("Aplikasi sumber")),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final source in NotificationImport.sources.entries)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(source.value),
                  value: choice.contains(source.key),
                  onChanged: (checked) => update(() {
                    if (checked == true) {
                      choice.add(source.key);
                    } else {
                      choice.remove(source.key);
                    }
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr("Batal")),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr("Simpan")),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.service.setSelected(choice);
      await _load();
    } catch (_) {
      if (mounted) {
        setState(() => _error = tr("Pilihan sumber belum tersimpan."));
      }
    }
  }

  Future<void> _openSettings() async {
    try {
      await widget.service.openSettings();
    } catch (_) {
      if (mounted) {
        setState(() => _error = tr("Pengaturan Android belum dapat dibuka."));
      }
    }
  }

  Future<void> _review(NotificationDraft draft) async {
    if (_reviewing) return;
    setState(() => _reviewing = true);
    try {
      if (await widget.onReview(draft) != null) {
        await widget.service.remove(draft.id);
        await _load();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = tr("Draf belum diperbarui. Coba lagi."));
      }
    } finally {
      if (mounted) setState(() => _reviewing = false);
    }
  }

  Future<void> _dismiss(NotificationDraft draft) async {
    try {
      await widget.service.remove(draft.id);
      await _load();
    } catch (_) {
      if (mounted) setState(() => _error = tr("Draf belum dapat diabaikan."));
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedLabels = NotificationImport.sources.entries
        .where((source) => _selected.contains(source.key))
        .map((source) => source.value)
        .join(', ');
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 28),
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: MoneyIconTile(Icons.phone_android_rounded, size: 53),
                ),
                const SizedBox(height: 20),
                Text(
                  tr("Impor dari notifikasi"),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 9),
                Text(
                  tr(
                    "Ubah notifikasi pembayaran dari aplikasi yang kamu pilih menjadi draf transaksi.",
                  ),
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 20),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const MoneyIconTile(Icons.phone_android_outlined),
                  title: Text(
                    selectedLabels.isEmpty
                        ? tr("E-wallet pilihan")
                        : selectedLabels,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(tr("Aplikasi sumber")),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _choose,
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const MoneyIconTile(Icons.lock_outline),
                  title: Text(
                    tr("Akses notifikasi Android"),
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    _busy
                        ? tr("Memeriksa…")
                        : (_access ? tr("Aktif") : tr("Belum diaktifkan")),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _openSettings,
                ),
                const Divider(height: 1),
                const SizedBox(height: 23),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: cream,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ListTile(
                    leading: Icon(Icons.check, color: ochre),
                    title: Text(
                      tr("Setiap draf perlu konfirmasi"),
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      tr(
                        "Periksa informasi sebelum memasukkan draf ke catatan.",
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 25),
                FilledButton(
                  onPressed: _busy ? null : _openSettings,
                  child: Text(tr("Lanjut ke pengaturan Android")),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, style: const TextStyle(color: expenseInk)),
                  TextButton(onPressed: _load, child: Text(tr("Coba lagi"))),
                ],
                if (_access || _drafts.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr("Draf masuk"),
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: tr("Muat ulang draf"),
                        onPressed: _load,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  if (_drafts.isEmpty)
                    Text(tr("Belum ada draf."), style: TextStyle(color: muted)),
                  for (final draft in _drafts) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const MoneyIconTile(Icons.receipt_long_outlined),
                      title: Text(
                        tr("Rp{0}", [
                          NumberFormat.decimalPattern('id_ID')
                              .format(draft.amount),
                        ]),
                      ),
                      subtitle: Text(
                        '${draft.source} · ${DateFormat('d MMM', Language.dateLocale).format(draft.date)}',
                      ),
                      trailing: IconButton(
                        tooltip: tr("Abaikan draf"),
                        onPressed: _reviewing ? null : () => _dismiss(draft),
                        icon: const Icon(Icons.close),
                      ),
                      onTap: _reviewing ? null : () => _review(draft),
                    ),
                    const Divider(height: 1),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
