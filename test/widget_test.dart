import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:object_detection_app/main.dart';
import 'package:object_detection_app/screens/detection_screen.dart';

void main() {
  testWidgets('Home screen displays application information', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ObjectDetectionApp());

    expect(find.text('Object Detection'), findsOneWidget);

    expect(find.text('Nhận diện vật thể'), findsOneWidget);

    expect(find.text('Con người'), findsOneWidget);

    expect(find.text('Động vật'), findsOneWidget);

    expect(find.text('Đồ vật'), findsOneWidget);

    expect(find.text('Bắt đầu quét'), findsOneWidget);
  });

  testWidgets('Detection screen displays initial information', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: DetectionScreen(autoInitialize: false)),
    );

    expect(find.text('Quét vật thể'), findsOneWidget);

    expect(find.text('0 vật thể'), findsOneWidget);

    expect(find.text('Chưa có kết quả nhận diện'), findsOneWidget);

    expect(find.text('Chưa khởi tạo camera'), findsOneWidget);
  });

  testWidgets('Detection screen displays camera placeholder', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: DetectionScreen(autoInitialize: false)),
    );

    expect(find.text('Camera chưa sẵn sàng'), findsWidgets);
  });
}
