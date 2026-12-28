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
}

_ALIASES = {
    "atta": "wheat flour",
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
_SPLIT_PATTERN = re.compile(r",|;|\n|\band\b|\baur\b|और", re.IGNORECASE)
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
    clean = re.sub(r"^\s*(?:[-*•]|\d+[.)])\s*", "", line).strip()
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


def parse_list_text(text: str) -> list[dict[str, object]]:
    if not text or not text.strip():
        return []
    return [
        item
        for line in _SPLIT_PATTERN.split(unicodedata.normalize("NFKC", text))
        if (item := _parse_line(line)) is not None
    ]
