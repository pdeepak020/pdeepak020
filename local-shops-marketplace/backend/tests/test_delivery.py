import pytest
from conftest import TestSession, auth_headers

from app.models import Role, User

API = "/api/v1"
RIDER = "+919999900010"
OTHER_RIDER = "+919999900011"


@pytest.fixture
def riders(client):
    with TestSession() as db:
        db.add_all([
            User(phone=RIDER, full_name="Ravi Rider", role=Role.rider),
            User(phone=OTHER_RIDER, full_name="Other Rider", role=Role.rider),
        ])
        db.commit()
    return auth_headers(client, RIDER), auth_headers(client, OTHER_RIDER)


def _ready_order(client, customer, product, method="cod"):
    owner = auth_headers(client, "+919999900003")
    address = client.post(f"{API}/addresses", headers=customer, json={
        "label": "Home", "line": "House 12, Block A",
    }).json()
    client.post(f"{API}/cart/items", headers=customer, json={"product_id": product, "quantity": 1})
    checkout = client.post(f"{API}/checkouts", headers=customer, json={
        "address_id": address["id"], "delivery_slot": "asap", "payment_method": method,
    }).json()
    order_id = checkout["orders"][0]["id"]
    assert client.post(
        f"{API}/shop/orders/{order_id}/decision", headers=owner, json={"decision": "accept"}
    ).status_code == 200
    if method != "cod":
        client.post(f"{API}/checkouts/{checkout['id']}/payment", headers=customer)
    for step in ("packing", "ready"):
        assert client.post(
            f"{API}/shop/orders/{order_id}/status", headers=owner, json={"status": step}
        ).status_code == 200
    return checkout, order_id, owner


def test_cod_delivery_completes_order_cash_earnings_and_review(
    client, customer_headers, product, riders
):
    rider, other = riders
    checkout, order_id, owner = _ready_order(client, customer_headers, product)
    shop_id = checkout["orders"][0]["shop_id"]
    review_url = f"{API}/shops/{shop_id}/reviews/mine"
    assert client.put(review_url, headers=customer_headers, json={"rating": 5}).status_code == 403

    available = client.get(f"{API}/rider/deliveries/available", headers=rider).json()
    assert [row["id"] for row in available] == [order_id]
    assert available[0]["customer_phone"] is None
    assert available[0]["delivery_address"] is None

    claimed = client.post(f"{API}/rider/deliveries/{order_id}/claim", headers=rider)
    assert claimed.status_code == 200
    assert claimed.json()["customer_phone"] == "+919999900001"
    assert claimed.json()["cash_to_collect_paise"] == checkout["total_paise"]
    assert client.post(
        f"{API}/rider/deliveries/{order_id}/claim", headers=other
    ).status_code == 409
    tracked = client.get(f"{API}/checkouts/{checkout['id']}", headers=customer_headers).json()
    assert tracked["orders"][0]["rider_name"] == "Ravi Rider"

    status_url = f"{API}/rider/deliveries/{order_id}/status"
    assert client.post(status_url, headers=other, json={"status": "picked_up"}).status_code == 403
    assert client.post(
        status_url, headers=rider, json={"status": "delivered", "cash_collected": True}
    ).status_code == 409
    assert client.post(status_url, headers=rider, json={"status": "picked_up"}).status_code == 200
    assert client.post(
        f"{API}/checkouts/{checkout['id']}/cancel", headers=customer_headers
    ).status_code == 409
    assert client.post(status_url, headers=rider, json={"status": "delivered"}).status_code == 409
    done = client.post(
        status_url, headers=rider, json={"status": "delivered", "cash_collected": True}
    )
    assert done.status_code == 200
    assert done.json()["customer_phone"] is None

    finished = client.get(f"{API}/checkouts/{checkout['id']}", headers=customer_headers).json()
    assert finished["status"] == "delivered"
    assert finished["payment"]["status"] == "collected"
    earnings = client.get(f"{API}/shop/earnings", headers=owner).json()
    assert earnings["delivered_orders"] == 1

    assert client.put(
        review_url, headers=customer_headers, json={"rating": 5, "comment": " Fresh "}
    ).json()["comment"] == "Fresh"
    assert client.put(review_url, headers=customer_headers, json={"rating": 3}).status_code == 200
    assert len(client.get(f"{API}/shops/{shop_id}/reviews").json()) == 1
    assert client.get(f"{API}/shops/{shop_id}").json()["rating"] == 3.0


def test_prepaid_delivery_needs_no_cash_and_cancelled_order_leaves_queue(
    client, customer_headers, product, riders
):
    rider, _ = riders
    _, order_id, _ = _ready_order(client, customer_headers, product, method="upi")
    delivery = client.post(f"{API}/rider/deliveries/{order_id}/claim", headers=rider).json()
    assert delivery["cash_to_collect_paise"] == 0
    for step in ("picked_up", "delivered"):
        assert client.post(
            f"{API}/rider/deliveries/{order_id}/status", headers=rider, json={"status": step}
        ).status_code == 200

    cancelled, cancelled_id, _ = _ready_order(client, customer_headers, product)
    client.post(f"{API}/checkouts/{cancelled['id']}/cancel", headers=customer_headers)
    assert client.get(f"{API}/rider/deliveries/available", headers=rider).json() == []
    assert client.post(
        f"{API}/rider/deliveries/{cancelled_id}/claim", headers=rider
    ).status_code == 409


def test_split_order_is_delivered_only_after_every_shop_arrives(
    client, customer_headers, product, riders
):
    from test_checkout import _second_shop_product

    rider, _ = riders
    second = _second_shop_product()
    client.post(f"{API}/cart/items", headers=customer_headers, json={"product_id": second, "quantity": 1})
    owner = auth_headers(client, "+919999900003")
    address = client.post(
        f"{API}/addresses", headers=customer_headers, json={"line": "House 12"}
    ).json()
    client.post(f"{API}/cart/items", headers=customer_headers, json={"product_id": product, "quantity": 1})
    checkout = client.post(f"{API}/checkouts", headers=customer_headers, json={
        "address_id": address["id"], "delivery_slot": "asap", "payment_method": "cod",
    }).json()
    ids = [row["id"] for row in checkout["orders"]]
    assert len(ids) == 2
    for order_id in ids:
        client.post(f"{API}/shop/orders/{order_id}/decision", headers=owner, json={"decision": "accept"})
    # The second shop only starts packing after the first order has arrived.
    for index, order_id in enumerate(ids):
        for step in ("packing", "ready"):
            assert client.post(
                f"{API}/shop/orders/{order_id}/status", headers=owner, json={"status": step}
            ).status_code == 200
        client.post(f"{API}/rider/deliveries/{order_id}/claim", headers=rider)
        client.post(f"{API}/rider/deliveries/{order_id}/status", headers=rider, json={"status": "picked_up"})
        client.post(
            f"{API}/rider/deliveries/{order_id}/status", headers=rider,
            json={"status": "delivered", "cash_collected": True},
        )
        current = client.get(f"{API}/checkouts/{checkout['id']}", headers=customer_headers).json()
        assert current["status"] == ("confirmed" if index == 0 else "delivered")
        assert current["payment"]["status"] == ("due" if index == 0 else "collected")


def test_shop_registration_needs_admin_approval(client, admin_headers, other_headers):
    payload = {
        "owner_name": "New Owner", "name": "Brand New Bakery", "category": "bakery",
        "address": "Shop 4, Delta 1", "opening_time": "07:00", "closing_time": "20:00",
    }
    url = f"{API}/shops/register"
    assert client.post(url, headers=other_headers, json=payload).status_code == 422
    for wrong in ("27AAPFU0939F1ZX", "27AAPFU0939F1Z"):
        assert client.post(
            url, headers=other_headers, json={**payload, "gstin": wrong}
        ).status_code == 422
    payload["gstin"] = "27aapfu0939f1zv"
    created = client.post(f"{API}/shops/register", headers=other_headers, json=payload)
    assert created.status_code == 201
    shop_id = created.json()["id"]
    assert created.json()["pan"] == "AAPFU0939F"
    waiting = client.get(f"{API}/admin/shops?approved=false", headers=admin_headers).json()
    mine = next(row for row in waiting if row["id"] == shop_id)
    assert (mine["owner_name"], mine["owner_phone"], mine["gstin"]) == (
        "New Owner", "+919999900098", "27AAPFU0939F1ZV",
    )
    assert client.get(f"{API}/auth/me", headers=other_headers).json()["role"] == "shopkeeper"
    assert client.get(f"{API}/shop/dashboard", headers=other_headers).status_code == 200
    assert client.post(f"{API}/shops/register", headers=other_headers, json=payload).status_code == 403
    assert client.get(f"{API}/shops/{shop_id}").status_code == 404
    client.patch(f"{API}/admin/shops/{shop_id}/approval", headers=admin_headers, json={"approved": True})
    assert client.get(f"{API}/shops/{shop_id}").status_code == 200


def test_shop_without_gst_registers_with_pan(client, other_headers):
    payload = {
        "owner_name": "New Owner", "name": "Small Shop", "category": "kirana",
        "address": "Shop 4, Delta 1", "pan": "abcde1234f",
    }
    created = client.post(f"{API}/shops/register", headers=other_headers, json=payload)
    assert created.status_code == 201
    assert (created.json()["gstin"], created.json()["pan"]) == (None, "ABCDE1234F")


def test_rider_registers_with_phone_and_rider_id_then_signs_in_by_phone(
    client, admin_headers, other_headers, customer_headers, riders
):
    url, register = f"{API}/admin/rider-invites", f"{API}/riders/register"
    invite = {"phone": "+919999900098", "full_name": "New Rider"}
    assert client.post(url, headers=customer_headers, json=invite).status_code == 403
    issued = client.post(url, headers=admin_headers, json=invite)
    assert issued.status_code == 201
    code = issued.json()["rider_code"]
    # One ID per phone, and never for a phone that already has a work account.
    assert client.post(url, headers=admin_headers, json=invite).status_code == 409
    assert client.post(
        url, headers=admin_headers, json={"phone": RIDER, "full_name": "Again"}
    ).status_code == 409

    # The ID only works with the phone number it was given to.
    assert client.post(
        register, headers=customer_headers, json={"rider_id": code}
    ).status_code == 400
    assert client.post(
        register, headers=other_headers, json={"rider_id": "RD-WRONG1"}
    ).status_code == 400
    assert client.get(f"{API}/rider/deliveries", headers=other_headers).status_code == 403

    joined = client.post(register, headers=other_headers, json={"rider_id": f" {code.lower()} "})
    assert joined.status_code == 200
    assert (joined.json()["role"], joined.json()["full_name"]) == ("rider", "New Rider")
    assert client.get(url, headers=admin_headers).json() == []
    rows = client.get(f"{API}/admin/riders", headers=admin_headers).json()
    assert next(r for r in rows if r["phone"] == "+919999900098")["rider_code"] == code
    again = auth_headers(client, "+919999900098")
    assert client.get(f"{API}/auth/me", headers=again).json()["role"] == "rider"


def test_admin_can_cancel_a_rider_id(client, admin_headers, other_headers):
    url = f"{API}/admin/rider-invites"
    issued = client.post(url, headers=admin_headers, json={
        "phone": "+919999900098", "full_name": "Wrong Person",
    }).json()
    assert client.delete(f"{url}/{issued['id']}", headers=admin_headers).status_code == 204
    assert client.post(
        f"{API}/riders/register", headers=other_headers, json={"rider_id": issued["rider_code"]}
    ).status_code == 400


def test_admin_manages_riders_and_reads_overview(
    client, admin_headers, customer_headers, product, riders
):
    rider, _ = riders
    assert client.get(f"{API}/admin/overview", headers=customer_headers).status_code == 403

    _, order_id, _ = _ready_order(client, customer_headers, product)
    client.post(f"{API}/rider/deliveries/{order_id}/claim", headers=rider)
    rows = client.get(f"{API}/admin/riders", headers=admin_headers).json()
    busy = next(row for row in rows if row["phone"] == RIDER)
    idle = next(row for row in rows if row["phone"] == OTHER_RIDER)
    assert busy["active_deliveries"] == 1
    assert client.patch(
        f"{API}/admin/riders/{busy['id']}", headers=admin_headers, json={"is_active": False}
    ).status_code == 409
    assert client.patch(
        f"{API}/admin/riders/{idle['id']}", headers=admin_headers, json={"is_active": False}
    ).json()["is_active"] is False
    overview = client.get(f"{API}/admin/overview", headers=admin_headers).json()
    assert overview["pending_shops"] == 1
    assert overview["orders_by_status"]["ready"] == 1
    renamed = client.patch(f"{API}/auth/me", headers=customer_headers, json={"full_name": " Asha "})
    assert renamed.json()["full_name"] == "Asha"
