from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import or_
from sqlalchemy.orm import Session, selectinload

from app.api.deps import require_roles
from app.db.session import get_db
from app.models import (
    Address, CartItem, Checkout, Coupon, MarketplaceOrder, Notification, OrderEvent,
    OrderItem, OrderStatus, Payment, Product, Role, Shop, ShopStaff, ShoppingCart, User,
)
from app.schemas import (
    AddressCreate, AddressRead, CheckoutCreate, CheckoutRead, CouponQuote, CouponQuoteRead,
    NotificationRead, OrderEventRead, OrderItemRead, PaymentRead, ShopOrderDecision,
    ShopOrderRead, ShopOrderStatusUpdate,
)
from app.services.checkout import (
    CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE,
    SHOP_DELIVERY_CONTRIBUTION_PER_SHOP_PAISE,
    allocate_paise,
    coupon_discount_paise,
)
from app.services.payments import PaymentUnavailable, payment_gateway

router = APIRouter()


def _checkout_query(db: Session):
    return db.query(Checkout).options(
        selectinload(Checkout.payment),
        selectinload(Checkout.orders).selectinload(MarketplaceOrder.shop),
        selectinload(Checkout.orders).selectinload(MarketplaceOrder.items),
        selectinload(Checkout.orders).selectinload(MarketplaceOrder.events),
    )


def _serialize_shop_order(order: MarketplaceOrder) -> ShopOrderRead:
    return ShopOrderRead(
        id=order.id,
        shop_id=order.shop_id or 0,
        shop_name=order.shop.name if order.shop else "Shop",
        status=order.status.value,
        subtotal_paise=order.subtotal_paise,
        discount_paise=order.discount_paise,
        delivery_fee_paise=order.delivery_fee_paise,
        shop_delivery_contribution_paise=order.shop_delivery_contribution_paise,
        total_paise=order.total_paise,
        rejection_reason=order.rejection_reason,
        items=[
            OrderItemRead(
                product_name=item.product_name,
                quantity=item.quantity,
                unit=item.unit,
                unit_price_paise=item.unit_price_paise,
                line_total_paise=round(item.quantity * item.unit_price_paise),
            )
            for item in order.items
        ],
        events=[
            OrderEventRead(
                status=event.status,
                message=event.message,
                created_at=event.created_at,
            )
            for event in order.events
        ],
    )


def _serialize_checkout(checkout: Checkout) -> CheckoutRead:
    return CheckoutRead(
        id=checkout.id,
        status=checkout.status,
        is_sample=bool(checkout.orders) and all(order.is_sample for order in checkout.orders),
        address_label=checkout.address_label,
        address_line=checkout.address_line,
        address_area=checkout.address_area,
        delivery_slot=checkout.delivery_slot,
        payment_method=checkout.payment_method,
        coupon_code=checkout.coupon_code,
        subtotal_paise=checkout.subtotal_paise,
        discount_paise=checkout.discount_paise,
        customer_delivery_fee_paise=checkout.customer_delivery_fee_paise,
        shop_contribution_paise=checkout.shop_contribution_paise,
        total_paise=checkout.total_paise,
        created_at=checkout.created_at,
        payment=PaymentRead.model_validate(checkout.payment) if checkout.payment else None,
        orders=[_serialize_shop_order(order) for order in checkout.orders],
    )


def _owned_checkout(
    db: Session, checkout_id: int, customer_id: int, lock: bool = False
) -> Checkout:
    query = _checkout_query(db).filter(
        Checkout.id == checkout_id,
        Checkout.customer_id == customer_id,
    )
    if lock:
        query = query.with_for_update()
    checkout = query.one_or_none()
    if checkout is None:
        raise HTTPException(status_code=404, detail="We couldn't find that order.")
    return checkout


def _notify(db: Session, customer_id: int, title: str, body: str) -> None:
    db.add(Notification(user_id=customer_id, title=title, body=body))


def _add_order_event(order: MarketplaceOrder, message: str) -> None:
    order.events.append(OrderEvent(
        status=order.status.value,
        message=message,
    ))


def _restore_checkout_stock(db: Session, orders: list[MarketplaceOrder]) -> None:
    deducted = [
        item
        for order in orders
        for item in order.items
        if item.stock_deducted and item.product_id is not None
    ]
    products = {
        product.id: product
        for product in (
            db.query(Product)
            .filter(Product.id.in_(sorted({item.product_id for item in deducted})))
            .order_by(Product.id)
            .with_for_update()
            .all()
        )
    }
    for item in deducted:
        product = products.get(item.product_id)
        if product is not None:
            product.stock_quantity += int(item.quantity)
        item.stock_deducted = False


def _shop_order_for_user(
    db: Session, order_id: int, user: User, lock: bool = False
) -> MarketplaceOrder:
    query = db.query(MarketplaceOrder).options(
        selectinload(MarketplaceOrder.items),
        selectinload(MarketplaceOrder.events),
        selectinload(MarketplaceOrder.shop),
        selectinload(MarketplaceOrder.checkout).selectinload(Checkout.orders),
    ).filter(MarketplaceOrder.id == order_id, MarketplaceOrder.checkout_id.is_not(None))
    if lock:
        query = query.with_for_update()
    order = query.one_or_none()
    if order is None or order.shop is None:
        raise HTTPException(status_code=404, detail="We couldn't find that shop order.")
    is_owner = order.shop.owner_id == user.id
    is_staff = db.query(ShopStaff.id).filter(
        ShopStaff.shop_id == order.shop_id,
        ShopStaff.user_id == user.id,
    ).first() is not None
    if not (is_owner or is_staff):
        raise HTTPException(status_code=403, detail="You can only manage orders for your shop.")
    return order


@router.get("/shop/orders", response_model=list[ShopOrderRead])
def list_shop_orders(
    order_status: str | None = Query(default=None, alias="status"),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    query = (
        db.query(MarketplaceOrder)
        .join(Shop, Shop.id == MarketplaceOrder.shop_id)
        .options(
            selectinload(MarketplaceOrder.shop),
            selectinload(MarketplaceOrder.items),
            selectinload(MarketplaceOrder.events),
        )
        .filter(
            MarketplaceOrder.checkout_id.is_not(None),
            or_(
                Shop.owner_id == user.id,
                Shop.id.in_(
                    db.query(ShopStaff.shop_id).filter(ShopStaff.user_id == user.id)
                ),
            ),
        )
    )
    if order_status is not None:
        try:
            parsed_status = OrderStatus(order_status)
        except ValueError as error:
            raise HTTPException(
                status_code=422,
                detail="Choose a valid order status filter.",
            ) from error
        query = query.filter(MarketplaceOrder.status == parsed_status)
    orders = query.order_by(MarketplaceOrder.created_at.desc(), MarketplaceOrder.id.desc()).all()
    return [_serialize_shop_order(order) for order in orders]


@router.get("/addresses", response_model=list[AddressRead])
def list_addresses(
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    return (
        db.query(Address)
        .filter(Address.user_id == user.id)
        .order_by(Address.is_default.desc(), Address.id)
        .all()
    )


@router.post("/addresses", response_model=AddressRead, status_code=status.HTTP_201_CREATED)
def create_address(
    payload: AddressCreate,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    if payload.is_default:
        db.query(Address).filter(Address.user_id == user.id).update(
            {Address.is_default: False}, synchronize_session=False
        )
    address = Address(user_id=user.id, **payload.model_dump())
    db.add(address)
    db.commit()
    db.refresh(address)
    return address


def _active_coupon(db: Session, code: str | None) -> Coupon | None:
    if code is None or not code.strip():
        return None
    coupon = db.query(Coupon).filter(
        Coupon.code == code.strip().upper(),
        Coupon.is_active.is_(True),
    ).one_or_none()
    if coupon is None:
        raise HTTPException(status_code=422, detail="That coupon isn't valid. Check the code and try again.")
    return coupon


@router.post("/coupons/quote", response_model=CouponQuoteRead)
def quote_coupon(
    payload: CouponQuote,
    _user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    coupon = _active_coupon(db, payload.code)
    if coupon is None:
        raise HTTPException(status_code=422, detail="Enter a coupon code to check it.")
    if payload.subtotal_paise < coupon.minimum_subtotal_paise:
        minimum = coupon.minimum_subtotal_paise // 100
        raise HTTPException(
            status_code=422,
            detail=f"Add items worth at least ₹{minimum} to use this coupon.",
        )
    discount = coupon_discount_paise(coupon, payload.subtotal_paise)
    return CouponQuoteRead(
        code=coupon.code,
        discount_paise=discount,
        message=f"Coupon applied: save ₹{discount // 100}.{discount % 100:02d}.",
    )


@router.post("/checkouts", response_model=CheckoutRead, status_code=status.HTTP_201_CREATED)
def create_checkout(
    payload: CheckoutCreate,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    cart = (
        db.query(ShoppingCart)
        .options(selectinload(ShoppingCart.items))
        .filter(ShoppingCart.user_id == user.id)
        .with_for_update()
        .one_or_none()
    )
    if cart is None or not cart.items:
        raise HTTPException(status_code=409, detail="Your cart is empty. Add items before checkout.")

    address = db.query(Address).filter(
        Address.id == payload.address_id,
        Address.user_id == user.id,
    ).one_or_none()
    if address is None:
        raise HTTPException(status_code=404, detail="Choose one of your saved delivery addresses.")

    product_ids = sorted({row.product_id for row in cart.items})
    products = (
        db.query(Product)
        .options(selectinload(Product.shop))
        .filter(Product.id.in_(product_ids))
        .order_by(Product.id)
        .with_for_update()
        .all()
    )
    products_by_id = {product.id: product for product in products}
    if len(products_by_id) != len(product_ids):
        raise HTTPException(status_code=409, detail="A cart item was removed. Refresh your cart and try again.")
    for row in cart.items:
        product = products_by_id[row.product_id]
        if (
            not product.is_available
            or product.shop is None
            or not product.shop.is_approved
            or product.stock_quantity < row.quantity
        ):
            raise HTTPException(
                status_code=409,
                detail=f"{product.name} is no longer available in that quantity. Update your cart and try again.",
            )

    grouped: dict[int, list[CartItem]] = {}
    for row in cart.items:
        grouped.setdefault(products_by_id[row.product_id].shop_id, []).append(row)
    shop_ids = sorted(grouped)
    shop_subtotals = [
        sum(products_by_id[row.product_id].price_paise * row.quantity for row in grouped[shop_id])
        for shop_id in shop_ids
    ]
    subtotal = sum(shop_subtotals)
    coupon = _active_coupon(db, payload.coupon_code)
    discount = coupon_discount_paise(coupon, subtotal) if coupon else 0
    if coupon and subtotal < coupon.minimum_subtotal_paise:
        minimum = coupon.minimum_subtotal_paise // 100
        raise HTTPException(
            status_code=422,
            detail=f"Add items worth at least ₹{minimum} to use this coupon.",
        )
    customer_delivery_fee = CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE * len(shop_ids)
    shop_contribution = SHOP_DELIVERY_CONTRIBUTION_PER_SHOP_PAISE * len(shop_ids)
    total = subtotal - discount + customer_delivery_fee

    checkout = Checkout(
        customer_id=user.id,
        address_id=address.id,
        address_label=address.label,
        address_line=address.line,
        address_area=address.area,
        delivery_slot=payload.delivery_slot,
        payment_method=payload.payment_method,
        status="pending_confirmation",
        coupon_code=coupon.code if coupon else None,
        subtotal_paise=subtotal,
        discount_paise=discount,
        customer_delivery_fee_paise=customer_delivery_fee,
        shop_contribution_paise=shop_contribution,
        total_paise=total,
    )
    db.add(checkout)
    db.flush()
    discount_shares = allocate_paise(discount, shop_subtotals)
    for index, shop_id in enumerate(shop_ids):
        order = MarketplaceOrder(
            customer_id=user.id,
            checkout_id=checkout.id,
            shop_id=shop_id,
            status=OrderStatus.pending,
            subtotal_paise=shop_subtotals[index],
            delivery_fee_paise=CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE,
            shop_delivery_contribution_paise=SHOP_DELIVERY_CONTRIBUTION_PER_SHOP_PAISE,
            discount_paise=discount_shares[index],
            total_paise=(
                shop_subtotals[index]
                - discount_shares[index]
                + CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE
            ),
        )
        db.add(order)
        db.flush()
        for row in grouped[shop_id]:
            product = products_by_id[row.product_id]
            db.add(OrderItem(
                order_id=order.id,
                product_id=product.id,
                shop_id=product.shop_id,
                product_name=product.name,
                quantity=row.quantity,
                unit=product.unit,
                unit_price_paise=product.price_paise,
            ))
        _add_order_event(order, "Waiting for this shop to confirm availability.")
    if payload.payment_method == "cod":
        db.add(Payment(
            checkout_id=checkout.id,
            method="cod",
            provider="cod",
            status="due",
            amount_paise=total,
        ))
    cart.items.clear()
    _notify(
        db,
        user.id,
        "Order request sent",
        "Your shops are checking availability. No online payment has been taken.",
    )
    db.commit()
    return _serialize_checkout(_owned_checkout(db, checkout.id, user.id))


@router.get("/checkouts", response_model=list[CheckoutRead])
def list_checkouts(
    limit: int = Query(default=30, ge=1, le=100),
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    checkouts = (
        _checkout_query(db)
        .filter(Checkout.customer_id == user.id)
        .order_by(Checkout.created_at.desc(), Checkout.id.desc())
        .limit(limit)
        .all()
    )
    return [_serialize_checkout(checkout) for checkout in checkouts]


@router.get("/checkouts/{checkout_id}", response_model=CheckoutRead)
def get_checkout(
    checkout_id: int,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    return _serialize_checkout(_owned_checkout(db, checkout_id, user.id))


@router.post("/checkouts/{checkout_id}/payment", response_model=CheckoutRead)
def pay_checkout(
    checkout_id: int,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    checkout = _owned_checkout(db, checkout_id, user.id, lock=True)
    if checkout.payment_method == "cod":
        raise HTTPException(status_code=409, detail="Cash on delivery is paid when your order arrives.")
    if checkout.status == "confirmed" and checkout.payment and checkout.payment.status == "recorded":
        return _serialize_checkout(checkout)
    if checkout.status != "awaiting_payment" or any(
        order.status != OrderStatus.confirmed for order in checkout.orders
    ):
        raise HTTPException(
            status_code=409,
            detail="Payment opens after every shop confirms your items.",
        )
    try:
        receipt = payment_gateway().record_payment(checkout)
    except PaymentUnavailable as error:
        raise HTTPException(status_code=503, detail=str(error)) from error
    payment = checkout.payment or Payment(checkout_id=checkout.id)
    payment.method = checkout.payment_method
    payment.provider = receipt.provider
    payment.status = receipt.status
    payment.amount_paise = checkout.total_paise
    payment.transaction_ref = receipt.transaction_ref
    checkout.payment = payment
    checkout.status = "confirmed"
    _notify(
        db,
        user.id,
        "Payment recorded",
        "Development mode only: no money was charged. Your shops can now prepare the order.",
    )
    db.commit()
    return _serialize_checkout(_owned_checkout(db, checkout.id, user.id))


@router.post("/checkouts/{checkout_id}/cancel", response_model=CheckoutRead)
def cancel_checkout(
    checkout_id: int,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    checkout = _owned_checkout(db, checkout_id, user.id, lock=True)
    if checkout.status in {"cancelled", "delivered"}:
        raise HTTPException(status_code=409, detail="This order can no longer be cancelled.")
    if any(order.status in {OrderStatus.picked_up, OrderStatus.delivered} for order in checkout.orders):
        raise HTTPException(status_code=409, detail="The rider has picked up this order. Please contact support.")
    if checkout.payment and checkout.payment.status == "recorded":
        if checkout.payment.provider != "dev":
            raise HTTPException(status_code=409, detail="Please contact support to cancel a paid order.")
        checkout.payment.status = "refunded"
    elif checkout.payment and checkout.payment.status == "due":
        checkout.payment.status = "cancelled"
    _restore_checkout_stock(db, checkout.orders)
    for order in checkout.orders:
        if order.status != OrderStatus.cancelled:
            order.status = OrderStatus.cancelled
            _add_order_event(order, "Cancelled by the customer. Available stock was restored.")
    checkout.status = "cancelled"
    if checkout.payment and checkout.payment.status == "due":
        checkout.payment.status = "cancelled"
    _notify(db, user.id, "Order cancelled", "The order was cancelled and confirmed stock was restored.")
    db.commit()
    return _serialize_checkout(_owned_checkout(db, checkout.id, user.id))


@router.post("/shop/orders/{order_id}/decision", response_model=ShopOrderRead)
def decide_shop_order(
    order_id: int,
    payload: ShopOrderDecision,
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    order = _shop_order_for_user(db, order_id, user, lock=True)
    checkout = order.checkout
    if checkout is None:
        raise HTTPException(status_code=404, detail="We couldn't find that checkout.")
    if order.status != OrderStatus.pending:
        return _serialize_checkout(_owned_checkout(db, checkout.id, checkout.customer_id)).orders[
            next(index for index, row in enumerate(checkout.orders) if row.id == order.id)
        ]

    if payload.decision == "reject":
        _restore_checkout_stock(db, checkout.orders)
        for sibling in checkout.orders:
            if sibling.status != OrderStatus.cancelled:
                sibling.status = OrderStatus.cancelled
                sibling.rejection_reason = payload.reason.strip() if sibling.id == order.id and payload.reason else None
                message = (
                    sibling.rejection_reason
                    if sibling.id == order.id and sibling.rejection_reason
                    else "Order cancelled because one shop could not fulfill the basket."
                )
                _add_order_event(sibling, message)
        checkout.status = "cancelled"
        _notify(
            db,
            checkout.customer_id,
            "A shop couldn't fulfill the order",
            "The split order was cancelled. No online payment was taken and confirmed stock was restored.",
        )
    else:
        item_rows = list(order.items)
        product_ids = sorted({row.product_id for row in item_rows if row.product_id is not None})
        products = {
            product.id: product
            for product in (
                db.query(Product)
                .filter(Product.id.in_(product_ids))
                .order_by(Product.id)
                .with_for_update()
                .all()
            )
        }
        for item in item_rows:
            product = products.get(item.product_id)
            if (
                product is None
                or not product.is_available
                or product.stock_quantity < int(item.quantity)
            ):
                raise HTTPException(
                    status_code=409,
                    detail=f"{item.product_name} no longer has enough stock. Reject this order or update inventory.",
                )
        for item in item_rows:
            product = products[item.product_id]
            product.stock_quantity -= int(item.quantity)
            item.stock_deducted = True
        order.status = OrderStatus.confirmed
        _add_order_event(order, "Shop confirmed the items and reserved stock.")
        if all(row.status == OrderStatus.confirmed for row in checkout.orders):
            if checkout.payment_method == "cod":
                checkout.status = "confirmed"
                _notify(
                    db,
                    checkout.customer_id,
                    "All shops confirmed",
                    "Your order is confirmed. Payment is due on delivery.",
                )
            else:
                checkout.status = "awaiting_payment"
                _notify(
                    db,
                    checkout.customer_id,
                    "All shops confirmed",
                    "Every shop confirmed availability. You can now complete development-mode payment.",
                )
    db.commit()
    refreshed = _owned_checkout(db, checkout.id, checkout.customer_id)
    return next(row for row in _serialize_checkout(refreshed).orders if row.id == order.id)


@router.post("/shop/orders/{order_id}/status", response_model=ShopOrderRead)
def update_shop_order_status(
    order_id: int,
    payload: ShopOrderStatusUpdate,
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    order = _shop_order_for_user(db, order_id, user, lock=True)
    if order.status.value == payload.status:
        return next(
            row for row in _serialize_checkout(_owned_checkout(db, order.checkout_id, order.customer_id)).orders
            if row.id == order.id
        )
    expected_current = {
        "packing": OrderStatus.confirmed,
        "ready": OrderStatus.packing,
    }[payload.status]
    if order.checkout is None or order.checkout.status != "confirmed" or order.status != expected_current:
        raise HTTPException(
            status_code=409,
            detail="Order updates must follow confirmed, packing, then ready, after payment or COD confirmation.",
        )
    order.status = OrderStatus(payload.status)
    message = "Shop is packing your items." if payload.status == "packing" else "Your items are packed and ready for pickup."
    _add_order_event(order, message)
    _notify(db, order.customer_id, "Order update", f"{order.shop.name}: {message}")
    db.commit()
    refreshed = _owned_checkout(db, order.checkout_id, order.customer_id)
    return next(row for row in _serialize_checkout(refreshed).orders if row.id == order.id)


@router.get("/notifications", response_model=list[NotificationRead])
def list_notifications(
    limit: int = Query(default=50, ge=1, le=100),
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    return (
        db.query(Notification)
        .filter(Notification.user_id == user.id)
        .order_by(Notification.created_at.desc(), Notification.id.desc())
        .limit(limit)
        .all()
    )


@router.patch("/notifications/{notification_id}/read", response_model=NotificationRead)
def mark_notification_read(
    notification_id: int,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    notification = db.query(Notification).filter(
        Notification.id == notification_id,
        Notification.user_id == user.id,
    ).one_or_none()
    if notification is None:
        raise HTTPException(status_code=404, detail="We couldn't find that notification.")
    notification.is_read = True
    db.commit()
    db.refresh(notification)
    return notification
