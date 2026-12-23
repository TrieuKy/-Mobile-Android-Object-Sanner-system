class UserSettingsModel {
  final String locale;
  final double speechRate;
  final String voice;
  final int dailyGoal;
  final double confidenceThreshold;

  const UserSettingsModel({
    this.locale = 'vi-VN',
    this.speechRate = 0.9,
    this.voice = 'en-US',
    this.dailyGoal = 10,
    this.confidenceThreshold = 0.45,
  });

  factory UserSettingsModel.fromJson(Map<String, dynamic> json) {
    return UserSettingsModel(
      locale: (json['locale'] as String?) ?? 'vi-VN',
      speechRate: ((json['speech_rate'] as num?) ?? 0.9).toDouble(),
      voice: (json['voice'] as String?) ?? 'en-US',
      dailyGoal: ((json['daily_goal'] as num?) ?? 10).toInt(),
      confidenceThreshold:
          ((json['confidence_threshold'] as num?) ?? 0.45).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
    'locale': locale,
    'speech_rate': speechRate,
    'voice': voice,
    'daily_goal': dailyGoal,
    'confidence_threshold': confidenceThreshold,
  };

  UserSettingsModel copyWith({
    String? locale,
    double? speechRate,
    String? voice,
    int? dailyGoal,
    double? confidenceThreshold,
  }) {
    return UserSettingsModel(
      locale: locale ?? this.locale,
      speechRate: speechRate ?? this.speechRate,
      voice: voice ?? this.voice,
      dailyGoal: dailyGoal ?? this.dailyGoal,
      confidenceThreshold: confidenceThreshold ?? this.confidenceThreshold,
    );
  }
}

class UserProfile {
  final String id;
  final String username;
  final String role;
  final DateTime createdAt;
  final UserSettingsModel settings;

  const UserProfile({
    required this.id,
    required this.username,
    required this.role,
    required this.createdAt,
    required this.settings,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      username: json['username'] as String,
      role: (json['role'] as String?) ?? 'student',
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
      settings: json['settings'] is Map<String, dynamic>
          ? UserSettingsModel.fromJson(json['settings'] as Map<String, dynamic>)
          : const UserSettingsModel(),
    );
  }

  UserProfile copyWith({UserSettingsModel? settings}) {
    return UserProfile(
      id: id,
      username: username,
      role: role,
      createdAt: createdAt,
      settings: settings ?? this.settings,
    );
  }
}

class AuthSession {
  final String accessToken;
  final String refreshToken;
  final UserProfile user;

  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}

class TopicModel {
  final int id;
  final String slug;
  final String nameEn;
  final String nameVi;
  final String description;
  final String iconName;
  final int sortOrder;
  final int vocabularyCount;
  final int scannableCount;
  final int learnedCount;

  const TopicModel({
    required this.id,
    required this.slug,
    required this.nameEn,
    required this.nameVi,
    required this.description,
    required this.iconName,
    required this.sortOrder,
    required this.vocabularyCount,
    required this.scannableCount,
    required this.learnedCount,
  });

  double get progressRatio =>
      vocabularyCount == 0 ? 0.0 : (learnedCount / vocabularyCount).clamp(0, 1);

  factory TopicModel.fromJson(Map<String, dynamic> json) {
    return TopicModel(
      id: (json['id'] as num).toInt(),
      slug: json['slug'] as String,
      nameEn: json['name_en'] as String,
      nameVi: json['name_vi'] as String,
      description: (json['description'] as String?) ?? '',
      iconName: (json['icon_name'] as String?) ?? 'school',
      sortOrder: ((json['sort_order'] as num?) ?? 0).toInt(),
      vocabularyCount: ((json['vocabulary_count'] as num?) ?? 0).toInt(),
      scannableCount: ((json['scannable_count'] as num?) ?? 0).toInt(),
      learnedCount: ((json['learned_count'] as num?) ?? 0).toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'slug': slug,
    'name_en': nameEn,
    'name_vi': nameVi,
    'description': description,
    'icon_name': iconName,
    'sort_order': sortOrder,
    'vocabulary_count': vocabularyCount,
    'scannable_count': scannableCount,
    'learned_count': learnedCount,
  };
}

class VocabularyItem {
  final int id;
  final int topicId;
  final String topicNameEn;
  final String topicNameVi;
  final String word;
  final String ipa;
  final String partOfSpeech;
  final String meaningVi;
  final String exampleEn;
  final String exampleVi;
  final String? imageUri;
  final String? audioUri;
  final String level;
  final bool isScannable;
  final bool verifiedByTeacher;
  final String? progressStatus;

  const VocabularyItem({
    required this.id,
    required this.topicId,
    required this.topicNameEn,
    required this.topicNameVi,
    required this.word,
    required this.ipa,
    required this.partOfSpeech,
    required this.meaningVi,
    required this.exampleEn,
    required this.exampleVi,
    this.imageUri,
    this.audioUri,
    this.level = 'grade_6',
    this.isScannable = false,
    this.verifiedByTeacher = true,
    this.progressStatus,
  });

  bool get isLearned =>
      progressStatus == 'learned' || progressStatus == 'mastered';

  String get visualEmoji {
    if (imageUri != null && imageUri!.startsWith('emoji:')) {
      return imageUri!.substring('emoji:'.length);
    }
    return isScannable ? '📷' : '📘';
  }

  factory VocabularyItem.fromJson(Map<String, dynamic> json) {
    return VocabularyItem(
      id: (json['id'] as num).toInt(),
      topicId: (json['topic_id'] as num).toInt(),
      topicNameEn: (json['topic_name_en'] as String?) ?? '',
      topicNameVi: (json['topic_name_vi'] as String?) ?? '',
      word: json['word'] as String,
      ipa: json['ipa'] as String,
      partOfSpeech: (json['part_of_speech'] as String?) ?? 'noun',
      meaningVi: json['meaning_vi'] as String,
      exampleEn: json['example_en'] as String,
      exampleVi: json['example_vi'] as String,
      imageUri: json['image_uri'] as String?,
      audioUri: json['audio_uri'] as String?,
      level: (json['level'] as String?) ?? 'grade_6',
      isScannable: (json['is_scannable'] as bool?) ?? false,
      verifiedByTeacher: (json['verified_by_teacher'] as bool?) ?? true,
      progressStatus: json['progress_status'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'topic_id': topicId,
    'topic_name_en': topicNameEn,
    'topic_name_vi': topicNameVi,
    'word': word,
    'ipa': ipa,
    'part_of_speech': partOfSpeech,
    'meaning_vi': meaningVi,
    'example_en': exampleEn,
    'example_vi': exampleVi,
    'image_uri': imageUri,
    'audio_uri': audioUri,
    'level': level,
    'is_scannable': isScannable,
    'verified_by_teacher': verifiedByTeacher,
    'progress_status': progressStatus,
  };

  VocabularyItem copyWith({String? progressStatus}) {
    return VocabularyItem(
      id: id,
      topicId: topicId,
      topicNameEn: topicNameEn,
      topicNameVi: topicNameVi,
      word: word,
      ipa: ipa,
      partOfSpeech: partOfSpeech,
      meaningVi: meaningVi,
      exampleEn: exampleEn,
      exampleVi: exampleVi,
      imageUri: imageUri,
      audioUri: audioUri,
      level: level,
      isScannable: isScannable,
      verifiedByTeacher: verifiedByTeacher,
      progressStatus: progressStatus ?? this.progressStatus,
    );
  }
}

class ScanHistoryItem {
  final int id;
  final String modelId;
  final String scanMode;
  final int? vocabularyId;
  final String? word;
  final String? meaningVi;
  final String rawLabel;
  final double confidence;
  final DateTime createdAt;

  const ScanHistoryItem({
    required this.id,
    required this.modelId,
    required this.scanMode,
    this.vocabularyId,
    this.word,
    this.meaningVi,
    required this.rawLabel,
    required this.confidence,
    required this.createdAt,
  });

  factory ScanHistoryItem.fromJson(Map<String, dynamic> json) {
    return ScanHistoryItem(
      id: (json['id'] as num).toInt(),
      modelId: (json['model_id'] as String?) ?? 'yolo11n-coco',
      scanMode: (json['scan_mode'] as String?) ?? 'SCAN-01',
      vocabularyId: (json['vocabulary_id'] as num?)?.toInt(),
      word: json['word'] as String?,
      meaningVi: json['meaning_vi'] as String?,
      rawLabel: json['raw_label'] as String,
      confidence: (json['confidence'] as num).toDouble(),
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

class ProgressItem {
  final int vocabularyId;
  final String word;
  final String ipa;
  final String meaningVi;
  final int topicId;
  final String status;
  final int correctCount;
  final int attemptCount;
  final DateTime? lastReviewAt;
  final DateTime? nextReviewAt;

  const ProgressItem({
    required this.vocabularyId,
    required this.word,
    required this.ipa,
    required this.meaningVi,
    required this.topicId,
    required this.status,
    required this.correctCount,
    required this.attemptCount,
    this.lastReviewAt,
    this.nextReviewAt,
  });

  factory ProgressItem.fromJson(Map<String, dynamic> json) {
    return ProgressItem(
      vocabularyId: (json['vocabulary_id'] as num).toInt(),
      word: json['word'] as String,
      ipa: json['ipa'] as String,
      meaningVi: json['meaning_vi'] as String,
      topicId: (json['topic_id'] as num).toInt(),
      status: json['status'] as String,
      correctCount: ((json['correct_count'] as num?) ?? 0).toInt(),
      attemptCount: ((json['attempt_count'] as num?) ?? 0).toInt(),
      lastReviewAt: json['last_review_at'] != null
          ? DateTime.tryParse(json['last_review_at'] as String)
          : null,
      nextReviewAt: json['next_review_at'] != null
          ? DateTime.tryParse(json['next_review_at'] as String)
          : null,
    );
  }
}

class ProgressSummary {
  final int totalVocabularies;
  final int learnedCount;
  final int masteredCount;
  final int dueReviewCount;
  final int totalScans;
  final int totalQuizPoints;
  final double? accuracyPercent;
  final int dailyGoal;
  final int todayLearnedCount;
  final List<ProgressItem> items;

  const ProgressSummary({
    required this.totalVocabularies,
    required this.learnedCount,
    required this.masteredCount,
    required this.dueReviewCount,
    required this.totalScans,
    required this.totalQuizPoints,
    required this.accuracyPercent,
    required this.dailyGoal,
    required this.todayLearnedCount,
    required this.items,
  });

  factory ProgressSummary.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List<dynamic>?) ?? [];
    return ProgressSummary(
      totalVocabularies: ((json['total_vocabularies'] as num?) ?? 0).toInt(),
      learnedCount: ((json['learned_count'] as num?) ?? 0).toInt(),
      masteredCount: ((json['mastered_count'] as num?) ?? 0).toInt(),
      dueReviewCount: ((json['due_review_count'] as num?) ?? 0).toInt(),
      totalScans: ((json['total_scans'] as num?) ?? 0).toInt(),
      totalQuizPoints: ((json['total_quiz_points'] as num?) ?? 0).toInt(),
      accuracyPercent: (json['accuracy_percent'] as num?)?.toDouble(),
      dailyGoal: ((json['daily_goal'] as num?) ?? 10).toInt(),
      todayLearnedCount: ((json['today_learned_count'] as num?) ?? 0).toInt(),
      items: rawItems
          .map((e) => ProgressItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class ReviewQueueItem {
  final VocabularyItem vocabulary;
  final String status;
  final int correctCount;
  final int attemptCount;
  final DateTime? nextReviewAt;

  const ReviewQueueItem({
    required this.vocabulary,
    required this.status,
    required this.correctCount,
    required this.attemptCount,
    this.nextReviewAt,
  });

  factory ReviewQueueItem.fromJson(Map<String, dynamic> json) {
    return ReviewQueueItem(
      vocabulary: VocabularyItem.fromJson(
        json['vocabulary'] as Map<String, dynamic>,
      ),
      status: (json['status'] as String?) ?? 'learning',
      correctCount: ((json['correct_count'] as num?) ?? 0).toInt(),
      attemptCount: ((json['attempt_count'] as num?) ?? 0).toInt(),
      nextReviewAt: json['next_review_at'] != null
          ? DateTime.tryParse(json['next_review_at'] as String)
          : null,
    );
  }
}

class QuizQuestionModel {
  final int id;
  final int vocabularyId;
  final String type;
  final String prompt;
  final List<String> options;
  final String? audioText;

  const QuizQuestionModel({
    required this.id,
    required this.vocabularyId,
    required this.type,
    required this.prompt,
    required this.options,
    this.audioText,
  });

  factory QuizQuestionModel.fromJson(Map<String, dynamic> json) {
    return QuizQuestionModel(
      id: (json['id'] as num).toInt(),
      vocabularyId: (json['vocabulary_id'] as num).toInt(),
      type: (json['type'] as String?) ?? 'meaning_choice',
      prompt: json['prompt'] as String,
      options: ((json['options'] as List<dynamic>?) ?? [])
          .map((e) => e.toString())
          .toList(),
      audioText: json['audio_text'] as String?,
    );
  }
}

class QuizStartModel {
  final String attemptId;
  final int topicId;
  final String topicNameEn;
  final String topicNameVi;
  final List<QuizQuestionModel> questions;

  const QuizStartModel({
    required this.attemptId,
    required this.topicId,
    required this.topicNameEn,
    required this.topicNameVi,
    required this.questions,
  });

  factory QuizStartModel.fromJson(Map<String, dynamic> json) {
    final rawQ = (json['questions'] as List<dynamic>?) ?? [];
    return QuizStartModel(
      attemptId: json['attempt_id'] as String,
      topicId: (json['topic_id'] as num).toInt(),
      topicNameEn: (json['topic_name_en'] as String?) ?? '',
      topicNameVi: (json['topic_name_vi'] as String?) ?? '',
      questions: rawQ
          .map((e) => QuizQuestionModel.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class QuizFeedbackItem {
  final int questionId;
  final int vocabularyId;
  final String selectedAnswer;
  final String correctAnswer;
  final bool isCorrect;
  final int pointsAwarded;
  final String explanation;

  const QuizFeedbackItem({
    required this.questionId,
    required this.vocabularyId,
    required this.selectedAnswer,
    required this.correctAnswer,
    required this.isCorrect,
    required this.pointsAwarded,
    required this.explanation,
  });

  factory QuizFeedbackItem.fromJson(Map<String, dynamic> json) {
    return QuizFeedbackItem(
      questionId: (json['question_id'] as num).toInt(),
      vocabularyId: (json['vocabulary_id'] as num).toInt(),
      selectedAnswer: json['selected_answer'] as String,
      correctAnswer: json['correct_answer'] as String,
      isCorrect: (json['is_correct'] as bool?) ?? false,
      pointsAwarded: ((json['points_awarded'] as num?) ?? 0).toInt(),
      explanation: (json['explanation'] as String?) ?? '',
    );
  }
}

class QuizSubmitResult {
  final String attemptId;
  final int topicId;
  final int totalQuestions;
  final int firstTryCorrect;
  final int score;
  final double? accuracyPercent;
  final List<QuizFeedbackItem> feedback;

  const QuizSubmitResult({
    required this.attemptId,
    required this.topicId,
    required this.totalQuestions,
    required this.firstTryCorrect,
    required this.score,
    required this.accuracyPercent,
    required this.feedback,
  });

  factory QuizSubmitResult.fromJson(Map<String, dynamic> json) {
    final raw = (json['feedback'] as List<dynamic>?) ?? [];
    return QuizSubmitResult(
      attemptId: json['attempt_id'] as String,
      topicId: (json['topic_id'] as num).toInt(),
      totalQuestions: ((json['total_questions'] as num?) ?? 0).toInt(),
      firstTryCorrect: ((json['first_try_correct'] as num?) ?? 0).toInt(),
      score: ((json['score'] as num?) ?? 0).toInt(),
      accuracyPercent: (json['accuracy_percent'] as num?)?.toDouble(),
      feedback: raw
          .map((e) => QuizFeedbackItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class MissionModel {
  final int id;
  final String code;
  final String titleEn;
  final String titleVi;
  final String targetLabel;
  final int? vocabularyId;
  final String? word;
  final double minConfidence;
  final int requiredFrames;
  final int rewardPoints;
  final bool completed;
  final DateTime? completedAt;

  const MissionModel({
    required this.id,
    required this.code,
    required this.titleEn,
    required this.titleVi,
    required this.targetLabel,
    this.vocabularyId,
    this.word,
    required this.minConfidence,
    required this.requiredFrames,
    required this.rewardPoints,
    required this.completed,
    this.completedAt,
  });

  factory MissionModel.fromJson(Map<String, dynamic> json) {
    return MissionModel(
      id: (json['id'] as num).toInt(),
      code: json['code'] as String,
      titleEn: json['title_en'] as String,
      titleVi: json['title_vi'] as String,
      targetLabel: json['target_label'] as String,
      vocabularyId: (json['vocabulary_id'] as num?)?.toInt(),
      word: json['word'] as String?,
      minConfidence: ((json['min_confidence'] as num?) ?? 0.5).toDouble(),
      requiredFrames: ((json['required_frames'] as num?) ?? 2).toInt(),
      rewardPoints: ((json['reward_points'] as num?) ?? 20).toInt(),
      completed: (json['completed'] as bool?) ?? false,
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'] as String)
          : null,
    );
  }
}

class RewardModel {
  final int id;
  final String code;
  final String nameVi;
  final String description;
  final String icon;
  final bool earned;
  final DateTime? awardedAt;

  const RewardModel({
    required this.id,
    required this.code,
    required this.nameVi,
    required this.description,
    required this.icon,
    required this.earned,
    this.awardedAt,
  });

  factory RewardModel.fromJson(Map<String, dynamic> json) {
    return RewardModel(
      id: (json['id'] as num).toInt(),
      code: json['code'] as String,
      nameVi: json['name_vi'] as String,
      description: json['description'] as String,
      icon: (json['icon'] as String?) ?? 'star',
      earned: (json['earned'] as bool?) ?? false,
      awardedAt: json['awarded_at'] != null
          ? DateTime.tryParse(json['awarded_at'] as String)
          : null,
    );
  }
}

class TtsResultModel {
  final String? audioUrl;
  final bool fallbackDeviceTts;
  final String voice;
  final String? message;

  const TtsResultModel({
    this.audioUrl,
    required this.fallbackDeviceTts,
    required this.voice,
    this.message,
  });

  factory TtsResultModel.fromJson(Map<String, dynamic> json) {
    return TtsResultModel(
      audioUrl: json['audio_url'] as String?,
      fallbackDeviceTts: (json['fallback_device_tts'] as bool?) ?? true,
      voice: (json['voice'] as String?) ?? 'en-US',
      message: json['message'] as String?,
    );
  }
}

class SttVerifyResult {
  final bool matched;
  final String targetWord;
  final String recognizedText;
  final String normalizedRecognized;
  final String feedbackVi;

  const SttVerifyResult({
    required this.matched,
    required this.targetWord,
    required this.recognizedText,
    required this.normalizedRecognized,
    required this.feedbackVi,
  });

  factory SttVerifyResult.fromJson(Map<String, dynamic> json) {
    return SttVerifyResult(
      matched: (json['matched'] as bool?) ?? false,
      targetWord: (json['target_word'] as String?) ?? '',
      recognizedText: (json['recognized_text'] as String?) ?? '',
      normalizedRecognized: (json['normalized_recognized'] as String?) ?? '',
      feedbackVi: (json['feedback_vi'] as String?) ?? '',
    );
  }
}

class RecommendationModel {
  final String reasonVi;
  final List<VocabularyItem> dueReviewWords;
  final TopicModel? suggestedTopic;
  final List<VocabularyItem> scannableSuggestions;

  const RecommendationModel({
    required this.reasonVi,
    required this.dueReviewWords,
    this.suggestedTopic,
    required this.scannableSuggestions,
  });

  factory RecommendationModel.fromJson(Map<String, dynamic> json) {
    return RecommendationModel(
      reasonVi: (json['reason_vi'] as String?) ?? '',
      dueReviewWords: ((json['due_review_words'] as List<dynamic>?) ?? [])
          .map((e) => VocabularyItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      suggestedTopic: json['suggested_topic'] is Map<String, dynamic>
          ? TopicModel.fromJson(
              json['suggested_topic'] as Map<String, dynamic>,
            )
          : null,
      scannableSuggestions:
          ((json['scannable_suggestions'] as List<dynamic>?) ?? [])
              .map((e) => VocabularyItem.fromJson(e as Map<String, dynamic>))
              .toList(),
    );
  }
}

class AdminTopicStat {
  final int topicId;
  final String nameEn;
  final String nameVi;
  final int vocabularyCount;
  final int learnedEntries;

  const AdminTopicStat({
    required this.topicId,
    required this.nameEn,
    required this.nameVi,
    required this.vocabularyCount,
    required this.learnedEntries,
  });

  factory AdminTopicStat.fromJson(Map<String, dynamic> json) {
    return AdminTopicStat(
      topicId: (json['topic_id'] as num).toInt(),
      nameEn: (json['name_en'] as String?) ?? '',
      nameVi: (json['name_vi'] as String?) ?? '',
      vocabularyCount: ((json['vocabulary_count'] as num?) ?? 0).toInt(),
      learnedEntries: ((json['learned_entries'] as num?) ?? 0).toInt(),
    );
  }
}

class AdminHardWord {
  final int vocabularyId;
  final String word;
  final String meaningVi;
  final int attemptCount;
  final int correctCount;
  final int missCount;

  const AdminHardWord({
    required this.vocabularyId,
    required this.word,
    required this.meaningVi,
    required this.attemptCount,
    required this.correctCount,
    required this.missCount,
  });

  factory AdminHardWord.fromJson(Map<String, dynamic> json) {
    return AdminHardWord(
      vocabularyId: (json['vocabulary_id'] as num).toInt(),
      word: (json['word'] as String?) ?? '',
      meaningVi: (json['meaning_vi'] as String?) ?? '',
      attemptCount: ((json['attempt_count'] as num?) ?? 0).toInt(),
      correctCount: ((json['correct_count'] as num?) ?? 0).toInt(),
      missCount: ((json['miss_count'] as num?) ?? 0).toInt(),
    );
  }
}

class AdminStatsModel {
  final int totalStudents;
  final int totalVocabularies;
  final int totalScans;
  final int totalCompletedQuizzes;
  final int verifiedLabelMappings;
  final List<AdminTopicStat> topicStats;
  final List<AdminHardWord> hardestWords;

  const AdminStatsModel({
    required this.totalStudents,
    required this.totalVocabularies,
    required this.totalScans,
    required this.totalCompletedQuizzes,
    required this.verifiedLabelMappings,
    required this.topicStats,
    required this.hardestWords,
  });

  factory AdminStatsModel.fromJson(Map<String, dynamic> json) {
    return AdminStatsModel(
      totalStudents: ((json['total_students'] as num?) ?? 0).toInt(),
      totalVocabularies: ((json['total_vocabularies'] as num?) ?? 0).toInt(),
      totalScans: ((json['total_scans'] as num?) ?? 0).toInt(),
      totalCompletedQuizzes:
          ((json['total_completed_quizzes'] as num?) ?? 0).toInt(),
      verifiedLabelMappings:
          ((json['verified_label_mappings'] as num?) ?? 0).toInt(),
      topicStats: ((json['topic_stats'] as List<dynamic>?) ?? [])
          .map((e) => AdminTopicStat.fromJson(e as Map<String, dynamic>))
          .toList(),
      hardestWords: ((json['hardest_words'] as List<dynamic>?) ?? [])
          .map((e) => AdminHardWord.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AdminDetectionLabelModel {
  final int id;
  final String modelId;
  final String modelLabel;
  final int? vocabularyId;
  final String? word;
  final String? meaningVi;
  final bool verifiedByTeacher;

  const AdminDetectionLabelModel({
    required this.id,
    required this.modelId,
    required this.modelLabel,
    this.vocabularyId,
    this.word,
    this.meaningVi,
    required this.verifiedByTeacher,
  });

  factory AdminDetectionLabelModel.fromJson(Map<String, dynamic> json) {
    return AdminDetectionLabelModel(
      id: (json['id'] as num).toInt(),
      modelId: (json['model_id'] as String?) ?? 'yolo11n-coco',
      modelLabel: (json['model_label'] as String?) ?? '',
      vocabularyId: (json['vocabulary_id'] as num?)?.toInt(),
      word: json['word'] as String?,
      meaningVi: json['meaning_vi'] as String?,
      verifiedByTeacher: (json['verified_by_teacher'] as bool?) ?? false,
    );
  }
}

class OfflineBundleModel {
  final String version;
  final String modelId;
  final List<TopicModel> topics;
  final List<VocabularyItem> vocabularies;
  final Map<String, int> labelMappings;

  const OfflineBundleModel({
    required this.version,
    required this.modelId,
    required this.topics,
    required this.vocabularies,
    required this.labelMappings,
  });

  VocabularyItem? resolveLabel(String rawLabel) {
    final vocabId = labelMappings[rawLabel.trim().toLowerCase()];
    if (vocabId == null) return null;
    for (final v in vocabularies) {
      if (v.id == vocabId) return v;
    }
    return null;
  }

  factory OfflineBundleModel.fromJson(Map<String, dynamic> json) {
    final rawMap = (json['label_mappings'] as Map<String, dynamic>?) ?? {};
    return OfflineBundleModel(
      version: (json['version'] as String?) ?? '3.0.0',
      modelId: (json['model_id'] as String?) ?? 'yolo11n-coco',
      topics: ((json['topics'] as List<dynamic>?) ?? [])
          .map((e) => TopicModel.fromJson(e as Map<String, dynamic>))
          .toList(),
      vocabularies: ((json['vocabularies'] as List<dynamic>?) ?? [])
          .map((e) => VocabularyItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      labelMappings: rawMap.map(
        (k, v) => MapEntry(k.toLowerCase(), (v as num).toInt()),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'version': version,
    'model_id': modelId,
    'topics': topics.map((t) => t.toJson()).toList(),
    'vocabularies': vocabularies.map((v) => v.toJson()).toList(),
    'label_mappings': labelMappings,
  };
}

class PendingOfflineScan {
  final String modelId;
  final String scanMode;
  final int? vocabularyId;
  final String rawLabel;
  final double confidence;
  final DateTime createdAt;

  const PendingOfflineScan({
    required this.modelId,
    required this.scanMode,
    this.vocabularyId,
    required this.rawLabel,
    required this.confidence,
    required this.createdAt,
  });

  factory PendingOfflineScan.fromJson(Map<String, dynamic> json) {
    return PendingOfflineScan(
      modelId: (json['model_id'] as String?) ?? 'yolo11n-tflite-offline',
      scanMode: (json['scan_mode'] as String?) ?? 'SCAN-08',
      vocabularyId: (json['vocabulary_id'] as num?)?.toInt(),
      rawLabel: (json['raw_label'] as String?) ?? '',
      confidence: ((json['confidence'] as num?) ?? 0).toDouble(),
      createdAt:
          DateTime.tryParse((json['created_at'] as String?) ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'model_id': modelId,
    'scan_mode': scanMode,
    'vocabulary_id': vocabularyId,
    'raw_label': rawLabel,
    'confidence': confidence,
    'created_at': createdAt.toIso8601String(),
  };
}
