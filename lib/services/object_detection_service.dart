import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/detection_result.dart';
import '../utils/image_utils.dart';

class ObjectDetectionService {
  // Duong dan tai nguyen AI.
  static const String modelPath =
      'assets/models/efficientdet_lite0_detection.tflite';

  static const String labelsPath = 'assets/models/labels_detection.txt';

  // Thong so mo hinh.
  static const int inputWidth = 320;
  static const int inputHeight = 320;
  static const int inputChannels = 3;

  static const int maxModelDetections = 25;
  static const int maxDisplayDetections = 10;

  static const double defaultConfidenceThreshold = 0.5;

  // Thu tu output du kien, can kiem chung bang anh that.
  static const int boxesIndex = 0;
  static const int classesIndex = 1;
  static const int scoresIndex = 2;
  static const int countIndex = 3;

  Interpreter? _interpreter;

  List<String> _labels = [];

  bool _isProcessing = false;

  int _lastInferenceTime = 0;
  int _lastProcessingTime = 0;

  bool get isInitialized => _interpreter != null;

  bool get isProcessing => _isProcessing;

  List<String> get labels => List.unmodifiable(_labels);

  int get lastInferenceTime => _lastInferenceTime;

  int get lastProcessingTime => _lastProcessingTime;

  // Khoi tao mo hinh AI.
  Future<void> initialize() async {
    if (isInitialized) return;

    Interpreter? interpreter;

    try {
      final labelsData = await rootBundle.loadString(labelsPath);

      final labels = labelsData
          .split(RegExp(r'\r?\n'))
          .map((label) => label.trim())
          .toList();

      if (labels.isNotEmpty && labels.last.isEmpty) {
        labels.removeLast();
      }

      if (labels.length != 90) {
        throw StateError('Expected 90 labels, got ${labels.length}.');
      }

      final options = InterpreterOptions()..threads = 2;

      interpreter = await Interpreter.fromAsset(modelPath, options: options);

      _validateModel(interpreter);

      _interpreter = interpreter;
      _labels = labels;

      debugPrint('========== AI MODEL ==========');
      debugPrint('Model loaded successfully');
      debugPrint('Labels count: ${_labels.length}');

      printTensorInformation();

      debugPrint('==============================');
    } catch (error) {
      interpreter?.close();

      _interpreter = null;
      _labels = [];

      debugPrint('Model initialization failed: $error');

      rethrow;
    }
  }

  // Kiem tra cau truc mo hinh.
  void _validateModel(Interpreter interpreter) {
    final inputs = interpreter.getInputTensors();
    final outputs = interpreter.getOutputTensors();

    if (inputs.length != 1) {
      throw StateError('The model must have exactly one input.');
    }

    if (!listEquals(inputs[0].shape, [
          1,
          inputHeight,
          inputWidth,
          inputChannels,
        ]) ||
        inputs[0].type != TensorType.uint8) {
      throw StateError('Unexpected input tensor format.');
    }

    if (outputs.length != 4) {
      throw StateError('The model must have four outputs.');
    }

    final expectedShapes = [
      [1, maxModelDetections, 4],
      [1, maxModelDetections],
      [1, maxModelDetections],
      [1],
    ];

    for (int i = 0; i < outputs.length; i++) {
      if (!listEquals(outputs[i].shape, expectedShapes[i]) ||
          outputs[i].type != TensorType.float32) {
        throw StateError('Unexpected output tensor at index $i.');
      }
    }
  }

  // Chuyen anh RGB thanh du lieu uint8.
  Uint8List _imageToInputTensor(img.Image image) {
    if (image.width != inputWidth || image.height != inputHeight) {
      throw ArgumentError('Invalid input image dimensions.');
    }

    final bytes = Uint8List(inputWidth * inputHeight * inputChannels);

    int index = 0;

    for (int y = 0; y < inputHeight; y++) {
      for (int x = 0; x < inputWidth; x++) {
        final pixel = image.getPixel(x, y);

        bytes[index++] = pixel.r.toInt().clamp(0, 255).toInt();

        bytes[index++] = pixel.g.toInt().clamp(0, 255).toInt();

        bytes[index++] = pixel.b.toInt().clamp(0, 255).toInt();
      }
    }

    return bytes;
  }

  // Nhan dien tu anh RGB thong thuong.
  List<DetectionResult> detectObjects(
    img.Image image, {
    double confidenceThreshold = defaultConfidenceThreshold,
    bool debugOutput = false,
  }) {
    final interpreter = _interpreter;

    if (interpreter == null) {
      throw StateError('ObjectDetectionService is not initialized.');
    }

    if (!confidenceThreshold.isFinite ||
        confidenceThreshold < 0 ||
        confidenceThreshold > 1) {
      throw ArgumentError('Confidence threshold must be between 0 and 1.');
    }

    if (_isProcessing) {
      return [];
    }

    _isProcessing = true;

    final totalStopwatch = Stopwatch()..start();

    try {
      final resizedImage = ImageUtils.resizeImage(
        image,
        width: inputWidth,
        height: inputHeight,
      );

      final input = _imageToInputTensor(resizedImage);

      // Khoi tao bon tensor dau ra.
      final boxes = List.generate(
        1,
        (_) => List.generate(
          maxModelDetections,
          (_) => List<double>.filled(4, 0.0),
        ),
      );

      final classes = List.generate(
        1,
        (_) => List<double>.filled(maxModelDetections, 0.0),
      );

      final scores = List.generate(
        1,
        (_) => List<double>.filled(maxModelDetections, 0.0),
      );

      final count = List<double>.filled(1, 0.0);

      final outputs = <int, Object>{
        boxesIndex: boxes,
        classesIndex: classes,
        scoresIndex: scores,
        countIndex: count,
      };

      // Thuc thi mo hinh AI.
      final inferenceStopwatch = Stopwatch()..start();

      interpreter.runForMultipleInputs([input], outputs);

      inferenceStopwatch.stop();

      _lastInferenceTime = inferenceStopwatch.elapsedMilliseconds;

      if (debugOutput) {
        debugPrint('========== AI INFERENCE ==========');
        debugPrint('Raw count: $count');

        debugPrint('Raw output 1: ${classes[0].take(10).toList()}');

        debugPrint('Raw output 2: ${scores[0].take(10).toList()}');

        debugPrint('Raw boxes: ${boxes[0].take(3).toList()}');
      }

      if (!count[0].isFinite) {
        throw StateError('Invalid detection count.');
      }

      final detectionCount = count[0]
          .round()
          .clamp(0, maxModelDetections)
          .toInt();

      final results = <DetectionResult>[];

      for (int i = 0; i < detectionCount; i++) {
        final confidence = scores[0][i];
        final rawClassId = classes[0][i];

        if (!confidence.isFinite ||
            confidence < confidenceThreshold ||
            confidence > 1) {
          continue;
        }

        if (!rawClassId.isFinite ||
            (rawClassId - rawClassId.round()).abs() > 0.001) {
          continue;
        }

        final classId = rawClassId.round();

        if (classId < 0 || classId >= _labels.length) {
          continue;
        }

        final label = _labels[classId];

        // Bo qua cac vi tri nhan khong su dung.
        if (label.isEmpty || label == '???' || label.toLowerCase() == 'n/a') {
          continue;
        }

        final box = boxes[0][i];

        if (box.any((value) => !value.isFinite)) {
          continue;
        }

        // Dinh dang: ymin, xmin, ymax, xmax.
        final top = box[0].clamp(0.0, 1.0).toDouble();

        final left = box[1].clamp(0.0, 1.0).toDouble();

        final bottom = box[2].clamp(0.0, 1.0).toDouble();

        final right = box[3].clamp(0.0, 1.0).toDouble();

        if (right <= left || bottom <= top) {
          continue;
        }

        results.add(
          DetectionResult(
            classId: classId,
            label: label,
            confidence: confidence,
            boundingBox: Rect.fromLTRB(left, top, right, bottom),
          ),
        );
      }

      // Sap xep theo do tin cay giam dan.
      results.sort((a, b) => b.confidence.compareTo(a.confidence));

      final finalResults = results.take(maxDisplayDetections).toList();

      if (debugOutput) {
        debugPrint('Detected objects: ${finalResults.length}');

        for (final result in finalResults) {
          debugPrint(result.toString());
        }

        debugPrint('Inference time: $_lastInferenceTime ms');

        debugPrint('==================================');
      }

      return finalResults;
    } finally {
      totalStopwatch.stop();

      _lastProcessingTime = totalStopwatch.elapsedMilliseconds;

      _isProcessing = false;
    }
  }

  // Nhan dien truc tiep tu du lieu camera.
  List<DetectionResult> detectCameraImage(
    CameraImage cameraImage, {
    required int rotation,
    double confidenceThreshold = defaultConfidenceThreshold,
    bool debugOutput = false,
  }) {
    final rgbImage = ImageUtils.convertYUV420ToRGB(cameraImage);

    final rotatedImage = ImageUtils.rotateImage(rgbImage, rotation);

    return detectObjects(
      rotatedImage,
      confidenceThreshold: confidenceThreshold,
      debugOutput: debugOutput,
    );
  }

  // In thong tin tensor.
  void printTensorInformation() {
    final interpreter = _interpreter;

    if (interpreter == null) return;

    final inputs = interpreter.getInputTensors();
    final outputs = interpreter.getOutputTensors();

    debugPrint('INPUT TENSORS: ${inputs.length}');

    for (int i = 0; i < inputs.length; i++) {
      final tensor = inputs[i];

      debugPrint('Input [$i]');
      debugPrint('  Name: ${tensor.name}');
      debugPrint('  Shape: ${tensor.shape}');
      debugPrint('  Type: ${tensor.type}');
      debugPrint('  Scale: ${tensor.params.scale}');
      debugPrint('  ZeroPoint: ${tensor.params.zeroPoint}');
    }

    debugPrint('OUTPUT TENSORS: ${outputs.length}');

    for (int i = 0; i < outputs.length; i++) {
      final tensor = outputs[i];

      debugPrint('Output [$i]');
      debugPrint('  Name: ${tensor.name}');
      debugPrint('  Shape: ${tensor.shape}');
      debugPrint('  Type: ${tensor.type}');
      debugPrint('  Scale: ${tensor.params.scale}');
      debugPrint('  ZeroPoint: ${tensor.params.zeroPoint}');
    }
  }

  // Giai phong tai nguyen AI.
  void dispose() {
    _interpreter?.close();

    _interpreter = null;
    _labels = [];
    _isProcessing = false;
    _lastInferenceTime = 0;
    _lastProcessingTime = 0;
  }
}
