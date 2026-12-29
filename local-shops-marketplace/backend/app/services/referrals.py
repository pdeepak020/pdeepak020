import secrets

from sqlalchemy.orm import Session

from app.models import Coupon, User
from app.services.notify import notify_user

_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # No easily confused letters or digits.


def random_code(length: int) -> str:
    return "".join(secrets.choice(_ALPHABET) for _ in range(length))


def grant_coupon(db: Session, user_id: int, code: str) -> None:
    """One-time 10% coupon, up to Rs 50, on item totals of Rs 200 or more."""
    if db.query(Coupon.id).filter(Coupon.code == code).first() is None:
        db.add(Coupon(
            code=code, discount_percent=10, max_discount_paise=5000,
            minimum_subtotal_paise=20000, user_id=user_id, max_uses=1,
        ))


def reward_referrer(db: Session, customer: User) -> None:
    """Thank the friend who invited this customer, once, after a delivered order."""
    if customer.referred_by_id is None:
        return
    code = f"THANKS{customer.id}"
    if db.query(Coupon.id).filter(Coupon.code == code).first() is None:
        grant_coupon(db, customer.referred_by_id, code)
        notify_user(
            db, customer.referred_by_id, "You earned a coupon",
            f"Your friend received their first order. Use {code} on your next one.",
        )
