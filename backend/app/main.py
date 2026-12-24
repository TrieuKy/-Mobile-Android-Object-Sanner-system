from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from app.api.v1 import auth as auth_router
from app.api.v1 import detection as detection_router
from app.api.v1 import learning as learning_router
from app.core.config import get_settings
from app.core.exceptions import (
    AppError,
    RequestContextAndRateLimitMiddleware,
    app_error_handler,
    unexpected_error_handler,
    validation_error_handler,
)
from app.database.base import Base
from app.database.seed_grade6 import seed_database
from app.database.session import SessionLocal, engine
import app.models  # noqa: F401


def create_app(auto_init_db: bool = True) -> FastAPI:
    settings = get_settings()

    @asynccontextmanager
    async def app_lifespan(_app: FastAPI):
        settings.media_path.mkdir(parents=True, exist_ok=True)
        if auto_init_db:
            Base.metadata.create_all(bind=engine)
            if settings.auto_seed:
                db = SessionLocal()
                try:
                    seed_database(db)
                finally:
                    db.close()
        yield

    app = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
        description=(
            "Backend REST API cho ứng dụng học tiếng Anh lớp 6 tích hợp camera "
            "nhận diện đa vật thể YOLO (English Vision 6 v3.0)."
        ),
        lifespan=app_lifespan,
    )

    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )
    app.add_middleware(RequestContextAndRateLimitMiddleware)

    app.add_exception_handler(AppError, app_error_handler)
    app.add_exception_handler(RequestValidationError, validation_error_handler)
    app.add_exception_handler(Exception, unexpected_error_handler)

    # Serve cached TTS MP3 files
    settings.media_path.mkdir(parents=True, exist_ok=True)
    app.mount("/media", StaticFiles(directory=str(settings.media_path)), name="media")

    api_prefix = "/api/v1"
    app.include_router(auth_router.router, prefix=api_prefix)
    app.include_router(detection_router.router, prefix=api_prefix)
    app.include_router(learning_router.router, prefix=api_prefix)

    @app.get("/health", tags=["Health"])
    def health_check() -> dict:
        return {
            "status": "ok",
            "app": settings.app_name,
            "version": settings.app_version,
            "primary_model": settings.yolo_model_id,
        }

    return app


app = create_app()
