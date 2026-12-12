import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;

import '../plates/bolivian_plate_parser.dart';

class PlateRecognitionResult {
  const PlateRecognitionResult({
    required this.match,
    required this.rawText,
    required this.croppedImage,
    required this.elapsed,
  });

  final PlateMatch? match;
  final String rawText;
  final Uint8List croppedImage;
  final Duration elapsed;
}

/// Reads a Bolivian plate from a photo using on-device ML Kit OCR.
class PlateRecognizer {
  final BolivianPlateParser _parser = const BolivianPlateParser();
  final TextRecognizer _textRecognizer = TextRecognizer(
    script: TextRecognitionScript.latin,
  );

  /// [guide] is the plate guide rectangle as fractions (0–1) of the upright
  /// photo; OCR runs only on that region so frame and car text is ignored.
  Future<PlateRecognitionResult> recognize(
    String photoPath, {
    required Rect guide,
  }) async {
    final stopwatch = Stopwatch()..start();
    final cropPath = '${photoPath}_plate.jpg';

    try {
      // Decoding and cropping a full photo takes hundreds of milliseconds;
      // doing it off the UI isolate keeps the screen responsive.
      final cropped = await Isolate.run(
        () => _cropToGuide(photoPath, cropPath, guide),
      );
      final recognized = await _textRecognizer.processImage(
        InputImage.fromFilePath(cropPath),
      );

      return PlateRecognitionResult(
        match: _parser.parse(recognized.text),
        rawText: recognized.text,
        croppedImage: cropped,
        elapsed: stopwatch.elapsed,
      );
    } finally {
      await _deleteIfExists(photoPath);
      await _deleteIfExists(cropPath);
    }
  }

  Future<void> close() => _textRecognizer.close();

  static Future<void> _deleteIfExists(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}

Future<Uint8List> _cropToGuide(
  String sourcePath,
  String targetPath,
  Rect guide,
) async {
  final decoded = await img.decodeImageFile(sourcePath);
  if (decoded == null) {
    throw const FormatException('No se pudo leer la foto capturada.');
  }
  // Cameras often store rotation in EXIF instead of rotating the pixels.
  final upright = img.bakeOrientation(decoded);

  final cropped = img.copyCrop(
    upright,
    x: (guide.left * upright.width).round(),
    y: (guide.top * upright.height).round(),
    width: (guide.width * upright.width).round(),
    height: (guide.height * upright.height).round(),
  );
  final bytes = img.encodeJpg(cropped, quality: 90);
  await File(targetPath).writeAsBytes(bytes);
  return bytes;
}
