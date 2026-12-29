"""Save in-app notices. Phone push is sent later by the worker (see push.py)."""
from sqlalchemy.orm import Session

from app.models import Notification, Role, Shop, ShopStaff, User


def notify_user(db: Session, user_id: int, title: str, body: str) -> None:
    db.add(Notification(user_id=user_id, title=title, body=body))


def notify_shop(db: Session, shop: Shop, title: str, body: str) -> None:
    staff = db.query(ShopStaff.user_id).filter(ShopStaff.shop_id == shop.id).all()
    for user_id in {shop.owner_id, *(row.user_id for row in staff)}:
        notify_user(db, user_id, title, body)


def notify_admins(db: Session, title: str, body: str) -> None:
    for (user_id,) in db.query(User.id).filter(User.role == Role.admin, User.is_active.is_(True)):
        notify_user(db, user_id, title, body)
