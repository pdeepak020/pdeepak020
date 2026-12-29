import secrets
from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import or_, text
from sqlalchemy.orm import Session, selectinload

from app.api.deps import get_current_user, require_roles
from app.core.config import settings
from app.core.security import create_access_token, hash_otp, verify_otp_hash
from app.db.session import get_db
from app.models import (
    CartItem, MissedDemand, OtpChallenge, Product, Role, SavedList, SavedListItem,
    SavedListMember,
    Shop, ShopCategory, ShoppingCart, User,
)
from app.schemas import (
    AdminShopRead, CartBulkInput, CartDealsRead, CartItemInput, CartItemRead, CartQuantityInput, CartRead, ListTextInput, MatchRequest,
    MatchResponse, OtpRequested, OtpRequest, OtpVerify, ParsedListResponse, ProductOfferRead,
    ProductRead, SavedListCreate, SavedListRead, SavedListUpdate, ShopApproval, ShopRead,
    TokenRead, UserRead,
)
from app.services.deals import cart_deals
from app.services.list_parser import normalize_item_name
from app.services.list_reader import read_list
from app.services.otp import deliver_otp
from app.services.pricing import unit_price_paise
from app.services.shop_matching import compare_shops

router = APIRouter()


@router.get("/health/live")
def live():
    return {"status": "ok"}


@router.get("/health/ready")
def ready(db: Session = Depends(get_db)):
    db.execute(text("SELECT 1"))
    return {"status": "ready", "database": "ok"}


@router.post("/auth/otp/request", response_model=OtpRequested, status_code=status.HTTP_202_ACCEPTED)
def request_otp(payload: OtpRequest, db: Session = Depends(get_db)):
    now = datetime.now(timezone.utc)
    if not settings.is_development:
        recent = db.query(OtpChallenge.id).filter(
            OtpChallenge.phone == payload.phone,
            OtpChallenge.created_at > now - timedelta(minutes=10),
        ).count()
        if recent >= 5:
            raise HTTPException(
                status_code=429, detail="Too many codes requested. Please wait 10 minutes."
            )
    challenge_id = secrets.token_urlsafe(24)
    code = settings.dev_otp if settings.is_development else f"{secrets.randbelow(1_000_000):06d}"
    deliver_otp(payload.phone, code)
    challenge = OtpChallenge(
        id=challenge_id,
        phone=payload.phone,
        code_hash=hash_otp(challenge_id, code),
        expires_at=now + timedelta(minutes=settings.otp_ttl_minutes),
    )
    db.add(challenge)
    db.commit()
    result = {"challenge_id": challenge.id, "expires_in_seconds": settings.otp_ttl_minutes * 60}
    if settings.is_development:
        result["dev_otp"] = code
    return result


@router.post("/auth/otp/verify", response_model=TokenRead)
def verify_otp(payload: OtpVerify, db: Session = Depends(get_db)):
    challenge = db.get(OtpChallenge, payload.challenge_id)
    now = datetime.now(timezone.utc)
    expired = challenge is None
    if challenge is not None:
        expires_at = challenge.expires_at
        if expires_at.tzinfo is None:
            expires_at = expires_at.replace(tzinfo=timezone.utc)
        expired = expires_at <= now
    if (
        challenge is None or challenge.phone != payload.phone or challenge.consumed
        or expired or challenge.attempts >= 5
    ):
        raise HTTPException(status_code=400, detail="That code expired or is no longer valid. Request a new one.")
    if not verify_otp_hash(challenge.id, payload.code, challenge.code_hash):
        challenge.attempts += 1
        db.commit()
        raise HTTPException(status_code=400, detail="That code does not match. Please try again.")
    challenge.consumed = True
    user = db.query(User).filter(User.phone == payload.phone).one_or_none()
    if user is None:
        user = User(phone=payload.phone, full_name="", role=Role.customer)
        db.add(user)
        db.flush()
    if not user.is_active:
        raise HTTPException(status_code=403, detail="This account is unavailable.")
    db.commit()
    db.refresh(user)
    return {"access_token": create_access_token(user.id, user.role.value), "user": user}


@router.get("/auth/me", response_model=UserRead)
def me(user: User = Depends(get_current_user)):
    return user


@router.get("/shops", response_model=list[ShopRead])
def list_shops(
    q: str | None = Query(default=None, max_length=100),
    category: ShopCategory | None = None,
    db: Session = Depends(get_db),
):
    query = db.query(Shop).filter(Shop.is_approved.is_(True))
    if category:
        query = query.filter(Shop.category == category)
    if q:
        pattern = f"%{q.strip()}%"
        query = query.filter(or_(Shop.name.ilike(pattern), Shop.description.ilike(pattern)))
    return query.order_by(Shop.distance_km, Shop.name).all()


@router.get("/shops/{shop_id}", response_model=ShopRead)
def get_shop(shop_id: int, db: Session = Depends(get_db)):
    shop = db.query(Shop).filter(Shop.id == shop_id, Shop.is_approved.is_(True)).one_or_none()
    if shop is None:
        raise HTTPException(status_code=404, detail="We couldn't find that shop.")
    return shop


@router.get("/products", response_model=list[ProductRead])
def list_products(
    q: str | None = Query(default=None, max_length=100),
    shop_id: int | None = None,
    db: Session = Depends(get_db),
):
    query = db.query(Product).join(Shop).filter(
        Shop.is_approved.is_(True), Product.is_available.is_(True), Product.stock_quantity > 0
    )
    if shop_id is not None:
        query = query.filter(Product.shop_id == shop_id)
    if q:
        pattern = f"%{q.strip()}%"
        query = query.filter(or_(Product.name.ilike(pattern), Product.brand.ilike(pattern)))
    return query.order_by(Product.name).limit(100).all()


@router.get("/offers", response_model=list[ProductOfferRead])
def list_offers(db: Session = Depends(get_db)):
    products = (
        db.query(Product)
        .join(Shop)
        .options(selectinload(Product.shop))
        .filter(
            Shop.is_approved.is_(True),
            Product.is_available.is_(True),
            Product.stock_quantity > 0,
            Product.mrp_paise > Product.price_paise,
            Product.image_url.is_not(None),
        )
        .order_by(
            ((Product.mrp_paise - Product.price_paise) * 100.0 / Product.mrp_paise).desc(),
            Product.id,
        )
        .limit(12)
        .all()
    )
    return [
        ProductOfferRead(
            product=ProductRead.model_validate(product),
            shop_name=product.shop.name,
            discount_percent=round(
                (product.mrp_paise - product.price_paise) * 100 / product.mrp_paise
            ),
        )
        for product in products
    ]


@router.post("/lists/parse", response_model=ParsedListResponse)
def parse_shopping_list(
    payload: ListTextInput,
    _user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    items = read_list(db, payload.text)
    if not items:
        raise HTTPException(
            status_code=422,
            detail="We couldn't find any shopping items. Add an item name and try again.",
        )
    if len(items) > 50:
        raise HTTPException(
            status_code=422,
            detail="Please keep each shopping list to 50 items or fewer.",
        )
    if any(len(str(item["name"])) > 140 for item in items):
        raise HTTPException(
            status_code=422,
            detail="Please keep each item name to 140 characters or fewer.",
        )
    return {"items": items}


@router.post("/matching/compare", response_model=MatchResponse)
def match_shopping_list(
    payload: MatchRequest,
    _user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    comparison = compare_shops(db, payload.items)
    demand_by_key = {}
    for shop_match in comparison.comparisons:
        for item_name in shop_match.missing_items:
            normalized_name = normalize_item_name(item_name)
            if normalized_name:
                demand_by_key[(shop_match.shop.id, normalized_name)] = item_name
    if demand_by_key:
        shop_ids = {shop_id for shop_id, _ in demand_by_key}
        normalized_names = {name for _, name in demand_by_key}
        existing_rows = db.query(MissedDemand).filter(
            MissedDemand.shop_id.in_(shop_ids),
            MissedDemand.normalized_name.in_(normalized_names),
        ).all()
        existing_by_key = {
            (row.shop_id, row.normalized_name): row for row in existing_rows
        }
        now = datetime.now(timezone.utc)
        for key, display_name in demand_by_key.items():
            row = existing_by_key.get(key)
            if row is None:
                db.add(MissedDemand(
                    shop_id=key[0],
                    normalized_name=key[1],
                    display_name=display_name,
                    demand_count=1,
                    last_demand_at=now,
                ))
            else:
                row.demand_count += 1
                row.last_demand_at = now
        db.commit()
    return comparison


def get_or_create_cart(db: Session, user_id: int) -> ShoppingCart:
    db.query(User).filter(User.id == user_id).with_for_update().one()
    cart = (
        db.query(ShoppingCart).options(
            selectinload(ShoppingCart.items)
            .selectinload(CartItem.product)
            .selectinload(Product.shop)
        )
        .filter(ShoppingCart.user_id == user_id).with_for_update().one_or_none()
    )
    if cart is None:
        cart = ShoppingCart(user_id=user_id)
        db.add(cart)
        db.commit()
        cart = (
            db.query(ShoppingCart).options(
                selectinload(ShoppingCart.items)
                .selectinload(CartItem.product)
                .selectinload(Product.shop)
            )
            .filter(ShoppingCart.user_id == user_id).one()
        )
    return cart


def cart_response(cart: ShoppingCart) -> CartRead:
    items = []
    for row in cart.items:
        product = row.product
        if product is None or product.shop is None:
            continue
        available = product.is_available and product.shop.is_approved and product.stock_quantity >= row.quantity
        items.append(CartItemRead(
            id=row.id,
            product_id=product.id,
            shop_id=product.shop_id,
            shop_name=product.shop.name,
            product_name=product.name,
            brand=product.brand,
            image_url=product.image_url,
            unit=product.unit,
            pack_size=product.pack_size,
            quantity=row.quantity,
            unit_price_paise=unit_price_paise(product, row.quantity),
            line_total_paise=row.quantity * unit_price_paise(product, row.quantity),
            available_quantity=product.stock_quantity,
            is_available=available,
        ))
    return CartRead(
        items=items,
        item_count=sum(item.quantity for item in items),
        subtotal_paise=sum(item.line_total_paise for item in items),
    )


@router.get("/cart", response_model=CartRead)
def read_cart(
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    return cart_response(get_or_create_cart(db, user.id))


@router.post("/cart/items", response_model=CartRead)
def add_cart_item(
    payload: CartItemInput,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    product = (
        db.query(Product).join(Shop)
        .filter(
            Product.id == payload.product_id,
            Product.is_available.is_(True),
            Product.stock_quantity > 0,
            Shop.is_approved.is_(True),
        )
        .one_or_none()
    )
    if product is None:
        raise HTTPException(status_code=404, detail="This item is not available right now.")
    cart = get_or_create_cart(db, user.id)
    row = next((item for item in cart.items if item.product_id == product.id), None)
    new_quantity = payload.quantity + (row.quantity if row else 0)
    if new_quantity > product.stock_quantity:
        raise HTTPException(
            status_code=409,
            detail=f"Only {product.stock_quantity} {product.unit} available. Please lower the quantity.",
        )
    if row:
        row.quantity = new_quantity
    else:
        cart.items.append(CartItem(product_id=product.id, quantity=payload.quantity))
    db.commit()
    return cart_response(get_or_create_cart(db, user.id))


@router.get("/cart/deals", response_model=CartDealsRead)
def read_cart_deals(
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    """The best, cheapest, fastest and one-shop ways to buy this cart."""
    return cart_deals(db, get_or_create_cart(db, user.id).items)


@router.put("/cart/items", response_model=CartRead)
def replace_cart_items(
    payload: CartBulkInput,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    """Swap the whole cart for a chosen deal, or put the old cart back."""
    wanted = {item.product_id: item.quantity for item in payload.items}
    if len(wanted) != len(payload.items):
        raise HTTPException(status_code=422, detail="Each product can appear only once in a cart.")
    cart = get_or_create_cart(db, user.id)
    products = (
        db.query(Product).options(selectinload(Product.shop))
        .filter(Product.id.in_(sorted(wanted))).order_by(Product.id).with_for_update().all()
    )
    if len(products) != len(wanted) or any(
        not product.is_available or not product.shop.is_approved
        or product.stock_quantity < wanted[product.id]
        for product in products
    ):
        raise HTTPException(
            status_code=409,
            detail="Stock changed while you were choosing. Your cart is the same as before.",
        )
    kept = {row.product_id: row for row in cart.items if row.product_id in wanted}
    for row in list(cart.items):
        if row.product_id not in wanted:
            cart.items.remove(row)
    for product_id, quantity in wanted.items():
        if product_id in kept:
            kept[product_id].quantity = quantity
        else:
            cart.items.append(CartItem(product_id=product_id, quantity=quantity))
    db.commit()
    return cart_response(get_or_create_cart(db, user.id))


@router.post("/cart/items/batch", response_model=CartRead)
def add_cart_items(
    payload: CartBulkInput,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    product_ids = [item.product_id for item in payload.items]
    if len(set(product_ids)) != len(product_ids):
        raise HTTPException(
            status_code=422,
            detail="Each product can appear only once in a list-to-cart request.",
        )
    cart = get_or_create_cart(db, user.id)
    products = (
        db.query(Product)
        .options(selectinload(Product.shop))
        .filter(Product.id.in_(sorted(product_ids)))
        .order_by(Product.id)
        .with_for_update()
        .all()
    )
    products_by_id = {product.id: product for product in products}
    if len(products_by_id) != len(product_ids):
        raise HTTPException(status_code=404, detail="One or more selected products are no longer available.")

    existing_rows = {row.product_id: row for row in cart.items}
    for item in payload.items:
        product = products_by_id[item.product_id]
        if (
            not product.is_available
            or product.shop is None
            or not product.shop.is_approved
        ):
            raise HTTPException(
                status_code=409,
                detail=f"{product.name} is no longer available from that shop.",
            )
        current_quantity = existing_rows[item.product_id].quantity if item.product_id in existing_rows else 0
        if current_quantity + item.quantity > product.stock_quantity:
            raise HTTPException(
                status_code=409,
                detail=f"Only {product.stock_quantity} {product.unit} of {product.name} are available. No list items were added.",
            )

    for item in payload.items:
        row = existing_rows.get(item.product_id)
        if row is None:
            cart.items.append(CartItem(
                product_id=item.product_id,
                quantity=item.quantity,
            ))
        else:
            row.quantity += item.quantity
    db.commit()
    return cart_response(get_or_create_cart(db, user.id))


@router.patch("/cart/items/{product_id}", response_model=CartRead)
def change_cart_item_quantity(
    product_id: int,
    payload: CartQuantityInput,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    cart = get_or_create_cart(db, user.id)
    row = next((item for item in cart.items if item.product_id == product_id), None)
    if row is None:
        raise HTTPException(status_code=404, detail="This item is not in your cart.")
    product = row.product
    if (
        not product.is_available or not product.shop.is_approved
        or payload.quantity > product.stock_quantity
    ):
        raise HTTPException(
            status_code=409,
            detail=f"Only {product.stock_quantity} {product.unit} available. Please lower the quantity.",
        )
    row.quantity = payload.quantity
    db.commit()
    return cart_response(get_or_create_cart(db, user.id))


@router.delete("/cart/items/{product_id}", response_model=CartRead)
def remove_cart_item(
    product_id: int,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    cart = get_or_create_cart(db, user.id)
    row = next((item for item in cart.items if item.product_id == product_id), None)
    if row is None:
        raise HTTPException(status_code=404, detail="This item is not in your cart.")
    cart.items.remove(row)
    db.commit()
    return cart_response(get_or_create_cart(db, user.id))


@router.delete("/cart", response_model=CartRead)
def clear_cart(
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    cart = get_or_create_cart(db, user.id)
    cart.items.clear()
    db.commit()
    return cart_response(get_or_create_cart(db, user.id))


def _accessible_lists(db: Session, user_id: int):
    """Lists the person owns or joined with a family code."""
    return (
        db.query(SavedList)
        .options(
            selectinload(SavedList.items), selectinload(SavedList.members),
            selectinload(SavedList.owner),
        )
        .filter(or_(
            SavedList.user_id == user_id,
            SavedList.id.in_(
                db.query(SavedListMember.saved_list_id).filter(SavedListMember.user_id == user_id)
            ),
        ))
    )


def list_read(saved_list: SavedList, user_id: int) -> SavedListRead:
    is_owner = saved_list.user_id == user_id
    return SavedListRead(
        id=saved_list.id,
        name=saved_list.name,
        items=saved_list.items,
        is_owner=is_owner,
        owner_name=saved_list.owner.full_name,
        share_code=saved_list.share_code if is_owner else None,
        member_count=len(saved_list.members),
    )


def owned_list(db: Session, list_id: int, user_id: int) -> SavedList:
    saved_list = _accessible_lists(db, user_id).filter(SavedList.id == list_id).one_or_none()
    if saved_list is None:
        raise HTTPException(status_code=404, detail="We couldn't find that saved list.")
    return saved_list


@router.get("/lists", response_model=list[SavedListRead])
def list_saved_lists(user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = _accessible_lists(db, user.id).order_by(SavedList.id).all()
    return [list_read(row, user.id) for row in rows]


@router.get("/lists/{list_id}", response_model=SavedListRead)
def get_saved_list(list_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return list_read(owned_list(db, list_id, user.id), user.id)


@router.post("/lists", response_model=SavedListRead, status_code=status.HTTP_201_CREATED)
def create_saved_list(payload: SavedListCreate, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    saved_list = SavedList(user_id=user.id, name=payload.name.strip())
    saved_list.items = [SavedListItem(**item.model_dump()) for item in payload.items]
    db.add(saved_list)
    db.commit()
    return list_read(owned_list(db, saved_list.id, user.id), user.id)


@router.put("/lists/{list_id}", response_model=SavedListRead)
def update_saved_list(
    list_id: int, payload: SavedListUpdate, user: User = Depends(get_current_user), db: Session = Depends(get_db)
):
    saved_list = owned_list(db, list_id, user.id)
    saved_list.name = payload.name.strip()
    saved_list.items.clear()
    saved_list.items.extend(SavedListItem(**item.model_dump()) for item in payload.items)
    db.commit()
    return list_read(owned_list(db, saved_list.id, user.id), user.id)


@router.delete("/lists/{list_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_saved_list(list_id: int, user: User = Depends(get_current_user), db: Session = Depends(get_db)):
    saved_list = owned_list(db, list_id, user.id)
    if saved_list.user_id == user.id:
        db.delete(saved_list)
    else:  # A family member only leaves the shared list.
        db.query(SavedListMember).filter(
            SavedListMember.saved_list_id == list_id, SavedListMember.user_id == user.id
        ).delete()
    db.commit()


@router.get("/admin/shops", response_model=list[AdminShopRead])
def admin_shops(
    approved: bool | None = None,
    db: Session = Depends(get_db),
    _admin: User = Depends(require_roles(Role.admin)),
):
    query = db.query(Shop, User).join(User, User.id == Shop.owner_id)
    if approved is not None:
        query = query.filter(Shop.is_approved.is_(approved))
    return [
        AdminShopRead(
            **ShopRead.model_validate(shop).model_dump(),
            owner_name=owner.full_name, owner_phone=owner.phone,
            gstin=shop.gstin, pan=shop.pan, fssai_license=shop.fssai_license,
        )
        for shop, owner in query.order_by(Shop.name)
    ]


@router.patch("/admin/shops/{shop_id}/approval", response_model=ShopRead)
def approve_shop(
    shop_id: int,
    payload: ShopApproval,
    db: Session = Depends(get_db),
    _admin: User = Depends(require_roles(Role.admin)),
):
    shop = db.get(Shop, shop_id)
    if shop is None:
        raise HTTPException(status_code=404, detail="We couldn't find that shop.")
    shop.is_approved = payload.approved
    db.commit()
    db.refresh(shop)
    return shop
