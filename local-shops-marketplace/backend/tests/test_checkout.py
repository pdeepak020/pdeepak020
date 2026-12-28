from conftest import TestSession, auth_headers

from app.models import (
    Address, Checkout, Coupon, MarketplaceOrder, OrderItem, OrderStatus, Payment,
    Product, Shop, User,
)
from app.services.checkout import allocate_paise
from app.seed import attach_legacy_sample_orders


def _address(client, customer_headers):
    response = client.post(
        "/api/v1/addresses",
        headers=customer_headers,
        json={
            "label": "Home",
            "line": "Delta 1, near Community Centre",
            "area": "Delta 1, Greater Noida",
            "is_default": True,
        },
    )
    assert response.status_code == 201
    return response.json()["id"]


def _second_shop_product():
    with TestSession() as db:
        owner = db.query(Shop).filter(Shop.name == "Test Kirana").one()
        shop = Shop(
            owner_id=owner.owner_id,
            name="Second Test Shop",
            category=owner.category,
            description="Second test shop",
            is_approved=True,
        )
        db.add(shop)
        db.flush()
        product = Product(
            shop_id=shop.id,
            name="Second shop rice",
            brand="Test",
            unit="kg",
            price_paise=7500,
            mrp_paise=9000,
            stock_quantity=10,
            is_available=True,
        )
        db.add(product)
        db.commit()
        return product.id


def _ensure_coupon():
    with TestSession() as db:
        if db.query(Coupon).filter(Coupon.code == "DELTA10").one_or_none() is None:
            db.add(Coupon(
                code="DELTA10",
                discount_percent=10,
                max_discount_paise=5000,
                minimum_subtotal_paise=50000,
                is_active=True,
                is_sample=True,
            ))
            db.commit()


def test_split_checkout_reconciles_coupon_delivery_and_payment(
    client, customer_headers, product
):
    _ensure_coupon()
    second_product = _second_shop_product()
    address_id = _address(client, customer_headers)
    assert client.post(
        "/api/v1/cart/items",
        headers=customer_headers,
        json={"product_id": product, "quantity": 4},
    ).status_code == 200
    assert client.post(
        "/api/v1/cart/items",
        headers=customer_headers,
        json={"product_id": second_product, "quantity": 2},
    ).status_code == 200

    quote = client.post(
        "/api/v1/coupons/quote",
        headers=customer_headers,
        json={"code": "delta10", "subtotal_paise": 65000},
    )
    assert quote.status_code == 200
    assert quote.json()["discount_paise"] == 5000

    response = client.post(
        "/api/v1/checkouts",
        headers=customer_headers,
        json={
            "address_id": address_id,
            "delivery_slot": "asap",
            "payment_method": "upi",
            "coupon_code": "delta10",
        },
    )
    assert response.status_code == 201
    checkout = response.json()
    assert checkout["status"] == "pending_confirmation"
    assert checkout["subtotal_paise"] == 65000
    assert checkout["discount_paise"] == 5000
    assert checkout["customer_delivery_fee_paise"] == 2000
    assert checkout["shop_contribution_paise"] == 1000
    assert checkout["total_paise"] == 62000
    assert sum(order["total_paise"] for order in checkout["orders"]) == 62000
    assert sum(order["discount_paise"] for order in checkout["orders"]) == 5000
    assert client.get("/api/v1/cart", headers=customer_headers).json()["items"] == []

    checkout_id = checkout["id"]
    first_payment_attempt = client.post(
        f"/api/v1/checkouts/{checkout_id}/payment",
        headers=customer_headers,
    )
    assert first_payment_attempt.status_code == 409

    shopkeeper_headers = auth_headers(client, "+919999900003")
    pending_orders = client.get(
        "/api/v1/shop/orders?status=pending",
        headers=shopkeeper_headers,
    )
    assert pending_orders.status_code == 200
    assert {order["id"] for order in pending_orders.json()} == {
        order["id"] for order in checkout["orders"]
    }
    assert client.get("/api/v1/shop/orders", headers=customer_headers).status_code == 403
    for order in checkout["orders"]:
        accepted = client.post(
            f"/api/v1/shop/orders/{order['id']}/decision",
            headers=shopkeeper_headers,
            json={"decision": "accept"},
        )
        assert accepted.status_code == 200

    awaiting_payment = client.get(
        f"/api/v1/checkouts/{checkout_id}",
        headers=customer_headers,
    ).json()
    assert awaiting_payment["status"] == "awaiting_payment"
    assert all(order["status"] == "confirmed" for order in awaiting_payment["orders"])
    with TestSession() as db:
        assert db.get(Product, product).stock_quantity == 1
        assert db.get(Product, second_product).stock_quantity == 8

    paid = client.post(
        f"/api/v1/checkouts/{checkout_id}/payment",
        headers=customer_headers,
    )
    assert paid.status_code == 200
    assert paid.json()["status"] == "confirmed"
    assert paid.json()["payment"]["status"] == "recorded"
    assert paid.json()["payment"]["provider"] == "dev"
    assert paid.json()["payment"]["amount_paise"] == 62000
    repeated = client.post(
        f"/api/v1/checkouts/{checkout_id}/payment",
        headers=customer_headers,
    )
    assert repeated.json()["payment"]["transaction_ref"] == paid.json()["payment"]["transaction_ref"]

    notifications = client.get("/api/v1/notifications", headers=customer_headers)
    assert notifications.status_code == 200
    assert len(notifications.json()) >= 3
    notification_id = notifications.json()[0]["id"]
    marked = client.patch(
        f"/api/v1/notifications/{notification_id}/read",
        headers=customer_headers,
    )
    assert marked.status_code == 200
    assert marked.json()["is_read"] is True


def test_customer_cancellation_restores_confirmed_stock_and_marks_cod_cancelled(
    client, customer_headers, product
):
    address_id = _address(client, customer_headers)
    assert client.post(
        "/api/v1/cart/items",
        headers=customer_headers,
        json={"product_id": product, "quantity": 3},
    ).status_code == 200
    checkout = client.post(
        "/api/v1/checkouts",
        headers=customer_headers,
        json={
            "address_id": address_id,
            "delivery_slot": "asap",
            "payment_method": "cod",
        },
    ).json()
    shopkeeper_headers = auth_headers(client, "+919999900003")
    order_id = checkout["orders"][0]["id"]
    accepted = client.post(
        f"/api/v1/shop/orders/{order_id}/decision",
        headers=shopkeeper_headers,
        json={"decision": "accept"},
    )
    assert accepted.status_code == 200
    with TestSession() as db:
        assert db.get(Product, product).stock_quantity == 2
        assert db.query(Payment).filter(Payment.checkout_id == checkout["id"]).one().status == "due"

    cancelled = client.post(
        f"/api/v1/checkouts/{checkout['id']}/cancel",
        headers=customer_headers,
    )
    assert cancelled.status_code == 200
    assert cancelled.json()["status"] == "cancelled"
    assert cancelled.json()["payment"]["status"] == "cancelled"
    assert cancelled.json()["orders"][0]["status"] == "cancelled"
    assert len(cancelled.json()["orders"][0]["events"]) == 3
    with TestSession() as db:
        assert db.get(Product, product).stock_quantity == 5


def test_shop_rejection_restores_stock_from_already_confirmed_split_order(
    client, customer_headers, product
):
    second_product = _second_shop_product()
    address_id = _address(client, customer_headers)
    for product_id in (product, second_product):
        assert client.post(
            "/api/v1/cart/items",
            headers=customer_headers,
            json={"product_id": product_id, "quantity": 2},
        ).status_code == 200
    checkout = client.post(
        "/api/v1/checkouts",
        headers=customer_headers,
        json={
            "address_id": address_id,
            "delivery_slot": "asap",
            "payment_method": "upi",
        },
    ).json()
    shopkeeper_headers = auth_headers(client, "+919999900003")

    accepted = client.post(
        f"/api/v1/shop/orders/{checkout['orders'][0]['id']}/decision",
        headers=shopkeeper_headers,
        json={"decision": "accept"},
    )
    assert accepted.status_code == 200
    rejected = client.post(
        f"/api/v1/shop/orders/{checkout['orders'][1]['id']}/decision",
        headers=shopkeeper_headers,
        json={"decision": "reject", "reason": "Not enough fresh stock"},
    )
    assert rejected.status_code == 200

    refreshed = client.get(
        f"/api/v1/checkouts/{checkout['id']}",
        headers=customer_headers,
    ).json()
    assert refreshed["status"] == "cancelled"
    assert all(order["status"] == "cancelled" for order in refreshed["orders"])
    assert refreshed["orders"][1]["rejection_reason"] == "Not enough fresh stock"
    assert any(event["status"] == "cancelled" for event in refreshed["orders"][0]["events"])
    with TestSession() as db:
        assert db.get(Product, product).stock_quantity == 5
        assert db.get(Product, second_product).stock_quantity == 10
        assert db.query(Payment).filter(Payment.checkout_id == checkout["id"]).count() == 0


def test_shop_cannot_confirm_stock_that_disappeared_after_checkout(
    client, customer_headers, product
):
    address_id = _address(client, customer_headers)
    assert client.post(
        "/api/v1/cart/items",
        headers=customer_headers,
        json={"product_id": product, "quantity": 3},
    ).status_code == 200
    checkout = client.post(
        "/api/v1/checkouts",
        headers=customer_headers,
        json={
            "address_id": address_id,
            "delivery_slot": "asap",
            "payment_method": "cod",
        },
    ).json()
    with TestSession() as db:
        row = db.get(Product, product)
        row.stock_quantity = 2
        db.commit()

    shopkeeper_headers = auth_headers(client, "+919999900003")
    rejected = client.post(
        f"/api/v1/shop/orders/{checkout['orders'][0]['id']}/decision",
        headers=shopkeeper_headers,
        json={"decision": "accept"},
    )
    assert rejected.status_code == 409
    with TestSession() as db:
        assert db.get(Product, product).stock_quantity == 2


def test_production_payment_fails_without_gateway_and_creates_no_payment(
    client, customer_headers, product, monkeypatch
):
    from app.core.config import settings

    address_id = _address(client, customer_headers)
    assert client.post(
        "/api/v1/cart/items",
        headers=customer_headers,
        json={"product_id": product, "quantity": 1},
    ).status_code == 200
    checkout = client.post(
        "/api/v1/checkouts",
        headers=customer_headers,
        json={
            "address_id": address_id,
            "delivery_slot": "asap",
            "payment_method": "card",
        },
    ).json()
    shopkeeper_headers = auth_headers(client, "+919999900003")
    accepted = client.post(
        f"/api/v1/shop/orders/{checkout['orders'][0]['id']}/decision",
        headers=shopkeeper_headers,
        json={"decision": "accept"},
    )
    assert accepted.status_code == 200

    monkeypatch.setattr(settings, "app_env", "production")
    response = client.post(
        f"/api/v1/checkouts/{checkout['id']}/payment",
        headers=customer_headers,
    )
    assert response.status_code == 503
    assert "No payment was attempted" in response.json()["detail"]
    with TestSession() as db:
        assert db.query(Payment).filter(Payment.checkout_id == checkout["id"]).count() == 0


def test_coupon_and_integer_allocation_boundaries(client, customer_headers):
    _ensure_coupon()
    invalid = client.post(
        "/api/v1/coupons/quote",
        headers=customer_headers,
        json={"code": "not-a-coupon", "subtotal_paise": 100000},
    )
    assert invalid.status_code == 422
    below_minimum = client.post(
        "/api/v1/coupons/quote",
        headers=customer_headers,
        json={"code": "DELTA10", "subtotal_paise": 49999},
    )
    assert below_minimum.status_code == 422
    shares = allocate_paise(5, [3, 1, 1])
    assert shares == [3, 1, 1]
    assert sum(shares) == 5


def test_list_to_cart_batch_is_atomic_and_rejects_duplicate_products(
    client, customer_headers, product
):
    with TestSession() as db:
        shop = db.query(Shop).filter(Shop.name == "Test Kirana").one()
        second = Product(
            shop_id=shop.id,
            name="Limited test item",
            brand="Test",
            unit="piece",
            price_paise=3000,
            mrp_paise=3500,
            stock_quantity=1,
            is_available=True,
        )
        db.add(second)
        db.commit()
        second_id = second.id

    failed = client.post(
        "/api/v1/cart/items/batch",
        headers=customer_headers,
        json={"items": [
            {"product_id": product, "quantity": 2},
            {"product_id": second_id, "quantity": 2},
        ]},
    )
    assert failed.status_code == 409
    assert client.get("/api/v1/cart", headers=customer_headers).json()["items"] == []

    added = client.post(
        "/api/v1/cart/items/batch",
        headers=customer_headers,
        json={"items": [
            {"product_id": product, "quantity": 2},
            {"product_id": second_id, "quantity": 1},
        ]},
    )
    assert added.status_code == 200
    assert added.json()["item_count"] == 3
    assert added.json()["subtotal_paise"] == 28000

    duplicate = client.post(
        "/api/v1/cart/items/batch",
        headers=customer_headers,
        json={"items": [
            {"product_id": product, "quantity": 1},
            {"product_id": product, "quantity": 1},
        ]},
    )
    assert duplicate.status_code == 422
    cart = client.get("/api/v1/cart", headers=customer_headers).json()
    assert len(cart["items"]) == 2
    assert cart["item_count"] == 3


def test_customer_can_compare_list_add_it_to_cart_and_checkout(
    client, customer_headers, product
):
    comparison = client.post(
        "/api/v1/matching/compare",
        headers=customer_headers,
        json={"items": [
            {
                "name": "Test wheat flour",
                "quantity": 2,
                "unit": "kg",
            },
        ]},
    )
    assert comparison.status_code == 200
    best_shop = comparison.json()["best_shop"]
    assert best_shop["matched_items"] == 1
    matched_line = best_shop["lines"][0]
    assert matched_line["product"]["id"] == product
    assert matched_line["product_quantity"] == 2

    cart = client.post(
        "/api/v1/cart/items/batch",
        headers=customer_headers,
        json={"items": [{
            "product_id": matched_line["product"]["id"],
            "quantity": int(matched_line["product_quantity"]),
        }]},
    )
    assert cart.status_code == 200
    assert cart.json()["item_count"] == 2
    assert cart.json()["subtotal_paise"] == 25000

    checkout = client.post(
        "/api/v1/checkouts",
        headers=customer_headers,
        json={
            "address_id": _address(client, customer_headers),
            "delivery_slot": "asap",
            "payment_method": "cod",
        },
    )
    assert checkout.status_code == 201
    assert checkout.json()["subtotal_paise"] == 25000
    assert len(checkout.json()["orders"]) == 1
    assert checkout.json()["orders"][0]["items"][0]["product_name"] == "Test wheat flour"
    assert client.get("/api/v1/cart", headers=customer_headers).json()["items"] == []


def test_legacy_sample_orders_appear_in_customer_history(client, customer_headers):
    with TestSession() as db:
        customer = db.query(User).filter(User.phone == "+919999900001").one()
        shop = db.query(Shop).filter(Shop.name == "Test Kirana").one()
        address = Address(
            user_id=customer.id,
            label="Home",
            line="Delta 1, near Community Centre",
            area="Delta 1, Greater Noida",
            is_default=True,
        )
        db.add(address)
        db.flush()
        order = MarketplaceOrder(
            customer_id=customer.id,
            status=OrderStatus.delivered,
            subtotal_paise=5000,
            delivery_fee_paise=1000,
            total_paise=6000,
            is_sample=True,
        )
        db.add(order)
        db.flush()
        db.add(OrderItem(
            order_id=order.id,
            shop_id=shop.id,
            product_name="Sample item",
            quantity=1,
            unit="piece",
            unit_price_paise=5000,
        ))
        db.commit()

        attach_legacy_sample_orders(db)
        db.commit()
        checkout = db.query(Checkout).one()
        assert checkout.status == "delivered"

    history = client.get("/api/v1/checkouts", headers=customer_headers)
    assert history.status_code == 200
    assert len(history.json()) == 1
    assert history.json()[0]["is_sample"] is True
    assert history.json()[0]["orders"][0]["shop_name"] == "Test Kirana"
