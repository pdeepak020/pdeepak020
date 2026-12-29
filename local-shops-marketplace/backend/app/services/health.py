"""A simple guide from the numbers printed on a pack. It is not medical advice.

Limits are per 100 g, or per 100 ml for drinks. They follow the idea of the UK
"traffic light" food labels; drinks are judged by the sugar levels of the UK
soft drinks levy, because a glass is far more than 100 ml.
"""
from dataclasses import dataclass

from app.services.item_types import ItemType

# nutrient: (low up to, high above)
_FOOD_LIMITS = {"sugar_g": (5.0, 22.5), "saturated_fat_g": (1.5, 5.0), "salt_g": (0.3, 1.5)}
_DRINK_LIMITS = {"sugar_g": (5.0, 8.0), "saturated_fat_g": (2.5, 5.0), "salt_g": (0.3, 1.0)}
# Every cooking oil is all fat, so only an unusually high share of saturated fat counts.
_OIL_LIMITS = {"saturated_fat_g": (7.0, 20.0)}
_OILS = {"mustard_oil", "refined_oil"}
HIGH_FIBRE_G = 6.0
HIGH_PROTEIN_G = 14.0
LEVELS = ("good", "okay", "limit")


@dataclass(frozen=True)
class Health:
    level: str
    # The number that decided the level, such as ("sugar_g", 25.5, "high").
    nutrient: str
    amount: float
    rating: str
    # Lower is better; compares products that share a level.
    score: float


def _limits(item_type: ItemType) -> dict[str, tuple[float, float]]:
    if item_type.key in _OILS:
        return _OIL_LIMITS
    return _DRINK_LIMITS if item_type.is_drink else _FOOD_LIMITS


def rate(nutrition: dict | None, item_type: ItemType | None) -> Health | None:
    """None when the pack numbers are missing or the item is not something to rate."""
    if not nutrition or item_type is None or not item_type.is_rated:
        return None
    limits = _limits(item_type)
    known = {name: nutrition[name] for name in limits if nutrition.get(name) is not None}
    if not known:
        return None
    score = sum(amount / limits[name][1] for name, amount in known.items())
    fibre = nutrition.get("fibre_g") or 0.0
    protein = nutrition.get("protein_g") or 0.0
    high = {name: amount for name, amount in known.items() if amount > limits[name][1]}
    if high:
        worst = max(high, key=lambda name: high[name] / limits[name][1])
        # Paneer and nuts carry fat but also a lot of protein.
        if set(high) == {"saturated_fat_g"} and protein >= HIGH_PROTEIN_G:
            return Health("okay", "protein_g", protein, "high", score)
        return Health("limit", worst, high[worst], "high", score)
    needed = limits.keys() - {"salt_g"} - ({"saturated_fat_g"} if item_type.is_drink else set())
    if not needed <= known.keys():
        return None
    if item_type.key == "zero_cola":
        return Health("okay", "sweetener", 0.0, "has", score)
    if fibre >= HIGH_FIBRE_G:
        return Health("good", "fibre_g", fibre, "high", score)
    if item_type.is_refined and all(amount <= limits[name][0] for name, amount in known.items()):
        if nutrition.get("fibre_g") is None:
            return None
        return Health("okay", "fibre_g", fibre, "low", score)
    middle = {name: amount for name, amount in known.items() if amount > limits[name][0]}
    if not middle:
        name = "sugar_g" if "sugar_g" in known else "saturated_fat_g"
        return Health("good", name, known[name], "low", score)
    if set(middle) == {"salt_g"} and protein >= HIGH_PROTEIN_G:
        return Health("good", "protein_g", protein, "high", score)
    main = max(middle, key=lambda name: middle[name] / limits[name][1])
    return Health("okay", main, middle[main], "medium", score)


def is_healthier(option: Health, current: Health) -> bool:
    """Only a clear difference counts, so near-equal packs are not ranked."""
    step = LEVELS.index(option.level) - LEVELS.index(current.level)
    is_clearly_lower = option.score <= min(current.score * 0.75, current.score - 0.2)
    return step < 0 or (step == 0 and option.level != "good" and is_clearly_lower)


def biggest_gain(
    option: dict, current: dict, item_type: ItemType
) -> tuple[str, float, float] | None:
    """The nutrient that improves most: (name, amount in the option, amount now)."""
    best = None
    fibre_now, fibre_then = current.get("fibre_g"), option.get("fibre_g")
    if fibre_now is not None and fibre_then is not None and fibre_then - fibre_now >= 2:
        best = ((fibre_then - fibre_now) / HIGH_FIBRE_G / 2, "fibre_g", fibre_then, fibre_now)
    for name, (_, high) in _limits(item_type).items():
        now, then = current.get(name), option.get(name)
        if now is None or then is None or then >= now:
            continue
        gain = (now - then) / high
        if best is None or gain > best[0]:
            best = (gain, name, then, now)
    return best[1:] if best else None
