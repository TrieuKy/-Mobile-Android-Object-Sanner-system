import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:object_detection_app/utils/image_utils.dart';

void main() {
  group('ImageUtils tests', () {
    test('Resize image to model input size', () {
      final source = img.Image(width: 640, height: 480);

      final result = ImageUtils.resizeImage(source, width: 320, height: 320);

      expect(result.width, 320);
      expect(result.height, 320);
    });

    test('Rotate image by 90 degrees', () {
      final source = img.Image(width: 640, height: 480);

      final result = ImageUtils.rotateImage(source, 90);

      expect(result.width, 480);
      expect(result.height, 640);
    });

    test('Rotate image by 180 degrees', () {
      final source = img.Image(width: 640, height: 480);

      final result = ImageUtils.rotateImage(source, 180);

      expect(result.width, 640);
      expect(result.height, 480);
    });

    test('Keep original image at zero rotation', () {
      final source = img.Image(width: 320, height: 240);

      final result = ImageUtils.rotateImage(source, 0);

      expect(result, same(source));
    });
  });
}
