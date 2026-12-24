import 'dart:ui';

import 'app_models.dart';

enum ObjectCategory { person, animal, object }

class DetectionResult {
  final int classId;
  final String label;
  final double confidence;

  /// Normalized bounding box [0..1] in image space (left, top, right, bottom).
  final Rect boundingBox;

  /// Pixel bounding box [x1, y1, x2, y2] in source image dimensions (V3.0 Section H).
  final Rect? pixelBoundingBox;

  final String modelId;
  final bool supported;
  final bool inSelectedTopic;
  final String? statusMessage;
  final VocabularyItem? vocabulary;

  const DetectionResult({
    required this.classId,
    required this.label,
    required this.confidence,
    required this.boundingBox,
    this.pixelBoundingBox,
    this.modelId = 'efficientdet-lite0-legacy',
    this.supported = false,
    this.inSelectedTopic = true,
    this.statusMessage,
    this.vocabulary,
  });

  factory DetectionResult.fromApiJson(
    Map<String, dynamic> json, {
    required String modelId,
    required int imageWidth,
    required int imageHeight,
  }) {
    final rawXyxy = (json['bbox_xyxy'] as List<dynamic>?) ?? const [];
    final rawNorm = (json['bbox_norm'] as List<dynamic>?) ?? const [];

    Rect? pixelRect;
    Rect normRect;

    if (rawXyxy.length == 4) {
      final x1 = (rawXyxy[0] as num).toDouble();
      final y1 = (rawXyxy[1] as num).toDouble();
      final x2 = (rawXyxy[2] as num).toDouble();
      final y2 = (rawXyxy[3] as num).toDouble();
      pixelRect = Rect.fromLTRB(x1, y1, x2, y2);
      if (rawNorm.length == 4) {
        normRect = Rect.fromLTRB(
          (rawNorm[0] as num).toDouble().clamp(0.0, 1.0),
          (rawNorm[1] as num).toDouble().clamp(0.0, 1.0),
          (rawNorm[2] as num).toDouble().clamp(0.0, 1.0),
          (rawNorm[3] as num).toDouble().clamp(0.0, 1.0),
        );
      } else if (imageWidth > 0 && imageHeight > 0) {
        normRect = Rect.fromLTRB(
          (x1 / imageWidth).clamp(0.0, 1.0),
          (y1 / imageHeight).clamp(0.0, 1.0),
          (x2 / imageWidth).clamp(0.0, 1.0),
          (y2 / imageHeight).clamp(0.0, 1.0),
        );
      } else {
        normRect = Rect.zero;
      }
    } else if (rawNorm.length == 4) {
      normRect = Rect.fromLTRB(
        (rawNorm[0] as num).toDouble().clamp(0.0, 1.0),
        (rawNorm[1] as num).toDouble().clamp(0.0, 1.0),
        (rawNorm[2] as num).toDouble().clamp(0.0, 1.0),
        (rawNorm[3] as num).toDouble().clamp(0.0, 1.0),
      );
    } else {
      normRect = Rect.zero;
    }

    final vocabJson = json['vocabulary'];
    final vocab = vocabJson is Map<String, dynamic>
        ? VocabularyItem.fromJson(vocabJson)
        : null;

    return DetectionResult(
      classId: ((json['class_id'] as num?) ?? -1).toInt(),
      label: (json['label'] as String?) ?? '',
      confidence: ((json['confidence'] as num?) ?? 0.0).toDouble(),
      boundingBox: normRect,
      pixelBoundingBox: pixelRect,
      modelId: modelId,
      supported: (json['supported'] as bool?) ?? (vocab != null),
      inSelectedTopic: (json['in_selected_topic'] as bool?) ?? true,
      statusMessage: json['status_message'] as String?,
      vocabulary: vocab,
    );
  }

  DetectionResult copyWith({
    String? modelId,
    bool? supported,
    bool? inSelectedTopic,
    String? statusMessage,
    VocabularyItem? vocabulary,
  }) {
    return DetectionResult(
      classId: classId,
      label: label,
      confidence: confidence,
      boundingBox: boundingBox,
      pixelBoundingBox: pixelBoundingBox,
      modelId: modelId ?? this.modelId,
      supported: supported ?? this.supported,
      inSelectedTopic: inSelectedTopic ?? this.inSelectedTopic,
      statusMessage: statusMessage ?? this.statusMessage,
      vocabulary: vocabulary ?? this.vocabulary,
    );
  }

  String get displayLabel => vocabulary?.word ?? label;

  // Danh sách động vật trong bộ dữ liệu COCO.
  static const Set<String> _animalLabels = {
    'bird',
    'cat',
    'dog',
    'horse',
    'sheep',
    'cow',
    'elephant',
    'bear',
    'zebra',
    'giraffe',
  };

  // Chuyển độ tin cậy sang phần trăm.
  double get confidencePercent => confidence * 100;

  String get confidenceText => '${confidencePercent.toStringAsFixed(1)}%';

  // Phân loại vật thể thành ba nhóm.
  ObjectCategory get category {
    final normalizedLabel = label.trim().toLowerCase();

    if (normalizedLabel == 'person') {
      return ObjectCategory.person;
    }

    if (_animalLabels.contains(normalizedLabel)) {
      return ObjectCategory.animal;
    }

    return ObjectCategory.object;
  }

  // Tên nhóm vật thể bằng tiếng Việt.
  String get categoryName {
    switch (category) {
      case ObjectCategory.person:
        return 'Con người';

      case ObjectCategory.animal:
        return 'Động vật';

      case ObjectCategory.object:
        return 'Đồ vật';
    }
  }

  @override
  String toString() {
    return 'DetectionResult('
        'classId: $classId, '
        'label: $label, '
        'confidence: $confidenceText, '
        'category: $categoryName, '
        'boundingBox: $boundingBox)';
  }
}

class ScanDetectionResponse {
  final String modelId;
  final int imageWidth;
  final int imageHeight;
  final double latencyMs;
  final List<DetectionResult> detections;

  const ScanDetectionResponse({
    required this.modelId,
    required this.imageWidth,
    required this.imageHeight,
    required this.latencyMs,
    required this.detections,
  });

  factory ScanDetectionResponse.fromJson(Map<String, dynamic> json) {
    final modelId = (json['model_id'] as String?) ?? 'yolo11n-coco';
    final width = ((json['image_width'] as num?) ?? 0).toInt();
    final height = ((json['image_height'] as num?) ?? 0).toInt();
    final latency = ((json['latency_ms'] as num?) ?? 0).toDouble();
    final rawList = (json['detections'] as List<dynamic>?) ?? const [];

    return ScanDetectionResponse(
      modelId: modelId,
      imageWidth: width,
      imageHeight: height,
      latencyMs: latency,
      detections: rawList
          .map(
            (e) => DetectionResult.fromApiJson(
              e as Map<String, dynamic>,
              modelId: modelId,
              imageWidth: width,
              imageHeight: height,
            ),
          )
          .toList(),
    );
  }
}
