"""Products of every nearby shop, shown as one card per brand and pack size."""
from collections import Counter, defaultdict
from dataclasses import dataclass
from datetime import datetime

from sqlalchemy.orm import Session, selectinload

from app.core.clock import IST, now_utc
from app.models import CartItem, Product, Shop, ShoppingCart
from app.schemas import (
    AisleRead, CatalogueHomeRead, CatalogueItemRead, CatalogueRailRead, HealthierRead,
    HealthRead, ProductDetailRead, ProductRead,
)
from app.services.checkout import CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE
from app.services.geo import Place, estimate_leg
from app.services.health import Health, biggest_gain, is_healthier, rate
from app.services.item_types import AISLES, ItemType, aisle_for, shelf_type
from app.services.list_parser import normalize_item_name
from app.services.tracking import HANDOVER_MINUTES

# Buying from one more shop means one more delivery fee and a longer pickup. So
# the shops in the cart come first, then the one shop that sells the most, and
# any other shop must be clearly cheaper.
_MAIN_SHOP_PAISE = CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE
_OTHER_SHOP_PAISE = CUSTOMER_DELIVERY_FEE_PER_SHOP_PAISE + 1500
_RAIL_LENGTH = 12
_BRANDS_SHOWN = 8
_MAX_ITEMS = 200
# Bought most weeks, so Home shows these first.
_DAILY_KINDS = (
    "milk", "bread", "eggs", "potato", "onion", "tomato", "atta", "curd", "wheat_bread", "rice", "dal", "mustard_oil", "tea",
    "paneer", "sugar", "salt",
)


@dataclass(frozen=True)
class CartState:
    shop_ids: frozenset[int] = frozenset()
    product_ids: frozenset[int] = frozenset()


@dataclass(frozen=True)
class Card:
    """All offers for one brand and pack, with the best one first."""
    product: Product
    offer_count: int
    is_open: bool
    aisle: str
    kind: ItemType | None
    health: Health | None

    @property
    def discount(self) -> float:
        return 1 - self.product.price_paise / self.product.mrp_paise if self.product.mrp_paise else 0


def cart_state(db: Session, user_id: int) -> CartState:
    rows = (
        db.query(CartItem.product_id, Product.shop_id)
        .join(ShoppingCart, CartItem.cart_id == ShoppingCart.id)
        .join(Product, CartItem.product_id == Product.id)
        .filter(ShoppingCart.user_id == user_id)
        .all()
    )
    return CartState(
        frozenset(shop_id for _, shop_id in rows), frozenset(product_id for product_id, _ in rows)
    )


def _minutes(value: str) -> int:
    hour, minute = value.split(":")[:2]
    return int(hour) * 60 + int(minute)


def is_open(shop: Shop, now: datetime) -> bool:
    """Opening hours are Indian time. A shop may close after midnight."""
    local = now.astimezone(IST)
    current = local.hour * 60 + local.minute
    start, end = _minutes(shop.opening_time), _minutes(shop.closing_time)
    return start <= current < end if start <= end else current >= start or current < end


def eta_minutes(shop: Shop) -> int:
    leg = estimate_leg(Place(home_km=shop.distance_km), Place())
    return shop.prep_minutes + HANDOVER_MINUTES + leg.minutes


def _on_sale(db: Session):
    return (
        db.query(Product).join(Shop).options(selectinload(Product.shop))
        .filter(
            Shop.is_approved.is_(True), Product.is_available.is_(True), Product.stock_quantity > 0
        )
    )


def _group_key(product: Product) -> tuple[str, ...]:
    return tuple(
        " ".join(value.casefold().split())
        for value in (product.name, product.brand, product.unit, product.pack_size)
    )


def build_cards(products: list[Product], cart: CartState, now: datetime) -> list[Card]:
    open_shops = {product.shop.id: is_open(product.shop, now) for product in products}

    sizes = Counter(product.shop_id for product in products if open_shops[product.shop_id])
    distances = {product.shop_id: product.shop.distance_km for product in products}
    main_shop = max(sizes, key=lambda key: (sizes[key], -distances[key]), default=None)

    def order(product: Product):
        if product.shop_id in cart.shop_ids:
            extra = 0
        else:
            extra = _MAIN_SHOP_PAISE if product.shop_id == main_shop else _OTHER_SHOP_PAISE
        return (
            # An item already in the cart keeps its shop, so its quantity can be changed.
            product.id not in cart.product_ids,
            not open_shops[product.shop_id],
            product.price_paise + extra,
            product.shop.distance_km,
            product.id,
        )

    groups: dict[tuple[str, ...], list[Product]] = defaultdict(list)
    for product in products:
        groups[_group_key(product)].append(product)
    cards = []
    for offers in groups.values():
        best = min(offers, key=order)
        kind = shelf_type(best.name, best.shop.category)
        cards.append(Card(
            product=best, offer_count=len(offers), is_open=open_shops[best.shop_id],
            aisle=aisle_for(best.name, best.shop.category), kind=kind,
            health=rate(best.nutrition, kind),
        ))
    return cards


def card_read(card: Card) -> CatalogueItemRead:
    shop = card.product.shop
    return CatalogueItemRead(
        product=ProductRead.model_validate(card.product),
        aisle=card.aisle,
        kind=card.kind.key if card.kind else None,
        health=HealthRead(
            level=card.health.level, nutrient=card.health.nutrient, amount=card.health.amount,
            rating=card.health.rating, per="100 ml" if card.kind.is_drink else "100 g",
        ) if card.health else None,
        shop_name=shop.name, distance_km=shop.distance_km, is_open=card.is_open,
        opening_time=shop.opening_time, eta_minutes=eta_minutes(shop),
        shop_count=card.offer_count,
    )


def _shelf_order(cards: list[Card]):
    """Everyday items first, then what comes in the most brands.

    Brands of one item stay together, cheapest first.
    """
    sizes = Counter(card.kind.key for card in cards if card.kind)
    ranked = [*_DAILY_KINDS, *sorted(
        (key for key in sizes if key not in _DAILY_KINDS), key=lambda key: -sizes[key]
    )]
    aisles = list(AISLES)
    return lambda card: (
        aisles.index(card.aisle), ranked.index(card.kind.key) if card.kind else len(ranked),
        card.product.name.casefold(), card.product.price_paise, card.product.id,
    )


def _matches(card: Card, query: str) -> bool:
    product, kind = card.product, card.kind
    text = f"{product.name} {product.brand} {product.pack_size}"
    if kind:
        text += f" {kind.english} {kind.hindi} {' '.join(kind.words)}"
    text = text.casefold()
    return any(
        all(word in text for word in wanted.split())
        for wanted in {query.casefold(), normalize_item_name(query)}
    )


def list_catalogue(
    db: Session, cart: CartState, *, aisle: str | None = None, query: str | None = None,
    shop_id: int | None = None,
) -> list[CatalogueItemRead]:
    rows = _on_sale(db)
    if shop_id is not None:
        rows = rows.filter(Product.shop_id == shop_id)
    cards = build_cards(rows.all(), cart, now_utc())
    if aisle:
        cards = [card for card in cards if card.aisle == aisle]
    if query and query.strip():
        cards = [card for card in cards if _matches(card, query.strip())]
    cards.sort(key=_shelf_order(cards))
    return [card_read(card) for card in cards[:_MAX_ITEMS]]


def _one_per_kind(cards: list[Card]) -> list[Card]:
    """A rail shows variety instead of five brands of one item."""
    seen, picked = set(), []
    for card in cards:
        key = card.kind.key if card.kind else card.product.name.casefold()
        if key not in seen:
            seen.add(key)
            picked.append(card)
    return picked[:_RAIL_LENGTH]


def catalogue_home(db: Session, cart: CartState) -> CatalogueHomeRead:
    now = now_utc()
    products = _on_sale(db).all()
    cards = build_cards(products, cart, now)
    counts: dict[str, int] = defaultdict(int)
    for card in cards:
        counts[card.aisle] += 1
    daily = [
        card for kind in _DAILY_KINDS
        for card in sorted(
            (row for row in cards if row.kind and row.kind.key == kind),
            key=lambda row: (row.product.image_url is None, row.product.price_paise),
        )[:1]
    ]
    deals = _one_per_kind(sorted(
        (card for card in cards if card.discount > 0),
        key=lambda card: (card.product.image_url is None, -round(card.discount, 2), card.product.id),
    ))
    healthy = _one_per_kind(sorted(
        (card for card in cards if card.health and card.health.level == "good"),
        key=lambda card: (card.product.image_url is None, card.health.score, card.product.id),
    ))
    rails = [("daily", daily), ("deals", deals), ("healthy", healthy)]
    open_shops = {row.shop.id: row.shop for row in products if is_open(row.shop, now)}
    return CatalogueHomeRead(
        aisles=[
            AisleRead(key=key, english=english, hindi=hindi, item_count=counts[key])
            for key, (english, hindi) in AISLES.items() if counts[key]
        ],
        rails=[
            CatalogueRailRead(key=key, items=[card_read(card) for card in row])
            for key, row in rails if row
        ],
        fastest_minutes=min(map(eta_minutes, open_shops.values()), default=None),
    )


def _healthier(card: Card, cards: list[Card]) -> HealthierRead | None:
    """The best clearly healthier item: another brand first, then another kind."""
    if card.kind is None or card.health is None or card.health.level == "good":
        return None
    for keys, is_same_kind in (((card.kind.key,), True), (card.kind.swaps, False)):
        options = []
        for other in cards:
            if (
                other is card or other.kind is None or other.health is None
                or other.kind.key not in keys or not is_healthier(other.health, card.health)
                # Another kind is only worth naming when it is really a good choice.
                or (not is_same_kind and other.health.level != "good")
            ):
                continue
            gain = biggest_gain(other.product.nutrition, card.product.nutrition, card.kind)
            if gain:
                options.append((
                    keys.index(other.kind.key), other.health.score, other.product.id, other, gain,
                ))
        if options:
            *_, best, (nutrient, amount, current) = min(options, key=lambda row: row[:3])
            return HealthierRead(
                item=card_read(best), nutrient=nutrient, amount=amount, current_amount=current,
                is_same_kind=is_same_kind,
            )
    return None


def product_detail(db: Session, cart: CartState, product: Product) -> ProductDetailRead:
    products = _on_sale(db).all()
    now = now_utc()
    cards = build_cards(products, cart, now)
    kind = shelf_type(product.name, product.shop.category)
    # Show the shop's own offer that was opened, not another shop's.
    own = Card(
        product=product,
        offer_count=max(1, sum(_group_key(row) == _group_key(product) for row in products)),
        is_open=is_open(product.shop, now), aisle=aisle_for(product.name, product.shop.category),
        kind=kind, health=rate(product.nutrition, kind),
    )
    others = [card for card in cards if _group_key(card.product) != _group_key(product)]
    name = normalize_item_name(product.name)
    if kind:
        similar = [card for card in others if card.kind and card.kind.key == kind.key]
    else:
        similar = [card for card in others if normalize_item_name(card.product.name) == name]
    similar.sort(key=lambda card: (
        normalize_item_name(card.product.name) != name, card.product.price_paise, card.product.id
    ))
    return ProductDetailRead(
        item=card_read(own),
        other_brands=[card_read(card) for card in similar[:_BRANDS_SHOWN]],
        healthier=_healthier(own, others),
    )
