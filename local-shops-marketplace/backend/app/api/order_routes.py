"""Tracking, substitutions, packing, online payment, reorder and bills."""
import json
from datetime import timedelta

from fastapi import APIRouter, Depends, Header, HTTPException, Request
from fastapi.responses import HTMLResponse
from jose import JWTError, jwt
from sqlalchemy.orm import Session

from app.api.checkout_routes import (
    _add_order_event, _checkout_query, _owned_checkout, _serialize_checkout, _serialize_shop_order,
    _shop_order_for_user, recalculate_checkout,
)
from app.api.deps import get_current_user, require_roles
from app.api.routes import get_or_create_cart
from app.core.clock import now_utc
from app.core.config import settings
from app.core.security import ALGORITHM
from app.db.session import get_db
from app.models import (
    Address, CartItem, Checkout, MarketplaceOrder, OrderItem, OrderStatus, Payment, Product, Role,
    ShopStaff, SupportTicket, User,
)
from app.schemas import (
    CheckoutRead, InvoiceLinkRead, PackedUpdate, PaymentOrderRead, PaymentVerify, ReorderRead,
    ShopOrderRead, SubstitutionAnswer, SubstitutionProposal, TrackingRead,
)
from app.services.brands import full_name
from app.services.invoices import ensure_invoice_number, render_invoice
from app.services.notify import notify_admins, notify_shop, notify_user
from app.services.payments import (
    PaymentUnavailable, RazorpayPaymentGateway, payment_gateway, payment_signature_is_valid,
    webhook_signature_is_valid,
)
from app.services.pricing import unit_price_paise
from app.services.tracking import build_tracking, notify_late_orders, start_preparing

router = APIRouter()
_BILL_LINK_SECONDS = 300


@router.get("/checkouts/{checkout_id}/tracking", response_model=TrackingRead)
def track_checkout(
    checkout_id: int,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    notify_late_orders(db)
    checkout = _owned_checkout(db, checkout_id, user.id)
    address = db.get(Address, checkout.address_id) if checkout.address_id else None
    return build_tracking(checkout, address)


def _pending_item(order: MarketplaceOrder, item_id: int) -> OrderItem:
    item = next((row for row in order.items if row.id == item_id), None)
    if item is None:
        raise HTTPException(status_code=404, detail="We couldn't find that item in the order.")
    if order.status != OrderStatus.pending or order.checkout.status != "pending_confirmation":
        raise HTTPException(
            status_code=409, detail="Items can only change before the shop accepts the order."
        )
    return item


@router.post("/shop/orders/{order_id}/items/{item_id}/substitution", response_model=ShopOrderRead)
def propose_substitution(
    order_id: int,
    item_id: int,
    payload: SubstitutionProposal,
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    order = _shop_order_for_user(db, order_id, user, lock=True)
    item = _pending_item(order, item_id)
    product = db.query(Product).filter(
        Product.id == payload.product_id, Product.shop_id == order.shop_id,
        Product.is_available.is_(True),
    ).one_or_none()
    if product is None or product.id == item.product_id:
        raise HTTPException(status_code=404, detail="Choose a different item from your stock.")
    if product.stock_quantity < payload.quantity:
        raise HTTPException(
            status_code=409, detail=f"Only {product.stock_quantity} {product.unit} in stock."
        )
    item.substitute_product_id = product.id
    item.substitute = product
    item.substitute_quantity = payload.quantity
    item.substitute_price_paise = unit_price_paise(product, payload.quantity)
    new_name = full_name(product.brand, product.name)
    old_name = full_name(item.brand, item.product_name)
    _add_order_event(order, f"Shop offered {new_name} instead of {old_name}.")
    notify_user(
        db, order.customer_id, "Replacement offered",
        f"{order.shop.name}: {new_name} instead of {old_name}. Open the order to answer.",
    )
    db.commit()
    return _serialize_shop_order(order)


@router.post("/checkouts/{checkout_id}/items/{item_id}/substitution", response_model=CheckoutRead)
def answer_substitution(
    checkout_id: int,
    item_id: int,
    payload: SubstitutionAnswer,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    checkout = _owned_checkout(db, checkout_id, user.id, lock=True)
    order = next(
        (row for row in checkout.orders if any(item.id == item_id for item in row.items)), None
    )
    if order is None:
        raise HTTPException(status_code=404, detail="We couldn't find that item in the order.")
    item = _pending_item(order, item_id)
    if item.substitute is None:
        raise HTTPException(status_code=409, detail="There is no replacement to answer.")
    old_name = full_name(item.brand, item.product_name)
    if payload.accept:
        item.product_id = item.substitute_product_id
        item.product_name = item.substitute.name
        item.brand = item.substitute.brand
        item.quantity = item.substitute_quantity
        item.unit = item.substitute.unit
        item.unit_price_paise = item.substitute_price_paise
        item.gst_percent = item.substitute.gst_percent
        item.substitute = None
        item.substitute_quantity = item.substitute_price_paise = None
        message = f"Customer accepted {full_name(item.brand, item.product_name)} instead of {old_name}."
    else:
        if len(order.items) == 1:
            raise HTTPException(
                status_code=409,
                detail="This is the only item from this shop. Accept it or cancel the order.",
            )
        order.items.remove(item)
        message = f"Customer declined the replacement. {old_name} was removed."
    recalculate_checkout(db, checkout)
    _add_order_event(order, message)
    notify_shop(db, order.shop, "Replacement answered", f"Order #{order.id}: {message}")
    db.commit()
    return _serialize_checkout(_owned_checkout(db, checkout_id, user.id))


@router.patch("/shop/orders/{order_id}/items/{item_id}/packed", response_model=ShopOrderRead)
def mark_item_packed(
    order_id: int,
    item_id: int,
    payload: PackedUpdate,
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    order = _shop_order_for_user(db, order_id, user, lock=True)
    item = next((row for row in order.items if row.id == item_id), None)
    if item is None:
        raise HTTPException(status_code=404, detail="We couldn't find that item in the order.")
    if order.status != OrderStatus.packing:
        raise HTTPException(status_code=409, detail="Start packing this order first.")
    item.is_packed = payload.is_packed
    db.commit()
    return _serialize_shop_order(order)


@router.post("/checkouts/{checkout_id}/payment/order", response_model=PaymentOrderRead)
def create_payment_order(
    checkout_id: int,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    checkout = _owned_checkout(db, checkout_id, user.id, lock=True)
    if checkout.status != "awaiting_payment":
        raise HTTPException(
            status_code=409, detail="Payment opens after every shop confirms your items."
        )
    gateway = payment_gateway()
    if not isinstance(gateway, RazorpayPaymentGateway):
        return PaymentOrderRead(provider=gateway.provider, amount_paise=checkout.total_paise)
    payment = checkout.payment
    if payment is None or payment.provider_order_id is None:
        try:
            provider_order_id = gateway.create_order(checkout)
        except PaymentUnavailable as error:
            raise HTTPException(status_code=503, detail=str(error)) from error
        payment = payment or Payment(checkout_id=checkout.id)
        payment.method = checkout.payment_method
        payment.provider = gateway.provider
        payment.status = "created"
        payment.amount_paise = checkout.total_paise
        payment.provider_order_id = provider_order_id
        db.add(payment)
        db.commit()
    return PaymentOrderRead(
        provider=gateway.provider, amount_paise=payment.amount_paise,
        key_id=settings.razorpay_key_id, provider_order_id=payment.provider_order_id,
    )


def _record_online_payment(db: Session, checkout: Checkout, payment_id: str) -> None:
    """Safe to call twice: the app and the webhook can both report one payment."""
    payment = checkout.payment
    if payment.status in {"recorded", "refunded"}:
        return
    payment.status = "recorded"
    payment.transaction_ref = payment_id
    if checkout.status == "awaiting_payment":
        checkout.status = "confirmed"
        start_preparing(checkout)
        notify_user(db, checkout.customer_id, "Payment received", "Your shops can now prepare the order.")
        for order in checkout.orders:
            notify_shop(db, order.shop, "Order paid", f"Order #{order.id} is paid. Please start packing.")
    else:
        # Money arrived after a cancellation: put it in the refund queue.
        db.add(SupportTicket(
            user_id=checkout.customer_id, checkout_id=checkout.id, kind="payment",
            message="Automatic: payment arrived after this order was cancelled. Refund it.",
        ))
        notify_admins(db, "Refund needed", f"Order #{checkout.id} was paid after cancellation.")


@router.post("/checkouts/{checkout_id}/payment/verify", response_model=CheckoutRead)
def verify_payment(
    checkout_id: int,
    payload: PaymentVerify,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    checkout = _owned_checkout(db, checkout_id, user.id, lock=True)
    payment = checkout.payment
    if (
        payment is None
        or payment.provider_order_id != payload.provider_order_id
        or not payment_signature_is_valid(
            payload.provider_order_id, payload.payment_id, payload.signature
        )
    ):
        raise HTTPException(status_code=400, detail="This payment could not be verified.")
    _record_online_payment(db, checkout, payload.payment_id)
    db.commit()
    return _serialize_checkout(_owned_checkout(db, checkout_id, user.id))


@router.post("/payments/razorpay/webhook", include_in_schema=False)
async def razorpay_webhook(
    request: Request,
    x_razorpay_signature: str = Header(default=""),
    db: Session = Depends(get_db),
):
    body = await request.body()
    if not webhook_signature_is_valid(body, x_razorpay_signature):
        raise HTTPException(status_code=400, detail="Invalid signature.")
    event = json.loads(body)
    if event.get("event") == "payment.captured":
        entity = event["payload"]["payment"]["entity"]
        checkout_id = db.query(Payment.checkout_id).filter(
            Payment.provider_order_id == entity.get("order_id")
        ).scalar()
        if checkout_id is not None:
            checkout = _checkout_query(db).filter(Checkout.id == checkout_id).with_for_update().one()
            _record_online_payment(db, checkout, entity["id"])
            db.commit()
    return {"received": True}


@router.post("/checkouts/{checkout_id}/reorder", response_model=ReorderRead)
def reorder(
    checkout_id: int,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    """Put the same items back in the cart at today's price and stock."""
    checkout = _owned_checkout(db, checkout_id, user.id)
    cart = get_or_create_cart(db, user.id)
    in_cart = {row.product_id: row for row in cart.items}
    added, skipped = 0, []
    for item in (item for order in checkout.orders for item in order.items):
        product = db.get(Product, item.product_id) if item.product_id else None
        row = in_cart.get(item.product_id)
        quantity = int(item.quantity) + (row.quantity if row else 0)
        if (
            product is None or not product.is_available or not product.shop.is_approved
            or product.stock_quantity < quantity
        ):
            skipped.append(item.product_name)
            continue
        if row is None:
            row = CartItem(product_id=product.id, quantity=quantity)
            cart.items.append(row)
            in_cart[product.id] = row
        else:
            row.quantity = quantity
        added += 1
    db.commit()
    return ReorderRead(added_items=added, skipped_items=skipped)


@router.post("/shop-orders/{order_id}/bill-link", response_model=InvoiceLinkRead)
def create_bill_link(
    order_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Return a short-lived link, so a browser can open the bill without the login token."""
    order = db.get(MarketplaceOrder, order_id)
    allowed = order is not None and order.checkout_id is not None and (
        order.customer_id == user.id
        or order.shop.owner_id == user.id
        or db.query(ShopStaff.id).filter(
            ShopStaff.shop_id == order.shop_id, ShopStaff.user_id == user.id
        ).first() is not None
    )
    if not allowed:
        raise HTTPException(status_code=404, detail="We couldn't find that order.")
    if order.status != OrderStatus.delivered:
        raise HTTPException(status_code=409, detail="The bill is ready after delivery.")
    ensure_invoice_number(db, order)
    db.commit()
    token = jwt.encode({
        "bill": order.id, "exp": now_utc() + timedelta(seconds=_BILL_LINK_SECONDS),
    }, settings.jwt_secret_key, algorithm=ALGORITHM)
    return InvoiceLinkRead(path=f"/bills/{token}", expires_in_seconds=_BILL_LINK_SECONDS)


@router.get("/bills/{token}", response_class=HTMLResponse, include_in_schema=False)
def open_bill(token: str, db: Session = Depends(get_db)):
    try:
        order_id = int(jwt.decode(token, settings.jwt_secret_key, algorithms=[ALGORITHM])["bill"])
    except (JWTError, KeyError, ValueError) as error:
        raise HTTPException(
            status_code=404, detail="This bill link expired. Open it again from the app."
        ) from error
    order = db.get(MarketplaceOrder, order_id)
    if order is None or order.invoice_number is None:
        raise HTTPException(status_code=404, detail="We couldn't find that bill.")
    return HTMLResponse(render_invoice(order), headers={
        "Cache-Control": "no-store", "Referrer-Policy": "no-referrer",
    })
