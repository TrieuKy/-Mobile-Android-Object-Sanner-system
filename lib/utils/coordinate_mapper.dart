import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../models/detection_result.dart';

/// Maps bounding boxes from source image space to rendered widget space
/// accurately across aspect ratios, BoxFit.contain / BoxFit.cover, and taps.
class CoordinateMapper {
  CoordinateMapper._();

  /// Computes the destination [Rect] where an image of [imageSize] is drawn
  /// inside a container of [containerSize] using [fit].
  static Rect computeDisplayedImageRect({
    required Size imageSize,
    required Size containerSize,
    BoxFit fit = BoxFit.contain,
  }) {
    if (imageSize.width <= 0 ||
        imageSize.height <= 0 ||
        containerSize.width <= 0 ||
        containerSize.height <= 0) {
      return Offset.zero & containerSize;
    }

    final fitted = applyBoxFit(fit, imageSize, containerSize);
    final dstSize = fitted.destination;

    if (fit == BoxFit.cover) {
      final scaleX = containerSize.width / imageSize.width;
      final scaleY = containerSize.height / imageSize.height;
      final scale = math.max(scaleX, scaleY);
      final drawnWidth = imageSize.width * scale;
      final drawnHeight = imageSize.height * scale;
      final dx = (containerSize.width - drawnWidth) / 2.0;
      final dy = (containerSize.height - drawnHeight) / 2.0;
      return Rect.fromLTWH(dx, dy, drawnWidth, drawnHeight);
    }

    final dx = (containerSize.width - dstSize.width) / 2.0;
    final dy = (containerSize.height - dstSize.height) / 2.0;
    return Rect.fromLTWH(dx, dy, dstSize.width, dstSize.height);
  }

  /// Maps a single [DetectionResult] bounding box into [containerSize] coordinates.
  static Rect mapDetectionToWidget({
    required DetectionResult detection,
    required Size containerSize,
    Size? sourceImageSize,
    BoxFit fit = BoxFit.contain,
  }) {
    final effectiveImageSize =
        (sourceImageSize != null &&
            sourceImageSize.width > 0 &&
            sourceImageSize.height > 0)
        ? sourceImageSize
        : containerSize;

    final displayedRect = computeDisplayedImageRect(
      imageSize: effectiveImageSize,
      containerSize: containerSize,
      fit: fit,
    );

    final pixelBox = detection.pixelBoundingBox;
    double leftNorm;
    double topNorm;
    double rightNorm;
    double bottomNorm;

    if (pixelBox != null &&
        sourceImageSize != null &&
        sourceImageSize.width > 0 &&
        sourceImageSize.height > 0) {
      leftNorm = (pixelBox.left / sourceImageSize.width).clamp(0.0, 1.0);
      topNorm = (pixelBox.top / sourceImageSize.height).clamp(0.0, 1.0);
      rightNorm = (pixelBox.right / sourceImageSize.width).clamp(0.0, 1.0);
      bottomNorm = (pixelBox.bottom / sourceImageSize.height).clamp(0.0, 1.0);
    } else {
      leftNorm = detection.boundingBox.left.clamp(0.0, 1.0);
      topNorm = detection.boundingBox.top.clamp(0.0, 1.0);
      rightNorm = detection.boundingBox.right.clamp(0.0, 1.0);
      bottomNorm = detection.boundingBox.bottom.clamp(0.0, 1.0);
    }

    return Rect.fromLTRB(
      displayedRect.left + leftNorm * displayedRect.width,
      displayedRect.top + topNorm * displayedRect.height,
      displayedRect.left + rightNorm * displayedRect.width,
      displayedRect.top + bottomNorm * displayedRect.height,
    );
  }

  /// Finds the best [DetectionResult] for a tap at [tapPosition] inside [containerSize].
  /// When multiple bounding boxes overlap, prefers the smaller area box (more specific object).
  static DetectionResult? hitTestDetection({
    required Offset tapPosition,
    required List<DetectionResult> detections,
    required Size containerSize,
    Size? sourceImageSize,
    BoxFit fit = BoxFit.contain,
    double hitSlop = 10.0,
  }) {
    DetectionResult? bestMatch;
    double bestArea = double.infinity;

    for (final det in detections) {
      final widgetRect = mapDetectionToWidget(
        detection: det,
        containerSize: containerSize,
        sourceImageSize: sourceImageSize,
        fit: fit,
      );
      if (widgetRect.inflate(hitSlop).contains(tapPosition)) {
        final area = widgetRect.width * widgetRect.height;
        if (area < bestArea) {
          bestArea = area;
          bestMatch = det;
        }
      }
    }

    return bestMatch;
  }
}
