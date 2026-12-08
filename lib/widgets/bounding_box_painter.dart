import 'package:material_ui/material_ui.dart';

import '../models/detection_result.dart';

class BoundingBoxPainter extends CustomPainter {
  final List<DetectionResult> detections;

  BoundingBoxPainter({required this.detections});

  Color _getCategoryColor(ObjectCategory category) {
    switch (category) {
      case ObjectCategory.person:
        return Colors.greenAccent;

      case ObjectCategory.animal:
        return Colors.orangeAccent;

      case ObjectCategory.object:
        return Colors.lightBlueAccent;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();

    canvas.clipRect(Offset.zero & size);

    for (final detection in detections) {
      final color = _getCategoryColor(detection.category);

      final box = detection.boundingBox;

      final rect = Rect.fromLTRB(
        box.left * size.width,
        box.top * size.height,
        box.right * size.width,
        box.bottom * size.height,
      );

      final boxPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;

      canvas.drawRect(rect, boxPaint);

      final textPainter = TextPainter(
        text: TextSpan(
          text: '${detection.label} ${detection.confidenceText}',
          style: const TextStyle(
            color: Colors.black,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '...',
      );

      textPainter.layout(
        maxWidth: (size.width - 8).clamp(0.0, double.infinity).toDouble(),
      );

      const padding = 4.0;

      final labelWidth = textPainter.width + padding * 2;

      final labelHeight = textPainter.height + padding * 2;

      final labelLeft = rect.left
          .clamp(0.0, (size.width - labelWidth).clamp(0.0, double.infinity))
          .toDouble();

      final labelTop = (rect.top - labelHeight)
          .clamp(0.0, size.height)
          .toDouble();

      final labelRect = Rect.fromLTWH(
        labelLeft,
        labelTop,
        labelWidth,
        labelHeight,
      );

      final backgroundPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill;

      canvas.drawRect(labelRect, backgroundPaint);

      textPainter.paint(
        canvas,
        Offset(labelLeft + padding, labelTop + padding),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant BoundingBoxPainter oldDelegate) {
    return oldDelegate.detections != detections;
  }
}
