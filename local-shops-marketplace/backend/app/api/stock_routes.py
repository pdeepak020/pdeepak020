"""Add stock from a bill photo, voice or text, and answer customer price requests."""
import re

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.api.deps import require_roles
from app.api.engagement_routes import quote_read
from app.api.shopkeeper_routes import _MAX_STOCK, _shop_for_user
from app.core.clock import now_utc
from app.db.session import get_db
from app.models import Product, QuoteRequest, Role, User
from app.schemas import (
    InventoryProductRead, ListTextInput, QuoteRead, QuoteReply, StockAdditions, StockTextRead,
    StockTextRow,
)
from app.services.list_parser import parse_list_text
from app.services.notify import notify_user
from app.services.shop_matching import name_score

router = APIRouter()
_shopkeeper = require_roles(Role.shopkeeper)

# "20 packet namak aaya" -> "20 packet namak"
_STOCK_WORDS = re.compile(
    r"(?<!\w)(?:aaya|aaye|aayi|aya|aye|ayi|hai|hain|hua|mila|mile|jodo|jod do|add|added|received"
    r"|stock|maal|आया|आये|आए|आयी|आई|है|हैं|हुआ|मिला|मिले|जोड़ो|जोड़ो|स्टॉक|माल)(?!\w)",
    re.IGNORECASE,
)


@router.post("/shop/stock/read", response_model=StockTextRead)
def read_stock_text(
    payload: ListTextInput,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(_shopkeeper),
    db: Session = Depends(get_db),
):
    """Suggest rows only. Nothing changes until the shopkeeper checks and saves them."""
    shop = _shop_for_user(db, user, shop_id)
    items = parse_list_text(_STOCK_WORDS.sub(" ", payload.text))[:100]
    if not items:
        raise HTTPException(status_code=422, detail="We couldn't find any items. Try typing them.")
    products = db.query(Product).filter(Product.shop_id == shop.id).order_by(Product.id).all()
    rows = []
    for item in items:
        scored = [
            (name_score(str(item["name"]), product.name, True), product) for product in products
        ]
        score, match = max(scored, key=lambda pair: (pair[0], -pair[1].id), default=(0, None))
        rows.append(StockTextRow(
            name=str(item["name"])[:140],
            quantity=min(_MAX_STOCK, max(1, round(item["quantity"]))),
            unit=item["unit"],
            product_id=match.id if score else None,
            product_name=match.name if score else None,
        ))
    return StockTextRead(rows=rows)


@router.post("/shop/stock/add", response_model=list[InventoryProductRead])
def add_stock(
    payload: StockAdditions,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(_shopkeeper),
    db: Session = Depends(get_db),
):
    """Add every row or none."""
    shop = _shop_for_user(db, user, shop_id)
    added: dict[int, int] = {}
    for item in payload.items:
        added[item.product_id] = added.get(item.product_id, 0) + item.quantity
    products = (
        db.query(Product)
        .filter(Product.shop_id == shop.id, Product.id.in_(sorted(added)))
        .order_by(Product.id).with_for_update().all()
    )
    if len(products) != len(added):
        raise HTTPException(status_code=404, detail="One of these items is not in your stock list.")
    for product in products:
        if product.stock_quantity + added[product.id] > _MAX_STOCK:
            raise HTTPException(status_code=422, detail=f"{product.name}: that quantity is too large.")
        product.stock_quantity += added[product.id]
        product.stock_updated_at = now_utc()
    db.commit()
    return products


@router.get("/shop/quotes", response_model=list[QuoteRead])
def shop_quotes(
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(_shopkeeper),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    rows = db.query(QuoteRequest).options(
        selectinload(QuoteRequest.shop), selectinload(QuoteRequest.product)
    ).filter(
        QuoteRequest.shop_id == shop.id, QuoteRequest.status == "open"
    ).order_by(QuoteRequest.id).limit(100)
    return [quote_read(row) for row in rows]


@router.post("/shop/quotes/{quote_id}/reply", response_model=QuoteRead)
def reply_to_quote(
    quote_id: int,
    payload: QuoteReply,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(_shopkeeper),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    quote = db.query(QuoteRequest).filter(
        QuoteRequest.id == quote_id, QuoteRequest.shop_id == shop.id
    ).with_for_update().one_or_none()
    if quote is None:
        raise HTTPException(status_code=404, detail="We couldn't find that request.")
    if quote.status != "open":
        raise HTTPException(status_code=409, detail="This request was already answered.")
    if payload.decline:
        quote.status = "declined"
        body = f"{shop.name} does not have {quote.name} right now."
    else:
        if payload.product_id is not None:
            product = db.query(Product).filter(
                Product.id == payload.product_id, Product.shop_id == shop.id
            ).one_or_none()
            if product is None:
                raise HTTPException(status_code=404, detail="Choose an item from your stock.")
            if not product.is_available or product.stock_quantity < quote.quantity:
                raise HTTPException(
                    status_code=409, detail=f"Add at least {quote.quantity} {product.unit} to stock first."
                )
        else:
            # A priced custom item joins the shop's stock list, so it can be ordered normally.
            product = Product(
                shop_id=shop.id, name=quote.name, unit=payload.unit,
                price_paise=payload.price_paise, mrp_paise=payload.price_paise,
                stock_quantity=quote.quantity, low_stock_threshold=0, is_available=True,
            )
            db.add(product)
            try:
                db.flush()
            except IntegrityError as error:
                db.rollback()
                raise HTTPException(
                    status_code=409, detail="This item is already in your stock list. Choose it there."
                ) from error
        quote.product = product
        quote.status = "quoted"
        body = f"{shop.name} can supply {quote.name}. Open price requests to add it to your cart."
    notify_user(db, quote.customer_id, "Price reply", body)
    db.commit()
    return quote_read(quote)
