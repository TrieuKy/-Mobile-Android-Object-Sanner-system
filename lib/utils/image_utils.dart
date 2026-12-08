import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;

class ImageUtils {
  ImageUtils._();

  // Chuyen doi hinh anh YUV420 sang RGB.
  static img.Image convertYUV420ToRGB(CameraImage cameraImage) {
    if (cameraImage.format.group != ImageFormatGroup.yuv420 ||
        cameraImage.planes.length != 3) {
      throw ArgumentError('Expected a three-plane YUV420 image.');
    }

    final width = cameraImage.width;
    final height = cameraImage.height;

    final rgbImage = img.Image(width: width, height: height, numChannels: 3);

    final yPlane = cameraImage.planes[0];
    final uPlane = cameraImage.planes[1];
    final vPlane = cameraImage.planes[2];

    final yPixelStride = yPlane.bytesPerPixel ?? 1;
    final uPixelStride = uPlane.bytesPerPixel ?? 1;
    final vPixelStride = vPlane.bytesPerPixel ?? 1;

    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final yIndex = y * yPlane.bytesPerRow + x * yPixelStride;

        final uIndex = (y ~/ 2) * uPlane.bytesPerRow + (x ~/ 2) * uPixelStride;

        final vIndex = (y ~/ 2) * vPlane.bytesPerRow + (x ~/ 2) * vPixelStride;

        final yValue = yPlane.bytes[yIndex];
        final uValue = uPlane.bytes[uIndex] - 128;
        final vValue = vPlane.bytes[vIndex] - 128;

        final r = (yValue + 1.402 * vValue).round().clamp(0, 255).toInt();

        final g = (yValue - 0.344136 * uValue - 0.714136 * vValue)
            .round()
            .clamp(0, 255)
            .toInt();

        final b = (yValue + 1.772 * uValue).round().clamp(0, 255).toInt();

        rgbImage.setPixelRgb(x, y, r, g, b);
      }
    }

    return rgbImage;
  }

  // Xoay hinh anh.
  static img.Image rotateImage(img.Image image, int rotation) {
    if (rotation % 360 == 0) {
      return image;
    }

    return img.copyRotate(image, angle: rotation);
  }

  // Thay doi kich thuoc hinh anh.
  static img.Image resizeImage(
    img.Image image, {
    required int width,
    required int height,
  }) {
    return img.copyResize(
      image,
      width: width,
      height: height,
      interpolation: img.Interpolation.linear,
    );
  }

  // Tien xu ly hinh anh camera.
  static img.Image preprocessCameraImage(
    CameraImage cameraImage, {
    required int rotation,
    required int inputWidth,
    required int inputHeight,
  }) {
    final rgbImage = convertYUV420ToRGB(cameraImage);

    final rotatedImage = rotateImage(rgbImage, rotation);

    return resizeImage(rotatedImage, width: inputWidth, height: inputHeight);
  }
}
