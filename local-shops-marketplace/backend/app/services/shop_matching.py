from dataclasses import dataclass
from decimal import Decimal, ROUND_HALF_UP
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
from app.services.list_parser import normalize_item_name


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
    requested_product_quantity: float
    line_total_paise: int
    name_score: int
    brand_score: int


def _measure(unit: str) -> tuple[str, float]:
    normalized = unit.strip().lower()
    return _UNIT_MEASURES.get(normalized, (normalized, 1.0))


def _quantity_for_product(item: MatchItemInput, product: Product) -> float | None:
    if item.unit is None:
        return item.quantity
    requested_dimension, requested_factor = _measure(item.unit)
    product_dimension, product_factor = _measure(product.unit)
    if requested_dimension != product_dimension:
        return None
    return item.quantity * requested_factor / product_factor


def _name_score(
    requested_name: str,
    product_name: str,
    allow_substitution: bool,
) -> int:
    requested = normalize_item_name(requested_name)
    product = normalize_item_name(product_name)
    if requested == product:
        return 3
    if not allow_substitution:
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
    name_score = _name_score(item.name, product.name, item.allow_substitution)
    if not name_score:
        return None
    quantity = _quantity_for_product(item, product)
    if quantity is None or quantity > product.stock_quantity:
        return None
    brand_score = int(
        item.brand_preference is not None
        and item.brand_preference.strip().casefold() in product.brand.casefold()
    )
    line_total_paise = int(
        (Decimal(str(quantity)) * product.price_paise).quantize(
            Decimal("1"),
            rounding=ROUND_HALF_UP,
        )
    )
    return _ProductChoice(
        product=product,
        requested_product_quantity=quantity,
        line_total_paise=line_total_paise,
        name_score=name_score,
        brand_score=brand_score,
    )


def _choice_key(choice: _ProductChoice) -> tuple[int, int, int, int]:
    return (
        -choice.brand_score,
        choice.line_total_paise,
        -choice.name_score,
        choice.product.id,
    )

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
        product_quantity=round(choice.requested_product_quantity, 4),
        line_total_paise=choice.line_total_paise,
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
    )


def _split_match(
    shops: tuple[Shop, ...],
    items: list[MatchItemInput],
    choices_by_item: list[dict[int, _ProductChoice]],
    best_single_subtotal: int | None,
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
        choice = min(available, key=_choice_key)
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
    return SplitMatchRead(
        shops=split_shops,
        matched_items=matched,
        item_count=len(items),
        completeness_percent=round(matched * 100 / len(items)),
        subtotal_paise=subtotal,
        missing_items=missing,
        saved_paise_vs_best_single=(
            max(0, best_single_subtotal - subtotal)
            if complete and best_single_subtotal is not None
            else None
        ),
    )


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
    choices_by_item: list[dict[int, _ProductChoice]] = [
        {} for _ in items
    ]

    for product in products:
        shop = product.shop
        if shop is None:
            continue
        shops_by_id[shop.id] = shop
        for index, item in enumerate(items):
            candidate = _choice_for(item, product)
            if candidate is None:
                continue
            current = choices_by_item[index].get(shop.id)
            if current is None or _choice_key(candidate) < _choice_key(current):
                choices_by_item[index][shop.id] = candidate

    single_matches = [
        _shop_match(shop, items, choices_by_item)
        for shop in shops_by_id.values()
        if any(shop.id in choices for choices in choices_by_item)
    ]
    single_matches.sort(
        key=lambda result: (
            -result.matched_items,
            result.subtotal_paise,
            result.shop.distance_km,
            -result.shop.rating,
            result.shop.id,
        )
    )
    complete_totals = [
        match.subtotal_paise for match in single_matches if match.is_complete
    ]
    best_single_subtotal = min(complete_totals) if complete_totals else None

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
    split_match = None
    best_split_key: tuple[int, int, int, float] | None = None
    for count in range(1, min(3, len(shops_with_matches)) + 1):
        for shop_group in combinations(shops_with_matches, count):
            candidate = _split_match(
                shop_group,
                items,
                choices_by_item,
                best_single_subtotal,
            )
            distance_total = sum(shop.distance_km for shop in shop_group)
            key = (
                -candidate.matched_items,
                candidate.subtotal_paise,
                len(candidate.shops),
                distance_total,
            )
            if best_split_key is None or key < best_split_key:
                best_split_key = key
                split_match = candidate

    nearest_match = min(
        single_matches,
        key=lambda result: (
            result.shop.distance_km,
            -result.matched_items,
            result.subtotal_paise,
            -result.shop.rating,
        ),
        default=None,
    )
    return MatchResponse(
        item_count=len(items),
        best_shop=single_matches[0] if single_matches else None,
        cheapest_split=split_match,
        fastest_nearby=nearest_match,
        comparisons=single_matches,
        estimate_note=(
            "Prices use current catalog stock. Delivery charges and travel times "
            "are not included."
        ),
    )
