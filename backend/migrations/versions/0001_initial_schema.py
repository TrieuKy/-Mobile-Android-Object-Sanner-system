"""initial schema for English Vision 6 v3.0

Revision ID: 0001_initial_schema
Revises:
Create Date: 2026-12-19
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa

revision: str = "0001_initial_schema"
down_revision: Union[str, None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "users",
        sa.Column("id", sa.String(length=36), primary_key=True),
        sa.Column("username", sa.String(length=64), nullable=False, unique=True),
        sa.Column("password_hash", sa.String(length=255), nullable=False),
        sa.Column("role", sa.String(length=20), nullable=False, server_default="student"),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_users_username", "users", ["username"], unique=True)

    op.create_table(
        "user_settings",
        sa.Column("user_id", sa.String(length=36), sa.ForeignKey("users.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("locale", sa.String(length=16), nullable=False, server_default="vi-VN"),
        sa.Column("speech_rate", sa.Float(), nullable=False, server_default="0.9"),
        sa.Column("voice", sa.String(length=64), nullable=False, server_default="en-US"),
        sa.Column("daily_goal", sa.Integer(), nullable=False, server_default="10"),
        sa.Column("confidence_threshold", sa.Float(), nullable=False, server_default="0.45"),
    )

    op.create_table(
        "refresh_tokens",
        sa.Column("id", sa.String(length=36), primary_key=True),
        sa.Column("user_id", sa.String(length=36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("token_hash", sa.String(length=64), nullable=False, unique=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_refresh_tokens_user_id", "refresh_tokens", ["user_id"])
    op.create_index("ix_refresh_tokens_token_hash", "refresh_tokens", ["token_hash"], unique=True)

    op.create_table(
        "topics",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("slug", sa.String(length=64), nullable=False, unique=True),
        sa.Column("name_en", sa.String(length=120), nullable=False),
        sa.Column("name_vi", sa.String(length=120), nullable=False),
        sa.Column("description", sa.Text(), nullable=False, server_default=""),
        sa.Column("icon_name", sa.String(length=64), nullable=False, server_default="school"),
        sa.Column("sort_order", sa.Integer(), nullable=False, server_default="0"),
    )

    op.create_table(
        "vocabularies",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("topic_id", sa.Integer(), sa.ForeignKey("topics.id", ondelete="CASCADE"), nullable=False),
        sa.Column("word", sa.String(length=100), nullable=False),
        sa.Column("ipa", sa.String(length=100), nullable=False),
        sa.Column("part_of_speech", sa.String(length=32), nullable=False, server_default="noun"),
        sa.Column("meaning_vi", sa.String(length=200), nullable=False),
        sa.Column("example_en", sa.Text(), nullable=False),
        sa.Column("example_vi", sa.Text(), nullable=False),
        sa.Column("image_uri", sa.String(length=255), nullable=True),
        sa.Column("audio_uri", sa.String(length=255), nullable=True),
        sa.Column("level", sa.String(length=16), nullable=False, server_default="grade_6"),
        sa.Column("is_scannable", sa.Boolean(), nullable=False, server_default=sa.text("false")),
        sa.Column("verified_by_teacher", sa.Boolean(), nullable=False, server_default=sa.text("true")),
    )
    op.create_index("ix_vocabularies_topic_id", "vocabularies", ["topic_id"])
    op.create_index("ix_vocabularies_word", "vocabularies", ["word"])

    op.create_table(
        "ai_models",
        sa.Column("model_id", sa.String(length=64), primary_key=True),
        sa.Column("display_name", sa.String(length=120), nullable=False),
        sa.Column("version", sa.String(length=32), nullable=False),
        sa.Column("runtime", sa.String(length=64), nullable=False),
        sa.Column("input_size", sa.String(length=32), nullable=False, server_default="640x640"),
        sa.Column("license", sa.String(length=255), nullable=False, server_default=""),
        sa.Column("default_conf", sa.Float(), nullable=False, server_default="0.45"),
        sa.Column("default_iou", sa.Float(), nullable=False, server_default="0.50"),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.text("true")),
    )

    op.create_table(
        "detection_labels",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("model_id", sa.String(length=64), sa.ForeignKey("ai_models.model_id", ondelete="CASCADE"), nullable=False),
        sa.Column("model_label", sa.String(length=100), nullable=False),
        sa.Column("vocabulary_id", sa.Integer(), sa.ForeignKey("vocabularies.id", ondelete="SET NULL"), nullable=True),
        sa.Column("verified_by_teacher", sa.Boolean(), nullable=False, server_default=sa.text("true")),
        sa.UniqueConstraint("model_id", "model_label", name="uq_model_label"),
    )

    op.create_table(
        "questions",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("topic_id", sa.Integer(), sa.ForeignKey("topics.id", ondelete="CASCADE"), nullable=False),
        sa.Column("vocabulary_id", sa.Integer(), sa.ForeignKey("vocabularies.id", ondelete="CASCADE"), nullable=False),
        sa.Column("type", sa.String(length=32), nullable=False, server_default="meaning_choice"),
        sa.Column("prompt", sa.Text(), nullable=False),
        sa.Column("options", sa.JSON(), nullable=False),
        sa.Column("correct_answer", sa.String(length=200), nullable=False),
        sa.Column("explanation", sa.Text(), nullable=False, server_default=""),
    )

    op.create_table(
        "learning_progress",
        sa.Column("user_id", sa.String(length=36), sa.ForeignKey("users.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("vocabulary_id", sa.Integer(), sa.ForeignKey("vocabularies.id", ondelete="CASCADE"), primary_key=True),
        sa.Column("status", sa.String(length=20), nullable=False, server_default="learning"),
        sa.Column("correct_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("attempt_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("last_review_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("next_review_at", sa.DateTime(timezone=True), nullable=True),
    )

    op.create_table(
        "scan_history",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("user_id", sa.String(length=36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("model_id", sa.String(length=64), nullable=False, server_default="yolo11n-coco"),
        sa.Column("scan_mode", sa.String(length=32), nullable=False, server_default="SCAN-01"),
        sa.Column("vocabulary_id", sa.Integer(), sa.ForeignKey("vocabularies.id", ondelete="SET NULL"), nullable=True),
        sa.Column("raw_label", sa.String(length=100), nullable=False),
        sa.Column("confidence", sa.Float(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )

    op.create_table(
        "quiz_attempts",
        sa.Column("id", sa.String(length=36), primary_key=True),
        sa.Column("user_id", sa.String(length=36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("topic_id", sa.Integer(), sa.ForeignKey("topics.id", ondelete="CASCADE"), nullable=False),
        sa.Column("started_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("completed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("score", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("total_questions", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("first_try_correct", sa.Integer(), nullable=False, server_default="0"),
    )

    op.create_table(
        "quiz_answers",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("attempt_id", sa.String(length=36), sa.ForeignKey("quiz_attempts.id", ondelete="CASCADE"), nullable=False),
        sa.Column("question_id", sa.Integer(), sa.ForeignKey("questions.id", ondelete="CASCADE"), nullable=False),
        sa.Column("selected_answer", sa.String(length=200), nullable=False),
        sa.Column("is_correct", sa.Boolean(), nullable=False),
        sa.Column("points_awarded", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("answered_at", sa.DateTime(timezone=True), nullable=False),
    )

    op.create_table(
        "missions",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("code", sa.String(length=64), nullable=False, unique=True),
        sa.Column("title_en", sa.String(length=160), nullable=False),
        sa.Column("title_vi", sa.String(length=160), nullable=False),
        sa.Column("target_label", sa.String(length=100), nullable=False),
        sa.Column("vocabulary_id", sa.Integer(), sa.ForeignKey("vocabularies.id", ondelete="SET NULL"), nullable=True),
        sa.Column("min_confidence", sa.Float(), nullable=False, server_default="0.55"),
        sa.Column("required_frames", sa.Integer(), nullable=False, server_default="2"),
        sa.Column("reward_points", sa.Integer(), nullable=False, server_default="20"),
    )

    op.create_table(
        "user_missions",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("user_id", sa.String(length=36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("mission_id", sa.Integer(), sa.ForeignKey("missions.id", ondelete="CASCADE"), nullable=False),
        sa.Column("completed_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("best_confidence", sa.Float(), nullable=False, server_default="0.0"),
        sa.UniqueConstraint("user_id", "mission_id", name="uq_user_mission"),
    )

    op.create_table(
        "rewards",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("code", sa.String(length=64), nullable=False, unique=True),
        sa.Column("name_vi", sa.String(length=120), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("icon", sa.String(length=64), nullable=False, server_default="star"),
    )

    op.create_table(
        "user_rewards",
        sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
        sa.Column("user_id", sa.String(length=36), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False),
        sa.Column("reward_id", sa.Integer(), sa.ForeignKey("rewards.id", ondelete="CASCADE"), nullable=False),
        sa.Column("awarded_at", sa.DateTime(timezone=True), nullable=False),
        sa.UniqueConstraint("user_id", "reward_id", name="uq_user_reward"),
    )


def downgrade() -> None:
    for table in [
        "user_rewards",
        "rewards",
        "user_missions",
        "missions",
        "quiz_answers",
        "quiz_attempts",
        "scan_history",
        "learning_progress",
        "questions",
        "detection_labels",
        "ai_models",
        "vocabularies",
        "topics",
        "refresh_tokens",
        "user_settings",
        "users",
    ]:
        op.drop_table(table)
