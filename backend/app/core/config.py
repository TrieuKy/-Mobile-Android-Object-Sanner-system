from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "English Vision 6 API"
    app_version: str = "3.0.0"
    environment: str = "development"

    # Production uses PostgreSQL (see docker-compose.yml & .env.example).
    # Defaults to local SQLite for quick development without Docker.
    database_url: str = "sqlite:///./english_vision6.db"

    jwt_secret_key: str = "dev-only-change-this-secret-key-min-32-bytes-ev6"
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 7

    yolo_model_id: str = "yolo11n-coco"
    yolo_model_path: str = "../ai_models/yolo11n.pt"
    model_manifest_path: str = "../ai_models/manifest.json"
    default_confidence_threshold: float = 0.45
    default_iou_threshold: float = 0.50
    max_upload_image_bytes: int = 5 * 1024 * 1024  # 5 MB
    max_batch_images: int = 5
    rate_limit_requests_per_minute: int = 120

    enable_tts_backend: bool = True
    tts_default_voice: str = "en-US-AriaNeural"
    media_dir: str = "./media"

    auto_seed: bool = True

    @property
    def media_path(self) -> Path:
        path = Path(self.media_dir)
        path.mkdir(parents=True, exist_ok=True)
        return path

    @property
    def manifest_path(self) -> Path:
        return Path(self.model_manifest_path)


@lru_cache
def get_settings() -> Settings:
    return Settings()
