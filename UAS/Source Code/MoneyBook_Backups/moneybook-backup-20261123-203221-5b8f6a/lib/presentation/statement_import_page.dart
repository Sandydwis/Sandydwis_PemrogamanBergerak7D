import '../l10n/language.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../data/ledger_repository.dart';
import '../domain/ledger.dart';
import 'formatters.dart';
import 'busy_layer.dart';
import 'palette.dart';

class _StatementRow {
  _StatementRow({
    required this.date,
    required this.amount,
    required this.description,
    required this.kind,
  });
  final DateTime date;
  final int amount;
  final String description;
  final EntryKind kind;
  bool selected = true;
}

class StatementImportPage extends StatefulWidget {
  const StatementImportPage({
    super.key,
    required this.repository,
    required this.wallets,
    required this.onSaved,
  });
  final LedgerRepository repository;
  final List<LedgerWallet> wallets;
  final Future<void> Function() onSaved;

  @override
  State<StatementImportPage> createState() => _StatementImportPageState();
}

class _StatementImportPageState extends State<StatementImportPage> {
  final _picker = ImagePicker();
  final _uuid = const Uuid();
  final List<_StatementRow> _rows = [];
  bool _reading = false;
  bool _saving = false;
  String? _error;
  String? _rawText;
  LedgerWallet _wallet = LedgerWallet.bank;

  DateTime? _readDate(String line) {
    final match = RegExp(r'(?<!\d)(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})(?!\d)')
        .firstMatch(line);
    if (match == null) return null;
    final a = int.parse(match.group(1)!);
    final b = int.parse(match.group(2)!);
    var year = int.parse(match.group(3)!);
    if (year < 100) year += 2000;
    final day = a > 12 ? a : (b > 12 ? b : a);
    final month = a > 12 ? b : (b > 12 ? a : b);
    if (year < 2000 ||
        year > 2100 ||
        month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31) {
      return null;
    }
    try {
      return DateTime(year, month, day);
    } catch (_) {
      return null;
    }
  }

  List<_StatementRow> _parse(String text) {
    final result = <_StatementRow>[];
    for (final original in text.split(RegExp(r'[\r\n]+'))) {
      final line = original.trim();
      if (line.length < 8) continue;
      final date = _readDate(line);
      if (date == null) continue;
      final upper = line.toUpperCase();
      final isCredit = RegExp(r'\b(CR|KREDIT|CREDIT|MASUK|SETORAN)\b')
          .hasMatch(upper);
      final isDebit = RegExp(r'\b(DB|DR|DEBIT|DEBET|KELUAR|PEMBELIAN)\b')
          .hasMatch(upper);
      final signed = RegExp(r'[-]\s*(?:RP)?\s*\d').hasMatch(line);
      if (!isCredit && !isDebit && !signed) continue;
      final amountMatches = RegExp(
        r'(?:RP\s*)?(-?\d[\d.,]*)',
        caseSensitive: false,
      ).allMatches(line).toList();
      if (amountMatches.isEmpty) continue;
      final token = amountMatches.last
          .group(1)!
          .replaceAll(RegExp(r'[^0-9]'), '');
      final amount = int.tryParse(token);
      if (amount == null || amount < 1 || amount > 9000000000000) continue;
      var description = line
          .replaceAll(
            RegExp(r'(?<!\d)\d{1,2}[/-]\d{1,2}[/-]\d{2,4}(?!\d)'),
            ' ',
          )
          .replaceAll(
            RegExp(r'(?:RP\s*)?-?\d[\d.,]*', caseSensitive: false),
            ' ',
          )
          .replaceAll(
            RegExp(
              r'\b(CR|DB|DR|KREDIT|CREDIT|DEBIT|DEBET|MASUK|KELUAR|SETORAN|PEMBELIAN)\b',
              caseSensitive: false,
            ),
            ' ',
          )
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (description.length > 100) description = description.substring(0, 100);
      if (description.isEmpty) description = tr("Mutasi rekening");
      result.add(
        _StatementRow(
          date: date,
          amount: amount,
          description: description,
          kind: isCredit ? EntryKind.income : EntryKind.expense,
        ),
      );
    }
    return result;
  }

  Future<void> _scan(ImageSource source) async {
    if (_reading) return;
    setState(() {
      _reading = true;
      _error = null;
      _rows.clear();
      _rawText = null;
    });
    try {
      final image = await _picker.pickImage(
        source: source,
        maxWidth: 2600,
        maxHeight: 3200,
        imageQuality: 92,
        requestFullMetadata: false,
      );
      if (image == null) {
        if (mounted) setState(() => _reading = false);
        return;
      }
      if (await image.length() > 20 * 1024 * 1024) {
        throw FormatException(tr("Ukuran gambar maksimal 20 MB."));
      }
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      String text;
      try {
        text = (await recognizer.processImage(
          InputImage.fromFilePath(image.path),
        )).text;
      } finally {
        await recognizer.close();
      }
      final parsed = _parse(text);
      if (!mounted) return;
      setState(() {
        _rawText = text;
        _rows.addAll(parsed);
        _reading = false;
        if (parsed.isEmpty) {
          _error = tr(
            "Belum ada baris mutasi yang dikenali. Pastikan foto memuat tanggal, nominal, dan penanda debit atau kredit.",
          );
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _reading = false;
          _error = e is FormatException
              ? e.message
              : tr("Mutasi belum dapat dibaca. Coba foto yang lebih jelas.");
        });
      }
    }
  }

  Future<void> _save() async {
    final selected = _rows.where((row) => row.selected).toList();
    if (selected.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final existing = await widget.repository.readAll();
      var savedCount = 0;
      var skippedCount = 0;
      final seen = existing
          .map(
            (entry) => [
              entry.date.year,
              entry.date.month,
              entry.date.day,
              entry.kind.name,
              entry.amount,
              entry.merchant.toLowerCase(),
            ].join('|'),
          )
          .toSet();
      for (final row in selected) {
        final fingerprint = [
          row.date.year,
          row.date.month,
          row.date.day,
          row.kind.name,
          row.amount,
          row.description.toLowerCase(),
        ].join('|');
        final duplicate = seen.contains(fingerprint);
        if (duplicate) {
          skippedCount++;
          continue;
        }
        await widget.repository.save(
          LedgerEntry(
            id: _uuid.v4(),
            kind: row.kind,
            amount: row.amount,
            category: row.kind == EntryKind.income ? 'Lainnya' : 'Lainnya',
            date: row.date,
            merchant: row.description,
            note:
                'Diimpor dari mutasi rekening. Periksa kembali data transaksi.',
            wallet: _wallet,
          ),
        );
        seen.add(fingerprint);
        savedCount++;
      }
      await widget.onSaved();
      if (mounted) {
        if (savedCount == 0 && skippedCount > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr("Semua transaksi terpilih sudah ada di riwayat."),
              ),
            ),
          );
        } else if (skippedCount > 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr("{0} transaksi disimpan, {1} duplikat dilewati.", [
                  savedCount,
                  skippedCount,
                ]),
              ),
            ),
          );
        }
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = tr(
            "Sebagian catatan belum tersimpan. Periksa riwayat sebelum mencoba lagi agar tidak membuat duplikat.",
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _rows.where((row) => row.selected).length;
    return PopScope(
      canPop: !_reading && !_saving,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: BackButton(onPressed: _reading || _saving ? () {} : null),
        ),
        body: BusyLayer(
          busy: _saving || _reading,
          label: _saving ? tr("Menyimpan transaksi") : tr("Membaca mutasi"),
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cream,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    tr(
                      "Pindai foto mutasi rekening. MoneyBook akan membaca baris yang memuat tanggal, nominal, dan penanda debit atau kredit. Periksa setiap hasil sebelum menyimpan.",
                    ),
                    style: TextStyle(height: 1.5, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _reading
                            ? null
                            : () => _scan(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: Text(tr("Foto mutasi")),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _reading
                            ? null
                            : () => _scan(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: Text(tr("Pilih foto")),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    _error!,
                    style: const TextStyle(color: expenseInk, fontSize: 12),
                  ),
                ],
                if (_rows.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  Text(
                    tr("{0} baris terdeteksi", [_rows.length]),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    tr(
                      "Hasil OCR bisa keliru. Centang hanya transaksi yang sudah kamu periksa.",
                    ),
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<LedgerWallet>(
                    initialValue: _wallet,
                    decoration: InputDecoration(
                      labelText: tr("Simpan ke dompet"),
                    ),
                    items: widget.wallets
                        .map(
                          (wallet) => DropdownMenuItem(
                            value: wallet,
                            child: Text(walletLabel(wallet)),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setState(() => _wallet = value ?? LedgerWallet.bank),
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < _rows.length; i++)
                    Card(
                      color: white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                        side: const BorderSide(color: line),
                      ),
                      child: CheckboxListTile(
                        value: _rows[i].selected,
                        onChanged: (value) =>
                            setState(() => _rows[i].selected = value ?? false),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          _rows[i].description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                        subtitle: Text(
                          '${DateFormat('dd MMM yyyy', Language.dateLocale).format(_rows[i].date)} · ${_rows[i].kind == EntryKind.income ? tr("Kredit / Masuk") : tr("Debit / Keluar")}',
                          style: const TextStyle(fontSize: 10, color: muted),
                        ),
                        secondary: Text(
                          '${_rows[i].kind == EntryKind.income ? '+' : '−'}${money(_rows[i].amount)}',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 11,
                            color: _rows[i].kind == EntryKind.income
                                ? ochre
                                : expenseInk,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: count == 0 || _saving ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(
                      _saving
                          ? tr("Menyimpan...")
                          : tr("Simpan {0} transaksi", [count]),
                    ),
                  ),
                ],
                if (_rawText != null) ...[
                  const SizedBox(height: 18),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      tr("Lihat teks OCR mentah"),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    children: [
                      SelectableText(
                        _rawText!,
                        style: const TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  tr(
                    "Keamanan: gambar diproses di perangkat. Data yang dikenali baru masuk ke catatan setelah kamu memilih dan menyimpannya.",
                  ),
                  style: TextStyle(color: muted, fontSize: 10, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
