import math
import re
from collections.abc import Callable
from dataclasses import dataclass, replace
from datetime import datetime, timedelta, timezone
from itertools import combinations

from sqlalchemy.orm import Session, selectinload

from app.models import Product, Shop
from app.schemas import (
    MatchItemInput,
    MatchLineRead,
    MatchResponse,
    ProductRead,
    ShopMatchRead,
    ShopRead,
    SplitMatchRead,
    SplitShopRead,
)
from app.core.clock import as_utc
from app.services.brands import NOT_BRANDS, BrandKey, BrandStats, brand_key, brand_stats
from app.services.checkout import (
    CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE,
    SHOP_DELIVERY_CONTRIBUTION_PER_SHOP_PAISE,
)
from app.services.deals import (
    EXTRA_SHOP_PAISE, MINUTE_PAISE, RATING_POINT_PAISE, average_rating, trip_minutes,
)
from app.services.geo import Place, estimate_leg
from app.services.item_types import same_kind
from app.services.list_parser import normalize_item_name
from app.services.pricing import unit_price_paise
from app.services.tracking import HANDOVER_MINUTES, PickupStop, plan_pickups

_MAX_SPLIT_CANDIDATES = 40
# A brand this much dearer than the usual one is never picked for the customer.
_MAX_BRAND_PRICE = 1.5
# Having the wanted brand is worth about one extra shop.
_OTHER_BRAND_PAISE = 4000


_UNIT_MEASURES = {
    "kg": ("mass", 1000.0),
    "kilogram": ("mass", 1000.0),
    "kilograms": ("mass", 1000.0),
    "g": ("mass", 1.0),
    "gram": ("mass", 1.0),
    "grams": ("mass", 1.0),
    "litre": ("volume", 1000.0),
    "litres": ("volume", 1000.0),
    "liter": ("volume", 1000.0),
    "liters": ("volume", 1000.0),
    "ml": ("volume", 1.0),
    "millilitre": ("volume", 1.0),
    "milliliter": ("volume", 1.0),
    "piece": ("count", 1.0),
    "pieces": ("count", 1.0),
    "pc": ("count", 1.0),
    "pcs": ("count", 1.0),
    "dozen": ("count", 12.0),
    "dozens": ("count", 12.0),
    "packet": ("packet", 1.0),
    "packets": ("packet", 1.0),
}


@dataclass(frozen=True)
class _ProductChoice:
    product: Product
    requested_product_quantity: int
    line_total_paise: int
    name_score: int
    brand_score: int
    # Set once every shop's brands of the item are known.
    pick: str | None = None
    wanted_brand: str | None = None
    stats: BrandStats = BrandStats()
    score: float = 0.0
    gap_paise: int = 0

    @property
    def key(self) -> BrandKey:
        return brand_key(self.product.name, self.product.brand)


def _measure(unit: str) -> tuple[str, float]:
    normalized = unit.strip().lower()
    return _UNIT_MEASURES.get(normalized, (normalized, 1.0))


def _pack_measure(pack_size: str) -> tuple[str, float] | None:
    """What "400 g" holds. None for sizes such as "25 bags"."""
    match = re.fullmatch(r"(\d+(?:\.\d+)?)\s*([a-z]+)", pack_size.strip().lower())
    if match is None or match[2] not in _UNIT_MEASURES:
        return None
    dimension, factor = _UNIT_MEASURES[match[2]]
    size = float(match[1]) * factor
    return (dimension, size) if size > 0 else None


def _whole_units(quantity: float) -> int:
    """Shops sell whole units, so half a kilo of a 1 kg item means one unit."""
    return max(1, math.ceil(quantity - 1e-9))


def _quantity_for_product(item: MatchItemInput, product: Product) -> int | None:
    if item.unit is None:
        return _whole_units(item.quantity)
    requested_dimension, requested_factor = _measure(item.unit)
    product_dimension, product_factor = _measure(product.unit)
    if requested_dimension != product_dimension:
        # A 200 g packet can fill a request in kg or g.
        pack = _pack_measure(product.pack_size)
        if pack is not None and pack[0] == requested_dimension:
            product_dimension, product_factor = pack
    if requested_dimension != product_dimension:
        # "5 packets of salt" can be five of the shop's 1 kg units, but a weight
        # cannot be turned into packets of unknown size.
        if item.allow_substitution and requested_dimension in {"packet", "count"}:
            return _whole_units(item.quantity * requested_factor)
        return None
    return _whole_units(item.quantity * requested_factor / product_factor)


def name_score(
    requested_name: str,
    product_name: str,
    allow_substitution: bool,
) -> int:
    requested = normalize_item_name(requested_name)
    product = normalize_item_name(product_name)
    if requested == product:
        return 3
    if not allow_substitution or not same_kind(requested, product):
        return 0
    requested_words = set(requested.split())
    product_words = set(product.split())
    if requested_words and requested_words.issubset(product_words):
        return 2
    return 0


def _choice_for(
    item: MatchItemInput,
    product: Product,
) -> _ProductChoice | None:
    score = name_score(item.search_name or item.name, product.name, item.allow_substitution)
    if not score:
        return None
    quantity = _quantity_for_product(item, product)
    if quantity is None or quantity > product.stock_quantity:
        return None
    brand_score = int(
        item.brand_preference is not None
        and item.brand_preference.strip().casefold() in product.brand.casefold()
    )
    line_total_paise = quantity * unit_price_paise(product, quantity)
    return _ProductChoice(
        product=product,
        requested_product_quantity=quantity,
        line_total_paise=line_total_paise,
        name_score=score,
        brand_score=brand_score,
    )


def _choice_key(choice: _ProductChoice) -> tuple[int, int, int, int]:
    return (
        -choice.brand_score,
        choice.line_total_paise,
        -choice.name_score,
        choice.product.id,
    )


def _brand_choice_key(choice: _ProductChoice) -> tuple:
    """The wanted brand, then the best liked of the others, then the price."""
    return (choice.pick == "other", -choice.score, *_choice_key(choice))


_ChoiceKey = Callable[[_ProductChoice], tuple]


def _judge_brands(
    choices: list[_ProductChoice], stats: dict[BrandKey, BrandStats],
) -> list[_ProductChoice]:
    """Find the brand to buy for one item and mark every shop's choice against it."""
    cheapest: dict[BrandKey, int] = {}
    for choice in choices:
        paise = cheapest.get(choice.key, choice.line_total_paise)
        cheapest[choice.key] = min(paise, choice.line_total_paise)
    choices = [replace(row, stats=stats.get(row.key, BrandStats())) for row in choices]
    wanted = {row.key for row in choices if row.brand_score}
    pick = "yours"
    scores: dict[BrandKey, float] = {}
    if len(cheapest) > 1:
        # The middle price, because the cheapest one may be a tiny pack.
        usual_paise = sorted(cheapest.values())[(len(cheapest) - 1) // 2]
        fair = {
            key for key, paise in cheapest.items()
            if key[1] not in NOT_BRANDS and paise <= usual_paise * _MAX_BRAND_PRICE
        }
        known = {key: stats.get(key, BrandStats()) for key in fair}
        if any(row.is_known for row in known.values()):
            most_buyers = max(row.buyers for row in known.values())
            scores = {key: row.score(most_buyers) for key, row in known.items()}
            if not wanted:
                pick = "best"
                wanted = {min(scores, key=lambda key: (-scores[key], cheapest[key], key))}
    if not wanted:
        return choices
    wanted_paise = min(cheapest[key] for key in wanted)
    wanted_brand = min(row.product.brand for row in choices if row.key in wanted)
    return [
        replace(
            row, pick=pick if row.key in wanted else "other", wanted_brand=wanted_brand,
            score=scores.get(row.key, 0.0),
            # A cheaper brand must not look like a saving.
            gap_paise=0 if row.key in wanted
            else max(0, wanted_paise - row.line_total_paise) + _OTHER_BRAND_PAISE,
        )
        for row in choices
    ]


def _line_read(
    item: MatchItemInput,
    choice: _ProductChoice | None,
) -> MatchLineRead:
    if choice is None:
        return MatchLineRead(
            requested_name=item.name,
            requested_quantity=item.quantity,
            requested_unit=item.unit,
            product=None,
            product_quantity=None,
            line_total_paise=None,
        )
    return MatchLineRead(
        requested_name=item.name,
        requested_quantity=item.quantity,
        requested_unit=item.unit,
        product=ProductRead.model_validate(choice.product),
        product_quantity=choice.requested_product_quantity,
        line_total_paise=choice.line_total_paise,
        brand_pick=choice.pick,
        wanted_brand=choice.wanted_brand,
        brand_rating=choice.stats.rating,
        brand_rating_count=choice.stats.rating_count,
        brand_buyers=choice.stats.buyers,
        brand_gap_paise=choice.gap_paise,
    )


def _shop_match(
    shop: Shop,
    items: list[MatchItemInput],
    choices_by_item: list[dict[int, _ProductChoice]],
) -> ShopMatchRead:
    lines: list[MatchLineRead] = []
    missing: list[str] = []
    subtotal = 0
    matched = 0
    for item, choices in zip(items, choices_by_item):
        choice = choices.get(shop.id)
        lines.append(_line_read(item, choice))
        if choice is None:
            missing.append(item.name)
        else:
            matched += 1
            subtotal += choice.line_total_paise
    return ShopMatchRead(
        shop=ShopRead.model_validate(shop),
        matched_items=matched,
        item_count=len(items),
        completeness_percent=round(matched * 100 / len(items)),
        subtotal_paise=subtotal,
        missing_items=missing,
        lines=lines,
        is_complete=matched == len(items),
        delivery_fee_paise=CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE,
        shop_contribution_paise=SHOP_DELIVERY_CONTRIBUTION_PER_SHOP_PAISE,
        total_paise=subtotal + CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE,
        eta_minutes=(
            shop.prep_minutes + HANDOVER_MINUTES + estimate_leg(_place(shop), Place()).minutes
        ),
    )


def _place(shop: Shop) -> Place:
    # The customer's address is chosen later, so use each shop's listed distance.
    return Place(home_km=shop.distance_km)


def _split_eta_minutes(shops: list[Shop]) -> int:
    now = datetime(2000, 1, 1, tzinfo=timezone.utc)
    plan = plan_pickups(
        [
            PickupStop(shop.id, now + timedelta(minutes=shop.prep_minutes), _place(shop))
            for shop in shops
        ],
        Place(), now, leg_for=estimate_leg,
    )
    return math.ceil((plan.delivered_at - now).total_seconds() / 60)


def _split_candidates(
    shops: list[Shop], choices_by_item: list[dict[int, _ProductChoice]], choice_key: _ChoiceKey,
) -> list[Shop]:
    """Keep three-shop search quick by dropping shops that are not cheap or complete."""
    if len(shops) <= _MAX_SPLIT_CANDIDATES:
        return shops
    coverage = {shop.id: sum(shop.id in row for row in choices_by_item) for shop in shops}
    ranked = [sorted(row.values(), key=choice_key) for row in choices_by_item]
    kept = {shop.id for shop in sorted(shops, key=lambda row: (-coverage[row.id], row.id))[:10]}
    for position in range(max(map(len, ranked))):
        for row in ranked:
            if position < len(row) and len(kept) < _MAX_SPLIT_CANDIDATES:
                kept.add(row[position].product.shop_id)
    return [shop for shop in shops if shop.id in kept]


# For each item: shop id -> (how good its choice is, what it costs in the ranking).
_RankedItem = dict[int, tuple[int, int]]


def _rank_choices(
    choices_by_item: list[dict[int, _ProductChoice]], choice_key: _ChoiceKey,
) -> list[_RankedItem]:
    """Compare the products once, because thousands of shop groups are tried."""
    counts_brands = choice_key is _brand_choice_key
    return [
        {
            choice.product.shop_id: (
                position, choice.line_total_paise + (choice.gap_paise if counts_brands else 0),
            )
            for position, choice in enumerate(sorted(choices.values(), key=choice_key))
        }
        for choices in choices_by_item
    ]


def _split_key(
    shops: tuple[Shop, ...], ranked_items: list[_RankedItem], counts_all: bool,
    best: tuple | None,
) -> tuple[int, int, int, float]:
    """How good this group is. `counts_all` adds the wait, the stops and the ratings,
    with the same numbers as the cart, instead of comparing only the price."""
    ids = [shop.id for shop in shops]
    matched = subtotal = 0
    used = set()
    for ranks in ranked_items:
        choice = None
        for shop_id in ids:
            rank = ranks.get(shop_id)
            if rank is not None and (choice is None or rank < choice):
                choice, chosen_id = rank, shop_id
        if choice is not None:
            matched += 1
            subtotal += choice[1]
            used.add(chosen_id)
    buys_at = [shop for shop in shops if shop.id in used]
    cost = subtotal + len(used) * CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE
    if counts_all:
        cost += EXTRA_SHOP_PAISE * max(0, len(used) - 1)
        cost += round(RATING_POINT_PAISE * (5 - average_rating(buys_at)))
        # The trip is slow to work out, so skip it for a group that has lost already.
        if best is None or (-matched, cost) <= best[:2]:
            cost += MINUTE_PAISE * trip_minutes(buys_at)
    return -matched, cost, len(used), sum(shop.distance_km for shop in buys_at)


def _split_match(
    shops: tuple[Shop, ...],
    items: list[MatchItemInput],
    choices_by_item: list[dict[int, _ProductChoice]],
    best_single: ShopMatchRead | None,
    choice_key: _ChoiceKey,
) -> SplitMatchRead:
    assignments: dict[int, dict[int, _ProductChoice]] = {
        shop.id: {} for shop in shops
    }
    missing: list[str] = []
    subtotal = 0
    matched = 0
    for index, (item, choices) in enumerate(zip(items, choices_by_item)):
        available = [choices[shop.id] for shop in shops if shop.id in choices]
        if not available:
            missing.append(item.name)
            continue
        choice = min(available, key=choice_key)
        assignments[choice.product.shop_id][index] = choice
        subtotal += choice.line_total_paise
        matched += 1

    split_shops: list[SplitShopRead] = []
    for shop in shops:
        shop_lines: list[MatchLineRead] = []
        shop_subtotal = 0
        for index, item in enumerate(items):
            choice = assignments[shop.id].get(index)
            if choice is not None:
                shop_lines.append(_line_read(item, choice))
                shop_subtotal += choice.line_total_paise
        if shop_lines:
            split_shops.append(
                SplitShopRead(
                    shop=ShopRead.model_validate(shop),
                    subtotal_paise=shop_subtotal,
                    lines=shop_lines,
                )
            )

    complete = matched == len(items)
    used = [shop for shop in shops if assignments[shop.id]]
    delivery_fee = CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE * len(used)
    total = subtotal + delivery_fee
    eta = _split_eta_minutes(used)
    return SplitMatchRead(
        shops=split_shops,
        matched_items=matched,
        item_count=len(items),
        completeness_percent=round(matched * 100 / len(items)),
        subtotal_paise=subtotal,
        missing_items=missing,
        saved_paise_vs_best_single=(
            max(0, best_single.total_paise - total) if complete and best_single else None
        ),
        delivery_fee_paise=delivery_fee,
        shop_contribution_paise=SHOP_DELIVERY_CONTRIBUTION_PER_SHOP_PAISE * len(used),
        total_paise=total,
        eta_minutes=eta,
        extra_pickup_minutes=max(0, eta - best_single.eta_minutes) if best_single else 0,
    )


def _freshness(shop_id: int, choices_by_item: list[dict[int, _ProductChoice]]) -> float:
    """When the shop last updated the stock of a matched item."""
    updates = [
        as_utc(row[shop_id].product.stock_updated_at).timestamp()
        for row in choices_by_item
        if shop_id in row and row[shop_id].product.stock_updated_at is not None
    ]
    return max(updates, default=0.0)


def _best_split(
    shops: list[Shop], items: list[MatchItemInput],
    choices_by_item: list[dict[int, _ProductChoice]], best_single: ShopMatchRead | None,
    choice_key: _ChoiceKey,
) -> SplitMatchRead | None:
    """The best one to three shops when `choice_key` decides between their products."""
    candidates = _split_candidates(shops, choices_by_item, choice_key)
    groups = [
        group
        for count in range(1, min(3, len(candidates)) + 1)
        for group in combinations(candidates, count)
    ]
    if not groups:
        return None
    ranked_items = _rank_choices(choices_by_item, choice_key)
    counts_all = choice_key is _brand_choice_key
    best_group, best_key = groups[0], None
    for group in groups:
        key = _split_key(group, ranked_items, counts_all, best_key)
        if best_key is None or key < best_key:
            best_group, best_key = group, key
    return _split_match(best_group, items, choices_by_item, best_single, choice_key)


def _by_shop(
    choices: list[_ProductChoice], choice_key: _ChoiceKey,
) -> dict[int, _ProductChoice]:
    best: dict[int, _ProductChoice] = {}
    for choice in choices:
        current = best.get(choice.product.shop_id)
        if current is None or choice_key(choice) < choice_key(current):
            best[choice.product.shop_id] = choice
    return best


def compare_shops(db: Session, items: list[MatchItemInput]) -> MatchResponse:
    products = (
        db.query(Product)
        .join(Shop)
        .options(selectinload(Product.shop))
        .filter(
            Shop.is_approved.is_(True),
            Product.is_available.is_(True),
            Product.stock_quantity > 0,
        )
        .all()
    )
    shops_by_id: dict[int, Shop] = {}
    found: list[list[_ProductChoice]] = [[] for _ in items]
    for product in products:
        shop = product.shop
        if shop is None:
            continue
        shops_by_id[shop.id] = shop
        for index, item in enumerate(items):
            candidate = _choice_for(item, product)
            if candidate is not None:
                found[index].append(candidate)
    stats = brand_stats(db, {choice.product.name for row in found for choice in row})
    found = [_judge_brands(row, stats) for row in found]
    choices_by_item = [_by_shop(row, _brand_choice_key) for row in found]

    single_matches = [
        _shop_match(shop, items, choices_by_item)
        for shop in shops_by_id.values()
        if any(shop.id in choices for choices in choices_by_item)
    ]
    single_matches.sort(
        key=lambda result: (
            -result.matched_items,
            result.total_paise + sum(line.brand_gap_paise for line in result.lines),
            result.shop.distance_km,
            -result.shop.rating,
            -_freshness(result.shop.id, choices_by_item),
            result.shop.id,
        )
    )
    best_single = next((match for match in single_matches if match.is_complete), None)

    shops_with_matches = [
        shops_by_id[shop_id]
        for shop_id in sorted(
            {
                shop_id
                for choices in choices_by_item
                for shop_id in choices
            }
        )
    ]
    cheapest_split = _best_split(
        shops_with_matches, items, [_by_shop(row, _choice_key) for row in found], best_single,
        _choice_key,
    )
    best_brand_split = _best_split(
        shops_with_matches, items, choices_by_item, best_single, _brand_choice_key,
    )

    nearest_match = min(
        single_matches,
        key=lambda result: (
            result.eta_minutes,
            -result.matched_items,
            result.subtotal_paise,
            -result.shop.rating,
        ),
        default=None,
    )
    return MatchResponse(
        item_count=len(items),
        best_shop=single_matches[0] if single_matches else None,
        cheapest_split=cheapest_split,
        best_brand_split=best_brand_split,
        fastest_nearby=nearest_match,
        comparisons=single_matches,
        estimate_note=(
            "Totals include delivery. Prices use current stock and times are estimates."
        ),
    )
