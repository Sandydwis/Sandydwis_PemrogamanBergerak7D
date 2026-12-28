import 'dart:typed_data';

import '../l10n/language.dart';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../data/ledger_repository.dart';
import '../data/notification_import.dart';
import '../data/receipt_service.dart';
import '../domain/ledger.dart';
import 'formatters.dart';
import 'rupiah_field.dart';
import 'palette.dart';
import 'busy_layer.dart';
import 'receipt_items_page.dart';

class EntryEditor extends StatefulWidget {
  const EntryEditor({
    super.key,
    required this.repository,
    required this.kind,
    this.existing,
    this.capture,
    this.initialWallet,
    this.wallets = LedgerWallet.values,
    this.notification,
  });
  final LedgerRepository repository;
  final EntryKind kind;
  final LedgerEntry? existing;
  final ReceiptCapture? capture;
  final LedgerWallet? initialWallet;
  final List<LedgerWallet> wallets;
  final NotificationDraft? notification;
  @override
  State<EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<EntryEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _amount, _note, _merchant, _address;
  late String _category;
  late LedgerWallet _wallet;
  late DateTime _date;
  late final String _id;
  bool _saving = false;
  bool _dateConfirmed = true;
  bool _dirty = false;
  late EntryKind _kind;
  late List<ReceiptItem> _items;
  String? _saveError;
  bool get _isIncome => _kind == EntryKind.income;
  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final d = widget.capture?.draft;
    _kind = widget.kind;
    _items = List.of(e?.items ?? d?.items ?? const []);
    _id = e?.id ?? widget.notification?.id ?? const Uuid().v4();
    _wallet = e?.wallet ?? widget.initialWallet ??
        (widget.wallets.contains(LedgerWallet.cash)
            ? LedgerWallet.cash : widget.wallets.first);
    final startingAmount =
        e?.amount ?? d?.amount ?? widget.notification?.amount;
    _amount = TextEditingController(
      text: startingAmount == null ? '' : rupiahDigits(startingAmount),
    );
    _note = TextEditingController(text: e?.note ?? '');
    _merchant = TextEditingController(
      text: e?.merchant ?? d?.merchant ?? widget.notification?.source ?? '',
    );
    _address = TextEditingController(text: e?.address ?? d?.address);
    _category =
        e?.category ??
        (_isIncome ? incomeCategories.first : expenseCategories.first);
    _date = e?.date ?? d?.date ?? widget.notification?.date ?? DateTime.now();
    _dateConfirmed = d == null || d.date != null;
    for (final t in [_amount, _note, _merchant, _address]) {
      t.addListener(_markDirty);
    }
  }

  void _markDirty() {
    if (mounted && (!_dirty || _saveError != null)) {
      setState(() {
        _dirty = true;
        _saveError = null;
      });
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _merchant.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (d != null && mounted) {
      setState(() {
        _date = d;
        _dateConfirmed = true;
        _dirty = true;
      });
    }
  }

  Future<void> _save({bool allowDuplicate = false}) async {
    if (_saving || !_form.currentState!.validate()) return;
    if (!_dateConfirmed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr("Tanggal belum terbaca. Pilih tanggal nota terlebih dahulu."),
          ),
        ),
      );
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final e = LedgerEntry(
      id: _id,
      kind: _kind,
      amount: rupiahAmount(_amount.text),
      items: List.unmodifiable(_items),
      category: _category,
      wallet: _wallet,
      date: _date,
      note: _note.text.trim(),
      merchant: _merchant.text.trim(),
      address: _address.text.trim(),
      receiptHash: widget.existing?.receiptHash ?? widget.capture?.draft.hash,
    );
    try {
      final photo = widget.capture?.preview;
      if (photo == null) {
        await widget.repository.save(e, allowDuplicate: allowDuplicate);
      } else {
        await widget.repository.saveWithReceipt(
          e,
          photo,
          allowDuplicate: allowDuplicate,
        );
      }
      if (mounted) {
        _dirty = false;
        Navigator.of(context).pop(true);
      }
    } on DuplicateReceipt {
      if (!mounted) return;
      setState(() => _saving = false);
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr("Nota mungkin sudah dicatat")),
          content: Text(
            tr("Periksa catatan sebelumnya sebelum menyimpan nota yang sama."),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr("Periksa kembali")),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr("Tetap simpan")),
            ),
          ],
        ),
      );
      if (yes == true && mounted) await _save(allowDuplicate: true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = error is FormatException
              ? localizedError(error.message)
              : tr("Catatan belum tersimpan. Coba lagi; saldo belum berubah.");
        });
      }
    }
  }

  Future<bool> _leave() async {
    if (_saving) return false;
    if (!_dirty && widget.capture == null) return true;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr("Keluar tanpa menyimpan?")),
            content: Text(
              tr("Perubahan pada formulir ini belum menjadi catatan."),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr("Lanjut isi")),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr("Keluar")),
              ),
            ],
          ),
        ) ??
        false;
  }

  Widget _field(String label, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: muted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 5),
        child,
      ],
    ),
  );

  Widget _categoryField() => _field(
    tr("Kategori"),
    DropdownButtonFormField<String>(
      key: ValueKey('category-${_kind.name}'),
      initialValue: _category,
      isExpanded: true,
      icon: const Icon(Icons.expand_more, size: 17),
      items: [
        for (final category in _isIncome ? incomeCategories : expenseCategories)
          DropdownMenuItem(
            value: category,
            child: Text(tr(category), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _saving
          ? null
          : (value) => setState(() {
              _category = value!;
              _dirty = true;
            }),
    ),
  );

  Widget _walletField() => _field(
    tr("Dompet"),
    DropdownButtonFormField<LedgerWallet>(
      key: const Key('wallet'),
      initialValue: _wallet,
      isExpanded: true,
      icon: const Icon(Icons.expand_more, size: 17),
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.account_balance_wallet_outlined, size: 17),
      ),
      items: [
        for (final wallet in widget.wallets)
          DropdownMenuItem(
            value: wallet,
            child: Text(walletLabel(wallet), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _saving
          ? null
          : (value) => setState(() {
              _wallet = value!;
              _dirty = true;
            }),
    ),
  );

  Widget _dateField() => _field(
    tr("Tanggal"),
    InkWell(
      key: const Key('date'),
      onTap: _saving ? null : _pickDate,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          enabledBorder: fieldBorder(_dateConfirmed ? line : expenseInk),
          prefixIcon: const Icon(Icons.calendar_month_rounded, size: 16),
        ),
        child: Text(_dateConfirmed ? dateLabel(_date) : tr("Pilih tanggal")),
      ),
    ),
  );

  Widget _merchantField() => _field(
    _isIncome ? tr("Sumber") : tr("Toko"),
    TextFormField(
      key: const Key('merchant'),
      controller: _merchant,
      enabled: !_saving,
      maxLength: 100,
      decoration: InputDecoration(
        counterText: '',
        hintText: _isIncome
            ? tr("Tambahkan sumber")
            : tr("Tambahkan nama toko"),
      ),
    ),
  );

  Widget _addressField() => _field(
    tr("Alamat"),
    TextFormField(
      controller: _address,
      enabled: !_saving,
      maxLength: 250,
      minLines: 1,
      maxLines: 3,
      decoration: InputDecoration(hintText: tr("Alamat toko"), counterText: ''),
    ),
  );

  void _previewReceipt(Uint8List photo) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            SizedBox(
              height: MediaQuery.sizeOf(context).height * .76,
              width: double.infinity,
              child: InteractiveViewer(child: Image.memory(photo, fit: BoxFit.contain)),
            ),
            Positioned(top: 3, right: 3,
              child: IconButton.filledTonal(
                tooltip: tr("Tutup"),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _amountField({bool large = false}) => RupiahField(
    key: const Key('amount'),
    controller: _amount,
    enabled: !_saving,
    style: large ? const TextStyle(
      fontSize: 29,
      fontWeight: FontWeight.w800,
      height: 1.12,
    ) : null,
    decoration: large
        ? const InputDecoration(
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(vertical: 7),
            hintText: '0',
          )
        : const InputDecoration(hintText: '0'),
    validator: (value) {
      final amount = rupiahAmount(value);
      return amount <= 0 || amount > 9000000000000
          ? tr("Masukkan nominal Rp1 sampai Rp9 triliun.")
          : null;
    },
  );

  Future<void> _reviewItems() async {
    final items = await Navigator.of(context).push<List<ReceiptItem>>(
      MaterialPageRoute(
        builder: (_) => ReceiptItemsPage(
          merchant: _merchant.text,
          total: rupiahAmount(_amount.text),
          initialItems: _items,
        ),
      ),
    );
    if (items != null && mounted) {
      setState(() {
        _items = items;
        _dirty = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.capture?.draft;
    final notification = widget.notification;
    final image = widget.capture?.preview;
    final scanWarning = widget.capture?.warning;
    final unclear =
        draft != null &&
        (draft.amount == null || draft.date == null || draft.ambiguous);
    return PopScope(
      canPop: !_dirty && widget.capture == null && !_saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && await _leave() && context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(),
        body: BusyLayer(
          busy: _saving,
          label: tr("Menyimpan catatan"),
          child: SafeArea(
            top: false,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Form(
                  key: _form,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (draft == null) ...[
                          Row(
                            children: [
                              Icon(_isIncome ? Icons.south_west : Icons.north_east,
                                size: 22, color: _isIncome ? ochre : expenseInk),
                              const SizedBox(width: 14),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    notification != null
                                        ? tr("Draf dari notifikasi")
                                        : tr(_isIncome ? "UANG MASUK" : "UANG KELUAR"),
                                    style: const TextStyle(color: ochre, fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                  _amountField(large: true),
                                ],
                              )),
                            ],
                          ),
                          const SizedBox(height: 18),
                          if (notification != null) ...[
                            Text(
                              tr("Pembayaran {0}", [notification.source]),
                              style: const TextStyle(color: muted),
                            ),
                            const SizedBox(height: 14),
                            _field(
                              tr("Jenis transaksi"),
                              DropdownButtonFormField<EntryKind>(
                                initialValue: _kind,
                                items: [
                                  DropdownMenuItem(
                                    value: EntryKind.expense,
                                    child: Text(tr("Pengeluaran")),
                                  ),
                                  DropdownMenuItem(
                                    value: EntryKind.income,
                                    child: Text(tr("Pemasukan")),
                                  ),
                                ],
                                onChanged: _saving
                                    ? null
                                    : (value) => setState(() {
                                        _kind = value!;
                                        _category = _isIncome
                                            ? incomeCategories.first
                                            : expenseCategories.first;
                                        _dirty = true;
                                      }),
                              ),
                            ),
                            _walletField(),
                            _categoryField(),
                            _dateField(),
                          ] else ...[
                            _categoryField(),
                            _walletField(),
                            _dateField(),
                            _merchantField(),
                            if (!_isIncome && (widget.existing?.receiptHash != null ||
                                _address.text.isNotEmpty))
                              _addressField(),
                            _field(
                              tr("Catatan opsional"),
                              TextFormField(
                                key: const Key('note'),
                                controller: _note,
                                enabled: !_saving,
                                maxLength: 500,
                                maxLines: 2,
                                decoration: InputDecoration(
                                  hintText: tr("Tambahkan catatan"),
                                  counterText: '',
                                ),
                              ),
                            ),
                          ],
                        ] else ...[
                          if (image != null)
                            Semantics(
                              button: true,
                              label: tr("Perbesar foto nota"),
                              child: InkWell(
                                onTap: () => _previewReceipt(image),
                                child: SizedBox(
                                  height: 166,
                                  child: Image.memory(image, fit: BoxFit.contain),
                                ),
                              ),
                            ),
                          if (unclear || scanWarning != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                tr(scanWarning ?? "Periksa nominal dan tanggal pada foto nota."),
                                style: const TextStyle(color: expenseInk, fontSize: 13),
                              ),
                            ),
                          _field(tr("Nominal"), _amountField()),
                          _dateField(),
                          _merchantField(),
                          _addressField(),
                          _walletField(),
                          _categoryField(),
                        ],
                        if (draft != null)
                          _field(
                            tr("Catatan opsional"),
                            TextFormField(
                              controller: _note,
                              maxLength: 500,
                              maxLines: 2,
                              enabled: !_saving,
                              decoration: InputDecoration(
                                hintText: tr("Tambahkan catatan"),
                                counterText: '',
                              ),
                            ),
                          ),
                        if (draft != null || _items.isNotEmpty)
                          TextButton.icon(
                            onPressed: _saving ? null : _reviewItems,
                            icon: const Icon(Icons.receipt_long_rounded),
                            label: Text(tr("Rincian item struk")),
                          ),
                        if (_saveError != null) ...[
                          Text(
                            _saveError!,
                            style: const TextStyle(color: expenseInk),
                          ),
                          const SizedBox(height: 12),
                        ],
                        FilledButton.icon(
                          key: const Key('save-entry'),
                          onPressed: _saving ? null : _save,
                          icon: const Icon(Icons.check),
                          label: Text(
                            _saving
                                ? tr("Menyimpan…")
                                : _saveError != null
                                ? tr("Coba simpan lagi")
                                : notification != null
                                ? tr("Simpan sebagai catatan")
                                : widget.existing != null
                                ? tr("Simpan perubahan")
                                : draft == null
                                ? tr("Simpan catatan")
                                : tr("Simpan pengeluaran"),
                          ),
                        ),
                        if (notification != null) ...[
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: _saving
                                ? null
                                : () => Navigator.pop(context, false),
                            child: Text(tr("Abaikan draf")),
                          ),
                        ],
                      ],
                    ),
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
