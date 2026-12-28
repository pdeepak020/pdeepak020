def test_cart_persists_items_and_integer_paise_totals(client, customer_headers, product):
    empty = client.get("/api/v1/cart", headers=customer_headers)
    assert empty.status_code == 200
    assert empty.json() == {"items": [], "item_count": 0, "subtotal_paise": 0}

    added = client.post(
        "/api/v1/cart/items", headers=customer_headers,
        json={"product_id": product, "quantity": 2},
    )
    assert added.status_code == 200
    assert added.json()["item_count"] == 2
    assert added.json()["subtotal_paise"] == 25000

    incremented = client.post(
        "/api/v1/cart/items", headers=customer_headers,
        json={"product_id": product, "quantity": 1},
    )
    assert incremented.json()["items"][0]["quantity"] == 3
    assert incremented.json()["subtotal_paise"] == 37500

    changed = client.patch(
        f"/api/v1/cart/items/{product}", headers=customer_headers, json={"quantity": 4},
    )
    assert changed.json()["subtotal_paise"] == 50000
    assert client.patch(
        f"/api/v1/cart/items/{product}", headers=customer_headers, json={"quantity": 6},
    ).status_code == 409

    removed = client.delete(f"/api/v1/cart/items/{product}", headers=customer_headers)
    assert removed.status_code == 200
    assert removed.json()["items"] == []
    assert removed.json()["subtotal_paise"] == 0


def test_cart_enforces_stock_availability_and_customer_role(
    client, customer_headers, admin_headers, other_headers, product,
):
    overstock = client.post(
        "/api/v1/cart/items", headers=customer_headers,
        json={"product_id": product, "quantity": 6},
    )
    assert overstock.status_code == 409
    assert client.get("/api/v1/cart", headers=admin_headers).status_code == 403

    unavailable = client.post(
        "/api/v1/cart/items", headers=customer_headers,
        json={"product_id": 99999, "quantity": 1},
    )
    assert unavailable.status_code == 404

    other_cart = client.get("/api/v1/cart", headers=other_headers)
    assert other_cart.status_code == 200
    assert other_cart.json()["items"] == []
