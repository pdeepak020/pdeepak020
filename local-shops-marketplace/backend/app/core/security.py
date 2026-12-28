import hashlib
import hmac
from datetime import datetime, timedelta, timezone

from jose import jwt

from app.core.config import settings

ALGORITHM = "HS256"


def hash_otp(challenge_id: str, code: str) -> str:
    return hmac.new(
        settings.jwt_secret_key.encode(),
        f"{challenge_id}:{code}".encode(),
        hashlib.sha256,
    ).hexdigest()


def verify_otp_hash(challenge_id: str, code: str, expected: str) -> bool:
    return hmac.compare_digest(hash_otp(challenge_id, code), expected)


def create_access_token(user_id: int, role: str) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "role": role,
        "iat": now,
        "exp": now + timedelta(minutes=settings.access_token_minutes),
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=ALGORITHM)
