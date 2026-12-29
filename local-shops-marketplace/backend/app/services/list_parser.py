import re
import unicodedata


_NUMBER_WORDS = {
    "a": "1",
    "one": "1",
    "ek": "1",
    "एक": "1",
    "two": "2",
    "do": "2",
    "दो": "2",
    "three": "3",
    "teen": "3",
    "तीन": "3",
    "four": "4",
    "char": "4",
    "chaar": "4",
    "चार": "4",
    "five": "5",
    "paanch": "5",
    "panch": "5",
    "पाँच": "5",
    "पांच": "5",
    "six": "6",
    "chhe": "6",
    "छह": "6",
    "सात": "7",
    "seven": "7",
    "saat": "7",
    "eight": "8",
    "aath": "8",
    "आठ": "8",
    "nine": "9",
    "nau": "9",
    "नौ": "9",
    "ten": "10",
    "das": "10",
    "दस": "10",
    "eleven": "11",
    "gyarah": "11",
    "ग्यारह": "11",
    "twelve": "12",
    "baarah": "12",
    "barah": "12",
    "बारह": "12",
    "half": "0.5",
    "आधा": "0.5",
    "thirteen": "13",
    "terah": "13",
    "तेरह": "13",
    "fourteen": "14",
    "chaudah": "14",
    "चौदह": "14",
    "fifteen": "15",
    "pandrah": "15",
    "पंद्रह": "15",
    "पन्द्रह": "15",
    "sixteen": "16",
    "solah": "16",
    "सोलह": "16",
    "seventeen": "17",
    "satrah": "17",
    "सत्रह": "17",
    "eighteen": "18",
    "atharah": "18",
    "अठारह": "18",
    "nineteen": "19",
    "unnis": "19",
    "उन्नीस": "19",
    "twenty": "20",
    "bees": "20",
    "बीस": "20",
    "pachees": "25",
    "pachis": "25",
    "पच्चीस": "25",
    "thirty": "30",
    "tees": "30",
    "तीस": "30",
    "forty": "40",
    "chalis": "40",
    "चालीस": "40",
    "fifty": "50",
    "pachas": "50",
    "पचास": "50",
    "hundred": "100",
    "sau": "100",
    "सौ": "100",
    "aadha": "0.5",
    "adha": "0.5",
    "dedh": "1.5",
    "डेढ़": "1.5",
    "dhai": "2.5",
    "ढाई": "2.5",
    "sawa": "1.25",
    "सवा": "1.25",
    "chhah": "6",
    "chah": "6",
    "छः": "6",
    "quarter": "0.25",
    "do sau": "200",
    "दो सौ": "200",
    "teen sau": "300",
    "तीन सौ": "300",
    "paanch sau": "500",
    "panch sau": "500",
    "पाँच सौ": "500",
    "पांच सौ": "500",
    "dedh sau": "150",
    "डेढ़ सौ": "150",
    "dhai sau": "250",
    "ढाई सौ": "250",
    "five hundred": "500",
    "two hundred": "200",
    "two hundred fifty": "250",
    "one and a half": "1.5",
    "two and a half": "2.5",
    "half a": "0.5",
    "sadhe teen": "3.5",
    "saadhe teen": "3.5",
    "साढ़े तीन": "3.5",
    "sadhe char": "4.5",
    "साढ़े चार": "4.5",
    "paune do": "1.75",
    "पौने दो": "1.75",
    "sawa do": "2.25",
    "सवा दो": "2.25",
}
# Letters such as ढ़ can be typed in two ways; compare them in one form.
_NUMBER_WORDS = {
    unicodedata.normalize("NFKC", word): number for word, number in _NUMBER_WORDS.items()
}

_UNIT_ALIASES = {
    "kg": "kg",
    "kgs": "kg",
    "kilogram": "kg",
    "kilograms": "kg",
    "kilo": "kg",
    "kilos": "kg",
    "किलो": "kg",
    "किलोग्राम": "kg",
    "g": "g",
    "gm": "g",
    "gms": "g",
    "gram": "g",
    "grams": "g",
    "ग्राम": "g",
    "l": "litre",
    "ltr": "litre",
    "litre": "litre",
    "litres": "litre",
    "liter": "litre",
    "liters": "litre",
    "लीटर": "litre",
    "ml": "ml",
    "millilitre": "ml",
    "millilitres": "ml",
    "milliliter": "ml",
    "milliliters": "ml",
    "मिलीलीटर": "ml",
    "packet": "packet",
    "packets": "packet",
    "pack": "packet",
    "packs": "packet",
    "pkt": "packet",
    "पैकेट": "packet",
    "piece": "piece",
    "pieces": "piece",
    "pc": "piece",
    "pcs": "piece",
    "पीस": "piece",
    "dozen": "dozen",
    "dozens": "dozen",
    "doz": "dozen",
    "दर्जन": "dozen",
    "bottle": "bottle",
    "bottles": "bottle",
    "botal": "bottle",
    "बोतल": "bottle",
    "strip": "strip",
    "strips": "strip",
    "patta": "strip",
    "पत्ता": "strip",
    "लिटर": "litre",
    "ली": "litre",
    "paket": "packet",
    "पैकिट": "packet",
    "darjan": "dozen",
    "darzan": "dozen",
    "नग": "piece",
    "किग्रा": "kg",
}

_ALIASES = {
    "atta": "wheat flour",
    "ghee": "cow ghee",
    "desi ghee": "cow ghee",
    "घी": "cow ghee",
    "देसी घी": "cow ghee",
    "doodh": "milk",
    "dudh": "milk",
    "दूध": "milk",
    "मैदा": "maida",
    "detergent": "detergent powder",
    "washing powder": "detergent powder",
    "kapde dhone ka powder": "detergent powder",
    "कपड़े धोने का पाउडर": "detergent powder",
    "कपड़े धोने का पाउडर": "detergent powder",
    "डिटर्जेंट": "detergent powder",
    "cooking oil": "refined oil",
    "khane ka tel": "refined oil",
    "खाने का तेल": "refined oil",
    "रिफाइंड तेल": "refined oil",
    "refined tel": "refined oil",
    "sewai": "vermicelli",
    "sevai": "vermicelli",
    "seviyan": "vermicelli",
    "सेवई": "vermicelli",
    "सेवइयाँ": "vermicelli",
    "dry fruits": "dry fruits mix",
    "dry fruit": "dry fruits mix",
    "sukhe meve": "dry fruits mix",
    "सूखे मेवे": "dry fruits mix",
    "मेवा": "dry fruits mix",
    "candle": "candles",
    "mombatti": "candles",
    "मोमबत्ती": "candles",
    "nariyal": "coconut",
    "नारियल": "coconut",
    "genda mala": "marigold garland",
    "gende ki mala": "marigold garland",
    "गेंदे की माला": "marigold garland",
    "फूल माला": "marigold garland",
    "गुलाल": "gulal",
    "khoa": "khoya",
    "mawa": "khoya",
    "खोया": "khoya",
    "मावा": "khoya",
    "sweets": "sweets box",
    "mithai": "sweets box",
    "मिठाई": "sweets box",
    "रुई बत्ती": "cotton wicks",
    "दीये": "brass diya",
    "दिये": "brass diya",
    "diye": "brass diya",
    "aata": "wheat flour",
    "आटा": "wheat flour",
    "गेहूं का आटा": "wheat flour",
    "गेहूँ का आटा": "wheat flour",
    "sarso tel": "mustard oil",
    "sarson tel": "mustard oil",
    "sarso ka tel": "mustard oil",
    "sarson ka tel": "mustard oil",
    "सरसों का तेल": "mustard oil",
    "सरसों तेल": "mustard oil",
    "cheeni": "sugar",
    "shakkar": "sugar",
    "चीनी": "sugar",
    "शक्कर": "sugar",
    "namak": "salt",
    "नमक": "salt",
    "kapoor": "camphor",
    "कपूर": "camphor",
    "chawal": "rice",
    "चावल": "rice",
    "gehu ka atta": "wheat flour",
    "gehun ka atta": "wheat flour",
    "aashirvaad atta": "wheat flour",
    "sarso oil": "mustard oil",
    "sarson oil": "mustard oil",
    "sarso": "mustard oil",
    "sarson": "mustard oil",
    "sarso ka oil": "mustard oil",
    "सरसो का तेल": "mustard oil",
    "सरसों": "mustard oil",
    "chini": "sugar",
    "shakar": "sugar",
    "चिनी": "sugar",
    "namk": "salt",
    "sendha namak": "salt",
    "tata namak": "salt",
    "tata salt": "salt",
    "नमक पैकेट": "salt",
    "kapur": "camphor",
    "karpoor": "camphor",
    "कर्पूर": "camphor",
    "chaval": "rice",
    "chawal rice": "rice",
    "basmati": "basmati rice",
    "basmati chawal": "basmati rice",
    "बासमती चावल": "basmati rice",
    "बासमती": "basmati rice",
    "arhar dal": "toor dal",
    "arhar": "toor dal",
    "tuvar dal": "toor dal",
    "toor daal": "toor dal",
    "arhar daal": "toor dal",
    "arhar ki dal": "toor dal",
    "अरहर दाल": "toor dal",
    "तूर दाल": "toor dal",
    "अरहर की दाल": "toor dal",
    "chai": "tea",
    "chai patti": "tea",
    "chaipatti": "tea",
    "tea leaves": "tea",
    "चाय": "tea",
    "चाय पत्ती": "tea",
    "चायपत्ती": "tea",
    "haldi": "turmeric powder",
    "haldi powder": "turmeric powder",
    "turmeric": "turmeric powder",
    "हल्दी": "turmeric powder",
    "हल्दी पाउडर": "turmeric powder",
    "sabun": "bath soap",
    "nahane ka sabun": "bath soap",
    "soap": "bath soap",
    "साबुन": "bath soap",
    "नहाने का साबुन": "bath soap",
    "bartan ka sabun": "dishwash bar",
    "vim bar": "dishwash bar",
    "vim": "dishwash bar",
    "बर्तन का साबुन": "dishwash bar",
    "agarbatti": "incense sticks",
    "agarbati": "incense sticks",
    "incense": "incense sticks",
    "अगरबत्ती": "incense sticks",
    "batti": "cotton wicks",
    "rui batti": "cotton wicks",
    "rui ki batti": "cotton wicks",
    "बत्ती": "cotton wicks",
    "रुई की बत्ती": "cotton wicks",
    "machis": "matchbox",
    "maachis": "matchbox",
    "माचिस": "matchbox",
    "diya": "brass diya",
    "deepak": "brass diya",
    "दीया": "brass diya",
    "दिया": "brass diya",
    "roli": "kumkum",
    "sindoor": "kumkum",
    "कुमकुम": "kumkum",
    "रोली": "kumkum",
    "ganga jal": "gangajal",
    "गंगाजल": "gangajal",
    "गंगा जल": "gangajal",
    "hawan samagri": "havan samagri",
    "हवन सामग्री": "havan samagri",
    "bread": "milk bread",
    "double roti": "milk bread",
    "ब्रेड": "milk bread",
    "डबल रोटी": "milk bread",
    "pav": "pav bread",
    "पाव": "pav bread",
    "toast": "rusk",
    "रस्क": "rusk",
    "led bulb": "led bulb 9w",
    "led bulb 9 watt": "led bulb 9w",
    "bulb": "led bulb 9w",
    "बल्ब": "led bulb 9w",
    "led": "led bulb 9w",
    "safed cement": "white cement",
    "सफेद सीमेंट": "white cement",
    "hathoda": "hammer",
    "हथौड़ा": "hammer",
    "copy": "notebook long",
    "notebook": "notebook long",
    "कॉपी": "notebook long",
    "pen": "ball pen blue",
    "पेन": "ball pen blue",
    "कलम": "ball pen blue",
    "pencil": "pencil pack",
    "पेंसिल": "pencil pack",
    "paracetamol": "paracetamol 500mg",
    "पैरासिटामोल": "paracetamol 500mg",
    "ors": "ors sachet",
    "ओआरएस": "ors sachet",
    "bandage": "adhesive bandage",
    "band aid": "adhesive bandage",
    "बैंडेज": "adhesive bandage",
    "tulsi": "tulsi plant",
    "तुलसी": "tulsi plant",
    "egg": "eggs",
    "anda": "eggs",
    "ande": "eggs",
    "अंडा": "eggs",
    "अंडे": "eggs",
    "अण्डे": "eggs",
    "potatoes": "potato",
    "aloo": "potato",
    "alu": "potato",
    "आलू": "potato",
    "onions": "onion",
    "pyaz": "onion",
    "pyaaz": "onion",
    "प्याज": "onion",
    "प्याज़": "onion",
    "tomatoes": "tomato",
    "tamatar": "tomato",
    "टमाटर": "tomato",
    "dahi": "curd",
    "दही": "curd",
    "yogurt": "curd",
    "पनीर": "paneer",
    "biscuit": "biscuits",
    "बिस्कुट": "biscuits",
    "बिस्किट": "biscuits",
    "namkeen": "bhujia",
    "नमकीन": "bhujia",
    "भुजिया": "bhujia",
    "makkhan": "butter",
    "makhan": "butter",
    "मक्खन": "butter",
    "jaggery": "jaggery powder",
    "gud": "jaggery powder",
    "gur": "jaggery powder",
    "गुड़": "jaggery powder",
    "shahad": "honey",
    "शहद": "honey",
    "maggi": "masala noodles",
    "maggie": "masala noodles",
    "मैगी": "masala noodles",
    "नूडल्स": "noodles",
    "chips": "potato chips",
    "चिप्स": "potato chips",
    "पोहा": "poha",
    "chivda": "poha",
    "बेसन": "besan",
    "ketchup": "tomato ketchup",
    "tomato sauce": "tomato ketchup",
    "sauce": "tomato ketchup",
    "सॉस": "tomato ketchup",
    "coffee": "instant coffee",
    "कॉफ़ी": "instant coffee",
    "कॉफी": "instant coffee",
    "cold drink": "cola",
    "coke": "cola",
    "कोल्ड ड्रिंक": "cola",
    "nariyal pani": "coconut water",
    "नारियल पानी": "coconut water",
    "chaas": "masala chaas",
    "chhachh": "masala chaas",
    "buttermilk": "masala chaas",
    "छाछ": "masala chaas",
    "lassi": "sweet lassi",
    "लस्सी": "sweet lassi",
    "ओट्स": "oats",
    "मखाना": "makhana",
    "makhane": "makhana",
    "चना दाल": "chana dal",
    "lal mirch": "red chilli powder",
    "mirch powder": "red chilli powder",
    "लाल मिर्च": "red chilli powder",
    "गरम मसाला": "garam masala",
}

_UNIT_ALTERNATION = "|".join(
    re.escape(unit) for unit in sorted(_UNIT_ALIASES, key=len, reverse=True)
)
_UNIT_PATTERN = re.compile(
    r"(?<!\w)(" + _UNIT_ALTERNATION + r")(?!\w)", re.IGNORECASE
)
_NUMBER_PATTERN = re.compile(
    r"(?<!\w)("
    + "|".join(
        re.escape(word)
        for word in sorted(_NUMBER_WORDS, key=len, reverse=True)
    )
    + r")(?!\w)",
    re.IGNORECASE,
)
_SPLIT_PATTERN = re.compile(
    r",|;|\n|।|(?<!\w)(?:and then|and|aur|phir|then|plus|और|फिर)(?!\w)", re.IGNORECASE
)
# "pav" is a bread, but "pav kilo" is a quarter kilo.
_QUARTER_PATTERN = re.compile(
    r"(?<!\w)(?:pav|paav|pao|पाव)(?=\s+(?:kilo|kg|kilogram|litre|liter|किलो|लीटर|लिटर)(?!\w))",
    re.IGNORECASE,
)
# What people say around the items.
_FILLER_PATTERN = re.compile(
    r"(?<!\w)(?:"
    r"i need|i want|we need|please add|please|add to (?:my |the )?list|"
    r"mujhe|mujhko|humko|hume|chahiye|chaiye|de dijiye|de do|de dena|dedo|le aana|lana hai|"
    r"likh lo|likho|zara|"
    r"मुझे|मुझको|हमको|हमें|चाहिए|चाहिये|दे दीजिए|दे दो|दे देना|ले आना|लाना है|लिख लो|लिखो|ज़रा"
    r")(?!\w)",
    re.IGNORECASE,
)
# A number before these is part of the name: "LED bulb 9 watt".
_NAME_MEASURES = {"mg", "inch", "watt", "watts", "w", "mm", "cm", "इंच", "वाट"}
_LEADING_QUANTITY = re.compile(r"^\s*(\d+(?:\.\d+)?)\s*(.*)$", re.DOTALL)
_TRAILING_QUANTITY = re.compile(
    r"^(.*?)\s+(\d+(?:\.\d+)?)\s*(" + _UNIT_ALTERNATION + r")?\s*$",
    re.IGNORECASE,
)
_LEADING_UNIT = re.compile(
    r"^\s*(" + _UNIT_ALTERNATION + r")(?!\w)\s*", re.IGNORECASE
)


def _replace_number_words(text: str) -> str:
    return _NUMBER_PATTERN.sub(
        lambda match: _NUMBER_WORDS[match.group(1).lower()],
        text,
    )


def normalize_item_name(name: str) -> str:
    normalized = unicodedata.normalize("NFKC", name).strip().lower()
    normalized = re.sub(r"^[\s\-*•\d.)]+|[\s,.;:!?]+$", "", normalized)
    normalized = re.sub(r"\s+", " ", normalized)
    return _ALIASES.get(normalized, normalized)


def _parse_line(line: str) -> dict[str, object] | None:
    clean = re.sub(r"^\s*(?:[-*•]|\d+[.)](?!\d))\s*", "", line).strip()
    if not clean:
        return None

    clean = _replace_number_words(clean)
    quantity = 1.0
    unit: str | None = None

    leading = _LEADING_QUANTITY.match(clean)
    if leading:
        quantity = float(leading.group(1))
        clean = leading.group(2).strip()
        leading_unit = _UNIT_PATTERN.match(clean)
        if leading_unit:
            unit = _UNIT_ALIASES[leading_unit.group(1).lower()]
            clean = clean[leading_unit.end():].strip()
    else:
        trailing = _TRAILING_QUANTITY.match(clean)
        if trailing:
            clean = trailing.group(1).strip()
            quantity = float(trailing.group(2))
            if trailing.group(3):
                unit = _UNIT_ALIASES[trailing.group(3).lower()]

    if unit is None:
        leading_unit = _LEADING_UNIT.match(clean)
        if leading_unit:
            unit = _UNIT_ALIASES[leading_unit.group(1).lower()]
            clean = clean[leading_unit.end():].strip()

    display_name = re.sub(r"\s+", " ", clean).strip(" \t,.;:!?")
    normalized_name = normalize_item_name(display_name)
    if not normalized_name or quantity <= 0:
        return None
    return {
        "name": display_name,
        "normalized_name": normalized_name,
        "quantity": quantity,
        "unit": unit,
    }


def _split_run_on(line: str) -> list[str]:
    """Split "2 kg sugar 1 packet salt", spoken in one breath, into two items."""
    words = line.split()
    if re.match(r"^\s*(?:[-*•]|\d+[.)]\s)", line):
        return [line]

    def is_number(index: int) -> bool:
        return index < len(words) and _is_number(words[index])

    def is_unit(index: int) -> bool:
        return index < len(words) and words[index].lower() in _UNIT_ALIASES

    parts: list[list[str]] = [[]]
    has_quantity = has_name = False
    index = 0
    while index < len(words):
        following = words[index + 1].lower() if index + 1 < len(words) else ""
        if is_number(index) and following not in _NAME_MEASURES:
            if has_quantity and has_name:
                parts.append([])
                has_name = False
            has_quantity = True
            parts[-1].append(words[index])
            if is_unit(index + 1):
                index += 1
                parts[-1].append(words[index])
                if has_name and index + 1 < len(words):
                    # "sugar 2 kg" is finished; what follows is the next item.
                    parts.append([])
                    has_quantity = has_name = False
        else:
            parts[-1].append(words[index])
            has_name = True
        index += 1
    return [" ".join(part) for part in parts if part]


_ONLY_QUANTITY = re.compile(
    r"^\s*(\d+(?:\.\d+)?)?\s*(" + _UNIT_ALTERNATION + r")?\s*$", re.IGNORECASE
)


def _is_number(text: str) -> bool:
    return re.fullmatch(r"\d+(?:\.\d+)?", text) is not None


def _join_quantities(parts: list[str]) -> list[str]:
    """Put back together what a pause cut: "2 kg" and then "sugar"."""
    parts = [part.strip() for part in parts if part.strip()]
    for index in range(len(parts) - 1, 0, -1):
        if _is_number(parts[index - 1]) and parts[index].lower() in _UNIT_ALIASES:
            parts[index - 1:index + 1] = [f"{parts[index - 1]} {parts[index]}"]
    joined: list[str] = []
    waiting = ""
    for index, part in enumerate(parts):
        if not _ONLY_QUANTITY.match(part):
            joined.append(f"{waiting} {part}".strip())
            waiting = ""
            continue
        after = parts[index + 1] if index + 1 < len(parts) else ""
        # A quantity comes before its item, unless the next item has its own.
        belongs_before = joined and (
            not re.search(r"\d", part)
            or (not re.search(r"\d", joined[-1]) and (not after or re.search(r"\d", after)))
        )
        if belongs_before and not waiting:
            joined[-1] = f"{joined[-1]} {part}"
        else:
            waiting = f"{waiting} {part}".strip()
    return joined


def parse_list_text(text: str) -> list[dict[str, object]]:
    if not text or not text.strip():
        return []
    clean = _FILLER_PATTERN.sub(" ", unicodedata.normalize("NFKC", text))
    # Before splitting, because "one and a half" is one number.
    clean = _replace_number_words(_QUARTER_PATTERN.sub("0.25", clean))
    return [
        item
        for line in _join_quantities(_SPLIT_PATTERN.split(clean))
        for part in _split_run_on(line)
        if (item := _parse_line(part)) is not None
    ]


def add_brands(
    items: list[dict[str, object]], brands: dict[str, str],
) -> list[dict[str, object]]:
    """Read "Amul doodh" as milk from Amul.

    `brands` maps each brand to a product it sells, used when only the brand is said.
    """
    ordered = sorted(brands, key=lambda brand: (-len(brand), brand))
    for item in items:
        name = str(item["name"])
        for brand in ordered:
            match = re.search(rf"(?<!\w){re.escape(brand)}(?!\w)", name, re.IGNORECASE)
            if match is None:
                continue
            rest = re.sub(
                r"^(?:ka|ki|ke|का|की|के)\s+", "",
                " ".join((name[:match.start()] + " " + name[match.end():]).split()),
                flags=re.IGNORECASE,
            )
            item["brand_preference"] = brand
            if rest:
                item["name"] = rest
                item["normalized_name"] = normalize_item_name(rest)
                break
            if normalize_item_name(name) != " ".join(name.lower().split()):
                # A known word such as "Maggi" already names the item.
                break
            item["normalized_name"] = brands[brand].lower()
            # A shorter brand may leave a real item: "Tata tea" is tea from Tata.
    return items
