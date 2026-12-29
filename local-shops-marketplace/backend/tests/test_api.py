from conftest import TestSession

from app.models import Product, Shop


def test_otp_login_and_saved_list_crud(client, customer_headers):
    me = client.get("/api/v1/auth/me", headers=customer_headers)
    assert me.status_code == 200
    assert me.json()["role"] == "customer"

    created = client.post("/api/v1/lists", headers=customer_headers, json={
        "name": "Monthly Ration",
        "items": [{"name": "atta", "quantity": 2, "unit": "kg"}],
    })
    assert created.status_code == 201
    list_id = created.json()["id"]
    assert created.json()["items"][0]["name"] == "atta"

    updated = client.put(f"/api/v1/lists/{list_id}", headers=customer_headers, json={
        "name": "Ration", "items": [],
    })
    assert updated.status_code == 200
    assert updated.json()["name"] == "Ration"
    assert updated.json()["items"] == []

    assert client.delete(f"/api/v1/lists/{list_id}", headers=customer_headers).status_code == 204
    assert client.get("/api/v1/lists", headers=customer_headers).json() == []


def test_saved_lists_are_private_and_admin_routes_enforce_role(client, customer_headers, admin_headers, other_headers):
    made = client.post("/api/v1/lists", headers=customer_headers, json={"name": "Private"})
    assert made.status_code == 201
    assert client.get(f"/api/v1/lists/{made.json()['id']}", headers=other_headers).status_code == 404
    assert client.get("/api/v1/admin/shops", headers=customer_headers).status_code == 403

    pending = client.get("/api/v1/admin/shops?approved=false", headers=admin_headers)
    assert pending.status_code == 200
    shop_id = pending.json()[0]["id"]
    approved = client.patch(
        f"/api/v1/admin/shops/{shop_id}/approval", headers=admin_headers, json={"approved": True},
    )
    assert approved.status_code == 200
    assert approved.json()["is_approved"] is True


def test_shop_search_excludes_unapproved(client):
    response = client.get("/api/v1/shops")
    assert response.status_code == 200
    assert [shop["name"] for shop in response.json()] == ["Test Kirana"]


def test_list_parser_endpoint_normalizes_items_and_keeps_custom_lines(
    client,
    customer_headers,
):
    response = client.post(
        "/api/v1/lists/parse",
        headers=customer_headers,
        json={"text": "do kg atta, ek litre sarso tel, custom spice"},
    )

    assert response.status_code == 200
    assert response.json()["items"] == [
        {
            "name": "atta",
            "normalized_name": "wheat flour",
            "quantity": 2.0,
            "unit": "kg",
            "brand_preference": None,
        },
        {
            "name": "sarso tel",
            "normalized_name": "mustard oil",
            "quantity": 1.0,
            "unit": "litre",
            "brand_preference": None,
        },
        {
            "name": "custom spice",
            "normalized_name": "custom spice",
            "quantity": 1.0,
            "unit": None,
            "brand_preference": None,
        },
    ]


def test_matching_compares_live_stock_and_splits_missing_items(
    client,
    customer_headers,
    product,
):
    with TestSession() as db:
        owner = db.query(Shop).filter(Shop.name == "Test Kirana").one()
        second_shop = Shop(
            owner_id=owner.owner_id,
            name="Oil Shop",
            category=owner.category,
            description="Oil supplies",
            distance_km=0.4,
            rating=4.8,
            is_approved=True,
        )
        db.add(second_shop)
        db.flush()
        db.add(
            Product(
                shop_id=second_shop.id,
                name="Mustard oil",
                brand="Local",
                unit="litre",
                price_paise=9000,
                mrp_paise=10000,
                stock_quantity=3,
                is_available=True,
            )
        )
        db.commit()

    response = client.post(
        "/api/v1/matching/compare",
        headers=customer_headers,
        json={
            "items": [
                {"name": "atta", "quantity": 1000, "unit": "g"},
                {"name": "sarso tel", "quantity": 1, "unit": "litre"},
            ]
        },
    )

    assert response.status_code == 200
    result = response.json()
    assert result["best_shop"]["completeness_percent"] == 50
    assert result["best_shop"]["is_complete"] is False
    assert result["cheapest_split"]["completeness_percent"] == 100
    assert result["cheapest_split"]["subtotal_paise"] == 21500
    assert len(result["cheapest_split"]["shops"]) == 2
    flour_line = next(
        line
        for shop in result["cheapest_split"]["shops"]
        for line in shop["lines"]
        if line["requested_name"] == "atta"
    )
    assert flour_line["product_quantity"] == 1
    assert flour_line["line_total_paise"] == 12500


def test_matching_respects_substitution_choice_and_sells_whole_units(
    client,
    customer_headers,
    product,
):
    with TestSession() as db:
        shop = db.query(Shop).filter(Shop.name == "Test Kirana").one()
        fuzzy_product = db.get(Product, product)
        assert fuzzy_product is not None
        fuzzy_product.price_paise = 1
        fuzzy_product.mrp_paise = 3
        db.add(
            Product(
                shop_id=shop.id,
                name="Wheat flour",
                brand="Exact",
                unit="kg",
                price_paise=3,
                mrp_paise=3,
                stock_quantity=1,
                is_available=True,
            )
        )
        db.commit()

    def compare(allow_substitution):
        return client.post(
            "/api/v1/matching/compare",
            headers=customer_headers,
            json={
                "items": [
                    {
                        "name": "wheat flour",
                        "quantity": 0.5,
                        "unit": "kg",
                        "allow_substitution": allow_substitution,
                    }
                ]
            },
        )

    strict = compare(False)
    flexible = compare(True)

    assert strict.status_code == flexible.status_code == 200
    assert strict.json()["best_shop"]["subtotal_paise"] == 3
    assert flexible.json()["best_shop"]["subtotal_paise"] == 1
    assert flexible.json()["best_shop"]["lines"][0]["product"]["name"] == (
        "Test wheat flour"
    )


def test_list_parser_rejects_more_items_than_matching_can_compare(
    client,
    customer_headers,
):
    response = client.post(
        "/api/v1/lists/parse",
        headers=customer_headers,
        json={"text": ", ".join(["salt"] * 51)},
    )

    assert response.status_code == 422
    assert "50 items" in response.json()["detail"]


def test_list_parser_rejects_item_names_longer_than_matching_accepts(
    client,
    customer_headers,
):
    response = client.post(
        "/api/v1/lists/parse",
        headers=customer_headers,
        json={"text": "x" * 141},
    )

    assert response.status_code == 422
    assert "140 characters" in response.json()["detail"]


def test_offers_use_current_price_and_only_include_available_discounts(client, product):
    with TestSession() as db:
        discounted = db.get(Product, product)
        assert discounted is not None
        discounted.image_url = (
            "https://images.unsplash.com/photo-1586201375761-83865001e31c"
            "?auto=format&fit=crop&w=640&q=80"
        )
        db.add_all([
            Product(
                shop_id=discounted.shop_id,
                name="No discount",
                brand="Test",
                unit="piece",
                price_paise=1000,
                mrp_paise=1000,
                stock_quantity=4,
            ),
            Product(
                shop_id=discounted.shop_id,
                name="Out of stock",
                brand="Test",
                unit="piece",
                price_paise=1000,
                mrp_paise=2000,
                stock_quantity=0,
            ),
            Product(
                shop_id=discounted.shop_id,
                name="Discount without photo",
                brand="Test",
                unit="piece",
                price_paise=1000,
                mrp_paise=2000,
                stock_quantity=4,
            ),
        ])
        db.commit()

    response = client.get("/api/v1/offers")

    assert response.status_code == 200
    offers = response.json()
    assert len(offers) == 1
    assert offers[0]["product"]["name"] == "Test wheat flour"
    assert offers[0]["product"]["image_url"].startswith("https://images.unsplash.com/")
    assert offers[0]["shop_name"] == "Test Kirana"
    assert offers[0]["discount_percent"] == 17


def test_otp_is_one_time_and_wrong_code_is_rejected(client):
    phone = "+919999900099"
    request = client.post("/api/v1/auth/otp/request", json={"phone": phone}).json()
    wrong = client.post("/api/v1/auth/otp/verify", json={
        "challenge_id": request["challenge_id"], "phone": phone, "code": "000000",
    })
    assert wrong.status_code == 400
    right = client.post("/api/v1/auth/otp/verify", json={
        "challenge_id": request["challenge_id"], "phone": phone, "code": "123456",
    })
    assert right.status_code == 200
    reuse = client.post("/api/v1/auth/otp/verify", json={
        "challenge_id": request["challenge_id"], "phone": phone, "code": "123456",
    })
    assert reuse.status_code == 400


def test_production_otp_does_not_claim_delivery_without_provider(client, monkeypatch):
    from app.core.config import settings

    monkeypatch.setattr(settings, "app_env", "production")
    response = client.post("/api/v1/auth/otp/request", json={"phone": "+919999900077"})
    assert response.status_code == 503
    assert "not configured" in response.json()["detail"]


def test_saved_list_detail_is_private(client, customer_headers, other_headers):
    created = client.post("/api/v1/lists", headers=customer_headers, json={"name": "Mine"})
    list_id = created.json()["id"]
    assert client.get(f"/api/v1/lists/{list_id}", headers=other_headers).status_code == 404
    assert client.get(f"/api/v1/lists/{list_id}", headers=customer_headers).status_code == 200
