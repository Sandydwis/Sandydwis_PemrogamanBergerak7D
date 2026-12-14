import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/receipt_parser.dart';

enum ReceiptSource { camera, gallery }

class ReceiptCapture {
  const ReceiptCapture(this.draft, {this.preview});
  final ReceiptDraft draft;
  final Uint8List? preview;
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
      final image = await _picker.pickImage(
        source: source == ReceiptSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: 2200,
        maxHeight: 2800,
        imageQuality: 90,
        requestFullMetadata: false,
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
    if (await image.length() > 20 * 1024 * 1024) {
      throw const FormatException(
        'Ukuran gambar maksimal 20 MB. Pilih gambar yang lebih kecil.',
      );
    }
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(image.path),
      );
      final photo = await image.readAsBytes();
      final draft = result.text.trim().isEmpty
          ? ReceiptDraft(
              rawText: '',
              hash: sha256.convert(photo).toString(),
              ambiguous: true,
            )
          : parseReceipt(result.text);
      return ReceiptCapture(draft, preview: photo);
    } finally {
      await recognizer.close();
    }
  }
}
