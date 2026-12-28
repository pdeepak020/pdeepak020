from conftest import TestSession, auth_headers

from app.models import (
    MarketplaceOrder,
    MissedDemand,
    OrderStatus,
    Product,
    Role,
    Shop,
    Supplier,
    User,
)


def _shopkeeper_headers(client):
    return auth_headers(client, "+919999900003")


def _supplier_id():
    with TestSession() as db:
        supplier = Supplier(
            name="Delta Test Supply",
            phone="+919999900010",
            area="Delta 1",
            is_sample=True,
        )
        db.add(supplier)
        db.commit()
        return supplier.id


def test_shop_dashboard_inventory_and_stock_adjustments(
    client, customer_headers, product
):
    shopkeeper_headers = _shopkeeper_headers(client)
    dashboard = client.get(
        "/api/v1/shop/dashboard",
        headers=shopkeeper_headers,
    )
    assert dashboard.status_code == 200
    assert product in {row["id"] for row in dashboard.json()["low_stock"]}

    depleted = client.post(
        f"/api/v1/shop/products/{product}/stock",
        headers=shopkeeper_headers,
        json={"delta": -5},
    )
    assert depleted.status_code == 200
    assert depleted.json()["stock_quantity"] == 0
    assert product in {
        row["id"]
        for row in client.get(
            "/api/v1/shop/dashboard",
            headers=shopkeeper_headers,
        ).json()["out_of_stock"]
    }

    invalid = client.post(
        f"/api/v1/shop/products/{product}/stock",
        headers=shopkeeper_headers,
        json={"delta": -1},
    )
    assert invalid.status_code == 409
    assert client.get(
        "/api/v1/shop/dashboard",
        headers=customer_headers,
    ).status_code == 403


def test_shop_product_create_update_and_soft_delete(client):
    shopkeeper_headers = _shopkeeper_headers(client)
    payload = {
        "name": "Test counter item",
        "brand": "Local",
        "image_url": None,
        "unit": "piece",
        "price_paise": 2500,
        "mrp_paise": 3000,
        "stock_quantity": 12,
        "low_stock_threshold": 4,
        "is_available": True,
        "expiry_date": None,
        "bulk_min_quantity": 10,
        "bulk_price_paise": 2000,
    }
    created = client.post(
        "/api/v1/shop/products",
        headers=shopkeeper_headers,
        json=payload,
    )
    assert created.status_code == 201
    product_id = created.json()["id"]
    assert created.json()["bulk_min_quantity"] == 10

    payload["stock_quantity"] = 14
    updated = client.put(
        f"/api/v1/shop/products/{product_id}",
        headers=shopkeeper_headers,
        json=payload,
    )
    assert updated.status_code == 200
    assert updated.json()["stock_quantity"] == 14

    deactivated = client.delete(
        f"/api/v1/shop/products/{product_id}",
        headers=shopkeeper_headers,
    )
    assert deactivated.status_code == 200
    assert deactivated.json()["is_available"] is False
    assert deactivated.json()["stock_quantity"] == 14


def test_shop_purchase_order_receives_stock_once_and_checks_shop_access(
    client, product
):
    shopkeeper_headers = _shopkeeper_headers(client)
    order = client.post(
        "/api/v1/shop/purchase-orders",
        headers=shopkeeper_headers,
        json={
            "supplier_id": _supplier_id(),
            "items": [
                {
                    "product_id": product,
                    "quantity": 3,
                    "unit_cost_paise": 8000,
                },
            ],
        },
    )
    assert order.status_code == 201
    assert order.json()["total_paise"] == 24000
    order_id = order.json()["id"]

    received = client.post(
        f"/api/v1/shop/purchase-orders/{order_id}/receive",
        headers=shopkeeper_headers,
    )
    assert received.status_code == 200
    assert received.json()["status"] == "received"
    assert received.json()["items"][0]["received_quantity"] == 3

    repeated = client.post(
        f"/api/v1/shop/purchase-orders/{order_id}/receive",
        headers=shopkeeper_headers,
    )
    assert repeated.status_code == 200
    with TestSession() as db:
        assert db.query(Product).filter(Product.id == product).one().stock_quantity == 8

    with TestSession() as db:
        db.add(User(
            phone="+919999900098",
            full_name="Other Shopkeeper",
            role=Role.shopkeeper,
        ))
        db.commit()
    other_shopkeeper = auth_headers(client, "+919999900098")
    assert client.post(
        f"/api/v1/shop/purchase-orders/{order_id}/receive",
        headers=other_shopkeeper,
    ).status_code == 404


def test_profile_staff_demand_and_earnings_workflows(
    client, customer_headers, product
):
    shopkeeper_headers = _shopkeeper_headers(client)
    profile = client.patch(
        "/api/v1/shop/profile",
        headers=shopkeeper_headers,
        json={
            "opening_time": "08:30",
            "closing_time": "20:30",
            "delivery_radius_km": 4.5,
            "gstin": "09ABCDE1234F1Z5",
            "pan": "ABCDE1234F",
            "bank_ifsc": "HDFC0001234",
            "account_holder_name": "Test Owner",
        },
    )
    assert profile.status_code == 200
    assert profile.json()["delivery_radius_km"] == 4.5
    assert profile.json()["gstin"] == "09ABCDE1234F1Z5"

    invalid_profile = client.patch(
        "/api/v1/shop/profile",
        headers=shopkeeper_headers,
        json={"opening_time": "24:61"},
    )
    assert invalid_profile.status_code == 422

    staff = client.post(
        "/api/v1/shop/staff",
        headers=shopkeeper_headers,
        json={
            "phone": "+919999900011",
            "full_name": "Shop Counter Staff",
            "designation": "Counter staff",
        },
    )
    assert staff.status_code == 201
    assert len(client.get(
        "/api/v1/shop/staff",
        headers=shopkeeper_headers,
    ).json()) == 1
    assert client.delete(
        f"/api/v1/shop/staff/{staff.json()['id']}",
        headers=shopkeeper_headers,
    ).json() == {"removed": True}

    for _ in range(2):
        response = client.post(
            "/api/v1/matching/compare",
            headers=customer_headers,
            json={"items": [
                {"name": "Test wheat flour", "quantity": 1, "unit": "kg"},
                {
                    "name": "unlisted drill bit",
                    "quantity": 1,
                    "unit": "piece",
                    "allow_substitution": False,
                },
            ]},
        )
        assert response.status_code == 200
    with TestSession() as db:
        demand = db.query(MissedDemand).filter(
            MissedDemand.shop_id == 1,
            MissedDemand.normalized_name == "unlisted drill bit",
        ).one()
        assert demand.demand_count == 2
        shop = db.query(Shop).filter(Shop.id == 1).one()
        db.add(MarketplaceOrder(
            customer_id=1,
            shop_id=shop.id,
            status=OrderStatus.delivered,
            subtotal_paise=10001,
            total_paise=10001,
        ))
        db.commit()

    earnings = client.get(
        "/api/v1/shop/earnings",
        headers=shopkeeper_headers,
    )
    assert earnings.status_code == 200
    assert earnings.json()["delivered_orders"] == 1
    assert earnings.json()["gross_sales_paise"] == 10001
    assert earnings.json()["commission_paise"] == 500
    assert earnings.json()["payout_estimate_paise"] == 9501
