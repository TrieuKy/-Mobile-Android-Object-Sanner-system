from datetime import datetime, timedelta, timezone

from sqlalchemy import func, select
from sqlalchemy.orm import Session, joinedload

from app.models.entities import (
    DetectionLabel,
    LearningProgress,
    QuizAttempt,
    Reward,
    ScanHistory,
    UserMission,
    UserReward,
    Vocabulary,
)
from app.schemas.dto import ResolvedLabelItem, VocabularyOut


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def serialize_vocabulary(
    vocab: Vocabulary,
    progress_status: str | None = None,
) -> VocabularyOut:
    topic = vocab.topic
    return VocabularyOut(
        id=vocab.id,
        topic_id=vocab.topic_id,
        topic_name_en=topic.name_en if topic else "",
        topic_name_vi=topic.name_vi if topic else "",
        word=vocab.word,
        ipa=vocab.ipa,
        part_of_speech=vocab.part_of_speech,
        meaning_vi=vocab.meaning_vi,
        example_en=vocab.example_en,
        example_vi=vocab.example_vi,
        image_uri=vocab.image_uri,
        audio_uri=vocab.audio_uri,
        level=vocab.level,
        is_scannable=vocab.is_scannable,
        verified_by_teacher=vocab.verified_by_teacher,
        progress_status=progress_status,
    )


def build_user_progress_map(db: Session, user_id: str | None) -> dict[int, str]:
    if not user_id:
        return {}
    rows = db.scalars(
        select(LearningProgress).where(LearningProgress.user_id == user_id)
    ).all()
    return {row.vocabulary_id: row.status for row in rows}


def resolve_labels_to_vocabulary(
    db: Session,
    model_id: str,
    labels: list[str],
    topic_id: int | None = None,
    user_id: str | None = None,
) -> dict[str, ResolvedLabelItem]:
    normalized = [lbl.strip().lower() for lbl in labels if lbl and lbl.strip()]
    unique_labels = list(dict.fromkeys(normalized))
    if not unique_labels:
        return {}

    mappings = db.scalars(
        select(DetectionLabel)
        .options(joinedload(DetectionLabel.vocabulary).joinedload(Vocabulary.topic))
        .where(
            DetectionLabel.model_id == model_id,
            DetectionLabel.model_label.in_(unique_labels),
        )
    ).all()

    by_label = {m.model_label.lower(): m for m in mappings}
    progress_map = build_user_progress_map(db, user_id)

    resolved: dict[str, ResolvedLabelItem] = {}
    for lbl in unique_labels:
        mapping = by_label.get(lbl)
        if (
            mapping is None
            or mapping.vocabulary is None
            or not mapping.verified_by_teacher
            or not mapping.vocabulary.verified_by_teacher
        ):
            resolved[lbl] = ResolvedLabelItem(
                model_label=lbl,
                supported=False,
                in_selected_topic=False if topic_id is not None else True,
                message=f'Vật thể "{lbl}" hiện chưa có bài học tiếng Anh lớp 6.',
                vocabulary=None,
            )
            continue

        vocab = mapping.vocabulary
        in_topic = topic_id is None or vocab.topic_id == topic_id
        msg = None
        if not in_topic:
            topic_name = vocab.topic.name_vi if vocab.topic else "chủ đề khác"
            msg = f'"{vocab.word}" thuộc chủ đề {topic_name}, không nằm trong chủ đề đang lọc.'

        resolved[lbl] = ResolvedLabelItem(
            model_label=lbl,
            supported=True,
            in_selected_topic=in_topic,
            message=msg,
            vocabulary=serialize_vocabulary(vocab, progress_map.get(vocab.id)),
        )
    return resolved


def compute_next_review(correct_count: int, is_correct: bool) -> tuple[str, datetime]:
    now = utcnow()
    if not is_correct:
        # Needs prompt review
        return "learning", now + timedelta(hours=12)

    if correct_count >= 4:
        return "mastered", now + timedelta(days=14)
    if correct_count == 3:
        return "learned", now + timedelta(days=7)
    if correct_count == 2:
        return "learned", now + timedelta(days=3)
    return "learned", now + timedelta(days=1)


def check_and_award_rewards(db: Session, user_id: str) -> list[str]:
    """Awards achievement badges without ever penalizing missed days (FR14)."""
    existing_codes = set(
        db.scalars(
            select(Reward.code)
            .join(UserReward, UserReward.reward_id == Reward.id)
            .where(UserReward.user_id == user_id)
        ).all()
    )

    newly_awarded: list[str] = []

    def _grant(code: str) -> None:
        if code in existing_codes:
            return
        reward = db.scalar(select(Reward).where(Reward.code == code))
        if reward is not None:
            db.add(UserReward(user_id=user_id, reward_id=reward.id))
            existing_codes.add(code)
            newly_awarded.append(code)

    scan_count = db.scalar(
        select(func.count(ScanHistory.id)).where(ScanHistory.user_id == user_id)
    ) or 0
    if scan_count >= 1:
        _grant("first_scan")

    learned_count = db.scalar(
        select(func.count(LearningProgress.vocabulary_id)).where(
            LearningProgress.user_id == user_id,
            LearningProgress.status.in_(["learned", "mastered"]),
        )
    ) or 0
    if learned_count >= 5:
        _grant("five_words")
    if learned_count >= 20:
        _grant("vocab_master_20")

    quiz_count = db.scalar(
        select(func.count(QuizAttempt.id)).where(
            QuizAttempt.user_id == user_id,
            QuizAttempt.completed_at.is_not(None),
        )
    ) or 0
    if quiz_count >= 1:
        _grant("first_quiz")

    mission_count = db.scalar(
        select(func.count(UserMission.id)).where(UserMission.user_id == user_id)
    ) or 0
    if mission_count >= 1:
        _grant("mission_hunter")

    return newly_awarded
