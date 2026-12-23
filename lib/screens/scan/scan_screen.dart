import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../models/detection_result.dart';
import '../../providers/app_providers.dart';
import '../../services/camera_service.dart';
import '../../services/detection/detection_engine.dart';
import '../../services/frame_controller.dart';
import '../../widgets/bounding_box_overlay.dart';
import '../../widgets/vocabulary_bottom_sheet.dart';
import 'group_study_screen.dart';

enum ScanMode {
  realtimeMulti('SCAN-01', 'Quét trực tiếp'),
  singleFocus('SCAN-02', 'Một vật thể'),
  photoCapture('SCAN-03', 'Chụp ảnh nét'),
  galleryPick('SCAN-04', 'Chọn ảnh'),
  missionHunt('SCAN-05', 'Nhiệm vụ');

  final String code;
  final String label;
  const ScanMode(this.code, this.label);
}

class ScanScreen extends ConsumerStatefulWidget {
  final bool autoInitialize;

  const ScanScreen({super.key, this.autoInitialize = true});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen>
    with WidgetsBindingObserver {
  final CameraService _cameraService = CameraService();
  final FrameController _frameController = FrameController(
    minimumInterval: const Duration(milliseconds: 950),
  );
  final ImagePicker _imagePicker = ImagePicker();

  DetectionEngine? _engine;
  DetectionEngineKind _engineKind = DetectionEngineKind.yoloServer;
  ScanMode _scanMode = ScanMode.realtimeMulti;

  List<DetectionResult> _detections = [];
  DetectionResult? _selectedDetection;
  Size? _lastImageSize;
  Uint8List? _frozenPhotoBytes;

  bool _isLoading = true;
  bool _isPaused = false;
  bool _isBusyScanning = false;
  bool _permissionDenied = false;
  bool _isForeground = true;
  bool _isDisposed = false;
  bool _sheetOpen = false;

  String? _errorMessage;
  double _confidenceThreshold = 0.45;
  double _lastLatencyMs = 0;
  String _activeModelId = 'yolo11n-coco';
  int? _selectedTopicFilterId;

  // Mission stability tracking (SCAN-05)
  int _missionConsecutiveHits = 0;
  double _missionBestConfidence = 0;
  bool _missionCompleting = false;

  Future<void> _cameraTask = Future<void>.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _frameController.pause();

    final savedThreshold =
        ref.read(authProvider).user?.settings.confidenceThreshold;
    if (savedThreshold != null) {
      _confidenceThreshold = savedThreshold.clamp(0.15, 0.9);
    }

    if (ref.read(activeMissionProvider) != null) {
      _scanMode = ScanMode.missionHunt;
    }

    if (widget.autoInitialize) {
      _enqueueCameraTask(_initializeScanner);
    } else {
      _isLoading = false;
    }
  }

  void _enqueueCameraTask(Future<void> Function() operation) {
    _cameraTask = _cameraTask.then((_) async {
      try {
        await operation();
      } catch (error) {
        if (!mounted || _isDisposed) return;
        setState(() {
          _errorMessage = error.toString();
          _isLoading = false;
        });
      }
    });
  }

  DetectionEngine _createEngine(DetectionEngineKind kind) {
    final repo = ref.read(repositoryProvider);
    final storage = ref.read(tokenStorageProvider);
    switch (kind) {
      case DetectionEngineKind.yoloServer:
        return RemoteYoloEngine(repository: repo);
      case DetectionEngineKind.yoloLocalOffline:
        return LocalYoloEngine(repository: repo, storage: storage);
      case DetectionEngineKind.efficientDetLocal:
        return EfficientDetEngine(repository: repo, storage: storage);
    }
  }

  Future<void> _initializeScanner() async {
    if (_isDisposed || !_isForeground) return;

    _frameController.pause();
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _permissionDenied = false;
        _detections = [];
      });
    }

    // FR02 / TC01: Request camera permission gracefully
    try {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        if (!mounted || _isDisposed) return;
        setState(() {
          _permissionDenied = true;
          _isLoading = false;
        });
        return;
      }
    } catch (_) {
      // Non-mobile platforms where permission_handler is unavailable continue directly
    }

    try {
      _engine?.dispose();
      final engine = _createEngine(_engineKind);
      await engine.initialize();
      _engine = engine;
      _activeModelId = engine.modelId;

      await _cameraService.initializeCamera();
      if (_isDisposed || !_isForeground) {
        await _releaseResources();
        return;
      }

      if (_usesLiveStream) {
        _frameController.reset();
        _frameController.resume();
        await _cameraService.startImageStream(_onCameraFrame);
      }

      if (!mounted || _isDisposed) return;
      setState(() {
        _isLoading = false;
        _isPaused = false;
      });
    } catch (error) {
      await _releaseResources();
      if (!mounted || _isDisposed) return;
      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    }
  }

  bool get _usesLiveStream =>
      _scanMode == ScanMode.realtimeMulti ||
      _scanMode == ScanMode.singleFocus ||
      _scanMode == ScanMode.missionHunt;

  static const Map<DeviceOrientation, int> _deviceOrientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  int _getCameraRotation(CameraController controller) {
    final sensor = controller.description.sensorOrientation;
    final devRot = _deviceOrientations[controller.value.deviceOrientation] ?? 0;
    return (sensor - devRot + 360) % 360;
  }

  void _onCameraFrame(CameraImage cameraImage) {
    if (!mounted ||
        _isDisposed ||
        !_isForeground ||
        _isPaused ||
        _isLoading ||
        _sheetOpen ||
        _frozenPhotoBytes != null ||
        !_usesLiveStream) {
      return;
    }

    if (!_frameController.tryStartProcessing()) return;

    final controller = _cameraService.controller;
    final engine = _engine;
    if (controller == null || engine == null) {
      _frameController.finishProcessing(success: false);
      return;
    }

    final rotation = _getCameraRotation(controller);
    _runAsyncFrameDetection(engine, cameraImage, rotation);
  }

  Future<void> _runAsyncFrameDetection(
    DetectionEngine engine,
    CameraImage cameraImage,
    int rotation,
  ) async {
    bool success = false;
    try {
      final resp = await engine.detectCameraFrame(
        cameraImage,
        rotation: rotation,
        confidenceThreshold: _confidenceThreshold,
        topicId: _selectedTopicFilterId,
      );
      success = true;
      if (!mounted || _isDisposed || _isPaused || _frozenPhotoBytes != null) {
        return;
      }
      _applyDetectionResponse(resp);
    } catch (e) {
      if (!mounted || _isDisposed) return;
      setState(() {
        _errorMessage = e.toString();
      });
    } finally {
      _frameController.finishProcessing(success: success);
    }
  }

  void _applyDetectionResponse(ScanDetectionResponse resp) {
    var list = resp.detections;
    // SCAN-02: Single object focus picks the highest-confidence or most central object
    if (_scanMode == ScanMode.singleFocus && list.length > 1) {
      list = [list.first];
    }

    setState(() {
      _errorMessage = null;
      _activeModelId = resp.modelId;
      _lastLatencyMs = resp.latencyMs;
      _lastImageSize = Size(
        resp.imageWidth.toDouble(),
        resp.imageHeight.toDouble(),
      );
      _detections = list;
    });

    // SCAN-05: Evaluate active camera mission stability
    if (_scanMode == ScanMode.missionHunt) {
      _evaluateMissionProgress(list);
    }
  }

  Future<void> _evaluateMissionProgress(List<DetectionResult> list) async {
    final mission = ref.read(activeMissionProvider);
    if (mission == null || mission.completed || _missionCompleting) return;

    final match = list.where((d) {
      return d.label.toLowerCase() == mission.targetLabel.toLowerCase() &&
          d.confidence >= mission.minConfidence;
    }).toList();

    if (match.isEmpty) {
      if (_missionConsecutiveHits > 0 && mounted) {
        setState(() => _missionConsecutiveHits = 0);
      }
      return;
    }

    final bestConf = match.first.confidence;
    final nextHits = _missionConsecutiveHits + 1;
    setState(() {
      _missionConsecutiveHits = nextHits;
      if (bestConf > _missionBestConfidence) {
        _missionBestConfidence = bestConf;
      }
    });

    if (nextHits >= mission.requiredFrames) {
      _missionCompleting = true;
      try {
        final completed = await ref.read(repositoryProvider).completeMission(
          missionId: mission.id,
          detectedLabel: mission.targetLabel,
          confidence: _missionBestConfidence,
          consecutiveFrames: nextHits,
        );
        ref.read(activeMissionProvider.notifier).state = completed;
        ref.invalidate(missionsProvider);
        ref.invalidate(rewardsProvider);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Chúc mừng! Hoàn thành nhiệm vụ "${mission.titleEn}" (+${mission.rewardPoints} điểm)!',
            ),
            backgroundColor: AppTheme.success,
          ),
        );
      } catch (_) {
      } finally {
        _missionCompleting = false;
      }
    }
  }

  Future<void> _captureAndDetectPhoto() async {
    final engine = _engine;
    if (engine == null || !_cameraService.isInitialized || _isBusyScanning) {
      return;
    }
    setState(() {
      _isBusyScanning = true;
      _errorMessage = null;
    });
    _frameController.pause();
    try {
      final file = await _cameraService.takePicture();
      final bytes = await file.readAsBytes();
      final resp = await engine.detectImageBytes(
        bytes,
        confidenceThreshold: _confidenceThreshold,
        topicId: _selectedTopicFilterId,
      );
      if (!mounted) return;
      setState(() {
        _frozenPhotoBytes = bytes;
        _isBusyScanning = false;
      });
      _applyDetectionResponse(resp);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusyScanning = false;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _pickAndDetectGalleryImage() async {
    final engine = _engine ?? _createEngine(_engineKind);
    _engine = engine;
    try {
      final picked = await _imagePicker.pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      setState(() {
        _isBusyScanning = true;
        _errorMessage = null;
        _scanMode = ScanMode.galleryPick;
      });
      _frameController.pause();
      await _cameraService.stopImageStream();

      final bytes = await picked.readAsBytes();
      final resp = await engine.detectImageBytes(
        bytes,
        confidenceThreshold: _confidenceThreshold,
        topicId: _selectedTopicFilterId,
      );
      if (!mounted) return;
      setState(() {
        _frozenPhotoBytes = bytes;
        _isBusyScanning = false;
      });
      _applyDetectionResponse(resp);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusyScanning = false;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _resumeLiveCamera() async {
    setState(() {
      _frozenPhotoBytes = null;
      _detections = [];
      _selectedDetection = null;
      _errorMessage = null;
      if (_scanMode == ScanMode.galleryPick) {
        _scanMode = ScanMode.realtimeMulti;
      }
    });
    if (_cameraService.isInitialized && _usesLiveStream) {
      _frameController.resume();
      await _cameraService.startImageStream(_onCameraFrame);
    } else if (widget.autoInitialize) {
      _enqueueCameraTask(_initializeScanner);
    }
  }

  Future<void> _switchMode(ScanMode nextMode) async {
    if (nextMode == ScanMode.galleryPick) {
      await _pickAndDetectGalleryImage();
      return;
    }

    setState(() {
      _scanMode = nextMode;
      _frozenPhotoBytes = null;
      _detections = [];
      _selectedDetection = null;
      _missionConsecutiveHits = 0;
      _missionBestConfidence = 0;
    });

    if (_usesLiveStream) {
      if (_cameraService.isInitialized) {
        _frameController.resume();
        await _cameraService.startImageStream(_onCameraFrame);
      }
    } else {
      _frameController.pause();
      await _cameraService.stopImageStream();
    }
  }

  Future<void> _switchEngine(DetectionEngineKind kind) async {
    if (kind == _engineKind) return;
    setState(() {
      _engineKind = kind;
      _detections = [];
    });
    if (widget.autoInitialize) {
      _enqueueCameraTask(_initializeScanner);
    }
  }

  Future<void> _openGroupStudy() async {
    final snapshot = List<DetectionResult>.from(_detections);
    setState(() => _sheetOpen = true);
    _frameController.pause();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GroupStudyScreen(
          detections: snapshot,
          modelId: _activeModelId,
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _sheetOpen = false);
    if (!_isPaused && _frozenPhotoBytes == null && _usesLiveStream) {
      _frameController.resume();
    }
  }

  Future<void> _openVocabularySheet(DetectionResult det) async {
    setState(() {
      _selectedDetection = det;
      _sheetOpen = true;
    });
    _frameController.pause();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => VocabularyBottomSheet(
        detection: det,
        scanMode: _selectedTopicFilterId != null ? 'SCAN-06' : _scanMode.code,
      ),
    );

    if (!mounted) return;
    setState(() {
      _sheetOpen = false;
      _selectedDetection = null;
    });
    if (!_isPaused && _frozenPhotoBytes == null && _usesLiveStream) {
      _frameController.resume();
    }
  }

  Future<void> _releaseResources() async {
    _frameController.pause();
    try {
      await _cameraService.dispose();
    } finally {
      _engine?.dispose();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.autoInitialize || _isDisposed) return;
    if (state == AppLifecycleState.inactive) return;

    if (state == AppLifecycleState.resumed) {
      if (_isForeground) return;
      _isForeground = true;
      _enqueueCameraTask(_initializeScanner);
      return;
    }

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (!_isForeground) return;
      _isForeground = false;
      _frameController.pause();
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

  @override
  Widget build(BuildContext context) {
    final topicsAsync = ref.watch(topicsProvider);
    final activeMission = ref.watch(activeMissionProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0B1120),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Quét vật thể học tiếng Anh',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            Text(
              '$_activeModelId • ${_lastLatencyMs.round()} ms',
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _cameraService.isInitialized
                ? () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final ok = await _cameraService.toggleFlash();
                    if (!mounted) return;
                    setState(() {});
                    if (!ok) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Thiết bị không hỗ trợ đèn flash.'),
                        ),
                      );
                    }
                  }
                : null,
            icon: Icon(
              _cameraService.isFlashOn ? Icons.flash_on : Icons.flash_off,
            ),
            tooltip: 'Đèn flash',
          ),
          PopupMenuButton<DetectionEngineKind>(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Chọn mô hình nhận diện (SCAN-08 / SCAN-09)',
            onSelected: _switchEngine,
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: DetectionEngineKind.yoloServer,
                checked: _engineKind == DetectionEngineKind.yoloServer,
                child: const Text('YOLO11 (Server AI — Chính)'),
              ),
              CheckedPopupMenuItem(
                value: DetectionEngineKind.yoloLocalOffline,
                checked: _engineKind == DetectionEngineKind.yoloLocalOffline,
                child: const Text('YOLO11 TFLite (Ngoại tuyến — SCAN-08)'),
              ),
              CheckedPopupMenuItem(
                value: DetectionEngineKind.efficientDetLocal,
                checked: _engineKind == DetectionEngineKind.efficientDetLocal,
                child: const Text('EfficientDet (On-Device — SCAN-09)'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Mode Selector Bar (SCAN-01..05)
            _buildModeSelectorBar(),

            // SCAN-06 Topic Filter Chips
            topicsAsync.when(
              data: (data) => _buildTopicFilterBar(data.topics),
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
            ),

            // SCAN-05 Active Mission Banner
            if (_scanMode == ScanMode.missionHunt && activeMission != null)
              _buildMissionBanner(activeMission),

            // Camera Preview or Frozen Image + Interactive Tappable BBoxes
            Expanded(
              child: Container(
                width: double.infinity,
                color: Colors.black,
                child: _buildViewport(),
              ),
            ),

            // Bottom Control & Detected Objects Strip
            _buildBottomControlPanel(),
          ],
        ),
      ),
    );
  }

  Widget _buildModeSelectorBar() {
    return Container(
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: ScanMode.values.map((mode) {
            final selected = _scanMode == mode;
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(mode.label),
                selected: selected,
                selectedColor: AppTheme.primary,
                backgroundColor: const Color(0xFF1E293B),
                labelStyle: TextStyle(
                  color: selected ? Colors.white : const Color(0xFFCBD5E1),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => _switchMode(mode),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildTopicFilterBar(List<TopicModel> topics) {
    return Container(
      color: const Color(0xFF111827),
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            FilterChip(
              label: const Text('Tất cả chủ đề'),
              selected: _selectedTopicFilterId == null,
              onSelected: (_) => setState(() => _selectedTopicFilterId = null),
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 6),
            ...topics.map(
              (t) => Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  label: Text(t.nameEn),
                  selected: _selectedTopicFilterId == t.id,
                  onSelected: (_) => setState(
                    () => _selectedTopicFilterId =
                        _selectedTopicFilterId == t.id ? null : t.id,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMissionBanner(MissionModel mission) {
    final progress = (_missionConsecutiveHits / mission.requiredFrames)
        .clamp(0.0, 1.0);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: mission.completed
          ? const Color(0xFF14532D)
          : const Color(0xFF1E3A8A),
      child: Row(
        children: [
          Icon(
            mission.completed ? Icons.emoji_events : Icons.radar_rounded,
            color: Colors.amberAccent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mission.completed
                      ? 'Đã hoàn thành: ${mission.titleEn}!'
                      : 'Nhiệm vụ: ${mission.titleEn} — ${mission.titleVi}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: mission.completed ? 1.0 : progress,
                  backgroundColor: Colors.white24,
                  color: Colors.amberAccent,
                  minHeight: 5,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              ref.read(activeMissionProvider.notifier).state = null;
              _switchMode(ScanMode.realtimeMulti);
            },
            icon: const Icon(Icons.close, color: Colors.white70, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildViewport() {
    // FR02 / TC01: Camera permission denied graceful fallback
    if (_permissionDenied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                color: Colors.amberAccent,
                size: 56,
              ),
              const SizedBox(height: 14),
              const Text(
                'Ứng dụng chưa có quyền Camera',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Bạn vẫn có thể học từ vựng lớp 6 qua Flashcard hoặc chọn ảnh từ thư viện mà không cần bật camera.',
                style: TextStyle(color: Color(0xFFCBD5E1), height: 1.45),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => openAppSettings(),
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Mở cài đặt quyền'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                    ),
                    onPressed: _pickAndDetectGalleryImage,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Chọn ảnh thư viện'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.amberAccent,
                      side: const BorderSide(color: Colors.amberAccent),
                    ),
                    onPressed: () {
                      ref.read(mainTabIndexProvider.notifier).state = 0;
                    },
                    icon: const Icon(Icons.style_outlined),
                    label: const Text('Học bằng Flashcard'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (_frozenPhotoBytes != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(_frozenPhotoBytes!, fit: BoxFit.contain),
          BoundingBoxOverlay(
            detections: _detections,
            sourceImageSize: _lastImageSize,
            fit: BoxFit.contain,
            selectedDetection: _selectedDetection,
            onSelectDetection: _openVocabularySheet,
          ),
          if (_isBusyScanning)
            const Center(child: CircularProgressIndicator()),
        ],
      );
    }

    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text(
              'Đang khởi tạo camera và YOLO...',
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    }

    final controller = _cameraService.controller;
    if (controller == null || !controller.value.isInitialized) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.camera_alt_outlined,
                color: Colors.white54,
                size: 56,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage ?? 'Camera chưa sẵn sàng',
                style: const TextStyle(color: Colors.white70),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                children: [
                  FilledButton(
                    onPressed: () => _enqueueCameraTask(_initializeScanner),
                    child: const Text('Thử lại'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                    ),
                    onPressed: _pickAndDetectGalleryImage,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Chọn ảnh'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: CameraPreview(
            controller,
            child: BoundingBoxOverlay(
              detections: _detections,
              sourceImageSize: _lastImageSize,
              fit: BoxFit.fill,
              selectedDetection: _selectedDetection,
              onSelectDetection: _openVocabularySheet,
            ),
          ),
        ),
        if (_isBusyScanning)
          Container(
            color: Colors.black45,
            child: const Center(child: CircularProgressIndicator()),
          ),
        if (_errorMessage != null)
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Material(
              color: Colors.red.shade900.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Icon(Icons.wifi_off, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _errorMessage = null),
                      child: const Text(
                        'Đóng',
                        style: TextStyle(color: Colors.amberAccent),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBottomControlPanel() {
    final uniqueSupportedIds = _detections
        .where((d) => d.supported && d.vocabulary != null)
        .map((d) => d.vocabulary!.id)
        .toSet();

    return Container(
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (uniqueSupportedIds.length >= 2) ...[
            FilledButton.tonalIcon(
              onPressed: _openGroupStudy,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF065F46),
                foregroundColor: Colors.white,
                minimumSize: const Size(48, 42),
              ),
              icon: const Icon(Icons.layers_rounded, size: 18),
              label: Text(
                'Tạo bộ ôn tập nhóm (${uniqueSupportedIds.length} từ vừa quét — SCAN-07)',
              ),
            ),
            const SizedBox(height: 8),
          ],
          // Detected objects quick-tap chips
          if (_detections.isEmpty)
            Text(
              _isPaused
                  ? 'Đang tạm dừng quét. Nhấn Tiếp tục để nhận diện.'
                  : 'Hướng camera vào đồ vật (sách, chai nước, ghế...) rồi chạm vào khung để học từ.',
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
            )
          else
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _detections.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, idx) {
                  final d = _detections[idx];
                  return ActionChip(
                    avatar: Icon(
                      d.supported
                          ? Icons.menu_book_rounded
                          : Icons.help_outline,
                      size: 18,
                      color: d.supported ? AppTheme.success : Colors.grey,
                    ),
                    label: Text(
                      '${d.displayLabel} (${d.confidenceText})',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onPressed: () => _openVocabularySheet(d),
                  );
                },
              ),
            ),

          const SizedBox(height: 8),
          Row(
            children: [
              const Text(
                'Ngưỡng:',
                style: TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              Expanded(
                child: Slider(
                  value: _confidenceThreshold,
                  min: 0.2,
                  max: 0.9,
                  divisions: 14,
                  label: '${(_confidenceThreshold * 100).round()}%',
                  onChanged: (v) => setState(() => _confidenceThreshold = v),
                ),
              ),
              Text(
                '${(_confidenceThreshold * 100).round()}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),

          Row(
            children: [
              if (_frozenPhotoBytes != null)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _resumeLiveCamera,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Quét lại bằng Camera'),
                  ),
                )
              else if (_scanMode == ScanMode.photoCapture)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _isBusyScanning ? null : _captureAndDetectPhoto,
                    icon: const Icon(Icons.camera_alt_rounded),
                    label: const Text('Chụp ảnh & Nhận diện YOLO'),
                  ),
                )
              else
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _cameraService.isInitialized
                        ? () {
                            setState(() {
                              _isPaused = !_isPaused;
                              if (_isPaused) {
                                _frameController.pause();
                              } else {
                                _frameController.resume();
                              }
                            });
                          }
                        : null,
                    icon: Icon(_isPaused ? Icons.play_arrow : Icons.pause),
                    label: Text(_isPaused ? 'Tiếp tục quét' : 'Tạm dừng'),
                  ),
                ),
              const SizedBox(width: 10),
              IconButton.outlined(
                onPressed: _pickAndDetectGalleryImage,
                style: IconButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white30),
                  minimumSize: const Size(50, 50),
                ),
                icon: const Icon(Icons.photo_library_outlined),
                tooltip: 'Chọn ảnh từ thư viện (SCAN-04)',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
