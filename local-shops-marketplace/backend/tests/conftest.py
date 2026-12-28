import os

os.environ["APP_ENV"] = "test"
os.environ["JWT_SECRET_KEY"] = "test-secret-key-that-is-at-least-32-characters"
os.environ["DATABASE_URL"] = "sqlite://"

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.db.base import Base
from app.db.session import get_db
from app.main import app
from app.models import Product, Role, Shop, ShopCategory, User

engine = create_engine(
    "sqlite://",
    connect_args={"check_same_thread": False},
    poolclass=StaticPool,
)
TestSession = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


@pytest.fixture
def client():
    Base.metadata.create_all(bind=engine)

    def override_db():
        db = TestSession()
        try:
            yield db
        finally:
            db.close()

    app.dependency_overrides[get_db] = override_db
    with TestSession() as db:
        customer = User(phone="+919999900001", full_name="Test Customer", role=Role.customer)
        admin = User(phone="+919999900002", full_name="Test Admin", role=Role.admin)
        owner = User(phone="+919999900003", full_name="Test Owner", role=Role.shopkeeper)
        db.add_all([customer, admin, owner])
        db.flush()
        shop = Shop(
            owner_id=owner.id, name="Test Kirana", category=ShopCategory.kirana,
            description="Test groceries", is_approved=True,
        )
        pending = Shop(
            owner_id=owner.id, name="Pending Shop", category=ShopCategory.hardware,
            description="", is_approved=False,
        )
        db.add_all([shop, pending])
        db.commit()
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()
    Base.metadata.drop_all(bind=engine)


def auth_headers(client, phone):
    requested = client.post("/api/v1/auth/otp/request", json={"phone": phone})
    assert requested.status_code == 202
    verification = client.post("/api/v1/auth/otp/verify", json={
        "challenge_id": requested.json()["challenge_id"], "phone": phone, "code": "123456",
    })
    assert verification.status_code == 200
    return {"Authorization": f"Bearer {verification.json()['access_token']}"}


@pytest.fixture
def customer_headers(client):
    return auth_headers(client, "+919999900001")


@pytest.fixture
def admin_headers(client):
    return auth_headers(client, "+919999900002")


@pytest.fixture
def other_headers(client):
    return auth_headers(client, "+919999900098")


@pytest.fixture
def product(client):
    with TestSession() as db:
        shop = db.query(Shop).filter(Shop.name == "Test Kirana").one()
        item = Product(
            shop_id=shop.id, name="Test wheat flour", brand="Test brand", unit="kg",
            image_url="https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=640&q=80",
            price_paise=12500, mrp_paise=15000, stock_quantity=5, is_available=True,
        )
        db.add(item)
        db.commit()
        return item.id
