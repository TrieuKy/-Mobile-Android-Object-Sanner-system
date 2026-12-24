import 'package:material_ui/material_ui.dart';

import '../models/detection_result.dart';
import '../utils/coordinate_mapper.dart';

class BoundingBoxOverlay extends StatelessWidget {
  final List<DetectionResult> detections;
  final Size? sourceImageSize;
  final BoxFit fit;
  final DetectionResult? selectedDetection;
  final ValueChanged<DetectionResult> onSelectDetection;

  const BoundingBoxOverlay({
    super.key,
    required this.detections,
    this.sourceImageSize,
    this.fit = BoxFit.contain,
    this.selectedDetection,
    required this.onSelectDetection,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final containerSize = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (details) {
            final tapped = CoordinateMapper.hitTestDetection(
              tapPosition: details.localPosition,
              detections: detections,
              containerSize: containerSize,
              sourceImageSize: sourceImageSize,
              fit: fit,
            );
            if (tapped != null) {
              onSelectDetection(tapped);
            }
          },
          child: CustomPaint(
            size: containerSize,
            painter: _InteractiveBBoxPainter(
              detections: detections,
              sourceImageSize: sourceImageSize,
              fit: fit,
              selectedDetection: selectedDetection,
            ),
          ),
        );
      },
    );
  }
}

class _InteractiveBBoxPainter extends CustomPainter {
  final List<DetectionResult> detections;
  final Size? sourceImageSize;
  final BoxFit fit;
  final DetectionResult? selectedDetection;

  _InteractiveBBoxPainter({
    required this.detections,
    required this.sourceImageSize,
    required this.fit,
    required this.selectedDetection,
  });

  Color _colorFor(DetectionResult d) {
    if (!d.supported) {
      return const Color(0xFF94A3B8); // Unmapped label
    }
    if (!d.inSelectedTopic) {
      return const Color(0xFFF59E0B); // Out of filtered topic (SCAN-06)
    }
    return const Color(0xFF22C55E); // Supported Grade 6 lesson
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    for (final det in detections) {
      final rect = CoordinateMapper.mapDetectionToWidget(
        detection: det,
        containerSize: size,
        sourceImageSize: sourceImageSize,
        fit: fit,
      );
      if (rect.width <= 1 || rect.height <= 1) continue;

      final isSelected = selectedDetection == det;
      final color = _colorFor(det);

      // Subtle translucent highlight only when selected so we never obscure the object
      if (isSelected) {
        final fillPaint = Paint()
          ..color = color.withValues(alpha: 0.16)
          ..style = PaintingStyle.fill;
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(10)),
          fillPaint,
        );
      }

      final strokePaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 3.5 : 2.5;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(10)),
        strokePaint,
      );

      final title = det.vocabulary != null
          ? '${det.vocabulary!.word} • ${det.confidenceText}'
          : '${det.label} (${det.confidenceText})';

      final tp = TextPainter(
        text: TextSpan(
          text: title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '...',
      )..layout(maxWidth: (size.width - 12).clamp(40.0, double.infinity));

      const padH = 8.0;
      const padV = 4.0;
      final tagW = tp.width + padH * 2;
      final tagH = tp.height + padV * 2;

      final tagLeft = rect.left
          .clamp(4.0, (size.width - tagW - 4.0).clamp(4.0, double.infinity))
          .toDouble();
      final preferredTop = rect.top - tagH - 2;
      final tagTop = (preferredTop >= 4.0 ? preferredTop : rect.top + 4.0)
          .clamp(4.0, (size.height - tagH - 4.0).clamp(4.0, double.infinity))
          .toDouble();

      final tagRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(tagLeft, tagTop, tagW, tagH),
        const Radius.circular(8),
      );
      canvas.drawRRect(tagRect, Paint()..color = color);
      tp.paint(canvas, Offset(tagLeft + padH, tagTop + padV));
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InteractiveBBoxPainter oldDelegate) {
    return oldDelegate.detections != detections ||
        oldDelegate.sourceImageSize != sourceImageSize ||
        oldDelegate.fit != fit ||
        oldDelegate.selectedDetection != selectedDetection;
  }
}
