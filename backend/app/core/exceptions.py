import time
import uuid
from collections import defaultdict, deque
from typing import Callable

from fastapi import Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.config import get_settings


class AppError(Exception):
    def __init__(
        self,
        status_code: int,
        code: str,
        message: str,
    ) -> None:
        super().__init__(message)
        self.status_code = status_code
        self.code = code
        self.message = message


def error_response(
    status_code: int,
    code: str,
    message: str,
    request_id: str,
) -> JSONResponse:
    return JSONResponse(
        status_code=status_code,
        content={
            "success": False,
            "error": {
                "code": code,
                "message": message,
                "request_id": request_id,
            },
        },
    )


class RequestContextAndRateLimitMiddleware(BaseHTTPMiddleware):
    """Attaches X-Request-ID and enforces a sliding-window per-client rate limit."""

    def __init__(self, app) -> None:
        super().__init__(app)
        self._hits: dict[str, deque[float]] = defaultdict(deque)

    def reset_rate_limits(self) -> None:
        self._hits.clear()

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        request_id = request.headers.get("X-Request-ID") or str(uuid.uuid4())
        request.state.request_id = request_id

        settings = get_settings()
        limit = settings.rate_limit_requests_per_minute
        if limit > 0 and request.url.path.startswith("/api/"):
            client_ip = request.client.host if request.client else "unknown"
            now = time.monotonic()
            bucket = self._hits[client_ip]
            cutoff = now - 60.0
            while bucket and bucket[0] < cutoff:
                bucket.popleft()
            if len(bucket) >= limit:
                resp = error_response(
                    status_code=429,
                    code="RATE_LIMIT_EXCEEDED",
                    message="Bạn gửi yêu cầu quá nhanh. Vui lòng thử lại sau ít giây.",
                    request_id=request_id,
                )
                resp.headers["X-Request-ID"] = request_id
                return resp
            bucket.append(now)

        response = await call_next(request)
        response.headers["X-Request-ID"] = request_id
        return response


async def app_error_handler(request: Request, exc: AppError) -> JSONResponse:
    request_id = getattr(request.state, "request_id", str(uuid.uuid4()))
    return error_response(exc.status_code, exc.code, exc.message, request_id)


async def validation_error_handler(
    request: Request, exc: RequestValidationError
) -> JSONResponse:
    request_id = getattr(request.state, "request_id", str(uuid.uuid4()))
    first_error = exc.errors()[0] if exc.errors() else {}
    field = ".".join(str(x) for x in first_error.get("loc", []))
    detail = first_error.get("msg", "Dữ liệu gửi lên không hợp lệ.")
    message = f"Dữ liệu không hợp lệ ({field}): {detail}" if field else detail
    return error_response(422, "VALIDATION_ERROR", message, request_id)


async def unexpected_error_handler(request: Request, exc: Exception) -> JSONResponse:
    # Never expose internal stack traces to clients.
    request_id = getattr(request.state, "request_id", str(uuid.uuid4()))
    return error_response(
        500,
        "INTERNAL_SERVER_ERROR",
        "Hệ thống đang gặp sự cố tạm thời. Vui lòng thử lại sau.",
        request_id,
    )
