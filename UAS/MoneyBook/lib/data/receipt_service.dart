import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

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

// Menyimpan hasil pemeriksaan setiap baris
// pada kolom nominal nota tulisan tangan.
class ReceiptTableScan {
  const ReceiptTableScan(this.values);

  final List<int?> values;

  int get rowCount => values.length;

  int get readableRows => values.whereType<int>().length;

  int? get estimate {
    if (rowCount < 3 || readableRows != rowCount) {
      return null;
    }

    final sum = values.whereType<int>().fold<int>(
      0,
      (total, value) => total + value,
    );

    return sum > 0 && sum <= 9000000000000 ? sum : null;
  }
}

class AndroidReceiptPhoto {
  static const _channel = MethodChannel('moneybook/receipt_photo');

  static const _rowHeight = 104;
  static const _montageWidth = 560;

  static Future<XFile?> pick(ImagePicker picker, ImageSource source) async {
    try {
      return await picker.pickImage(source: source, requestFullMetadata: false);
    } on PlatformException catch (error) {
      throw ReceiptPhotoError(switch (error.code) {
        'camera_access_denied' =>
          'Izinkan Kamera di Pengaturan Android '
              '> Aplikasi > MoneyBook > Izin.',
        'no_available_camera' =>
          'Aplikasi kamera tidak tersedia. '
              'Gunakan foto dari galeri.',
        _ =>
          source == ImageSource.camera
              ? 'Kamera tidak dapat dibuka. '
                    'Coba lagi atau gunakan galeri.'
              : 'Foto dari galeri tidak dapat diambil. '
                    'Coba pilih ulang.',
      });
    }
  }

  static Future<File> normalize(XFile image) async {
    if (await image.length() > 20 * 1024 * 1024) {
      throw const ReceiptPhotoError(
        'Ukuran gambar maksimal 20 MB. '
        'Pilih gambar yang lebih kecil.',
      );
    }

    try {
      final path = await _channel.invokeMethod<String>('normalize', {
        'path': image.path,
      });

      if (path != null) {
        return File(path);
      }
    } on PlatformException {
      // Menampilkan pesan jika gambar gagal diproses.
    }

    throw const ReceiptPhotoError(
      'Format foto tidak bisa dibaca. '
      'Coba foto JPG atau PNG lain.',
    );
  }

  static Future<String> readText(File photo) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(photo.path),
      );

      return result.text;
    } finally {
      await recognizer.close();
    }
  }

  // Membersihkan teks untuk pencarian judul tabel.
  static String _cleanText(String text) {
    return text.toUpperCase().replaceAll(RegExp(r'[^A-Z]'), '');
  }

  // Mencari posisi kolom JUMLAH pada nota.
  static TextElement? _findAmountHeader(RecognizedText result) {
    final elements = result.blocks
        .expand((block) => block.lines)
        .expand((line) => line.elements)
        .toList();

    final headers =
        elements
            .where((element) => _cleanText(element.text) == 'JUMLAH')
            .toList()
          ..sort((a, b) => a.boundingBox.top.compareTo(b.boundingBox.top));

    for (final header in headers) {
      final box = header.boundingBox;

      final hasTableHeader = elements.any((element) {
        const words = {'HARGA', 'SATUAN', 'QTY', 'OTY', 'NAMA', 'BARANG'};

        final word = _cleanText(element.text);

        if (!words.contains(word)) {
          return false;
        }

        final other = element.boundingBox;

        return other.center.dx < box.center.dx &&
            (other.center.dy - box.center.dy).abs() <= box.height * 3;
      });

      if (hasTableHeader) {
        return header;
      }
    }

    return null;
  }

  // Membaca nominal tulisan tangan secara ketat.
  // Tidak menebak angka nol yang hilang.
  static int? _parseHandwrittenAmount(String input) {
    var value = input.trim().toUpperCase();

    if (!RegExp(r'^[0-9OSIL.,\s]+$').hasMatch(value)) {
      return null;
    }

    // Koreksi karakter OCR yang sering tertukar.
    value = value
        .replaceAll('O', '0')
        .replaceAll('S', '5')
        .replaceAll('I', '1')
        .replaceAll('L', '1')
        .replaceAllMapped(RegExp(r'\s*([.,])\s*'), (match) => match[1]!)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (value == '0') {
      return 0;
    }

    // Angka pendek seperti 325 atau 560 tidak
    // langsung dianggap 325.000 atau 560.000.
    if (!RegExp(r'^(?:\d{1,3}(?:[., ]\d{3})+|\d{4,10})$').hasMatch(value)) {
      return null;
    }

    final amount = parseReceiptAmount(value);

    if (amount == null || amount < 1000) {
      return null;
    }

    return amount;
  }

  // Mendeteksi garis horizontal pada tabel
  // untuk memisahkan setiap baris nominal.
  static Future<List<ui.Rect>> _detectAmountCells(
    ui.Image image,
    ui.Rect header,
  ) async {
    final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

    if (pixels == null) {
      return [];
    }

    final width = image.width;
    final height = image.height;

    final left = (header.left - header.width * 0.65)
        .round()
        .clamp(0, width - 1)
        .toInt();

    final right = (header.right + header.width * 0.65)
        .round()
        .clamp(left + 1, width)
        .toInt();

    final startY = header.bottom.round().clamp(0, height - 1).toInt();

    final columnWidth = right - left;

    if (columnWidth < 25 || height - startY < 40) {
      return [];
    }

    final radius = math.max(1, (height / 640).round());

    final xStep = math.max(1, columnWidth ~/ 100);

    bool isGridPixel(int x, int y) {
      final offset = (y * width + x) * 4;

      final red = pixels.getUint8(offset);
      final green = pixels.getUint8(offset + 1);
      final blue = pixels.getUint8(offset + 2);

      final dark = (red + green + blue) / 3 < 125;

      final blueLine =
          blue > red + 8 && green > red + 3 && (red + green + blue) / 3 < 205;

      return dark || blueLine;
    }

    final detected = <int>[];

    // Mencari garis yang melintasi sebagian
    // besar lebar kolom nominal.
    for (var y = startY; y < height; y++) {
      var darkCount = 0;
      var sampleCount = 0;

      for (var x = left; x < right; x += xStep) {
        sampleCount++;

        var found = false;

        for (var dy = -radius; dy <= radius; dy++) {
          final yy = y + dy;

          if (yy < 0 || yy >= height) {
            continue;
          }

          if (isGridPixel(x, yy)) {
            found = true;
            break;
          }
        }

        if (found) {
          darkCount++;
        }
      }

      if (sampleCount > 0 && darkCount / sampleCount >= 0.57) {
        detected.add(y);
      }
    }

    if (detected.isEmpty) {
      return [];
    }

    // Menggabungkan garis yang berdekatan.
    final boundaries = <int>[];

    var bandStart = detected.first;
    var bandEnd = detected.first;

    for (final y in detected.skip(1)) {
      if (y - bandEnd <= radius * 2 + 1) {
        bandEnd = y;
      } else {
        boundaries.add((bandStart + bandEnd) ~/ 2);

        bandStart = y;
        bandEnd = y;
      }
    }

    boundaries.add((bandStart + bandEnd) ~/ 2);

    if (boundaries.length < 4) {
      return [];
    }

    // Garis pertama harus berada dekat judul tabel.
    if (boundaries.first - startY > header.height * 2.5 + radius) {
      return [];
    }

    final gaps = <int>[];

    for (var i = 1; i < boundaries.length; i++) {
      final gap = boundaries[i] - boundaries[i - 1];

      if (gap >= header.height * 0.7 && gap <= height * 0.12) {
        gaps.add(gap);
      }
    }

    if (gaps.length < 3) {
      return [];
    }

    gaps.sort();

    final median = gaps[gaps.length ~/ 2];

    final cells = <ui.Rect>[];

    // Membuat area potongan masing-masing baris.
    for (var i = 1; i < boundaries.length; i++) {
      final gap = boundaries[i] - boundaries[i - 1];

      if (gap < median * 0.55 || gap > median * 1.6) {
        break;
      }

      final top = boundaries[i - 1] + radius;
      final bottom = boundaries[i] - radius;

      if (bottom - top < 5) {
        return [];
      }

      cells.add(
        ui.Rect.fromLTRB(
          left.toDouble(),
          top.toDouble(),
          right.toDouble(),
          bottom.toDouble(),
        ),
      );

      // Membatasi jumlah baris agar tidak
      // membebani emulator atau perangkat.
      if (cells.length > 24) {
        return [];
      }
    }

    if (cells.length < 3) {
      return [];
    }

    return cells;
  }

  // Menyusun potongan setiap baris dalam
  // satu gambar beresolusi lebih besar.
  // Deteksi cadangan untuk tabel samar dan sedikit miring.
  static Future<List<ui.Rect>> _detectFaintAmountCells(
    ui.Image image,
    ui.Rect header,
  ) async {
    final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

    if (pixels == null) return [];

    final width = image.width;
    final height = image.height;

    final left = (header.left - header.width * 0.55)
        .round()
        .clamp(0, width - 1)
        .toInt();

    final right = (header.right + header.width * 0.55)
        .round()
        .clamp(left + 1, width)
        .toInt();

    final columnWidth = right - left;

    if (columnWidth < 25) return [];

    final startY = header.bottom.round().clamp(0, height - 1).toInt();

    final radius = math.max(1, height ~/ 1000);
    final distance = math.max(3, height ~/ 180);
    final margin = math.max(2, columnWidth ~/ 10);
    final step = math.max(1, columnWidth ~/ 70);

    final center = (left + right) / 2;

    int luminance(int x, int y) {
      final offset = (y * width + x) * 4;

      final r = pixels.getUint8(offset);
      final g = pixels.getUint8(offset + 1);
      final b = pixels.getUint8(offset + 2);

      return (r * 2 + g * 5 + b) ~/ 8;
    }

    List<ui.Rect> best = [];
    double bestQuality = 0;

    // Mencoba beberapa kemiringan garis tabel.
    for (final slope in [-0.08, -0.04, -0.02, 0.0, 0.02, 0.04, 0.08]) {
      final peaks = <({int y, double score})>[];

      int? lastDetected;
      int peakY = 0;
      double peakScore = 0;

      for (var y = startY; y < height - distance - radius; y++) {
        var hits = 0;
        var samples = 0;

        for (var x = left + margin; x < right - margin; x += step) {
          final yy = y + ((x - center) * slope).round();

          if (yy - distance - radius < 0 || yy + distance + radius >= height) {
            continue;
          }

          samples++;

          var darkest = 255;

          for (var dy = -radius; dy <= radius; dy++) {
            darkest = math.min(darkest, luminance(x, yy + dy));
          }

          final above = luminance(x, yy - distance);
          final below = luminance(x, yy + distance);

          if ((above + below) / 2 - darkest >= 8 &&
              math.min(above, below) - darkest >= 3) {
            hits++;
          }
        }

        if (samples == 0) continue;

        final score = hits / samples;

        if (score < 0.45) continue;

        if (lastDetected != null && y - lastDetected > radius * 2 + 2) {
          peaks.add((y: peakY, score: peakScore));
          peakScore = 0;
        }

        if (score > peakScore) {
          peakScore = score;
          peakY = y;
        }

        lastDetected = y;
      }

      if (peakScore > 0) {
        peaks.add((y: peakY, score: peakScore));
      }

      if (peaks.length < 5) continue;

      final minGap = math.max(6.0, header.height * 0.7);
      final maxGap = height * 0.09;

      for (var i = 0; i < peaks.length - 4; i++) {
        if (peaks[i].y - startY > header.height * 2.5) {
          break;
        }

        for (var j = i + 1; j < peaks.length; j++) {
          final gap = peaks[j].y - peaks[i].y;

          if (gap < minGap) continue;
          if (gap > maxGap) break;

          final chain = [peaks[i], peaks[j]];
          var cursor = j + 1;

          while (cursor < peaks.length) {
            final expected = chain.last.y + gap;
            final tolerance = gap * 0.30;

            while (cursor < peaks.length &&
                peaks[cursor].y < expected - tolerance) {
              cursor++;
            }

            if (cursor >= peaks.length) break;

            if ((peaks[cursor].y - expected).abs() > tolerance) {
              break;
            }

            chain.add(peaks[cursor]);
            cursor++;

            if (chain.length > 25) break;
          }

          if (chain.length < 5 || chain.length > 25) {
            continue;
          }

          // Tidak mengisi baris yang garisnya tidak terdeteksi.
          final laterLine = peaks.any(
            (p) =>
                p.y > chain.last.y + gap * 1.5 &&
                p.y < chain.last.y + gap * 2.7,
          );

          if (laterLine) continue;

          final inset = radius + (columnWidth * slope.abs() / 2).ceil();

          final cells = <ui.Rect>[];

          for (var k = 1; k < chain.length; k++) {
            final top = chain[k - 1].y + inset;
            final bottom = chain[k].y - inset;

            if (bottom - top < 5) {
              cells.clear();
              break;
            }

            cells.add(
              ui.Rect.fromLTRB(
                left.toDouble(),
                top.toDouble(),
                right.toDouble(),
                bottom.toDouble(),
              ),
            );
          }

          if (cells.length < 4) continue;

          final quality = chain.fold<double>(0, (sum, p) => sum + p.score);

          if (cells.length > best.length ||
              (cells.length == best.length && quality > bestQuality)) {
            best = cells;
            bestQuality = quality;
          }
        }
      }
    }

    if (kDebugMode) {
      debugPrint('Deteksi tabel adaptif: ${best.length} baris');
    }

    return best;
  }

  static Future<File> _createRowMontage(
    ui.Image source,
    List<ui.Rect> cells,
    Directory directory, {
    required bool grayscale,
  }) async {
    final recorder = ui.PictureRecorder();

    final canvas = ui.Canvas(recorder);

    final height = cells.length * _rowHeight;

    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, _montageWidth.toDouble(), height.toDouble()),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );

    final paint = ui.Paint()..filterQuality = ui.FilterQuality.high;

    if (grayscale) {
      paint.colorFilter = const ui.ColorFilter.matrix([
        0.15,
        0.24,
        1.21,
        0,
        -53,
        0.15,
        0.24,
        1.21,
        0,
        -53,
        0.15,
        0.24,
        1.21,
        0,
        -53,
        0,
        0,
        0,
        1,
        0,
      ]);
    }

    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];

      final scale = math.min(
        (_montageWidth - 36) / cell.width,
        80 / cell.height,
      );

      final targetWidth = cell.width * scale;
      final targetHeight = cell.height * scale;

      final destination = ui.Rect.fromLTWH(
        (_montageWidth - targetWidth) / 2,
        i * _rowHeight + (_rowHeight - targetHeight) / 2,
        targetWidth,
        targetHeight,
      );

      canvas.drawImageRect(source, cell, destination, paint);
    }

    final picture = recorder.endRecording();

    ui.Image? rendered;

    try {
      rendered = await picture.toImage(_montageWidth, height);

      final bytes = await rendered.toByteData(format: ui.ImageByteFormat.png);

      if (bytes == null) {
        throw const ReceiptPhotoError('Potongan nota tidak dapat dibuat.');
      }

      final name = grayscale ? 'rows_gray.png' : 'rows_color.png';

      final file = File('${directory.path}/$name');

      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );

      return file;
    } finally {
      rendered?.dispose();
      picture.dispose();
    }
  }

  // Membaca setiap baris berdasarkan posisinya
  // pada gambar yang telah disusun.
  static Future<List<int?>> _readMontage(
    File file,
    int rowCount,
    TextRecognizer recognizer,
  ) async {
    final result = await recognizer.processImage(
      InputImage.fromFilePath(file.path),
    );

    final rows = List.generate(rowCount, (_) => <TextElement>[]);

    final elements = result.blocks
        .expand((block) => block.lines)
        .expand((line) => line.elements);

    for (final element in elements) {
      final index = (element.boundingBox.center.dy / _rowHeight).floor();

      if (index >= 0 && index < rowCount) {
        rows[index].add(element);
      }
    }

    final values = <int?>[];

    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];

      row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));

      final text = row.map((element) => element.text).join(' ');

      final amount = _parseHandwrittenAmount(text);

      values.add(amount);

      if (kDebugMode) {
        debugPrint('Baris ${i + 1}: $text => $amount');
      }
    }

    return values;
  }

  // OCR tambahan khusus tabel nota tulisan tangan.
  static Future<ReceiptTableScan?> _inspectAmountColumn(
    File photo,
    RecognizedText result,
    TextRecognizer recognizer,
  ) async {
    Directory? directory;
    ui.Codec? codec;
    ui.Image? image;

    try {
      final header = _findAmountHeader(result);

      if (header == null) {
        if (kDebugMode) {
          debugPrint('Kolom JUMLAH tidak ditemukan dengan yakin.');
        }

        return null;
      }

      codec = await ui.instantiateImageCodec(await photo.readAsBytes());

      final frame = await codec.getNextFrame();

      image = frame.image;

      var cells = await _detectAmountCells(image, header.boundingBox);

      if (cells.isEmpty) {
        cells = await _detectFaintAmountCells(image, header.boundingBox);
      }

      if (cells.isEmpty) {
        if (kDebugMode) {
          debugPrint('Garis tabel belum dapat dipisahkan.');
        }

        // Tetap membaca crop kolom penuh
        // untuk keperluan pengujian.
        final left = (header.boundingBox.left - header.boundingBox.width * 0.65)
            .round();

        final top = header.boundingBox.bottom.round();

        File? cropped;

        try {
          final path = await _channel.invokeMethod<String>('cropAmounts', {
            'path': photo.path,
            'left': left,
            'top': top,
          });

          if (path != null) {
            cropped = File(path);

            final columnResult = await recognizer.processImage(
              InputImage.fromFilePath(cropped.path),
            );

            if (kDebugMode) {
              debugPrint('========== OCR KOLOM JUMLAH ==========');

              debugPrint(columnResult.text);

              debugPrint('========== AKHIR OCR KOLOM ==========');
            }
          }
        } finally {
          if (cropped != null) {
            await cleanUp(cropped);
          }
        }

        return null;
      }

      directory = await Directory.systemTemp.createTemp('moneybook_receipt_');

      if (kDebugMode) {
        debugPrint('========== OCR PER BARIS ==========');

        debugPrint('Jumlah baris terdeteksi: ${cells.length}');
      }

      // Varian pertama: warna asli.
      final colorFile = await _createRowMontage(
        image,
        cells,
        directory,
        grayscale: false,
      );

      final colorAmounts = await _readMontage(
        colorFile,
        cells.length,
        recognizer,
      );

      // Varian kedua: grayscale dan kontras.
      final grayFile = await _createRowMontage(
        image,
        cells,
        directory,
        grayscale: true,
      );

      final grayAmounts = await _readMontage(
        grayFile,
        cells.length,
        recognizer,
      );

      // Hanya menerima angka jika kedua varian
      // menghasilkan nominal yang sama.
      final combined = <int?>[];

      for (var i = 0; i < cells.length; i++) {
        final first = colorAmounts[i];
        final second = grayAmounts[i];

        combined.add(first != null && first == second ? first : null);
      }

      final scan = ReceiptTableScan(combined);

      if (kDebugMode) {
        debugPrint('Nominal setiap baris: ${scan.values}');

        debugPrint('Baris cocok: ${scan.readableRows}/${scan.rowCount}');

        debugPrint('Estimasi jumlah: ${scan.estimate}');

        debugPrint('========== AKHIR OCR PER BARIS ==========');
      }

      return scan;
    } catch (error) {
      if (kDebugMode) {
        debugPrint('OCR tabel gagal: $error');
      }

      return null;
    } finally {
      image?.dispose();
      codec?.dispose();

      if (directory != null) {
        try {
          await directory.delete(recursive: true);
        } on FileSystemException {
          // Folder sementara akan dibersihkan sistem.
        }
      }
    }
  }

  static Future<List<String>> readReceiptVariants(
    File photo, {
    bool inspectAmountColumn = false,
    void Function(ReceiptTableScan)? onTableScan,
  }) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);

    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(photo.path),
      );

      final lines = result.blocks.expand((block) => block.lines).toList()
        ..sort(
          (a, b) => a.boundingBox.center.dy.compareTo(b.boundingBox.center.dy),
        );

      final rows = <List<TextLine>>[];

      for (final line in lines) {
        final last = rows.lastOrNull;

        if (last != null) {
          final anchor = last.first.boundingBox;
          final box = line.boundingBox;

          final tolerance =
              (anchor.height < box.height ? anchor.height : box.height) * 0.55;

          if ((anchor.center.dy - box.center.dy).abs() <= tolerance) {
            last.add(line);
            continue;
          }
        }

        rows.add([line]);
      }

      final formatted = rows
          .map((row) {
            row.sort(
              (a, b) => a.boundingBox.left.compareTo(b.boundingBox.left),
            );

            return row.map((line) => line.text).join(' ');
          })
          .join('\n');

      // Membaca tabel hanya jika diminta.
      if (inspectAmountColumn) {
        final table = await _inspectAmountColumn(photo, result, recognizer);

        if (table != null) {
          onTableScan?.call(table);
        }
      }

      return [result.text, if (formatted != result.text) formatted];
    } finally {
      await recognizer.close();
    }
  }

  static Future<File?> enhance(File photo) async {
    try {
      final path = await _channel.invokeMethod<String>('enhance', {
        'path': photo.path,
      });

      return path == null ? null : File(path);
    } on PlatformException {
      return null;
    }
  }

  static Future<void> cleanUp(File photo) async {
    try {
      await photo.delete();
    } on FileSystemException {
      // File sementara berada pada cache Android.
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
        'Scan nota tersedia pada aplikasi Android. '
        'Gunakan catatan manual pada pratinjau browser.',
      );
    }

    await _storage.write(key: _ownerKey, value: _owner);

    try {
      final image = await AndroidReceiptPhoto.pick(
        _picker,
        source == ReceiptSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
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

      if (response.exception != null) {
        throw response.exception!;
      }

      final files = response.files;

      return files == null || files.isEmpty
          ? null
          : await _recognize(files.first);
    } finally {
      await _storage.delete(key: _ownerKey);
    }
  }

  // Memilih nama toko berdasarkan seluruh
  // hasil OCR, bukan hanya satu varian.
  String _chooseMerchant(List<ReceiptDraft> drafts, String fallback) {
    final combinedText = drafts
        .map((draft) => draft.rawText)
        .join('\n')
        .toUpperCase();

    final customerServicePattern = RegExp(
      r'\bLAYANAN\s+KONSUMEN\s+([A-Z][A-Z0-9]{2,29})\b',
    );

    final websitePattern = RegExp(
      r'\b(?:WWW\s*\.\s*)?([A-Z][A-Z0-9-]{2,29})\s*\.\s*(?:CO\s*\.\s*ID|COM|ID)\b',
    );

    final customerNames = customerServicePattern
        .allMatches(combinedText)
        .map((match) => match.group(1)!)
        .toSet();

    final websiteNames = websitePattern
        .allMatches(combinedText)
        .map((match) => match.group(1)!)
        .toSet();

    final confirmed = customerNames.intersection(websiteNames);

    return confirmed.length == 1 ? confirmed.single : fallback;
  }

  // Memilih kandidat alamat paling lengkap.
  // Jika kualitasnya sama, utamakan hasil OCR terakhir.
  String _chooseAddress(List<ReceiptDraft> drafts) {
    var bestAddress = '';
    var bestScore = -1;

    for (final draft in drafts) {
      final address = draft.address.trim();

      if (address.isEmpty) {
        continue;
      }

      var score = address.length;

      score += address.split(RegExp(r'\s+')).length * 8;

      if (RegExp(
        r'^(?:JL\.?|JALAN)\s+',
        caseSensitive: false,
      ).hasMatch(address)) {
        score += 10;
      }

      if (RegExp(r'\bNO\.?\s*\d', caseSensitive: false).hasMatch(address)) {
        score += 5;
      }

      if (address.contains(',')) {
        score += 5;
      }

      if (score >= bestScore) {
        bestScore = score;
        bestAddress = address;
      }
    }

    return bestAddress;
  }

  Future<ReceiptCapture> _recognize(XFile image) async {
    final normalized = await AndroidReceiptPhoto.normalize(image);

    try {
      final photo = await normalized.readAsBytes();

      String? warning;

      final drafts = <ReceiptDraft>[];
      final tableScans = <ReceiptTableScan>[];

      Future<void> read(
        File candidate,
        String sourceLabel, {
        bool inspectAmountColumn = false,
      }) async {
        try {
          final texts = await AndroidReceiptPhoto.readReceiptVariants(
            candidate,
            inspectAmountColumn: inspectAmountColumn,
            onTableScan: tableScans.add,
          );

          for (var i = 0; i < texts.length; i++) {
            final text = texts[i];

            if (text.trim().isEmpty) {
              continue;
            }

            if (kDebugMode) {
              debugPrint('========== HASIL OCR ==========');

              debugPrint('Sumber: $sourceLabel');
              debugPrint('Varian: ${i + 1}');
              debugPrint(text);
            }

            final draft = parseReceipt(text);

            drafts.add(draft);

            if (kDebugMode) {
              debugPrint('========== HASIL PARSER ==========');

              debugPrint('Toko: ${draft.merchant}');

              debugPrint('Alamat: ${draft.address}');

              debugPrint('Nominal: ${draft.amount}');

              debugPrint('Tanggal: ${draft.date}');

              debugPrint('Jumlah item: ${draft.items.length}');

              for (final item in draft.items) {
                debugPrint(
                  'Item: ${item.label} | '
                  'Qty: ${item.quantity} | '
                  'Total: ${item.total}',
                );
              }

              debugPrint('========== AKHIR PARSER ==========');
            }
          }
        } on PlatformException {
          warning =
              'Pembacaan otomatis gagal. '
              'Foto tetap terlampir dan data '
              'bisa diisi manual.';
        }
      }

      // OCR pertama: foto asli.
      await read(normalized, 'FOTO ASLI', inspectAmountColumn: true);

      // OCR kedua: peningkatan resolusi dan kontras.
      final enhanced = await AndroidReceiptPhoto.enhance(normalized);

      if (enhanced != null) {
        try {
          final needsTableScan = !tableScans.any(
            (scan) => scan.estimate != null,
          );

          await read(
            enhanced,
            'FOTO PENINGKATAN KONTRAS DAN RESOLUSI',
            inspectAmountColumn: needsTableScan,
          );
        } finally {
          await AndroidReceiptPhoto.cleanUp(enhanced);
        }
      }

      if (drafts.isEmpty) {
        return ReceiptCapture(
          ReceiptDraft(
            rawText: '',
            hash: sha256.convert(photo).toString(),
            ambiguous: true,
          ),
          preview: photo,
          warning:
              warning ??
              'Tidak ada teks yang terbaca. '
                  'Isi data struk secara manual.',
        );
      }

      // Kandidat total transaksi dari teks OCR.
      final amounts = drafts
          .map((draft) => draft.amount)
          .whereType<int>()
          .toSet();

      // Kandidat tanggal.
      final dates = drafts
          .map((draft) => draft.date)
          .whereType<DateTime>()
          .toSet();

      final header = drafts.firstWhere(
        (draft) => draft.merchant.isNotEmpty && draft.address.isNotEmpty,
        orElse: () => drafts.firstWhere(
          (draft) => draft.merchant.isNotEmpty,
          orElse: () => drafts.first,
        ),
      );

      final merchant = _chooseMerchant(drafts, header.merchant);

      final address = _chooseAddress(drafts);

      final first = drafts.first;

      int? amount = amounts.length == 1 ? amounts.single : null;

      final date = dates.length == 1 ? dates.single : null;

      var estimatedAmount = false;

      // Estimasi dari setiap baris kolom JUMLAH.
      final estimates = tableScans
          .map((scan) => scan.estimate)
          .whereType<int>()
          .toSet();

      // Total tercetak tetap menjadi prioritas.
      // Estimasi hanya digunakan ketika tidak
      // ditemukan total transaksi eksplisit.
      if (amount == null && amounts.isEmpty && estimates.length == 1) {
        amount = estimates.single;
        estimatedAmount = true;
      }

      // Estimasi wajib dianggap belum pasti
      // karena mungkin masih ada baris di luar tabel.
      final ambiguous =
          estimatedAmount ||
          amounts.length > 1 ||
          dates.length > 1 ||
          (amounts.isEmpty && estimates.length > 1) ||
          drafts.any((draft) => draft.ambiguous);

      final itemDrafts =
          drafts.where((draft) => draft.items.isNotEmpty).toList()
            ..sort((a, b) {
              bool matchesTotal(ReceiptDraft draft) {
                return amount != null &&
                    draft.items.fold<int>(0, (sum, item) => sum + item.total) ==
                        amount;
              }

              final matchScore =
                  (matchesTotal(b) ? 1 : 0) - (matchesTotal(a) ? 1 : 0);

              return matchScore != 0
                  ? matchScore
                  : b.items.length.compareTo(a.items.length);
            });

      String? finalWarning = warning;

      if (estimatedAmount) {
        finalWarning =
            'Nominal merupakan perkiraan dari baris '
            'nota yang terdeteksi. Periksa seluruh '
            'harga, diskon, dan total pada foto. '
            'Koreksi sebelum menyimpan transaksi.';
      } else if (ambiguous) {
        finalWarning =
            'Hasil pembacaan nota berbeda. '
            'Cocokkan nominal dan tanggal sebelum menyimpan.';
      } else if (amount == null && tableScans.isNotEmpty) {
        final bestScan = tableScans.reduce(
          (a, b) => a.readableRows >= b.readableRows ? a : b,
        );

        finalWarning =
            'Hanya ${bestScan.readableRows} dari '
            '${bestScan.rowCount} baris tabel yang '
            'terbaca konsisten. Masukkan total sesuai '
            'nota agar transaksi tidak salah.';
      } else if (amount == null || date == null) {
        finalWarning =
            'Sebagian data tidak terbaca. '
            'Lengkapi nominal atau tanggal sesuai foto.';
      }

      if (kDebugMode) {
        debugPrint('========== HASIL AKHIR SCAN ==========');

        debugPrint('Kandidat nominal: $amounts');

        debugPrint('Kandidat tanggal: $dates');

        debugPrint('Estimasi tabel: $estimates');

        debugPrint('Toko akhir: $merchant');

        debugPrint('Alamat akhir: $address');

        debugPrint('Nominal akhir: $amount');

        debugPrint('Tanggal akhir: $date');

        debugPrint('Ambigu: $ambiguous');

        debugPrint('========== SELESAI SCAN ==========');
      }

      return ReceiptCapture(
        ReceiptDraft(
          rawText: first.rawText,
          hash: first.hash,
          merchant: merchant,
          address: address,
          amount: amount,
          date: date,
          ambiguous: ambiguous,
          items: itemDrafts.isEmpty ? const [] : itemDrafts.first.items,
        ),
        preview: photo,
        warning: finalWarning,
      );
    } finally {
      await AndroidReceiptPhoto.cleanUp(normalized);
    }
  }
}
