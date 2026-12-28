import argparse

from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.db.base import Base
from app.db.session import SessionLocal, engine
from app.models import (
    Address, Checkout, Coupon, MarketplaceOrder, MissedDemand, OrderEvent,
    OrderItem, OrderStatus, Product, PurchaseOrder, PurchaseOrderItem, Review,
    Role, SavedList, SavedListItem, Shop, ShopCategory, ShopStaff, Supplier, User,
)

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

PRODUCT_PHOTOS = {
    "Basmati rice": "https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=640&q=80",
    "Mustard oil": "https://images.unsplash.com/photo-1474979266404-7eaacbcd87c5?auto=format&fit=crop&w=640&q=80",
    "Tea": "https://images.unsplash.com/photo-1544787219-7f47ccb76574?auto=format&fit=crop&w=640&q=80",
    "Turmeric powder": "https://images.unsplash.com/photo-1596040033229-a9821ebd058d?auto=format&fit=crop&w=640&q=80",
    "Paracetamol 500mg": "https://images.unsplash.com/photo-1584308666744-24d5c474f2ae?auto=format&fit=crop&w=640&q=80",
    "Vitamin C tablets": "https://images.unsplash.com/photo-1584308666744-24d5c474f2ae?auto=format&fit=crop&w=640&q=80",
    "Tulsi plant": "https://images.unsplash.com/photo-1485955900006-10f4d324d411?auto=format&fit=crop&w=640&q=80",
    "Money plant": "https://images.unsplash.com/photo-1485955900006-10f4d324d411?auto=format&fit=crop&w=640&q=80",
    "Rose plant": "https://images.unsplash.com/photo-1485955900006-10f4d324d411?auto=format&fit=crop&w=640&q=80",
    "Jasmine plant": "https://images.unsplash.com/photo-1485955900006-10f4d324d411?auto=format&fit=crop&w=640&q=80",
    "Notebook  long": "https://images.unsplash.com/photo-1455390582262-044cdead277a?auto=format&fit=crop&w=640&q=80",
    "Ball pen blue": "https://images.unsplash.com/photo-1455390582262-044cdead277a?auto=format&fit=crop&w=640&q=80",
    "Pencil pack": "https://images.unsplash.com/photo-1455390582262-044cdead277a?auto=format&fit=crop&w=640&q=80",
    "Marker pen": "https://images.unsplash.com/photo-1455390582262-044cdead277a?auto=format&fit=crop&w=640&q=80",
    "A4 paper": "https://images.unsplash.com/photo-1455390582262-044cdead277a?auto=format&fit=crop&w=640&q=80",
    "Hammer": "https://images.unsplash.com/photo-1530124566582-a618bc2615dc?auto=format&fit=crop&w=640&q=80",
    "Screw set": "https://images.unsplash.com/photo-1530124566582-a618bc2615dc?auto=format&fit=crop&w=640&q=80",
    "Brown bread": "https://images.unsplash.com/photo-1509440159596-0249088772ff?auto=format&fit=crop&w=640&q=80",
    "Milk bread": "https://images.unsplash.com/photo-1509440159596-0249088772ff?auto=format&fit=crop&w=640&q=80",
    "Pav bread": "https://images.unsplash.com/photo-1509440159596-0249088772ff?auto=format&fit=crop&w=640&q=80",
    "Rusk": "https://images.unsplash.com/photo-1509440159596-0249088772ff?auto=format&fit=crop&w=640&q=80",
}

CATALOG = {
    ShopCategory.kirana: [
        ("Wheat flour", "Aashirvaad", "kg", 5500), ("Basmati rice", "India Gate", "kg", 11500),
        ("Toor dal", "Tata Sampann", "kg", 14500), ("Mustard oil", "Fortune", "litre", 15500),
        ("Sugar", "Madhur", "kg", 4800), ("Salt", "Tata", "kg", 2200),
        ("Tea", "Tata Tea", "packet", 12000), ("Bath soap", "Dove", "piece", 5500),
        ("Dishwash bar", "Vim", "piece", 2500), ("Turmeric powder", "Everest", "packet", 3200),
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
    ],
    ShopCategory.wholesale: [
        ("Wheat flour", "Aashirvaad", "kg", 5200), ("Basmati rice", "India Gate", "kg", 10800),
        ("Toor dal", "Tata Sampann", "kg", 13800), ("Mustard oil", "Fortune", "litre", 14900),
        ("Sugar", "Madhur", "kg", 4500), ("Salt", "Tata", "kg", 1900),
        ("Tea", "Tata Tea", "packet", 11200), ("Bath soap", "Dove", "piece", 5200),
        ("Dishwash bar", "Vim", "piece", 2200), ("Turmeric powder", "Everest", "packet", 2900),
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
    ],
}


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

        product_count = (
            db.query(Product)
            .filter(Product.shop_id == shop.id, Product.is_sample.is_(True))
            .count()
        )
        if product_count == 0:
            for product_index, (product_name, brand, unit, price) in enumerate(
                CATALOG[category]
            ):
                adjusted_price = price + (index % 3) * 100
                db.add(Product(
                    shop_id=shop.id,
                    name=product_name,
                    brand=brand,
                    unit=unit,
                    image_url=PRODUCT_PHOTOS.get(product_name),
                    price_paise=adjusted_price,
                    mrp_paise=adjusted_price + max(100, adjusted_price // 10),
                    stock_quantity=(
                        0
                        if product_index == 9 and index % 4 == 0
                        else 8 + product_index * 3
                    ),
                    low_stock_threshold=5,
                    is_available=True,
                    is_sample=True,
                ))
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
        sample_products = db.query(Product).filter(Product.is_sample.is_(True))
        for product in sample_products:
            product.image_url = PRODUCT_PHOTOS.get(product.name)
            product.mrp_paise = product.price_paise + max(
                100,
                product.price_paise // 10,
            )
        db.commit()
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
    db.add(Address(
        user_id=customer.id, label="Home", line="Delta 1, near Community Centre",
        area="Delta 1, Greater Noida", latitude=28.4744, longitude=77.5040, is_default=True,
    ))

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
        order = MarketplaceOrder(
            customer_id=customer.id, status=OrderStatus.delivered,
            subtotal_paise=24500 + order_number * 1000, delivery_fee_paise=2500,
            total_paise=27000 + order_number * 1000, is_sample=True,
        )
        db.add(order)
        db.flush()
        db.add(OrderItem(
            order_id=order.id, shop_id=shops[order_number - 1].id,
            product_name="Sample household essentials", quantity=1, unit="set",
            unit_price_paise=order.subtotal_paise,
        ))

    db.add_all([
        Supplier(name="Greater Noida Grocery Supply", phone="+919999902001", is_sample=True),
        Supplier(name="Delta Home & Hardware Distributors", phone="+919999902002", is_sample=True),
        ShopStaff(shop_id=shops[0].id, user_id=staff_user.id, designation="Counter staff", is_sample=True),
    ])
    db.flush()
    attach_legacy_sample_orders(db)
    db.commit()
    print(
        f"Seeded {len(shops)} sample shops, "
        f"{db.query(Product).filter(Product.is_sample.is_(True)).count()} products, "
        "sample users, lists, orders and reviews."
    )


def reset_sample_data(db: Session) -> None:
    sample_shop_ids = select(Shop.id).where(Shop.is_sample.is_(True))
    db.query(Coupon).filter(Coupon.is_sample.is_(True)).delete(synchronize_session=False)
    sample_orders = db.query(MarketplaceOrder).filter(MarketplaceOrder.is_sample.is_(True)).all()
    linked_checkout_ids = {
        row.checkout_id for row in sample_orders if row.checkout_id is not None
    }
    for checkout in db.query(Checkout).filter(
        Checkout.id.in_(linked_checkout_ids)
    ).all():
        db.delete(checkout)
    for row in sample_orders:
        if row.checkout_id is None:
            db.delete(row)
    db.query(Review).filter(Review.is_sample.is_(True)).delete(synchronize_session=False)
    db.query(ShopStaff).filter(ShopStaff.is_sample.is_(True)).delete(synchronize_session=False)
    sample_purchase_order_ids = select(PurchaseOrder.id).where(
        PurchaseOrder.shop_id.in_(sample_shop_ids)
    )
    db.query(PurchaseOrderItem).filter(
        PurchaseOrderItem.purchase_order_id.in_(sample_purchase_order_ids)
    ).delete(synchronize_session=False)
    db.query(PurchaseOrder).filter(
        PurchaseOrder.shop_id.in_(sample_shop_ids)
    ).delete(synchronize_session=False)
    db.query(MissedDemand).filter(
        MissedDemand.shop_id.in_(sample_shop_ids)
    ).delete(synchronize_session=False)
    db.query(Supplier).filter(Supplier.is_sample.is_(True)).delete(synchronize_session=False)
    sample_list_ids = db.query(SavedList.id).filter(SavedList.is_sample.is_(True))
    db.query(SavedListItem).filter(SavedListItem.saved_list_id.in_(sample_list_ids)).delete(synchronize_session=False)
    db.query(SavedList).filter(SavedList.is_sample.is_(True)).delete(synchronize_session=False)
    db.query(Product).filter(Product.is_sample.is_(True)).delete(synchronize_session=False)
    db.query(Shop).filter(Shop.is_sample.is_(True)).delete(synchronize_session=False)
    db.query(Address).filter(Address.line == "Delta 1, near Community Centre").delete(synchronize_session=False)
    db.query(User).filter(User.is_sample.is_(True)).delete(synchronize_session=False)
    db.commit()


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
