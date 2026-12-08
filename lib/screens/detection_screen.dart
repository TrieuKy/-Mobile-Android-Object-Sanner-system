import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/detection_result.dart';
import '../services/camera_service.dart';
import '../services/frame_controller.dart';
import '../services/object_detection_service.dart';
import '../widgets/bounding_box_painter.dart';

class DetectionScreen extends StatefulWidget {
  final bool autoInitialize;

  const DetectionScreen({super.key, this.autoInitialize = true});

  @override
  State<DetectionScreen> createState() => _DetectionScreenState();
}

class _DetectionScreenState extends State<DetectionScreen>
    with WidgetsBindingObserver {
  // ==============================
  // SERVICES
  // ==============================

  final CameraService _cameraService = CameraService();

  final ObjectDetectionService _objectDetectionService =
      ObjectDetectionService();

  final FrameController _frameController = FrameController(
    minimumInterval: const Duration(milliseconds: 300),
  );

  // ==============================
  // APPLICATION STATE
  // ==============================

  List<DetectionResult> _detections = [];

  bool _isLoading = true;
  bool _isPaused = false;
  bool _isForeground = true;
  bool _isDisposed = false;

  String? _errorMessage;

  double _confidenceThreshold = 0.5;

  int _inferenceTime = 0;
  int _processingTime = 0;

  Future<void> _cameraTask = Future<void>.value();

  // ==============================
  // INITIALIZATION
  // ==============================

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _frameController.pause();

    if (widget.autoInitialize) {
      _enqueueCameraTask(_initializeDetection);
    } else {
      _isLoading = false;
    }
  }

  // Serialize camera operations.
  void _enqueueCameraTask(Future<void> Function() operation) {
    _cameraTask = _cameraTask.then((_) async {
      try {
        await operation();
      } catch (error, stackTrace) {
        debugPrint('Camera task failed: $error');

        debugPrintStack(stackTrace: stackTrace);

        if (!mounted || _isDisposed) return;

        setState(() {
          _errorMessage = error.toString();
          _isLoading = false;
        });
      }
    });
  }

  // Khoi tao camera va mo hinh AI.
  Future<void> _initializeDetection() async {
    if (_isDisposed || !_isForeground) {
      return;
    }

    _frameController.pause();

    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _detections = [];
      });
    }

    try {
      // Khoi tao AI.
      await _objectDetectionService.initialize();

      if (_isDisposed || !_isForeground) {
        await _releaseResources();
        return;
      }

      // Khoi tao camera.
      await _cameraService.initializeCamera();

      if (_isDisposed || !_isForeground) {
        await _releaseResources();
        return;
      }

      final controller = _cameraService.controller;

      if (controller == null || !controller.value.isInitialized) {
        throw StateError('Không thể khởi tạo camera.');
      }

      // Phien ban ban dau uu tien camera sau.
      if (controller.description.lensDirection != CameraLensDirection.back) {
        throw StateError('Ứng dụng yêu cầu camera sau.');
      }

      _frameController.reset();
      _frameController.resume();

      // Bat dau nhan du lieu camera lien tuc.
      await _cameraService.startImageStream(_processCameraImage);

      if (_isDisposed || !_isForeground) {
        await _releaseResources();
        return;
      }

      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _isPaused = false;
      });

      debugPrint('========== REALTIME AI ==========');
      debugPrint('Camera initialized');
      debugPrint('AI model initialized');
      debugPrint('Image stream started');
      debugPrint('=================================');
    } catch (error, stackTrace) {
      debugPrint('Detection initialization failed: $error');

      debugPrintStack(stackTrace: stackTrace);

      await _releaseResources();

      if (!mounted || _isDisposed) return;

      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    }
  }

  // ==============================
  // CAMERA ORIENTATION
  // ==============================

  static const Map<DeviceOrientation, int> _deviceOrientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  int _getCameraRotation(CameraController controller) {
    final sensorOrientation = controller.description.sensorOrientation;

    final orientation = controller.value.deviceOrientation;

    final deviceRotation = _deviceOrientations[orientation] ?? 0;

    return (sensorOrientation - deviceRotation + 360) % 360;
  }

  // ==============================
  // REALTIME DETECTION
  // ==============================

  void _processCameraImage(CameraImage cameraImage) {
    if (!mounted ||
        _isDisposed ||
        !_isForeground ||
        _isPaused ||
        _isLoading ||
        !_objectDetectionService.isInitialized) {
      return;
    }

    if (!_frameController.tryStartProcessing()) {
      return;
    }

    bool success = false;

    final stopwatch = Stopwatch()..start();

    try {
      final controller = _cameraService.controller;

      if (controller == null) return;

      final rotation = _getCameraRotation(controller);

      // In thong tin frame dau tien.
      if (_frameController.processedFrames == 0) {
        debugPrint(
          'Camera frame: '
          '${cameraImage.width}x${cameraImage.height}',
        );

        debugPrint('Image format: ${cameraImage.format.group}');

        debugPrint('Image planes: ${cameraImage.planes.length}');

        debugPrint('Image rotation: $rotation');
      }

      // Nhan dien vat the.
      final results = _objectDetectionService.detectCameraImage(
        cameraImage,
        rotation: rotation,
        confidenceThreshold: _confidenceThreshold,
      );

      stopwatch.stop();

      success = true;

      if (!mounted || _isDisposed || !_isForeground || _isPaused) {
        return;
      }

      setState(() {
        _detections = results;

        _inferenceTime = _objectDetectionService.lastInferenceTime;

        _processingTime = stopwatch.elapsedMilliseconds;
      });
    } catch (error, stackTrace) {
      _frameController.pause();

      debugPrint('Frame processing failed: $error');

      debugPrintStack(stackTrace: stackTrace);

      if (!mounted || _isDisposed) return;

      setState(() {
        _detections = [];
        _errorMessage = 'Lỗi nhận diện vật thể: $error';
      });
    } finally {
      stopwatch.stop();

      _frameController.finishProcessing(success: success);
    }
  }

  // ==============================
  // PAUSE / RESUME
  // ==============================

  void _toggleDetection() {
    if (_isLoading || _errorMessage != null || !_cameraService.isInitialized) {
      return;
    }

    if (_isPaused) {
      _frameController.resume();

      setState(() {
        _isPaused = false;
      });
    } else {
      _frameController.pause();

      setState(() {
        _isPaused = true;
        _detections = [];
        _inferenceTime = 0;
        _processingTime = 0;
      });
    }
  }

  // ==============================
  // RESOURCE MANAGEMENT
  // ==============================

  Future<void> _releaseResources() async {
    _frameController.pause();

    try {
      await _cameraService.dispose();
    } finally {
      _objectDetectionService.dispose();
    }
  }

  // ==============================
  // APPLICATION LIFECYCLE
  // ==============================

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.autoInitialize || _isDisposed) {
      return;
    }

    // Inactive co the xuat hien khi xin quyen camera.
    if (state == AppLifecycleState.inactive) {
      return;
    }

    if (state == AppLifecycleState.resumed) {
      if (_isForeground) return;

      _isForeground = true;

      _enqueueCameraTask(_initializeDetection);

      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (!_isForeground) return;

      _isForeground = false;

      _frameController.pause();

      if (mounted) {
        setState(() {
          _isLoading = true;
          _detections = [];
          _inferenceTime = 0;
          _processingTime = 0;
        });
      }

      _enqueueCameraTask(_releaseResources);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _isForeground = false;

    _frameController.pause();

    WidgetsBinding.instance.removeObserver(this);

    _enqueueCameraTask(_releaseResources);

    super.dispose();
  }

  // ==============================
  // UI: CAMERA PREVIEW
  // ==============================

  Widget _buildCameraPreview() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Đang khởi tạo camera và AI...'),
          ],
        ),
      );
    }

    final error = _errorMessage;

    if (error != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                color: Colors.redAccent,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(error, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  _enqueueCameraTask(() async {
                    await _releaseResources();
                    await _initializeDetection();
                  });
                },
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }

    final controller = _cameraService.controller;

    if (controller == null || !controller.value.isInitialized) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.camera_alt_outlined, size: 64),
            SizedBox(height: 16),
            Text('Camera chưa sẵn sàng'),
          ],
        ),
      );
    }

    return Center(
      child: CameraPreview(
        controller,
        child: CustomPaint(
          painter: BoundingBoxPainter(detections: _detections),
        ),
      ),
    );
  }

  // ==============================
  // UI: STATUS
  // ==============================

  String get _statusText {
    if (_errorMessage != null) {
      return 'Có lỗi xảy ra';
    }

    if (_isLoading) {
      return 'Đang khởi tạo';
    }

    if (!_cameraService.isInitialized) {
      return 'Chưa khởi tạo camera';
    }

    if (_isPaused) {
      return 'Đã tạm dừng';
    }

    return 'Đang nhận diện';
  }

  Color get _statusColor {
    if (_errorMessage != null) {
      return Colors.redAccent;
    }

    if (_isLoading || _isPaused || !_cameraService.isInitialized) {
      return Colors.orangeAccent;
    }

    return Colors.greenAccent;
  }

  Widget _buildStatusBar() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Icon(Icons.circle, size: 12, color: _statusColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _statusText,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            '${_detections.length} vật thể',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  // ==============================
  // UI: PERFORMANCE
  // ==============================

  Widget _buildPerformanceCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(child: _buildMetric('AI', '$_inferenceTime ms')),
            Expanded(child: _buildMetric('Tổng xử lý', '$_processingTime ms')),
            Expanded(child: _buildMetric('Vật thể', '${_detections.length}')),
          ],
        ),
      ),
    );
  }

  Widget _buildMetric(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  // ==============================
  // UI: CONTROLS
  // ==============================

  Widget _buildDetectionControls() {
    final enabled =
        !_isLoading && _errorMessage == null && _cameraService.isInitialized;

    return Column(
      children: [
        Row(
          children: [
            const Text('Ngưỡng nhận diện'),
            const Spacer(),
            Text('${(_confidenceThreshold * 100).round()}%'),
          ],
        ),
        Slider(
          value: _confidenceThreshold,
          min: 0.1,
          max: 0.9,
          divisions: 8,
          onChanged: enabled
              ? (value) {
                  setState(() {
                    _confidenceThreshold = value;
                  });
                }
              : null,
        ),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: enabled ? _toggleDetection : null,
            icon: Icon(_isPaused ? Icons.play_arrow : Icons.pause),
            label: Text(
              _isPaused ? 'Tiếp tục nhận diện' : 'Tạm dừng nhận diện',
            ),
          ),
        ),
      ],
    );
  }

  // ==============================
  // UI: DETECTION RESULTS
  // ==============================

  Color _getCategoryColor(ObjectCategory category) {
    switch (category) {
      case ObjectCategory.person:
        return Colors.greenAccent;

      case ObjectCategory.animal:
        return Colors.orangeAccent;

      case ObjectCategory.object:
        return Colors.lightBlueAccent;
    }
  }

  IconData _getCategoryIcon(ObjectCategory category) {
    switch (category) {
      case ObjectCategory.person:
        return Icons.person_outline;

      case ObjectCategory.animal:
        return Icons.pets;

      case ObjectCategory.object:
        return Icons.category_outlined;
    }
  }

  Widget _buildResultList() {
    if (_detections.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Chưa có kết quả nhận diện'),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: _detections.length,

      separatorBuilder: (_, _) => const SizedBox(height: 4),

      itemBuilder: (context, index) {
        final detection = _detections[index];

        final color = _getCategoryColor(detection.category);

        return Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            dense: true,
            leading: Icon(_getCategoryIcon(detection.category), color: color),
            title: Text(detection.label),
            subtitle: Text(detection.categoryName),
            trailing: Text(
              detection.confidenceText,
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ),
        );
      },
    );
  }

  // ==============================
  // MAIN UI
  // ==============================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quét vật thể')),
      body: SafeArea(
        child: Column(
          children: [
            _buildStatusBar(),

            // Camera preview.
            Expanded(
              flex: 5,
              child: Container(
                width: double.infinity,
                color: Colors.black,
                child: _buildCameraPreview(),
              ),
            ),

            // Scrollable detection controls and results.
            Expanded(
              flex: 5,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildPerformanceCard(),

                    const SizedBox(height: 8),

                    _buildDetectionControls(),

                    const SizedBox(height: 12),

                    const Text(
                      'Kết quả nhận diện',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    _buildResultList(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
