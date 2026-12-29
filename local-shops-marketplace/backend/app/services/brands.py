"""Which brand of an item customers like best.

A brand is judged for one item: Tata tea and Tata salt are rated apart. The score
joins the stars customers gave with how many different people bought it.
"""
import math
from collections.abc import Iterable
from dataclasses import dataclass
from datetime import timedelta

from sqlalchemy import func
from sqlalchemy.orm import Session

from app.core.clock import now_utc
from app.models import BrandRating, MarketplaceOrder, OrderItem, OrderStatus

# What shops type when an item has no brand.
NOT_BRANDS = {"", "local", "generic", "organic"}
_PURCHASE_DAYS = 90
# A few ratings say little, so every brand starts with five average ones.
_USUAL_RATING = 3.8
_USUAL_RATING_COUNT = 5
# The most bought brand gains up to this many stars.
_PURCHASE_STARS = 1.0
# With fewer buyers than this, purchases count for less.
_MANY_BUYERS = 10

BrandKey = tuple[str, str]


@dataclass(frozen=True)
class BrandStats:
    rating_total: int = 0
    rating_count: int = 0
    buyers: int = 0

    @property
    def is_known(self) -> bool:
        return self.rating_count > 0 or self.buyers > 0

    @property
    def rating(self) -> float | None:
        return round(self.rating_total / self.rating_count, 1) if self.rating_count else None

    def score(self, most_buyers: int) -> float:
        """Stars from 1 to 5, plus up to one for purchases."""
        stars = (_USUAL_RATING * _USUAL_RATING_COUNT + self.rating_total) / (
            _USUAL_RATING_COUNT + self.rating_count
        )
        share = math.log1p(self.buyers) / math.log1p(max(most_buyers, _MANY_BUYERS))
        return stars + _PURCHASE_STARS * share


def _plain(value: str) -> str:
    return " ".join(value.casefold().split())


def brand_key(item_name: str, brand: str) -> BrandKey:
    return _plain(item_name), _plain(brand)


def full_name(brand: str, item_name: str) -> str:
    """"Aashirvaad Wheat flour", or only the item when it has no brand."""
    return item_name if _plain(brand) in NOT_BRANDS else f"{brand} {item_name}"


def brand_stats(db: Session, item_names: Iterable[str]) -> dict[BrandKey, BrandStats]:
    """Ratings and recent buyers for every brand of these items."""
    names = {_plain(name) for name in item_names}
    if not names:
        return {}
    ratings = {
        (name, brand): (int(total), count)
        for name, brand, total, count in db.query(
            BrandRating.item_name, BrandRating.brand,
            func.sum(BrandRating.rating), func.count(BrandRating.id),
        ).filter(BrandRating.item_name.in_(names))
        .group_by(BrandRating.item_name, BrandRating.brand)
    }
    item_name, brand_name = func.lower(OrderItem.product_name), func.lower(OrderItem.brand)
    buyers: dict[BrandKey, int] = {}
    for name, brand, count in (
        db.query(item_name, brand_name, func.count(MarketplaceOrder.customer_id.distinct()))
        .join(MarketplaceOrder, MarketplaceOrder.id == OrderItem.order_id)
        .filter(
            MarketplaceOrder.status == OrderStatus.delivered,
            MarketplaceOrder.created_at >= now_utc() - timedelta(days=_PURCHASE_DAYS),
        ).group_by(item_name, brand_name)
    ):
        key = brand_key(name, brand)
        if key[0] in names:
            # Spacing may differ between shops. The largest count never counts a person twice.
            buyers[key] = max(buyers.get(key, 0), count)
    return {
        key: BrandStats(*ratings.get(key, (0, 0)), buyers=buyers.get(key, 0))
        for key in ratings.keys() | buyers.keys()
    }
