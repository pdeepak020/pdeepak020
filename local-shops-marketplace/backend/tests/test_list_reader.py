from types import SimpleNamespace

import anthropic
import pytest
from conftest import TestSession

from app.core.config import settings
from app.services import list_reader
from app.services.list_parser import parse_list_text
from app.services.list_reader import _Item, _ShoppingList, read_list


def _short(rows):
    return [(row["normalized_name"], row["quantity"], row["unit"]) for row in rows]


@pytest.mark.parametrize("text", [
    "mujhe do kilo chini chahiye ek packet namak aadha litre sarso ka tel",
    "do kilo chini\nek packet namak\naadha litre sarso ka tel",
    "2 kg chini phir 1 packet namak phir 0.5 litre sarso tel",
    "मुझे दो किलो चीनी चाहिए एक पैकेट नमक आधा लीटर सरसों का तेल",
])
def test_speech_without_commas_becomes_separate_items(text):
    assert _short(parse_list_text(text)) == [
        ("sugar", 2, "kg"), ("salt", 1, "packet"), ("mustard oil", 0.5, "litre"),
    ]


def test_brands_named_by_the_customer_are_kept(client, product):
    with TestSession() as db:
        rows = read_list(db, "2 kg test brand atta, namak")
    assert [row.get("brand_preference") for row in rows] == ["Test brand", None]


@pytest.fixture
def claude(monkeypatch):
    calls = []

    def use(result):
        def parse(**kwargs):
            calls.append(kwargs)
            if isinstance(result, Exception):
                raise result
            return result
        fake = SimpleNamespace(beta=SimpleNamespace(messages=SimpleNamespace(parse=parse)))
        monkeypatch.setattr(list_reader, "_client", lambda: fake)
        monkeypatch.setattr(settings, "list_ai", "claude")
        return calls
    return use


def test_claude_reads_the_list_when_it_is_on(client, product, claude):
    calls = claude(SimpleNamespace(stop_reason="end_turn", parsed_output=_ShoppingList(items=[
        _Item(name="atta", shop_name="Test wheat flour", quantity=2, unit="kg", brand="Test brand"),
        _Item(name="junk", shop_name="", quantity=0, unit=None, brand=None),
    ])))
    with TestSession() as db:
        rows = read_list(db, "wheat flour two kilos")
    assert [(row["name"], row["quantity"], row["brand_preference"]) for row in rows] == [
        ("atta", 2, "Test brand")
    ]
    assert "Test wheat flour" in calls[0]["system"][0]["text"]


@pytest.mark.parametrize("result", [
    anthropic.AnthropicError("offline"),
    SimpleNamespace(stop_reason="refusal", parsed_output=None),
    SimpleNamespace(stop_reason="end_turn", parsed_output=_ShoppingList(items=[])),
])
def test_the_built_in_reader_answers_when_claude_cannot(client, product, claude, result):
    claude(result)
    with TestSession() as db:
        assert _short(read_list(db, "2 kg chini")) == [("sugar", 2, "kg")]


@pytest.mark.parametrize("text, expected", [
    ("do kilo\nchini\nnamak", [("sugar", 2, "kg"), ("salt", 1, None)]),
    ("chini\ndo kilo\nek packet namak", [("sugar", 2, "kg"), ("salt", 1, "packet")]),
    ("doodh do\nlitre\nbread", [("milk", 2, "litre"), ("milk bread", 1, None)]),
    ("chini\nek\nkilo", [("sugar", 1, "kg")]),
    ("doodh\npachees\nbread", [("milk", 1, None), ("milk bread", 25, None)]),
])
def test_a_pause_between_quantity_and_item_loses_nothing(text, expected):
    assert _short(parse_list_text(text)) == expected
