import hashlib
from pathlib import Path

from app.core.config import get_settings
from app.schemas.dto import TtsResponse

VOICE_MAP = {
    "en-US": "en-US-AriaNeural",
    "en-GB": "en-GB-SoniaNeural",
}


def _rate_to_edge_string(rate: float) -> str:
    pct = round((rate - 1.0) * 100)
    return f"+{pct}%" if pct >= 0 else f"{pct}%"


async def synthesize_speech(
    text: str,
    voice: str | None = None,
    rate: float = 1.0,
) -> TtsResponse:
    settings = get_settings()
    resolved_voice = VOICE_MAP.get(voice or "", voice or settings.tts_default_voice)

    if not settings.enable_tts_backend:
        return TtsResponse(
            success=True,
            audio_url=None,
            fallback_device_tts=True,
            voice=resolved_voice,
            message="Sử dụng giọng đọc tích hợp trên thiết bị.",
        )

    tts_dir: Path = settings.media_path / "tts"
    tts_dir.mkdir(parents=True, exist_ok=True)

    rate_str = _rate_to_edge_string(rate)
    cache_key = hashlib.sha256(
        f"{resolved_voice}|{rate_str}|{text.strip().lower()}".encode("utf-8")
    ).hexdigest()[:24]
    filename = f"{cache_key}.mp3"
    output_path = tts_dir / filename

    if output_path.exists() and output_path.stat().st_size > 0:
        return TtsResponse(
            success=True,
            audio_url=f"/media/tts/{filename}",
            fallback_device_tts=False,
            voice=resolved_voice,
        )

    try:
        import edge_tts

        communicate = edge_tts.Communicate(
            text=text.strip(),
            voice=resolved_voice,
            rate=rate_str,
        )
        await communicate.save(str(output_path))
        if output_path.exists() and output_path.stat().st_size > 0:
            return TtsResponse(
                success=True,
                audio_url=f"/media/tts/{filename}",
                fallback_device_tts=False,
                voice=resolved_voice,
            )
    except Exception:
        # Clean up partial file and instruct client to gracefully fall back to device TTS.
        if output_path.exists():
            output_path.unlink(missing_ok=True)

    return TtsResponse(
        success=True,
        audio_url=None,
        fallback_device_tts=True,
        voice=resolved_voice,
        message="Dịch vụ giọng đọc máy chủ tạm bận; ứng dụng sẽ đọc bằng giọng thiết bị.",
    )
