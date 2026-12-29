from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.api.deps import require_roles
from app.db.session import get_db
from app.models import (
    MarketplaceOrder,
    MissedDemand,
    OrderItem,
    OrderStatus,
    Product,
    PurchaseOrder,
    PurchaseOrderItem,
    Role,
    Shop,
    ShopStaff,
    Supplier,
    User,
)
from app.schemas import (
    InventoryProductRead,
    MissedDemandRead,
    ProductCreate,
    ProductUpdate,
    PurchaseOrderCreate,
    PurchaseOrderItemRead,
    PurchaseOrderRead,
    SalesDayRead,
    ShopDashboardRead,
    ShopEarningsRead,
    ShopProfileRead,
    ShopProfileUpdate,
    ShopStaffCreate,
    ShopStaffRead,
    StockAdjustment,
    SupplierRead,
)

from app.core.clock import local_date, local_day_start, now_utc
from app.services.pricing import commission_paise

router = APIRouter()
_PAISE_MAX = 2_147_483_647
_MAX_STOCK = 1_000_000


def _shop_for_user(
    db: Session,
    user: User,
    shop_id: int | None = None,
    *,
    owner_only: bool = False,
) -> Shop:
    if owner_only:
        query = db.query(Shop).filter(Shop.owner_id == user.id)
    else:
        staff_shop_ids = db.query(ShopStaff.shop_id).filter(
            ShopStaff.user_id == user.id
        )
        query = db.query(Shop).filter(
            or_(Shop.owner_id == user.id, Shop.id.in_(staff_shop_ids))
        )
    if shop_id is not None:
        query = query.filter(Shop.id == shop_id)
    shop = query.order_by(Shop.id).first()
    if shop is None:
        raise HTTPException(
            status_code=404,
            detail="No shop is linked to this account.",
        )
    return shop


def _inventory_read(product: Product) -> InventoryProductRead:
    return InventoryProductRead.model_validate(product)


def _purchase_order_read(order: PurchaseOrder) -> PurchaseOrderRead:
    return PurchaseOrderRead(
        id=order.id,
        supplier_id=order.supplier_id,
        supplier_name=order.supplier.name,
        status=order.status,
        total_paise=order.total_paise,
        created_at=order.created_at,
        received_at=order.received_at,
        items=[
            PurchaseOrderItemRead(
                product_id=item.product_id,
                product_name=item.product_name,
                quantity=item.quantity,
                received_quantity=item.received_quantity,
                unit=item.unit,
                unit_cost_paise=item.unit_cost_paise,
                line_total_paise=item.quantity * item.unit_cost_paise,
            )
            for item in order.items
        ],
    )


def _get_shop_product(
    db: Session,
    shop_id: int,
    product_id: int,
    *,
    lock: bool = False,
) -> Product:
    query = db.query(Product).filter(
        Product.id == product_id,
        Product.shop_id == shop_id,
    )
    if lock:
        query = query.with_for_update()
    product = query.one_or_none()
    if product is None:
        raise HTTPException(status_code=404, detail="We couldn't find that inventory item.")
    return product


@router.get("/shop/dashboard", response_model=ShopDashboardRead)
def shop_dashboard(
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    products = (
        db.query(Product)
        .filter(Product.shop_id == shop.id)
        .order_by(Product.name, Product.id)
        .all()
    )
    day_start = local_day_start()
    today = datetime.fromisoformat(local_date(now_utc())).date()
    accepted_statuses = {
        OrderStatus.confirmed,
        OrderStatus.packing,
        OrderStatus.ready,
        OrderStatus.picked_up,
        OrderStatus.delivered,
    }
    todays_orders = (
        db.query(MarketplaceOrder)
        .where(
            MarketplaceOrder.shop_id == shop.id,
            MarketplaceOrder.created_at >= day_start,
            MarketplaceOrder.status.in_(accepted_statuses),
        )
        .all()
    )
    recent_product_ids = (
        select(OrderItem.product_id)
        .join(MarketplaceOrder, MarketplaceOrder.id == OrderItem.order_id)
        .where(
            OrderItem.shop_id == shop.id,
            OrderItem.product_id.is_not(None),
            MarketplaceOrder.created_at >= datetime.now(timezone.utc) - timedelta(days=30),
            MarketplaceOrder.status != OrderStatus.cancelled,
        )
    )
    expiring_cutoff = (today + timedelta(days=30)).isoformat()
    demand = (
        db.query(MissedDemand)
        .filter(MissedDemand.shop_id == shop.id)
        .order_by(MissedDemand.demand_count.desc(), MissedDemand.display_name)
        .limit(10)
        .all()
    )
    return ShopDashboardRead(
        shop_id=shop.id,
        shop_name=shop.name,
        today_orders=len(todays_orders),
        today_sales_paise=sum(order.subtotal_paise for order in todays_orders),
        pending_orders=db.query(MarketplaceOrder.id).filter(
            MarketplaceOrder.shop_id == shop.id,
            MarketplaceOrder.status == OrderStatus.pending,
        ).count(),
        low_stock=[
            _inventory_read(product)
            for product in products
            if 0 < product.stock_quantity <= product.low_stock_threshold
        ],
        out_of_stock=[
            _inventory_read(product)
            for product in products
            if product.stock_quantity == 0
        ],
        expiring_soon=[
            _inventory_read(product)
            for product in products
            if product.expiry_date is not None
            and product.expiry_date <= expiring_cutoff
        ],
        dead_stock=[
            _inventory_read(product)
            for product in db.query(Product)
            .filter(
                Product.shop_id == shop.id,
                Product.stock_quantity > 0,
                Product.id.not_in(recent_product_ids),
            )
            .order_by(Product.name)
            .limit(20)
            .all()
        ],
        missed_demand=[
            MissedDemandRead(display_name=row.display_name, demand_count=row.demand_count,
                             last_demand_at=row.last_demand_at) for row in demand
        ],
    )


@router.get("/shop/profile", response_model=ShopProfileRead)
def shop_profile(
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    return _shop_for_user(db, user, shop_id)


@router.patch("/shop/profile", response_model=ShopProfileRead)
def update_shop_profile(
    payload: ShopProfileUpdate,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id, owner_only=True)
    values = payload.model_dump(exclude_unset=True)
    required_fields = {
        "name",
        "description",
        "address",
        "opening_time",
        "closing_time",
        "delivery_radius_km",
        "prep_minutes",
    }
    if any(field in values and values[field] is None for field in required_fields):
        raise HTTPException(
            status_code=422,
            detail="Shop name, address, description, hours and delivery radius cannot be null.",
        )
    for field in ("opening_time", "closing_time"):
        if field in values and values[field] is not None:
            try:
                datetime.strptime(values[field], "%H:%M")
            except ValueError as error:
                raise HTTPException(
                    status_code=422,
                    detail="Shop timings must use valid 24-hour HH:MM times.",
                ) from error
    for field, value in values.items():
        if isinstance(value, str):
            value = value.strip()
            if field in {"gstin", "pan", "bank_ifsc"}:
                value = value.upper() if value else None
        setattr(shop, field, value)
    if shop.opening_time == shop.closing_time:
        raise HTTPException(
            status_code=422,
            detail="Opening and closing times must be different.",
        )
    db.commit()
    db.refresh(shop)
    return shop


@router.get("/shop/products", response_model=list[InventoryProductRead])
def list_shop_products(
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    products = (
        db.query(Product)
        .filter(Product.shop_id == shop.id)
        .order_by(Product.name, Product.id)
        .all()
    )
    return [_inventory_read(product) for product in products]


@router.post(
    "/shop/products",
    response_model=InventoryProductRead,
    status_code=status.HTTP_201_CREATED,
)
def create_shop_product(
    payload: ProductCreate,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    values = payload.model_dump()
    if values["image_url"] is not None:
        values["image_url"] = str(values["image_url"])
    product = Product(shop_id=shop.id, **values)
    db.add(product)
    try:
        db.commit()
    except IntegrityError as error:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="That product, brand and pack size is already in your stock.",
        ) from error
    db.refresh(product)
    return _inventory_read(product)


@router.put("/shop/products/{product_id}", response_model=InventoryProductRead)
def update_shop_product(
    product_id: int,
    payload: ProductUpdate,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    product = _get_shop_product(db, shop.id, product_id, lock=True)
    values = payload.model_dump()
    if values["image_url"] is not None:
        values["image_url"] = str(values["image_url"])
    # Older app versions do not send these, so keep what the shop saved before.
    for field in ("pack_size", "nutrition"):
        if field not in payload.model_fields_set:
            del values[field]
    if product.is_blocked:
        values["is_available"] = False
    if values["stock_quantity"] != product.stock_quantity:
        product.stock_updated_at = now_utc()
    for field, value in values.items():
        setattr(product, field, value)
    try:
        db.commit()
    except IntegrityError as error:
        db.rollback()
        raise HTTPException(
            status_code=409,
            detail="That product, brand and pack size is already in your stock.",
        ) from error
    db.refresh(product)
    return _inventory_read(product)


@router.post(
    "/shop/products/{product_id}/stock",
    response_model=InventoryProductRead,
)
def adjust_shop_product_stock(
    product_id: int,
    payload: StockAdjustment,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    product = _get_shop_product(db, shop.id, product_id, lock=True)
    new_stock = product.stock_quantity + payload.delta
    if new_stock < 0:
        raise HTTPException(
            status_code=409,
            detail=f"Stock cannot go below zero. Current stock is {product.stock_quantity}.",
        )
    if new_stock > _MAX_STOCK:
        raise HTTPException(
            status_code=422,
            detail=f"Stock cannot exceed {_MAX_STOCK} units.",
        )
    product.stock_quantity = new_stock
    product.stock_updated_at = now_utc()
    db.commit()
    db.refresh(product)
    return _inventory_read(product)


@router.delete("/shop/products/{product_id}", response_model=InventoryProductRead)
def deactivate_shop_product(
    product_id: int,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    product = _get_shop_product(db, shop.id, product_id, lock=True)
    product.is_available = False
    db.commit()
    db.refresh(product)
    return _inventory_read(product)


@router.get("/shop/suppliers", response_model=list[SupplierRead])
def list_suppliers(
    _user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    return db.query(Supplier).order_by(Supplier.name, Supplier.id).all()


@router.get("/shop/purchase-orders", response_model=list[PurchaseOrderRead])
def list_purchase_orders(
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    orders = (
        db.query(PurchaseOrder)
        .options(
            selectinload(PurchaseOrder.supplier),
            selectinload(PurchaseOrder.items),
        )
        .filter(PurchaseOrder.shop_id == shop.id)
        .order_by(PurchaseOrder.created_at.desc(), PurchaseOrder.id.desc())
        .all()
    )
    return [_purchase_order_read(order) for order in orders]


@router.post(
    "/shop/purchase-orders",
    response_model=PurchaseOrderRead,
    status_code=status.HTTP_201_CREATED,
)
def create_purchase_order(
    payload: PurchaseOrderCreate,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    if len({item.product_id for item in payload.items}) != len(payload.items):
        raise HTTPException(
            status_code=422,
            detail="Add each inventory item only once to a purchase order.",
        )
    supplier = db.query(Supplier).filter(
        Supplier.id == payload.supplier_id
    ).one_or_none()
    if supplier is None:
        raise HTTPException(status_code=404, detail="We couldn't find that supplier.")
    product_ids = sorted(item.product_id for item in payload.items)
    products = {
        product.id: product
        for product in (
            db.query(Product)
            .filter(Product.shop_id == shop.id, Product.id.in_(product_ids))
            .order_by(Product.id)
            .with_for_update()
            .all()
        )
    }
    if len(products) != len(product_ids):
        raise HTTPException(
            status_code=404,
            detail="One or more selected products are not in your shop inventory.",
        )
    total_paise = sum(
        item.quantity * item.unit_cost_paise for item in payload.items
    )
    if total_paise > _PAISE_MAX:
        raise HTTPException(
            status_code=422,
            detail="Purchase order total is too large to record safely.",
        )
    order = PurchaseOrder(
        shop_id=shop.id,
        supplier_id=supplier.id,
        total_paise=total_paise,
        items=[
            PurchaseOrderItem(
                product_id=products[item.product_id].id,
                product_name=products[item.product_id].name,
                quantity=item.quantity,
                unit=products[item.product_id].unit,
                unit_cost_paise=item.unit_cost_paise,
            )
            for item in payload.items
        ],
    )
    db.add(order)
    db.commit()
    return _purchase_order_read(
        db.query(PurchaseOrder)
        .options(
            selectinload(PurchaseOrder.supplier),
            selectinload(PurchaseOrder.items),
        )
        .filter(PurchaseOrder.id == order.id)
        .one()
    )


@router.post(
    "/shop/purchase-orders/{purchase_order_id}/receive",
    response_model=PurchaseOrderRead,
)
def receive_purchase_order(
    purchase_order_id: int,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    order = (
        db.query(PurchaseOrder)
        .filter(
            PurchaseOrder.id == purchase_order_id,
            PurchaseOrder.shop_id == shop.id,
        )
        .with_for_update()
        .one_or_none()
    )
    if order is None:
        raise HTTPException(status_code=404, detail="We couldn't find that purchase order.")
    if order.status == "received":
        return _purchase_order_read(
            db.query(PurchaseOrder)
            .options(
                selectinload(PurchaseOrder.supplier),
                selectinload(PurchaseOrder.items),
            )
            .filter(PurchaseOrder.id == order.id)
            .one()
        )
    if order.status != "pending":
        raise HTTPException(
            status_code=409,
            detail="Only a pending purchase order can be received.",
        )
    item_rows = (
        db.query(PurchaseOrderItem)
        .filter(PurchaseOrderItem.purchase_order_id == order.id)
        .order_by(PurchaseOrderItem.product_id)
        .with_for_update()
        .all()
    )
    product_ids = sorted({item.product_id for item in item_rows})
    products = {
        product.id: product
        for product in (
            db.query(Product)
            .filter(Product.shop_id == shop.id, Product.id.in_(product_ids))
            .order_by(Product.id)
            .with_for_update()
            .all()
        )
    }
    for item in item_rows:
        product = products.get(item.product_id)
        if product is None:
            raise HTTPException(
                status_code=409,
                detail=f"{item.product_name} was removed from inventory; the delivery was not received.",
            )
        if product.stock_quantity + item.quantity > _MAX_STOCK:
            raise HTTPException(
                status_code=409,
                detail=f"Receiving {item.product_name} would exceed the stock limit. Adjust stock first.",
            )
    for item in item_rows:
        product = products[item.product_id]
        product.stock_quantity += item.quantity
        product.stock_updated_at = now_utc()
        item.received_quantity = item.quantity
    order.status = "received"
    order.received_at = datetime.now(timezone.utc)
    db.commit()
    return _purchase_order_read(
        db.query(PurchaseOrder)
        .options(
            selectinload(PurchaseOrder.supplier),
            selectinload(PurchaseOrder.items),
        )
        .filter(PurchaseOrder.id == order.id)
        .one()
    )


@router.get("/shop/earnings", response_model=ShopEarningsRead)
def shop_earnings(
    period_days: int = Query(default=30, ge=7, le=365),
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id)
    cutoff = datetime.now(timezone.utc) - timedelta(days=period_days)
    orders = (
        db.query(MarketplaceOrder)
        .filter(
            MarketplaceOrder.shop_id == shop.id,
            MarketplaceOrder.status == OrderStatus.delivered,
            MarketplaceOrder.created_at >= cutoff,
        )
        .order_by(MarketplaceOrder.created_at)
        .all()
    )
    days: dict[str, dict[str, int]] = {}
    for order in orders:
        day = local_date(order.created_at)
        values = days.setdefault(day, {"count": 0, "gross": 0, "commission": 0})
        commission = commission_paise(order.subtotal_paise)
        values["count"] += 1
        values["gross"] += order.subtotal_paise
        values["commission"] += commission
    daily_sales = [
        SalesDayRead(
            date=day,
            order_count=values["count"],
            gross_sales_paise=values["gross"],
            commission_paise=values["commission"],
            payout_estimate_paise=values["gross"] - values["commission"],
        )
        for day, values in sorted(days.items())
    ]
    gross = sum(day.gross_sales_paise for day in daily_sales)
    commission = sum(day.commission_paise for day in daily_sales)
    return ShopEarningsRead(
        period_days=period_days,
        commission_percent=5,
        delivered_orders=len(orders),
        gross_sales_paise=gross,
        commission_paise=commission,
        payout_estimate_paise=gross - commission,
        daily_sales=daily_sales,
    )


@router.get("/shop/staff", response_model=list[ShopStaffRead])
def list_shop_staff(
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id, owner_only=True)
    rows = (
        db.query(ShopStaff, User)
        .join(User, User.id == ShopStaff.user_id)
        .filter(ShopStaff.shop_id == shop.id)
        .order_by(ShopStaff.id)
        .all()
    )
    return [
        ShopStaffRead(
            id=membership.id,
            user_id=member.id,
            phone=member.phone,
            full_name=member.full_name,
            designation=membership.designation,
        )
        for membership, member in rows
    ]


@router.post(
    "/shop/staff",
    response_model=ShopStaffRead,
    status_code=status.HTTP_201_CREATED,
)
def add_shop_staff(
    payload: ShopStaffCreate,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id, owner_only=True)
    member = db.query(User).filter(User.phone == payload.phone).one_or_none()
    if member is None:
        member = User(
            phone=payload.phone,
            full_name=payload.full_name.strip(),
            role=Role.shopkeeper,
        )
        db.add(member)
        db.flush()
    elif member.role != Role.shopkeeper:
        raise HTTPException(
            status_code=409,
            detail="This phone number already belongs to a different account role.",
        )
    existing = db.query(ShopStaff).filter(
        ShopStaff.shop_id == shop.id,
        ShopStaff.user_id == member.id,
    ).one_or_none()
    if existing is not None:
        raise HTTPException(
            status_code=409,
            detail="That person already has access to this shop.",
        )
    membership = ShopStaff(
        shop_id=shop.id,
        user_id=member.id,
        designation=payload.designation.strip(),
    )
    db.add(membership)
    db.commit()
    db.refresh(membership)
    return ShopStaffRead(
        id=membership.id,
        user_id=member.id,
        phone=member.phone,
        full_name=member.full_name,
        designation=membership.designation,
    )


@router.delete("/shop/staff/{staff_id}")
def remove_shop_staff(
    staff_id: int,
    shop_id: int | None = Query(default=None, gt=0),
    user: User = Depends(require_roles(Role.shopkeeper)),
    db: Session = Depends(get_db),
):
    shop = _shop_for_user(db, user, shop_id, owner_only=True)
    membership = db.query(ShopStaff).filter(
        ShopStaff.id == staff_id,
        ShopStaff.shop_id == shop.id,
    ).one_or_none()
    if membership is None:
        raise HTTPException(status_code=404, detail="We couldn't find that shop team member.")
    db.delete(membership)
    db.commit()
    return {"removed": True}
