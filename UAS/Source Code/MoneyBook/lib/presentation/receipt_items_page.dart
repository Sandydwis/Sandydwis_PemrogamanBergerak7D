import '../l10n/language.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../domain/ledger.dart';
import 'palette.dart';
import 'rupiah_field.dart';

class ReceiptItemsPage extends StatefulWidget {
  const ReceiptItemsPage({
    super.key,
    required this.merchant,
    required this.total,
    required this.initialItems,
  });
  final String merchant;
  final int total;
  final List<ReceiptItem> initialItems;

  @override
  State<ReceiptItemsPage> createState() => _ReceiptItemsPageState();
}

class _ReceiptItemsPageState extends State<ReceiptItemsPage> {
  late final _items = List.of(widget.initialItems);
  String _money(int value) =>
      tr("Rp{0}", [NumberFormat.decimalPattern('id_ID').format(value)]);

  Future<void> _edit([int? index]) async {
    final result = await showDialog<({ReceiptItem? item, bool remove})>(
      context: context,
      builder: (_) =>
          _ItemDialog(initial: index == null ? null : _items[index]),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (index == null) {
        _items.add(result.item!);
      } else if (result.remove) {
        _items.removeAt(index);
      } else {
        _items[index] = result.item!;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final sum = _items.fold(0, (total, item) => total + item.total);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 28),
              children: [
                Text(
                  widget.merchant.trim().isEmpty
                      ? tr("Rincian item struk")
                      : widget.merchant,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  tr("Item dari hasil pembacaan nota"),
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 18),
                const Divider(height: 1),
                if (_items.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      tr("Belum ada item. Kamu bisa menambahkannya dari nota."),
                    ),
                  ),
                for (var i = 0; i < _items.length; i++) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const MoneyIconTile(Icons.receipt_long_rounded),
                    title: Text(
                      _items[i].label,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${_items[i].quantity} × ${_money(_items[i].unitPrice)}',
                    ),
                    trailing: Text(
                      _money(_items[i].total),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    onTap: () => _edit(i),
                  ),
                  const Divider(height: 1),
                ],
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: _items.length >= 100 ? null : _edit,
                  icon: const Icon(Icons.add),
                  label: Text(tr("Tambah item")),
                ),
                const SizedBox(height: 24),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr("Jumlah item")),
                  trailing: Text(_money(sum)),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr("Total pada nota")),
                  trailing: Text(_money(widget.total)),
                ),
                const Divider(height: 1),
                const SizedBox(height: 14),
                Text(
                  sum != widget.total && _items.isNotEmpty
                      ? tr(
                          "Jumlah item dan total nota berbeda. Periksa harga, diskon, dan biaya tambahan.",
                        )
                      : tr(
                          "Ketuk item untuk mengoreksi nama, jumlah, atau harga.",
                        ),
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(
                    context,
                    List<ReceiptItem>.unmodifiable(_items),
                  ),
                  icon: const Icon(Icons.check),
                  label: Text(tr("Gunakan rincian")),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({this.initial});
  final ReceiptItem? initial;

  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial?.label);
  late final _quantity = TextEditingController(
    text: widget.initial?.quantity.toString() ?? '1',
  );
  late final _price = TextEditingController(
    text: widget.initial == null ? '' : rupiahDigits(widget.initial!.unitPrice),
  );

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _price.dispose();
    super.dispose();
  }

  Widget _number(TextEditingController controller, String label, int max) =>
      TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          final number = int.tryParse(value ?? '') ?? 0;
          return number < 1 || number > max ? tr("Periksa nilai ini.") : null;
        },
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.initial == null ? tr("Tambah item") : tr("Ubah item")),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _name,
            maxLength: 100,
            decoration: InputDecoration(labelText: tr("Nama item")),
            validator: (value) => value == null || value.trim().isEmpty
                ? tr("Isi nama item.")
                : null,
          ),
          _number(_quantity, 'Jumlah', 999),
          const SizedBox(height: 10),
          RupiahField(
            controller: _price,
            decoration: InputDecoration(labelText: tr("Harga satuan")),
            validator: (value) {
              final amount = rupiahAmount(value);
              return amount < 1 || amount > 9000000000000
                  ? tr("Periksa nilai ini.")
                  : null;
            },
          ),
        ],
      ),
    ),
    actions: [
      if (widget.initial != null)
        TextButton(
          onPressed: () => Navigator.pop(context, (item: null, remove: true)),
          child: Text(tr("Hapus")),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr("Batal")),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.pop(context, (
            item: ReceiptItem(
              _name.text.trim(),
              int.parse(_quantity.text),
              rupiahAmount(_price.text),
            ),
            remove: false,
          ));
        },
        child: Text(tr("Simpan")),
      ),
    ],
  );
}
