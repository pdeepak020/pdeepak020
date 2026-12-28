from collections import Counter

from sqlalchemy import create_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

from app.db.base import Base
from app.models import (
    Address, MarketplaceOrder, OrderItem, Product, Review, SavedList, SavedListItem,
    Shop, ShopCategory, ShopStaff, Supplier, User,
)
from app.seed import reset_sample_data, seed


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
        assert db.query(Product).filter(Product.is_sample.is_(True)).count() == 800
        photo_count = db.query(Product).filter(
            Product.is_sample.is_(True), Product.image_url.is_not(None)
        ).count()
        assert 0 < photo_count < 800
        assert all(
            product.mrp_paise - product.price_paise
            == max(100, product.price_paise // 10)
            for product in db.query(Product).filter(Product.is_sample.is_(True)).all()
        )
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
