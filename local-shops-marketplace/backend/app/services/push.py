"""Send saved notices to phones through Firebase Cloud Messaging (HTTP v1)."""
import json
import logging
import time

import httpx
from jose import jwt
from sqlalchemy.orm import Session

from app.core.clock import now_utc
from app.core.config import settings
from app.models import DeviceToken, Notification

logger = logging.getLogger(__name__)
_token: tuple[str, float] | None = None


def _access_token(account: dict) -> str:
    global _token
    if _token and _token[1] > time.time() + 60:
        return _token[0]
    issued = int(time.time())
    assertion = jwt.encode({
        "iss": account["client_email"],
        "scope": "https://www.googleapis.com/auth/firebase.messaging",
        "aud": "https://oauth2.googleapis.com/token",
        "iat": issued, "exp": issued + 3600,
    }, account["private_key"], algorithm="RS256")
    response = httpx.post("https://oauth2.googleapis.com/token", data={
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": assertion,
    }, timeout=10)
    response.raise_for_status()
    body = response.json()
    _token = (body["access_token"], issued + body["expires_in"])
    return _token[0]


def send_pending_push(db: Session, limit: int = 100) -> int:
    """Notices already read in the app or for people without a phone token are skipped."""
    if not settings.fcm_service_account_file:
        return 0
    with open(settings.fcm_service_account_file, encoding="utf-8") as handle:
        account = json.load(handle)
    rows = (
        db.query(Notification)
        .filter(Notification.pushed_at.is_(None))
        .order_by(Notification.id)
        .limit(limit)
        .with_for_update(skip_locked=True)
        .all()
    )
    sent = 0
    for row in rows:
        devices = [] if row.is_read else db.query(DeviceToken).filter(
            DeviceToken.user_id == row.user_id
        ).all()
        for device in devices:
            response = httpx.post(
                f"https://fcm.googleapis.com/v1/projects/{account['project_id']}/messages:send",
                headers={"Authorization": f"Bearer {_access_token(account)}"},
                json={"message": {
                    "token": device.token,
                    "notification": {"title": row.title, "body": row.body},
                }},
                timeout=10,
            )
            if response.status_code == 404:  # The app was removed from this phone.
                db.delete(device)
            elif response.is_error:
                logger.warning("Push failed with status %s", response.status_code)
            else:
                sent += 1
        row.pushed_at = now_utc()
    db.commit()
    return sent
