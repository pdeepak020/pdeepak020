import random
from datetime import datetime, timezone
from itertools import combinations, product as combos

import pytest
from conftest import TestSession

from app.models import CartItem, Product, Shop, ShopCategory, User
from app.services.checkout import CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE as FEE
from app.services.deals import _cart_lines, _Market, cart_deals

API = "/api/v1"
NOON = datetime(2026, 1, 5, 6, 30, tzinfo=timezone.utc)  # 12:00 in India


def _shop(db, name, *, km=1.0, prep=10, rating=4.0, opens="00:00", closes="23:59"):
    owner = db.query(User).filter(User.phone == "+919999900003").one()
    shop = Shop(
        owner_id=owner.id, name=name, category=ShopCategory.kirana, is_approved=True,
        distance_km=km, prep_minutes=prep, rating=rating, opening_time=opens, closing_time=closes,
    )
    db.add(shop)
    db.flush()
    return shop


def _sell(db, shop, name, rupees, *, brand="Good", stock=20):
    row = Product(
        shop_id=shop.id, name=name, brand=brand, unit="packet", pack_size="1 kg",
        price_paise=rupees * 100, mrp_paise=rupees * 100 + 100, stock_quantity=stock,
    )
    db.add(row)
    db.flush()
    return row


def _deals(db, *lines, now=NOON):
    items = [CartItem(product_id=row.id, product=row, quantity=quantity) for row, quantity in lines]
    with db.no_autoflush:
        deals = cart_deals(db, items, now)
    db.expunge_all()
    return deals


def _tagged(deals, tag):
    return next(row for row in deals.options if tag in row.tags)


def test_moves_the_cart_to_a_cheaper_shop_with_the_same_brand(client):
    with TestSession() as db:
        dear, cheap = _shop(db, "Dear"), _shop(db, "Cheap")
        rice, dal = _sell(db, dear, "Rice", 200), _sell(db, dear, "Dal", 150)
        _sell(db, cheap, "Rice", 170)
        _sell(db, cheap, "Dal", 140)
        _sell(db, cheap, "Dal", 90, brand="Other")
        deals = _deals(db, (rice, 2), (dal, 1))
    best = deals.options[0]
    assert best.tags[0] == "best" and "one_shop" in best.tags
    assert [shop.name for shop in best.shops] == ["Cheap"]
    assert best.saving_paise == 7000 and not best.is_current and not best.swaps
    assert best.total_paise == 48000 + FEE == best.subtotal_paise + best.delivery_fee_paise
    assert deals.shops_compared == 2
    # The customer sees where the saving comes from; it adds up to the total.
    assert [(row.name, row.quantity, row.now_paise, row.paise) for row in best.lines] == [
        ("Rice", 2, 40000, 34000), ("Dal", 1, 15000, 14000)
    ]
    assert best.is_lowest_price and best.mrp_paise == best.subtotal_paise + 300
    assert [(row.name, row.total_paise) for row in deals.other_shops] == [("Dear", 55000 + FEE)]
    assert deals.highest_other_paise == 55000 + FEE
    assert (best.shops[0].is_open, best.shops[0].open_until) == (True, "23:59")
    assert {row.shop_id for row in best.lines} == {best.shops[0].id}


def test_other_shops_must_be_open_and_sell_the_whole_cart_in_the_same_brands(client):
    with TestSession() as db:
        mine = _shop(db, "Mine")
        rice, dal = _sell(db, mine, "Rice", 200), _sell(db, mine, "Dal", 100)
        for name, rupees in [("D", 260), ("A", 230), ("C", 250), ("B", 240)]:
            shop = _shop(db, name)
            _sell(db, shop, "Rice", rupees)
            _sell(db, shop, "Dal", 100)
        half, brand = _shop(db, "Half"), _shop(db, "Brand")
        closed = _shop(db, "Closed", opens="20:00", closes="23:00")
        _sell(db, half, "Rice", 199)
        for shop, dal_brand in [(brand, "Other"), (closed, "Good")]:
            _sell(db, shop, "Rice", 199)
            _sell(db, shop, "Dal", 99, brand=dal_brand)
        deals = _deals(db, (rice, 1), (dal, 1))
    assert deals.options[0].is_current and deals.options[0].is_lowest_price
    assert [row.now_paise for row in deals.options[0].lines] == [None, None]
    assert deals.other_shop_count == 4 and deals.highest_other_paise == 36000 + FEE
    assert [(row.name, row.total_paise) for row in deals.other_shops] == [
        ("A", 33000 + FEE), ("B", 34000 + FEE), ("C", 35000 + FEE)
    ]


def test_keeps_the_cart_when_the_gain_is_tiny(client):
    with TestSession() as db:
        mine, other = _shop(db, "Mine"), _shop(db, "Other")
        rice = _sell(db, mine, "Rice", 200)
        _sell(db, other, "Rice", 198)
        deals = _deals(db, (rice, 1))
    assert deals.options[0].is_current and "best" in deals.options[0].tags


def test_a_far_cheap_shop_is_offered_but_a_fast_one_can_be_best(client):
    with TestSession() as db:
        near, far = _shop(db, "Near", km=0.5, prep=5), _shop(db, "Far", km=9, prep=40)
        rice = _sell(db, near, "Rice", 200)
        _sell(db, far, "Rice", 190)
        deals = _deals(db, (rice, 1))
    assert deals.options[0].is_current and "fastest" in deals.options[0].tags
    assert not deals.options[0].is_lowest_price
    cheapest = _tagged(deals, "cheapest")
    assert cheapest.shops[0].name == "Far" and cheapest.saving_paise == 1000
    assert cheapest.minutes_faster < 0


def test_closed_shops_are_skipped_unless_nobody_else_has_the_item(client):
    with TestSession() as db:
        mine, closed = _shop(db, "Mine"), _shop(db, "Night", opens="20:00", closes="23:00")
        rice = _sell(db, mine, "Rice", 200)
        _sell(db, closed, "Rice", 100)
        only = _sell(db, closed, "Saffron", 300)
        assert [shop.name for shop in _deals(db, (rice, 1)).options[0].shops] == ["Mine"]
        only = db.get(Product, only.id)
        option = _deals(db, (only, 1)).options[0]
    assert option.shops[0].name == "Night" and option.all_open is False


def test_one_shop_deal_names_brand_changes_and_missing_items(client):
    with TestSession() as db:
        a, b, one = _shop(db, "A"), _shop(db, "B"), _shop(db, "One")
        rice, dal, tea = _sell(db, a, "Rice", 300), _sell(db, b, "Dal", 300), _sell(db, a, "Tea", 90)
        salt = _sell(db, b, "Salt", 25)
        _sell(db, one, "Salt", 28)
        _sell(db, one, "Rice", 340)
        _sell(db, one, "Dal", 340, brand="Other")
        deals = _deals(db, (rice, 1), (dal, 1), (tea, 1), (salt, 1))
    single = _tagged(deals, "one_shop")
    assert single.shops[0].name == "One"
    assert [(row.name, row.from_brand, row.to_brand) for row in single.swaps] == [
        ("Dal", "Good", "Other")
    ]
    assert single.missing_items == ["Good Tea"]
    assert single.saving_paise == 0, "an incomplete cart must not look like a saving"
    assert deals.options[0].missing_items == []


@pytest.mark.parametrize("seed", range(12))
def test_cheapest_and_fastest_match_every_possible_split(client, seed):
    """Small carts, checked against all ways of buying each item."""
    rng = random.Random(seed)
    with TestSession() as db:
        shops = [
            _shop(db, f"S{n}", km=rng.choice((0.5, 1.5, 3)), prep=rng.choice((5, 10, 20)),
                  rating=rng.choice((3.5, 4.0, 4.8))) for n in range(5)
        ]
        names = ["Rice", "Dal", "Tea", "Salt"]
        rows = {
            name: [_sell(db, shop, name, rng.randint(60, 220)) for shop in shops
                   if shop is shops[0] or rng.random() < 0.7] for name in names
        }
        everything = []
        for pick in combos(*rows.values()):
            option = _deals_current(db, pick)
            everything.append((option.total_paise, option.eta_minutes, option))
        deals = _deals(db, *[(db.get(Product, rows[name][0].id), 1) for name in names])
    lowest = min(total for total, _, _ in everything)
    quickest = min(minutes for _, minutes, _ in everything)
    shown = [row for row in deals.options if not row.missing_items]
    # Differences under Rs 10 or 3 minutes are left out on purpose.
    assert lowest <= min(row.total_paise for row in shown) < lowest + 1000
    assert quickest <= min(row.eta_minutes for row in shown) < quickest + 3


@pytest.mark.parametrize("seed", range(6))
def test_no_group_of_up_to_four_shops_beats_the_search(client, seed):
    rng = random.Random(seed)
    with TestSession() as db:
        shops = [
            _shop(db, f"S{n}", km=rng.choice((0.4, 0.8, 1.5, 3)), prep=rng.choice((5, 10, 20, 30)),
                  rating=rng.choice((3.4, 4.0, 4.8))) for n in range(9)
        ]
        first = []
        for n in range(8):
            usual = rng.randint(40, 400)
            rows = [_sell(db, shop, f"Item {n}", round(usual * rng.uniform(0.8, 1.2)))
                    for shop in shops if rng.random() < 0.6]
            first += rows[:1]
        items = [CartItem(product_id=row.id, product=row, quantity=1) for row in first]
        with db.no_autoflush:
            market = _Market(db, _cart_lines(items), NOON)
            groups = [market.plan(frozenset(group)).cost for size in range(1, 5)
                      for group in combinations(market.shops, size)]
            start = frozenset(row.shop_id for row in first[:1])
            for name in ("best_score", "price_score", "speed_score"):
                found = market.search(lambda cost: getattr(cost, name), start).cost
                assert getattr(found, name) == min(getattr(cost, name) for cost in groups), name
        db.expunge_all()


def test_more_than_four_shops_only_when_nothing_smaller_has_it_all(client):
    with TestSession() as db:
        rows = [_sell(db, _shop(db, f"S{n}"), f"Item {n}", 100) for n in range(6)]
        deals = _deals(db, *[(row, 1) for row in rows])
    assert len(deals.options[0].shops) == 6 and not deals.options[0].missing_items


def _deals_current(db, pick):
    items = [CartItem(product_id=row.id, product=row, quantity=1) for row in pick]
    with db.no_autoflush:
        from app.services.deals import _current_plan, _read
        lines = _cart_lines(items)
        plan = _current_plan(lines, items)
        result = _read(plan, lines, plan, items, [], is_current=True,
                       open_shops={shop.id: True for shop in plan.shops}, now=NOON)
    for item in items:
        if item in db:
            db.expunge(item)
    return result


def test_switching_the_cart_and_undoing_it(client, customer_headers, product):
    with TestSession() as db:
        shop = _shop(db, "Cheap")
        cheaper = _sell(db, shop, "Test wheat flour", 100, brand="Test brand")
        cheaper.unit, cheaper.pack_size = "kg", db.get(Product, product).pack_size
        db.commit()
        cheaper_id = cheaper.id
    client.post(f"{API}/cart/items", headers=customer_headers, json={"product_id": product, "quantity": 2})
    best = client.get(f"{API}/cart/deals", headers=customer_headers).json()["options"][0]
    assert [(row["product_id"], row["quantity"]) for row in best["lines"]] == [(cheaper_id, 2)]
    assert best["saving_paise"] == 5000

    changed = client.put(f"{API}/cart/items", headers=customer_headers, json={"items": best["lines"]})
    assert changed.status_code == 200
    after = client.get(f"{API}/cart/deals", headers=customer_headers).json()
    assert after["options"][0]["is_current"] and after["current"]["total_paise"] == best["total_paise"]

    undo = {"items": [{"product_id": product, "quantity": 2}]}
    assert client.put(f"{API}/cart/items", headers=customer_headers, json=undo).status_code == 200
    too_many = {"items": [{"product_id": cheaper_id, "quantity": 21}]}
    refused = client.put(f"{API}/cart/items", headers=customer_headers, json=too_many)
    assert refused.status_code == 409
    current = client.get(f"{API}/cart/deals", headers=customer_headers).json()["current"]
    assert [(row["product_id"], row["quantity"]) for row in current["lines"]] == [(product, 2)]


def test_empty_cart_has_no_deals(client, customer_headers):
    deals = client.get(f"{API}/cart/deals", headers=customer_headers).json()
    assert deals == {
        "shops_compared": 0, "current": None, "options": [], "other_shop_count": 0, "other_shops": [],
        "highest_other_paise": None,
    }


def test_a_list_weighs_time_like_the_cart_does(client, customer_headers):
    with TestSession() as db:
        near, far = _shop(db, "Near", km=0.5, prep=5), _shop(db, "Far", km=9, prep=40)
        _sell(db, near, "Rice", 200)
        _sell(db, far, "Rice", 190)
        db.commit()
    result = client.post(f"{API}/matching/compare", headers=customer_headers, json={
        "items": [{"name": "rice", "quantity": 1, "unit": "packet"}],
    }).json()
    # Rs 10 is not worth an hour of waiting, but the lower price stays on offer.
    assert result["best_brand_split"]["shops"][0]["shop"]["name"] == "Near"
    assert result["cheapest_split"]["shops"][0]["shop"]["name"] == "Far"
