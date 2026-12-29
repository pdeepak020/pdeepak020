"""What a shopkeeper should do today: prices, restocking, expiry and sales trends."""
import math
from collections import defaultdict
from datetime import date, timedelta

from sqlalchemy import func
from sqlalchemy.orm import Session, selectinload

from app.core.clock import as_utc, local_date, local_day_start, now_utc
from app.models import (
    CreditAccount, CreditEntry, MarketplaceOrder, OrderStatus, Product, PurchaseOrder,
    PurchaseOrderItem, Shop,
)
from app.schemas import (
    ExpiryOfferRead, InventoryProductRead, PriceCheckRead, RestockRead, SalesPointRead,
    ShopInsightsRead, TopItemRead,
)

_SOLD = (
    OrderStatus.confirmed, OrderStatus.packing, OrderStatus.ready, OrderStatus.picked_up,
    OrderStatus.delivered,
)
_SALES_DAYS = 14
_COVER_DAYS = 10
_RUNS_OUT_DAYS = 3
_EXPIRY_DAYS = 7
_EXPIRY_DISCOUNT_PERCENT = 20
_SHOWN = 6


def _key(product: Product) -> tuple[str, ...]:
    return tuple(
        " ".join(value.casefold().split())
        for value in (product.name, product.brand, product.unit, product.pack_size)
    )


def _price_checks(
    db: Session, shop: Shop, products: list[Product], sold: dict[int, float],
) -> tuple[int, int, list[PriceCheckRead]]:
    mine = [row for row in products if row.is_available and row.stock_quantity > 0]
    nearby: dict[tuple[str, ...], list[int]] = defaultdict(list)
    rows = db.query(Product).join(Shop).filter(
        Product.shop_id != shop.id, Shop.is_approved.is_(True), Product.is_available.is_(True),
        Product.stock_quantity > 0, Product.name.in_({row.name for row in mine}),
    )
    for row in rows:
        nearby[_key(row)].append(row.price_paise)
    compared = [(row, nearby[_key(row)]) for row in mine if nearby.get(_key(row))]
    dearer = [(row, prices) for row, prices in compared if min(prices) < row.price_paise]
    # Items that sell matter most, then the biggest gap.
    dearer.sort(key=lambda pair: (
        -sold.get(pair[0].id, 0), min(pair[1]) / pair[0].price_paise, pair[0].id,
    ))
    return len(compared), len(compared) - len(dearer), [
        PriceCheckRead(
            product=InventoryProductRead.model_validate(row), lowest_price_paise=min(prices),
            cheaper_shops=sum(price < row.price_paise for price in prices),
        )
        for row, prices in dearer[:_SHOWN]
    ]


def _restock(
    db: Session, shop: Shop, products: list[Product], sold: dict[int, float],
) -> list[RestockRead]:
    on_the_way = {
        product_id for (product_id,) in db.query(PurchaseOrderItem.product_id)
        .join(PurchaseOrder).filter(
            PurchaseOrder.shop_id == shop.id, PurchaseOrder.status == "pending"
        )
    }
    last_cost = dict(
        db.query(PurchaseOrderItem.product_id, PurchaseOrderItem.unit_cost_paise)
        .join(PurchaseOrder).filter(PurchaseOrder.shop_id == shop.id)
        .order_by(PurchaseOrder.created_at, PurchaseOrder.id).all()
    )
    advice = []
    for product in products:
        if product.id in on_the_way or not product.is_available:
            continue
        per_day = sold.get(product.id, 0) / _SALES_DAYS
        days_left = math.floor(product.stock_quantity / per_day) if per_day else None
        runs_out = days_left is not None and days_left <= _RUNS_OUT_DAYS
        if not runs_out and product.stock_quantity > product.low_stock_threshold:
            continue
        target = max(math.ceil(per_day * _COVER_DAYS), 2 * product.low_stock_threshold, 1)
        advice.append((product, per_day, days_left, max(1, target - product.stock_quantity)))
    advice.sort(key=lambda row: (
        row[2] is None, row[2] if row[2] is not None else row[0].stock_quantity, -row[1], row[0].id,
    ))
    return [
        RestockRead(
            product=InventoryProductRead.model_validate(product), sold_per_day=round(per_day, 1),
            days_left=days_left, suggested_quantity=quantity,
            unit_cost_paise=last_cost.get(product.id, product.price_paise),
        )
        for product, per_day, days_left, quantity in advice[:_SHOWN]
    ]


def _expiry_offers(products: list[Product], today: date) -> list[ExpiryOfferRead]:
    rows = []
    for product in products:
        if not product.expiry_date or not product.is_available or product.stock_quantity <= 0:
            continue
        days = (date.fromisoformat(product.expiry_date) - today).days
        if days > _EXPIRY_DAYS:
            continue
        offer = None
        if days >= 0:
            reduced = product.mrp_paise * (100 - _EXPIRY_DISCOUNT_PERCENT) // 10000 * 100
            if not 0 < reduced < product.price_paise:
                # The shop has already lowered the price of this one.
                continue
            offer = reduced
        rows.append(ExpiryOfferRead(
            product=InventoryProductRead.model_validate(product), days_left=days,
            offer_price_paise=offer,
        ))
    rows.sort(key=lambda row: (row.days_left, row.product.id))
    return rows[:_SHOWN]


def shop_insights(db: Session, shop: Shop) -> ShopInsightsRead:
    now = now_utc()
    today_start = local_day_start(now)
    products = db.query(Product).filter(
        Product.shop_id == shop.id, Product.is_blocked.is_(False)
    ).order_by(Product.id).all()
    orders = (
        db.query(MarketplaceOrder).options(selectinload(MarketplaceOrder.items))
        .filter(
            MarketplaceOrder.shop_id == shop.id, MarketplaceOrder.status.in_(_SOLD),
            MarketplaceOrder.created_at >= today_start - timedelta(days=29),
        ).all()
    )
    week_start = today_start - timedelta(days=6)
    days = {
        local_date(week_start + timedelta(days=offset, hours=12)): [0, 0] for offset in range(7)
    }
    last_week = 0
    sold: dict[int, float] = defaultdict(float)
    items: dict[str, list[float]] = defaultdict(lambda: [0.0, 0.0])
    customers: dict[int, int] = defaultdict(int)
    for order in orders:
        placed = as_utc(order.created_at)
        customers[order.customer_id] += 1
        day = days.get(local_date(placed))
        if day is not None:
            day[0] += order.subtotal_paise
            day[1] += 1
        elif placed >= week_start - timedelta(days=7):
            last_week += order.subtotal_paise
        for item in order.items:
            items[item.product_name][0] += item.quantity
            items[item.product_name][1] += item.quantity * item.unit_price_paise
            if item.product_id and placed >= now - timedelta(days=_SALES_DAYS):
                sold[item.product_id] += item.quantity
    compared, lowest, price_checks = _price_checks(db, shop, products, sold)
    dues = [
        due for (due,) in db.query(func.sum(CreditEntry.amount_paise))
        .join(CreditAccount).filter(CreditAccount.shop_id == shop.id)
        .group_by(CreditAccount.id) if due > 0
    ]
    return ShopInsightsRead(
        sales=[
            SalesPointRead(date=day, sales_paise=sales, order_count=count)
            for day, (sales, count) in days.items()
        ],
        week_sales_paise=sum(sales for sales, _ in days.values()),
        last_week_sales_paise=last_week,
        top_items=[
            TopItemRead(name=name, quantity=quantity, sales_paise=round(sales))
            for name, (quantity, sales) in sorted(
                items.items(), key=lambda row: (-row[1][1], row[0])
            )[:3]
        ],
        customer_count=len(customers),
        repeat_customer_count=sum(count > 1 for count in customers.values()),
        compared_count=compared, lowest_price_count=lowest, price_checks=price_checks,
        restock=_restock(db, shop, products, sold),
        expiry_offers=_expiry_offers(products, date.fromisoformat(local_date(now))),
        credit_due_paise=sum(dues), credit_customer_count=len(dues),
    )
