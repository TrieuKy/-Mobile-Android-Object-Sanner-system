from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


# --- Auth & User ---
class RegisterRequest(BaseModel):
    username: str = Field(min_length=3, max_length=64, pattern=r"^[a-zA-Z0-9_.-]+$")
    password: str = Field(min_length=6, max_length=128)


class LoginRequest(BaseModel):
    username: str = Field(min_length=1, max_length=64)
    password: str = Field(min_length=1, max_length=128)


class RefreshRequest(BaseModel):
    refresh_token: str = Field(min_length=16)


class UserSettingsOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    locale: str
    speech_rate: float
    voice: str
    daily_goal: int
    confidence_threshold: float


class UserSettingsUpdate(BaseModel):
    locale: str | None = Field(default=None, max_length=16)
    speech_rate: float | None = Field(default=None, ge=0.5, le=1.5)
    voice: str | None = Field(default=None, max_length=64)
    daily_goal: int | None = Field(default=None, ge=1, le=100)
    confidence_threshold: float | None = Field(default=None, ge=0.1, le=0.95)


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    username: str
    role: str
    created_at: datetime
    settings: UserSettingsOut | None = None


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int
    user: UserOut


# --- Curriculum & Vocabulary ---
class TopicOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    slug: str
    name_en: str
    name_vi: str
    description: str
    icon_name: str
    sort_order: int
    vocabulary_count: int = 0
    scannable_count: int = 0
    learned_count: int = 0


class VocabularyOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    topic_id: int
    topic_name_en: str = ""
    topic_name_vi: str = ""
    word: str
    ipa: str
    part_of_speech: str
    meaning_vi: str
    example_en: str
    example_vi: str
    image_uri: str | None = None
    audio_uri: str | None = None
    level: str
    is_scannable: bool
    verified_by_teacher: bool
    progress_status: str | None = None


class VocabularyCreateRequest(BaseModel):
    topic_id: int
    word: str = Field(min_length=1, max_length=100)
    ipa: str = Field(min_length=1, max_length=100)
    part_of_speech: str = Field(default="noun", max_length=32)
    meaning_vi: str = Field(min_length=1, max_length=200)
    example_en: str = Field(min_length=1)
    example_vi: str = Field(min_length=1)
    image_uri: str | None = None
    is_scannable: bool = False
    model_labels: list[str] = Field(default_factory=list)


class VocabularyUpdateRequest(BaseModel):
    word: str | None = Field(default=None, min_length=1, max_length=100)
    ipa: str | None = Field(default=None, min_length=1, max_length=100)
    part_of_speech: str | None = Field(default=None, max_length=32)
    meaning_vi: str | None = Field(default=None, min_length=1, max_length=200)
    example_en: str | None = None
    example_vi: str | None = None
    is_scannable: bool | None = None
    verified_by_teacher: bool | None = None


class VocabularyResolveRequest(BaseModel):
    model_id: str = "yolo11n-coco"
    labels: list[str] = Field(min_length=1, max_length=50)
    topic_id: int | None = None


class ResolvedLabelItem(BaseModel):
    model_label: str
    supported: bool
    in_selected_topic: bool = True
    message: str | None = None
    vocabulary: VocabularyOut | None = None


class VocabularyResolveResponse(BaseModel):
    model_id: str
    items: list[ResolvedLabelItem]


# --- Models & Detection (V3.0 Section H) ---
class AIModelOut(BaseModel):
    model_id: str
    display_name: str
    version: str
    runtime: str
    input_size: str
    license: str
    default_conf: float
    default_iou: float
    is_active: bool
    mapped_labels: list[str] = Field(default_factory=list)


class DetectionItemOut(BaseModel):
    class_id: int
    label: str
    confidence: float
    bbox_xyxy: list[float]
    bbox_norm: list[float]
    supported: bool
    in_selected_topic: bool = True
    status_message: str | None = None
    vocabulary: VocabularyOut | None = None


class DetectionResponse(BaseModel):
    success: bool = True
    model_id: str
    image_width: int
    image_height: int
    latency_ms: float
    detections: list[DetectionItemOut]


class BatchDetectionResponse(BaseModel):
    success: bool = True
    results: list[DetectionResponse]


# --- Scans, Progress, History & Review ---
class ScanRecordCreate(BaseModel):
    model_id: str = "yolo11n-coco"
    scan_mode: Literal["SCAN-01", "SCAN-02", "SCAN-03", "SCAN-04", "SCAN-05", "SCAN-06", "SCAN-07", "SCAN-08", "SCAN-09"] = "SCAN-01"
    vocabulary_id: int | None = None
    raw_label: str = Field(min_length=1, max_length=100)
    confidence: float = Field(ge=0.0, le=1.0)


class ScanBatchCreate(BaseModel):
    model_id: str = "yolo11n-coco"
    scan_mode: Literal["SCAN-01", "SCAN-02", "SCAN-03", "SCAN-04", "SCAN-05", "SCAN-06", "SCAN-07", "SCAN-08", "SCAN-09"] = "SCAN-01"
    items: list[ScanRecordCreate] = Field(min_length=1, max_length=30)


class ScanHistoryOut(BaseModel):
    id: int
    model_id: str
    scan_mode: str
    vocabulary_id: int | None
    word: str | None = None
    meaning_vi: str | None = None
    raw_label: str
    confidence: float
    created_at: datetime


class ProgressUpdateRequest(BaseModel):
    vocabulary_id: int
    status: Literal["learning", "learned", "mastered"] = "learned"


class ProgressItemOut(BaseModel):
    vocabulary_id: int
    word: str
    ipa: str
    meaning_vi: str
    topic_id: int
    status: str
    correct_count: int
    attempt_count: int
    last_review_at: datetime | None
    next_review_at: datetime | None


class ProgressSummaryOut(BaseModel):
    total_vocabularies: int
    learned_count: int
    mastered_count: int
    due_review_count: int
    total_scans: int
    total_quiz_points: int
    accuracy_percent: float | None
    daily_goal: int
    today_learned_count: int
    items: list[ProgressItemOut]


class ReviewSubmitRequest(BaseModel):
    vocabulary_id: int
    is_correct: bool


class ReviewQueueItemOut(BaseModel):
    vocabulary: VocabularyOut
    status: str
    correct_count: int
    attempt_count: int
    next_review_at: datetime | None


# --- Quizzes ---
class QuizQuestionPublicOut(BaseModel):
    """Public quiz question payload — NEVER exposes correct_answer."""

    id: int
    vocabulary_id: int
    type: str
    prompt: str
    options: list[str]
    audio_text: str | None = None


class QuizStartResponse(BaseModel):
    attempt_id: str
    topic_id: int
    topic_name_en: str
    topic_name_vi: str
    questions: list[QuizQuestionPublicOut]


class QuizAnswerSubmitItem(BaseModel):
    question_id: int
    selected_answer: str


class QuizSubmitRequest(BaseModel):
    attempt_id: str | None = None
    topic_id: int
    answers: list[QuizAnswerSubmitItem] = Field(min_length=1, max_length=50)


class QuizAnswerFeedbackOut(BaseModel):
    question_id: int
    vocabulary_id: int
    selected_answer: str
    correct_answer: str
    is_correct: bool
    points_awarded: int
    explanation: str


class QuizSubmitResponse(BaseModel):
    attempt_id: str
    topic_id: int
    total_questions: int
    first_try_correct: int
    score: int
    accuracy_percent: float | None
    feedback: list[QuizAnswerFeedbackOut]


# --- Speech (TTS / STT) ---
class TtsRequest(BaseModel):
    text: str = Field(min_length=1, max_length=300)
    voice: str | None = None
    rate: float = Field(default=1.0, ge=0.5, le=1.5)


class TtsResponse(BaseModel):
    success: bool
    audio_url: str | None = None
    fallback_device_tts: bool = False
    voice: str
    message: str | None = None


# --- Missions & Rewards (P1) ---
class MissionOut(BaseModel):
    id: int
    code: str
    title_en: str
    title_vi: str
    target_label: str
    vocabulary_id: int | None
    word: str | None = None
    min_confidence: float
    required_frames: int
    reward_points: int
    completed: bool = False
    completed_at: datetime | None = None


class MissionCompleteRequest(BaseModel):
    detected_label: str = Field(min_length=1, max_length=100)
    confidence: float = Field(ge=0.0, le=1.0)
    consecutive_frames: int = Field(default=2, ge=1, le=30)


class RewardOut(BaseModel):
    id: int
    code: str
    name_vi: str
    description: str
    icon: str
    earned: bool = False
    awarded_at: datetime | None = None


# --- Speech STT (FR10 — transcript match only, NEVER fabricated pronunciation %) ---
class SttVerifyRequest(BaseModel):
    target_word: str = Field(min_length=1, max_length=100)
    recognized_text: str = Field(max_length=200)
    vocabulary_id: int | None = None


class SttVerifyResponse(BaseModel):
    matched: bool
    target_word: str
    recognized_text: str
    normalized_recognized: str
    feedback_vi: str


# --- Personalized Recommendations (FR17) ---
class RecommendationResponse(BaseModel):
    reason_vi: str
    due_review_words: list[VocabularyOut] = Field(default_factory=list)
    suggested_topic: TopicOut | None = None
    scannable_suggestions: list[VocabularyOut] = Field(default_factory=list)


# --- Teacher / Admin Dashboard (FR16) ---
class AdminTopicStatOut(BaseModel):
    topic_id: int
    name_en: str
    name_vi: str
    vocabulary_count: int
    learned_entries: int


class AdminHardWordOut(BaseModel):
    vocabulary_id: int
    word: str
    meaning_vi: str
    attempt_count: int
    correct_count: int
    miss_count: int


class AdminStatsResponse(BaseModel):
    total_students: int
    total_vocabularies: int
    total_scans: int
    total_completed_quizzes: int
    verified_label_mappings: int
    topic_stats: list[AdminTopicStatOut]
    hardest_words: list[AdminHardWordOut]


class AdminDetectionLabelOut(BaseModel):
    id: int
    model_id: str
    model_label: str
    vocabulary_id: int | None
    word: str | None = None
    meaning_vi: str | None = None
    verified_by_teacher: bool


class AdminDetectionLabelUpdate(BaseModel):
    vocabulary_id: int | None = None
    verified_by_teacher: bool | None = None


# --- Offline Curriculum & Label Bundle (SCAN-08 / NFR04) ---
class OfflineBundleResponse(BaseModel):
    version: str
    model_id: str
    topics: list[TopicOut]
    vocabularies: list[VocabularyOut]
    label_mappings: dict[str, int]
