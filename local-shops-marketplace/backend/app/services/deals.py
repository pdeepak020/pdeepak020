"""The best ways to buy what is in a cart: one shop or several, cheapest or fastest.

The customer picks products; this works out which nearby shops to buy them from.
It compares the same brand and pack size. Only a one-shop deal may offer another
brand, and it always names the change.

The search is exact: among the shops searched, no group of up to four shops gives a
better deal than the one shown.
"""
import math
from collections.abc import Callable, Iterable
from dataclasses import dataclass
from datetime import datetime, timedelta
from functools import lru_cache
from itertools import combinations
from typing import NamedTuple

from sqlalchemy import func
from sqlalchemy.orm import Session, selectinload

from app.core.clock import now_utc
from app.models import CartItem, Product, Shop
from app.schemas import (
    CartDealRead, CartDealsRead, DealLineRead, DealShopRead, DealSwapRead,
    OtherShopRead,
)
from app.services.catalogue import is_open
from app.services.checkout import CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE
from app.services.geo import Place, estimate_leg
from app.services.pricing import unit_price_paise
from app.services.tracking import HANDOVER_MINUTES, PickupStop, plan_pickups

# What "best" weighs besides the price, in paise.
MINUTE_PAISE = 100
EXTRA_SHOP_PAISE = 1500
RATING_POINT_PAISE = 600
_SWAP_PAISE = 3000
# Smaller gains are not worth asking the customer to change anything.
_MIN_GAIN_PAISE = 500
# Another option is shown only when the difference is worth reading about.
_WORTH_SHOWING_PAISE = 1000
_WORTH_SHOWING_MINUTES = 3
# Nobody wants a small order from many shops, unless no other way has it all.
_MAX_SHOPS_IN_DEAL = 4
_MAX_SHOPS_SEARCHED = 40
_STARTS = 4
_OTHER_SHOPS_SHOWN = 3
# Dearer than any cart, so buying one more item always comes first.
_NOT_SOLD = 10**12


@dataclass(frozen=True)
class _Line:
    product: Product
    quantity: int


@dataclass(frozen=True)
class _Offer:
    product: Product
    paise: int
    is_swap: bool = False


class _Cost(NamedTuple):
    """What a way to buy the cart asks of the customer. Lower is better everywhere."""
    missing: int
    total: int
    shop_count: int
    minutes: int
    rating: float
    swaps: int = 0

    @property
    def best_score(self) -> tuple[int, int]:
        return self.missing, round(
            self.total + MINUTE_PAISE * self.minutes
            + EXTRA_SHOP_PAISE * max(0, self.shop_count - 1)
            + RATING_POINT_PAISE * (5 - self.rating) + _SWAP_PAISE * self.swaps
        )

    @property
    def price_score(self) -> tuple[int, int, int]:
        return self.missing, self.total, self.minutes

    @property
    def speed_score(self) -> tuple[int, int, int]:
        return self.missing, self.minutes, self.total


_Score = Callable[[_Cost], tuple]


def average_rating(shops: Iterable[Shop]) -> float:
    """The average stars. A shop without reviews counts as a usual one."""
    ratings = [shop.rating or 4.0 for shop in shops]
    return sum(ratings) / len(ratings) if ratings else 5.0


@dataclass(frozen=True)
class _Plan:
    """An offer for every line of the cart, or None where it cannot be bought."""
    offers: tuple[_Offer | None, ...]
    shops: tuple[Shop, ...]
    subtotal: int
    minutes: int

    @property
    def missing(self) -> int:
        return sum(offer is None for offer in self.offers)

    @property
    def total(self) -> int:
        return self.subtotal + CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE * len(self.shops)

    @property
    def product_ids(self) -> frozenset[int]:
        return frozenset(offer.product.id for offer in self.offers if offer)

    @property
    def cost(self) -> _Cost:
        return _Cost(
            self.missing, self.total, len(self.shops), self.minutes, average_rating(self.shops),
            sum(offer is not None and offer.is_swap for offer in self.offers),
        )


def _key(product: Product) -> tuple[str, ...]:
    return tuple(
        " ".join(value.casefold().split())
        for value in (product.name, product.brand, product.unit, product.pack_size)
    )


def _cart_lines(items: list[CartItem]) -> list[_Line]:
    """The same pack from two shops counts as one line."""
    lines: dict[tuple[str, ...], _Line] = {}
    for item in items:
        if item.product is None or item.product.shop is None:
            continue
        key = _key(item.product)
        before = lines[key].quantity if key in lines else 0
        lines[key] = _Line(lines[key].product if before else item.product, before + item.quantity)
    return list(lines.values())


@lru_cache(maxsize=16384)
def _trip_minutes(stops: frozenset[tuple[int, int, float]]) -> int:
    """One rider visits every shop. Stops are (shop, packing minutes, km from home)."""
    if not stops:
        return 0
    if len(stops) == 1:
        ((_, prep, km),) = stops
        return prep + HANDOVER_MINUTES + estimate_leg(Place(home_km=km), Place()).minutes
    start = datetime(2000, 1, 1)
    plan = plan_pickups(
        [PickupStop(key, start + timedelta(minutes=prep), Place(home_km=km))
         for key, prep, km in sorted(stops)],
        Place(), start, leg_for=estimate_leg,
    )
    return math.ceil((plan.delivered_at - start).total_seconds() / 60)


def trip_minutes(shops: Iterable[Shop]) -> int:
    """From ordering until one rider brings everything from these shops."""
    return _trip_minutes(frozenset(
        (shop.id, shop.prep_minutes, shop.distance_km) for shop in shops
    ))


def _plan(offers: list[_Offer | None]) -> _Plan:
    shops = {offer.product.shop_id: offer.product.shop for offer in offers if offer}
    return _Plan(
        offers=tuple(offers), shops=tuple(shops.values()),
        subtotal=sum(offer.paise for offer in offers if offer),
        minutes=trip_minutes(shops.values()),
    )


class _Market:
    """What each open shop charges for each line."""

    def __init__(self, db: Session, lines: list[_Line], now: datetime):
        self.lines = lines
        names = {line.product.name.strip().lower() for line in lines}
        products = (
            db.query(Product).join(Shop).options(selectinload(Product.shop))
            .filter(
                Shop.is_approved.is_(True), Product.is_available.is_(True),
                Product.stock_quantity > 0, func.lower(func.trim(Product.name)).in_(names),
            ).order_by(Product.id).all()
        )
        open_shops = {row.shop_id: is_open(row.shop, now) for row in products}
        self.same: list[dict[int, _Offer]] = []
        self.any_brand: list[dict[int, _Offer]] = []
        for line in lines:
            name, brand, unit, pack = _key(line.product)
            same: dict[int, _Offer] = {}
            swaps: dict[int, _Offer] = {}
            for row in products:
                row_name, row_brand, row_unit, row_pack = _key(row)
                if (row_name, row_unit, row_pack) != (name, unit, pack):
                    continue
                if row.stock_quantity < line.quantity:
                    continue
                paise = line.quantity * unit_price_paise(row, line.quantity)
                offers = same if row_brand == brand else swaps
                if row.shop_id not in offers or paise < offers[row.shop_id].paise:
                    offers[row.shop_id] = _Offer(row, paise, is_swap=row_brand != brand)
            # A closed shop is only used for an item that no open shop has.
            if any(open_shops[key] for key in same):
                same = {key: row for key, row in same.items() if open_shops[key]}
            self.same.append(same)
            self.any_brand.append({
                **{key: row for key, row in swaps.items() if open_shops[key]}, **same,
            })
        self.shops: dict[int, Shop] = {
            row.product.shop_id: row.product.shop
            for offers in self.any_brand for row in offers.values()
        }
        self.open_shops = open_shops
        self._plans: dict[frozenset[int], _Plan] = {}

    def plan(self, shop_ids: frozenset[int]) -> _Plan:
        """The cheapest way to buy every line at these shops."""
        if shop_ids not in self._plans:
            offers = []
            for row in self.same:
                options = [row[key] for key in shop_ids if key in row]
                offers.append(min(
                    options, key=lambda offer: (offer.paise, offer.product.shop_id), default=None,
                ))
            self._plans[shop_ids] = _plan(offers)
        return self._plans[shop_ids]

    def one_shop(self) -> _Plan | None:
        """The one shop that has the most of the cart, then the best of those."""
        plans = [_plan([row.get(key) for row in self.any_brand]) for key in self.shops]
        return min(plans, key=lambda plan: (plan.cost.best_score, plan.shops[0].id), default=None)

    def whole_cart_shops(self) -> list[_Plan]:
        """Every shop that sells the whole cart in the same brands, cheapest first."""
        ids = [key for key in self.shops if all(key in row for row in self.same)]
        plans = [self.plan(frozenset({key})) for key in ids if self.open_shops[key]]
        return sorted(plans, key=lambda plan: (plan.total, plan.minutes, plan.shops[0].id))

    def candidates(self, keep: frozenset[int]) -> list[int]:
        """Shops worth searching: the cheapest, fullest and nearest ones."""
        has = {key: sum(key in row for row in self.same) for key in self.shops}
        chosen = dict.fromkeys(key for key in keep if has.get(key))
        by_price = [sorted(row, key=lambda key: (row[key].paise, key)) for row in self.same]
        ranked = [key for group in zip(*(row[:4] + [None] * (4 - len(row[:4])) for row in by_price))
                  for key in group if key is not None]
        ranked += sorted(has, key=lambda key: (-has[key], self.shops[key].distance_km, key))[:12]
        ranked += sorted(has, key=lambda key: (self.shops[key].distance_km, key))
        for key in ranked:
            if len(chosen) >= _MAX_SHOPS_SEARCHED:
                break
            if has[key]:
                chosen[key] = None
        return list(chosen)

    def search(self, score: _Score, start: frozenset[int]) -> _Plan:
        candidates = self.candidates(start)
        best = self._exact(score, candidates, self.plan(start))
        if any(offer is None and row for offer, row in zip(best.offers, self.same)):
            # No four shops have it all, so look for a larger group that does.
            best = min(
                best, self._larger(score, candidates, start), key=lambda plan: score(plan.cost),
            )
        return best

    def _larger(self, score: _Score, candidates: list[int], start: frozenset[int]) -> _Plan:
        """Try every shop and pair, then change the best few by one shop at a time."""
        groups = [frozenset(group) for size in (1, 2) for group in combinations(candidates, size)]
        groups.sort(key=lambda group: (score(self.plan(group).cost), sorted(group)))
        best = None
        for group in [*groups[:_STARTS], start]:
            plan = self.plan(group)
            while True:
                used = frozenset(shop.id for shop in plan.shops)
                others = [key for key in candidates if key not in used]
                can_add = len(used) < _MAX_SHOPS_IN_DEAL or plan.missing
                moves = [used | {key} for key in others] if can_add else []
                moves += [used - {key} for key in used]
                moves += [(used - {old}) | {new} for old in used for new in others]
                better = min(
                    (self.plan(move) for move in moves if move),
                    key=lambda move: score(move.cost), default=plan,
                )
                if score(better.cost) >= score(plan.cost):
                    break
                plan = better
            if best is None or score(plan.cost) < score(best.cost):
                best = plan
        return best

    def _exact(self, score: _Score, candidates: list[int], best: _Plan) -> _Plan:
        """The best group of up to four shops, or `best` when none beats it.

        Branch and bound. A shop saves the most when it is added first, so the top
        savings of the shops left limit what any larger group can reach. Groups that
        cannot win even then are skipped. More shops never make the trip shorter.
        """
        prices = {
            key: [row[key].paise if key in row else _NOT_SOLD for row in self.same]
            for key in candidates
        }
        top_rating = max((average_rating([self.shops[key]]) for key in candidates), default=5.0)
        best_score, best_group = score(best.cost), None

        def visit(group: tuple[int, ...], paid: list[int], minutes: int, left: list[int]) -> None:
            nonlocal best_score, best_group
            gains = []
            for key in left:
                gain = sum(have - price for have, price in zip(paid, prices[key]) if price < have)
                # A shop that adds nothing now adds nothing to a larger group either.
                if gain:
                    gains.append((gain, key))
            gains.sort(key=lambda row: (-row[0], row[1]))
            keys = [key for _, key in gains]
            spent = sum(paid)
            missing = sum(price == _NOT_SOLD for price in paid)
            floor = sum(
                min(have, min(prices[key][line] for key in keys))
                for line, have in enumerate(paid) if have != _NOT_SOLD
            ) if keys else 0

            def can_win(index: int, at_least: int) -> bool:
                """Whether adding this shop, and up to the limit after it, could be better."""
                saved = 0
                for count, (gain, _) in enumerate(
                    gains[index:index + _MAX_SHOPS_IN_DEAL - len(group)], start=1,
                ):
                    saved += gain
                    shop_count = len(group) + count
                    # Rounded up: each new item saves a little less than _NOT_SOLD.
                    fewest = max(0, missing - -(-saved // _NOT_SOLD))
                    subtotal = max(floor, spent - saved - fewest * _NOT_SOLD)
                    limit = _Cost(
                        fewest, subtotal + CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE * shop_count,
                        shop_count, at_least, top_rating,
                    )
                    if score(limit) < best_score:
                        return True
                return False

            for index, key in enumerate(keys):
                if not can_win(index, minutes):
                    break  # The shops after this one save even less.
                bigger = (*group, key)
                shops = [self.shops[row] for row in bigger]
                longer = trip_minutes(shops)
                if not can_win(index, longer):
                    continue
                new_paid = [min(pair) for pair in zip(paid, prices[key])]
                not_sold = new_paid.count(_NOT_SOLD)
                reached = score(_Cost(
                    not_sold,
                    sum(new_paid) - not_sold * _NOT_SOLD
                    + CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE * len(bigger),
                    len(bigger), longer, average_rating(shops),
                ))
                if reached < best_score:
                    best_score, best_group = reached, frozenset(bigger)
                if len(bigger) < _MAX_SHOPS_IN_DEAL:
                    visit(bigger, new_paid, longer, keys[index + 1:])

        visit((), [_NOT_SOLD] * len(self.same), 0, candidates)
        return best if best_group is None else self.plan(best_group)


def _current_plan(lines: list[_Line], items: list[CartItem]) -> _Plan:
    """The cart as it is, priced the way the cart page prices it."""
    by_key: dict[tuple[str, ...], list[CartItem]] = {}
    for item in items:
        if item.product is not None and item.product.shop is not None:
            by_key.setdefault(_key(item.product), []).append(item)
    offers: list[_Offer | None] = []
    shops: dict[int, Shop] = {}
    subtotal = 0
    for line in lines:
        rows = by_key[_key(line.product)]
        for row in rows:
            shops[row.product.shop_id] = row.product.shop
            subtotal += row.quantity * unit_price_paise(row.product, row.quantity)
        can_buy = all(
            row.product.is_available and row.product.shop.is_approved
            and row.product.stock_quantity >= row.quantity for row in rows
        )
        offers.append(_Offer(line.product, 0) if can_buy else None)
    return _Plan(
        offers=tuple(offers), shops=tuple(shops.values()), subtotal=subtotal,
        minutes=trip_minutes(shops.values()),
    )


def cart_deals(db: Session, items: list[CartItem], now: datetime | None = None) -> CartDealsRead:
    now = now or now_utc()
    lines = _cart_lines(items)
    if not lines:
        return CartDealsRead(
            shops_compared=0, current=None, options=[], other_shop_count=0, other_shops=[],
            highest_other_paise=None,
        )
    current = _current_plan(lines, items)
    current_ids = frozenset(item.product_id for item in items if item.product is not None)
    current_shops = frozenset(shop.id for shop in current.shops)
    market = _Market(db, lines, now)

    chosen: list[_Plan] = []
    lowest_total = lowest_minutes = 0
    if any(market.same):
        best = market.search(lambda cost: cost.best_score, current_shops)
        if (
            current.missing == best.missing
            and current.cost.best_score[1] - best.cost.best_score[1] < _MIN_GAIN_PAISE
        ):
            best = current
        cheapest = market.search(lambda cost: cost.price_score, current_shops)
        fastest = market.search(lambda cost: cost.speed_score, current_shops)
        # What the tags promise, also when a tiny difference is not shown.
        lowest_total, lowest_minutes = cheapest.total, fastest.minutes
        chosen.append(best)
        if cheapest.missing == best.missing and best.total - cheapest.total >= _WORTH_SHOWING_PAISE:
            chosen.append(cheapest)
        if fastest.missing == best.missing and best.minutes - fastest.minutes >= _WORTH_SHOWING_MINUTES:
            chosen.append(fastest)
        single = market.one_shop()
        # A shop with less than half of the cart is not a real choice.
        if (
            single is not None and all(len(plan.shops) > 1 for plan in chosen)
            and 2 * single.missing <= len(lines)
        ):
            chosen.append(single)

    unique: dict[frozenset[int], _Plan] = {}
    for plan in chosen:
        unique.setdefault(current_ids if plan is current else plan.product_ids, plan)
    plans = list(unique.values())
    complete = [plan for plan in plans if plan.missing == plans[0].missing]

    def read(plan: _Plan, ids: frozenset[int]) -> CartDealRead:
        tags = []
        if plan in complete:
            if plan is plans[0]:
                tags.append("best")
            if len(plans) > 1 and plan.total <= lowest_total:
                tags.append("cheapest")
            if len(plans) > 1 and plan.minutes <= lowest_minutes:
                tags.append("fastest")
        if len(plan.shops) == 1:
            tags.append("one_shop")
        return _read(plan, lines, current, items, tags, is_current=ids == current_ids,
                     is_lowest_price=plan in complete and plan.total <= lowest_total,
                     open_shops=market.open_shops, now=now)

    # Compared with the deal the app recommends, so that shop is not "another" one.
    best_shops = {shop.id for shop in plans[0].shops} if plans else set()
    others = [plan for plan in market.whole_cart_shops() if {plan.shops[0].id} != best_shops]
    return CartDealsRead(
        shops_compared=len(market.shops),
        current=_read(current, lines, current, items, [], is_current=True,
                      open_shops=market.open_shops, now=now),
        options=[read(plan, ids) for ids, plan in unique.items()],
        other_shop_count=len(others),
        other_shops=[
            OtherShopRead(
                name=plan.shops[0].name, total_paise=plan.total, eta_minutes=plan.minutes,
            )
            for plan in others[:_OTHER_SHOPS_SHOWN]
        ],
        highest_other_paise=others[-1].total if others else None,
    )


def _price_now(line: _Line, product: Product, items: list[CartItem]) -> int | None:
    """What this item costs in the cart now, or None when the deal keeps it as it is."""
    rows = [
        item for item in items
        if item.product is not None and item.product.shop is not None
        and _key(item.product) == _key(line.product)
    ]
    if {row.product_id for row in rows} == {product.id}:
        return None
    return sum(row.quantity * unit_price_paise(row.product, row.quantity) for row in rows)


def _read(
    plan: _Plan, lines: list[_Line], current: _Plan, items: list[CartItem], tags: list[str], *,
    is_current: bool, is_lowest_price: bool = False, open_shops: dict[int, bool], now: datetime,
) -> CartDealRead:
    if plan is current:
        bought = [
            (item.product, item.quantity,
             item.quantity * unit_price_paise(item.product, item.quantity), None)
            for item in items if item.product is not None and item.product.shop is not None
        ]
    else:
        bought = [
            (offer.product, line.quantity, offer.paise,
             None if is_current else _price_now(line, offer.product, items))
            for offer, line in zip(plan.offers, lines) if offer
        ]
    can_compare = current.missing == 0 and plan.missing == 0

    def shop_is_open(shop: Shop) -> bool:
        return open_shops[shop.id] if shop.id in open_shops else is_open(shop, now)

    return CartDealRead(
        tags=tags, is_current=is_current, is_lowest_price=is_lowest_price,
        subtotal_paise=plan.subtotal,
        mrp_paise=sum(quantity * product.mrp_paise for product, quantity, *_ in bought),
        delivery_fee_paise=plan.total - plan.subtotal,
        total_paise=plan.total,
        eta_minutes=plan.minutes,
        saving_paise=current.total - plan.total if can_compare else 0,
        minutes_faster=current.minutes - plan.minutes if can_compare else 0,
        item_count=len(lines),
        missing_items=[
            f"{line.product.brand} {line.product.name}".strip()
            for offer, line in zip(plan.offers, lines) if offer is None
        ],
        swaps=[
            DealSwapRead(
                name=line.product.name, from_brand=line.product.brand,
                to_brand=offer.product.brand,
            )
            for offer, line in zip(plan.offers, lines) if offer and offer.is_swap
        ],
        all_open=all(shop_is_open(shop) for shop in plan.shops),
        shops=[
            DealShopRead(
                id=shop.id, name=shop.name, distance_km=shop.distance_km, rating=shop.rating,
                is_open=shop_is_open(shop), open_until=shop.closing_time,
                item_count=sum(product.shop_id == shop.id for product, *_ in bought),
                subtotal_paise=sum(
                    paise for product, _, paise, _ in bought if product.shop_id == shop.id
                ),
            )
            for shop in plan.shops
        ],
        lines=[
            DealLineRead(
                product_id=product.id, shop_id=product.shop_id, name=product.name,
                brand=product.brand, pack_size=product.pack_size or "", quantity=quantity,
                paise=paise, now_paise=now_paise,
            )
            for product, quantity, paise, now_paise in bought
        ],
    )
