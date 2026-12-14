import '../l10n/language.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/ledger_repository.dart';
import '../domain/ledger.dart';
import 'formatters.dart';
import 'palette.dart';

class ReceiptPhotoPage extends StatefulWidget {
  const ReceiptPhotoPage({
    super.key,
    required this.repository,
    required this.entry,
    this.linkToTransaction = false,
  });

  final LedgerRepository repository;
  final LedgerEntry entry;
  final bool linkToTransaction;

  @override
  State<ReceiptPhotoPage> createState() => _ReceiptPhotoPageState();
}

class _ReceiptPhotoPageState extends State<ReceiptPhotoPage> {
  late final Future<Uint8List?> _photo = widget.repository.readReceipt(
    widget.entry.id,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      actions: [
        if (widget.linkToTransaction)
          TextButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.receipt_long_outlined, size: 18),
            label: Text(tr("Lihat transaksi")),
          ),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
            child: Row(
              children: [
                const MoneyIconTile(Icons.receipt_long_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.entry.merchant.isEmpty
                            ? tr(widget.entry.category)
                            : widget.entry.merchant,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        dateLabel(widget.entry.date),
                        style: const TextStyle(color: muted),
                      ),
                    ],
                  ),
                ),
                Text(
                  money(widget.entry.amount),
                  style: const TextStyle(
                    color: ochre,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder<Uint8List?>(
              future: _photo,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                final photo = snapshot.data;
                if (photo == null) {
                  return Center(
                    child: Text(tr("Foto nota belum dapat dibuka.")),
                  );
                }
                return InteractiveViewer(
                  minScale: 1,
                  maxScale: 6,
                  child: Center(
                    child: Image.memory(
                      photo,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          Text(tr("Foto nota belum dapat ditampilkan.")),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
