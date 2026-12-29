"""Profile, shop registration and review routes."""
import re

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.api.deps import get_current_user, require_roles
from app.db.session import get_db
from app.models import (
    BrandRating, MarketplaceOrder, OrderItem, OrderStatus, Product, Review, RiderInvite, Role,
    Shop, User,
)
from app.schemas import (
    BrandRatingInput, ReviewInput, ReviewRead, RiderRegistration, ShopProfileRead, ShopRegistration,
    UserRead, UserUpdate,
)
from app.services.brands import NOT_BRANDS, brand_key
from app.services.registration import has_open_orders, is_valid_gstin

router = APIRouter()
_PAN = re.compile(r"^[A-Z]{5}[0-9]{4}[A-Z]$")


@router.patch("/auth/me", response_model=UserRead)
def update_me(
    payload: UserUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    values = payload.model_dump(exclude_unset=True)
    for field, value in values.items():
        setattr(user, field, value or None if field != "full_name" else value)
    db.commit()
    return user


@router.post(
    "/shops/register", response_model=ShopProfileRead, status_code=status.HTTP_201_CREATED
)
def register_shop(
    payload: ShopRegistration,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    """Turn a customer account into a shop owner whose shop awaits admin approval."""
    db.query(User).filter(User.id == user.id).with_for_update().populate_existing().one()
    if user.role != Role.customer:
        raise HTTPException(status_code=409, detail="This account already has a shop.")
    gstin, pan = (payload.gstin or "").upper(), (payload.pan or "").upper()
    if gstin:
        if not is_valid_gstin(gstin):
            raise HTTPException(
                status_code=422, detail="This GST number isn't right. Please check it again."
            )
        # The PAN is part of the GST number.
        pan = gstin[2:12]
    elif not _PAN.match(pan):
        raise HTTPException(
            status_code=422, detail="Enter your GST number, or your PAN if you don't have GST."
        )
    if payload.opening_time == payload.closing_time:
        raise HTTPException(
            status_code=422, detail="Opening and closing times must be different."
        )
    if has_open_orders(db, user.id):
        raise HTTPException(
            status_code=409,
            detail="Finish or cancel your open orders before registering a shop.",
        )
    user.role = Role.shopkeeper
    user.full_name = payload.owner_name
    shop = Shop(
        owner_id=user.id,
        name=payload.name,
        category=payload.category,
        description=payload.description,
        address=payload.address,
        opening_time=payload.opening_time,
        closing_time=payload.closing_time,
        gstin=gstin or None,
        pan=pan,
        fssai_license=payload.fssai_license or None,
        rating=0,
        is_approved=False,
    )
    db.add(shop)
    db.commit()
    db.refresh(shop)
    return shop


@router.post("/riders/register", response_model=UserRead)
def register_rider(
    payload: RiderRegistration,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    """Turn this phone number into a rider with the ID an admin gave it."""
    db.query(User).filter(User.id == user.id).with_for_update().populate_existing().one()
    invite = db.query(RiderInvite).filter(
        RiderInvite.phone == user.phone,
        RiderInvite.rider_code == payload.rider_id.upper(),
    ).with_for_update().one_or_none()
    if invite is None or user.role != Role.customer:
        raise HTTPException(
            status_code=400,
            detail="This rider ID doesn't match your phone number. Please check with the admin.",
        )
    if has_open_orders(db, user.id):
        raise HTTPException(
            status_code=409,
            detail="Finish or cancel your open orders before registering as a rider.",
        )
    user.role = Role.rider
    user.full_name = invite.full_name
    user.rider_code = invite.rider_code
    db.delete(invite)
    db.commit()
    return user


def _review_read(review: Review, name: str) -> ReviewRead:
    first_name = name.split()[0] if name.strip() else "Customer"
    return ReviewRead(
        id=review.id,
        customer_name=first_name,
        rating=review.rating,
        comment=review.comment,
        is_sample=review.is_sample,
    )


@router.get("/shops/{shop_id}/reviews", response_model=list[ReviewRead])
def list_reviews(
    shop_id: int,
    limit: int = Query(default=20, ge=1, le=100),
    db: Session = Depends(get_db),
):
    rows = (
        db.query(Review, User.full_name)
        .join(User, User.id == Review.customer_id)
        .join(Shop, Shop.id == Review.shop_id)
        .filter(Review.shop_id == shop_id, Shop.is_approved.is_(True))
        .order_by(Review.id.desc())
        .limit(limit)
        .all()
    )
    return [_review_read(review, name) for review, name in rows]


@router.put("/shops/{shop_id}/reviews/mine", response_model=ReviewRead)
def save_review(
    shop_id: int,
    payload: ReviewInput,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    # Locking the shop keeps the average correct and serialises double submits.
    shop = db.query(Shop).filter(Shop.id == shop_id).with_for_update().one_or_none()
    if shop is None:
        raise HTTPException(status_code=404, detail="We couldn't find that shop.")
    delivered = db.query(MarketplaceOrder.id).filter(
        MarketplaceOrder.customer_id == user.id,
        MarketplaceOrder.shop_id == shop_id,
        MarketplaceOrder.status == OrderStatus.delivered,
    ).first()
    if delivered is None:
        raise HTTPException(
            status_code=403, detail="You can rate a shop after it delivers an order to you."
        )
    review = db.query(Review).filter(
        Review.shop_id == shop_id, Review.customer_id == user.id
    ).one_or_none()
    if review is None:
        review = Review(shop_id=shop_id, customer_id=user.id)
        db.add(review)
    review.rating = payload.rating
    review.comment = payload.comment
    review.is_sample = False
    db.flush()
    average = db.query(func.avg(Review.rating)).filter(Review.shop_id == shop_id).scalar()
    shop.rating = round(float(average), 1)
    db.commit()
    return _review_read(review, user.full_name)


@router.put("/products/{product_id}/rating", response_model=BrandRatingInput)
def rate_brand(
    product_id: int,
    payload: BrandRatingInput,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    """Rate the brand of an item the customer has received. It counts for every shop."""
    product = db.get(Product, product_id)
    if product is None:
        raise HTTPException(status_code=404, detail="We couldn't find that item.")
    name, brand = brand_key(product.name, product.brand)
    if brand in NOT_BRANDS:
        raise HTTPException(status_code=422, detail="This item has no brand to rate.")
    # One request at a time for each customer, so a double tap saves one rating.
    db.query(User).filter(User.id == user.id).with_for_update().one()
    delivered = db.query(OrderItem.id).join(MarketplaceOrder).filter(
        MarketplaceOrder.customer_id == user.id,
        MarketplaceOrder.status == OrderStatus.delivered,
        OrderItem.product_id == product_id,
    ).first()
    if delivered is None:
        raise HTTPException(status_code=403, detail="You can rate an item after it is delivered to you.")
    row = db.query(BrandRating).filter(
        BrandRating.customer_id == user.id, BrandRating.item_name == name,
        BrandRating.brand == brand,
    ).one_or_none()
    if row is None:
        row = BrandRating(customer_id=user.id, item_name=name, brand=brand)
        db.add(row)
    row.rating = payload.rating
    row.is_sample = False
    db.commit()
    return payload
