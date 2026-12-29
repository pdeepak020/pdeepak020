from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func
from sqlalchemy.orm import Session, selectinload

from app.api.checkout_routes import ASSIGNED_STATUSES
from app.api.deps import require_roles
from app.api.rider_routes import assign_rider
from app.core.clock import now_utc
from app.db.session import get_db
from app.models import (
    Checkout, MarketplaceOrder, OrderStatus, Payment, Product, RiderInvite, Role, Shop,
    SupportTicket, User,
)
from app.schemas import (
    AdminOrderRead, AdminOverviewRead, AdminProductRead, AdminRiderRead, AdminTicketRead,
    ProductModeration, RiderActiveUpdate, RiderAssignment, RiderCreate,
    RiderInviteRead, TicketDecision,
)
from app.services.notify import notify_shop, notify_user
from app.services.payments import PaymentUnavailable, RazorpayPaymentGateway
from app.services.pricing import commission_paise
from app.services.registration import new_rider_code
from app.services.tracking import is_late

router = APIRouter()
_ACTIVE = ASSIGNED_STATUSES


def _rider_reads(db: Session, riders: list[User]) -> list[AdminRiderRead]:
    counts: dict[tuple[int, OrderStatus], int] = {
        (rider_id, order_status): count
        for rider_id, order_status, count in db.query(
            MarketplaceOrder.rider_id, MarketplaceOrder.status, func.count()
        )
        .filter(MarketplaceOrder.rider_id.in_([rider.id for rider in riders]))
        .group_by(MarketplaceOrder.rider_id, MarketplaceOrder.status)
        .all()
    }
    return [
        AdminRiderRead(
            id=rider.id,
            phone=rider.phone,
            full_name=rider.full_name,
            is_active=rider.is_active,
            rider_code=rider.rider_code,
            active_deliveries=sum(counts.get((rider.id, item), 0) for item in _ACTIVE),
            completed_deliveries=counts.get((rider.id, OrderStatus.delivered), 0),
        )
        for rider in riders
    ]


@router.get("/admin/overview", response_model=AdminOverviewRead)
def admin_overview(
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    orders = dict(
        db.query(MarketplaceOrder.status, func.count())
        .filter(MarketplaceOrder.checkout_id.is_not(None))
        .group_by(MarketplaceOrder.status)
        .all()
    )
    recent = db.query(MarketplaceOrder).filter(
        MarketplaceOrder.created_at >= now_utc() - timedelta(days=30),
        MarketplaceOrder.status != OrderStatus.cancelled,
        MarketplaceOrder.checkout_id.is_not(None),
    )
    delivered = db.query(MarketplaceOrder.subtotal_paise).filter(
        MarketplaceOrder.status == OrderStatus.delivered,
        MarketplaceOrder.checkout_id.is_not(None),
    ).all()
    return AdminOverviewRead(
        commission_paise=sum(commission_paise(row.subtotal_paise) for row in delivered),
        active_shops=recent.with_entities(MarketplaceOrder.shop_id).distinct().count(),
        active_customers=recent.with_entities(MarketplaceOrder.customer_id).distinct().count(),
        open_tickets=db.query(SupportTicket.id).filter(SupportTicket.status == "open").count(),
        approved_shops=db.query(Shop.id).filter(Shop.is_approved.is_(True)).count(),
        pending_shops=db.query(Shop.id).filter(Shop.is_approved.is_(False)).count(),
        customers=db.query(User.id).filter(User.role == Role.customer).count(),
        active_riders=db.query(User.id).filter(
            User.role == Role.rider, User.is_active.is_(True)
        ).count(),
        orders_by_status={item.value: orders.get(item, 0) for item in OrderStatus},
        delivered_sales_paise=sum(row.subtotal_paise for row in delivered),
    )


@router.get("/admin/riders", response_model=list[AdminRiderRead])
def list_riders(
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    riders = db.query(User).filter(User.role == Role.rider).order_by(User.full_name, User.id).all()
    return _rider_reads(db, riders)


@router.get("/admin/rider-invites", response_model=list[RiderInviteRead])
def list_rider_invites(
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    """Riders who have an ID but haven't registered with it yet."""
    return db.query(RiderInvite).order_by(RiderInvite.id.desc()).all()


@router.post(
    "/admin/rider-invites", response_model=RiderInviteRead, status_code=status.HTTP_201_CREATED
)
def invite_rider(
    payload: RiderCreate,
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    """Give a phone number a rider ID. The rider then registers with both."""
    role = db.query(User.role).filter(User.phone == payload.phone).scalar()
    if role is not None and role != Role.customer:
        raise HTTPException(
            status_code=409, detail=f"This phone number already has a {role.value} account."
        )
    if db.query(RiderInvite.id).filter(RiderInvite.phone == payload.phone).first() is not None:
        raise HTTPException(status_code=409, detail="This phone number already has a rider ID.")
    invite = RiderInvite(
        phone=payload.phone, full_name=payload.full_name, rider_code=new_rider_code(db)
    )
    db.add(invite)
    db.commit()
    return invite


@router.delete("/admin/rider-invites/{invite_id}", status_code=status.HTTP_204_NO_CONTENT)
def cancel_rider_invite(
    invite_id: int,
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    invite = db.get(RiderInvite, invite_id)
    if invite is None:
        raise HTTPException(status_code=404, detail="We couldn't find that rider ID.")
    db.delete(invite)
    db.commit()


@router.patch("/admin/riders/{rider_id}", response_model=AdminRiderRead)
def set_rider_active(
    rider_id: int,
    payload: RiderActiveUpdate,
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    rider = (
        db.query(User)
        .filter(User.id == rider_id, User.role == Role.rider)
        .with_for_update()
        .one_or_none()
    )
    if rider is None:
        raise HTTPException(status_code=404, detail="We couldn't find that rider.")
    current = _rider_reads(db, [rider])[0]
    if not payload.is_active and current.active_deliveries:
        raise HTTPException(
            status_code=409,
            detail="This rider still has deliveries in progress. Try again once they are finished.",
        )
    rider.is_active = payload.is_active
    db.commit()
    return _rider_reads(db, [rider])[0]


@router.get("/admin/orders", response_model=list[AdminOrderRead])
def active_orders(
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    checkouts = (
        db.query(Checkout)
        .options(
            selectinload(Checkout.orders).selectinload(MarketplaceOrder.shop),
            selectinload(Checkout.orders).selectinload(MarketplaceOrder.rider),
        )
        .filter(Checkout.status.not_in(["delivered", "cancelled"]))
        .order_by(Checkout.created_at, Checkout.id)
        .limit(200)
        .all()
    )
    return [_admin_order_read(checkout) for checkout in checkouts]


def _can_assign(checkout: Checkout) -> bool:
    statuses = {order.status for order in checkout.orders}
    return checkout.status == "confirmed" and not statuses & {
        OrderStatus.picked_up, OrderStatus.delivered,
    }


def _admin_order_read(checkout: Checkout) -> AdminOrderRead:
    rider = next((order.rider for order in checkout.orders if order.rider), None)
    return AdminOrderRead(
        checkout_id=checkout.id,
        status=checkout.status,
        area=checkout.address_area,
        total_paise=checkout.total_paise,
        shops=[order.shop.name for order in checkout.orders],
        order_statuses=[order.status.value for order in checkout.orders],
        rider_id=rider.id if rider else None,
        rider_name=rider.full_name if rider else None,
        is_late=any(is_late(order, now_utc()) for order in checkout.orders),
        can_assign=_can_assign(checkout),
        created_at=checkout.created_at,
    )


@router.post("/admin/orders/{checkout_id}/rider", response_model=AdminOrderRead)
def choose_rider(
    checkout_id: int,
    payload: RiderAssignment,
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    rider = db.query(User).filter(
        User.id == payload.rider_id, User.role == Role.rider, User.is_active.is_(True)
    ).with_for_update().one_or_none()
    if rider is None:
        raise HTTPException(status_code=404, detail="Choose an active rider.")
    checkout = db.query(Checkout).filter(Checkout.id == checkout_id).with_for_update().one_or_none()
    if checkout is None:
        raise HTTPException(status_code=404, detail="We couldn't find that order.")
    if not _can_assign(checkout):
        raise HTTPException(
            status_code=409,
            detail="A rider can be chosen after the order is confirmed and before pickup.",
        )
    previous = {order.rider_id for order in checkout.orders} - {None, rider.id}
    assign_rider(db, checkout, rider)
    for rider_id in previous:
        notify_user(db, rider_id, "Delivery moved", f"Order #{checkout.id} was given to another rider.")
    notify_user(db, rider.id, "New delivery", f"Order #{checkout.id} was assigned to you.")
    db.commit()
    db.expire_all()
    return _admin_order_read(db.get(Checkout, checkout_id))


def _product_read(product: Product) -> AdminProductRead:
    return AdminProductRead(
        id=product.id, name=product.name, brand=product.brand, unit=product.unit,
        price_paise=product.price_paise, shop_name=product.shop.name,
        is_available=product.is_available, is_blocked=product.is_blocked,
        block_reason=product.block_reason,
    )


@router.get("/admin/products", response_model=list[AdminProductRead])
def search_products(
    q: str = Query(default="", max_length=100),
    blocked: bool = False,
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    query = db.query(Product).join(Shop).options(selectinload(Product.shop))
    if blocked:
        query = query.filter(Product.is_blocked.is_(True))
    if q.strip():
        pattern = f"%{q.strip()}%"
        query = query.filter(
            Product.name.ilike(pattern) | Product.brand.ilike(pattern) | Shop.name.ilike(pattern)
        )
    return [_product_read(row) for row in query.order_by(Product.id.desc()).limit(50)]


@router.patch("/admin/products/{product_id}", response_model=AdminProductRead)
def moderate_product(
    product_id: int,
    payload: ProductModeration,
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    product = db.query(Product).filter(Product.id == product_id).with_for_update().one_or_none()
    if product is None:
        raise HTTPException(status_code=404, detail="We couldn't find that product.")
    if product.is_blocked != payload.is_blocked:
        product.is_blocked = payload.is_blocked
        product.is_available = not payload.is_blocked
        product.block_reason = payload.reason if payload.is_blocked else None
        notify_shop(
            db, product.shop,
            "Product hidden" if payload.is_blocked else "Product allowed again",
            f"{product.name}: {payload.reason}" if payload.is_blocked
            else f"{product.name} is visible to customers again.",
        )
    db.commit()
    return _product_read(product)


def _refundable(payment: Payment | None) -> int:
    if payment is None or payment.status not in {"recorded", "collected"}:
        return 0
    return payment.amount_paise - payment.refunded_paise


def _ticket_read(ticket: SupportTicket) -> AdminTicketRead:
    return AdminTicketRead(
        id=ticket.id, kind=ticket.kind, message=ticket.message, status=ticket.status,
        reply=ticket.reply, refund_paise=ticket.refund_paise, checkout_id=ticket.checkout_id,
        created_at=ticket.created_at, resolved_at=ticket.resolved_at,
        customer_name=ticket.user.full_name, customer_phone=ticket.user.phone,
        refundable_paise=_refundable(ticket.checkout.payment if ticket.checkout else None),
    )


@router.get("/admin/tickets", response_model=list[AdminTicketRead])
def list_tickets(
    ticket_status: str = Query(default="open", alias="status", pattern="^(open|resolved|rejected)$"),
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    rows = (
        db.query(SupportTicket)
        .options(
            selectinload(SupportTicket.user),
            selectinload(SupportTicket.checkout).selectinload(Checkout.payment),
        )
        .filter(SupportTicket.status == ticket_status)
        .order_by(SupportTicket.created_at, SupportTicket.id)
        .limit(200)
        .all()
    )
    return [_ticket_read(row) for row in rows]


@router.post("/admin/tickets/{ticket_id}/decision", response_model=AdminTicketRead)
def decide_ticket(
    ticket_id: int,
    payload: TicketDecision,
    _admin: User = Depends(require_roles(Role.admin)),
    db: Session = Depends(get_db),
):
    ticket = db.query(SupportTicket).filter(
        SupportTicket.id == ticket_id
    ).with_for_update().one_or_none()
    if ticket is None:
        raise HTTPException(status_code=404, detail="We couldn't find that request.")
    if ticket.status != "open":
        raise HTTPException(status_code=409, detail="This request was already answered.")
    note = ""
    if payload.refund_paise:
        payment = db.query(Payment).filter(
            Payment.checkout_id == ticket.checkout_id
        ).with_for_update().populate_existing().one_or_none()
        if payload.refund_paise > _refundable(payment):
            raise HTTPException(
                status_code=409, detail="The refund is more than the customer has paid."
            )
        if payment.provider == "razorpay":
            try:
                RazorpayPaymentGateway().refund(
                    payment.transaction_ref, payload.refund_paise, f"ticket-{ticket.id}"
                )
            except PaymentUnavailable as error:
                raise HTTPException(status_code=503, detail=str(error)) from error
        payment.refunded_paise += payload.refund_paise
        if payment.refunded_paise == payment.amount_paise:
            payment.status = "refunded"
        amount = f"₹{payload.refund_paise // 100}.{payload.refund_paise % 100:02d}"
        note = {
            "razorpay": f" Refund of {amount} was sent.",
            "cod": f" Refund of {amount} approved; our team will pay you directly.",
        }.get(payment.provider, f" Refund of {amount} recorded (test mode, no real money).")
    ticket.status = "resolved" if payload.decision == "resolve" else "rejected"
    ticket.reply = payload.reply
    ticket.refund_paise = payload.refund_paise
    ticket.resolved_at = now_utc()
    notify_user(db, ticket.user_id, "Help request answered", payload.reply + note)
    db.commit()
    return _ticket_read(ticket)
