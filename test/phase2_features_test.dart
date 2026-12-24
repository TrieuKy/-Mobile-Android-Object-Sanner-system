import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:object_detection_app/core/storage/token_storage.dart';
import 'package:object_detection_app/models/app_models.dart';
import 'package:object_detection_app/models/detection_result.dart';
import 'package:object_detection_app/providers/app_providers.dart';
import 'package:object_detection_app/screens/admin/admin_dashboard_screen.dart';
import 'package:object_detection_app/screens/games/games_hub_screen.dart';
import 'package:object_detection_app/screens/learn/speaking_practice_screen.dart';
import 'package:object_detection_app/screens/scan/group_study_screen.dart';
import 'package:object_detection_app/services/detection/yolo_tflite_parser.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SCAN-08 YoloTfliteParser tests (AT-08 isolation)', () {
    test('Rejects 4-tensor EfficientDet format to prevent parser confusion', () {
      expect(
        () => YoloTfliteParser.validateYoloShapes(
          inputShape: const [1, 320, 320, 3],
          outputShape: const [1, 25, 4],
          outputTensorCount: 4,
        ),
        throwsStateError,
      );

      expect(
        () => YoloTfliteParser.validateYoloShapes(
          inputShape: const [1, 640, 640, 3],
          outputShape: const [1, 84, 8400],
          outputTensorCount: 1,
        ),
        returnsNormally,
      );
    });

    test('Letterbox preserves aspect ratio and normalizes float32 [0..1]', () {
      final src = img.Image(width: 1280, height: 640);
      img.fill(src, color: img.ColorRgb8(255, 0, 128));

      final lb = YoloTfliteParser.letterboxAndNormalize(src, targetSize: 640);
      expect(lb.scale, closeTo(0.5, 0.001));
      expect(lb.padX, closeTo(0.0, 0.5));
      expect(lb.padY, closeTo(160.0, 0.5));

      // Top padding pixel should be 114/255
      expect(lb.inputTensor[0], closeTo(114.0 / 255.0, 0.01));
      // Center pixel (y=320, x=320) should be source color (1.0, 0.0, 128/255)
      final centerIdx = (320 * 640 + 320) * 3;
      expect(lb.inputTensor[centerIdx], closeTo(1.0, 0.01));
      expect(lb.inputTensor[centerIdx + 1], closeTo(0.0, 0.01));
      expect(lb.inputTensor[centerIdx + 2], closeTo(128.0 / 255.0, 0.01));
    });

    test('Decodes [84, N] YOLO matrix, inverse-letterboxes, and applies IoU NMS', () {
      final src = img.Image(width: 640, height: 640);
      final lb = YoloTfliteParser.letterboxAndNormalize(src, targetSize: 640);

      // Build synthetic [84, 3] matrix: 2 overlapping bottles (class 39) + 1 book (class 73)
      final matrix = List.generate(84, (_) => List<double>.filled(3, 0.0));
      // Anchor 0: bottle high conf centered at (320, 320) size 200x200
      matrix[0][0] = 320;
      matrix[1][0] = 320;
      matrix[2][0] = 200;
      matrix[3][0] = 200;
      matrix[4 + 39][0] = 0.92;

      // Anchor 1: overlapping duplicate bottle lower conf (should be suppressed by NMS)
      matrix[0][1] = 325;
      matrix[1][1] = 325;
      matrix[2][1] = 200;
      matrix[3][1] = 200;
      matrix[4 + 39][1] = 0.78;

      // Anchor 2: book at (100, 100) size 120x120
      matrix[0][2] = 100;
      matrix[1][2] = 100;
      matrix[2][2] = 120;
      matrix[3][2] = 120;
      matrix[4 + 73][2] = 0.85;

      final dets = YoloTfliteParser.decodeOutput(
        rawMatrix: matrix,
        letterbox: lb,
        confidenceThreshold: 0.45,
        iouThreshold: 0.50,
      );

      expect(dets.length, 2);
      expect(dets[0].label, 'bottle');
      expect(dets[0].confidence, closeTo(0.92, 0.001));
      expect(dets[1].label, 'book');
    });
  });

  group('Offline Bundle & Pending Sync Queue (NFR04 / SCAN-08)', () {
    test('Persists OfflineBundle label mappings and queued offline scans', () async {
      final storage = TokenStorage();
      final vocab = const VocabularyItem(
        id: 25,
        topicId: 3,
        topicNameEn: 'Food & Drinks',
        topicNameVi: 'Đồ ăn & Thức uống',
        word: 'Bottle',
        ipa: '/ˈbɒt.əl/',
        partOfSpeech: 'noun',
        meaningVi: 'Cái chai',
        exampleEn: 'This is a bottle.',
        exampleVi: 'Đây là cái chai.',
        imageUri: 'emoji:🍾',
        isScannable: true,
      );
      await storage.saveOfflineBundle(
        OfflineBundleModel(
          version: '3.0.0',
          modelId: 'yolo11n-coco',
          topics: const [],
          vocabularies: [vocab],
          labelMappings: const {'bottle': 25},
        ),
      );
      final loaded = await storage.getOfflineBundle();
      expect(loaded?.resolveLabel('bottle')?.word, 'Bottle');
      expect(loaded?.resolveLabel('bottle')?.visualEmoji, '🍾');

      await storage.enqueuePendingScans([
        PendingOfflineScan(
          modelId: 'yolo11n-tflite-offline',
          scanMode: 'SCAN-08',
          vocabularyId: 25,
          rawLabel: 'bottle',
          confidence: 0.89,
          createdAt: DateTime(2026, 12, 23),
        ),
      ]);
      final queued = await storage.getPendingScans();
      expect(queued.length, 1);
      expect(queued.first.rawLabel, 'bottle');

      await storage.clearPendingScans();
      expect((await storage.getPendingScans()).isEmpty, isTrue);
    });
  });

  group('Phase 2 Widget tests (FR10, FR12, SCAN-07, FR16)', () {
    const sampleBook = VocabularyItem(
      id: 1,
      topicId: 1,
      topicNameEn: 'My School',
      topicNameVi: 'Trường học',
      word: 'Book',
      ipa: '/bʊk/',
      partOfSpeech: 'noun',
      meaningVi: 'Quyển sách',
      exampleEn: 'This is my English book.',
      exampleVi: 'Đây là quyển sách tiếng Anh.',
      imageUri: 'emoji:📖',
      isScannable: true,
    );
    const sampleChair = VocabularyItem(
      id: 13,
      topicId: 2,
      topicNameEn: 'My House',
      topicNameVi: 'Ngôi nhà',
      word: 'Chair',
      ipa: '/tʃer/',
      partOfSpeech: 'noun',
      meaningVi: 'Cái ghế tựa',
      exampleEn: 'Please sit on this chair.',
      exampleVi: 'Mời ngồi lên ghế.',
      imageUri: 'emoji:🪑',
      isScannable: true,
    );

    testWidgets('SpeakingPracticeScreen displays target word and no-fake-score note', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SpeakingPracticeScreen(
              vocabulary: sampleBook,
              autoInitSpeech: false,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Luyện nói tiếng Anh (STT)'), findsOneWidget);
      expect(find.text('Book'), findsOneWidget);
      expect(find.textContaining('không chấm điểm phần trăm phát âm'), findsOneWidget);
    });

    testWidgets('MatchingGameScreen renders pairs and matches cleanly', (
      tester,
    ) async {
      const topic = TopicModel(
        id: 1,
        slug: 'my-school',
        nameEn: 'My School',
        nameVi: 'Trường học',
        description: '',
        iconName: 'school',
        sortOrder: 1,
        vocabularyCount: 2,
        scannableCount: 2,
        learnedCount: 0,
      );

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: MatchingGameScreen(
              topic: topic,
              vocabularies: [sampleBook, sampleChair],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('📖 Book'), findsOneWidget);
      expect(find.text('Quyển sách'), findsOneWidget);
    });

    testWidgets('GroupStudyScreen deduplicates repeated labels in same frame (SCAN-07)', (
      tester,
    ) async {
      final dets = [
        const DetectionResult(
          classId: 73,
          label: 'book',
          confidence: 0.91,
          boundingBox: Rect.fromLTRB(0.1, 0.1, 0.4, 0.4),
          supported: true,
          vocabulary: sampleBook,
        ),
        const DetectionResult(
          classId: 73,
          label: 'book',
          confidence: 0.87,
          boundingBox: Rect.fromLTRB(0.5, 0.1, 0.8, 0.4),
          supported: true,
          vocabulary: sampleBook,
        ),
        const DetectionResult(
          classId: 56,
          label: 'chair',
          confidence: 0.82,
          boundingBox: Rect.fromLTRB(0.2, 0.5, 0.7, 0.9),
          supported: true,
          vocabulary: sampleChair,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            pendingOfflineScansCountProvider.overrideWith((_) async => 0),
          ],
          child: MaterialApp(
            home: GroupStudyScreen(
              detections: dets,
              modelId: 'yolo11n-coco',
              logScanOnOpen: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Bộ từ vừa quét (2 từ)'), findsOneWidget);
      expect(find.text('×2 trong ảnh'), findsOneWidget);
    });

    testWidgets('AdminDashboardScreen renders 3 teacher tabs cleanly (FR16)', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            topicsProvider.overrideWith(
              (_) async => (topics: <TopicModel>[], fromCache: false),
            ),
            adminStatsProvider.overrideWith(
              (_) async => const AdminStatsModel(
                totalStudents: 5,
                totalVocabularies: 68,
                totalScans: 24,
                totalCompletedQuizzes: 9,
                verifiedLabelMappings: 42,
                topicStats: [],
                hardestWords: [],
              ),
            ),
            adminLabelsProvider.overrideWith((_) async => []),
          ],
          child: const MaterialApp(home: AdminDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Quản trị Giáo viên (FR16)'), findsOneWidget);
      expect(find.text('Thống kê'), findsOneWidget);
      expect(find.text('Học liệu'), findsOneWidget);
      expect(find.text('Nhãn YOLO'), findsOneWidget);
      expect(find.text('68'), findsOneWidget);
    });
  });
}
