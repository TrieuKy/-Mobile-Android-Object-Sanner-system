import io
from collections.abc import Generator

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from sqlalchemy import create_engine, event
from sqlalchemy.orm import Session, sessionmaker
from sqlalchemy.pool import StaticPool

from app.ai.detector import (
    DetectionOutput,
    RawDetection,
    set_detector_for_tests,
    validate_and_load_image,
)
from app.core.config import get_settings
from app.database.base import Base
from app.database.seed_grade6 import seed_database
from app.database.session import get_db
from app.main import create_app


class FakeYoloDetector:
    """Deterministic detector for fast, offline CI/API testing."""

    def __init__(self, preset: list[RawDetection] | None = None) -> None:
        self.preset = preset
        self._max_bytes = get_settings().max_upload_image_bytes

    @property
    def model_id(self) -> str:
        return "yolo11n-coco"

    def get_labels(self) -> list[str]:
        return ["bottle", "book", "chair", "dining table", "wine glass"]

    def detect(
        self,
        image_bytes: bytes,
        confidence_threshold: float | None = None,
        iou_threshold: float | None = None,
    ) -> DetectionOutput:
        image = validate_and_load_image(image_bytes, self._max_bytes)
        w, h = image.size
        conf_th = 0.45 if confidence_threshold is None else confidence_threshold
        raw = (
            self.preset
            if self.preset is not None
            else [
                RawDetection(
                    class_id=39,
                    label="bottle",
                    confidence=0.93,
                    bbox_xyxy=[20.0, 20.0, 120.0, 180.0],
                    bbox_norm=[20.0 / w, 20.0 / h, 120.0 / w, 180.0 / h],
                ),
                RawDetection(
                    class_id=73,
                    label="book",
                    confidence=0.88,
                    bbox_xyxy=[140.0, 30.0, 260.0, 190.0],
                    bbox_norm=[140.0 / w, 30.0 / h, 260.0 / w, 190.0 / h],
                ),
                RawDetection(
                    class_id=60,
                    label="dining table",
                    confidence=0.72,
                    bbox_xyxy=[10.0, 150.0, 300.0, 230.0],
                    bbox_norm=[10.0 / w, 150.0 / h, 300.0 / w, 230.0 / h],
                ),
                RawDetection(
                    class_id=40,
                    label="wine glass",
                    confidence=0.61,
                    bbox_xyxy=[260.0, 40.0, 310.0, 140.0],
                    bbox_norm=[260.0 / w, 40.0 / h, 310.0 / w, 140.0 / h],
                ),
            ]
        )
        filtered = [d for d in raw if d.confidence >= conf_th]
        return DetectionOutput(
            model_id=self.model_id,
            image_width=w,
            image_height=h,
            latency_ms=12.5,
            detections=filtered,
        )


def make_test_jpeg_bytes(width: int = 320, height: int = 240) -> bytes:
    img = Image.new("RGB", (width, height), color=(120, 180, 220))
    buf = io.BytesIO()
    img.save(buf, format="JPEG")
    return buf.getvalue()


@pytest.fixture()
def client() -> Generator[TestClient, None, None]:
    engine = create_engine(
        "sqlite://",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )

    @event.listens_for(engine, "connect")
    def _enable_fk(dbapi_connection, _connection_record) -> None:
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.close()

    Base.metadata.create_all(bind=engine)
    TestingSessionLocal = sessionmaker(bind=engine, autoflush=False, autocommit=False)

    seed_db = TestingSessionLocal()
    try:
        seed_database(seed_db)
    finally:
        seed_db.close()

    def _override_get_db() -> Generator[Session, None, None]:
        db = TestingSessionLocal()
        try:
            yield db
        finally:
            db.close()

    set_detector_for_tests(FakeYoloDetector())
    app = create_app(auto_init_db=False)
    app.dependency_overrides[get_db] = _override_get_db

    with TestClient(app) as test_client:
        yield test_client

    set_detector_for_tests(None)
    Base.metadata.drop_all(bind=engine)
