import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../../models/detection_result.dart';

/// Standard 80-class COCO label set used by Ultralytics YOLO models (indices 0..79).
/// Separate from EfficientDet's 90-slot label file (AT-08 compliance).
const List<String> kYoloCoco80Labels = [
  'person', 'bicycle', 'car', 'motorcycle', 'airplane', 'bus', 'train',
  'truck', 'boat', 'traffic light', 'fire hydrant', 'stop sign',
  'parking meter', 'bench', 'bird', 'cat', 'dog', 'horse', 'sheep', 'cow',
  'elephant', 'bear', 'zebra', 'giraffe', 'backpack', 'umbrella', 'handbag',
  'tie', 'suitcase', 'frisbee', 'skis', 'snowboard', 'sports ball', 'kite',
  'baseball bat', 'baseball glove', 'skateboard', 'surfboard',
  'tennis racket', 'bottle', 'wine glass', 'cup', 'fork', 'knife', 'spoon',
  'bowl', 'banana', 'apple', 'sandwich', 'orange', 'broccoli', 'carrot',
  'hot dog', 'pizza', 'donut', 'cake', 'chair', 'couch', 'potted plant',
  'bed', 'dining table', 'toilet', 'tv', 'laptop', 'mouse', 'remote',
  'keyboard', 'cell phone', 'microwave', 'oven', 'toaster', 'sink',
  'refrigerator', 'book', 'clock', 'vase', 'scissors', 'teddy bear',
  'hair drier', 'toothbrush',
];

class YoloLetterboxResult {
  final Float32List inputTensor;
  final int inputSize;
  final int originalWidth;
  final int originalHeight;
  final double scale;
  final double padX;
  final double padY;

  const YoloLetterboxResult({
    required this.inputTensor,
    required this.inputSize,
    required this.originalWidth,
    required this.originalHeight,
    required this.scale,
    required this.padX,
    required this.padY,
  });
}

/// Dedicated YOLO TFLite preprocessor & postprocessor (letterbox, float32 [0..1],
/// output tensor decode for [1, 84, N] or [1, N, 84], and per-class IoU NMS).
/// Completely isolated from EfficientDet's 4-tensor parser (V3.0 Section F & AT-08).
class YoloTfliteParser {
  YoloTfliteParser._();

  /// Validates that tensor shapes belong to a single-output YOLO model and NOT
  /// a 4-tensor EfficientDet model (AT-08).
  static void validateYoloShapes({
    required List<int> inputShape,
    required List<int> outputShape,
    required int outputTensorCount,
  }) {
    if (outputTensorCount != 1) {
      throw StateError(
        'YOLO TFLite expects exactly 1 output tensor (got $outputTensorCount). '
        'Do not load EfficientDet 4-tensor models into LocalYoloEngine.',
      );
    }
    if (inputShape.length != 4 || inputShape[0] != 1 || inputShape[3] != 3) {
      throw StateError('Unexpected YOLO input shape: $inputShape');
    }
    if (outputShape.length != 3 || outputShape[0] != 1) {
      throw StateError('Unexpected YOLO output shape: $outputShape');
    }
  }

  /// Resizes [source] preserving aspect ratio with centered (114,114,114) padding
  /// and normalizes RGB pixels to float32 [0.0, 1.0].
  static YoloLetterboxResult letterboxAndNormalize(
    img.Image source, {
    int targetSize = 640,
  }) {
    final origW = source.width;
    final origH = source.height;
    final scale = math.min(targetSize / origW, targetSize / origH);
    final newW = math.max(1, (origW * scale).round());
    final newH = math.max(1, (origH * scale).round());
    final padX = (targetSize - newW) / 2.0;
    final padY = (targetSize - newH) / 2.0;
    final padLeft = padX.floor();
    final padTop = padY.floor();

    final resized = img.copyResize(
      source,
      width: newW,
      height: newH,
      interpolation: img.Interpolation.linear,
    );

    final tensor = Float32List(targetSize * targetSize * 3);
    const padNorm = 114.0 / 255.0;
    tensor.fillRange(0, tensor.length, padNorm);

    for (int y = 0; y < newH; y++) {
      final dstY = y + padTop;
      if (dstY < 0 || dstY >= targetSize) continue;
      for (int x = 0; x < newW; x++) {
        final dstX = x + padLeft;
        if (dstX < 0 || dstX >= targetSize) continue;
        final pixel = resized.getPixel(x, y);
        final offset = (dstY * targetSize + dstX) * 3;
        tensor[offset] = pixel.r / 255.0;
        tensor[offset + 1] = pixel.g / 255.0;
        tensor[offset + 2] = pixel.b / 255.0;
      }
    }

    return YoloLetterboxResult(
      inputTensor: tensor,
      inputSize: targetSize,
      originalWidth: origW,
      originalHeight: origH,
      scale: scale,
      padX: padLeft.toDouble(),
      padY: padTop.toDouble(),
    );
  }

  /// Decodes raw YOLO output matrix (batch squeezed to 2D: `[dim1, dim2]`),
  /// applies confidence threshold, inverse letterbox transform, and per-class IoU NMS.
  static List<DetectionResult> decodeOutput({
    required List<List<double>> rawMatrix,
    required YoloLetterboxResult letterbox,
    List<String> labels = kYoloCoco80Labels,
    String modelId = 'yolo11n-tflite-offline',
    double confidenceThreshold = 0.45,
    double iouThreshold = 0.50,
    int maxDetections = 20,
  }) {
    if (rawMatrix.isEmpty || rawMatrix.first.isEmpty) return const [];

    final dim1 = rawMatrix.length;
    final dim2 = rawMatrix.first.length;
    final expectedChannels = 4 + labels.length;

    // Detect layout: [84, 8400] (channels-first) vs [8400, 84] (anchors-first)
    final bool channelsFirst = dim1 == expectedChannels && dim2 != expectedChannels
        ? true
        : (dim2 == expectedChannels ? false : dim1 < dim2);

    final numChannels = channelsFirst ? dim1 : dim2;
    final numAnchors = channelsFirst ? dim2 : dim1;
    if (numChannels < 5) return const [];

    final numClasses = math.min(numChannels - 4, labels.length);
    final candidates = <DetectionResult>[];

    double readAt(int channel, int anchor) =>
        channelsFirst ? rawMatrix[channel][anchor] : rawMatrix[anchor][channel];

    for (int a = 0; a < numAnchors; a++) {
      int bestClass = -1;
      double bestScore = 0.0;
      for (int c = 0; c < numClasses; c++) {
        final score = readAt(4 + c, a);
        if (score > bestScore) {
          bestScore = score;
          bestClass = c;
        }
      }

      if (bestClass < 0 || !bestScore.isFinite || bestScore < confidenceThreshold) {
        continue;
      }

      var cx = readAt(0, a);
      var cy = readAt(1, a);
      var w = readAt(2, a);
      var h = readAt(3, a);
      if (!cx.isFinite || !cy.isFinite || !w.isFinite || !h.isFinite) continue;

      // Ultralytics TFLite exports often output normalized [0..1] cx/cy/w/h.
      // If values look normalized, scale up to inputSize pixel space first.
      if (cx.abs() <= 2.0 && cy.abs() <= 2.0 && w.abs() <= 2.0 && h.abs() <= 2.0) {
        cx *= letterbox.inputSize;
        cy *= letterbox.inputSize;
        w *= letterbox.inputSize;
        h *= letterbox.inputSize;
      }

      final x1Input = cx - w / 2.0;
      final y1Input = cy - h / 2.0;
      final x2Input = cx + w / 2.0;
      final y2Input = cy + h / 2.0;

      // Inverse letterbox transform back to original image pixel space
      final x1Orig =
          ((x1Input - letterbox.padX) / letterbox.scale)
              .clamp(0.0, letterbox.originalWidth.toDouble());
      final y1Orig =
          ((y1Input - letterbox.padY) / letterbox.scale)
              .clamp(0.0, letterbox.originalHeight.toDouble());
      final x2Orig =
          ((x2Input - letterbox.padX) / letterbox.scale)
              .clamp(0.0, letterbox.originalWidth.toDouble());
      final y2Orig =
          ((y2Input - letterbox.padY) / letterbox.scale)
              .clamp(0.0, letterbox.originalHeight.toDouble());

      if (x2Orig <= x1Orig || y2Orig <= y1Orig) continue;

      final normBox = Rect.fromLTRB(
        (x1Orig / letterbox.originalWidth).clamp(0.0, 1.0),
        (y1Orig / letterbox.originalHeight).clamp(0.0, 1.0),
        (x2Orig / letterbox.originalWidth).clamp(0.0, 1.0),
        (y2Orig / letterbox.originalHeight).clamp(0.0, 1.0),
      );
      final pixelBox = Rect.fromLTRB(x1Orig, y1Orig, x2Orig, y2Orig);

      candidates.add(
        DetectionResult(
          classId: bestClass,
          label: labels[bestClass],
          confidence: bestScore.clamp(0.0, 1.0),
          boundingBox: normBox,
          pixelBoundingBox: pixelBox,
          modelId: modelId,
        ),
      );
    }

    return applyPerClassNms(
      candidates,
      iouThreshold: iouThreshold,
      maxDetections: maxDetections,
    );
  }

  static List<DetectionResult> applyPerClassNms(
    List<DetectionResult> detections, {
    double iouThreshold = 0.50,
    int maxDetections = 20,
  }) {
    if (detections.isEmpty) return const [];
    final sorted = List<DetectionResult>.from(detections)
      ..sort((a, b) => b.confidence.compareTo(a.confidence));

    final kept = <DetectionResult>[];
    for (final candidate in sorted) {
      bool suppressed = false;
      for (final existing in kept) {
        if (existing.classId == candidate.classId &&
            computeIoU(existing.boundingBox, candidate.boundingBox) >
                iouThreshold) {
          suppressed = true;
          break;
        }
      }
      if (!suppressed) {
        kept.add(candidate);
        if (kept.length >= maxDetections) break;
      }
    }
    return kept;
  }

  static double computeIoU(Rect a, Rect b) {
    final interLeft = math.max(a.left, b.left);
    final interTop = math.max(a.top, b.top);
    final interRight = math.min(a.right, b.right);
    final interBottom = math.min(a.bottom, b.bottom);
    final interW = math.max(0.0, interRight - interLeft);
    final interH = math.max(0.0, interBottom - interTop);
    final interArea = interW * interH;
    if (interArea <= 0) return 0.0;
    final areaA = math.max(0.0, a.width) * math.max(0.0, a.height);
    final areaB = math.max(0.0, b.width) * math.max(0.0, b.height);
    final unionArea = areaA + areaB - interArea;
    return unionArea <= 0 ? 0.0 : interArea / unionArea;
  }
}
