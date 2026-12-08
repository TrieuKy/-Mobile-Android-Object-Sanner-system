import 'dart:ui';

enum ObjectCategory { person, animal, object }

class DetectionResult {
  final int classId;
  final String label;
  final double confidence;
  final Rect boundingBox;

  const DetectionResult({
    required this.classId,
    required this.label,
    required this.confidence,
    required this.boundingBox,
  });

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
