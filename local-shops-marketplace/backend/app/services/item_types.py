"""Which kind of item a product is, worked out from its name.

The kind decides the aisle it is shown in, which products of other brands are
similar, and which other kinds are worth suggesting as a healthier choice.
"""
import re
from dataclasses import dataclass
from functools import lru_cache

from app.models import ShopCategory


@dataclass(frozen=True)
class ItemType:
    key: str
    aisle: str
    english: str
    hindi: str
    # Words found in the product name. The first type that matches wins.
    words: tuple[str, ...]
    # Kinds to look in for a healthier choice, besides this one.
    swaps: tuple[str, ...] = ()
    # A more general kind this one also counts as: brown bread is a bread.
    parent: str | None = None
    is_drink: bool = False
    # Sugar and salt have nothing to compare, so they get no health label.
    is_rated: bool = True
    # White rice, maida and white bread: never "good" unless the pack shows high fibre.
    is_refined: bool = False


_TYPES = (
    ItemType("noodles", "snacks", "Noodles", "नूडल्स", ("noodles", "noodle"), ("oats", "poha")),
    ItemType("rusk", "biscuits", "Rusk", "रस्क", ("rusk",), ("oats", "makhana")),
    ItemType("biscuits", "biscuits", "Biscuits & cookies", "बिस्कुट", (
        "biscuit", "biscuits", "cookie", "cookies",
    ), ("makhana", "oats")),
    ItemType("muesli", "breakfast", "Muesli", "मूसली", ("muesli",), ("oats",)),
    ItemType("oats", "breakfast", "Oats", "ओट्स", ("oats",)),
    ItemType("corn_flakes", "breakfast", "Corn flakes", "कॉर्न फ्लेक्स", ("corn flakes",), ("oats", "muesli")),
    ItemType("health_drink", "drinks", "Health drink", "हेल्थ ड्रिंक", ("health drink",), ("milk",)),
    ItemType("neem_cake", "plants", "Neem cake", "नीम खली", ("neem cake",), is_rated=False),
    ItemType("cake", "bread", "Cakes", "केक", ("cake", "cupcake", "muffin")),
    ItemType("chocolate", "sweets", "Chocolate", "चॉकलेट", ("chocolate",), ("makhana",)),
    ItemType("peanut_butter", "breakfast", "Peanut butter", "पीनट बटर", ("peanut butter",)),
    ItemType("jam", "breakfast", "Jam", "जैम", ("jam",), ("peanut_butter",)),
    ItemType("ketchup", "breakfast", "Ketchup", "केचप", ("ketchup",)),
    ItemType("honey", "sweets", "Honey", "शहद", ("honey",), is_rated=False),
    ItemType("wheat_bread", "bread", "Whole wheat & brown bread", "ब्राउन ब्रेड", (
        "whole wheat bread", "brown bread", "multigrain bread",
    ), parent="bread"),
    ItemType("bread", "bread", "Bread", "ब्रेड", ("bread", "pav"), ("wheat_bread",), is_refined=True),
    ItemType("puff", "bread", "Puffs", "पफ़", ("puff",)),
    ItemType("chips", "snacks", "Chips", "चिप्स", ("chips",), ("makhana",)),
    ItemType("namkeen", "snacks", "Namkeen", "नमकीन", ("bhujia", "namkeen"), ("makhana",)),
    ItemType("makhana", "snacks", "Makhana", "मखाना", ("makhana",)),
    ItemType("dry_fruits", "snacks", "Dry fruits", "मेवे", ("dry fruits", "almonds", "cashew")),
    ItemType("zero_cola", "drinks", "Zero sugar cola", "ज़ीरो शुगर कोला", (
        "cola zero sugar",
    ), ("coconut_water", "chaas"), parent="cola", is_drink=True),
    ItemType("cola", "drinks", "Cold drinks", "कोल्ड ड्रिंक", ("cola",), ("coconut_water", "chaas"), is_drink=True),
    ItemType("coconut_water", "drinks", "Coconut water", "नारियल पानी", ("coconut water",), is_drink=True),
    ItemType("juice", "drinks", "Juice", "जूस", ("juice",), ("coconut_water",), is_drink=True),
    ItemType("lassi", "dairy", "Lassi", "लस्सी", ("lassi",), ("chaas",), is_drink=True),
    ItemType("chaas", "dairy", "Chaas", "छाछ", ("chaas", "buttermilk"), is_drink=True),
    ItemType("green_tea", "drinks", "Green tea", "ग्रीन टी", ("green tea",), is_rated=False),
    ItemType("tea", "drinks", "Tea", "चाय", ("tea",), is_rated=False),
    ItemType("coffee", "drinks", "Coffee", "कॉफ़ी", ("coffee",), is_rated=False),
    ItemType("paneer", "dairy", "Paneer", "पनीर", ("paneer",)),
    ItemType("cheese", "dairy", "Cheese", "चीज़", ("cheese",), ("paneer",)),
    ItemType("curd", "dairy", "Curd", "दही", ("curd", "dahi"), is_drink=True),
    ItemType("milk", "dairy", "Milk", "दूध", ("milk",), is_drink=True),
    ItemType("butter", "dairy", "Butter", "मक्खन", ("butter",)),
    ItemType("khoya", "dairy", "Khoya", "खोया", ("khoya",)),
    ItemType("ghee", "oil", "Ghee", "घी", ("ghee",)),
    ItemType("mustard_oil", "oil", "Mustard oil", "सरसों तेल", ("mustard oil",)),
    ItemType("refined_oil", "oil", "Refined oil", "रिफ़ाइंड तेल", (
        "refined oil", "sunflower oil", "soyabean oil", "rice bran oil",
    )),
    ItemType("maida", "atta", "Maida", "मैदा", ("maida",), ("atta",), is_refined=True),
    ItemType("besan", "atta", "Besan", "बेसन", ("besan",)),
    ItemType("atta", "atta", "Atta", "आटा", ("wheat flour", "atta")),
    ItemType("brown_rice", "atta", "Brown rice", "ब्राउन राइस", ("brown rice",), parent="rice"),
    ItemType("rice", "atta", "Rice", "चावल", ("rice",), ("brown_rice",), is_refined=True),
    ItemType("poha", "atta", "Poha", "पोहा", ("poha",)),
    ItemType("dal", "atta", "Dal", "दाल", ("dal",)),
    ItemType("vermicelli", "atta", "Vermicelli", "सेवई", ("vermicelli",), is_refined=True),
    ItemType("jaggery", "masala", "Jaggery", "गुड़", ("jaggery",), is_rated=False),
    ItemType("sugar", "masala", "Sugar", "चीनी", ("sugar",), is_rated=False),
    ItemType("salt", "masala", "Salt", "नमक", ("salt",), is_rated=False),
    ItemType("spice", "masala", "Masala", "मसाला", (
        "turmeric powder", "chilli powder", "coriander powder", "garam masala",
    ), is_rated=False),
    # After chips and ketchup, which also have these words in their names.
    ItemType("eggs", "fresh", "Eggs", "अंडे", ("egg", "eggs"), is_rated=False),
    ItemType("potato", "fresh", "Potatoes", "आलू", ("potato", "potatoes"), is_rated=False),
    ItemType("onion", "fresh", "Onions", "प्याज़", ("onion", "onions"), is_rated=False),
    ItemType("tomato", "fresh", "Tomatoes", "टमाटर", ("tomato", "tomatoes"), is_rated=False),
    ItemType("sweets", "sweets", "Sweets", "मिठाई", ("sweets",)),
    ItemType("soap", "home", "Bath soap", "नहाने का साबुन", ("soap",), is_rated=False),
    ItemType("dishwash", "home", "Dishwash", "बर्तन साबुन", ("dishwash",), is_rated=False),
    ItemType("detergent", "home", "Detergent", "डिटर्जेंट", ("detergent",), is_rated=False),
    ItemType("candles", "pooja", "Candles", "मोमबत्ती", ("candles",), is_rated=False),
)
TYPES = {row.key: row for row in _TYPES}
_PATTERNS = [
    (row, re.compile(r"\b(?:" + "|".join(map(re.escape, row.words)) + r")\b")) for row in _TYPES
]

# In the order the app shows them.
AISLES = {
    "fresh": ("Vegetables & Eggs", "सब्ज़ी और अंडे"),
    "atta": ("Atta, Rice & Dal", "आटा, चावल, दाल"),
    "oil": ("Oil & Ghee", "तेल और घी"),
    "masala": ("Masala, Salt & Sugar", "मसाले, नमक, चीनी"),
    "dairy": ("Milk & Dairy", "दूध और डेयरी"),
    "bread": ("Bread & Cakes", "ब्रेड और केक"),
    "breakfast": ("Breakfast & Spreads", "नाश्ता"),
    "snacks": ("Chips & Namkeen", "चिप्स और नमकीन"),
    "biscuits": ("Biscuits", "बिस्कुट"),
    "drinks": ("Tea & Cold Drinks", "चाय और ठंडा"),
    "sweets": ("Sweets & Chocolate", "मिठाई, चॉकलेट"),
    "home": ("Cleaning & Bath", "सफ़ाई और स्नान"),
    "pooja": ("Pooja", "पूजा"),
    "medical": ("Medical", "दवा"),
    "stationery": ("Stationery", "स्टेशनरी"),
    "hardware": ("Hardware", "हार्डवेयर"),
    "plants": ("Plants", "पौधे"),
    "more": ("More items", "और सामान"),
}
_CATEGORY_AISLES = {
    ShopCategory.pooja: "pooja", ShopCategory.medical: "medical",
    ShopCategory.stationery_electrical: "stationery", ShopCategory.hardware: "hardware",
    ShopCategory.nursery: "plants", ShopCategory.bakery: "bread",
}
FOOD_CATEGORIES = {ShopCategory.kirana, ShopCategory.wholesale, ShopCategory.bakery}


@lru_cache(maxsize=8192)
def item_type_for(name: str) -> ItemType | None:
    """The kind of item, or None when the name is not one we know."""
    lowered = " ".join(name.casefold().split())
    return next((row for row, pattern in _PATTERNS if pattern.search(lowered)), None)


def shelf_type(name: str, category: ShopCategory) -> ItemType | None:
    """Only shops that sell food have food types: a hardware shop's "oil" is not for cooking."""
    return item_type_for(name) if category in FOOD_CATEGORIES else None


def aisle_for(name: str, category: ShopCategory) -> str:
    row = shelf_type(name, category)
    return row.aisle if row else _CATEGORY_AISLES.get(category, "more")


def same_kind(requested: str, offered: str) -> bool:
    """False when both kinds are known and differ, so "milk" never means "milk bread"."""
    wanted, found = item_type_for(requested), item_type_for(offered)
    return (
        wanted is None or found is None or wanted.key == found.key or found.parent == wanted.key
    )
