"""Checks used when a shop or rider registers."""
import re
import secrets

from sqlalchemy.orm import Session

from app.models import Checkout, RiderInvite, User

_GSTIN = re.compile(r"^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$")
_GSTIN_CHARACTERS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
# No 0/O or 1/I/L, because riders type this by hand.
_CODE_CHARACTERS = "23456789ABCDEFGHJKMNPQRSTUVWXYZ"


def is_valid_gstin(gstin: str) -> bool:
    """Check the format and last check digit, which catches typing mistakes.

    This doesn't prove the number is registered; an admin checks that.
    """
    if not _GSTIN.match(gstin):
        return False
    total = 0
    for position, character in enumerate(gstin[:14]):
        product = _GSTIN_CHARACTERS.index(character) * (1 + position % 2)
        total += product // 36 + product % 36
    return _GSTIN_CHARACTERS[(36 - total % 36) % 36] == gstin[14]


def new_rider_code(db: Session) -> str:
    while True:
        code = "RD-" + "".join(secrets.choice(_CODE_CHARACTERS) for _ in range(6))
        taken = (
            db.query(User.id).filter(User.rider_code == code).first()
            or db.query(RiderInvite.id).filter(RiderInvite.rider_code == code).first()
        )
        if not taken:
            return code


def has_open_orders(db: Session, user_id: int) -> bool:
    return db.query(Checkout.id).filter(
        Checkout.customer_id == user_id,
        Checkout.status.not_in(["delivered", "cancelled"]),
    ).first() is not None
