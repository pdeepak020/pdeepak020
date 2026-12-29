"""Sample customers, riders, orders and shop records, so every screen has data to try.

All rows are marked as samples. The first shop of each category gets a sales history;
Sharma Daily Needs (the first shopkeeper login) gets a full working day.
"""
import random
from datetime import datetime, timedelta

from sqlalchemy.orm import Session

from app.core.clock import as_utc, local_day_start, now_utc
from app.models import (
    Address, BrandRating, Checkout, CreditAccount, CreditEntry, MarketplaceOrder, Notification, OrderEvent,
    OrderItem, OrderStatus, Payment, Product, PurchaseOrder, PurchaseOrderItem, QuoteRequest,
    Review, RiderInvite, Role, Shop, ShopCategory, Supplier, User,
)
from app.services.brands import NOT_BRANDS, brand_key
from app.services.checkout import (
    CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE as DELIVERY_FEE,
    SHOP_DELIVERY_CONTRIBUTION_PER_SHOP_PAISE as SHOP_SHARE,
)
from app.services.registration import is_valid_gstin

_CUSTOMERS = [
    ("+919999904001", "Riya Malhotra", "B-112, Block B"),
    ("+919999904002", "Arjun Mehta", "C-45, Block C"),
    ("+919999904003", "Farah Khan", "A-9, Block A"),
    ("+919999904004", "Suresh Nair", "D-201, Block D"),
    ("+919999904005", "Kiran Bisht", "E-17, Block E"),
    ("+919999904006", "Harpreet Kaur", "F-88, Block F"),
]
_RIDERS = [
    ("+919999900003", "RD-DEMO01", "Sample Rider"),
    ("+919999905001", "RD-DEMO02", "Imran Ansari"),
    ("+919999905002", "RD-DEMO03", "Rohit Bhati"),
]
# A rider ID that nobody has used yet, to try rider registration.
RIDER_INVITE = ("+919999905009", "RD-DEMO77", "New Sample Rider")
_REVIEWS = [
    (5, "Fast packing and fresh items."), (4, "Good prices. One item came late."),
    (5, "Very polite shopkeeper."), (3, "Bread was finished again."), (5, "My regular shop."),
]
_CREDIT = [
    ("Ramesh Tyagi", "+919999906001", [(84000, "Monthly groceries"), (-30000, "Cash")], 12),
    ("Sunita Devi", "+919999906002", [(26500, "Milk and bread")], 5),
    ("Block C Tea Stall", "+919999906003", [(145000, "Tea, sugar, milk"), (-100000, "UPI"),
                                            (62000, "Tea and sugar")], 3),
    ("Mohan Lal", "+919999906004", [(18000, "Atta"), (-18000, "Cash")], 9),
]
_OPEN = (OrderStatus.pending, OrderStatus.confirmed, OrderStatus.packing, OrderStatus.ready,
         OrderStatus.picked_up)
_STEPS = [
    ("pending", "Sent to the shop for availability confirmation.", 0),
    ("confirmed", "Shop confirmed the items and reserved stock.", 3),
    ("packing", "Shop is packing your items.", 5),
    ("ready", "Your items are packed and ready for pickup.", 14),
    ("picked_up", "The rider picked up your items and is on the way.", 19),
    ("delivered", "Your items were delivered.", 27),
]


def _sample_gstin() -> str:
    """A made-up number that passes the typing check. It belongs to no business."""
    start = "09AAAAA0000A1Z"
    return next(
        start + last for last in "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ" if is_valid_gstin(start + last)
    )


def _user(db: Session, phone: str, name: str, role: Role) -> User:
    user = db.query(User).filter(User.phone == phone).one_or_none()
    if user is None:
        user = User(phone=phone, full_name=name, role=role, is_sample=True)
        db.add(user)
        db.flush()
    return user


def _place(
    db: Session, customer: User, address: Address, baskets: list[tuple[Shop, list[tuple[Product, int]]]],
    status: OrderStatus, placed_at: datetime, *, rider: User | None = None, method: str = "cod",
) -> None:
    """One customer order, with one part for each shop, at the given step."""
    subtotals = [sum(row.price_paise * quantity for row, quantity in items) for _, items in baskets]
    fee = DELIVERY_FEE * len(baskets)
    is_done = status == OrderStatus.delivered
    checkout = Checkout(
        customer_id=customer.id, address_id=address.id, address_label=address.label,
        address_line=address.line, address_area=address.area, delivery_slot="asap",
        payment_method=method,
        status="delivered" if is_done
        else "pending_confirmation" if status == OrderStatus.pending else "confirmed",
        subtotal_paise=sum(subtotals), discount_paise=0, customer_delivery_fee_paise=fee,
        shop_contribution_paise=SHOP_SHARE * len(baskets), total_paise=sum(subtotals) + fee,
        created_at=placed_at,
        payment=Payment(
            method=method, provider="cod" if method == "cod" else "dev",
            status="recorded" if method != "cod" else "collected" if is_done else "due",
            amount_paise=sum(subtotals) + fee, created_at=placed_at,
        ),
    )
    last_step = [step for step, _, _ in _STEPS].index(status.value)
    for (shop, items), subtotal in zip(baskets, subtotals):
        order = MarketplaceOrder(
            customer_id=customer.id, shop_id=shop.id, status=status, subtotal_paise=subtotal,
            delivery_fee_paise=DELIVERY_FEE, shop_delivery_contribution_paise=SHOP_SHARE,
            total_paise=subtotal + DELIVERY_FEE, is_sample=True, created_at=placed_at,
            rider_id=rider.id if rider and status not in {OrderStatus.pending} else None,
            ready_by=(
                placed_at + timedelta(minutes=3 + shop.prep_minutes)
                if status != OrderStatus.pending else None
            ),
        )
        order.items = [
            OrderItem(
                product_id=row.id, shop_id=shop.id, product_name=row.name, brand=row.brand, quantity=quantity,
                unit=row.unit, unit_price_paise=row.price_paise, gst_percent=row.gst_percent,
                stock_deducted=status != OrderStatus.pending,
                is_packed=last_step >= 3,
            )
            for row, quantity in items
        ]
        order.events = [
            OrderEvent(status=step, message=message, created_at=placed_at + timedelta(minutes=after))
            for step, message, after in _STEPS[:last_step + 1]
        ]
        checkout.orders.append(order)
    db.add(checkout)


def _basket(rng: random.Random, products: list[Product], size: int) -> list[tuple[Product, int]]:
    """The first products are the shop's best sellers."""
    popular = products[:12]
    chosen = rng.sample(popular, min(size, len(popular)))
    if len(products) > 12 and rng.random() < 0.5:
        chosen.append(rng.choice(products[12:]))
    return [(row, rng.choice((1, 1, 1, 2, 2, 3))) for row in chosen]


def _on_sale(db: Session, shop: Shop) -> list[Product]:
    return db.query(Product).filter(
        Product.shop_id == shop.id, Product.is_sample.is_(True), Product.is_available.is_(True),
        Product.stock_quantity > 0,
    ).order_by(Product.id).all()


def _add_shop_records(db: Session, shop: Shop, customers: list[User]) -> None:
    """Papers, stock alerts, suppliers, price questions, reviews and credit for one shop."""
    shop.gstin = shop.gstin or _sample_gstin()
    shop.pan = shop.pan or "AAAAA0000A"
    shop.fssai_license = shop.fssai_license or "10000000000000"
    shop.bank_ifsc = shop.bank_ifsc or "SBIN0000000"
    owner = db.get(User, shop.owner_id)
    shop.account_holder_name = shop.account_holder_name or owner.full_name

    products = _on_sale(db, shop)
    today = now_utc().date()
    for position, product in enumerate(products):
        if product.expiry_date and product.expiry_date <= (today + timedelta(days=8)).isoformat():
            product.expiry_date = (today + timedelta(days=12 + position % 9)).isoformat()
    for product, days in zip(products[14:18], (-1, 1, 3, 6)):
        product.expiry_date = (today + timedelta(days=days)).isoformat()
        product.price_paise = max(product.price_paise, product.mrp_paise * 94 // 10000 * 100)

    supplier = db.query(Supplier).filter(Supplier.is_sample.is_(True)).order_by(Supplier.id).first()
    now = now_utc()
    for rows, status, days in ((products[6:9], "pending", 1), (products[2:6], "received", 9)):
        items = [
            PurchaseOrderItem(
                product_id=row.id, product_name=row.name, quantity=20, unit=row.unit,
                received_quantity=20 if status == "received" else 0,
                unit_cost_paise=row.price_paise * 88 // 100,
            ) for row in rows
        ]
        db.add(PurchaseOrder(
            shop_id=shop.id, supplier_id=supplier.id, status=status, items=items,
            total_paise=sum(item.quantity * item.unit_cost_paise for item in items),
            created_at=now - timedelta(days=days),
            received_at=now - timedelta(days=days - 2) if status == "received" else None,
        ))
    for customer, (name, quantity, unit) in zip(
        customers, (("Quinoa", 1, "kg"), ("Almond milk", 2, "litre"))
    ):
        db.add(QuoteRequest(
            customer_id=customer.id, shop_id=shop.id, name=name, quantity=quantity, unit=unit,
        ))
    for customer, (rating, comment) in zip(customers, _REVIEWS):
        db.add(Review(
            shop_id=shop.id, customer_id=customer.id, rating=rating, comment=comment,
            is_sample=True,
        ))
    for name, phone, entries, days in _CREDIT:
        db.add(CreditAccount(
            shop_id=shop.id, name=name, phone=phone, created_at=now - timedelta(days=days + 10),
            entries=[
                CreditEntry(
                    amount_paise=amount, note=note,
                    created_at=now - timedelta(days=days + len(entries) - position),
                ) for position, (amount, note) in enumerate(entries)
            ],
        ))


def _add_history(
    db: Session, rng: random.Random, shop: Shop, people: list[tuple[User, Address]],
    riders: list[User], days: int, per_day: tuple[int, int],
) -> None:
    products = _on_sale(db, shop)
    today = local_day_start()
    for day in range(days, 0, -1):
        # A little busier each week, and on weekends.
        date = today - timedelta(days=day)
        extra = int(day < 7) + int((date + timedelta(hours=6)).weekday() >= 5)
        for _ in range(rng.randint(*per_day) + extra):
            customer, address = rng.choice(people)
            _place(
                db, customer, address, [(shop, _basket(rng, products, rng.randint(2, 4)))],
                OrderStatus.delivered, date + timedelta(minutes=rng.randint(9 * 60, 20 * 60)),
                rider=rng.choice(riders), method=rng.choice(("cod", "cod", "upi")),
            )


def _run_low(db: Session, shop: Shop) -> None:
    """Some best sellers are nearly or fully sold out."""
    # The sample customer's first order can still be placed again.
    needed = {
        product_id for (product_id,) in db.query(OrderItem.product_id).join(MarketplaceOrder)
        .join(User, User.id == MarketplaceOrder.customer_id).filter(User.phone == "+919999900001")
    }
    popular = [row for row in _on_sale(db, shop)[:12] if row.id not in needed]
    for product, stock in zip(popular, (4, 0, 3, 2, 0)):
        product.stock_quantity = stock


def _add_today(
    db: Session, rng: random.Random, shops: list[Shop], people: list[tuple[User, Address]],
    riders: list[User],
) -> None:
    """Live orders at every step for the first shop, and one new order for the others."""
    now = now_utc()
    first, second, *_ = shops
    # Enough stock to accept every waiting order.
    stock = {
        shop.id: [row for row in _on_sale(db, shop) if row.stock_quantity >= 12] for shop in shops
    }

    def add(status, minutes, *, at=(first,), rider=None, method="cod", person=0):
        customer, address = people[person % len(people)]
        _place(
            db, customer, address,
            [(shop, _basket(rng, stock[shop.id], 3)) for shop in at],
            status, now - timedelta(minutes=minutes), rider=rider, method=method,
        )

    for person, minutes in enumerate((2, 6, 9)):
        add(OrderStatus.pending, minutes, person=person)
    add(OrderStatus.packing, 11, person=3)
    add(OrderStatus.ready, 18, person=4)
    add(OrderStatus.ready, 21, person=5, method="upi")
    # One customer order collected from two shops.
    add(OrderStatus.ready, 24, person=0, at=(first, second))
    add(OrderStatus.ready, 26, person=1, rider=riders[0])
    add(OrderStatus.picked_up, 31, person=2, rider=riders[0])
    for person, minutes in enumerate((70, 115, 160, 220)):
        add(OrderStatus.delivered, minutes, person=person + 2, rider=riders[person % 2])
    for position, shop in enumerate(shops[1:]):
        add(OrderStatus.pending, 4 + position, at=(shop,), person=position)
    for shop in shops:
        db.add(Notification(
            user_id=shop.owner_id, title="New order",
            body="A customer sent an order. Accept or reject it from Orders.",
        ))


def _finish_old_orders(db: Session, customers: list[User]) -> None:
    """Yesterday's sample orders should not stay open for ever."""
    open_orders = db.query(MarketplaceOrder).filter(
        MarketplaceOrder.is_sample.is_(True), MarketplaceOrder.status.in_(_OPEN),
        MarketplaceOrder.customer_id.in_([row.id for row in customers]),
        MarketplaceOrder.created_at < local_day_start(),
    ).all()
    for order in open_orders:
        order.status = OrderStatus.delivered
        order.events.append(OrderEvent(
            status="delivered", message="Your items were delivered.",
            created_at=as_utc(order.created_at) + timedelta(minutes=30),
        ))
        order.checkout.status = "delivered"
        if order.checkout.payment.status == "due":
            order.checkout.payment.status = "collected"


def add_brand_ratings(db: Session, customers: list[User]) -> None:
    """Made-up stars from the sample customers for the brands they bought."""
    ids = [row.id for row in customers]
    if db.query(BrandRating.id).filter(BrandRating.customer_id.in_(ids)).first():
        return
    bought = db.query(MarketplaceOrder.customer_id, OrderItem.product_name, OrderItem.brand).join(
        OrderItem, OrderItem.order_id == MarketplaceOrder.id
    ).filter(
        MarketplaceOrder.customer_id.in_(ids), MarketplaceOrder.status == OrderStatus.delivered,
    ).distinct()
    for customer_id, *key in sorted({(row[0], *brand_key(row[1], row[2])) for row in bought}):
        name, brand = key
        if brand not in NOT_BRANDS:
            rng = random.Random(f"{customer_id}/{name}/{brand}")
            db.add(BrandRating(
                customer_id=customer_id, item_name=name, brand=brand, is_sample=True,
                rating=rng.choice((3, 4, 4, 5, 5, 5)),
            ))


def add_sample_activity(db: Session) -> None:
    """Safe to run again: history is added once, live orders once a day."""
    shops = []
    for category in ShopCategory:
        rows = db.query(Shop).filter(
            Shop.is_sample.is_(True), Shop.category == category
        ).order_by(Shop.id)
        # Two grocery shops, so one customer order can come from both.
        shops += rows.limit(2 if category == ShopCategory.kirana else 1).all()
    shops.sort(key=lambda shop: shop.id)
    is_new = db.query(User.id).filter(User.phone == _CUSTOMERS[0][0]).first() is None

    customers = [_user(db, phone, name, Role.customer) for phone, name, _ in _CUSTOMERS]
    riders = []
    for phone, code, name in _RIDERS:
        rider = _user(db, phone, name, Role.rider)
        rider.rider_code = rider.rider_code or code
        riders.append(rider)
    if is_new:
        for customer, (_, _, line) in zip(customers, _CUSTOMERS):
            db.add(Address(
                user_id=customer.id, label="Home", line=line, area="Delta 1, Greater Noida",
                is_default=True,
            ))
    db.flush()
    addresses = {
        row.user_id: row for row in db.query(Address)
        .filter(Address.user_id.in_([customer.id for customer in customers]))
        .order_by(Address.id.desc())
    }
    people = [(row, addresses[row.id]) for row in customers if row.id in addresses]
    if not people:
        return

    if is_new:
        rng = random.Random(7)
        _add_shop_records(db, shops[0], customers)
        db.flush()
        _add_history(db, rng, shops[0], people, riders, 30, (2, 4))
        _run_low(db, shops[0])
        for shop in shops[1:]:
            _add_history(db, rng, shop, people, riders, 14, (0, 2))
        phone, code, name = RIDER_INVITE
        if db.query(User.id).filter(User.phone == phone).first() is None:
            db.add(RiderInvite(phone=phone, rider_code=code, full_name=name))

    has_today = db.query(MarketplaceOrder.id).filter(
        MarketplaceOrder.is_sample.is_(True), MarketplaceOrder.created_at >= local_day_start(),
        MarketplaceOrder.customer_id.in_([row.id for row in customers]),
    ).first()
    if has_today is None:
        _finish_old_orders(db, customers)
        _add_today(db, random.Random(now_utc().toordinal()), shops, people, riders)
        yesterday = (now_utc() - timedelta(days=2)).date().isoformat()
        for product in db.query(Product).filter(
            Product.is_sample.is_(True), Product.expiry_date < yesterday
        ):
            # The shop restocked it.
            product.expiry_date = (now_utc() + timedelta(days=6)).date().isoformat()
    db.flush()
    add_brand_ratings(db, customers)
    db.commit()
