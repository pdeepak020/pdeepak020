from app.services.list_parser import parse_list_text


def test_parses_hinglish_synonyms_quantities_and_units():
    items = parse_list_text(
        "do kilo atta, ek litre sarso tel; 2 packet namak, "
        "one dozen eggs, something unusual"
    )

    assert items == [
        {
            "name": "atta",
            "normalized_name": "wheat flour",
            "quantity": 2.0,
            "unit": "kg",
        },
        {
            "name": "sarso tel",
            "normalized_name": "mustard oil",
            "quantity": 1.0,
            "unit": "litre",
        },
        {
            "name": "namak",
            "normalized_name": "salt",
            "quantity": 2.0,
            "unit": "packet",
        },
        {
            "name": "eggs",
            "normalized_name": "eggs",
            "quantity": 1.0,
            "unit": "dozen",
        },
        {
            "name": "something unusual",
            "normalized_name": "something unusual",
            "quantity": 1.0,
            "unit": None,
        },
    ]


def test_parses_devanagari_and_quantity_after_item():
    items = parse_list_text("दो किलो आटा और आधा लीटर सरसों का तेल\nनमक 500 g")

    assert [(item["normalized_name"], item["quantity"], item["unit"]) for item in items] == [
        ("wheat flour", 2.0, "kg"),
        ("mustard oil", 0.5, "litre"),
        ("salt", 500.0, "g"),
    ]


def test_ignores_empty_lines_and_invalid_zero_quantities():
    assert parse_list_text(" \n• 0 kg sugar\n\n") == []


def test_everyday_words_and_larger_numbers():
    rows = parse_list_text("bees packet agarbatti, dhai kilo chini, डेढ़ किलो अरहर दाल, pachas matchbox, haldi")
    assert [(row["normalized_name"], row["quantity"], row["unit"]) for row in rows] == [
        ("incense sticks", 20, "packet"), ("sugar", 2.5, "kg"), ("toor dal", 1.5, "kg"),
        ("matchbox", 50, None), ("turmeric powder", 1, None),
    ]
