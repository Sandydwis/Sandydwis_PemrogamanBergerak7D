import '../l10n/language.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:uuid/uuid.dart';

import '../data/ledger_repository.dart';
import '../data/notification_import.dart';
import '../data/receipt_service.dart';
import '../domain/ledger.dart';
import 'formatters.dart';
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
  late final TextEditingController _amount, _note, _merchant;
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
    _wallet = e?.wallet ?? widget.initialWallet ?? LedgerWallet.cash;
    final startingAmount =
        e?.amount ?? d?.amount ?? widget.notification?.amount;
    _amount = TextEditingController(
      text: startingAmount == null ? '' : _digits(startingAmount),
    );
    _note = TextEditingController(text: e?.note ?? '');
    _merchant = TextEditingController(
      text: e?.merchant ?? d?.merchant ?? widget.notification?.source ?? '',
    );
    _category =
        e?.category ??
        (_isIncome ? incomeCategories.first : expenseCategories.first);
    _date = e?.date ?? d?.date ?? widget.notification?.date ?? DateTime.now();
    _dateConfirmed = d == null || d.date != null;
    for (final t in [_amount, _note, _merchant]) {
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
      amount: _rupiahNumber(_amount.text),
      items: List.unmodifiable(_items),
      category: _category,
      wallet: _wallet,
      date: _date,
      note: _note.text.trim(),
      merchant: _merchant.text.trim(),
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
          prefixIcon: const Icon(Icons.calendar_today_outlined, size: 16),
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

  Widget _amountField({bool large = false}) => TextFormField(
    key: const Key('amount'),
    controller: _amount,
    enabled: !_saving,
    keyboardType: TextInputType.number,
    style: large
        ? const TextStyle(
            fontSize: 29,
            fontWeight: FontWeight.w800,
            height: 1.12,
          )
        : null,
    inputFormatters: const [_RupiahInput()],
    decoration: large
        ? const InputDecoration(
            filled: false,
            hintText: 'Rp0',
            prefixText: 'Rp',
            prefixStyle: TextStyle(
              color: ink,
              fontSize: 29,
              fontWeight: FontWeight.w800,
            ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            focusedErrorBorder: InputBorder.none,
            contentPadding: EdgeInsets.zero,
          )
        : InputDecoration(
            hintText: tr("Masukkan nominal"),
            enabledBorder: fieldBorder(
              widget.capture != null && _amount.text.isEmpty
                  ? expenseInk
                  : line,
            ),
          ),
    validator: (value) {
      final amount = _rupiahNumber(value);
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
          total: _rupiahNumber(_amount.text),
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
                          Container(
                            padding: const EdgeInsets.fromLTRB(13, 14, 14, 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFCF6E6),
                              border: Border.all(color: line),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Row(
                              children: [
                                MoneyIconTile(
                                  _isIncome
                                      ? Icons.south_west
                                      : Icons.north_east,
                                  size: 37,
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        notification != null
                                            ? tr("Draf dari notifikasi")
                                            : (_isIncome
                                                  ? tr("UANG MASUK")
                                                  : tr("UANG KELUAR")),
                                        style: const TextStyle(
                                          color: ochre,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 11,
                                        ),
                                      ),
                                      _amountField(large: true),
                                    ],
                                  ),
                                ),
                              ],
                            ),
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
                          Container(
                            height: 133,
                            decoration: BoxDecoration(
                              color: paper,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: line),
                            ),
                            child: image == null
                                ? const Center(
                                    child: Icon(
                                      Icons.receipt_long_outlined,
                                      size: 44,
                                      color: ochre,
                                    ),
                                  )
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(13),
                                    child: Image.memory(
                                      image,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => Center(
                                        child: Text(
                                          tr(
                                            "Pratinjau gambar tidak tersedia.",
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: unclear ? blush : cream,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  unclear
                                      ? Icons.warning_amber
                                      : Icons.document_scanner_outlined,
                                  color: unclear ? expenseInk : ochre,
                                  size: 17,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        unclear
                                            ? tr("Sebagian teks belum terbaca")
                                            : tr("Periksa hasil pembacaan"),
                                        style: TextStyle(
                                          color: unclear ? expenseInk : brown,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        unclear
                                            ? tr(
                                                "Isi nominal dan tanggal dengan melihat nota.",
                                              )
                                            : tr(
                                                "Cocokkan nominal, tanggal, dan nama toko.",
                                              ),
                                        style: const TextStyle(
                                          color: muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _field(tr("Nominal (Rp)"), _amountField()),
                          _dateField(),
                          _merchantField(),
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
                            icon: const Icon(Icons.receipt_long_outlined),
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

int _rupiahNumber(String? text) =>
    int.tryParse((text ?? '').replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
String _digits(int value) => NumberFormat.decimalPattern('id_ID').format(value);

class _RupiahInput extends TextInputFormatter {
  const _RupiahInput();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return TextEditingValue.empty;
    if (digits.length > 13) return oldValue;
    final text = _digits(int.parse(digits));
    final offset = newValue.selection.extentOffset.clamp(
      0,
      newValue.text.length,
    );
    final trailingDigits = newValue.text
        .substring(offset)
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;
    var caret = text.length;
    var remaining = trailingDigits;
    while (caret > 0 && remaining > 0) {
      caret--;
      if (text[caret] != '.') remaining--;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: caret),
    );
  }
}
