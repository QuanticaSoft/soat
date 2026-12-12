import 'package:flutter/material.dart';

/// Where the user should frame the plate, as fractions of the camera preview.
///
/// Bolivian plates are roughly 2:1, so the guide keeps that proportion
/// relative to the preview width.
class PlateGuide {
  const PlateGuide._();

  static const double _widthFraction = 0.85;
  static const double _plateAspectRatio = 2.0;

  // The still photo can have a slightly different framing than the preview,
  // so the crop is widened to avoid cutting off the first or last character.
  static const double _cropMargin = 0.06;

  static Rect onPreview(Size previewSize) {
    final width = previewSize.width * _widthFraction;
    final height = width / _plateAspectRatio;
    return Rect.fromCenter(
      center: previewSize.center(Offset.zero),
      width: width,
      height: height,
    );
  }

  /// The guide as fractions (0–1) of the preview, widened by a margin.
  static Rect cropFractions(Size previewSize) {
    final guide = onPreview(previewSize);
    final normalized = Rect.fromLTRB(
      guide.left / previewSize.width - _cropMargin,
      guide.top / previewSize.height - _cropMargin,
      guide.right / previewSize.width + _cropMargin,
      guide.bottom / previewSize.height + _cropMargin,
    );
    return normalized.intersect(const Rect.fromLTRB(0, 0, 1, 1));
  }
}

class PlateGuideOverlay extends StatelessWidget {
  const PlateGuideOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PlateGuidePainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _PlateGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final guide = RRect.fromRectAndRadius(
      PlateGuide.onPreview(size),
      const Radius.circular(12),
    );

    final dimmedOutside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(guide);
    canvas.drawPath(dimmedOutside, Paint()..color = Colors.black54);

    canvas.drawRRect(
      guide,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
