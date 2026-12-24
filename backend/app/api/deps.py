from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
import jwt
from sqlalchemy.orm import Session, joinedload

from app.core.exceptions import AppError
from app.core.security import decode_access_token
from app.database.session import get_db
from app.models.entities import User

_bearer_scheme = HTTPBearer(auto_error=False)


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
    db: Session = Depends(get_db),
) -> User:
    if credentials is None or not credentials.credentials:
        raise AppError(401, "UNAUTHORIZED", "Vui lòng đăng nhập để tiếp tục.")

    try:
        payload = decode_access_token(credentials.credentials)
    except jwt.ExpiredSignatureError as exc:
        raise AppError(401, "TOKEN_EXPIRED", "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.") from exc
    except jwt.InvalidTokenError as exc:
        raise AppError(401, "INVALID_TOKEN", "Mã xác thực không hợp lệ.") from exc

    user_id = payload.get("sub")
    if not user_id:
        raise AppError(401, "INVALID_TOKEN", "Mã xác thực không hợp lệ.")

    user = (
        db.query(User)
        .options(joinedload(User.settings))
        .filter(User.id == user_id)
        .first()
    )
    if user is None:
        raise AppError(401, "USER_NOT_FOUND", "Tài khoản không tồn tại hoặc đã bị xóa.")
    return user


def get_optional_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer_scheme),
    db: Session = Depends(get_db),
) -> User | None:
    if credentials is None or not credentials.credentials:
        return None
    try:
        return get_current_user(credentials, db)
    except AppError:
        return None


def require_admin(current_user: User = Depends(get_current_user)) -> User:
    if current_user.role != "admin":
        raise AppError(403, "FORBIDDEN", "Bạn không có quyền quản trị học liệu.")
    return current_user
