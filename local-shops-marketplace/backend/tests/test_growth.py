"""Sample activity, and the shop and rider tools that use it."""
from datetime import timedelta

import pytest
from conftest import TestSession, auth_headers, engine
from fastapi.testclient import TestClient

from app.core.clock import now_utc
from app.db.base import Base
from app.db.session import get_db
from app.main import app
from app.models import Checkout, CreditEntry, MarketplaceOrder, OrderStatus, RiderInvite
from app.seed import reset_sample_data, seed

API = "/api/v1"


@pytest.fixture
def seeded():
    Base.metadata.create_all(engine)

    def override_db():
        with TestSession() as db:
            yield db

    app.dependency_overrides[get_db] = override_db
    with TestSession() as db:
        seed(db)
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()
    Base.metadata.drop_all(engine)


def test_sample_shop_has_a_full_working_day(seeded):
    owner = auth_headers(seeded, "+919999901001")
    insights = seeded.get(f"{API}/shop/insights", headers=owner).json()
    assert len(insights["sales"]) == 7 and insights["week_sales_paise"] > 0
    assert insights["last_week_sales_paise"] > 0 and insights["repeat_customer_count"] >= 5
    assert insights["restock"] and insights["price_checks"] and insights["top_items"]
    days = [row["days_left"] for row in insights["expiry_offers"]]
    assert days[0] < 0 and insights["expiry_offers"][0]["offer_price_paise"] is None
    assert len(days) >= 4
    dashboard = seeded.get(f"{API}/shop/dashboard", headers=owner).json()
    assert dashboard["missed_demand"][0]["demand_count"] > 0
    assert dashboard["pending_orders"] == 3 and dashboard["today_sales_paise"] > 0
    assert insights["credit_due_paise"] == 54000 + 26500 + 107000

    statuses = {row["status"] for row in seeded.get(f"{API}/shop/orders", headers=owner).json()}
    assert {"pending", "packing", "ready", "picked_up", "delivered"} <= statuses


def test_matching_a_price_and_the_credit_book(seeded):
    owner = auth_headers(seeded, "+919999901001")
    check = seeded.get(f"{API}/shop/insights", headers=owner).json()["price_checks"][0]
    row, url = check["product"], f"{API}/shop/products/{check['product']['id']}/price"
    assert check["lowest_price_paise"] < row["price_paise"]
    changed = seeded.post(url, headers=owner, json={"price_paise": check["lowest_price_paise"]})
    assert changed.json()["price_paise"] == check["lowest_price_paise"]
    above = seeded.post(url, headers=owner, json={"price_paise": row["mrp_paise"] + 100})
    assert above.status_code == 422
    other = auth_headers(seeded, "+919999901002")
    assert seeded.post(url, headers=other, json={"price_paise": 100}).status_code == 404

    new = {"name": "Test Customer", "phone": "+919999906099", "amount_paise": 5000}
    account = seeded.post(f"{API}/shop/credit", headers=owner, json=new)
    assert account.status_code == 201 and account.json()["due_paise"] == 5000
    assert seeded.post(f"{API}/shop/credit", headers=owner, json=new).status_code == 409
    entries = f"{API}/shop/credit/{account.json()['id']}/entries"
    too_much = seeded.post(entries, headers=owner, json={"kind": "received", "amount_paise": 5001})
    assert too_much.status_code == 409
    paid = seeded.post(entries, headers=owner, json={"kind": "received", "amount_paise": 2000})
    assert paid.json()["due_paise"] == 3000
    assert seeded.post(entries, headers=other, json={"kind": "given", "amount_paise": 1}).status_code == 404
    names = [row["name"] for row in seeded.get(f"{API}/shop/credit", headers=other).json()["accounts"]]
    assert names == []


def test_sample_rider_has_work_and_a_summary(seeded):
    rider = auth_headers(seeded, "+919999900003")
    waiting = seeded.get(f"{API}/rider/deliveries/available", headers=rider).json()
    assert len(waiting) >= 3
    both = max(waiting, key=lambda row: sum(r["checkout_id"] == row["checkout_id"] for r in waiting))
    assert sum(row["checkout_id"] == both["checkout_id"] for row in waiting) == 2
    active = {row["status"] for row in seeded.get(f"{API}/rider/deliveries", headers=rider).json()}
    assert {"ready", "picked_up", "delivered"} <= active
    assert len(seeded.get(f"{API}/rider/routes", headers=rider).json()) == 2
    summary = seeded.get(f"{API}/rider/summary", headers=rider).json()
    assert summary["week_deliveries"] >= summary["today_deliveries"]
    assert summary["week_deliveries"] > 0
    shopkeeper = auth_headers(seeded, "+919999901001")
    assert seeded.get(f"{API}/rider/summary", headers=shopkeeper).status_code == 403


def test_sample_orders_are_renewed_each_day_and_can_be_reset(seeded):
    with TestSession() as db:
        before = db.query(MarketplaceOrder).count()
        seed(db)
        assert db.query(MarketplaceOrder).count() == before
        for row in [*db.query(MarketplaceOrder), *db.query(Checkout)]:
            row.created_at = row.created_at - timedelta(days=1)
        db.commit()
        seed(db)
        assert db.query(MarketplaceOrder).count() > before
        old = db.query(MarketplaceOrder).filter(
            MarketplaceOrder.created_at < now_utc() - timedelta(hours=23, minutes=59),
            MarketplaceOrder.status == OrderStatus.packing,
        ).count()
        assert old == 0
        reset_sample_data(db)
        assert db.query(MarketplaceOrder).count() == 0
        assert db.query(CreditEntry).count() == 0 and db.query(RiderInvite).count() == 0
