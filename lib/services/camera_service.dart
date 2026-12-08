import 'package:camera/camera.dart';

class CameraService {
  CameraController? _controller;

  List<CameraDescription> _cameras = [];

  // Trả về controller hiện tại.
  CameraController? get controller => _controller;

  // Trả về danh sách camera.
  List<CameraDescription> get cameras => List.unmodifiable(_cameras);

  // Kiểm tra camera đã được khởi tạo hay chưa.
  bool get isInitialized => _controller?.value.isInitialized ?? false;

  // Khởi tạo camera.
  Future<void> initializeCamera() async {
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
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    _controller = controller;

    try {
      await controller.initialize();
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

  // Giải phóng tài nguyên camera.
  Future<void> dispose() async {
    final controller = _controller;

    _controller = null;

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
