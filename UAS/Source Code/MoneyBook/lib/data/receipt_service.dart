import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/receipt_parser.dart';

enum ReceiptSource { camera, gallery }

class ReceiptPhotoError implements Exception {
  const ReceiptPhotoError(this.message);
  final String message;
}

class AndroidReceiptPhoto {
  static const _channel = MethodChannel('moneybook/receipt_photo');

  static Future<XFile?> pick(ImagePicker picker, ImageSource source) async {
    try {
      return await picker.pickImage(source: source, requestFullMetadata: false);
    } on PlatformException catch (error) {
      throw ReceiptPhotoError(switch (error.code) {
        'camera_access_denied' => 'Izinkan Kamera di Pengaturan Android > Aplikasi > MoneyBook > Izin.',
        'no_available_camera' => 'Aplikasi kamera tidak tersedia. Gunakan foto dari galeri.',
        _ => source == ImageSource.camera
            ? 'Kamera tidak dapat dibuka. Coba lagi atau gunakan galeri.'
            : 'Foto dari galeri tidak dapat diambil. Coba pilih ulang.',
      });
    }
  }

  static Future<File> normalize(XFile image) async {
    if (await image.length() > 20 * 1024 * 1024) {
      throw const ReceiptPhotoError('Ukuran gambar maksimal 20 MB. Pilih gambar yang lebih kecil.');
    }
    try {
      final path = await _channel.invokeMethod<String>('normalize', {'path': image.path});
      if (path != null) return File(path);
    } on PlatformException {
      // Show the same actionable message for native decoding errors.
    }
    throw const ReceiptPhotoError('Format foto tidak bisa dibaca. Coba foto JPG atau PNG lain.');
  }

  static Future<String> readText(File photo) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      return (await recognizer.processImage(InputImage.fromFilePath(photo.path))).text;
    } finally {
      await recognizer.close();
    }
  }

  static Future<List<String>> readReceiptVariants(File photo) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFilePath(photo.path));
      final lines = result.blocks.expand((block) => block.lines).toList()
        ..sort((a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy));
      final rows = <List<TextLine>>[];
      for (final line in lines) {
        final last = rows.lastOrNull;
        if (last != null) {
          final anchor = last.first.boundingBox;
          final box = line.boundingBox;
          final tolerance = (anchor.height < box.height ? anchor.height : box.height) * .55;
          if ((anchor.center.dy - box.center.dy).abs() <= tolerance) {
            last.add(line);
            continue;
          }
        }
        rows.add([line]);
      }
      final formatted = rows.map((row) {
        row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
        return row.map((line) => line.text).join(' ');
      }).join('\n');
      return [result.text, if (formatted != result.text) formatted];
    } finally {
      await recognizer.close();
    }
  }

  static Future<File?> enhance(File photo) async {
    try {
      final path = await _channel.invokeMethod<String>('enhance', {'path': photo.path});
      return path == null ? null : File(path);
    } on PlatformException {
      return null;
    }
  }

  static Future<void> cleanUp(File photo) async {
    try {
      await photo.delete();
    } on FileSystemException {
      // The temporary file lives in the Android cache.
    }
  }
}

class ReceiptCapture {
  const ReceiptCapture(this.draft, {this.preview, this.warning});
  final ReceiptDraft draft;
  final Uint8List? preview;
  final String? warning;
}

abstract class ReceiptService {
  Future<ReceiptCapture?> capture(ReceiptSource source);
  Future<ReceiptCapture?> recover();
}

class NativeReceiptService implements ReceiptService {
  NativeReceiptService({String? owner}) : _owner = owner ?? 'guest';

  final String _owner;
  static const _storage = FlutterSecureStorage();
  static const _ownerKey = 'moneybook_pending_receipt_owner';
  final ImagePicker _picker = ImagePicker();
  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  @override
  Future<ReceiptCapture?> capture(ReceiptSource source) async {
    if (!_supported) {
      throw UnsupportedError(
        'Scan nota tersedia pada aplikasi Android. Gunakan catatan manual pada pratinjau browser.',
      );
    }
    await _storage.write(key: _ownerKey, value: _owner);
    try {
      final image = await AndroidReceiptPhoto.pick(
        _picker,
        source == ReceiptSource.camera ? ImageSource.camera : ImageSource.gallery,
      );
      return image == null ? null : await _recognize(image);
    } finally {
      await _storage.delete(key: _ownerKey);
    }
  }

  @override
  Future<ReceiptCapture?> recover() async {
    if (!_supported || await _storage.read(key: _ownerKey) != _owner) {
      return null;
    }
    try {
      final response = await _picker.retrieveLostData();
      if (response.exception != null) throw response.exception!;
      final files = response.files;
      return files == null || files.isEmpty
          ? null
          : await _recognize(files.first);
    } finally {
      await _storage.delete(key: _ownerKey);
    }
  }

  Future<ReceiptCapture> _recognize(XFile image) async {
    final normalized = await AndroidReceiptPhoto.normalize(image);
    try {
      final photo = await normalized.readAsBytes();
      String? warning;
      final drafts = <ReceiptDraft>[];
      Future<void> read(File candidate) async {
        try {
          final texts = await AndroidReceiptPhoto.readReceiptVariants(candidate);
          drafts.addAll(texts.where((text) => text.trim().isNotEmpty).map(parseReceipt));
        } on PlatformException {
          warning = 'Pembacaan otomatis gagal. Foto tetap terlampir dan data bisa diisi manual.';
        }
      }

      await read(normalized);
      if (!drafts.any((draft) => draft.amount != null && draft.date != null)) {
        final enhanced = await AndroidReceiptPhoto.enhance(normalized);
        if (enhanced != null) {
          try {
            await read(enhanced);
          } finally {
            await AndroidReceiptPhoto.cleanUp(enhanced);
          }
        }
      }

      if (drafts.isEmpty) {
        return ReceiptCapture(
          ReceiptDraft(rawText: '', hash: sha256.convert(photo).toString(), ambiguous: true),
          preview: photo,
          warning: warning ?? 'Tidak ada teks yang terbaca. Isi data struk secara manual.',
        );
      }

      final amounts = drafts.map((draft) => draft.amount).whereType<int>().toSet();
      final dates = drafts.map((draft) => draft.date).whereType<DateTime>().toSet();
      final header = drafts.firstWhere(
        (draft) => draft.merchant.isNotEmpty && draft.address.isNotEmpty,
        orElse: () => drafts.firstWhere((draft) => draft.merchant.isNotEmpty,
          orElse: () => drafts.first),
      );
      final address = drafts.firstWhere((draft) => draft.address.isNotEmpty,
        orElse: () => header).address;
      final first = drafts.first;
      return ReceiptCapture(
        ReceiptDraft(
          rawText: first.rawText,
          hash: first.hash,
          merchant: header.merchant,
          address: address,
          amount: amounts.length == 1 ? amounts.single : null,
          date: dates.length == 1 ? dates.single : null,
          ambiguous: amounts.length > 1 || dates.length > 1 ||
              (amounts.isEmpty && drafts.any((draft) => draft.ambiguous)),
          items: drafts.firstWhere((draft) => draft.items.isNotEmpty,
            orElse: () => first).items,
        ),
        preview: photo,
      );
    } finally {
      await AndroidReceiptPhoto.cleanUp(normalized);
    }
  }
}
