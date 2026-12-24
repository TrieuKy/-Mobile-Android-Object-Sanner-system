import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/api/api_client.dart';
import '../core/storage/token_storage.dart';
import '../models/app_models.dart';
import '../models/detection_result.dart';

class EnglishVisionRepository {
  final ApiClient apiClient;
  final TokenStorage storage;

  EnglishVisionRepository({
    required this.apiClient,
    required this.storage,
  });

  // ===========================================================================
  // AUTH & USER
  // ===========================================================================
  Future<AuthSession> register({
    required String username,
    required String password,
  }) async {
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/auth/register',
        data: {'username': username.trim(), 'password': password},
        options: Options(extra: {'skipAuth': true}),
      );
      final session = AuthSession.fromJson(resp.data!);
      await storage.saveTokens(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      );
      return session;
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<AuthSession> login({
    required String username,
    required String password,
  }) async {
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'username': username.trim(), 'password': password},
        options: Options(extra: {'skipAuth': true}),
      );
      final session = AuthSession.fromJson(resp.data!);
      await storage.saveTokens(
        accessToken: session.accessToken,
        refreshToken: session.refreshToken,
      );
      return session;
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<void> logout() async {
    try {
      final refresh = await storage.getRefreshToken();
      if (refresh != null && refresh.isNotEmpty) {
        await apiClient.dio.post<void>(
          '/auth/logout',
          data: {'refresh_token': refresh},
        );
      }
    } catch (_) {
      // Clear local session even if server unreachable
    } finally {
      await storage.clearTokens();
    }
  }

  Future<UserProfile> getMe() async {
    try {
      final resp = await apiClient.dio.get<Map<String, dynamic>>('/users/me');
      return UserProfile.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<UserSettingsModel> updateSettings(UserSettingsModel settings) async {
    try {
      final resp = await apiClient.dio.patch<Map<String, dynamic>>(
        '/users/me/settings',
        data: settings.toJson(),
      );
      return UserSettingsModel.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<void> deleteMyAccount() async {
    try {
      await apiClient.dio.delete<void>('/users/me');
      await storage.clearTokens();
      await storage.clearCurriculumCache();
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  // ===========================================================================
  // AI DETECTION & VOCABULARY RESOLVE (V3.0)
  // ===========================================================================
  Future<ScanDetectionResponse> detectImageBytes(
    Uint8List jpegBytes, {
    double? confidenceThreshold,
    double? iouThreshold,
    int? topicId,
    String filename = 'frame.jpg',
  }) async {
    try {
      final map = <String, dynamic>{
        'image': MultipartFile.fromBytes(
          jpegBytes,
          filename: filename,
          contentType: DioMediaType('image', 'jpeg'),
        ),
      };
      if (confidenceThreshold != null) {
        map['confidence_threshold'] = confidenceThreshold.toStringAsFixed(2);
      }
      if (iouThreshold != null) {
        map['iou_threshold'] = iouThreshold.toStringAsFixed(2);
      }
      if (topicId != null) {
        map['topic_id'] = topicId.toString();
      }
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/detections/images',
        data: FormData.fromMap(map),
      );
      return ScanDetectionResponse.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<Map<String, Map<String, dynamic>>> resolveLabels({
    required String modelId,
    required List<String> labels,
    int? topicId,
  }) async {
    if (labels.isEmpty) return {};
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/vocabulary/resolve',
        data: {
          'model_id': modelId,
          'labels': labels,
          'topic_id': ?topicId,
        },
      );
      final items = (resp.data?['items'] as List<dynamic>?) ?? const [];
      final out = <String, Map<String, dynamic>>{};
      for (final raw in items) {
        final item = raw as Map<String, dynamic>;
        final key = (item['model_label'] as String).toLowerCase();
        out[key] = item;
      }
      return out;
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  // ===========================================================================
  // TOPICS & VOCABULARY (with Offline Cache fallback)
  // ===========================================================================
  Future<({List<TopicModel> topics, bool fromCache})> getTopics() async {
    try {
      final resp = await apiClient.dio.get<List<dynamic>>('/topics');
      final topics = (resp.data ?? const [])
          .map((e) => TopicModel.fromJson(e as Map<String, dynamic>))
          .toList();
      await storage.cacheTopics(topics);
      return (topics: topics, fromCache: false);
    } catch (e) {
      final cached = await storage.getCachedTopics();
      if (cached.isNotEmpty) {
        return (topics: cached, fromCache: true);
      }
      throw apiClient.mapError(e);
    }
  }

  Future<({List<VocabularyItem> vocabularies, bool fromCache})> getTopicLessons(
    int topicId, {
    bool scannableOnly = false,
  }) async {
    try {
      final resp = await apiClient.dio.get<List<dynamic>>(
        '/topics/$topicId/lessons',
        queryParameters: {'scannable_only': scannableOnly},
      );
      final vocabs = (resp.data ?? const [])
          .map((e) => VocabularyItem.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!scannableOnly) {
        await storage.cacheTopicVocabularies(topicId, vocabs);
      }
      return (vocabularies: vocabs, fromCache: false);
    } catch (e) {
      final cached = await storage.getCachedTopicVocabularies(topicId);
      if (cached.isNotEmpty) {
        final filtered = scannableOnly
            ? cached.where((v) => v.isScannable).toList()
            : cached;
        return (vocabularies: filtered, fromCache: true);
      }
      throw apiClient.mapError(e);
    }
  }

  Future<List<VocabularyItem>> searchVocabulary(String query) async {
    try {
      final resp = await apiClient.dio.get<List<dynamic>>(
        '/vocabulary',
        queryParameters: {'search': query},
      );
      return (resp.data ?? const [])
          .map((e) => VocabularyItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  // ===========================================================================
  // SCANS, PROGRESS, HISTORY & REVIEW
  // ===========================================================================
  Future<void> recordScan({
    required String modelId,
    required String scanMode,
    required List<DetectionResult> selectedDetections,
  }) async {
    if (selectedDetections.isEmpty) return;
    try {
      await apiClient.dio.post<dynamic>(
        '/scans',
        data: {
          'model_id': modelId,
          'scan_mode': scanMode,
          'items': selectedDetections
              .map(
                (d) => {
                  'model_id': modelId,
                  'scan_mode': scanMode,
                  'vocabulary_id': d.vocabulary?.id,
                  'raw_label': d.label,
                  'confidence': d.confidence,
                },
              )
              .toList(),
        },
      );
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<ProgressSummary> getProgress() async {
    try {
      final resp = await apiClient.dio.get<Map<String, dynamic>>('/progress');
      return ProgressSummary.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<ProgressItem> markWordProgress({
    required int vocabularyId,
    String status = 'learned',
  }) async {
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/progress',
        data: {'vocabulary_id': vocabularyId, 'status': status},
      );
      return ProgressItem.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<List<ScanHistoryItem>> getScanHistory({int limit = 30}) async {
    try {
      final resp = await apiClient.dio.get<List<dynamic>>(
        '/history',
        queryParameters: {'limit': limit},
      );
      return (resp.data ?? const [])
          .map((e) => ScanHistoryItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<List<ReviewQueueItem>> getReviewQueue({int limit = 15}) async {
    try {
      final resp = await apiClient.dio.get<List<dynamic>>(
        '/review',
        queryParameters: {'limit': limit},
      );
      return (resp.data ?? const [])
          .map((e) => ReviewQueueItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<ProgressItem> submitReview({
    required int vocabularyId,
    required bool isCorrect,
  }) async {
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/review',
        data: {'vocabulary_id': vocabularyId, 'is_correct': isCorrect},
      );
      return ProgressItem.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  // ===========================================================================
  // QUIZZES
  // ===========================================================================
  Future<QuizStartModel> startQuiz({
    required int topicId,
    int limit = 10,
    int? vocabularyId,
    String? questionType,
  }) async {
    try {
      final resp = await apiClient.dio.get<Map<String, dynamic>>(
        '/quizzes/$topicId',
        queryParameters: {
          'limit': limit,
          'vocabulary_id': ?vocabularyId,
          'question_type': ?questionType,
        },
      );
      return QuizStartModel.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<QuizSubmitResult> submitQuiz({
    required String attemptId,
    required int topicId,
    required Map<int, String> selectedAnswers,
  }) async {
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/quizzes/submit',
        data: {
          'attempt_id': attemptId,
          'topic_id': topicId,
          'answers': selectedAnswers.entries
              .map(
                (e) => {'question_id': e.key, 'selected_answer': e.value},
              )
              .toList(),
        },
      );
      return QuizSubmitResult.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  // ===========================================================================
  // TTS, MISSIONS & REWARDS
  // ===========================================================================
  Future<TtsResultModel> requestTts({
    required String text,
    String? voice,
    double rate = 0.9,
  }) async {
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/speech/tts',
        data: {'text': text, 'voice': ?voice, 'rate': rate},
      );
      return TtsResultModel.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<List<MissionModel>> getMissions() async {
    try {
      final resp = await apiClient.dio.get<List<dynamic>>('/missions');
      return (resp.data ?? const [])
          .map((e) => MissionModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<MissionModel> completeMission({
    required int missionId,
    required String detectedLabel,
    required double confidence,
    required int consecutiveFrames,
  }) async {
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/missions/$missionId/complete',
        data: {
          'detected_label': detectedLabel,
          'confidence': confidence,
          'consecutive_frames': consecutiveFrames,
        },
      );
      return MissionModel.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<List<RewardModel>> getRewards() async {
    try {
      final resp = await apiClient.dio.get<List<dynamic>>('/rewards');
      return (resp.data ?? const [])
          .map((e) => RewardModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  // ===========================================================================
  // SPEECH STT (FR10), RECOMMENDATIONS (FR17) & OFFLINE SYNC (SCAN-08)
  // ===========================================================================
  Future<SttVerifyResult> verifySpokenWord({
    required String targetWord,
    required String recognizedText,
    int? vocabularyId,
  }) async {
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/speech/stt',
        data: {
          'target_word': targetWord,
          'recognized_text': recognizedText,
          'vocabulary_id': ?vocabularyId,
        },
      );
      return SttVerifyResult.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<RecommendationModel> getRecommendations() async {
    try {
      final resp = await apiClient.dio.get<Map<String, dynamic>>(
        '/recommendations',
      );
      return RecommendationModel.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<OfflineBundleModel?> fetchAndCacheOfflineBundle({
    String modelId = 'yolo11n-coco',
  }) async {
    try {
      final resp = await apiClient.dio.get<Map<String, dynamic>>(
        '/offline-bundle',
        queryParameters: {'model_id': modelId},
      );
      final bundle = OfflineBundleModel.fromJson(resp.data!);
      await storage.saveOfflineBundle(bundle);
      await storage.cacheTopics(bundle.topics);
      return bundle;
    } catch (_) {
      return storage.getOfflineBundle();
    }
  }

  /// Safely flushes queued offline scans (NFR04 / SCAN-08) once online.
  Future<int> syncPendingOfflineScans() async {
    final pending = await storage.getPendingScans();
    if (pending.isEmpty) return 0;
    try {
      // Send in chunks of 30 (API max_length=30)
      for (int i = 0; i < pending.length; i += 30) {
        final chunk = pending.sublist(
          i,
          (i + 30 > pending.length) ? pending.length : i + 30,
        );
        await apiClient.dio.post<dynamic>(
          '/scans',
          data: {
            'model_id': chunk.first.modelId,
            'scan_mode': chunk.first.scanMode,
            'items': chunk
                .map(
                  (c) => {
                    'model_id': c.modelId,
                    'scan_mode': c.scanMode,
                    'vocabulary_id': c.vocabularyId,
                    'raw_label': c.rawLabel,
                    'confidence': c.confidence,
                  },
                )
                .toList(),
          },
        );
      }
      await storage.clearPendingScans();
      return pending.length;
    } catch (_) {
      return 0;
    }
  }

  // ===========================================================================
  // ADMIN / TEACHER MANAGEMENT (FR16)
  // ===========================================================================
  Future<AdminStatsModel> getAdminStats() async {
    try {
      final resp = await apiClient.dio.get<Map<String, dynamic>>(
        '/admin/stats',
      );
      return AdminStatsModel.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<List<AdminDetectionLabelModel>> getAdminDetectionLabels({
    String modelId = 'yolo11n-coco',
  }) async {
    try {
      final resp = await apiClient.dio.get<List<dynamic>>(
        '/admin/detection-labels',
        queryParameters: {'model_id': modelId},
      );
      return (resp.data ?? const [])
          .map(
            (e) =>
                AdminDetectionLabelModel.fromJson(e as Map<String, dynamic>),
          )
          .toList();
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<AdminDetectionLabelModel> updateAdminDetectionLabel({
    required int labelId,
    int? vocabularyId,
    bool? verifiedByTeacher,
  }) async {
    try {
      final resp = await apiClient.dio.patch<Map<String, dynamic>>(
        '/admin/detection-labels/$labelId',
        data: {
          'vocabulary_id': ?vocabularyId,
          'verified_by_teacher': ?verifiedByTeacher,
        },
      );
      return AdminDetectionLabelModel.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<VocabularyItem> adminCreateVocabulary({
    required int topicId,
    required String word,
    required String ipa,
    required String partOfSpeech,
    required String meaningVi,
    required String exampleEn,
    required String exampleVi,
    List<String> modelLabels = const [],
  }) async {
    try {
      final resp = await apiClient.dio.post<Map<String, dynamic>>(
        '/admin/vocabulary',
        data: {
          'topic_id': topicId,
          'word': word,
          'ipa': ipa,
          'part_of_speech': partOfSpeech,
          'meaning_vi': meaningVi,
          'example_en': exampleEn,
          'example_vi': exampleVi,
          'is_scannable': modelLabels.isNotEmpty,
          'model_labels': modelLabels,
        },
      );
      return VocabularyItem.fromJson(resp.data!);
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }

  Future<void> adminDeleteVocabulary(int vocabId) async {
    try {
      await apiClient.dio.delete<void>('/admin/vocabulary/$vocabId');
    } catch (e) {
      throw apiClient.mapError(e);
    }
  }
}
