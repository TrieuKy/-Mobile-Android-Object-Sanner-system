import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'models/detection_result.dart';
import 'services/object_detection_service.dart';
import 'widgets/bounding_box_painter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: const InferenceCheckScreen(),
    ),
  );
}

class InferenceCheckScreen extends StatefulWidget {
  const InferenceCheckScreen({super.key});

  @override
  State<InferenceCheckScreen> createState() => _InferenceCheckScreenState();
}

class _InferenceCheckScreenState extends State<InferenceCheckScreen> {
  final ObjectDetectionService _service = ObjectDetectionService();

  static const Map<String, String> _testImages = {
    'Con người': 'assets/images/test_person.jpg',
    'Động vật': 'assets/images/test_animal.jpg',
    'Đồ vật': 'assets/images/test_objects.jpg',
  };

  String _selectedImage = 'Con người';

  List<DetectionResult> _results = [];

  bool _isLoading = true;

  bool _disposeRequested = false;

  String? _errorMessage;

  double _confidenceThreshold = 0.5;

  double _imageAspectRatio = 1.0;

  Uint8List? _imageBytes;

  int _inferenceTime = 0;

  int _processingTime = 0;

  @override
  void initState() {
    super.initState();
    _initializeModel();
  }

  Future<void> _initializeModel() async {
    try {
      await _service.initialize();

      if (!mounted) return;

      setState(() {
        _isLoading = false;
      });

      await _runDetection();
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString();
        _isLoading = false;
      });
    } finally {
      if (_disposeRequested) {
        _service.dispose();
      }
    }
  }

  Future<void> _runDetection() async {
    if (_isLoading || !_service.isInitialized) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _results = [];
      _imageBytes = null;
      _inferenceTime = 0;
      _processingTime = 0;
    });

    try {
      final imagePath = _testImages[_selectedImage]!;

      final data = await rootBundle.load(imagePath);

      if (!mounted) return;

      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );

      final decodedImage = img.decodeImage(bytes);

      if (decodedImage == null) {
        throw StateError('Không thể giải mã ảnh kiểm thử.');
      }

      // Xu ly huong xoay EXIF cua anh JPG.
      final image = img.bakeOrientation(decodedImage);

      final displayBytes = img.encodePng(image);

      debugPrint('Test image: $imagePath');

      final results = _service.detectObjects(
        image,
        confidenceThreshold: _confidenceThreshold,
        debugOutput: true,
      );

      if (!mounted) return;

      setState(() {
        _imageBytes = displayBytes;
        _results = results;

        _imageAspectRatio = image.width / image.height;

        _inferenceTime = _service.lastInferenceTime;

        _processingTime = _service.lastProcessingTime;
      });
    } catch (error, stackTrace) {
      debugPrint('Inference failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      } else if (_disposeRequested) {
        _service.dispose();
      }
    }
  }

  Color _categoryColor(ObjectCategory category) {
    switch (category) {
      case ObjectCategory.person:
        return Colors.greenAccent;
      case ObjectCategory.animal:
        return Colors.orangeAccent;
      case ObjectCategory.object:
        return Colors.lightBlueAccent;
    }
  }

  Widget _buildImagePreview() {
    final bytes = _imageBytes;

    if (bytes == null) {
      return const SizedBox(
        height: 200,
        child: Center(child: Icon(Icons.image_outlined, size: 64)),
      );
    }

    return AspectRatio(
      aspectRatio: _imageAspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(bytes, fit: BoxFit.fill),
          CustomPaint(painter: BoundingBoxPainter(detections: _results)),
        ],
      ),
    );
  }

  Widget _buildResultList() {
    if (_results.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Chưa phát hiện vật thể nào.', textAlign: TextAlign.center),
      );
    }

    return Column(
      children: _results.map((result) {
        final color = _categoryColor(result.category);

        return Card(
          child: ListTile(
            leading: Icon(Icons.check_circle_outline, color: color),
            title: Text(result.label),
            subtitle: Text(
              '${result.categoryName} '
              '| ID: ${result.classId}',
            ),
            trailing: Text(
              result.confidenceText,
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
          ),
        );
      }).toList(),
    );
  }

  @override
  void dispose() {
    _disposeRequested = true;

    if (!_isLoading) {
      _service.dispose();
    }

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kiểm thử nhận diện AI')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Chọn ảnh kiểm thử',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 12),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _testImages.keys.map((name) {
                return ChoiceChip(
                  label: Text(name),
                  selected: _selectedImage == name,
                  onSelected: _isLoading
                      ? null
                      : (selected) {
                          if (!selected) return;

                          setState(() {
                            _selectedImage = name;
                          });

                          _runDetection();
                        },
                );
              }).toList(),
            ),

            const SizedBox(height: 16),

            Text(
              'Ngưỡng nhận diện: '
              '${(_confidenceThreshold * 100).round()}%',
            ),

            Slider(
              value: _confidenceThreshold,
              min: 0.1,
              max: 0.9,
              divisions: 8,
              onChanged: _isLoading
                  ? null
                  : (value) {
                      setState(() {
                        _confidenceThreshold = value;
                      });
                    },
            ),

            FilledButton.icon(
              onPressed: _isLoading || !_service.isInitialized
                  ? null
                  : _runDetection,
              icon: const Icon(Icons.search),
              label: const Text('Nhận diện vật thể'),
            ),

            const SizedBox(height: 16),

            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_errorMessage != null)
              Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.redAccent),
              )
            else ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _buildImagePreview(),
              ),

              const SizedBox(height: 16),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Số vật thể: ${_results.length}'),

                      const SizedBox(height: 8),

                      Text(
                        'Thời gian AI: '
                        '$_inferenceTime ms',
                      ),

                      const SizedBox(height: 8),

                      Text(
                        'Tổng xử lý AI: '
                        '$_processingTime ms',
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              const Text(
                'Kết quả nhận diện',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 8),

              _buildResultList(),
            ],
          ],
        ),
      ),
    );
  }
}
