import 'package:material_ui/material_ui.dart';

import 'services/object_detection_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final service = ObjectDetectionService();

  String message;
  bool success = false;

  try {
    await service.initialize();

    success = true;

    message =
        'Tải mô hình AI thành công!\n\n'
        'Số lượng nhãn: ${service.labels.length}\n\n'
        'Hãy kiểm tra thông tin tensor trong Terminal.';
  } catch (error) {
    message = 'Không thể tải mô hình AI:\n\n$error';
  } finally {
    service.dispose();
  }

  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: Scaffold(
        appBar: AppBar(title: const Text('AI Model Check')),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  success ? Icons.check_circle_outline : Icons.error_outline,
                  size: 80,
                  color: success ? Colors.green : Colors.red,
                ),
                const SizedBox(height: 24),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
