import '../l10n/language.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../data/ledger_repository.dart';
import '../domain/ledger.dart';
import '../domain/savings.dart';
import 'busy_layer.dart';
import 'formatters.dart';
import 'palette.dart';

IconData savingsIcon(String category) => switch (category) {
  'Kendaraan' => Icons.two_wheeler_outlined,
  'Dana darurat' => Icons.health_and_safety_outlined,
  'Pendidikan' => Icons.school_outlined,
  'Liburan' => Icons.flight_takeoff_outlined,
  'Rumah' => Icons.house_outlined,
  'Gawai' => Icons.devices_outlined,
  _ => Icons.savings_outlined,
};

class SavingsProgress extends StatelessWidget {
  const SavingsProgress({super.key, required this.goal, required this.saved});
  final SavingsGoal goal;
  final int saved;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        money(saved),
        style: const TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        tr("dari {0}", [money(goal.target)]),
        style: const TextStyle(color: muted),
      ),
      const SizedBox(height: 13),
      ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: LinearProgressIndicator(
          minHeight: 5,
          value: (saved / goal.target).clamp(0.0, 1.0).toDouble(),
          backgroundColor: cream,
          color: ochre,
          semanticsLabel: tr("Progres target"),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        saved >= goal.target
            ? tr("Target tercapai")
            : tr("Kurang {0}", [money(goal.target - saved)]),
        style: const TextStyle(fontWeight: FontWeight.w700, color: ochre),
      ),
    ],
  );
}

class SavingsForm extends StatefulWidget {
  const SavingsForm({
    super.key,
    required this.repository,
    this.goal,
    this.entries = const [],
    this.wallets = const [],
    this.deposits = const [],
  });

  final LedgerRepository repository;
  final SavingsGoal? goal;
  final List<LedgerEntry> entries;
  final List<LedgerWallet> wallets;
  final List<SavingsDeposit> deposits;

  @override
  State<SavingsForm> createState() => _SavingsFormState();
}

class _SavingsFormState extends State<SavingsForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _amount = TextEditingController();
  String _category = savingsCategories.first;
  LedgerWallet? _wallet;
  DateTime? _due;
  DateTime _date = DateTime.now();
  bool _busy = false;
  String? _error;
  bool get _isDeposit => widget.goal != null;

  @override
  void initState() {
    super.initState();
    if (_isDeposit) {
      _wallet =
          widget.wallets
              .where((wallet) => _available(wallet) > 0)
              .firstOrNull ??
          widget.wallets.firstOrNull;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  int _available(LedgerWallet wallet) =>
      availableIn(widget.entries, widget.deposits, wallet.id);

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = await showDatePicker(
      context: context,
      initialDate: _isDeposit ? _date : _due ?? today,
      firstDate: _isDeposit ? DateTime(2000) : today,
      lastDate: _isDeposit ? today : DateTime(2100, 12, 31),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (_isDeposit) {
        _date = selected;
      } else {
        _due = selected;
      }
    });
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final amount = int.parse(_amount.text);
      if (_isDeposit) {
        final wallet = _wallet;
        if (wallet == null) {
          throw FormatException(tr("Pilih dompet sumber."));
        }
        await widget.repository.addDeposit(
          SavingsDeposit(widget.goal!.id, wallet.id, amount, _date),
        );
      } else {
        await widget.repository.addGoal(
          SavingsGoal(
            const Uuid().v4(),
            _name.text.trim(),
            _category,
            amount,
            _due,
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is FormatException
              ? localizedError(error.message)
              : tr("Perubahan belum tersimpan. Coba lagi."),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallet = _wallet;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(),
        body: BusyLayer(
          busy: _busy,
          label: tr("Menyimpan tabungan"),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(22),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: MoneyIconTile(
                        _isDeposit
                            ? Icons.add_card_outlined
                            : savingsIcon(_category),
                        size: 43,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (_isDeposit) ...[
                      Text(
                        widget.goal!.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<LedgerWallet>(
                        initialValue: wallet,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: tr("Dompet sumber"),
                        ),
                        items: [
                          for (final option in widget.wallets)
                            DropdownMenuItem(
                              value: option,
                              child: Text(
                                walletLabel(option),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) => setState(() => _wallet = value),
                        validator: (value) =>
                            value == null ? tr("Pilih dompet sumber.") : null,
                      ),
                      if (wallet != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 7),
                          child: Text(
                            tr("Saldo tersedia {0}", [
                              money(_available(wallet)),
                            ]),
                            style: const TextStyle(color: muted),
                          ),
                        ),
                    ] else ...[
                      TextFormField(
                        controller: _name,
                        maxLength: 60,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: tr("Nama target"),
                          hintText: tr("Contoh: Beli motor"),
                          counterText: '',
                        ),
                        validator: (value) => value?.trim().isNotEmpty == true
                            ? null
                            : tr("Isi nama target."),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        initialValue: _category,
                        decoration: InputDecoration(labelText: tr("Kategori")),
                        items: [
                          for (final category in savingsCategories)
                            DropdownMenuItem(
                              value: category,
                              child: Text(tr(category)),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) => setState(() => _category = value!),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _amount,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(13),
                      ],
                      decoration: InputDecoration(
                        labelText: _isDeposit
                            ? tr("Nominal setoran")
                            : tr("Nominal target"),
                        prefixText: 'Rp ',
                      ),
                      validator: (value) {
                        final amount = int.tryParse(value ?? '') ?? 0;
                        if (amount < 1 || amount > 9000000000000) {
                          return tr("Isi nominal yang valid.");
                        }
                        if (_isDeposit &&
                            wallet != null &&
                            amount > _available(wallet)) {
                          return tr("Nominal melebihi saldo tersedia.");
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _pickDate,
                      icon: const Icon(Icons.event_outlined),
                      label: Text(
                        _isDeposit
                            ? tr("Tanggal setoran · {0}", [dateLabel(_date)])
                            : _due == null
                            ? tr("Pilih tenggat (opsional)")
                            : dateLabel(_due!),
                      ),
                    ),
                    if (!_isDeposit && _due != null)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _due = null),
                        child: Text(tr("Hapus tenggat")),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: expenseInk),
                        ),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _save,
                      child: Text(
                        _isDeposit ? tr("Simpan setoran") : tr("Buat target"),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
