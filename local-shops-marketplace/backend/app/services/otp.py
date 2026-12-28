from fastapi import HTTPException

from app.core.config import settings


def deliver_otp(phone: str, code: str) -> None:
    if settings.is_development:
        return
    raise HTTPException(
        status_code=503,
        detail="SMS sign-in is not configured yet. Please try again later.",
    )
