import 'package:flutter_test/flutter_test.dart';

import 'package:object_detection_app/services/frame_controller.dart';

void main() {
  group('FrameController tests', () {
    test('Accept the first frame', () {
      final controller = FrameController();

      expect(controller.tryStartProcessing(), isTrue);

      expect(controller.isProcessing, isTrue);
    });

    test('Skip frame while processing', () {
      final controller = FrameController();

      controller.tryStartProcessing();

      expect(controller.tryStartProcessing(), isFalse);

      expect(controller.skippedFrames, 1);
    });

    test('Finish processing successfully', () {
      final controller = FrameController();

      controller.tryStartProcessing();
      controller.finishProcessing();

      expect(controller.isProcessing, isFalse);

      expect(controller.processedFrames, 1);
    });

    test('Skip frame within minimum interval', () {
      final controller = FrameController(
        minimumInterval: const Duration(seconds: 10),
      );

      controller.tryStartProcessing();
      controller.finishProcessing();

      expect(controller.tryStartProcessing(), isFalse);
    });

    test('Pause frame processing', () {
      final controller = FrameController();

      controller.pause();

      expect(controller.isEnabled, isFalse);

      expect(controller.tryStartProcessing(), isFalse);
    });

    test('Resume frame processing', () {
      final controller = FrameController();

      controller.pause();
      controller.resume();

      expect(controller.isEnabled, isTrue);

      expect(controller.tryStartProcessing(), isTrue);
    });

    test('Reset frame statistics', () {
      final controller = FrameController();

      controller.tryStartProcessing();
      controller.finishProcessing();

      controller.reset();

      expect(controller.receivedFrames, 0);
      expect(controller.processedFrames, 0);
      expect(controller.skippedFrames, 0);
      expect(controller.isProcessing, isFalse);
    });

    test('Failed processing releases frame lock', () {
      final controller = FrameController(minimumInterval: Duration.zero);

      controller.tryStartProcessing();

      controller.finishProcessing(success: false);

      expect(controller.isProcessing, isFalse);
      expect(controller.processedFrames, 0);

      expect(controller.tryStartProcessing(), isTrue);
    });
  });
}
