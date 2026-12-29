from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session, selectinload

from app.api.checkout_routes import (
    ASSIGNED_STATUSES, _add_order_event, _notify, lock_order_checkout, order_item_read,
)
from app.api.deps import require_roles
from app.core.clock import as_utc, local_day_start
from app.db.session import get_db
from app.models import Address, Checkout, MarketplaceOrder, OrderEvent, OrderStatus, Role, User
from app.schemas import DeliveryRead, DeliveryStatusUpdate, RiderRouteRead, RiderSummaryRead
from app.services.invoices import ensure_invoice_number
from app.services.referrals import reward_referrer
from app.services.tracking import build_tracking

router = APIRouter()
_MAX_ACTIVE_DELIVERIES = 5


def _delivery_query(db: Session):
    return db.query(MarketplaceOrder).options(
        selectinload(MarketplaceOrder.shop),
        selectinload(MarketplaceOrder.items),
        selectinload(MarketplaceOrder.events),
        selectinload(MarketplaceOrder.customer),
        selectinload(MarketplaceOrder.checkout).selectinload(Checkout.payment),
    ).filter(MarketplaceOrder.checkout_id.is_not(None))


def _delivery_read(order: MarketplaceOrder, *, assigned: bool) -> DeliveryRead:
    """Customer name, phone and exact address are shown only to the assigned rider."""
    checkout = order.checkout
    active = order.status in ASSIGNED_STATUSES
    show_contact = assigned and active
    return DeliveryRead(
        id=order.id,
        checkout_id=order.checkout_id,
        status=order.status.value,
        shop_name=order.shop.name if order.shop else "Shop",
        shop_address=order.shop.address if order.shop else "",
        delivery_area=checkout.address_area,
        delivery_address=checkout.address_line if show_contact else None,
        customer_name=order.customer.full_name if show_contact else None,
        customer_phone=order.customer.phone if show_contact else None,
        delivery_slot=checkout.delivery_slot,
        item_count=len(order.items),
        items=[order_item_read(item) for item in order.items] if assigned else [],
        cash_to_collect_paise=order.total_paise if checkout.payment_method == "cod" else 0,
        created_at=order.created_at,
    )


def active_trip_count(db: Session, rider_id: int) -> int:
    """Shops of one customer order count as one trip."""
    return db.query(MarketplaceOrder.checkout_id).filter(
        MarketplaceOrder.rider_id == rider_id,
        MarketplaceOrder.status.in_(ASSIGNED_STATUSES),
    ).distinct().count()


def assign_rider(db: Session, checkout: Checkout, rider: User) -> None:
    """One rider collects from every shop, so give them all the open pickups together."""
    for order in checkout.orders:
        if order.status in ASSIGNED_STATUSES and order.status != OrderStatus.picked_up:
            if order.rider_id != rider.id:
                order.rider_id = rider.id
                _add_order_event(order, "A rider accepted the delivery and is heading to the shop.")
    names = ", ".join(order.shop.name for order in checkout.orders if order.rider_id == rider.id)
    _notify(db, checkout.customer_id, "Rider assigned", f"{names}: a rider will collect your items.")


def _locked_order(db: Session, order_id: int) -> MarketplaceOrder:
    lock_order_checkout(db, order_id)
    order = (
        _delivery_query(db)
        .filter(MarketplaceOrder.id == order_id)
        .populate_existing()
        .with_for_update()
        .one_or_none()
    )
    if order is None:
        raise HTTPException(status_code=404, detail="We couldn't find that delivery.")
    return order


@router.get("/rider/deliveries/available", response_model=list[DeliveryRead])
def available_deliveries(
    _rider: User = Depends(require_roles(Role.rider)),
    db: Session = Depends(get_db),
):
    orders = (
        _delivery_query(db)
        .filter(
            MarketplaceOrder.status == OrderStatus.ready,
            MarketplaceOrder.rider_id.is_(None),
        )
        .order_by(MarketplaceOrder.created_at, MarketplaceOrder.id)
        .limit(50)
        .all()
    )
    return [_delivery_read(order, assigned=False) for order in orders]


@router.get("/rider/deliveries", response_model=list[DeliveryRead])
def my_deliveries(
    limit: int = Query(default=50, ge=1, le=100),
    rider: User = Depends(require_roles(Role.rider)),
    db: Session = Depends(get_db),
):
    orders = (
        _delivery_query(db)
        .filter(MarketplaceOrder.rider_id == rider.id)
        .order_by(MarketplaceOrder.created_at.desc(), MarketplaceOrder.id.desc())
        .limit(limit)
        .all()
    )
    return [_delivery_read(order, assigned=True) for order in orders]


@router.post("/rider/deliveries/{order_id}/claim", response_model=DeliveryRead)
def claim_delivery(
    order_id: int,
    rider: User = Depends(require_roles(Role.rider)),
    db: Session = Depends(get_db),
):
    # Lock the rider so parallel claims cannot exceed the active-delivery limit.
    db.query(User).filter(User.id == rider.id).with_for_update().one()
    order = _locked_order(db, order_id)
    if order.rider_id == rider.id and order.status in ASSIGNED_STATUSES:
        return _delivery_read(order, assigned=True)
    if order.status != OrderStatus.ready or order.rider_id is not None:
        raise HTTPException(status_code=409, detail="This delivery is no longer available.")
    active = active_trip_count(db, rider.id)
    if active >= _MAX_ACTIVE_DELIVERIES:
        raise HTTPException(
            status_code=409,
            detail=f"Finish a delivery first. You can carry {_MAX_ACTIVE_DELIVERIES} at a time.",
        )
    assign_rider(db, order.checkout, rider)
    db.commit()
    return _delivery_read(order, assigned=True)


@router.post("/rider/deliveries/{order_id}/status", response_model=DeliveryRead)
def update_delivery(
    order_id: int,
    payload: DeliveryStatusUpdate,
    rider: User = Depends(require_roles(Role.rider)),
    db: Session = Depends(get_db),
):
    order = _locked_order(db, order_id)
    if order.rider_id != rider.id:
        raise HTTPException(status_code=403, detail="This delivery is not assigned to you.")
    if order.status.value == payload.status:
        return _delivery_read(order, assigned=True)
    expected = {
        "picked_up": OrderStatus.ready,
        "delivered": OrderStatus.picked_up,
    }[payload.status]
    if order.status != expected:
        raise HTTPException(
            status_code=409,
            detail="Pick up the order from the shop before marking it delivered.",
        )
    checkout = order.checkout
    is_cod = checkout.payment_method == "cod"
    if payload.status == "delivered" and is_cod and not payload.cash_collected:
        raise HTTPException(
            status_code=409,
            detail="Confirm that you collected the cash before completing this delivery.",
        )
    order.status = OrderStatus(payload.status)
    if payload.status == "delivered":
        ensure_invoice_number(db, order)
    if payload.status == "picked_up":
        message = "The rider picked up your items and is on the way."
    else:
        message = "Your items were delivered."
    _add_order_event(order, message)
    _notify(db, order.customer_id, "Order update", f"{order.shop.name}: {message}")
    if all(row.status == OrderStatus.delivered for row in checkout.orders):
        checkout.status = "delivered"
        if is_cod and checkout.payment is not None:
            checkout.payment.status = "collected"
        _notify(
            db,
            order.customer_id,
            "Order delivered",
            "Everything in your order has arrived. You can now rate your shops.",
        )
        reward_referrer(db, order.customer)
    db.commit()
    return _delivery_read(order, assigned=True)


@router.get("/rider/summary", response_model=RiderSummaryRead)
def rider_summary(
    rider: User = Depends(require_roles(Role.rider)),
    db: Session = Depends(get_db),
):
    """Finished deliveries, and the cash collected today to hand over."""
    today = local_day_start()
    delivered = (
        db.query(MarketplaceOrder, OrderEvent.created_at)
        .join(OrderEvent, OrderEvent.order_id == MarketplaceOrder.id)
        .options(selectinload(MarketplaceOrder.checkout))
        .filter(
            MarketplaceOrder.rider_id == rider.id,
            MarketplaceOrder.status == OrderStatus.delivered,
            OrderEvent.status == OrderStatus.delivered.value,
            OrderEvent.created_at >= today - timedelta(days=6),
        ).all()
    )
    finished_today = [order for order, at in delivered if as_utc(at) >= today]
    return RiderSummaryRead(
        today_deliveries=len(finished_today), week_deliveries=len(delivered),
        today_cash_paise=sum(
            order.total_paise for order in finished_today
            if order.checkout is not None and order.checkout.payment_method == "cod"
        ),
    )


@router.get("/rider/routes", response_model=list[RiderRouteRead])
def rider_routes(
    rider: User = Depends(require_roles(Role.rider)),
    db: Session = Depends(get_db),
):
    """The best pickup order, clock times and distances for each active trip."""
    checkouts = (
        db.query(Checkout)
        .filter(Checkout.id.in_(
            db.query(MarketplaceOrder.checkout_id).filter(
                MarketplaceOrder.rider_id == rider.id,
                MarketplaceOrder.status.in_(ASSIGNED_STATUSES),
            )
        ))
        .options(
            selectinload(Checkout.orders).selectinload(MarketplaceOrder.shop),
            selectinload(Checkout.orders).selectinload(MarketplaceOrder.events),
            selectinload(Checkout.orders).selectinload(MarketplaceOrder.rider),
        )
        .order_by(Checkout.created_at, Checkout.id)
        .all()
    )
    return [
        RiderRouteRead(
            tracking=build_tracking(
                checkout,
                db.get(Address, checkout.address_id) if checkout.address_id else None,
            ),
            delivery_address=checkout.address_line,
            delivery_area=checkout.address_area,
        )
        for checkout in checkouts
    ]
