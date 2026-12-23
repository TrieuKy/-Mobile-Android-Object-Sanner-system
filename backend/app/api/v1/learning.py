import re
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, Query, Response, status
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, joinedload

from app.api.deps import get_current_user, get_optional_user, require_admin
from app.core.exceptions import AppError
from app.database.session import get_db
from app.models.entities import (
    DetectionLabel,
    LearningProgress,
    Mission,
    Question,
    QuizAnswer,
    QuizAttempt,
    Reward,
    ScanHistory,
    Topic,
    User,
    UserMission,
    UserReward,
    UserSettings,
    Vocabulary,
)
from app.schemas.dto import (
    AdminDetectionLabelOut,
    AdminDetectionLabelUpdate,
    AdminHardWordOut,
    AdminStatsResponse,
    AdminTopicStatOut,
    MissionCompleteRequest,
    MissionOut,
    OfflineBundleResponse,
    ProgressItemOut,
    ProgressSummaryOut,
    ProgressUpdateRequest,
    QuizAnswerFeedbackOut,
    QuizQuestionPublicOut,
    QuizStartResponse,
    QuizSubmitRequest,
    QuizSubmitResponse,
    RecommendationResponse,
    ReviewQueueItemOut,
    ReviewSubmitRequest,
    RewardOut,
    ScanBatchCreate,
    ScanHistoryOut,
    SttVerifyRequest,
    SttVerifyResponse,
    TopicOut,
    TtsRequest,
    TtsResponse,
    VocabularyCreateRequest,
    VocabularyOut,
    VocabularyUpdateRequest,
)
from app.services.curriculum import (
    build_user_progress_map,
    check_and_award_rewards,
    compute_next_review,
    serialize_vocabulary,
    utcnow,
)
from app.services.tts import synthesize_speech

router = APIRouter(tags=["Curriculum, Quizzes, Progress & Missions"])


# ==============================================================================
# TOPICS & VOCABULARY
# ==============================================================================
@router.get("/topics", response_model=list[TopicOut])
def list_topics(
    current_user: User | None = Depends(get_optional_user),
    db: Session = Depends(get_db),
) -> list[TopicOut]:
    topics = db.scalars(
        select(Topic)
        .options(joinedload(Topic.vocabularies))
        .order_by(Topic.sort_order.asc(), Topic.id.asc())
    ).unique().all()

    progress_map = build_user_progress_map(db, current_user.id if current_user else None)

    out: list[TopicOut] = []
    for topic in topics:
        vocabs = [v for v in topic.vocabularies if v.verified_by_teacher]
        scannable = sum(1 for v in vocabs if v.is_scannable)
        learned = sum(
            1 for v in vocabs if progress_map.get(v.id) in ("learned", "mastered")
        )
        out.append(
            TopicOut(
                id=topic.id,
                slug=topic.slug,
                name_en=topic.name_en,
                name_vi=topic.name_vi,
                description=topic.description,
                icon_name=topic.icon_name,
                sort_order=topic.sort_order,
                vocabulary_count=len(vocabs),
                scannable_count=scannable,
                learned_count=learned,
            )
        )
    return out


@router.get("/topics/{topic_id}/lessons", response_model=list[VocabularyOut])
def get_topic_lessons(
    topic_id: int,
    scannable_only: bool = Query(default=False),
    current_user: User | None = Depends(get_optional_user),
    db: Session = Depends(get_db),
) -> list[VocabularyOut]:
    topic = db.get(Topic, topic_id)
    if topic is None:
        raise AppError(404, "TOPIC_NOT_FOUND", "Không tìm thấy chủ đề này.")

    stmt = (
        select(Vocabulary)
        .options(joinedload(Vocabulary.topic))
        .where(
            Vocabulary.topic_id == topic_id,
            Vocabulary.verified_by_teacher.is_(True),
        )
        .order_by(Vocabulary.is_scannable.desc(), Vocabulary.word.asc())
    )
    if scannable_only:
        stmt = stmt.where(Vocabulary.is_scannable.is_(True))

    vocabs = db.scalars(stmt).all()
    progress_map = build_user_progress_map(db, current_user.id if current_user else None)
    return [serialize_vocabulary(v, progress_map.get(v.id)) for v in vocabs]


@router.get("/vocabulary", response_model=list[VocabularyOut])
def list_vocabulary(
    topic_id: int | None = Query(default=None),
    search: str | None = Query(default=None, max_length=64),
    scannable_only: bool = Query(default=False),
    current_user: User | None = Depends(get_optional_user),
    db: Session = Depends(get_db),
) -> list[VocabularyOut]:
    stmt = (
        select(Vocabulary)
        .options(joinedload(Vocabulary.topic))
        .where(Vocabulary.verified_by_teacher.is_(True))
    )
    if topic_id is not None:
        stmt = stmt.where(Vocabulary.topic_id == topic_id)
    if scannable_only:
        stmt = stmt.where(Vocabulary.is_scannable.is_(True))
    if search and search.strip():
        pattern = f"%{search.strip()}%"
        stmt = stmt.where(
            or_(
                Vocabulary.word.ilike(pattern),
                Vocabulary.meaning_vi.ilike(pattern),
            )
        )
    stmt = stmt.order_by(Vocabulary.topic_id.asc(), Vocabulary.word.asc())
    vocabs = db.scalars(stmt).all()
    progress_map = build_user_progress_map(db, current_user.id if current_user else None)
    return [serialize_vocabulary(v, progress_map.get(v.id)) for v in vocabs]


@router.get("/vocabulary/{vocab_id}", response_model=VocabularyOut)
def get_vocabulary_detail(
    vocab_id: int,
    current_user: User | None = Depends(get_optional_user),
    db: Session = Depends(get_db),
) -> VocabularyOut:
    vocab = (
        db.query(Vocabulary)
        .options(joinedload(Vocabulary.topic))
        .filter(Vocabulary.id == vocab_id)
        .first()
    )
    if vocab is None:
        raise AppError(404, "VOCABULARY_NOT_FOUND", "Không tìm thấy từ vựng này.")
    progress_map = build_user_progress_map(db, current_user.id if current_user else None)
    return serialize_vocabulary(vocab, progress_map.get(vocab.id))


# ==============================================================================
# SCANS, PROGRESS, HISTORY & REVIEW
# ==============================================================================
@router.post("/scans", response_model=list[ScanHistoryOut], status_code=status.HTTP_201_CREATED)
def record_scan_session(
    payload: ScanBatchCreate,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[ScanHistoryOut]:
    """Saves scan learning metadata ONLY — never stores raw camera photos."""
    created_rows: list[ScanHistory] = []
    prog_cache: dict[int, LearningProgress] = {}
    now = utcnow()

    for item in payload.items:
        vocab = db.get(Vocabulary, item.vocabulary_id) if item.vocabulary_id else None
        row = ScanHistory(
            user_id=current_user.id,
            model_id=item.model_id or payload.model_id,
            scan_mode=item.scan_mode or payload.scan_mode,
            vocabulary_id=vocab.id if vocab else None,
            raw_label=item.raw_label.strip().lower(),
            confidence=item.confidence,
            created_at=now,
        )
        db.add(row)
        created_rows.append(row)

        # Ensure word enters learning progress if not started yet
        if vocab is not None and vocab.id not in prog_cache:
            prog = db.get(LearningProgress, (current_user.id, vocab.id))
            if prog is None:
                prog = LearningProgress(
                    user_id=current_user.id,
                    vocabulary_id=vocab.id,
                    status="learning",
                    correct_count=0,
                    attempt_count=0,
                    last_review_at=now,
                    next_review_at=now + timedelta(days=1),
                )
                db.add(prog)
            prog_cache[vocab.id] = prog

    db.flush()
    check_and_award_rewards(db, current_user.id)
    db.commit()

    out: list[ScanHistoryOut] = []
    for row in created_rows:
        db.refresh(row)
        vocab = db.get(Vocabulary, row.vocabulary_id) if row.vocabulary_id else None
        out.append(
            ScanHistoryOut(
                id=row.id,
                model_id=row.model_id,
                scan_mode=row.scan_mode,
                vocabulary_id=row.vocabulary_id,
                word=vocab.word if vocab else None,
                meaning_vi=vocab.meaning_vi if vocab else None,
                raw_label=row.raw_label,
                confidence=row.confidence,
                created_at=row.created_at,
            )
        )
    return out


@router.get("/history", response_model=list[ScanHistoryOut])
def get_scan_history(
    limit: int = Query(default=30, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[ScanHistoryOut]:
    rows = db.scalars(
        select(ScanHistory)
        .options(joinedload(ScanHistory.vocabulary))
        .where(ScanHistory.user_id == current_user.id)
        .order_by(ScanHistory.created_at.desc())
        .limit(limit)
    ).all()

    return [
        ScanHistoryOut(
            id=r.id,
            model_id=r.model_id,
            scan_mode=r.scan_mode,
            vocabulary_id=r.vocabulary_id,
            word=r.vocabulary.word if r.vocabulary else None,
            meaning_vi=r.vocabulary.meaning_vi if r.vocabulary else None,
            raw_label=r.raw_label,
            confidence=r.confidence,
            created_at=r.created_at,
        )
        for r in rows
    ]


@router.get("/progress", response_model=ProgressSummaryOut)
def get_progress_summary(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ProgressSummaryOut:
    now = utcnow()
    today_start = now.replace(hour=0, minute=0, second=0, microsecond=0)

    total_vocabs = (
        db.scalar(
            select(func.count(Vocabulary.id)).where(
                Vocabulary.verified_by_teacher.is_(True)
            )
        )
        or 0
    )

    progress_rows = db.scalars(
        select(LearningProgress)
        .options(joinedload(LearningProgress.vocabulary))
        .where(LearningProgress.user_id == current_user.id)
        .order_by(LearningProgress.last_review_at.desc())
    ).all()

    learned_count = sum(1 for p in progress_rows if p.status in ("learned", "mastered"))
    mastered_count = sum(1 for p in progress_rows if p.status == "mastered")

    due_review_count = 0
    today_learned_count = 0
    for p in progress_rows:
        if p.next_review_at is not None:
            nr = p.next_review_at
            if nr.tzinfo is None:
                nr = nr.replace(tzinfo=timezone.utc)
            if nr <= now:
                due_review_count += 1
        if p.last_review_at is not None:
            lr = p.last_review_at
            if lr.tzinfo is None:
                lr = lr.replace(tzinfo=timezone.utc)
            if lr >= today_start and p.status in ("learned", "mastered"):
                today_learned_count += 1

    total_scans = (
        db.scalar(
            select(func.count(ScanHistory.id)).where(
                ScanHistory.user_id == current_user.id
            )
        )
        or 0
    )

    completed_attempts = db.scalars(
        select(QuizAttempt).where(
            QuizAttempt.user_id == current_user.id,
            QuizAttempt.completed_at.is_not(None),
        )
    ).all()
    total_quiz_points = sum(a.score for a in completed_attempts)
    total_q = sum(a.total_questions for a in completed_attempts)
    total_first_correct = sum(a.first_try_correct for a in completed_attempts)
    # Spec FR09: do not compute percentage when zero questions have been answered
    accuracy_percent = (
        round((total_first_correct / total_q) * 100.0, 1) if total_q > 0 else None
    )

    user_settings = db.get(UserSettings, current_user.id)
    daily_goal = user_settings.daily_goal if user_settings else 10

    items = [
        ProgressItemOut(
            vocabulary_id=p.vocabulary_id,
            word=p.vocabulary.word,
            ipa=p.vocabulary.ipa,
            meaning_vi=p.vocabulary.meaning_vi,
            topic_id=p.vocabulary.topic_id,
            status=p.status,
            correct_count=p.correct_count,
            attempt_count=p.attempt_count,
            last_review_at=p.last_review_at,
            next_review_at=p.next_review_at,
        )
        for p in progress_rows
        if p.vocabulary is not None
    ]

    return ProgressSummaryOut(
        total_vocabularies=total_vocabs,
        learned_count=learned_count,
        mastered_count=mastered_count,
        due_review_count=due_review_count,
        total_scans=total_scans,
        total_quiz_points=total_quiz_points,
        accuracy_percent=accuracy_percent,
        daily_goal=daily_goal,
        today_learned_count=today_learned_count,
        items=items,
    )


@router.post("/progress", response_model=ProgressItemOut)
def update_learning_progress(
    payload: ProgressUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ProgressItemOut:
    vocab = db.get(Vocabulary, payload.vocabulary_id)
    if vocab is None:
        raise AppError(404, "VOCABULARY_NOT_FOUND", "Không tìm thấy từ vựng để cập nhật tiến độ.")

    now = utcnow()
    prog = db.get(LearningProgress, (current_user.id, vocab.id))
    if prog is None:
        prog = LearningProgress(
            user_id=current_user.id,
            vocabulary_id=vocab.id,
            status=payload.status,
            correct_count=1 if payload.status in ("learned", "mastered") else 0,
            attempt_count=1,
            last_review_at=now,
            next_review_at=now + timedelta(days=1 if payload.status != "mastered" else 7),
        )
        db.add(prog)
    else:
        # Per business rule: mastery requires review results; allow learning -> learned directly
        if payload.status == "mastered" and prog.correct_count < 2:
            prog.status = "learned"
        else:
            prog.status = payload.status
        prog.last_review_at = now
        if prog.next_review_at is None:
            prog.next_review_at = now + timedelta(days=1)

    db.flush()
    check_and_award_rewards(db, current_user.id)
    db.commit()
    db.refresh(prog)

    return ProgressItemOut(
        vocabulary_id=vocab.id,
        word=vocab.word,
        ipa=vocab.ipa,
        meaning_vi=vocab.meaning_vi,
        topic_id=vocab.topic_id,
        status=prog.status,
        correct_count=prog.correct_count,
        attempt_count=prog.attempt_count,
        last_review_at=prog.last_review_at,
        next_review_at=prog.next_review_at,
    )


@router.get("/review", response_model=list[ReviewQueueItemOut])
def get_review_queue(
    limit: int = Query(default=15, ge=1, le=50),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[ReviewQueueItemOut]:
    now = utcnow()
    rows = db.scalars(
        select(LearningProgress)
        .options(joinedload(LearningProgress.vocabulary).joinedload(Vocabulary.topic))
        .where(LearningProgress.user_id == current_user.id)
        .order_by(LearningProgress.next_review_at.asc())
    ).all()

    # Prioritize overdue or wrong/learning words first, then earliest next_review_at
    def _priority(p: LearningProgress):
        nr = p.next_review_at or now
        if nr.tzinfo is None:
            nr = nr.replace(tzinfo=timezone.utc)
        is_due = 0 if nr <= now else 1
        is_weak = 0 if (p.status == "learning" or p.attempt_count > p.correct_count) else 1
        return (is_due, is_weak, nr)

    sorted_rows = sorted(rows, key=_priority)[:limit]
    return [
        ReviewQueueItemOut(
            vocabulary=serialize_vocabulary(r.vocabulary, r.status),
            status=r.status,
            correct_count=r.correct_count,
            attempt_count=r.attempt_count,
            next_review_at=r.next_review_at,
        )
        for r in sorted_rows
        if r.vocabulary is not None
    ]


@router.post("/review", response_model=ProgressItemOut)
def submit_review_result(
    payload: ReviewSubmitRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ProgressItemOut:
    vocab = db.get(Vocabulary, payload.vocabulary_id)
    if vocab is None:
        raise AppError(404, "VOCABULARY_NOT_FOUND", "Không tìm thấy từ vựng này.")

    now = utcnow()
    prog = db.get(LearningProgress, (current_user.id, vocab.id))
    if prog is None:
        prog = LearningProgress(
            user_id=current_user.id,
            vocabulary_id=vocab.id,
            status="learning",
            correct_count=0,
            attempt_count=0,
        )
        db.add(prog)

    prog.attempt_count += 1
    if payload.is_correct:
        prog.correct_count += 1
    new_status, next_at = compute_next_review(prog.correct_count, payload.is_correct)
    prog.status = new_status
    prog.last_review_at = now
    prog.next_review_at = next_at

    db.flush()
    check_and_award_rewards(db, current_user.id)
    db.commit()
    db.refresh(prog)

    return ProgressItemOut(
        vocabulary_id=vocab.id,
        word=vocab.word,
        ipa=vocab.ipa,
        meaning_vi=vocab.meaning_vi,
        topic_id=vocab.topic_id,
        status=prog.status,
        correct_count=prog.correct_count,
        attempt_count=prog.attempt_count,
        last_review_at=prog.last_review_at,
        next_review_at=prog.next_review_at,
    )


# ==============================================================================
# QUIZZES (Server-side grading — 10 pts first-time correct, idempotent)
# ==============================================================================
@router.get("/quizzes/{topic_id}", response_model=QuizStartResponse)
def get_topic_quiz(
    topic_id: int,
    limit: int = Query(default=10, ge=1, le=25),
    vocabulary_id: int | None = Query(default=None),
    question_type: str | None = Query(default=None),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> QuizStartResponse:
    topic = db.get(Topic, topic_id)
    if topic is None:
        raise AppError(404, "TOPIC_NOT_FOUND", "Không tìm thấy chủ đề cho bài trắc nghiệm.")

    stmt = (
        select(Question)
        .options(joinedload(Question.vocabulary))
        .where(Question.topic_id == topic_id)
    )
    if vocabulary_id is not None:
        stmt = stmt.where(Question.vocabulary_id == vocabulary_id)
    if question_type is not None and question_type.strip() and question_type != "all":
        stmt = stmt.where(Question.type == question_type.strip())
    questions = db.scalars(stmt.order_by(Question.id.asc()).limit(limit)).all()
    if not questions:
        raise AppError(404, "NO_QUESTIONS", "Chủ đề này chưa có câu hỏi phù hợp.")

    attempt = QuizAttempt(
        user_id=current_user.id,
        topic_id=topic_id,
        total_questions=len(questions),
    )
    db.add(attempt)
    db.commit()
    db.refresh(attempt)

    return QuizStartResponse(
        attempt_id=attempt.id,
        topic_id=topic.id,
        topic_name_en=topic.name_en,
        topic_name_vi=topic.name_vi,
        questions=[
            QuizQuestionPublicOut(
                id=q.id,
                vocabulary_id=q.vocabulary_id,
                type=q.type,
                prompt=q.prompt,
                options=list(q.options),
                audio_text=q.vocabulary.word
                if q.type == "listening_choice" and q.vocabulary is not None
                else None,
            )
            for q in questions
        ],
    )


@router.post("/quizzes/submit", response_model=QuizSubmitResponse)
def submit_quiz(
    payload: QuizSubmitRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> QuizSubmitResponse:
    now = utcnow()
    attempt: QuizAttempt | None = None
    if payload.attempt_id:
        attempt = db.get(QuizAttempt, payload.attempt_id)
        if attempt is None:
            raise AppError(404, "ATTEMPT_NOT_FOUND", "Không tìm thấy lượt làm bài.")
        if attempt.user_id != current_user.id:
            raise AppError(403, "FORBIDDEN", "Bạn không có quyền nộp bài của người dùng khác.")
        if attempt.completed_at is not None:
            # Idempotent replay: return previously graded result without re-awarding points
            existing_answers = db.scalars(
                select(QuizAnswer)
                .options(joinedload(QuizAnswer.question))
                .where(QuizAnswer.attempt_id == attempt.id)
                .order_by(QuizAnswer.id.asc())
            ).all()
            acc = (
                round((attempt.first_try_correct / attempt.total_questions) * 100.0, 1)
                if attempt.total_questions > 0
                else None
            )
            return QuizSubmitResponse(
                attempt_id=attempt.id,
                topic_id=attempt.topic_id,
                total_questions=attempt.total_questions,
                first_try_correct=attempt.first_try_correct,
                score=attempt.score,
                accuracy_percent=acc,
                feedback=[
                    QuizAnswerFeedbackOut(
                        question_id=a.question_id,
                        vocabulary_id=a.question.vocabulary_id,
                        selected_answer=a.selected_answer,
                        correct_answer=a.question.correct_answer,
                        is_correct=a.is_correct,
                        points_awarded=a.points_awarded,
                        explanation=a.question.explanation,
                    )
                    for a in existing_answers
                ],
            )
    else:
        topic = db.get(Topic, payload.topic_id)
        if topic is None:
            raise AppError(404, "TOPIC_NOT_FOUND", "Chủ đề không tồn tại.")
        attempt = QuizAttempt(
            user_id=current_user.id,
            topic_id=payload.topic_id,
            total_questions=len(payload.answers),
        )
        db.add(attempt)
        db.flush()

    question_ids = [a.question_id for a in payload.answers]
    questions = db.scalars(select(Question).where(Question.id.in_(question_ids))).all()
    q_by_id = {q.id: q for q in questions}

    # Prevent infinite point farming: deduplicate repeated question_id in one submission
    seen_q_ids: set[int] = set()
    prog_cache: dict[int, LearningProgress] = {}
    first_try_correct = 0
    total_score = 0
    feedback: list[QuizAnswerFeedbackOut] = []

    for ans in payload.answers:
        if ans.question_id in seen_q_ids:
            continue
        question = q_by_id.get(ans.question_id)
        if question is None:
            raise AppError(400, "INVALID_QUESTION", f"Câu hỏi #{ans.question_id} không tồn tại.")
        seen_q_ids.add(ans.question_id)

        is_correct = (
            ans.selected_answer.strip().lower()
            == question.correct_answer.strip().lower()
        )
        points = 10 if is_correct else 0
        if is_correct:
            first_try_correct += 1
            total_score += points

        db.add(
            QuizAnswer(
                attempt_id=attempt.id,
                question_id=question.id,
                selected_answer=ans.selected_answer,
                is_correct=is_correct,
                points_awarded=points,
                answered_at=now,
            )
        )

        # Update word learning progress & schedule review for mistakes
        prog = prog_cache.get(question.vocabulary_id)
        if prog is None:
            prog = db.get(LearningProgress, (current_user.id, question.vocabulary_id))
            if prog is None:
                prog = LearningProgress(
                    user_id=current_user.id,
                    vocabulary_id=question.vocabulary_id,
                    status="learning",
                    correct_count=0,
                    attempt_count=0,
                )
                db.add(prog)
            prog_cache[question.vocabulary_id] = prog
        prog.attempt_count += 1
        if is_correct:
            prog.correct_count += 1
        new_status, next_review = compute_next_review(prog.correct_count, is_correct)
        prog.status = new_status
        prog.last_review_at = now
        prog.next_review_at = next_review

        feedback.append(
            QuizAnswerFeedbackOut(
                question_id=question.id,
                vocabulary_id=question.vocabulary_id,
                selected_answer=ans.selected_answer,
                correct_answer=question.correct_answer,
                is_correct=is_correct,
                points_awarded=points,
                explanation=question.explanation,
            )
        )

    attempt.total_questions = len(feedback)
    attempt.first_try_correct = first_try_correct
    attempt.score = total_score
    attempt.completed_at = now

    db.flush()
    check_and_award_rewards(db, current_user.id)
    db.commit()

    accuracy = (
        round((first_try_correct / len(feedback)) * 100.0, 1) if feedback else None
    )
    return QuizSubmitResponse(
        attempt_id=attempt.id,
        topic_id=attempt.topic_id,
        total_questions=len(feedback),
        first_try_correct=first_try_correct,
        score=total_score,
        accuracy_percent=accuracy,
        feedback=feedback,
    )


# ==============================================================================
# SPEECH (TTS & STT — FR06 / FR10)
# ==============================================================================
@router.post("/speech/tts", response_model=TtsResponse)
async def create_tts_audio(
    payload: TtsRequest,
    current_user: User = Depends(get_current_user),
) -> TtsResponse:
    return await synthesize_speech(
        text=payload.text,
        voice=payload.voice,
        rate=payload.rate,
    )


def _normalize_speech_text(text: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9\s]", " ", text.lower())
    return " ".join(cleaned.split())


@router.post("/speech/stt", response_model=SttVerifyResponse)
def verify_spoken_word(
    payload: SttVerifyRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> SttVerifyResponse:
    """FR10: Compares recognized speech transcript against target word.
    Per spec Section 4: never fabricates phonetic pronunciation percentage scores,
    and never stores raw user audio."""
    norm_target = _normalize_speech_text(payload.target_word)
    norm_rec = _normalize_speech_text(payload.recognized_text)

    if not norm_rec:
        return SttVerifyResponse(
            matched=False,
            target_word=payload.target_word,
            recognized_text=payload.recognized_text,
            normalized_recognized="",
            feedback_vi="Hệ thống chưa nghe rõ lời nói. Hãy tìm nơi yên tĩnh hơn và thử nói lại nhé!",
        )

    # Accept exact match, article prefix ("a bottle", "the book"), or simple plural ("books")
    rec_tokens = norm_rec.split()
    target_variants = {
        norm_target,
        f"{norm_target}s",
        f"{norm_target}es",
        f"a {norm_target}",
        f"an {norm_target}",
        f"the {norm_target}",
    }
    matched = (
        norm_rec in target_variants
        or norm_target in rec_tokens
        or f"{norm_target}s" in rec_tokens
        or (len(norm_target.split()) > 1 and norm_target in norm_rec)
    )

    if matched and payload.vocabulary_id is not None:
        vocab = db.get(Vocabulary, payload.vocabulary_id)
        if vocab is not None:
            now = utcnow()
            prog = db.get(LearningProgress, (current_user.id, vocab.id))
            if prog is None:
                db.add(
                    LearningProgress(
                        user_id=current_user.id,
                        vocabulary_id=vocab.id,
                        status="learning",
                        correct_count=1,
                        attempt_count=1,
                        last_review_at=now,
                        next_review_at=now + timedelta(days=1),
                    )
                )
            else:
                prog.attempt_count += 1
                prog.correct_count += 1
                prog.last_review_at = now
            db.commit()

    feedback = (
        f'Tuyệt vời! Hệ thống nhận dạng khớp với từ "{payload.target_word}".'
        if matched
        else f'Hệ thống nhận dạng được "{payload.recognized_text}". Hãy nghe lại từ mẫu "{payload.target_word}" và thử lại hoặc bỏ qua nhé!'
    )
    return SttVerifyResponse(
        matched=matched,
        target_word=payload.target_word,
        recognized_text=payload.recognized_text,
        normalized_recognized=norm_rec,
        feedback_vi=feedback,
    )


# ==============================================================================
# PERSONALIZED RECOMMENDATIONS (FR17) & OFFLINE BUNDLE (SCAN-08)
# ==============================================================================
@router.get("/recommendations", response_model=RecommendationResponse)
def get_recommendations(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> RecommendationResponse:
    now = utcnow()
    progress_rows = db.scalars(
        select(LearningProgress)
        .options(joinedload(LearningProgress.vocabulary).joinedload(Vocabulary.topic))
        .where(LearningProgress.user_id == current_user.id)
    ).all()
    progress_map = {p.vocabulary_id: p for p in progress_rows}

    due_vocabs: list[VocabularyOut] = []
    for p in sorted(
        progress_rows,
        key=lambda x: (
            0 if (x.status == "learning" or x.attempt_count > x.correct_count) else 1,
            x.next_review_at or now,
        ),
    ):
        if p.vocabulary is None:
            continue
        nr = p.next_review_at
        if nr is not None and nr.tzinfo is None:
            nr = nr.replace(tzinfo=timezone.utc)
        if p.status == "learning" or (nr is not None and nr <= now):
            due_vocabs.append(serialize_vocabulary(p.vocabulary, p.status))
        if len(due_vocabs) >= 4:
            break

    # Pick topic with lowest learned percentage
    topics = db.scalars(
        select(Topic)
        .options(joinedload(Topic.vocabularies))
        .order_by(Topic.sort_order.asc())
    ).unique().all()
    suggested_topic: TopicOut | None = None
    best_ratio = 2.0
    for topic in topics:
        vocabs = [v for v in topic.vocabularies if v.verified_by_teacher]
        if not vocabs:
            continue
        learned = sum(
            1
            for v in vocabs
            if v.id in progress_map
            and progress_map[v.id].status in ("learned", "mastered")
        )
        ratio = learned / len(vocabs)
        if ratio < best_ratio:
            best_ratio = ratio
            suggested_topic = TopicOut(
                id=topic.id,
                slug=topic.slug,
                name_en=topic.name_en,
                name_vi=topic.name_vi,
                description=topic.description,
                icon_name=topic.icon_name,
                sort_order=topic.sort_order,
                vocabulary_count=len(vocabs),
                scannable_count=sum(1 for v in vocabs if v.is_scannable),
                learned_count=learned,
            )

    # Suggest up to 3 scannable words not yet learned
    scannable_all = db.scalars(
        select(Vocabulary)
        .options(joinedload(Vocabulary.topic))
        .where(
            Vocabulary.verified_by_teacher.is_(True),
            Vocabulary.is_scannable.is_(True),
        )
        .order_by(Vocabulary.topic_id.asc(), Vocabulary.id.asc())
    ).all()
    scannable_suggestions = [
        serialize_vocabulary(v, progress_map[v.id].status if v.id in progress_map else None)
        for v in scannable_all
        if v.id not in progress_map or progress_map[v.id].status == "learning"
    ][:3]

    if due_vocabs:
        reason = f"Bạn có {len(due_vocabs)} từ cần ôn lại để nhớ lâu hơn, kèm gợi ý quét vật thể mới hôm nay!"
    elif suggested_topic is not None:
        reason = f'Chủ đề "{suggested_topic.name_en}" ({suggested_topic.name_vi}) đang có nhiều từ mới nhất để khám phá!'
    else:
        reason = "Hãy dùng Camera YOLO quét các đồ vật quanh em để học thêm từ vựng lớp 6!"

    return RecommendationResponse(
        reason_vi=reason,
        due_review_words=due_vocabs,
        suggested_topic=suggested_topic,
        scannable_suggestions=scannable_suggestions,
    )


@router.get("/offline-bundle", response_model=OfflineBundleResponse)
def get_offline_bundle(
    model_id: str = Query(default="yolo11n-coco"),
    current_user: User | None = Depends(get_optional_user),
    db: Session = Depends(get_db),
) -> OfflineBundleResponse:
    """Provides full curriculum + YOLO label mappings for SCAN-08 offline scanning."""
    topics = list_topics(current_user=current_user, db=db)
    vocabs_orm = db.scalars(
        select(Vocabulary)
        .options(joinedload(Vocabulary.topic))
        .where(Vocabulary.verified_by_teacher.is_(True))
        .order_by(Vocabulary.topic_id.asc(), Vocabulary.word.asc())
    ).all()
    progress_map = build_user_progress_map(db, current_user.id if current_user else None)
    vocabs = [serialize_vocabulary(v, progress_map.get(v.id)) for v in vocabs_orm]

    mappings_orm = db.scalars(
        select(DetectionLabel).where(
            DetectionLabel.model_id == model_id,
            DetectionLabel.verified_by_teacher.is_(True),
            DetectionLabel.vocabulary_id.is_not(None),
        )
    ).all()
    label_mappings = {
        m.model_label.lower(): m.vocabulary_id
        for m in mappings_orm
        if m.vocabulary_id is not None
    }
    return OfflineBundleResponse(
        version="3.0.0",
        model_id=model_id,
        topics=topics,
        vocabularies=vocabs,
        label_mappings=label_mappings,
    )


# ==============================================================================
# MISSIONS & REWARDS (P1)
# ==============================================================================
@router.get("/missions", response_model=list[MissionOut])
def list_missions(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[MissionOut]:
    missions = db.scalars(
        select(Mission).options(joinedload(Mission.vocabulary)).order_by(Mission.id.asc())
    ).all()
    completed_rows = db.scalars(
        select(UserMission).where(UserMission.user_id == current_user.id)
    ).all()
    completed_map = {um.mission_id: um for um in completed_rows}

    return [
        MissionOut(
            id=m.id,
            code=m.code,
            title_en=m.title_en,
            title_vi=m.title_vi,
            target_label=m.target_label,
            vocabulary_id=m.vocabulary_id,
            word=m.vocabulary.word if m.vocabulary else None,
            min_confidence=m.min_confidence,
            required_frames=m.required_frames,
            reward_points=m.reward_points,
            completed=m.id in completed_map,
            completed_at=completed_map[m.id].completed_at if m.id in completed_map else None,
        )
        for m in missions
    ]


@router.post("/missions/{mission_id}/complete", response_model=MissionOut)
def complete_mission(
    mission_id: int,
    payload: MissionCompleteRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MissionOut:
    mission = (
        db.query(Mission)
        .options(joinedload(Mission.vocabulary))
        .filter(Mission.id == mission_id)
        .first()
    )
    if mission is None:
        raise AppError(404, "MISSION_NOT_FOUND", "Không tìm thấy nhiệm vụ này.")

    if payload.detected_label.strip().lower() != mission.target_label.strip().lower():
        raise AppError(
            400,
            "MISSION_LABEL_MISMATCH",
            f'Vật thể chưa khớp nhiệm vụ "{mission.title_en}". Hãy tìm đúng vật thể nhé!',
        )
    if payload.confidence < mission.min_confidence:
        raise AppError(
            400,
            "MISSION_LOW_CONFIDENCE",
            "Độ tin cậy nhận diện chưa đủ cao. Hãy đưa camera lại gần và đủ ánh sáng hơn.",
        )
    if payload.consecutive_frames < mission.required_frames:
        raise AppError(
            400,
            "MISSION_UNSTABLE_DETECTION",
            f"Cần giữ camera ổn định ít nhất {mission.required_frames} khung hình liên tiếp.",
        )

    existing = db.scalar(
        select(UserMission).where(
            UserMission.user_id == current_user.id,
            UserMission.mission_id == mission.id,
        )
    )
    now = utcnow()
    if existing is None:
        existing = UserMission(
            user_id=current_user.id,
            mission_id=mission.id,
            completed_at=now,
            best_confidence=payload.confidence,
        )
        db.add(existing)
    else:
        existing.best_confidence = max(existing.best_confidence, payload.confidence)

    db.flush()
    check_and_award_rewards(db, current_user.id)
    db.commit()
    db.refresh(existing)

    return MissionOut(
        id=mission.id,
        code=mission.code,
        title_en=mission.title_en,
        title_vi=mission.title_vi,
        target_label=mission.target_label,
        vocabulary_id=mission.vocabulary_id,
        word=mission.vocabulary.word if mission.vocabulary else None,
        min_confidence=mission.min_confidence,
        required_frames=mission.required_frames,
        reward_points=mission.reward_points,
        completed=True,
        completed_at=existing.completed_at,
    )


@router.get("/rewards", response_model=list[RewardOut])
def list_rewards(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[RewardOut]:
    rewards = db.scalars(select(Reward).order_by(Reward.id.asc())).all()
    earned_rows = db.scalars(
        select(UserReward).where(UserReward.user_id == current_user.id)
    ).all()
    earned_map = {ur.reward_id: ur for ur in earned_rows}

    return [
        RewardOut(
            id=r.id,
            code=r.code,
            name_vi=r.name_vi,
            description=r.description,
            icon=r.icon,
            earned=r.id in earned_map,
            awarded_at=earned_map[r.id].awarded_at if r.id in earned_map else None,
        )
        for r in rewards
    ]


# ==============================================================================
# ADMIN VOCABULARY MANAGEMENT
# ==============================================================================
@router.post("/admin/vocabulary", response_model=VocabularyOut, status_code=status.HTTP_201_CREATED)
def admin_create_vocabulary(
    payload: VocabularyCreateRequest,
    _admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> VocabularyOut:
    topic = db.get(Topic, payload.topic_id)
    if topic is None:
        raise AppError(404, "TOPIC_NOT_FOUND", "Chủ đề không tồn tại.")

    vocab = Vocabulary(
        topic_id=payload.topic_id,
        word=payload.word.strip(),
        ipa=payload.ipa.strip(),
        part_of_speech=payload.part_of_speech.strip(),
        meaning_vi=payload.meaning_vi.strip(),
        example_en=payload.example_en.strip(),
        example_vi=payload.example_vi.strip(),
        image_uri=payload.image_uri,
        is_scannable=payload.is_scannable or len(payload.model_labels) > 0,
        verified_by_teacher=True,
    )
    db.add(vocab)
    db.flush()

    for raw_label in payload.model_labels:
        norm = raw_label.strip().lower()
        if not norm:
            continue
        existing = db.scalar(
            select(DetectionLabel).where(
                DetectionLabel.model_id == "yolo11n-coco",
                DetectionLabel.model_label == norm,
            )
        )
        if existing is None:
            db.add(
                DetectionLabel(
                    model_id="yolo11n-coco",
                    model_label=norm,
                    vocabulary_id=vocab.id,
                    verified_by_teacher=True,
                )
            )
        else:
            existing.vocabulary_id = vocab.id

    db.commit()
    db.refresh(vocab)
    vocab.topic = topic
    return serialize_vocabulary(vocab)


@router.patch("/admin/vocabulary/{vocab_id}", response_model=VocabularyOut)
def admin_update_vocabulary(
    vocab_id: int,
    payload: VocabularyUpdateRequest,
    _admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> VocabularyOut:
    vocab = (
        db.query(Vocabulary)
        .options(joinedload(Vocabulary.topic))
        .filter(Vocabulary.id == vocab_id)
        .first()
    )
    if vocab is None:
        raise AppError(404, "VOCABULARY_NOT_FOUND", "Không tìm thấy từ vựng.")

    for field, value in payload.model_dump(exclude_none=True).items():
        setattr(vocab, field, value)

    db.commit()
    db.refresh(vocab)
    return serialize_vocabulary(vocab)


@router.delete("/admin/vocabulary/{vocab_id}", status_code=status.HTTP_204_NO_CONTENT)
def admin_delete_vocabulary(
    vocab_id: int,
    _admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> Response:
    vocab = db.get(Vocabulary, vocab_id)
    if vocab is None:
        raise AppError(404, "VOCABULARY_NOT_FOUND", "Không tìm thấy từ vựng.")
    db.delete(vocab)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get("/admin/stats", response_model=AdminStatsResponse)
def admin_dashboard_stats(
    _admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> AdminStatsResponse:
    total_students = (
        db.scalar(select(func.count(User.id)).where(User.role == "student")) or 0
    )
    total_vocabularies = db.scalar(select(func.count(Vocabulary.id))) or 0
    total_scans = db.scalar(select(func.count(ScanHistory.id))) or 0
    total_completed_quizzes = (
        db.scalar(
            select(func.count(QuizAttempt.id)).where(
                QuizAttempt.completed_at.is_not(None)
            )
        )
        or 0
    )
    verified_label_mappings = (
        db.scalar(
            select(func.count(DetectionLabel.id)).where(
                DetectionLabel.model_id == "yolo11n-coco",
                DetectionLabel.verified_by_teacher.is_(True),
                DetectionLabel.vocabulary_id.is_not(None),
            )
        )
        or 0
    )

    topics = db.scalars(
        select(Topic)
        .options(joinedload(Topic.vocabularies))
        .order_by(Topic.sort_order.asc())
    ).unique().all()

    learned_rows = db.scalars(
        select(LearningProgress).where(
            LearningProgress.status.in_(["learned", "mastered"])
        )
    ).all()
    vocab_topic_map = {v.id: t.id for t in topics for v in t.vocabularies}
    learned_by_topic: dict[int, int] = {}
    for lp in learned_rows:
        tid = vocab_topic_map.get(lp.vocabulary_id)
        if tid is not None:
            learned_by_topic[tid] = learned_by_topic.get(tid, 0) + 1

    topic_stats = [
        AdminTopicStatOut(
            topic_id=t.id,
            name_en=t.name_en,
            name_vi=t.name_vi,
            vocabulary_count=len(t.vocabularies),
            learned_entries=learned_by_topic.get(t.id, 0),
        )
        for t in topics
    ]

    all_progress = db.scalars(
        select(LearningProgress).options(joinedload(LearningProgress.vocabulary))
    ).all()
    agg: dict[int, list] = {}
    for lp in all_progress:
        if lp.vocabulary is None:
            continue
        if lp.vocabulary_id not in agg:
            agg[lp.vocabulary_id] = [lp.vocabulary, 0, 0]
        agg[lp.vocabulary_id][1] += lp.attempt_count
        agg[lp.vocabulary_id][2] += lp.correct_count

    hardest: list[AdminHardWordOut] = []
    for vid, (vocab, attempts, corrects) in agg.items():
        misses = max(0, attempts - corrects)
        if misses > 0:
            hardest.append(
                AdminHardWordOut(
                    vocabulary_id=vid,
                    word=vocab.word,
                    meaning_vi=vocab.meaning_vi,
                    attempt_count=attempts,
                    correct_count=corrects,
                    miss_count=misses,
                )
            )
    hardest.sort(key=lambda x: (-x.miss_count, -x.attempt_count))

    return AdminStatsResponse(
        total_students=total_students,
        total_vocabularies=total_vocabularies,
        total_scans=total_scans,
        total_completed_quizzes=total_completed_quizzes,
        verified_label_mappings=verified_label_mappings,
        topic_stats=topic_stats,
        hardest_words=hardest[:8],
    )


@router.get("/admin/detection-labels", response_model=list[AdminDetectionLabelOut])
def admin_list_detection_labels(
    model_id: str = Query(default="yolo11n-coco"),
    _admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> list[AdminDetectionLabelOut]:
    rows = db.scalars(
        select(DetectionLabel)
        .options(joinedload(DetectionLabel.vocabulary))
        .where(DetectionLabel.model_id == model_id)
        .order_by(DetectionLabel.model_label.asc())
    ).all()
    return [
        AdminDetectionLabelOut(
            id=r.id,
            model_id=r.model_id,
            model_label=r.model_label,
            vocabulary_id=r.vocabulary_id,
            word=r.vocabulary.word if r.vocabulary else None,
            meaning_vi=r.vocabulary.meaning_vi if r.vocabulary else None,
            verified_by_teacher=r.verified_by_teacher,
        )
        for r in rows
    ]


@router.patch("/admin/detection-labels/{label_id}", response_model=AdminDetectionLabelOut)
def admin_update_detection_label(
    label_id: int,
    payload: AdminDetectionLabelUpdate,
    _admin: User = Depends(require_admin),
    db: Session = Depends(get_db),
) -> AdminDetectionLabelOut:
    row = (
        db.query(DetectionLabel)
        .options(joinedload(DetectionLabel.vocabulary))
        .filter(DetectionLabel.id == label_id)
        .first()
    )
    if row is None:
        raise AppError(404, "LABEL_NOT_FOUND", "Không tìm thấy ánh xạ nhãn AI này.")

    fields = payload.model_dump(exclude_unset=True)
    if "vocabulary_id" in fields:
        vid = fields["vocabulary_id"]
        if vid is not None and db.get(Vocabulary, vid) is None:
            raise AppError(404, "VOCABULARY_NOT_FOUND", "Từ vựng đích không tồn tại.")
        row.vocabulary_id = vid
    if "verified_by_teacher" in fields and fields["verified_by_teacher"] is not None:
        row.verified_by_teacher = fields["verified_by_teacher"]

    db.commit()
    db.refresh(row)
    vocab = db.get(Vocabulary, row.vocabulary_id) if row.vocabulary_id else None
    return AdminDetectionLabelOut(
        id=row.id,
        model_id=row.model_id,
        model_label=row.model_label,
        vocabulary_id=row.vocabulary_id,
        word=vocab.word if vocab else None,
        meaning_vi=vocab.meaning_vi if vocab else None,
        verified_by_teacher=row.verified_by_teacher,
    )
