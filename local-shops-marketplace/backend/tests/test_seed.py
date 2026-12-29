from collections import Counter

from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

from app.db.base import Base
from app.models import (
    Address, MarketplaceOrder, OrderItem, Product, Review, SavedList, SavedListItem,
    Shop, ShopCategory, ShopStaff, Supplier, User,
)
from app.schemas import ProductCreate
from app.seed import packaged_products, reset_sample_data, seed


def test_seed_is_repeatable_and_reset_preserves_non_sample_records():
    engine = create_engine("sqlite://", poolclass=StaticPool)
    Base.metadata.create_all(engine)
    with Session(engine) as db:
        db.add_all([
            User(phone="+919888800001", full_name="Existing Customer"),
            User(phone="+919888800002", full_name="Existing Owner"),
        ])
        db.flush()
        db.add_all([
            Shop(owner_id=2, name="Existing Shop", category=ShopCategory.kirana),
        ])
        db.commit()

        seed(db)
        seed(db)
        sample_shops = db.query(Shop).filter(Shop.is_sample.is_(True)).all()
        assert len(sample_shops) == 80
        assert Counter(shop.category for shop in sample_shops) == {
            category: 10 for category in ShopCategory
        }
        assert len({shop.owner_id for shop in sample_shops}) == 80
        product_count = db.query(Product).filter(Product.is_sample.is_(True)).count()
        assert product_count > 2000
        photo_count = db.query(Product).filter(
            Product.is_sample.is_(True), Product.image_url.is_not(None)
        ).count()
        assert 0 < photo_count < product_count
        assert all(
            0 < product.mrp_paise - product.price_paise <= max(100, product.price_paise * 2 // 5)
            for product in db.query(Product).filter(Product.is_sample.is_(True)).all()
        )
        kirana = sample_shops[0]
        flour_brands = {
            product.brand for product in kirana.products if product.name == "Wheat flour"
        }
        assert len(flour_brands) >= 2
        assert db.query(SavedList).filter(SavedList.is_sample.is_(True)).count() == 3

        sample_product = db.query(Product).filter(
            Product.is_sample.is_(True), Product.image_url.is_not(None)
        ).first()
        sample_product.image_url = None
        db.commit()
        seed(db)
        assert db.query(Product).filter(
            Product.is_sample.is_(True), Product.image_url.is_not(None)
        ).count() == photo_count

        # A database from before brands existed gets the new products too.
        flour = db.query(Product).filter(
            Product.shop_id == kirana.id, Product.name == "Wheat flour",
            Product.brand != "Aashirvaad",
        ).first()
        db.delete(flour)
        db.commit()
        seed(db)
        assert db.query(Product).filter(Product.is_sample.is_(True)).count() == product_count

        reset_sample_data(db)
        assert db.query(Shop).filter(Shop.is_sample.is_(True)).count() == 0
        assert db.query(Product).filter(Product.is_sample.is_(True)).count() == 0
        assert db.query(User).filter(User.is_sample.is_(True)).count() == 0
        assert db.query(SavedListItem).count() == 0
        assert db.query(OrderItem).count() == 0
        assert db.query(Address).count() == 0
        assert db.query(Review).count() == 0
        assert db.query(Supplier).count() == 0
        assert db.query(ShopStaff).count() == 0
        assert db.query(MarketplaceOrder).count() == 0
        assert db.query(Shop).count() == 1
        assert db.query(User).count() == 2
    Base.metadata.drop_all(engine)


def test_sample_products_are_complete_and_unique():
    rows = packaged_products()
    assert len({(row["name"], row["brand"], row["unit"]) for row in rows}) == len(rows)
    assert len({row["barcode"] for row in rows}) == len(rows)
    for row in rows:
        ProductCreate(
            **{key: row[key] for key in ("name", "brand", "unit", "pack_size", "image_url", "nutrition", "barcode")},
            price_paise=row["price_paise"], mrp_paise=row["price_paise"], stock_quantity=1,
        )
