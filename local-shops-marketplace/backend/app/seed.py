import argparse
import json
import math
import zlib
from datetime import timedelta
from functools import lru_cache
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.clock import now_utc
from app.db.base import Base
from app.db.session import SessionLocal, engine
from app.models import (
    Address, CartItem, Checkout, Coupon, CreditAccount, CreditEntry, DeviceToken, FavouriteShop, MarketplaceOrder,
    MissedDemand, Notification, OrderEvent, OrderItem, OrderStatus, Payment, Product,
    BrandRating, PurchaseOrder, PurchaseOrderItem, QuoteRequest, Review, RiderInvite, Role, SavedList, SavedListItem,
    SavedListMember, Shop, ShopCategory, ShopStaff, ShoppingCart, Supplier, SupportTicket, User,
)
from app.sample_activity import RIDER_INVITE, add_sample_activity
from app.services.item_types import aisle_for

HOME_LATITUDE, HOME_LONGITUDE = 28.4744, 77.5040

# Example rates only. Each shop must set the correct GST rate for its own products.
SAMPLE_GST_PERCENT = {
    ShopCategory.kirana: 5, ShopCategory.wholesale: 5, ShopCategory.pooja: 5,
    ShopCategory.bakery: 5, ShopCategory.medical: 5, ShopCategory.nursery: 0,
    ShopCategory.hardware: 18, ShopCategory.stationery_electrical: 18,
}
# Days until expiry for categories whose items expire.
SAMPLE_EXPIRY_DAYS = {
    ShopCategory.bakery: 4, ShopCategory.kirana: 150, ShopCategory.wholesale: 180,
    ShopCategory.medical: 400,
}
_FRESH_AISLES = {"dairy", "bread"}
# Brands, photos and pack numbers of real products from Open Food Facts
# (openfoodfacts.org: data ODbL, photos CC BY-SA). Prices and stock are made up.
_SAMPLE_PRODUCTS_FILE = Path(__file__).with_name("sample_products.json")
_BAKERY_AISLES = {"bread", "biscuits"}
_WHOLESALE_AISLES = {"atta", "oil", "masala", "biscuits", "drinks"}

SHOP_NAMES = {
    ShopCategory.kirana: [
        "Sharma Daily Needs", "Delta Fresh Mart", "Apna Kirana Corner",
        "Om Sai General Store", "Gupta Grocery & Dairy",
        "Shree Balaji Provision Store", "Sunrise Daily Needs",
        "Nandini Super Store", "Goyal Food & Grocery", "Verma General Store",
    ],
    ShopCategory.hardware: [
        "BuildWell Hardware", "Delta Tools & Paints", "Shree Ram Hardware",
        "Modern Home Fix", "Gupta Sanitary & Hardware",
        "Noida Power Tools", "Saini Paint House", "Metro Pipe & Fittings",
        "A-One Building Supplies", "Yadav Electrical Hardware",
    ],
    ShopCategory.pooja: [
        "Shubh Pooja Store", "Maa Durga Pooja Bhandar", "Radha Krishna Pooja",
        "Shree Ganesh Samagri", "Om Divine Store", "Vrindavan Pooja House",
        "Aastha Pooja Samagri", "Shankar Deep & Dhoop", "Navratna Puja Store",
        "Prem Mandir Pooja Corner",
    ],
    ShopCategory.wholesale: [
        "Greater Noida Wholesale Hub", "Omkar Wholesale Bazaar",
        "Delta Bulk Mart", "Bansal Wholesale Traders",
        "R.K. Grocery Distributors", "Cityline Wholesale Store",
        "Jai Maa Traders", "Prime Value Wholesale", "Aggarwal Bulk Supplies",
        "Shree Ganesh Wholesale Depot",
    ],
    ShopCategory.nursery: [
        "Green Leaf Nursery", "Sanjay Plant Nursery", "Nature's Basket Nursery",
        "Ganga Garden Centre", "Urban Roots Nursery",
        "Shree Krishna Plant House", "Blooming Buds Nursery",
        "Green Valley Garden Store", "Vriksh Nursery", "Flora Home Gardens",
    ],
    ShopCategory.medical: [
        "Delta Care Medical", "LifeLine Pharmacy", "Sharma Medical Store",
        "MedPlus Delta Corner", "Aarogya Chemist", "Jan Aushadhi Store",
        "Health First Pharmacy", "Gupta Medical Hall",
        "Wellness Family Chemist", "CityCare Pharmacy",
    ],
    ShopCategory.stationery_electrical: [
        "Stationery & Electrical House", "Classmate Stationers",
        "Brightline Electricals", "Shree Balaji Book & Pen",
        "Delta School Supplies", "Gupta Electrical & Stationery",
        "A to Z Stationery House", "Voltage Electrical Store",
        "Campus Corner Stationers", "Shakti Electrical & Books",
    ],
    ShopCategory.bakery: [
        "Bittu Bakery", "Fresh Crust Bakers", "Delta Oven & Bakes",
        "The Daily Loaf", "Sharma Cake House", "Bake n Bite",
        "Noida Bread Basket", "Sweet Oven Bakery",
        "Crumb & Cream Bakehouse", "Sunrise Bread Corner",
    ],
}

CATEGORY_DESCRIPTIONS = {
    ShopCategory.kirana: "Daily groceries, household essentials and fresh staples",
    ShopCategory.hardware: "Tools, plumbing, paint and home repair supplies",
    ShopCategory.pooja: "Pooja samagri, diya, incense and festival essentials",
    ShopCategory.wholesale: "Bulk grocery and household supplies with quantity deals",
    ShopCategory.nursery: "Indoor plants, pots, soil and garden care",
    ShopCategory.medical: "Everyday pharmacy, first aid and personal care",
    ShopCategory.stationery_electrical: "School stationery, books and home electricals",
    ShopCategory.bakery: "Fresh bread, biscuits, savouries and celebration cakes",
}

SHOP_SPECS = [
    (
        name,
        category,
        round(0.35 + position * 0.27 + category_index * 0.04, 2),
        CATEGORY_DESCRIPTIONS[category],
    )
    for category_index, (category, names) in enumerate(SHOP_NAMES.items())
    for position, name in enumerate(names)
]

OWNER_NAMES = [
    "Amit Sharma", "Sunita Verma", "Rakesh Gupta", "Pooja Singh",
    "Manoj Yadav", "Neha Agarwal", "Vikas Kumar", "Anita Mishra",
    "Sanjay Jain", "Kavita Chauhan", "Deepak Rawat", "Meena Joshi",
    "Rajesh Saini", "Priya Saxena", "Arun Bansal", "Rekha Tiwari",
    "Nitin Goyal", "Seema Pandey", "Mohit Arora", "Shalini Das",
]

CATALOG = {
    ShopCategory.kirana: [
        ("Wheat flour", "Aashirvaad", "kg", 5500), ("Basmati rice", "India Gate", "kg", 11500),
        ("Toor dal", "Tata Sampann", "kg", 14500), ("Mustard oil", "Fortune", "litre", 15500),
        ("Sugar", "Madhur", "kg", 4800), ("Salt", "Tata", "kg", 2200),
        ("Tea", "Tata Tea", "packet", 12000), ("Bath soap", "Dove", "piece", 5500),
        ("Dishwash bar", "Vim", "piece", 2500), ("Turmeric powder", "Everest", "packet", 3200),
        ("Cow ghee", "Amul", "packet", 31000), ("Milk", "Mother Dairy", "litre", 6800),
        ("Maida", "Rajdhani", "kg", 4600), ("Detergent powder", "Surf Excel", "packet", 14500),
        ("Refined oil", "Fortune", "litre", 14200), ("Vermicelli", "Bambino", "packet", 4500),
        ("Dry fruits mix", "Local", "packet", 39900), ("Candles", "Local", "packet", 4000),
        ("Bath soap", "Lifebuoy", "piece", 3600), ("Bath soap", "Dettol", "piece", 4500),
        ("Dishwash bar", "Exo", "piece", 2000), ("Detergent powder", "Ariel", "packet", 15500),
        ("Detergent powder", "Tide", "packet", 11800), ("Turmeric powder", "MDH", "packet", 3500),
        ("Red chilli powder", "Everest", "packet", 4800), ("Red chilli powder", "MDH", "packet", 5200),
        ("Garam masala", "Everest", "packet", 6800), ("Garam masala", "MDH", "packet", 7400),
        ("Eggs", "Local", "piece", 700), ("Potato", "Local", "kg", 3000),
        ("Onion", "Local", "kg", 4000), ("Tomato", "Local", "kg", 4500),
    ],
    ShopCategory.hardware: [
        ("Wall putty", "Birla", "kg", 4200), ("LED bulb 9W", "Havells", "piece", 9500),
        ("PVC pipe 1 inch", "Finolex", "piece", 12500), ("Tap washer", "Local", "piece", 1000),
        ("Paint brush 2 inch", "Asian Paints", "piece", 8500), ("White cement", "JK", "kg", 3800),
        ("Screw set", "Anchor", "packet", 4500), ("Electrical tape", "Anchor", "piece", 1800),
        ("Door latch", "Godrej", "piece", 16500), ("Hammer", "Taparia", "piece", 24900),
    ],
    ShopCategory.pooja: [
        ("Camphor", "Mangalam", "packet", 3500), ("Cotton wicks", "Local", "packet", 2500),
        ("Incense sticks", "Cycle", "packet", 4500), ("Brass diya", "Local", "piece", 9900),
        ("Pooja oil", "Patanjali", "litre", 13500), ("Kumkum", "Local", "packet", 1500),
        ("Pooja thali", "Local", "piece", 22500), ("Matchbox", "Ship", "piece", 1000),
        ("Gangajal", "Patanjali", "bottle", 3000), ("Havan samagri", "Local", "packet", 6500),
        ("Coconut", "Local", "piece", 4000), ("Marigold garland", "Local", "piece", 3000),
        ("Gulal", "Local", "packet", 3000), ("Candles", "Local", "packet", 3800),
    ],
    ShopCategory.wholesale: [
        ("Wheat flour", "Aashirvaad", "kg", 5200), ("Basmati rice", "India Gate", "kg", 10800),
        ("Toor dal", "Tata Sampann", "kg", 13800), ("Mustard oil", "Fortune", "litre", 14900),
        ("Sugar", "Madhur", "kg", 4500), ("Salt", "Tata", "kg", 1900),
        ("Tea", "Tata Tea", "packet", 11200), ("Bath soap", "Dove", "piece", 5200),
        ("Dishwash bar", "Vim", "piece", 2200), ("Turmeric powder", "Everest", "packet", 2900),
        ("Cow ghee", "Amul", "packet", 29500), ("Maida", "Rajdhani", "kg", 4200),
        ("Detergent powder", "Surf Excel", "packet", 13600), ("Refined oil", "Fortune", "litre", 13500),
        ("Vermicelli", "Bambino", "packet", 4100), ("Dry fruits mix", "Local", "packet", 37500),
    ],
    ShopCategory.nursery: [
        ("Tulsi plant", "Green Leaf", "piece", 8000), ("Money plant", "Green Leaf", "piece", 12000),
        ("Rose plant", "Green Leaf", "piece", 15000), ("Potting soil", "Garden Mix", "kg", 3500),
        ("Terracotta pot", "Local", "piece", 9000), ("Neem cake", "Organic", "kg", 6000),
        ("Coco peat", "Garden Mix", "packet", 7500), ("Marigold seeds", "Ugaoo", "packet", 4000),
        ("Watering can", "Local", "piece", 18000), ("Jasmine plant", "Green Leaf", "piece", 14000),
    ],
    ShopCategory.medical: [
        ("Paracetamol 500mg", "Generic", "strip", 1800), ("ORS sachet", "Electral", "piece", 2100),
        ("Adhesive bandage", "Hansaplast", "packet", 3500), ("Hand sanitizer", "Dettol", "bottle", 6500),
        ("Cotton roll", "Generic", "piece", 4000), ("Digital thermometer", "Dr Morepen", "piece", 22500),
        ("Antiseptic liquid", "Dettol", "bottle", 9500), ("Face masks", "Generic", "packet", 5000),
        ("Vitamin C tablets", "Limcee", "strip", 2000), ("Baby diapers", "Pampers", "packet", 29900),
    ],
    ShopCategory.stationery_electrical: [
        ("Notebook  long", "Classmate", "piece", 5500), ("Ball pen blue", "Cello", "piece", 1000),
        ("Pencil pack", "Nataraj", "packet", 3000), ("A4 paper", "JK", "ream", 27500),
        ("LED bulb 9W", "Havells", "piece", 9900), ("Extension board", "GM", "piece", 29900),
        ("Phone charger cable", "Portronics", "piece", 19900), ("Glue stick", "Fevistik", "piece", 2500),
        ("Marker pen", "Camlin", "piece", 2500), ("AA battery pair", "Duracell", "packet", 4500),
    ],
    ShopCategory.bakery: [
        ("Brown bread", "Fresh Bake", "loaf", 5500), ("Milk bread", "Fresh Bake", "loaf", 4500),
        ("Butter cookies", "Bittu", "packet", 6000), ("Rusk", "Bittu", "packet", 5000),
        ("Chocolate muffin", "Bittu", "piece", 3500), ("Pav bread", "Fresh Bake", "packet", 4000),
        ("Veg puff", "Bittu", "piece", 2500), ("Plain cake", "Bittu", "piece", 18000),
        ("Khari biscuit", "Bittu", "packet", 5500), ("Cupcake", "Bittu", "piece", 4500),
        ("Sweets box", "Bittu", "packet", 32000), ("Khoya", "Local", "kg", 38000),
    ],
}


@lru_cache
def packaged_products() -> tuple[dict, ...]:
    return tuple(json.loads(_SAMPLE_PRODUCTS_FILE.read_text(encoding="utf-8")))


@lru_cache
def sample_items(category: ShopCategory) -> tuple[dict, ...]:
    """Everything sample shops of this category can stock; `core` items are in all of them."""
    packaged = {(row["name"], row["brand"]): row for row in packaged_products()}
    items = []
    for name, brand, unit, price in CATALOG[category]:
        details = packaged.get((name, brand), {})
        items.append({
            "name": name, "brand": brand, "unit": unit, "price_paise": price, "core": True,
            "pack_size": details.get("pack_size", "") if details.get("unit") == unit else "",
            "image_url": details.get("image_url"),
            "nutrition": details.get("nutrition"), "barcode": details.get("barcode"),
        })
    listed = {(row["name"], row["brand"]) for row in items}
    aisles = {
        ShopCategory.bakery: _BAKERY_AISLES, ShopCategory.wholesale: _WHOLESALE_AISLES,
    }.get(category)
    if category in {ShopCategory.kirana, ShopCategory.bakery, ShopCategory.wholesale}:
        for row in packaged_products():
            if (row["name"], row["brand"]) in listed:
                continue
            if aisles is not None and aisle_for(row["name"], category) not in aisles:
                continue
            price = row["price_paise"]
            if category == ShopCategory.wholesale:
                price = price * 94 // 10000 * 100
            items.append({**row, "price_paise": price, "core": False})
    return tuple(items)


def shop_stocks(item: dict, position: int, shop_index: int) -> bool:
    """Leaves some brands out of each shop, so shops differ as real ones do."""
    return item["core"] or (shop_index * 5 + position * 3) % 7 not in {0, 3}


def sample_mrp(name: str, brand: str, price_paise: int) -> int:
    percent = (5, 8, 10, 12, 15, 20)[zlib.crc32(f"{name}|{brand}".encode()) % 6]
    return price_paise + max(1, round(price_paise * percent / 10000)) * 100


def sample_price(shop_name: str, item: dict) -> int:
    """Shops charge a little more or less for the same pack, as real ones do."""
    price = item["price_paise"]
    if price < 2000:
        return price
    percent = zlib.crc32(f"{shop_name}|{item['name']}|{item['brand']}".encode()) % 15 - 9
    mrp = sample_mrp(item["name"], item["brand"], price)
    return min(mrp - 100, round(price * (100 + percent) / 10000) * 100)


def attach_legacy_sample_orders(db: Session) -> None:
    legacy_orders = (
        db.query(MarketplaceOrder)
        .options(selectinload(MarketplaceOrder.items))
        .filter(
            MarketplaceOrder.is_sample.is_(True),
            MarketplaceOrder.checkout_id.is_(None),
        )
        .all()
    )
    for order in legacy_orders:
        shop_ids = {item.shop_id for item in order.items}
        address = (
            db.query(Address)
            .filter(
                Address.user_id == order.customer_id,
                Address.is_default.is_(True),
            )
            .order_by(Address.id)
            .first()
        )
        if len(shop_ids) != 1 or address is None:
            continue
        checkout = Checkout(
            customer_id=order.customer_id,
            address_id=address.id,
            address_label=address.label,
            address_line=address.line,
            address_area=address.area,
            delivery_slot="asap",
            payment_method="cod",
            status=order.status.value,
            subtotal_paise=order.subtotal_paise,
            discount_paise=0,
            customer_delivery_fee_paise=order.delivery_fee_paise,
            shop_contribution_paise=0,
            total_paise=order.total_paise,
        )
        db.add(checkout)
        db.flush()
        order.checkout_id = checkout.id
        order.shop_id = next(iter(shop_ids))
        order.events.append(OrderEvent(
            status=order.status.value,
            message="Sample past order delivered.",
        ))


def fill_sample_details(shop: Shop, products: list[Product], index: int) -> None:
    """Fill newer fields once, so later edits made in the app are kept."""
    if shop.latitude is None:
        # Place shops in a circle around home at their listed distance.
        angle = math.radians(index * 137.5)
        shop.latitude = HOME_LATITUDE + shop.distance_km / 111.2 * math.cos(angle)
        shop.longitude = HOME_LONGITUDE + shop.distance_km / (
            111.2 * math.cos(math.radians(HOME_LATITUDE))
        ) * math.sin(angle)
        shop.prep_minutes = 10 + index % 4 * 5
    categories = list(ShopCategory)
    codes = {(row["name"], row["brand"]): row["barcode"] for row in sample_items(shop.category)
             if "barcode" in row}
    for position, product in enumerate(products):
        if product.barcode is not None:
            continue
        # The leading 2 marks in-store codes, so these never match real packs.
        product.barcode = codes.get((product.name, product.brand)) or (
            f"2{categories.index(shop.category):03d}{position:09d}"
        )
        product.gst_percent = SAMPLE_GST_PERCENT[shop.category]
        days = SAMPLE_EXPIRY_DAYS.get(shop.category)
        if days and aisle_for(product.name, shop.category) in _FRESH_AISLES:
            days = min(days, 5)
        elif days:
            days += position % 18 * 9
        if days and product.expiry_date is None:
            product.expiry_date = (now_utc() + timedelta(days=days)).date().isoformat()
        if shop.category in {ShopCategory.wholesale, ShopCategory.kirana} and (
            product.bulk_min_quantity is None
        ):
            product.bulk_min_quantity = 10 if shop.category == ShopCategory.wholesale else 15
            product.bulk_price_paise = product.price_paise * 94 // 100


def ensure_sample_shops(db: Session, customer: User) -> list[Shop]:
    existing = {
        shop.name: shop
        for shop in db.query(Shop).filter(Shop.is_sample.is_(True)).all()
    }
    shops = []
    for index, (name, category, distance, description) in enumerate(
        SHOP_SPECS,
        start=1,
    ):
        shop = existing.get(name)
        if shop is None:
            owner_phone = f"+919999901{index:03d}"
            if db.query(User.id).filter(User.phone == owner_phone).first():
                owner_phone = f"+919999903{index:03d}"
            owner = User(
                phone=owner_phone,
                full_name=OWNER_NAMES[(index - 1) % len(OWNER_NAMES)],
                role=Role.shopkeeper,
                is_sample=True,
            )
            db.add(owner)
            db.flush()
            shop = Shop(
                owner_id=owner.id,
                name=name,
                category=category,
                description=description,
                address=f"Delta 1, Greater Noida, Market {((index - 1) % 10) + 1}",
                distance_km=distance,
                rating=round(4.0 + (index % 10) / 10, 1),
                opening_time=(
                    "08:00"
                    if category in {ShopCategory.kirana, ShopCategory.bakery}
                    else "09:00"
                ),
                closing_time="22:00" if category == ShopCategory.kirana else "21:00",
                is_approved=True,
                is_sample=True,
            )
            db.add(shop)
            db.flush()
            existing[name] = shop
        else:
            owner = db.get(User, shop.owner_id)
            if owner is not None and owner.is_sample:
                owner.full_name = OWNER_NAMES[(index - 1) % len(OWNER_NAMES)]

        stocked = {
            (row.name, row.brand, row.unit): row
            for row in db.query(Product).filter(Product.shop_id == shop.id)
        }
        for position, item in enumerate(sample_items(category)):
            key = (item["name"], item["brand"], item["unit"])
            if key in stocked or not shop_stocks(item, position, index):
                continue
            price = sample_price(name, item)
            db.add(Product(
                shop_id=shop.id,
                name=item["name"],
                brand=item["brand"],
                unit=item["unit"],
                pack_size=item["pack_size"],
                nutrition=item["nutrition"],
                image_url=item["image_url"],
                price_paise=price,
                mrp_paise=sample_mrp(item["name"], item["brand"], item["price_paise"]),
                stock_quantity=(
                    0
                    if position == 9 and index % 4 == 0
                    else 3
                    if position == 8 and index % 3 == 1
                    else 8 + position % 20 * 3
                ),
                low_stock_threshold=5,
                is_available=True,
                is_sample=True,
            ))
        db.flush()
        fill_sample_details(
            shop,
            db.query(Product).filter(
                Product.shop_id == shop.id, Product.is_sample.is_(True)
            ).order_by(Product.id).all(),
            index,
        )
        review = (
            db.query(Review)
            .filter(
                Review.shop_id == shop.id,
                Review.customer_id == customer.id,
                Review.is_sample.is_(True),
            )
            .first()
        )
        if review is None:
            db.add(Review(
                shop_id=shop.id,
                customer_id=customer.id,
                rating=4 + index % 2,
                comment="Sample customer review",
                is_sample=True,
            ))
        shops.append(shop)
    db.flush()
    return shops


def seed(db: Session) -> None:
    if db.query(Coupon).filter(Coupon.code == "DELTA10").one_or_none() is None:
        db.add(Coupon(
            code="DELTA10",
            discount_percent=10,
            max_discount_paise=5000,
            minimum_subtotal_paise=50000,
            is_active=True,
            is_sample=True,
        ))
    customer = db.query(User).filter(User.phone == "+919999900001").one_or_none()
    if customer is not None:
        ensure_sample_shops(db, customer)
        attach_legacy_sample_orders(db)
        sample_products = (
            db.query(Product).options(selectinload(Product.shop)).filter(Product.is_sample.is_(True))
        )
        for product in sample_products:
            item = next((
                row for row in sample_items(product.shop.category)
                if (row["name"], row["brand"], row["unit"]) == (product.name, product.brand, product.unit)
            ), None)
            if item is None:
                continue
            product.image_url = item["image_url"]
            product.pack_size = item["pack_size"]
            product.nutrition = item["nutrition"]
            # The MRP is printed on the pack, so it is the same in every shop.
            product.mrp_paise = max(
                product.price_paise, sample_mrp(product.name, product.brand, item["price_paise"])
            )
        db.commit()
        add_sample_activity(db)
        shop_count = db.query(Shop).filter(Shop.is_sample.is_(True)).count()
        product_count = db.query(Product).filter(Product.is_sample.is_(True)).count()
        print(
            f"Seeded {shop_count} sample shops, {product_count} products, "
            "sample users, lists, orders and reviews."
        )
        return

    customer = User(
        phone="+919999900001",
        full_name="Sample Customer",
        role=Role.customer,
        is_sample=True,
    )
    admin = User(phone="+919999900002", full_name="Sample Admin", role=Role.admin, is_sample=True)
    rider = User(phone="+919999900003", full_name="Sample Rider", role=Role.rider, is_sample=True)
    staff_user = User(phone="+919999900004", full_name="Sample Shop Staff", role=Role.shopkeeper, is_sample=True)
    db.add_all([customer, admin, rider, staff_user])
    db.flush()
    address = Address(
        user_id=customer.id, label="Home", line="Delta 1, near Community Centre",
        area="Delta 1, Greater Noida", latitude=HOME_LATITUDE, longitude=HOME_LONGITUDE,
        is_default=True,
    )
    db.add(address)
    db.flush()

    shops = ensure_sample_shops(db, customer)

    for name, items in [
        ("Monthly Ration", [("Wheat flour", 5, "kg"), ("Basmati rice", 2, "kg"), ("Mustard oil", 1, "litre"), ("Sugar", 2, "kg")]),
        ("Pooja", [("Camphor", 1, "packet"), ("Incense sticks", 2, "packet"), ("Cotton wicks", 1, "packet")]),
        ("Hardware", [("LED bulb 9W", 2, "piece"), ("Electrical tape", 1, "piece"), ("Screw set", 1, "packet")]),
    ]:
        saved = SavedList(user_id=customer.id, name=name, is_sample=True)
        saved.items = [SavedListItem(name=item, quantity=quantity, unit=unit) for item, quantity, unit in items]
        db.add(saved)

    for order_number in range(1, 3):
        shop = shops[order_number - 1]
        products = db.query(Product).filter(
            Product.shop_id == shop.id
        ).order_by(Product.id).limit(3).all()
        subtotal = sum(product.price_paise * 2 for product in products)
        placed_at = now_utc() - timedelta(days=order_number * 7)
        order = MarketplaceOrder(
            customer_id=customer.id, shop_id=shop.id, status=OrderStatus.delivered,
            subtotal_paise=subtotal, delivery_fee_paise=1000,
            total_paise=subtotal + 1000, is_sample=True, created_at=placed_at,
        )
        order.items = [
            OrderItem(
                product_id=product.id, shop_id=shop.id, product_name=product.name,
                brand=product.brand,
                quantity=2, unit=product.unit, unit_price_paise=product.price_paise,
                gst_percent=product.gst_percent,
            )
            for product in products
        ]
        order.checkout = Checkout(
            customer_id=customer.id, address_id=address.id, address_label=address.label,
            address_line=address.line, address_area=address.area, delivery_slot="asap",
            payment_method="cod", status="delivered", subtotal_paise=subtotal,
            discount_paise=0, customer_delivery_fee_paise=1000, shop_contribution_paise=500,
            total_paise=subtotal + 1000, created_at=placed_at,
            payment=Payment(
                method="cod", provider="cod", status="collected", amount_paise=subtotal + 1000,
            ),
        )
        order.shop_delivery_contribution_paise = 500
        order.events = [
            OrderEvent(status=event, message=message, created_at=placed_at + timedelta(minutes=after))
            for event, message, after in (
                ("confirmed", "Shop confirmed the items and reserved stock.", 3),
                ("ready", "Your items are packed and ready for pickup.", 18),
                ("picked_up", "The rider picked up your items and is on the way.", 24),
                ("delivered", "Sample past order delivered.", 31),
            )
        ]
        db.add(order)
    for name, count in (("Peanut butter", 7), ("Brown sugar", 4), ("Oats", 3)):
        db.add(MissedDemand(
            shop_id=shops[0].id, normalized_name=name.lower(), display_name=name,
            demand_count=count, is_sample=True,
        ))

    db.add_all([
        Supplier(name="Greater Noida Grocery Supply", phone="+919999902001", is_sample=True),
        Supplier(name="Delta Home & Hardware Distributors", phone="+919999902002", is_sample=True),
        ShopStaff(shop_id=shops[0].id, user_id=staff_user.id, designation="Counter staff", is_sample=True),
    ])
    db.flush()
    attach_legacy_sample_orders(db)
    db.commit()
    add_sample_activity(db)
    print(
        f"Seeded {len(shops)} sample shops, "
        f"{db.query(Product).filter(Product.is_sample.is_(True)).count()} products, "
        "sample users, lists, orders and reviews."
    )


def reset_sample_data(db: Session) -> None:
    """Delete sample rows and everything that hangs off them, children first.

    Orders placed at sample shops go too, even when a real account placed them.
    """
    def ids(model, condition) -> list[int]:
        return [row_id for (row_id,) in db.query(model.id).filter(condition)]

    def remove(model, condition) -> None:
        db.query(model).filter(condition).delete(synchronize_session=False)

    users = ids(User, User.is_sample.is_(True))
    shops = ids(Shop, Shop.is_sample.is_(True) | Shop.owner_id.in_(users))
    products = select(Product.id).where(Product.shop_id.in_(shops))
    sample_order = (
        MarketplaceOrder.is_sample.is_(True)
        | MarketplaceOrder.customer_id.in_(users)
        | MarketplaceOrder.shop_id.in_(shops)
    )
    checkouts = {
        row.checkout_id
        for row in db.query(MarketplaceOrder.checkout_id).filter(sample_order)
        if row.checkout_id is not None
    } | set(ids(Checkout, Checkout.customer_id.in_(users)))
    orders = ids(MarketplaceOrder, sample_order | MarketplaceOrder.checkout_id.in_(checkouts))

    remove(SupportTicket, SupportTicket.user_id.in_(users) | SupportTicket.checkout_id.in_(checkouts))
    remove(OrderEvent, OrderEvent.order_id.in_(orders))
    remove(OrderItem, OrderItem.order_id.in_(orders))
    remove(MarketplaceOrder, MarketplaceOrder.id.in_(orders))
    remove(Payment, Payment.checkout_id.in_(checkouts))
    remove(Checkout, Checkout.id.in_(checkouts))
    db.query(MarketplaceOrder).filter(MarketplaceOrder.rider_id.in_(users)).update(
        {MarketplaceOrder.rider_id: None}, synchronize_session=False
    )

    carts = ids(ShoppingCart, ShoppingCart.user_id.in_(users))
    remove(CartItem, CartItem.cart_id.in_(carts) | CartItem.product_id.in_(products))
    remove(ShoppingCart, ShoppingCart.id.in_(carts))
    lists = ids(SavedList, SavedList.is_sample.is_(True) | SavedList.user_id.in_(users))
    remove(SavedListMember, SavedListMember.saved_list_id.in_(lists) | SavedListMember.user_id.in_(users))
    remove(SavedListItem, SavedListItem.saved_list_id.in_(lists))
    remove(SavedList, SavedList.id.in_(lists))

    for model in (QuoteRequest, Review):
        remove(model, model.shop_id.in_(shops) | model.customer_id.in_(users))
    for model in (FavouriteShop, ShopStaff):
        remove(model, model.shop_id.in_(shops) | model.user_id.in_(users))
    remove(MissedDemand, MissedDemand.shop_id.in_(shops))
    remove(BrandRating, BrandRating.customer_id.in_(users))
    credit = ids(CreditAccount, CreditAccount.shop_id.in_(shops))
    remove(CreditEntry, CreditEntry.account_id.in_(credit))
    remove(CreditAccount, CreditAccount.id.in_(credit))
    remove(RiderInvite, RiderInvite.phone == RIDER_INVITE[0])

    suppliers = ids(Supplier, Supplier.is_sample.is_(True))
    purchases = ids(
        PurchaseOrder, PurchaseOrder.shop_id.in_(shops) | PurchaseOrder.supplier_id.in_(suppliers)
    )
    remove(PurchaseOrderItem, PurchaseOrderItem.purchase_order_id.in_(purchases))
    remove(PurchaseOrder, PurchaseOrder.id.in_(purchases))
    remove(Supplier, Supplier.id.in_(suppliers))

    remove(Product, Product.shop_id.in_(shops))
    remove(Shop, Shop.id.in_(shops))
    remove(Coupon, Coupon.is_sample.is_(True) | Coupon.user_id.in_(users))
    for model in (Address, Notification, DeviceToken):
        remove(model, model.user_id.in_(users))
    db.query(User).filter(User.referred_by_id.in_(users)).update(
        {User.referred_by_id: None}, synchronize_session=False
    )
    remove(User, User.id.in_(users))
    db.commit()
    db.expunge_all()


def main() -> None:
    parser = argparse.ArgumentParser(description="Create or reset explicitly marked local sample data.")
    parser.add_argument("--reset", action="store_true", help="Remove only rows marked as sample data.")
    args = parser.parse_args()
    Base.metadata.create_all(bind=engine)
    with SessionLocal() as db:
        if args.reset:
            reset_sample_data(db)
            print("Removed sample data only.")
        else:
            seed(db)


if __name__ == "__main__":
    main()
