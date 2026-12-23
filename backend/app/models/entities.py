import uuid
from datetime import datetime, timezone

from sqlalchemy import (
    JSON,
    Boolean,
    DateTime,
    Float,
    ForeignKey,
    Integer,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database.base import Base


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _uuid_str() -> str:
    return str(uuid.uuid4())


class User(Base):
    __tablename__ = "users"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid_str)
    username: Mapped[str] = mapped_column(String(64), unique=True, index=True, nullable=False)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    role: Mapped[str] = mapped_column(String(20), default="student", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow, nullable=False)

    settings: Mapped["UserSettings | None"] = relationship(
        back_populates="user", uselist=False, cascade="all, delete-orphan"
    )
    refresh_tokens: Mapped[list["RefreshToken"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    progress_items: Mapped[list["LearningProgress"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    scan_history: Mapped[list["ScanHistory"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    quiz_attempts: Mapped[list["QuizAttempt"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    user_missions: Mapped[list["UserMission"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )
    user_rewards: Mapped[list["UserReward"]] = relationship(
        back_populates="user", cascade="all, delete-orphan"
    )


class UserSettings(Base):
    __tablename__ = "user_settings"

    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    locale: Mapped[str] = mapped_column(String(16), default="vi-VN", nullable=False)
    speech_rate: Mapped[float] = mapped_column(Float, default=0.9, nullable=False)
    voice: Mapped[str] = mapped_column(String(64), default="en-US", nullable=False)
    daily_goal: Mapped[int] = mapped_column(Integer, default=10, nullable=False)
    confidence_threshold: Mapped[float] = mapped_column(Float, default=0.45, nullable=False)

    user: Mapped[User] = relationship(back_populates="settings")


class RefreshToken(Base):
    __tablename__ = "refresh_tokens"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid_str)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, index=True, nullable=False)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow, nullable=False)

    user: Mapped[User] = relationship(back_populates="refresh_tokens")


class Topic(Base):
    __tablename__ = "topics"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    slug: Mapped[str] = mapped_column(String(64), unique=True, index=True, nullable=False)
    name_en: Mapped[str] = mapped_column(String(120), nullable=False)
    name_vi: Mapped[str] = mapped_column(String(120), nullable=False)
    description: Mapped[str] = mapped_column(Text, default="", nullable=False)
    icon_name: Mapped[str] = mapped_column(String(64), default="school", nullable=False)
    sort_order: Mapped[int] = mapped_column(Integer, default=0, nullable=False)

    vocabularies: Mapped[list["Vocabulary"]] = relationship(
        back_populates="topic", cascade="all, delete-orphan"
    )
    questions: Mapped[list["Question"]] = relationship(
        back_populates="topic", cascade="all, delete-orphan"
    )


class Vocabulary(Base):
    __tablename__ = "vocabularies"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    topic_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("topics.id", ondelete="CASCADE"), index=True, nullable=False
    )
    word: Mapped[str] = mapped_column(String(100), index=True, nullable=False)
    ipa: Mapped[str] = mapped_column(String(100), nullable=False)
    part_of_speech: Mapped[str] = mapped_column(String(32), default="noun", nullable=False)
    meaning_vi: Mapped[str] = mapped_column(String(200), nullable=False)
    example_en: Mapped[str] = mapped_column(Text, nullable=False)
    example_vi: Mapped[str] = mapped_column(Text, nullable=False)
    image_uri: Mapped[str | None] = mapped_column(String(255), nullable=True)
    audio_uri: Mapped[str | None] = mapped_column(String(255), nullable=True)
    level: Mapped[str] = mapped_column(String(16), default="grade_6", nullable=False)
    is_scannable: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    verified_by_teacher: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)

    topic: Mapped[Topic] = relationship(back_populates="vocabularies")
    detection_labels: Mapped[list["DetectionLabel"]] = relationship(back_populates="vocabulary")
    questions: Mapped[list["Question"]] = relationship(
        back_populates="vocabulary", cascade="all, delete-orphan"
    )


class AIModel(Base):
    __tablename__ = "ai_models"

    model_id: Mapped[str] = mapped_column(String(64), primary_key=True)
    display_name: Mapped[str] = mapped_column(String(120), nullable=False)
    version: Mapped[str] = mapped_column(String(32), nullable=False)
    runtime: Mapped[str] = mapped_column(String(64), nullable=False)
    input_size: Mapped[str] = mapped_column(String(32), default="640x640", nullable=False)
    license: Mapped[str] = mapped_column(String(255), default="", nullable=False)
    default_conf: Mapped[float] = mapped_column(Float, default=0.45, nullable=False)
    default_iou: Mapped[float] = mapped_column(Float, default=0.50, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)

    labels: Mapped[list["DetectionLabel"]] = relationship(
        back_populates="ai_model", cascade="all, delete-orphan"
    )


class DetectionLabel(Base):
    __tablename__ = "detection_labels"
    __table_args__ = (
        UniqueConstraint("model_id", "model_label", name="uq_model_label"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    model_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("ai_models.model_id", ondelete="CASCADE"), index=True, nullable=False
    )
    model_label: Mapped[str] = mapped_column(String(100), index=True, nullable=False)
    vocabulary_id: Mapped[int | None] = mapped_column(
        Integer, ForeignKey("vocabularies.id", ondelete="SET NULL"), index=True, nullable=True
    )
    verified_by_teacher: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)

    ai_model: Mapped[AIModel] = relationship(back_populates="labels")
    vocabulary: Mapped[Vocabulary | None] = relationship(back_populates="detection_labels")


class Question(Base):
    __tablename__ = "questions"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    topic_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("topics.id", ondelete="CASCADE"), index=True, nullable=False
    )
    vocabulary_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("vocabularies.id", ondelete="CASCADE"), index=True, nullable=False
    )
    type: Mapped[str] = mapped_column(String(32), default="meaning_choice", nullable=False)
    prompt: Mapped[str] = mapped_column(Text, nullable=False)
    options: Mapped[list[str]] = mapped_column(JSON, nullable=False)
    correct_answer: Mapped[str] = mapped_column(String(200), nullable=False)
    explanation: Mapped[str] = mapped_column(Text, default="", nullable=False)

    topic: Mapped[Topic] = relationship(back_populates="questions")
    vocabulary: Mapped[Vocabulary] = relationship(back_populates="questions")


class LearningProgress(Base):
    __tablename__ = "learning_progress"

    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    vocabulary_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("vocabularies.id", ondelete="CASCADE"), primary_key=True
    )
    status: Mapped[str] = mapped_column(String(20), default="learning", nullable=False)
    correct_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    attempt_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    last_review_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    next_review_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), index=True, nullable=True
    )

    user: Mapped[User] = relationship(back_populates="progress_items")
    vocabulary: Mapped[Vocabulary] = relationship()


class ScanHistory(Base):
    __tablename__ = "scan_history"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    model_id: Mapped[str] = mapped_column(String(64), default="yolo11n-coco", nullable=False)
    scan_mode: Mapped[str] = mapped_column(String(32), default="SCAN-01", nullable=False)
    vocabulary_id: Mapped[int | None] = mapped_column(
        Integer, ForeignKey("vocabularies.id", ondelete="SET NULL"), nullable=True
    )
    raw_label: Mapped[str] = mapped_column(String(100), nullable=False)
    confidence: Mapped[float] = mapped_column(Float, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow, nullable=False)

    user: Mapped[User] = relationship(back_populates="scan_history")
    vocabulary: Mapped[Vocabulary | None] = relationship()


class QuizAttempt(Base):
    __tablename__ = "quiz_attempts"

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=_uuid_str)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    topic_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("topics.id", ondelete="CASCADE"), index=True, nullable=False
    )
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow, nullable=False)
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    score: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    total_questions: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    first_try_correct: Mapped[int] = mapped_column(Integer, default=0, nullable=False)

    user: Mapped[User] = relationship(back_populates="quiz_attempts")
    topic: Mapped[Topic] = relationship()
    answers: Mapped[list["QuizAnswer"]] = relationship(
        back_populates="attempt", cascade="all, delete-orphan"
    )


class QuizAnswer(Base):
    __tablename__ = "quiz_answers"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    attempt_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("quiz_attempts.id", ondelete="CASCADE"), index=True, nullable=False
    )
    question_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("questions.id", ondelete="CASCADE"), index=True, nullable=False
    )
    selected_answer: Mapped[str] = mapped_column(String(200), nullable=False)
    is_correct: Mapped[bool] = mapped_column(Boolean, nullable=False)
    points_awarded: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    answered_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow, nullable=False)

    attempt: Mapped[QuizAttempt] = relationship(back_populates="answers")
    question: Mapped[Question] = relationship()


class Mission(Base):
    __tablename__ = "missions"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    code: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    title_en: Mapped[str] = mapped_column(String(160), nullable=False)
    title_vi: Mapped[str] = mapped_column(String(160), nullable=False)
    target_label: Mapped[str] = mapped_column(String(100), nullable=False)
    vocabulary_id: Mapped[int | None] = mapped_column(
        Integer, ForeignKey("vocabularies.id", ondelete="SET NULL"), nullable=True
    )
    min_confidence: Mapped[float] = mapped_column(Float, default=0.55, nullable=False)
    required_frames: Mapped[int] = mapped_column(Integer, default=2, nullable=False)
    reward_points: Mapped[int] = mapped_column(Integer, default=20, nullable=False)

    vocabulary: Mapped[Vocabulary | None] = relationship()


class UserMission(Base):
    __tablename__ = "user_missions"
    __table_args__ = (
        UniqueConstraint("user_id", "mission_id", name="uq_user_mission"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    mission_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("missions.id", ondelete="CASCADE"), index=True, nullable=False
    )
    completed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow, nullable=False)
    best_confidence: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)

    user: Mapped[User] = relationship(back_populates="user_missions")
    mission: Mapped[Mission] = relationship()


class Reward(Base):
    __tablename__ = "rewards"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    code: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    name_vi: Mapped[str] = mapped_column(String(120), nullable=False)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    icon: Mapped[str] = mapped_column(String(64), default="star", nullable=False)


class UserReward(Base):
    __tablename__ = "user_rewards"
    __table_args__ = (
        UniqueConstraint("user_id", "reward_id", name="uq_user_reward"),
    )

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False
    )
    reward_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("rewards.id", ondelete="CASCADE"), index=True, nullable=False
    )
    awarded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=_utcnow, nullable=False)

    user: Mapped[User] = relationship(back_populates="user_rewards")
    reward: Mapped[Reward] = relationship()
