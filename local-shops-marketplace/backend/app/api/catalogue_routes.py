from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session, selectinload

from app.api.deps import require_roles
from app.db.session import get_db
from app.models import Product, Role, User
from app.schemas import CatalogueHomeRead, CatalogueItemRead, ProductDetailRead
from app.services.catalogue import (
    cart_state, catalogue_home, list_catalogue, product_detail,
)

router = APIRouter()


@router.get("/catalogue", response_model=list[CatalogueItemRead])
def read_catalogue(
    aisle: str | None = Query(default=None, max_length=24),
    q: str | None = Query(default=None, max_length=100),
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    return list_catalogue(db, cart_state(db, user.id), aisle=aisle, query=q, shop_id=shop_id)


@router.get("/catalogue/home", response_model=CatalogueHomeRead)
def read_catalogue_home(
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    return catalogue_home(db, cart_state(db, user.id))


@router.get("/catalogue/{product_id}", response_model=ProductDetailRead)
def read_product_detail(
    product_id: int,
    user: User = Depends(require_roles(Role.customer)),
    db: Session = Depends(get_db),
):
    """A product with the same item from other brands and a healthier choice."""
    product = (
        db.query(Product).options(selectinload(Product.shop))
        .filter(Product.id == product_id).one_or_none()
    )
    if product is None or not product.shop.is_approved or product.is_blocked:
        raise HTTPException(status_code=404, detail="This item is not available right now.")
    return product_detail(db, cart_state(db, user.id), product)
