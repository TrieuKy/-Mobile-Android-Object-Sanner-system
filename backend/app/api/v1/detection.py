from fastapi import APIRouter, Depends, File, Form, UploadFile
from sqlalchemy import select
from sqlalchemy.orm import Session, joinedload

from app.ai.detector import DetectorProtocol, get_detector
from app.api.deps import get_current_user, get_optional_user
from app.core.config import get_settings
from app.core.exceptions import AppError
from app.database.session import get_db
from app.models.entities import AIModel, User
from app.schemas.dto import (
    AIModelOut,
    BatchDetectionResponse,
    DetectionItemOut,
    DetectionResponse,
    VocabularyResolveRequest,
    VocabularyResolveResponse,
)
from app.services.curriculum import resolve_labels_to_vocabulary

router = APIRouter(tags=["AI Detection & Models"])


@router.get("/models", response_model=list[AIModelOut])
def list_models(db: Session = Depends(get_db)) -> list[AIModelOut]:
    models = db.scalars(
        select(AIModel)
        .options(joinedload(AIModel.labels))
        .where(AIModel.is_active.is_(True))
    ).unique().all()

    result: list[AIModelOut] = []
    for m in models:
        mapped = sorted(
            {
                lbl.model_label
                for lbl in m.labels
                if lbl.vocabulary_id is not None and lbl.verified_by_teacher
            }
        )
        result.append(
            AIModelOut(
                model_id=m.model_id,
                display_name=m.display_name,
                version=m.version,
                runtime=m.runtime,
                input_size=m.input_size,
                license=m.license,
                default_conf=m.default_conf,
                default_iou=m.default_iou,
                is_active=m.is_active,
                mapped_labels=mapped,
            )
        )
    return result


def _run_single_image_detection(
    image_bytes: bytes,
    detector: DetectorProtocol,
    db: Session,
    confidence_threshold: float | None,
    iou_threshold: float | None,
    topic_id: int | None,
    user_id: str | None,
) -> DetectionResponse:
    output = detector.detect(
        image_bytes=image_bytes,
        confidence_threshold=confidence_threshold,
        iou_threshold=iou_threshold,
    )
    labels = [d.label for d in output.detections]
    resolved_map = resolve_labels_to_vocabulary(
        db=db,
        model_id=output.model_id,
        labels=labels,
        topic_id=topic_id,
        user_id=user_id,
    )

    items: list[DetectionItemOut] = []
    for det in output.detections:
        resolved = resolved_map.get(det.label)
        items.append(
            DetectionItemOut(
                class_id=det.class_id,
                label=det.label,
                confidence=det.confidence,
                bbox_xyxy=det.bbox_xyxy,
                bbox_norm=det.bbox_norm,
                supported=resolved.supported if resolved else False,
                in_selected_topic=resolved.in_selected_topic if resolved else (topic_id is None),
                status_message=resolved.message if resolved else f'Vật thể "{det.label}" hiện chưa có bài học tiếng Anh lớp 6.',
                vocabulary=resolved.vocabulary if resolved else None,
            )
        )

    return DetectionResponse(
        success=True,
        model_id=output.model_id,
        image_width=output.image_width,
        image_height=output.image_height,
        latency_ms=output.latency_ms,
        detections=items,
    )


@router.post("/detections/images", response_model=DetectionResponse)
async def detect_single_image(
    image: UploadFile = File(..., description="Ảnh JPEG/PNG/WEBP tối đa 5MB"),
    confidence_threshold: float | None = Form(default=None),
    iou_threshold: float | None = Form(default=None),
    topic_id: int | None = Form(default=None),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    detector: DetectorProtocol = Depends(get_detector),
) -> DetectionResponse:
    settings = get_settings()
    # Read slightly beyond max to enforce 413 cleanly without buffering huge files
    image_bytes = await image.read(settings.max_upload_image_bytes + 1)
    return _run_single_image_detection(
        image_bytes=image_bytes,
        detector=detector,
        db=db,
        confidence_threshold=confidence_threshold,
        iou_threshold=iou_threshold,
        topic_id=topic_id,
        user_id=current_user.id,
    )


@router.post("/detections/batch", response_model=BatchDetectionResponse)
async def detect_batch_images(
    images: list[UploadFile] = File(..., description="Tối đa 5 ảnh mỗi lượt"),
    confidence_threshold: float | None = Form(default=None),
    iou_threshold: float | None = Form(default=None),
    topic_id: int | None = Form(default=None),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    detector: DetectorProtocol = Depends(get_detector),
) -> BatchDetectionResponse:
    settings = get_settings()
    if not images:
        raise AppError(400, "EMPTY_BATCH", "Vui lòng chọn ít nhất một ảnh.")
    if len(images) > settings.max_batch_images:
        raise AppError(
            400,
            "BATCH_LIMIT_EXCEEDED",
            f"Chỉ hỗ trợ tối đa {settings.max_batch_images} ảnh mỗi lượt quét.",
        )

    results: list[DetectionResponse] = []
    for upload in images:
        image_bytes = await upload.read(settings.max_upload_image_bytes + 1)
        results.append(
            _run_single_image_detection(
                image_bytes=image_bytes,
                detector=detector,
                db=db,
                confidence_threshold=confidence_threshold,
                iou_threshold=iou_threshold,
                topic_id=topic_id,
                user_id=current_user.id,
            )
        )
    return BatchDetectionResponse(success=True, results=results)


@router.post("/vocabulary/resolve", response_model=VocabularyResolveResponse)
def resolve_vocabulary_labels(
    payload: VocabularyResolveRequest,
    current_user: User | None = Depends(get_optional_user),
    db: Session = Depends(get_db),
) -> VocabularyResolveResponse:
    resolved_map = resolve_labels_to_vocabulary(
        db=db,
        model_id=payload.model_id,
        labels=payload.labels,
        topic_id=payload.topic_id,
        user_id=current_user.id if current_user else None,
    )
    items = [
        resolved_map[lbl.strip().lower()]
        for lbl in payload.labels
        if lbl.strip().lower() in resolved_map
    ]
    return VocabularyResolveResponse(model_id=payload.model_id, items=items)
