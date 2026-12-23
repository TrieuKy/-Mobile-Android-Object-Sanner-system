import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../../core/storage/token_storage.dart';
import '../../models/app_models.dart';
import '../../models/detection_result.dart';
import '../../repositories/english_vision_repository.dart';
import '../../utils/image_utils.dart';
import '../object_detection_service.dart';
import 'yolo_tflite_parser.dart';

enum DetectionEngineKind { yoloServer, yoloLocalOffline, efficientDetLocal }

abstract class DetectionEngine {
  String get modelId;
  String get displayName;
  DetectionEngineKind get kind;

  Future<void> initialize();

  Future<ScanDetectionResponse> detectImageBytes(
    Uint8List imageBytes, {
    required double confidenceThreshold,
    int? topicId,
  });

  Future<ScanDetectionResponse> detectCameraFrame(
    CameraImage cameraImage, {
    required int rotation,
    required double confidenceThreshold,
    int? topicId,
  });

  void dispose();
}

/// Shared helper to enrich on-device detections using the cached OfflineBundle
/// first (100% offline-capable for SCAN-08 / NFR04), falling back to live API.
Future<List<DetectionResult>> _resolveOnDeviceDetections({
  required List<DetectionResult> raw,
  required String modelId,
  required EnglishVisionRepository repository,
  required TokenStorage storage,
  int? topicId,
}) async {
  if (raw.isEmpty) return raw;

  // 1. Try cached OfflineBundle first so offline scanning works with zero network
  final bundle = await storage.getOfflineBundle();
  if (bundle != null && bundle.labelMappings.isNotEmpty) {
    return raw.map((d) {
      final vocab = bundle.resolveLabel(d.label);
      if (vocab == null) {
        return d.copyWith(
          modelId: modelId,
          supported: false,
          inSelectedTopic: topicId == null,
          statusMessage:
              'Vật thể "${d.label}" hiện chưa có bài học tiếng Anh lớp 6.',
        );
      }
      final inTopic = topicId == null || vocab.topicId == topicId;
      return d.copyWith(
        modelId: modelId,
        supported: true,
        inSelectedTopic: inTopic,
        statusMessage: inTopic
            ? null
            : '"${vocab.word}" thuộc chủ đề ${vocab.topicNameVi}, không nằm trong chủ đề đang lọc.',
        vocabulary: vocab,
      );
    }).toList();
  }

  // 2. Fall back to live /vocabulary/resolve when online
  try {
    final labels = raw.map((d) => d.label.toLowerCase()).toSet().toList();
    final resolved = await repository.resolveLabels(
      modelId: modelId,
      labels: labels,
      topicId: topicId,
    );
    return raw.map((d) {
      final item = resolved[d.label.toLowerCase()];
      if (item == null) {
        return d.copyWith(
          modelId: modelId,
          supported: false,
          statusMessage:
              'Vật thể "${d.label}" hiện chưa có bài học tiếng Anh lớp 6.',
        );
      }
      final vocabJson = item['vocabulary'];
      return d.copyWith(
        modelId: modelId,
        supported: (item['supported'] as bool?) ?? false,
        inSelectedTopic: (item['in_selected_topic'] as bool?) ?? true,
        statusMessage: item['message'] as String?,
        vocabulary: vocabJson is Map<String, dynamic>
            ? VocabularyItem.fromJson(vocabJson)
            : null,
      );
    }).toList();
  } catch (_) {
    return raw
        .map(
          (d) => d.copyWith(
            modelId: modelId,
            supported: false,
            statusMessage:
                'Chưa tải gói ngoại tuyến. Vào tab Tiến độ → Đồng bộ để quét không cần mạng.',
          ),
        )
        .toList();
  }
}

/// Primary V3.0 Engine: sends compressed JPEG frame/photo to FastAPI Ultralytics YOLO.
class RemoteYoloEngine implements DetectionEngine {
  final EnglishVisionRepository repository;

  RemoteYoloEngine({required this.repository});

  @override
  String get modelId => 'yolo11n-coco';

  @override
  String get displayName => 'YOLO11 (Server AI)';

  @override
  DetectionEngineKind get kind => DetectionEngineKind.yoloServer;

  @override
  Future<void> initialize() async {
    // Background flush any queued offline scans when online (NFR04)
    repository.syncPendingOfflineScans();
  }

  @override
  Future<ScanDetectionResponse> detectImageBytes(
    Uint8List imageBytes, {
    required double confidenceThreshold,
    int? topicId,
  }) async {
    Uint8List uploadBytes = imageBytes;
    try {
      final decoded = img.decodeImage(imageBytes);
      if (decoded != null) {
        final oriented = img.bakeOrientation(decoded);
        final maxSide =
            oriented.width > oriented.height ? oriented.width : oriented.height;
        if (maxSide > 1024) {
          final resized = oriented.width >= oriented.height
              ? img.copyResize(oriented, width: 1024)
              : img.copyResize(oriented, height: 1024);
          uploadBytes = Uint8List.fromList(img.encodeJpg(resized, quality: 82));
        } else {
          uploadBytes = Uint8List.fromList(img.encodeJpg(oriented, quality: 85));
        }
      }
    } catch (_) {
      // Backend validates raw bytes
    }

    return repository.detectImageBytes(
      uploadBytes,
      confidenceThreshold: confidenceThreshold,
      topicId: topicId,
    );
  }

  @override
  Future<ScanDetectionResponse> detectCameraFrame(
    CameraImage cameraImage, {
    required int rotation,
    required double confidenceThreshold,
    int? topicId,
  }) async {
    final rgb = ImageUtils.convertYUV420ToRGB(cameraImage);
    final rotated = ImageUtils.rotateImage(rgb, rotation);
    final maxSide =
        rotated.width > rotated.height ? rotated.width : rotated.height;
    final prepared = maxSide > 640
        ? (rotated.width >= rotated.height
              ? img.copyResize(rotated, width: 640)
              : img.copyResize(rotated, height: 640))
        : rotated;

    final jpegBytes = Uint8List.fromList(img.encodeJpg(prepared, quality: 78));
    return repository.detectImageBytes(
      jpegBytes,
      confidenceThreshold: confidenceThreshold,
      topicId: topicId,
      filename: 'sampled_frame.jpg',
    );
  }

  @override
  void dispose() {}
}

/// SCAN-08 (P2 Hybrid): On-Device YOLO TFLite Engine with dedicated letterbox +
/// single-tensor decoder + IoU NMS parser isolated from EfficientDet (AT-08).
class LocalYoloEngine implements DetectionEngine {
  static const String assetModelPath = 'assets/models/yolo11n_float16.tflite';

  final EnglishVisionRepository repository;
  final TokenStorage storage;

  Interpreter? _interpreter;
  int _inputSize = 640;
  List<int> _outputShape = const [1, 84, 8400];

  LocalYoloEngine({required this.repository, required this.storage});

  @override
  String get modelId => 'yolo11n-tflite-offline';

  @override
  String get displayName => 'YOLO11 (On-Device Offline — SCAN-08)';

  @override
  DetectionEngineKind get kind => DetectionEngineKind.yoloLocalOffline;

  @override
  Future<void> initialize() async {
    if (_interpreter != null) return;
    try {
      final options = InterpreterOptions()..threads = 2;
      final interpreter = await Interpreter.fromAsset(
        assetModelPath,
        options: options,
      );
      final inputs = interpreter.getInputTensors();
      final outputs = interpreter.getOutputTensors();
      YoloTfliteParser.validateYoloShapes(
        inputShape: inputs.first.shape,
        outputShape: outputs.first.shape,
        outputTensorCount: outputs.length,
      );
      _inputSize = inputs.first.shape[1];
      _outputShape = outputs.first.shape;
      _interpreter = interpreter;
    } catch (e) {
      _interpreter?.close();
      _interpreter = null;
      throw StateError(
        'Chưa có tệp model $assetModelPath để chạy YOLO ngoại tuyến. '
        'Hãy chạy script backend/scripts/export_yolo_tflite.py hoặc chuyển sang YOLO11 (Server AI) / EfficientDet Baseline. ($e)',
      );
    }
  }

  Future<ScanDetectionResponse> _runOnImage(
    img.Image oriented, {
    required double confidenceThreshold,
    int? topicId,
  }) async {
    await initialize();
    final interpreter = _interpreter!;
    final sw = Stopwatch()..start();

    final letterbox = YoloTfliteParser.letterboxAndNormalize(
      oriented,
      targetSize: _inputSize,
    );

    final dim1 = _outputShape[1];
    final dim2 = _outputShape[2];
    final outputBuffer = List.generate(
      1,
      (_) => List.generate(dim1, (_) => List<double>.filled(dim2, 0.0)),
    );

    final reshapedInput = letterbox.inputTensor.reshape([
      1,
      _inputSize,
      _inputSize,
      3,
    ]);
    interpreter.run(reshapedInput, outputBuffer);

    final raw = YoloTfliteParser.decodeOutput(
      rawMatrix: outputBuffer[0],
      letterbox: letterbox,
      modelId: modelId,
      confidenceThreshold: confidenceThreshold,
    );
    sw.stop();

    final enriched = await _resolveOnDeviceDetections(
      raw: raw,
      modelId: modelId,
      repository: repository,
      storage: storage,
      topicId: topicId,
    );

    return ScanDetectionResponse(
      modelId: modelId,
      imageWidth: oriented.width,
      imageHeight: oriented.height,
      latencyMs: sw.elapsedMilliseconds.toDouble(),
      detections: enriched,
    );
  }

  @override
  Future<ScanDetectionResponse> detectImageBytes(
    Uint8List imageBytes, {
    required double confidenceThreshold,
    int? topicId,
  }) async {
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw StateError('Không thể giải mã hình ảnh.');
    }
    return _runOnImage(
      img.bakeOrientation(decoded),
      confidenceThreshold: confidenceThreshold,
      topicId: topicId,
    );
  }

  @override
  Future<ScanDetectionResponse> detectCameraFrame(
    CameraImage cameraImage, {
    required int rotation,
    required double confidenceThreshold,
    int? topicId,
  }) async {
    final rgb = ImageUtils.convertYUV420ToRGB(cameraImage);
    final rotated = ImageUtils.rotateImage(rgb, rotation);
    return _runOnImage(
      rotated,
      confidenceThreshold: confidenceThreshold,
      topicId: topicId,
    );
  }

  @override
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}

/// Legacy On-Device Baseline Adapter (EfficientDet Lite0) for SCAN-09 comparison & offline demo.
class EfficientDetEngine implements DetectionEngine {
  final ObjectDetectionService _service = ObjectDetectionService();
  final EnglishVisionRepository repository;
  final TokenStorage storage;

  EfficientDetEngine({required this.repository, required this.storage});

  @override
  String get modelId => 'efficientdet-lite0-legacy';

  @override
  String get displayName => 'EfficientDet (On-Device Baseline)';

  @override
  DetectionEngineKind get kind => DetectionEngineKind.efficientDetLocal;

  @override
  Future<void> initialize() async {
    if (!_service.isInitialized) {
      await _service.initialize();
    }
  }

  @override
  Future<ScanDetectionResponse> detectImageBytes(
    Uint8List imageBytes, {
    required double confidenceThreshold,
    int? topicId,
  }) async {
    await initialize();
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw StateError('Không thể giải mã hình ảnh.');
    }
    final oriented = img.bakeOrientation(decoded);
    final raw = _service.detectObjects(
      oriented,
      confidenceThreshold: confidenceThreshold,
    );
    final enriched = await _resolveOnDeviceDetections(
      raw: raw,
      modelId: modelId,
      repository: repository,
      storage: storage,
      topicId: topicId,
    );
    return ScanDetectionResponse(
      modelId: modelId,
      imageWidth: oriented.width,
      imageHeight: oriented.height,
      latencyMs: _service.lastProcessingTime.toDouble(),
      detections: enriched,
    );
  }

  @override
  Future<ScanDetectionResponse> detectCameraFrame(
    CameraImage cameraImage, {
    required int rotation,
    required double confidenceThreshold,
    int? topicId,
  }) async {
    await initialize();
    final rgb = ImageUtils.convertYUV420ToRGB(cameraImage);
    final rotated = ImageUtils.rotateImage(rgb, rotation);
    final raw = _service.detectObjects(
      rotated,
      confidenceThreshold: confidenceThreshold,
    );
    final enriched = await _resolveOnDeviceDetections(
      raw: raw,
      modelId: modelId,
      repository: repository,
      storage: storage,
      topicId: topicId,
    );
    return ScanDetectionResponse(
      modelId: modelId,
      imageWidth: rotated.width,
      imageHeight: rotated.height,
      latencyMs: _service.lastProcessingTime.toDouble(),
      detections: enriched,
    );
  }

  @override
  void dispose() {
    _service.dispose();
  }
}
