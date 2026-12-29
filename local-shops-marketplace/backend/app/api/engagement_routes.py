"""Favourites, family lists, addresses, referrals, support, quotes, devices and settings."""
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.api.deps import get_current_user, require_roles
from app.api.routes import list_read, owned_list
from app.core.config import settings
from app.db.session import get_db
from app.models import (
    Address, Checkout, Coupon, DeviceToken, FavouriteShop, QuoteRequest, Role, SavedList,
    SavedListMember, Shop, SupportTicket, User,
)
from app.schemas import (
    AddressCreate, AddressRead, AppConfigRead, DeviceTokenInput, JoinListInput, ProductRead,
    QuoteCreate, QuoteRead, ReferralApply, ReferralCouponRead, ReferralRead, SavedListRead,
    ShareCodeRead, ShopRead, TicketCreate, TicketRead,
)
from app.seed import reset_sample_data, seed
from app.services.notify import notify_admins, notify_shop
from app.services.referrals import grant_coupon, random_code

router = APIRouter()
_customer = require_roles(Role.customer)


@router.get("/config", response_model=AppConfigRead)
def app_config():
    return AppConfigRead(
        is_development=settings.is_development,
        payment_provider=settings.payment_provider,
        push_enabled=bool(settings.fcm_service_account_file),
        maps_enabled=bool(settings.google_maps_api_key),
    )


@router.get("/favourites", response_model=list[ShopRead])
def list_favourites(user: User = Depends(_customer), db: Session = Depends(get_db)):
    return (
        db.query(Shop).join(FavouriteShop, FavouriteShop.shop_id == Shop.id)
        .filter(FavouriteShop.user_id == user.id, Shop.is_approved.is_(True))
        .order_by(FavouriteShop.id.desc()).all()
    )


@router.put("/favourites/{shop_id}", status_code=status.HTTP_204_NO_CONTENT)
def add_favourite(shop_id: int, user: User = Depends(_customer), db: Session = Depends(get_db)):
    if db.query(Shop.id).filter(Shop.id == shop_id, Shop.is_approved.is_(True)).first() is None:
        raise HTTPException(status_code=404, detail="We couldn't find that shop.")
    db.add(FavouriteShop(user_id=user.id, shop_id=shop_id))
    try:
        db.commit()
    except IntegrityError:  # Already a favourite.
        db.rollback()


@router.delete("/favourites/{shop_id}", status_code=status.HTTP_204_NO_CONTENT)
def remove_favourite(shop_id: int, user: User = Depends(_customer), db: Session = Depends(get_db)):
    db.query(FavouriteShop).filter(
        FavouriteShop.user_id == user.id, FavouriteShop.shop_id == shop_id
    ).delete()
    db.commit()


def _list_of_owner(db: Session, list_id: int, user: User) -> SavedList:
    saved_list = owned_list(db, list_id, user.id)
    if saved_list.user_id != user.id:
        raise HTTPException(status_code=403, detail="Only the list owner can do this.")
    return saved_list


@router.post("/lists/{list_id}/share", response_model=ShareCodeRead)
def share_list(list_id: int, user: User = Depends(_customer), db: Session = Depends(get_db)):
    saved_list = _list_of_owner(db, list_id, user)
    if saved_list.share_code is None:
        saved_list.share_code = random_code(8)
        db.commit()
    return ShareCodeRead(share_code=saved_list.share_code)


@router.delete("/lists/{list_id}/share", status_code=status.HTTP_204_NO_CONTENT)
def stop_sharing(list_id: int, user: User = Depends(_customer), db: Session = Depends(get_db)):
    saved_list = _list_of_owner(db, list_id, user)
    saved_list.share_code = None
    saved_list.members.clear()
    db.commit()


@router.post("/lists/join", response_model=SavedListRead)
def join_list(
    payload: JoinListInput, user: User = Depends(_customer), db: Session = Depends(get_db)
):
    saved_list = db.query(SavedList).filter(
        SavedList.share_code == payload.code.upper()
    ).one_or_none()
    if saved_list is None:
        raise HTTPException(status_code=404, detail="That family code isn't valid.")
    list_id = saved_list.id
    if saved_list.user_id != user.id:
        db.add(SavedListMember(saved_list_id=list_id, user_id=user.id))
        try:
            db.commit()
        except IntegrityError:  # Already joined.
            db.rollback()
    db.expire_all()
    return list_read(owned_list(db, list_id, user.id), user.id)


def _own_address(db: Session, address_id: int, user: User) -> Address:
    address = db.query(Address).filter(
        Address.id == address_id, Address.user_id == user.id
    ).one_or_none()
    if address is None:
        raise HTTPException(status_code=404, detail="We couldn't find that address.")
    return address


@router.put("/addresses/{address_id}", response_model=AddressRead)
def update_address(
    address_id: int, payload: AddressCreate,
    user: User = Depends(_customer), db: Session = Depends(get_db),
):
    address = _own_address(db, address_id, user)
    if payload.is_default:
        db.query(Address).filter(Address.user_id == user.id, Address.id != address_id).update(
            {Address.is_default: False}, synchronize_session=False
        )
    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(address, field, value)
    db.commit()
    return address


@router.delete("/addresses/{address_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_address(address_id: int, user: User = Depends(_customer), db: Session = Depends(get_db)):
    address = _own_address(db, address_id, user)
    # Orders keep their own copy of the address text.
    db.query(Checkout).filter(Checkout.address_id == address_id).update(
        {Checkout.address_id: None}, synchronize_session=False
    )
    was_default = address.is_default
    db.delete(address)
    db.flush()
    if was_default:
        replacement = db.query(Address).filter(Address.user_id == user.id).order_by(Address.id).first()
        if replacement is not None:
            replacement.is_default = True
    db.commit()


def _referral_read(db: Session, user: User) -> ReferralRead:
    coupons = db.query(Coupon).filter(Coupon.user_id == user.id).order_by(Coupon.id.desc()).all()
    return ReferralRead(
        code=user.referral_code,
        invited_count=db.query(User.id).filter(User.referred_by_id == user.id).count(),
        has_used_code=user.referred_by_id is not None,
        coupons=[
            ReferralCouponRead(
                code=coupon.code, discount_percent=coupon.discount_percent,
                max_discount_paise=coupon.max_discount_paise,
                minimum_subtotal_paise=coupon.minimum_subtotal_paise,
                is_used=coupon.max_uses is not None and coupon.used_count >= coupon.max_uses,
            )
            for coupon in coupons
        ],
    )


def _locked_user(db: Session, user: User) -> User:
    return db.query(User).filter(User.id == user.id).with_for_update().populate_existing().one()


@router.get("/referral", response_model=ReferralRead)
def read_referral(user: User = Depends(_customer), db: Session = Depends(get_db)):
    user = _locked_user(db, user)
    if user.referral_code is None:
        user.referral_code = random_code(8)
    db.commit()
    return _referral_read(db, user)


@router.post("/referral/apply", response_model=ReferralRead)
def apply_referral(
    payload: ReferralApply, user: User = Depends(_customer), db: Session = Depends(get_db)
):
    user = _locked_user(db, user)
    friend = db.query(User).filter(
        User.referral_code == payload.code.upper(), User.role == Role.customer
    ).one_or_none()
    if friend is None or friend.id == user.id:
        raise HTTPException(status_code=422, detail="Enter a friend's referral code.")
    if user.referred_by_id is not None:
        raise HTTPException(status_code=409, detail="You have already used a referral code.")
    if db.query(Checkout.id).filter(Checkout.customer_id == user.id).first() is not None:
        raise HTTPException(status_code=409, detail="Referral codes are for your first order.")
    user.referred_by_id = friend.id
    if user.referral_code is None:
        user.referral_code = random_code(8)
    grant_coupon(db, user.id, f"WELCOME{user.id}")
    db.commit()
    return _referral_read(db, user)


@router.get("/support/tickets", response_model=list[TicketRead])
def my_tickets(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return db.query(SupportTicket).filter(
        SupportTicket.user_id == user.id
    ).order_by(SupportTicket.id.desc()).limit(100).all()


@router.post("/support/tickets", response_model=TicketRead, status_code=status.HTTP_201_CREATED)
def create_ticket(
    payload: TicketCreate, user: User = Depends(get_current_user), db: Session = Depends(get_db)
):
    if payload.checkout_id is not None and db.query(Checkout.id).filter(
        Checkout.id == payload.checkout_id, Checkout.customer_id == user.id
    ).first() is None:
        raise HTTPException(status_code=404, detail="We couldn't find that order.")
    if db.query(SupportTicket.id).filter(
        SupportTicket.user_id == user.id, SupportTicket.status == "open"
    ).count() >= 10:
        raise HTTPException(status_code=429, detail="Please wait for a reply to your open requests.")
    ticket = SupportTicket(user_id=user.id, **payload.model_dump())
    db.add(ticket)
    notify_admins(db, "New help request", payload.message[:200])
    db.commit()
    return ticket


def quote_read(quote: QuoteRequest) -> QuoteRead:
    return QuoteRead(
        id=quote.id, shop_id=quote.shop_id, shop_name=quote.shop.name, name=quote.name,
        quantity=quote.quantity, unit=quote.unit, status=quote.status,
        product=ProductRead.model_validate(quote.product) if quote.product else None,
        created_at=quote.created_at,
    )


@router.get("/quotes", response_model=list[QuoteRead])
def my_quotes(user: User = Depends(_customer), db: Session = Depends(get_db)):
    rows = db.query(QuoteRequest).options(
        selectinload(QuoteRequest.shop), selectinload(QuoteRequest.product)
    ).filter(QuoteRequest.customer_id == user.id).order_by(QuoteRequest.id.desc()).limit(100)
    return [quote_read(row) for row in rows]


@router.post("/quotes", response_model=list[QuoteRead], status_code=status.HTTP_201_CREATED)
def request_quotes(
    payload: QuoteCreate, user: User = Depends(_customer), db: Session = Depends(get_db)
):
    """Ask one shop for the price of items that are not in its catalogue."""
    shop = db.query(Shop).filter(
        Shop.id == payload.shop_id, Shop.is_approved.is_(True)
    ).one_or_none()
    if shop is None:
        raise HTTPException(status_code=404, detail="We couldn't find that shop.")
    already_open = {
        row.name.casefold(): row for row in db.query(QuoteRequest).filter(
            QuoteRequest.customer_id == user.id, QuoteRequest.shop_id == shop.id,
            QuoteRequest.status == "open",
        )
    }
    rows, new_count = [], 0
    for item in payload.items:
        row = already_open.get(item.name.casefold())
        if row is None:
            row = QuoteRequest(customer_id=user.id, shop_id=shop.id, **item.model_dump())
            already_open[item.name.casefold()] = row
            db.add(row)
            new_count += 1
        rows.append(row)
    if new_count:
        notify_shop(db, shop, "Price needed", f"A customer asked for {new_count} item(s). Send a price.")
    db.commit()
    return [quote_read(row) for row in rows]


@router.post("/devices", status_code=status.HTTP_204_NO_CONTENT)
def register_device(
    payload: DeviceTokenInput, user: User = Depends(get_current_user), db: Session = Depends(get_db)
):
    row = db.query(DeviceToken).filter(DeviceToken.token == payload.token).one_or_none()
    if row is None:
        row = DeviceToken(token=payload.token)
        db.add(row)
    row.user_id = user.id  # The phone may now be used by another person.
    row.platform = payload.platform
    db.commit()


@router.post("/sample-data/reset", status_code=status.HTTP_204_NO_CONTENT)
def reset_samples(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    if not settings.is_development:
        raise HTTPException(status_code=404, detail="Not available.")
    if not (user.is_sample or user.role == Role.admin):
        raise HTTPException(status_code=403, detail="Sign in with a sample account to do this.")
    reset_sample_data(db)
    seed(db)
