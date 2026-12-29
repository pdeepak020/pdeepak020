from datetime import datetime, timezone
from types import SimpleNamespace

import pytest
from conftest import TestSession, auth_headers

from app.models import Product, Role, Shop, ShopCategory, User
from app.services.catalogue import is_open
from app.services.health import rate
from app.services.item_types import TYPES, aisle_for, item_type_for
from app.services.shop_matching import name_score

API = "/api/v1"
OWNER = "+919999900003"
SUGARY = {"sugar_g": 25.5, "saturated_fat_g": 6.0, "salt_g": 0.7}
MAKHANA = {"sugar_g": 0.0, "saturated_fat_g": 0.3, "salt_g": 0.04, "protein_g": 15.0}


def _shop(db, name, distance, *, opens="00:00", closes="23:59"):
    owner = User(phone=f"+9198{abs(hash(name)) % 10**8:08d}", full_name=name, role=Role.shopkeeper)
    db.add(owner)
    db.flush()
    shop = Shop(
        owner_id=owner.id, name=name, category=ShopCategory.kirana, distance_km=distance,
        opening_time=opens, closing_time=closes, is_approved=True,
    )
    db.add(shop)
    db.flush()
    return shop


def _add(db, shop, name, brand, price, nutrition=None, pack="100 g", mrp=None):
    row = Product(
        shop_id=shop.id, name=name, brand=brand, unit="packet", pack_size=pack,
        price_paise=price, mrp_paise=mrp or price + 100, stock_quantity=20, nutrition=nutrition,
    )
    db.add(row)
    db.flush()
    return row.id


@pytest.fixture
def biscuits(client):
    """Two shops with the same brands; the far one is Rs 2 cheaper."""
    with TestSession() as db:
        near, far = _shop(db, "Near Kirana", 0.4), _shop(db, "Far Kirana", 1.8)
        ids = {
            "near_parle": _add(db, near, "Glucose biscuits", "Parle-G", 1000, SUGARY, mrp=1200),
            "far_parle": _add(db, far, "Glucose biscuits", "Parle-G", 800, SUGARY),
            "near_marie": _add(db, near, "Marie biscuits", "Britannia", 4000, {
                "sugar_g": 12.0, "saturated_fat_g": 2.0, "salt_g": 0.4,
            }),
            "near_makhana": _add(db, near, "Makhana", "Zoff", 13500, MAKHANA),
            "near_soap": _add(db, near, "Bath soap", "Dove", 5500),
            "near_soap_2": _add(db, near, "Bath soap", "Dettol", 4500),
        }
        db.commit()
        return ids


def _get(client, headers, path, **params):
    response = client.get(f"{API}{path}", headers=headers, params=params)
    assert response.status_code == 200, response.text
    return response.json()


def test_each_brand_is_one_card_and_the_cart_decides_its_shop(client, biscuits, customer_headers):
    rows = _get(client, customer_headers, "/catalogue", aisle="biscuits")
    parle = next(row for row in rows if row["product"]["brand"] == "Parle-G")
    assert len(rows) == 2
    # Rs 2 less is not worth a second delivery fee.
    assert (parle["shop_name"], parle["shop_count"]) == ("Near Kirana", 2)
    assert parle["product"]["pack_size"] == "100 g"

    added = client.post(f"{API}/cart/items", headers=customer_headers, json={
        "product_id": biscuits["far_parle"], "quantity": 1,
    })
    assert added.json()["items"][0]["pack_size"] == "100 g"
    rows = _get(client, customer_headers, "/catalogue", aisle="biscuits")
    parle = next(row for row in rows if row["product"]["brand"] == "Parle-G")
    assert parle["product"]["id"] == biscuits["far_parle"]


def test_product_page_compares_brands_and_names_a_healthier_choice(
    client, biscuits, customer_headers,
):
    detail = _get(client, customer_headers, f"/catalogue/{biscuits['near_parle']}")
    assert detail["item"]["health"] == {
        "level": "limit", "nutrient": "saturated_fat_g", "amount": 6.0, "rating": "high",
        "per": "100 g",
    }
    assert [row["product"]["brand"] for row in detail["other_brands"]] == ["Britannia"]
    better = detail["healthier"]
    assert better["item"]["product"]["brand"] == "Britannia"
    assert better["is_same_kind"] is True
    assert (better["nutrient"], better["amount"], better["current_amount"]) == (
        "saturated_fat_g", 2.0, 6.0,
    )

    marie = _get(client, customer_headers, f"/catalogue/{biscuits['near_marie']}")["healthier"]
    assert marie["item"]["product"]["name"] == "Makhana"
    assert marie["is_same_kind"] is False
    makhana = _get(client, customer_headers, f"/catalogue/{biscuits['near_makhana']}")
    assert (makhana["item"]["health"]["level"], makhana["healthier"]) == ("good", None)

    soap = _get(client, customer_headers, f"/catalogue/{biscuits['near_soap']}")
    assert (soap["item"]["health"], soap["healthier"]) == (None, None)
    assert [row["product"]["brand"] for row in soap["other_brands"]] == ["Dettol"]
    assert client.get(f"{API}/catalogue/99999", headers=customer_headers).status_code == 404


def test_home_search_and_shop_shelves(client, biscuits, customer_headers, owner_headers):
    home = _get(client, customer_headers, "/catalogue/home")
    aisles = {row["key"]: row["item_count"] for row in home["aisles"]}
    assert aisles == {"snacks": 1, "biscuits": 2, "home": 2}
    rails = {row["key"]: row["items"] for row in home["rails"]}
    assert [row["product"]["name"] for row in rails["healthy"]] == ["Makhana"]
    assert rails["deals"][0]["product"]["brand"] == "Parle-G"
    assert home["fastest_minutes"] > 0

    def names(**params):
        return {row["product"]["name"] for row in _get(client, customer_headers, "/catalogue", **params)}

    assert names(q="parle") == {"Glucose biscuits"}
    assert names(q="बिस्कुट") == {"Glucose biscuits", "Marie biscuits"}
    assert names(q="tractor") == set()
    with TestSession() as db:
        far = db.query(Shop).filter(Shop.name == "Far Kirana").one().id
    assert names(shop_id=far) == {"Glucose biscuits"}
    assert client.get(f"{API}/catalogue", headers=owner_headers).status_code == 403


@pytest.fixture
def owner_headers(client):
    return auth_headers(client, OWNER)


def test_shop_can_stock_two_brands_and_saves_pack_numbers(client, owner_headers):
    body = {
        "name": "Oats", "brand": "Quaker", "unit": "packet", "pack_size": "1 kg",
        "price_paise": 19900, "mrp_paise": 21000, "stock_quantity": 5,
        "nutrition": {"sugar_g": 1.8, "saturated_fat_g": 1.9, "fibre_g": 10},
    }
    first = client.post(f"{API}/shop/products", headers=owner_headers, json=body)
    assert first.status_code == 201
    assert first.json()["nutrition"]["fibre_g"] == 10
    assert client.post(
        f"{API}/shop/products", headers=owner_headers, json={**body, "brand": "Saffola"},
    ).status_code == 201
    assert client.post(f"{API}/shop/products", headers=owner_headers, json=body).status_code == 409
    assert client.post(f"{API}/shop/products", headers=owner_headers, json={
        **body, "brand": "Bad", "nutrition": {"sugar_g": 140},
    }).status_code == 422

    # An app version that does not know these fields must not wipe them.
    old = {key: value for key, value in body.items() if key not in {"pack_size", "nutrition"}}
    kept = client.put(
        f"{API}/shop/products/{first.json()['id']}", headers=owner_headers, json=old,
    ).json()
    assert (kept["pack_size"], kept["nutrition"]["sugar_g"]) == ("1 kg", 1.8)
    cleared = client.put(
        f"{API}/shop/products/{first.json()['id']}", headers=owner_headers,
        json={**body, "nutrition": None},
    ).json()
    assert cleared["nutrition"] is None


def test_list_weight_uses_the_pack_size(client, customer_headers):
    with TestSession() as db:
        shop = _shop(db, "Paneer Shop", 0.5)
        _add(db, shop, "Paneer", "Amul", 9000, pack="200 g")
        _add(db, shop, "Milk chocolate", "Cadbury", 2000)
        db.commit()
    result = client.post(f"{API}/matching/compare", headers=customer_headers, json={"items": [
        {"name": "paneer", "quantity": 0.5, "unit": "kg"},
        {"name": "milk", "quantity": 1, "unit": "packet"},
    ]}).json()["best_shop"]
    assert result["lines"][0]["product_quantity"] == 3
    assert result["missing_items"] == ["milk"]


def test_list_uses_what_the_reader_understood(client, customer_headers):
    with TestSession() as db:
        _add(db, _shop(db, "Paneer Shop", 0.5), "Paneer", "Amul", 9000, pack="200 g")
        db.commit()
    result = client.post(f"{API}/matching/compare", headers=customer_headers, json={"items": [
        {"name": "wo safed cheese", "search_name": "paneer", "quantity": 1},
        {"name": "wo safed cheese", "quantity": 1},
    ]}).json()["best_shop"]
    assert [line["product"] is not None for line in result["lines"]] == [True, False]
    assert result["lines"][0]["requested_name"] == "wo safed cheese"


@pytest.mark.parametrize("name,key", [
    ("Milk", "milk"), ("Milk bread", "bread"), ("Milk chocolate", "chocolate"),
    ("Chocolate muffin", "cake"), ("Neem cake", "neem_cake"), ("Atta noodles", "noodles"),
    ("Brown rice", "brown_rice"), ("Rice bran oil", "refined_oil"), ("Green tea", "green_tea"),
    ("Cola zero sugar", "zero_cola"), ("Hammer", None), ("Coconut", None),
    ("Eggs", "eggs"), ("Tomato", "tomato"), ("Tomato ketchup", "ketchup"), ("Potato chips", "chips"),
])
def test_item_types(name, key):
    found = item_type_for(name)
    assert (found.key if found else None) == key


def test_item_types_are_consistent():
    for row in TYPES.values():
        assert all(swap in TYPES for swap in row.swaps)
        assert row.parent is None or row.parent in TYPES
    assert aisle_for("Mustard oil", ShopCategory.kirana) == "oil"
    assert aisle_for("Pooja oil", ShopCategory.pooja) == "pooja"
    assert name_score("biscuit", "Glucose biscuits", True) == 2
    assert name_score("दही", "Curd", True) == 3
    assert name_score("rice", "Basmati rice", True) == 2
    assert name_score("milk", "Milk bread", True) == 0


@pytest.mark.parametrize("key,nutrition,expected", [
    ("biscuits", SUGARY, ("limit", "saturated_fat_g")),
    ("oats", {"sugar_g": 1, "saturated_fat_g": 1.7, "salt_g": 0.0, "fibre_g": 10}, ("good", "fibre_g")),
    ("cola", {"sugar_g": 10.6}, ("limit", "sugar_g")),
    ("coconut_water", {"sugar_g": 4.6}, ("good", "sugar_g")),
    ("zero_cola", {"sugar_g": 0.0}, ("okay", "sweetener")),
    ("paneer", {"sugar_g": 0, "saturated_fat_g": 15, "protein_g": 20}, ("okay", "protein_g")),
    ("rice", {"sugar_g": 0, "saturated_fat_g": 0.1, "fibre_g": 1.6}, ("okay", "fibre_g")),
    ("rice", {"sugar_g": 0, "saturated_fat_g": 0.1}, None),
    ("mustard_oil", {"saturated_fat_g": 12}, ("okay", "saturated_fat_g")),
    ("biscuits", {"salt_g": 0.1}, None),
    ("sugar", {"sugar_g": 98}, None),
    ("biscuits", None, None),
])
def test_health_levels(key, nutrition, expected):
    result = rate(nutrition, TYPES[key])
    assert (result and (result.level, result.nutrient)) == expected


def test_opening_hours_use_indian_time_and_may_pass_midnight():
    half_past_nine_pm = datetime(2026, 1, 1, 16, 0, tzinfo=timezone.utc)

    def shop(opens, closes):
        return SimpleNamespace(opening_time=opens, closing_time=closes)

    assert is_open(shop("08:00", "22:00"), half_past_nine_pm)
    assert not is_open(shop("08:00", "21:00"), half_past_nine_pm)
    assert is_open(shop("18:00", "02:00"), half_past_nine_pm)
