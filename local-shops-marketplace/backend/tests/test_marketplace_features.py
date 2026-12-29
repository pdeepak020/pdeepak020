import hashlib
import hmac
import json
from datetime import timedelta

import pytest
from conftest import TestSession, auth_headers
from test_checkout import _ensure_coupon, _second_shop_product

from app.core.clock import now_utc
from app.core.config import settings
from app.models import (
    Checkout, Coupon, MarketplaceOrder, Notification, OrderStatus, Payment, Product, Role, Shop,
    SupportTicket, User,
)
from app.services.invoices import split_gst
from app.services.tracking import notify_late_orders

API = "/api/v1"
OWNER = "+919999900003"
RIDER = "+919999900010"


@pytest.fixture
def owner_headers(client):
    return auth_headers(client, OWNER)


@pytest.fixture
def rider_headers(client):
    with TestSession() as db:
        db.add(User(phone=RIDER, full_name="Ravi Rider", role=Role.rider))
        db.commit()
    return auth_headers(client, RIDER)


def _add_product(name="Spare flour", price=11000, stock=20, **extra):
    with TestSession() as db:
        shop = db.query(Shop).filter(Shop.name == "Test Kirana").one()
        row = Product(
            shop_id=shop.id, name=name, unit="kg", price_paise=price,
            mrp_paise=price + 1000, stock_quantity=stock, **extra,
        )
        db.add(row)
        db.commit()
        return row.id


def _stock(product_id):
    with TestSession() as db:
        return db.get(Product, product_id).stock_quantity


def _order(client, headers, quantities, method="cod", coupon=None):
    address = client.post(f"{API}/addresses", headers=headers, json={"line": "House 12"}).json()
    for product_id, quantity in quantities.items():
        assert client.post(f"{API}/cart/items", headers=headers, json={
            "product_id": product_id, "quantity": quantity,
        }).status_code == 200
    response = client.post(f"{API}/checkouts", headers=headers, json={
        "address_id": address["id"], "delivery_slot": "asap", "payment_method": method,
        "coupon_code": coupon,
    })
    assert response.status_code == 201, response.text
    return response.json()


def _accept(client, headers, checkout):
    for order in checkout["orders"]:
        response = client.post(
            f"{API}/shop/orders/{order['id']}/decision", headers=headers, json={"decision": "accept"}
        )
        assert response.status_code == 200, response.text


def _deliver(client, owner, rider, checkout):
    for order in checkout["orders"]:
        for step in ("packing", "ready"):
            assert client.post(
                f"{API}/shop/orders/{order['id']}/status", headers=owner, json={"status": step}
            ).status_code == 200
    for order in checkout["orders"]:
        client.post(f"{API}/rider/deliveries/{order['id']}/claim", headers=rider)
        for body in ({"status": "picked_up"}, {"status": "delivered", "cash_collected": True}):
            assert client.post(
                f"{API}/rider/deliveries/{order['id']}/status", headers=rider, json=body
            ).status_code == 200


def _assert_reconciles(checkout):
    orders = checkout["orders"]
    for order in orders:
        assert order["subtotal_paise"] == sum(row["line_total_paise"] for row in order["items"])
        assert order["total_paise"] == (
            order["subtotal_paise"] - order["discount_paise"] + order["delivery_fee_paise"]
        )
    assert checkout["subtotal_paise"] == sum(row["subtotal_paise"] for row in orders)
    assert checkout["discount_paise"] == sum(row["discount_paise"] for row in orders)
    assert checkout["total_paise"] == sum(row["total_paise"] for row in orders)
    if checkout["payment"]:
        assert checkout["payment"]["amount_paise"] == checkout["total_paise"]


def test_bulk_price_is_used_in_matching_cart_and_order(client, customer_headers):
    product_id = _add_product("Bulk rice", 10000, bulk_min_quantity=10, bulk_price_paise=9000)
    for quantity, total in ((9, 90000), (10, 90000), (11, 99000)):
        match = client.post(f"{API}/matching/compare", headers=customer_headers, json={
            "items": [{"name": "bulk rice", "quantity": quantity, "unit": "kg"}],
        }).json()["best_shop"]
        assert match["subtotal_paise"] == total
        assert match["total_paise"] == total + 1000
    checkout = _order(client, customer_headers, {product_id: 10})
    assert checkout["orders"][0]["items"][0]["unit_price_paise"] == 9000
    _assert_reconciles(checkout)


def test_packet_request_matches_kilo_item_but_weight_does_not_match_packet(client, customer_headers):
    _add_product("Salt", 2200)
    with TestSession() as db:
        shop = db.query(Shop).filter(Shop.name == "Test Kirana").one()
        db.add(Product(shop_id=shop.id, name="Turmeric powder", unit="packet", price_paise=3200,
                       mrp_paise=3200, stock_quantity=9))
        db.commit()
    result = client.post(f"{API}/matching/compare", headers=customer_headers, json={"items": [
        {"name": "namak", "quantity": 5, "unit": "packet"},
        {"name": "haldi", "quantity": 2, "unit": "kg"},
    ]}).json()["best_shop"]
    assert result["lines"][0]["product_quantity"] == 5
    assert result["missing_items"] == ["haldi"]


def test_substitution_accept_and_decline_keep_totals_exact(
    client, customer_headers, owner_headers, product
):
    _ensure_coupon()
    other = _add_product("Good flour", 13000)
    keep = _add_product("Family sugar", 40000)
    checkout = _order(client, customer_headers, {product: 2, keep: 1}, coupon="DELTA10")
    order = checkout["orders"][0]
    item = next(row for row in order["items"] if row["product_id"] == product)
    propose = f"{API}/shop/orders/{order['id']}/items/{item['id']}/substitution"
    answer = f"{API}/checkouts/{checkout['id']}/items/{item['id']}/substitution"
    assert client.post(answer, headers=customer_headers, json={"accept": True}).status_code == 409
    assert client.post(propose, headers=owner_headers, json={
        "product_id": other, "quantity": 99}).status_code == 409
    offered = client.post(propose, headers=owner_headers, json={"product_id": other, "quantity": 2})
    assert offered.json()["items"][0]["substitute"]["line_total_paise"] == 26000
    blocked = client.post(f"{API}/shop/orders/{order['id']}/decision", headers=owner_headers,
                          json={"decision": "accept"})
    assert blocked.status_code == 409
    changed = client.post(answer, headers=customer_headers, json={"accept": True}).json()
    assert changed["subtotal_paise"] == 66000
    assert changed["discount_paise"] == 5000
    _assert_reconciles(changed)
    _accept(client, owner_headers, changed)
    assert _stock(other) == 18 and _stock(product) == 5
    client.post(f"{API}/checkouts/{checkout['id']}/cancel", headers=customer_headers)
    assert _stock(other) == 20

    second = _order(client, customer_headers, {product: 2, keep: 1}, coupon="DELTA10")
    order = second["orders"][0]
    item = next(row for row in order["items"] if row["product_id"] == product)
    client.post(f"{API}/shop/orders/{order['id']}/items/{item['id']}/substitution",
                headers=owner_headers, json={"product_id": other, "quantity": 1})
    declined = client.post(f"{API}/checkouts/{second['id']}/items/{item['id']}/substitution",
                           headers=customer_headers, json={"accept": False}).json()
    assert len(declined["orders"][0]["items"]) == 1
    assert declined["discount_paise"] == 0  # Below the coupon minimum now.
    _assert_reconciles(declined)


def test_accepting_checks_stock_across_repeated_items(
    client, customer_headers, owner_headers, product
):
    other = _add_product("Good flour", 13000, stock=3)
    checkout = _order(client, customer_headers, {product: 1, other: 2})
    order = checkout["orders"][0]
    item = next(row for row in order["items"] if row["product_id"] == product)
    client.post(f"{API}/shop/orders/{order['id']}/items/{item['id']}/substitution",
                headers=owner_headers, json={"product_id": other, "quantity": 2})
    client.post(f"{API}/checkouts/{checkout['id']}/items/{item['id']}/substitution",
                headers=customer_headers, json={"accept": True})
    refused = client.post(f"{API}/shop/orders/{order['id']}/decision", headers=owner_headers,
                          json={"decision": "accept"})
    assert refused.status_code == 409
    assert _stock(other) == 3


def test_split_tracking_assigns_one_rider_and_reports_real_times(
    client, customer_headers, owner_headers, rider_headers, product
):
    second = _second_shop_product()
    checkout = _order(client, customer_headers, {product: 1, second: 1})
    url = f"{API}/checkouts/{checkout['id']}/tracking"
    waiting = client.get(url, headers=customer_headers).json()
    assert waiting["is_waiting_for_shops"] and len(waiting["stops"]) == 2
    _accept(client, owner_headers, checkout)
    first_id, second_id = [row["id"] for row in checkout["orders"]]
    for step in ("packing", "ready"):
        client.post(f"{API}/shop/orders/{first_id}/status", headers=owner_headers, json={"status": step})
    client.post(f"{API}/rider/deliveries/{first_id}/claim", headers=rider_headers)
    mine = client.get(f"{API}/rider/deliveries", headers=rider_headers).json()
    assert {row["id"] for row in mine} == {first_id, second_id}
    early = client.post(f"{API}/rider/deliveries/{second_id}/status", headers=rider_headers,
                        json={"status": "picked_up"})
    assert early.status_code == 409
    client.post(f"{API}/rider/deliveries/{first_id}/status", headers=rider_headers,
                json={"status": "picked_up"})
    tracked = client.get(url, headers=customer_headers).json()
    assert tracked["rider_name"] == "Ravi Rider"
    assert tracked["stops"][0]["order_id"] == first_id
    assert tracked["stops"][0]["picked_up_at"] and tracked["stops"][1]["pickup_estimate"]
    assert tracked["stops"][1]["leg_minutes"] >= 1
    assert tracked["stops"][1]["pickup_estimate"] < tracked["delivery_eta"]
    route = client.get(f"{API}/rider/routes", headers=rider_headers).json()
    assert route[0]["tracking"]["checkout_id"] == checkout["id"]
    assert client.get(url, headers=auth_headers(client, "+919999900098")).status_code == 404


def test_late_shop_is_reported_once(client, customer_headers, owner_headers, product):
    checkout = _order(client, customer_headers, {product: 1})
    _accept(client, owner_headers, checkout)
    with TestSession() as db:
        assert notify_late_orders(db) == 0
        order = db.get(MarketplaceOrder, checkout["orders"][0]["id"])
        order.ready_by = now_utc() - timedelta(minutes=11)
        db.commit()
        assert notify_late_orders(db) == 1
        assert notify_late_orders(db) == 0
        assert db.query(Notification).filter(Notification.title == "Order running late").count() == 1
    tracked = client.get(f"{API}/checkouts/{checkout['id']}/tracking", headers=customer_headers).json()
    assert tracked["is_delayed"] is True


def test_reorder_bill_and_refund_after_delivery(
    client, customer_headers, owner_headers, rider_headers, admin_headers, product
):
    checkout = _order(client, customer_headers, {product: 2})
    order_id = checkout["orders"][0]["id"]
    bill = f"{API}/shop-orders/{order_id}/bill-link"
    _accept(client, owner_headers, checkout)
    assert client.post(bill, headers=customer_headers).status_code == 409
    _deliver(client, owner_headers, rider_headers, checkout)

    link = client.post(bill, headers=customer_headers).json()["path"]
    page = client.get(f"{API}{link}")
    assert page.status_code == 200 and "Test wheat flour" in page.text and "₹260.00" in page.text
    assert client.post(bill, headers=owner_headers).status_code == 200
    assert client.post(bill, headers=rider_headers).status_code == 404
    assert client.get(f"{API}/bills/not-a-token").status_code == 404

    again = client.post(f"{API}/checkouts/{checkout['id']}/reorder", headers=customer_headers).json()
    assert again == {"added_items": 1, "skipped_items": []}
    too_many = client.post(f"{API}/checkouts/{checkout['id']}/reorder", headers=customer_headers).json()
    assert too_many["skipped_items"] == ["Test wheat flour"]

    ticket = client.post(f"{API}/support/tickets", headers=customer_headers, json={
        "kind": "damaged_item", "message": "One pack was torn", "checkout_id": checkout["id"],
    }).json()
    decide = f"{API}/admin/tickets/{ticket['id']}/decision"
    assert client.post(decide, headers=customer_headers, json={}).status_code == 403
    listed = client.get(f"{API}/admin/tickets", headers=admin_headers).json()
    assert listed[0]["refundable_paise"] == 26000
    body = {"decision": "resolve", "reply": "Sorry about that", "refund_paise": 26001}
    assert client.post(decide, headers=admin_headers, json=body).status_code == 409
    body["refund_paise"] = 12500
    assert client.post(decide, headers=admin_headers, json=body).status_code == 200
    assert client.post(decide, headers=admin_headers, json=body).status_code == 409
    with TestSession() as db:
        payment = db.query(Payment).filter(Payment.checkout_id == checkout["id"]).one()
        assert (payment.refunded_paise, payment.status) == (12500, "collected")
    assert client.get(f"{API}/admin/overview", headers=admin_headers).json()["commission_paise"] == 1250


def test_gst_parts_always_add_up():
    for total in (1, 99, 100, 10500, 12345, 999999):
        for rate in (0, 5, 12, 18, 40):
            taxable, cgst, sgst = split_gst(total, rate)
            assert taxable + cgst + sgst == total
            assert 0 <= sgst - cgst <= 1
    assert split_gst(10500, 5) == (10000, 250, 250)


def test_five_orders_reconcile_money_and_stock(
    client, customer_headers, owner_headers, rider_headers, product
):
    _ensure_coupon()
    second = _second_shop_product()
    third = _add_product("Family sugar", 33333, stock=50)
    before = {row: _stock(row) for row in (product, second, third)}
    sold = {row: 0 for row in before}
    cases = [
        ({product: 1}, None, "deliver"),
        ({product: 1, second: 1}, None, "deliver"),
        ({product: 1, second: 1, third: 2}, "DELTA10", "deliver"),
        ({third: 3}, "DELTA10", "cancel"),
        ({product: 1, second: 1}, None, "reject"),
    ]
    for quantities, coupon, ending in cases:
        checkout = _order(client, customer_headers, quantities, coupon=coupon)
        _assert_reconciles(checkout)
        if ending == "reject":
            client.post(f"{API}/shop/orders/{checkout['orders'][0]['id']}/decision",
                        headers=owner_headers, json={"decision": "accept"})
            client.post(f"{API}/shop/orders/{checkout['orders'][1]['id']}/decision",
                        headers=owner_headers, json={"decision": "reject"})
            continue
        _accept(client, owner_headers, checkout)
        if ending == "cancel":
            client.post(f"{API}/checkouts/{checkout['id']}/cancel", headers=customer_headers)
            continue
        _deliver(client, owner_headers, rider_headers, checkout)
        for row, quantity in quantities.items():
            sold[row] += quantity
    assert {row: _stock(row) for row in before} == {row: before[row] - sold[row] for row in before}


def test_family_list_sharing_permissions(client, customer_headers, other_headers):
    created = client.post(f"{API}/lists", headers=customer_headers, json={
        "name": "Ration", "items": [{"name": "atta", "quantity": 5, "unit": "kg"}],
    }).json()
    url = f"{API}/lists/{created['id']}"
    assert client.get(url, headers=other_headers).status_code == 404
    code = client.post(f"{url}/share", headers=customer_headers).json()["share_code"]
    joined = client.post(f"{API}/lists/join", headers=other_headers, json={"code": code.lower()}).json()
    assert joined["is_owner"] is False and joined["share_code"] is None
    assert client.post(f"{API}/lists/join", headers=other_headers, json={"code": code}).status_code == 200
    edited = client.put(url, headers=other_headers, json={"name": "Ration", "items": []})
    assert edited.status_code == 200
    assert client.post(f"{url}/share", headers=other_headers).status_code == 403
    client.delete(url, headers=other_headers)
    assert client.get(url, headers=other_headers).status_code == 404
    assert client.get(url, headers=customer_headers).json()["items"] == []
    client.delete(f"{url}/share", headers=customer_headers)
    assert client.post(f"{API}/lists/join", headers=other_headers, json={"code": code}).status_code == 404


def test_favourites_and_addresses(client, customer_headers, other_headers):
    shop_id = client.get(f"{API}/shops").json()[0]["id"]
    for _ in range(2):
        assert client.put(f"{API}/favourites/{shop_id}", headers=customer_headers).status_code == 204
    assert len(client.get(f"{API}/favourites", headers=customer_headers).json()) == 1
    assert client.get(f"{API}/favourites", headers=other_headers).json() == []
    client.delete(f"{API}/favourites/{shop_id}", headers=customer_headers)
    assert client.get(f"{API}/favourites", headers=customer_headers).json() == []

    first = client.post(f"{API}/addresses", headers=customer_headers,
                        json={"line": "House 1", "is_default": True}).json()
    second = client.post(f"{API}/addresses", headers=customer_headers, json={"line": "House 2"}).json()
    assert client.delete(f"{API}/addresses/{first['id']}", headers=other_headers).status_code == 404
    client.delete(f"{API}/addresses/{first['id']}", headers=customer_headers)
    rows = client.get(f"{API}/addresses", headers=customer_headers).json()
    assert [(row["id"], row["is_default"]) for row in rows] == [(second["id"], True)]


def test_referral_coupon_is_personal_and_single_use(
    client, customer_headers, other_headers, owner_headers, rider_headers, product
):
    code = client.get(f"{API}/referral", headers=customer_headers).json()["code"]
    apply = f"{API}/referral/apply"
    assert client.post(apply, headers=customer_headers, json={"code": code}).status_code == 422
    mine = client.post(apply, headers=other_headers, json={"code": code}).json()
    coupon = mine["coupons"][0]["code"]
    assert client.post(apply, headers=other_headers, json={"code": code}).status_code == 409
    quote = {"code": coupon, "subtotal_paise": 25000}
    assert client.post(f"{API}/coupons/quote", headers=customer_headers, json=quote).status_code == 422
    assert client.post(f"{API}/coupons/quote", headers=other_headers, json=quote).status_code == 200
    cancelled = _order(client, other_headers, {product: 2}, coupon=coupon)
    assert client.post(f"{API}/coupons/quote", headers=other_headers, json=quote).status_code == 422
    client.post(f"{API}/checkouts/{cancelled['id']}/cancel", headers=other_headers)
    checkout = _order(client, other_headers, {product: 2}, coupon=coupon)
    assert checkout["discount_paise"] == 2500
    _accept(client, owner_headers, checkout)
    _deliver(client, owner_headers, rider_headers, checkout)
    reward = client.get(f"{API}/referral", headers=customer_headers).json()
    assert reward["invited_count"] == 1
    assert [row["code"].startswith("THANKS") for row in reward["coupons"]] == [True]


def test_quote_request_becomes_an_orderable_item(client, customer_headers, owner_headers):
    shop = next(row for row in client.get(f"{API}/shops").json() if row["name"] == "Test Kirana")
    body = {"shop_id": shop["id"], "items": [{"name": "Makhana", "quantity": 2, "unit": "packet"},
                                             {"name": "Unicorn", "quantity": 1}]}
    for _ in range(2):
        rows = client.post(f"{API}/quotes", headers=customer_headers, json=body).json()
    waiting = client.get(f"{API}/shop/quotes", headers=owner_headers).json()
    assert [row["id"] for row in waiting] == [row["id"] for row in rows]
    reply = f"{API}/shop/quotes/{rows[0]['id']}/reply"
    assert client.post(reply, headers=owner_headers, json={}).status_code == 422
    quoted = client.post(reply, headers=owner_headers, json={"unit": "packet", "price_paise": 9900}).json()
    client.post(f"{API}/shop/quotes/{rows[1]['id']}/reply", headers=owner_headers, json={"decline": True})
    assert client.post(reply, headers=owner_headers, json={"decline": True}).status_code == 409
    added = client.post(f"{API}/cart/items", headers=customer_headers,
                        json={"product_id": quoted["product"]["id"], "quantity": 2})
    assert added.json()["subtotal_paise"] == 19800
    assert {row["status"] for row in client.get(f"{API}/quotes", headers=customer_headers).json()} == {
        "quoted", "declined"}


def test_spoken_stock_is_suggested_then_added_together(client, owner_headers, product):
    salt = _add_product("Salt", 2200, stock=1)
    rows = client.post(f"{API}/shop/stock/read", headers=owner_headers,
                       json={"text": "20 packet namak aaya\nदस किलो नमक आया\n3 dragonfruit"}).json()["rows"]
    assert [(row["product_id"], row["quantity"]) for row in rows] == [(salt, 20), (salt, 10), (None, 3)]
    assert _stock(salt) == 1
    add = f"{API}/shop/stock/add"
    assert client.post(add, headers=owner_headers, json={"items": [
        {"product_id": salt, "quantity": 5}, {"product_id": 9999, "quantity": 5}]}).status_code == 404
    assert _stock(salt) == 1
    client.post(add, headers=owner_headers, json={"items": [
        {"product_id": salt, "quantity": 20}, {"product_id": salt, "quantity": 10}]})
    assert _stock(salt) == 31


def test_admin_moderates_products_and_assigns_rider(
    client, customer_headers, admin_headers, owner_headers, rider_headers, product
):
    checkout = _order(client, customer_headers, {product: 1})
    rider_id = client.get(f"{API}/auth/me", headers=rider_headers).json()["id"]
    assign = f"{API}/admin/orders/{checkout['id']}/rider"
    assert client.post(assign, headers=admin_headers, json={"rider_id": rider_id}).status_code == 409
    _accept(client, owner_headers, checkout)
    assert client.post(assign, headers=admin_headers, json={"rider_id": 99999}).status_code == 404
    assigned = client.post(assign, headers=admin_headers, json={"rider_id": rider_id}).json()
    assert assigned["rider_name"] == "Ravi Rider"
    assert client.get(f"{API}/admin/orders", headers=admin_headers).json()[0]["rider_id"] == rider_id

    url = f"{API}/admin/products/{product}"
    assert client.patch(url, headers=admin_headers, json={"is_blocked": True}).status_code == 422
    client.patch(url, headers=admin_headers, json={"is_blocked": True, "reason": "Wrong photo"})
    assert client.get(f"{API}/products").json() == []
    row = client.get(f"{API}/shop/products", headers=owner_headers).json()[0]
    assert row["block_reason"] == "Wrong photo"
    row["is_available"] = True
    saved = client.put(f"{API}/shop/products/{product}", headers=owner_headers, json=row).json()
    assert saved["is_available"] is False
    client.patch(url, headers=admin_headers, json={"is_blocked": False})
    assert len(client.get(f"{API}/products").json()) == 1


def test_packing_checklist_and_shop_notifications(client, customer_headers, owner_headers, product):
    checkout = _order(client, customer_headers, {product: 1})
    order = checkout["orders"][0]
    url = f"{API}/shop/orders/{order['id']}/items/{order['items'][0]['id']}/packed"
    _accept(client, owner_headers, checkout)
    assert client.patch(url, headers=owner_headers, json={"is_packed": True}).status_code == 409
    client.post(f"{API}/shop/orders/{order['id']}/status", headers=owner_headers, json={"status": "packing"})
    assert client.patch(url, headers=owner_headers, json={"is_packed": True}).json()["items"][0]["is_packed"]
    notices = client.get(f"{API}/notifications", headers=owner_headers).json()
    assert notices[0]["title"] == "New order"
    assert client.patch(f"{API}/notifications/{notices[0]['id']}/read",
                        headers=owner_headers).status_code == 200


def test_razorpay_flow_needs_valid_signatures(
    client, customer_headers, owner_headers, product, monkeypatch
):
    for key, value in {
        "payment_provider": "razorpay", "razorpay_key_id": "key", "razorpay_key_secret": "secret",
        "razorpay_webhook_secret": "hook",
    }.items():
        monkeypatch.setattr(settings, key, value)
    monkeypatch.setattr(
        "app.services.payments.RazorpayPaymentGateway.create_order", lambda self, row: f"order_{row.id}"
    )

    def sign(secret, message):
        return hmac.new(secret.encode(), message.encode(), hashlib.sha256).hexdigest()

    def start():
        checkout = _order(client, customer_headers, {product: 1}, method="upi")
        _accept(client, owner_headers, checkout)
        opened = client.post(f"{API}/checkouts/{checkout['id']}/payment/order", headers=customer_headers)
        assert opened.json()["amount_paise"] == checkout["total_paise"]
        return checkout["id"], opened.json()["provider_order_id"]

    checkout_id, order_id = start()
    verify = f"{API}/checkouts/{checkout_id}/payment/verify"
    body = {"provider_order_id": order_id, "payment_id": "pay_1", "signature": "bad"}
    assert client.post(verify, headers=customer_headers, json=body).status_code == 400
    body["signature"] = sign("secret", f"{order_id}|pay_1")
    assert client.post(verify, headers=customer_headers, json=body).json()["status"] == "confirmed"

    late_id, late_order = start()
    client.post(f"{API}/checkouts/{late_id}/cancel", headers=customer_headers)
    event = json.dumps({"event": "payment.captured", "payload": {"payment": {"entity": {
        "id": "pay_2", "order_id": late_order}}}})
    hook = f"{API}/payments/razorpay/webhook"
    assert client.post(hook, content=event, headers={"X-Razorpay-Signature": "bad"}).status_code == 400
    for _ in range(2):
        assert client.post(
            hook, content=event, headers={"X-Razorpay-Signature": sign("hook", event)}
        ).status_code == 200
    with TestSession() as db:
        assert db.get(Checkout, late_id).status == "cancelled"
        assert db.query(SupportTicket).filter(SupportTicket.checkout_id == late_id).count() == 1


def test_sample_reset_rebuilds_data_and_is_limited(client, monkeypatch):
    from app.models import FavouriteShop, SavedList
    from app.seed import seed

    with TestSession() as db:
        db.query(Shop).delete()
        db.query(User).delete()
        db.commit()
        seed(db)
    url = f"{API}/sample-data/reset"
    assert client.post(url, headers=auth_headers(client, "+919999900098")).status_code == 403
    sample = auth_headers(client, "+919999900001")
    history = client.get(f"{API}/checkouts", headers=sample).json()
    for checkout in history:
        _assert_reconciles(checkout)
    assert client.post(f"{API}/checkouts/{history[0]['id']}/reorder",
                       headers=sample).json()["added_items"] == 3
    client.put(f"{API}/favourites/{client.get(f'{API}/shops').json()[0]['id']}", headers=sample)
    assert client.post(url, headers=sample).status_code == 204
    with TestSession() as db:
        assert db.query(Shop).count() == 80
        assert db.query(SavedList).count() == 3
        assert db.query(FavouriteShop).count() == 0
        sample_id = db.query(User.id).filter(User.phone == "+919999900001").scalar()
        assert db.query(Checkout).filter(Checkout.customer_id == sample_id).count() == 2
        assert db.query(User).filter(User.phone == "+919999900098").count() == 1
        assert db.query(Coupon).count() == 1
        assert db.query(MarketplaceOrder).filter(
            MarketplaceOrder.customer_id == sample_id,
            MarketplaceOrder.status == OrderStatus.delivered).count() == 2
    monkeypatch.setattr(settings, "app_env", "production")
    assert client.post(url, headers=auth_headers_production(client, monkeypatch)).status_code == 404


def auth_headers_production(client, monkeypatch):
    monkeypatch.setattr(settings, "app_env", "test")
    headers = auth_headers(client, "+919999900002")
    monkeypatch.setattr(settings, "app_env", "production")
    return headers
