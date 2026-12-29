from datetime import timedelta

import pytest
from conftest import TestSession, auth_headers

from app.core.clock import now_utc
from app.models import (
    BrandRating, MarketplaceOrder, OrderItem, OrderStatus, Product, Role, Shop, ShopCategory, User,
)
from app.services.brands import BrandStats, brand_stats, full_name

API = "/api/v1"


def _user(db, number, role=Role.customer):
    user = User(phone=f"+9197000{number:05d}", full_name=f"User {number}", role=role)
    db.add(user)
    db.flush()
    return user


def _shop(db, number, distance=0.5):
    shop = Shop(
        owner_id=_user(db, 900 + number, Role.shopkeeper).id, name=f"Shop {number}",
        category=ShopCategory.kirana, distance_km=distance, opening_time="00:00",
        closing_time="23:59", is_approved=True,
    )
    db.add(shop)
    db.flush()
    return shop


def _add(db, shop, name, brand, price):
    row = Product(
        shop_id=shop.id, name=name, brand=brand, unit="packet", price_paise=price,
        mrp_paise=price, stock_quantity=20,
    )
    db.add(row)
    db.flush()
    return row


def _deliver(db, customer, product, *, status=OrderStatus.delivered, days=1):
    order = MarketplaceOrder(
        customer_id=customer.id, shop_id=product.shop_id, status=status,
        created_at=now_utc() - timedelta(days=days),
    )
    order.items = [OrderItem(
        product_id=product.id, shop_id=product.shop_id, product_name=product.name,
        brand=product.brand, quantity=1, unit="packet", unit_price_paise=product.price_paise,
    )]
    db.add(order)
    db.flush()


def _rate(db, customer, name, brand, stars):
    db.add(BrandRating(customer_id=customer.id, item_name=name, brand=brand, rating=stars))


def _compare(client, headers, *items):
    response = client.post(f"{API}/matching/compare", headers=headers, json={"items": list(items)})
    assert response.status_code == 200
    return response.json()


TEA = {"name": "tea", "quantity": 1, "unit": "packet"}


@pytest.fixture
def tea(client):
    """One shop with three brands. Gold is liked most but not the cheapest."""
    with TestSession() as db:
        shop = _shop(db, 1)
        cheap = _add(db, shop, "Tea", "Cheap", 9000)
        gold = _add(db, shop, "Tea", "Gold", 11000)
        royal = _add(db, shop, "Tea", "Royal", 40000)
        people = [_user(db, number) for number in range(6)]
        for person in people:
            _rate(db, person, "tea", "gold", 5)
            _rate(db, person, "tea", "royal", 5)
            _rate(db, person, "tea", "cheap", 3)
            _deliver(db, person, gold)
            _deliver(db, person, royal)
        _deliver(db, people[0], cheap)
        _deliver(db, people[0], gold)
        db.commit()


def test_best_brand_is_picked_and_explained(client, customer_headers, tea):
    result = _compare(client, customer_headers, TEA)
    line = result["best_shop"]["lines"][0]
    # Royal is as good as Gold, but costs far more than usual.
    assert line["product"]["brand"] == "Gold"
    assert line["brand_pick"] == "best"
    assert (line["brand_rating"], line["brand_rating_count"]) == (5.0, 6)
    # Six people, although one of them bought it twice.
    assert line["brand_buyers"] == 6
    assert result["best_brand_split"]["shops"][0]["lines"][0]["product"]["brand"] == "Gold"
    # The lowest price stays available, and says it is another brand.
    cheap = result["cheapest_split"]["shops"][0]["lines"][0]
    assert cheap["product"]["brand"] == "Cheap"
    assert (cheap["brand_pick"], cheap["wanted_brand"]) == ("other", "Gold")


def test_the_customers_own_brand_wins(client, customer_headers, tea):
    line = _compare(
        client, customer_headers, {**TEA, "brand_preference": "royal"}
    )["best_shop"]["lines"][0]
    assert line["product"]["brand"] == "Royal"
    assert line["brand_pick"] == "yours"


def test_a_shop_without_the_best_brand_does_not_win_by_being_cheap(client, customer_headers, tea):
    with TestSession() as db:
        _add(db, _shop(db, 2, 0.1), "Tea", "Cheap", 6000)
        db.commit()
    result = _compare(client, customer_headers, TEA)
    assert result["best_shop"]["shop"]["name"] == "Shop 1"
    other = result["comparisons"][1]["lines"][0]
    assert (other["brand_pick"], other["wanted_brand"]) == ("other", "Gold")
    assert result["cheapest_split"]["subtotal_paise"] == 6000


def test_without_ratings_or_purchases_the_lowest_price_wins(client, customer_headers):
    with TestSession() as db:
        shop = _shop(db, 1)
        _add(db, shop, "Tea", "Gold", 11000)
        _add(db, shop, "Tea", "Cheap", 9000)
        db.commit()
    line = _compare(client, customer_headers, TEA)["best_shop"]["lines"][0]
    assert line["product"]["brand"] == "Cheap"
    assert line["brand_pick"] is None


def test_only_recent_delivered_orders_count(client):
    with TestSession() as db:
        shop = _shop(db, 1)
        tea, salt = _add(db, shop, "Tea", "Gold", 100), _add(db, shop, "Salt", "Gold", 100)
        first, second, third = (_user(db, number) for number in range(3))
        _deliver(db, first, tea)
        _deliver(db, second, tea, status=OrderStatus.cancelled)
        _deliver(db, third, tea, days=120)
        _deliver(db, second, salt)
        db.commit()
        assert brand_stats(db, ["TEA"]) == {("tea", "gold"): BrandStats(buyers=1)}


def test_scores_need_more_than_one_happy_customer():
    one = BrandStats(rating_total=5, rating_count=1, buyers=1)
    many = BrandStats(rating_total=92, rating_count=20, buyers=20)
    assert many.score(20) > one.score(20)
    assert many.rating == 4.6
    assert BrandStats().rating is None
    assert full_name("Local", "Tomato") == "Tomato"
    assert full_name("Tata", "Salt") == "Tata Salt"


def test_customer_rates_a_delivered_brand_once(client, customer_headers, other_headers, admin_headers):
    with TestSession() as db:
        customer = db.query(User).filter(User.phone == "+919999900001").one()
        shop = _shop(db, 1)
        tea, tomato = _add(db, shop, "Tea", "Gold", 100), _add(db, shop, "Tomato", "Local", 100)
        waiting = _add(db, shop, "Salt", "Gold", 100)
        _deliver(db, customer, tea)
        _deliver(db, customer, tomato)
        _deliver(db, customer, waiting, status=OrderStatus.packing)
        db.commit()
        tea_id, tomato_id, waiting_id = tea.id, tomato.id, waiting.id

    def rate(product_id, stars, headers=customer_headers):
        return client.put(
            f"{API}/products/{product_id}/rating", headers=headers, json={"rating": stars}
        ).status_code

    assert rate(tea_id, 2) == rate(tea_id, 5) == 200
    assert rate(tea_id, 6) == 422
    assert rate(tomato_id, 5) == 422
    assert rate(waiting_id, 5) == 403
    assert rate(tea_id, 1, other_headers) == 403
    assert rate(tea_id, 1, admin_headers) == 403
    assert rate(99999, 5) == 404
    with TestSession() as db:
        assert [row.rating for row in db.query(BrandRating)] == [5]


def test_the_shop_sees_the_brand_to_pack(client, customer_headers, tea):
    line = _compare(client, customer_headers, TEA)["best_shop"]["lines"][0]
    client.post(f"{API}/cart/items/batch", headers=customer_headers, json={
        "items": [{"product_id": line["product"]["id"], "quantity": 1}],
    })
    address = client.post(f"{API}/addresses", headers=customer_headers, json={
        "label": "Home", "line": "A-1, Block A", "area": "Delta 1, Greater Noida",
    }).json()
    order = client.post(f"{API}/checkouts", headers=customer_headers, json={
        "address_id": address["id"], "delivery_slot": "asap", "payment_method": "cod",
    })
    assert order.status_code == 201, order.text
    assert order.json()["orders"][0]["items"][0]["brand"] == "Gold"
    owner = auth_headers(client, "+919700000901")
    rows = client.get(f"{API}/shop/orders", headers=owner).json()
    waiting = [row for row in rows if row["status"] == "pending"]
    assert waiting[0]["items"][0]["brand"] == "Gold"
