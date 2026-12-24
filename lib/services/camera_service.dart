import 'package:camera/camera.dart';

class CameraService {
  CameraController? _controller;

  List<CameraDescription> _cameras = [];
  FlashMode _flashMode = FlashMode.off;

  // Trả về controller hiện tại.
  CameraController? get controller => _controller;

  // Trả về danh sách camera.
  List<CameraDescription> get cameras => List.unmodifiable(_cameras);

  // Kiểm tra camera đã được khởi tạo hay chưa.
  bool get isInitialized => _controller?.value.isInitialized ?? false;

  FlashMode get flashMode => _flashMode;

  bool get isFlashOn => _flashMode == FlashMode.torch;

  // Khởi tạo camera.
  Future<void> initializeCamera({
    ResolutionPreset resolution = ResolutionPreset.medium,
  }) async {
    await dispose();

    // Lấy danh sách camera trên thiết bị.
    _cameras = await availableCameras();

    if (_cameras.isEmpty) {
      throw CameraException(
        'NoCameraAvailable',
        'Không tìm thấy camera trên thiết bị.',
      );
    }

    // Ưu tiên sử dụng camera sau.
    final CameraDescription selectedCamera = _cameras.firstWhere(
      (camera) => camera.lensDirection == CameraLensDirection.back,
      orElse: () => _cameras.first,
    );

    final controller = CameraController(
      selectedCamera,
      resolution,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    _controller = controller;
    _flashMode = FlashMode.off;

    try {
      await controller.initialize();
      try {
        await controller.setFlashMode(FlashMode.off);
      } catch (_) {
        // Một số máy ảo không hỗ trợ điều khiển flash.
      }
    } catch (_) {
      await dispose();
      rethrow;
    }
  }

  // Bắt đầu nhận luồng hình ảnh cho AI.
  Future<void> startImageStream(
    void Function(CameraImage image) onImage,
  ) async {
    final controller = _controller;

    if (controller == null || !controller.value.isInitialized) {
      throw CameraException(
        'CameraNotInitialized',
        'Camera chưa được khởi tạo.',
      );
    }

    if (!controller.value.isStreamingImages) {
      await controller.startImageStream(onImage);
    }
  }

  // Dừng luồng hình ảnh.
  Future<void> stopImageStream() async {
    final controller = _controller;

    if (controller != null &&
        controller.value.isInitialized &&
        controller.value.isStreamingImages) {
      await controller.stopImageStream();
    }
  }

  // Chụp ảnh nét cho chế độ SCAN-03.
  Future<XFile> takePicture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw CameraException(
        'CameraNotInitialized',
        'Camera chưa sẵn sàng để chụp ảnh.',
      );
    }
    if (controller.value.isStreamingImages) {
      await controller.stopImageStream();
    }
    return controller.takePicture();
  }

  // Bật / tắt đèn flash nếu thiết bị hỗ trợ.
  Future<bool> toggleFlash() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return false;
    }
    final nextMode =
        _flashMode == FlashMode.torch ? FlashMode.off : FlashMode.torch;
    try {
      await controller.setFlashMode(nextMode);
      _flashMode = nextMode;
      return true;
    } catch (_) {
      return false;
    }
  }

  // Giải phóng tài nguyên camera.
  Future<void> dispose() async {
    final controller = _controller;

    _controller = null;
    _flashMode = FlashMode.off;

    if (controller != null) {
      try {
        if (controller.value.isStreamingImages) {
          await controller.stopImageStream();
        }
      } finally {
        await controller.dispose();
      }
    }
  }
}
