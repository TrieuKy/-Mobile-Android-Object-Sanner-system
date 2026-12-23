from __future__ import annotations

import io
import json
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Protocol

from PIL import Image, ImageOps, UnidentifiedImageError

from app.core.config import get_settings
from app.core.exceptions import AppError

ALLOWED_IMAGE_FORMATS = {"JPEG", "PNG", "WEBP"}


@dataclass(frozen=True)
class RawDetection:
    class_id: int
    label: str
    confidence: float
    bbox_xyxy: list[float]  # [x1, y1, x2, y2] in pixel space
    bbox_norm: list[float]  # [x1, y1, x2, y2] normalized 0..1


@dataclass(frozen=True)
class DetectionOutput:
    model_id: str
    image_width: int
    image_height: int
    latency_ms: float
    detections: list[RawDetection]


class DetectorProtocol(Protocol):
    @property
    def model_id(self) -> str: ...

    def get_labels(self) -> list[str]: ...

    def detect(
        self,
        image_bytes: bytes,
        confidence_threshold: float | None = None,
        iou_threshold: float | None = None,
    ) -> DetectionOutput: ...


def validate_and_load_image(image_bytes: bytes, max_bytes: int) -> Image.Image:
    if not image_bytes:
        raise AppError(400, "EMPTY_IMAGE", "Tệp ảnh trống. Vui lòng chụp lại.")
    if len(image_bytes) > max_bytes:
        max_mb = max_bytes / (1024 * 1024)
        raise AppError(
            413,
            "IMAGE_TOO_LARGE",
            f"Ảnh vượt quá dung lượng cho phép ({max_mb:.1f} MB).",
        )

    try:
        with Image.open(io.BytesIO(image_bytes)) as probe:
            fmt = (probe.format or "").upper()
            if fmt not in ALLOWED_IMAGE_FORMATS:
                raise AppError(
                    400,
                    "UNSUPPORTED_IMAGE_FORMAT",
                    "Chỉ hỗ trợ định dạng ảnh JPEG, PNG hoặc WEBP.",
                )
            probe.verify()

        image = Image.open(io.BytesIO(image_bytes))
        image = ImageOps.exif_transpose(image)
        if image.mode != "RGB":
            image = image.convert("RGB")
        if image.width < 16 or image.height < 16:
            raise AppError(400, "INVALID_IMAGE_DIMENSIONS", "Kích thước ảnh quá nhỏ để nhận diện.")
        return image
    except AppError:
        raise
    except (UnidentifiedImageError, OSError, ValueError) as exc:
        raise AppError(
            400,
            "INVALID_IMAGE",
            "Tệp gửi lên không phải ảnh hợp lệ hoặc bị hỏng.",
        ) from exc


class YoloDetector:
    """Server-side Ultralytics YOLO detector with lazy thread-safe initialization."""

    def __init__(self, model_id: str | None = None, model_path: str | None = None) -> None:
        settings = get_settings()
        self._model_id = model_id or settings.yolo_model_id
        self._model_path = model_path or settings.yolo_model_path
        self._default_conf = settings.default_confidence_threshold
        self._default_iou = settings.default_iou_threshold
        self._max_bytes = settings.max_upload_image_bytes
        self._model = None
        self._lock = threading.Lock()
        self._labels: list[str] = []

    @property
    def model_id(self) -> str:
        return self._model_id

    def _ensure_loaded(self):
        if self._model is not None:
            return self._model
        with self._lock:
            if self._model is not None:
                return self._model
            try:
                from ultralytics import YOLO
            except ImportError as exc:
                raise AppError(
                    503,
                    "AI_RUNTIME_UNAVAILABLE",
                    "Dịch vụ AI YOLO chưa sẵn sàng trên máy chủ (chưa cài đặt ultralytics).",
                ) from exc

            weights_path = Path(self._model_path)
            # If local file doesn't exist yet, pass basename so Ultralytics auto-downloads to ai_models/
            weights_path.parent.mkdir(parents=True, exist_ok=True)
            target = str(weights_path) if weights_path.exists() else str(weights_path)
            try:
                self._model = YOLO(target)
                names = getattr(self._model, "names", {})
                if isinstance(names, dict):
                    self._labels = [str(names[k]) for k in sorted(names.keys())]
                elif isinstance(names, list):
                    self._labels = [str(x) for x in names]
            except Exception as exc:
                raise AppError(
                    503,
                    "AI_MODEL_LOAD_FAILED",
                    "Không thể tải mô hình nhận diện YOLO. Vui lòng thử lại sau.",
                ) from exc
            return self._model

    def get_labels(self) -> list[str]:
        if self._labels:
            return list(self._labels)
        return []

    def detect(
        self,
        image_bytes: bytes,
        confidence_threshold: float | None = None,
        iou_threshold: float | None = None,
    ) -> DetectionOutput:
        image = validate_and_load_image(image_bytes, self._max_bytes)
        width, height = image.size

        conf = self._default_conf if confidence_threshold is None else confidence_threshold
        iou = self._default_iou if iou_threshold is None else iou_threshold
        if not (0.05 <= conf <= 0.99):
            raise AppError(422, "INVALID_THRESHOLD", "Ngưỡng tin cậy phải nằm trong khoảng 0.05 đến 0.99.")
        if not (0.10 <= iou <= 0.95):
            raise AppError(422, "INVALID_IOU", "Ngưỡng IoU NMS phải nằm trong khoảng 0.10 đến 0.95.")

        model = self._ensure_loaded()
        started = time.perf_counter()
        try:
            results = model.predict(
                source=image,
                conf=conf,
                iou=iou,
                max_det=20,
                verbose=False,
            )
        except Exception as exc:
            raise AppError(
                503,
                "AI_INFERENCE_FAILED",
                "Không thể phân tích ảnh lúc này. Vui lòng thử lại.",
            ) from exc

        latency_ms = round((time.perf_counter() - started) * 1000.0, 2)
        detections: list[RawDetection] = []

        if results:
            res = results[0]
            names = getattr(res, "names", getattr(model, "names", {}))
            boxes = getattr(res, "boxes", None)
            if boxes is not None and len(boxes) > 0:
                xyxy_list = boxes.xyxy.tolist()
                conf_list = boxes.conf.tolist()
                cls_list = boxes.cls.tolist()
                for coords, score, cls_idx in zip(xyxy_list, conf_list, cls_list):
                    class_id = int(cls_idx)
                    label = (
                        str(names[class_id])
                        if isinstance(names, dict) and class_id in names
                        else (str(names[class_id]) if isinstance(names, list) and class_id < len(names) else f"class_{class_id}")
                    )
                    x1 = max(0.0, min(float(coords[0]), float(width)))
                    y1 = max(0.0, min(float(coords[1]), float(height)))
                    x2 = max(0.0, min(float(coords[2]), float(width)))
                    y2 = max(0.0, min(float(coords[3]), float(height)))
                    if x2 <= x1 or y2 <= y1:
                        continue
                    detections.append(
                        RawDetection(
                            class_id=class_id,
                            label=label.strip().lower(),
                            confidence=round(float(score), 4),
                            bbox_xyxy=[round(x1, 2), round(y1, 2), round(x2, 2), round(y2, 2)],
                            bbox_norm=[
                                round(x1 / width, 5),
                                round(y1 / height, 5),
                                round(x2 / width, 5),
                                round(y2 / height, 5),
                            ],
                        )
                    )

        detections.sort(key=lambda d: d.confidence, reverse=True)
        return DetectionOutput(
            model_id=self._model_id,
            image_width=width,
            image_height=height,
            latency_ms=latency_ms,
            detections=detections,
        )


def load_manifest() -> dict:
    settings = get_settings()
    path = settings.manifest_path
    if path.exists():
        try:
            return json.loads(path.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {"primary_model_id": settings.yolo_model_id, "models": []}


_detector_instance: DetectorProtocol | None = None


def get_detector() -> DetectorProtocol:
    global _detector_instance
    if _detector_instance is None:
        _detector_instance = YoloDetector()
    return _detector_instance


def set_detector_for_tests(detector: DetectorProtocol | None) -> None:
    global _detector_instance
    _detector_instance = detector
