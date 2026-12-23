import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:object_detection_app/models/detection_result.dart';
import 'package:object_detection_app/utils/coordinate_mapper.dart';

void main() {
  group('CoordinateMapper tests', () {
    test('Maps pixel bbox_xyxy correctly with BoxFit.contain letterboxing', () {
      // 16:9 image (1600x900) inside square 400x400 container -> drawn rect is 400x225 centered at y=87.5
      final det = DetectionResult.fromApiJson(
        {
          'class_id': 39,
          'label': 'bottle',
          'confidence': 0.93,
          'bbox_xyxy': [800.0, 0.0, 1600.0, 900.0],
        },
        modelId: 'yolo11n-coco',
        imageWidth: 1600,
        imageHeight: 900,
      );

      final mapped = CoordinateMapper.mapDetectionToWidget(
        detection: det,
        containerSize: const Size(400, 400),
        sourceImageSize: const Size(1600, 900),
        fit: BoxFit.contain,
      );

      expect(mapped.left, closeTo(200.0, 0.5));
      expect(mapped.top, closeTo(87.5, 0.5));
      expect(mapped.right, closeTo(400.0, 0.5));
      expect(mapped.bottom, closeTo(312.5, 0.5));
    });

    test('Hit test prefers smaller nested bounding box when overlapping', () {
      const tableBox = DetectionResult(
        classId: 60,
        label: 'dining table',
        confidence: 0.80,
        boundingBox: Rect.fromLTRB(0.1, 0.2, 0.9, 0.9),
      );
      const bookBox = DetectionResult(
        classId: 73,
        label: 'book',
        confidence: 0.91,
        boundingBox: Rect.fromLTRB(0.3, 0.4, 0.5, 0.6),
      );

      final hitInsideBook = CoordinateMapper.hitTestDetection(
        tapPosition: const Offset(160, 200),
        detections: const [tableBox, bookBox],
        containerSize: const Size(400, 400),
      );
      expect(hitInsideBook?.label, 'book');

      final hitOnlyTable = CoordinateMapper.hitTestDetection(
        tapPosition: const Offset(60, 100),
        detections: const [tableBox, bookBox],
        containerSize: const Size(400, 400),
      );
      expect(hitOnlyTable?.label, 'dining table');

      final hitMiss = CoordinateMapper.hitTestDetection(
        tapPosition: const Offset(5, 5),
        detections: const [tableBox, bookBox],
        containerSize: const Size(400, 400),
        hitSlop: 0,
      );
      expect(hitMiss, isNull);
    });
  });

  group('V3.0 ScanDetectionResponse JSON parsing', () {
    test('Parses mapped Grade 6 vocabulary and unmapped label safely', () {
      final response = ScanDetectionResponse.fromJson({
        'success': true,
        'model_id': 'yolo11n-coco',
        'image_width': 1280,
        'image_height': 720,
        'latency_ms': 42.5,
        'detections': [
          {
            'class_id': 39,
            'label': 'bottle',
            'confidence': 0.93,
            'bbox_xyxy': [128, 72, 640, 360],
            'supported': true,
            'in_selected_topic': true,
            'vocabulary': {
              'id': 25,
              'topic_id': 3,
              'topic_name_en': 'Food & Drinks',
              'topic_name_vi': 'Đồ ăn & Thức uống',
              'word': 'Bottle',
              'ipa': '/ˈbɒt.əl/',
              'part_of_speech': 'noun',
              'meaning_vi': 'Cái chai',
              'example_en': 'This is my water bottle.',
              'example_vi': 'Đây là chai nước của tôi.',
              'is_scannable': true,
            },
          },
          {
            'class_id': 40,
            'label': 'wine glass',
            'confidence': 0.61,
            'bbox_xyxy': [700, 100, 900, 400],
            'supported': false,
            'status_message': 'Vật thể "wine glass" chưa có bài học lớp 6.',
            'vocabulary': null,
          },
        ],
      });

      expect(response.modelId, 'yolo11n-coco');
      expect(response.detections.length, 2);
      expect(response.detections[0].supported, isTrue);
      expect(response.detections[0].vocabulary?.word, 'Bottle');
      expect(response.detections[0].boundingBox.left, closeTo(0.1, 0.001));
      expect(response.detections[0].boundingBox.right, closeTo(0.5, 0.001));
      expect(response.detections[1].supported, isFalse);
      expect(response.detections[1].vocabulary, isNull);
    });
  });
}
