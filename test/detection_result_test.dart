import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:object_detection_app/models/detection_result.dart';

void main() {
  group('DetectionResult tests', () {
    const box = Rect.fromLTRB(0.1, 0.2, 0.8, 0.9);

    test('Convert confidence to percentage', () {
      const result = DetectionResult(
        classId: 0,
        label: 'person',
        confidence: 0.95,
        boundingBox: box,
      );

      expect(result.confidencePercent, closeTo(95.0, 0.001));

      expect(result.confidenceText, '95.0%');
    });

    test('Classify person correctly', () {
      const result = DetectionResult(
        classId: 0,
        label: 'person',
        confidence: 0.9,
        boundingBox: box,
      );

      expect(result.category, ObjectCategory.person);

      expect(result.categoryName, 'Con người');
    });

    test('Classify animal correctly', () {
      const result = DetectionResult(
        classId: 17,
        label: 'dog',
        confidence: 0.85,
        boundingBox: box,
      );

      expect(result.category, ObjectCategory.animal);

      expect(result.categoryName, 'Động vật');
    });

    test('Classify object correctly', () {
      const result = DetectionResult(
        classId: 61,
        label: 'chair',
        confidence: 0.8,
        boundingBox: box,
      );

      expect(result.category, ObjectCategory.object);

      expect(result.categoryName, 'Đồ vật');
    });

    test('Preserve normalized bounding box', () {
      const result = DetectionResult(
        classId: 0,
        label: 'person',
        confidence: 0.9,
        boundingBox: box,
      );

      expect(result.boundingBox.left, 0.1);
      expect(result.boundingBox.top, 0.2);
      expect(result.boundingBox.right, 0.8);
      expect(result.boundingBox.bottom, 0.9);
    });
  });
}
