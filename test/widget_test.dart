import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:object_detection_app/models/app_models.dart';
import 'package:object_detection_app/models/detection_result.dart';
import 'package:object_detection_app/providers/app_providers.dart';
import 'package:object_detection_app/screens/auth/auth_screen.dart';
import 'package:object_detection_app/screens/detection_screen.dart';
import 'package:object_detection_app/screens/scan/scan_screen.dart';
import 'package:object_detection_app/widgets/vocabulary_bottom_sheet.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('AuthScreen displays English Vision 6 login and privacy info', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: AuthScreen())),
    );
    await tester.pump();

    expect(find.text('English Vision 6'), findsOneWidget);
    expect(find.text('Đăng nhập'), findsWidgets);
    expect(find.text('Đăng ký mới'), findsOneWidget);
    expect(find.textContaining('An toàn cho học sinh'), findsOneWidget);
  });

  testWidgets('ScanScreen displays V3.0 multi-mode chips and camera fallback', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          topicsProvider.overrideWith(
            (_) async => (topics: <TopicModel>[], fromCache: false),
          ),
        ],
        child: const MaterialApp(home: ScanScreen(autoInitialize: false)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Quét vật thể học tiếng Anh'), findsOneWidget);
    expect(find.text('Quét trực tiếp'), findsOneWidget);
    expect(find.text('Chụp ảnh nét'), findsOneWidget);
    expect(find.text('Camera chưa sẵn sàng'), findsOneWidget);
  });

  testWidgets('VocabularyBottomSheet renders mapped Grade 6 word cleanly', (
    WidgetTester tester,
  ) async {
    const det = DetectionResult(
      classId: 39,
      label: 'bottle',
      confidence: 0.95,
      boundingBox: Rect.fromLTRB(0.1, 0.1, 0.5, 0.8),
      modelId: 'yolo11n-coco',
      supported: true,
      vocabulary: VocabularyItem(
        id: 25,
        topicId: 3,
        topicNameEn: 'Food & Drinks',
        topicNameVi: 'Đồ ăn & Thức uống',
        word: 'Bottle',
        ipa: '/ˈbɒt.əl/',
        partOfSpeech: 'noun',
        meaningVi: 'Cái chai',
        exampleEn: 'This is my water bottle.',
        exampleVi: 'Đây là chai nước của tôi.',
        isScannable: true,
      ),
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: VocabularyBottomSheet(
              detection: det,
              scanMode: 'SCAN-01',
              logScanOnOpen: false,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Bottle'), findsOneWidget);
    expect(find.text('/ˈbɒt.əl/'), findsOneWidget);
    expect(find.text('Cái chai'), findsOneWidget);
    expect(find.text('This is my water bottle.'), findsOneWidget);
  });

  testWidgets(
    'VocabularyBottomSheet handles unmapped label without fabricating meaning',
    (WidgetTester tester) async {
      const det = DetectionResult(
        classId: 40,
        label: 'wine glass',
        confidence: 0.62,
        boundingBox: Rect.fromLTRB(0.2, 0.2, 0.5, 0.6),
        modelId: 'yolo11n-coco',
        supported: false,
        statusMessage:
            'Vật thể "wine glass" hiện chưa có bài học tiếng Anh lớp 6.',
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: VocabularyBottomSheet(
                detection: det,
                scanMode: 'SCAN-01',
                logScanOnOpen: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('wine glass'), findsOneWidget);
      expect(find.textContaining('chưa có bài học'), findsOneWidget);
    },
  );

  testWidgets(
    'Legacy DetectionScreen still mounts cleanly for baseline reference',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: DetectionScreen(autoInitialize: false)),
      );

      expect(find.text('Quét vật thể'), findsOneWidget);
      expect(find.text('Camera chưa sẵn sàng'), findsWidgets);
    },
  );
}
