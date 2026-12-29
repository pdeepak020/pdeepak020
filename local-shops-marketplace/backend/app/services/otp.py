import logging

import httpx
from fastapi import HTTPException

from app.core.config import settings

logger = logging.getLogger(__name__)


def deliver_otp(phone: str, code: str) -> None:
    """Send the code by SMS through MSG91. Development never sends a message."""
    if settings.is_development:
        return
    if not (settings.msg91_auth_key and settings.msg91_template_id):
        raise HTTPException(
            status_code=503,
            detail="SMS sign-in is not configured yet. Please try again later.",
        )
    try:
        response = httpx.post(
            "https://control.msg91.com/api/v5/flow",
            headers={"authkey": settings.msg91_auth_key},
            json={
                "template_id": settings.msg91_template_id,
                "recipients": [{"mobiles": phone.lstrip("+"), "OTP": code}],
            },
            timeout=8,
        )
        response.raise_for_status()
        if response.json().get("type") == "error":
            raise ValueError("MSG91 rejected the request")
    except (httpx.HTTPError, ValueError) as error:
        logger.error("Sign-in SMS failed: %s", type(error).__name__)
        raise HTTPException(
            status_code=503, detail="We couldn't send the code. Please try again."
        ) from error
