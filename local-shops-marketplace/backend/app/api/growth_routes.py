"""Tools that help a shop sell more: daily advice, quick prices and a credit book."""
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.api.deps import require_roles
from app.api.shopkeeper_routes import _get_shop_product, _shop_for_user
from app.db.session import get_db
from app.models import CreditAccount, CreditEntry, Role, Shop, User
from app.schemas import (
    CreditAccountCreate, CreditAccountRead, CreditBookRead, CreditEntryCreate, CreditEntryRead,
    InventoryProductRead, PriceUpdate, ShopInsightsRead,
)
from app.services.shop_insights import shop_insights

router = APIRouter()


@router.get("/shop/insights", response_model=ShopInsightsRead)
def read_shop_insights(
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    return shop_insights(db, _shop_for_user(db, user, shop_id))


@router.post("/shop/products/{product_id}/price", response_model=InventoryProductRead)
def change_price(
    product_id: int,
    payload: PriceUpdate,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    product = _get_shop_product(db, shop.id, product_id, lock=True)
    if payload.price_paise > product.mrp_paise:
        raise HTTPException(status_code=422, detail="The price cannot be above the MRP.")
    product.price_paise = payload.price_paise
    db.commit()
    db.refresh(product)
    return product


def _account_read(account: CreditAccount) -> CreditAccountRead:
    return CreditAccountRead(
        id=account.id, name=account.name, phone=account.phone,
        due_paise=sum(entry.amount_paise for entry in account.entries),
        entries=[CreditEntryRead.model_validate(entry) for entry in reversed(account.entries)],
    )


def _accounts(db: Session, shop: Shop):
    return db.query(CreditAccount).options(selectinload(CreditAccount.entries)).filter(
        CreditAccount.shop_id == shop.id
    )


@router.get("/shop/credit", response_model=CreditBookRead)
def read_credit_book(
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    accounts = [_account_read(account) for account in _accounts(db, shop)]
    accounts.sort(key=lambda account: (-account.due_paise, account.name.casefold(), account.id))
    return CreditBookRead(
        shop_name=shop.name,
        total_due_paise=sum(account.due_paise for account in accounts), accounts=accounts,
    )


@router.post(
    "/shop/credit", response_model=CreditAccountRead, status_code=status.HTTP_201_CREATED,
)
def add_credit_customer(
    payload: CreditAccountCreate,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    account = CreditAccount(
        shop_id=shop.id, name=payload.name.strip(), phone=payload.phone,
        entries=[CreditEntry(amount_paise=payload.amount_paise, note=payload.note.strip())],
    )
    db.add(account)
    try:
        db.commit()
    except IntegrityError as error:
        db.rollback()
        raise HTTPException(
            status_code=409, detail="This phone number is already in your credit book.",
        ) from error
    return _account_read(account)


@router.post("/shop/credit/{account_id}/entries", response_model=CreditAccountRead)
def add_credit_entry(
    account_id: int,
    payload: CreditEntryCreate,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    account = _accounts(db, shop).filter(
        CreditAccount.id == account_id
    ).with_for_update().one_or_none()
    if account is None:
        raise HTTPException(status_code=404, detail="We couldn't find that customer.")
    due = sum(entry.amount_paise for entry in account.entries)
    if payload.kind == "received" and payload.amount_paise > due:
        raise HTTPException(
            status_code=409, detail="That is more than this customer owes.",
        )
    sign = 1 if payload.kind == "given" else -1
    account.entries.append(
        CreditEntry(amount_paise=sign * payload.amount_paise, note=payload.note.strip())
    )
    db.commit()
    return _account_read(account)
