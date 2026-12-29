import enum
import uuid
from datetime import datetime, timezone

from sqlalchemy import (
    JSON, Boolean, CheckConstraint, DateTime, Enum, Float, ForeignKey, Integer, String, Text,
    UniqueConstraint, false
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class Role(str, enum.Enum):
    customer = "customer"
    shopkeeper = "shopkeeper"
    admin = "admin"
    rider = "rider"


class ShopCategory(str, enum.Enum):
    kirana = "kirana"
    hardware = "hardware"
    pooja = "pooja"
    wholesale = "wholesale"
    nursery = "nursery"
    medical = "medical"
    stationery_electrical = "stationery_electrical"
    bakery = "bakery"


class OrderStatus(str, enum.Enum):
    pending = "pending"
    confirmed = "confirmed"
    packing = "packing"
    ready = "ready"
    picked_up = "picked_up"
    delivered = "delivered"
    cancelled = "cancelled"


class User(Base):
    __tablename__ = "users"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    phone: Mapped[str] = mapped_column(String(16), unique=True, index=True)
    full_name: Mapped[str] = mapped_column(String(120), default="")
    role: Mapped[Role] = mapped_column(Enum(Role), default=Role.customer, index=True)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    # Optional business details printed on GST bills.
    business_name: Mapped[str | None] = mapped_column(String(140), nullable=True)
    gstin: Mapped[str | None] = mapped_column(String(15), nullable=True)
    referral_code: Mapped[str | None] = mapped_column(String(12), unique=True, nullable=True)
    referred_by_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True, index=True)
    rider_code: Mapped[str | None] = mapped_column(String(12), unique=True, nullable=True)

    addresses: Mapped[list["Address"]] = relationship(back_populates="user", cascade="all, delete-orphan")


class RiderInvite(Base):
    """A rider ID given to one phone number, until that rider registers."""
    __tablename__ = "rider_invites"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    phone: Mapped[str] = mapped_column(String(16), unique=True)
    full_name: Mapped[str] = mapped_column(String(120))
    rider_code: Mapped[str] = mapped_column(String(12), unique=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class OtpChallenge(Base):
    __tablename__ = "otp_challenges"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid.uuid4()))
    phone: Mapped[str] = mapped_column(String(16), index=True)
    code_hash: Mapped[str] = mapped_column(String(64))
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    consumed: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class Address(Base):
    __tablename__ = "addresses"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    label: Mapped[str] = mapped_column(String(40), default="Home")
    line: Mapped[str] = mapped_column(String(240))
    area: Mapped[str] = mapped_column(String(120), default="Delta 1")
    latitude: Mapped[float | None] = mapped_column(Float, nullable=True)
    longitude: Mapped[float | None] = mapped_column(Float, nullable=True)
    is_default: Mapped[bool] = mapped_column(Boolean, default=False)
    user: Mapped[User] = relationship(back_populates="addresses")


class Shop(Base):
    __tablename__ = "shops"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    owner_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    name: Mapped[str] = mapped_column(String(140), index=True)
    category: Mapped[ShopCategory] = mapped_column(Enum(ShopCategory), index=True)
    description: Mapped[str] = mapped_column(Text, default="")
    address: Mapped[str] = mapped_column(String(240), default="Delta 1, Greater Noida")
    distance_km: Mapped[float] = mapped_column(Float, default=1.0)
    rating: Mapped[float] = mapped_column(Float, default=4.0)
    opening_time: Mapped[str] = mapped_column(String(5), default="09:00")
    closing_time: Mapped[str] = mapped_column(String(5), default="21:00")
    delivery_radius_km: Mapped[float] = mapped_column(Float, default=3.0)
    gstin: Mapped[str | None] = mapped_column(String(15), nullable=True)
    pan: Mapped[str | None] = mapped_column(String(10), nullable=True)
    fssai_license: Mapped[str | None] = mapped_column(String(20), nullable=True)
    bank_ifsc: Mapped[str | None] = mapped_column(String(11), nullable=True)
    account_holder_name: Mapped[str | None] = mapped_column(String(120), nullable=True)
    is_approved: Mapped[bool] = mapped_column(Boolean, default=False, index=True)
    latitude: Mapped[float | None] = mapped_column(Float, nullable=True)
    longitude: Mapped[float | None] = mapped_column(Float, nullable=True)
    prep_minutes: Mapped[int] = mapped_column(Integer, default=15, server_default="15")
    invoice_counter: Mapped[int] = mapped_column(Integer, default=0, server_default="0")
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)

    products: Mapped[list["Product"]] = relationship(back_populates="shop", cascade="all, delete-orphan")


class Product(Base):
    __tablename__ = "products"
    __table_args__ = (
        UniqueConstraint(
            "shop_id", "name", "brand", "unit", "pack_size", name="uq_shop_product_pack"
        ),
        CheckConstraint("stock_quantity >= 0", name="ck_products_stock_nonnegative"),
        CheckConstraint("price_paise >= 0 AND mrp_paise >= 0", name="ck_products_prices_nonnegative"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    shop_id: Mapped[int] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), index=True)
    name: Mapped[str] = mapped_column(String(140), index=True)
    brand: Mapped[str] = mapped_column(String(80), default="Local")
    image_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    unit: Mapped[str] = mapped_column(String(24), default="piece")
    # What one unit holds, such as "400 g". Empty when the unit already says it.
    pack_size: Mapped[str] = mapped_column(String(24), default="", server_default="")
    # Numbers printed on the pack, per 100 g or 100 ml: see NutritionFacts.
    nutrition: Mapped[dict | None] = mapped_column(JSON(none_as_null=True), nullable=True)
    price_paise: Mapped[int] = mapped_column(Integer)
    mrp_paise: Mapped[int] = mapped_column(Integer)
    stock_quantity: Mapped[int] = mapped_column(Integer, default=0)
    low_stock_threshold: Mapped[int] = mapped_column(Integer, default=5)
    is_available: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    expiry_date: Mapped[str | None] = mapped_column(String(10), nullable=True)
    bulk_min_quantity: Mapped[int | None] = mapped_column(Integer, nullable=True)
    bulk_price_paise: Mapped[int | None] = mapped_column(Integer, nullable=True)
    barcode: Mapped[str | None] = mapped_column(String(32), nullable=True, index=True)
    gst_percent: Mapped[int] = mapped_column(Integer, default=0, server_default="0")
    # Blocked by an admin: the shop cannot make the item available again.
    is_blocked: Mapped[bool] = mapped_column(Boolean, default=False, server_default=false())
    block_reason: Mapped[str | None] = mapped_column(String(240), nullable=True)
    stock_updated_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True, default=utcnow
    )
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)
    shop: Mapped[Shop] = relationship(back_populates="products")


class ShoppingCart(Base):
    __tablename__ = "shopping_carts"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), unique=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)
    items: Mapped[list["CartItem"]] = relationship(
        back_populates="cart", cascade="all, delete-orphan", order_by="CartItem.id"
    )


class CartItem(Base):
    __tablename__ = "cart_items"
    __table_args__ = (
        UniqueConstraint("cart_id", "product_id", name="uq_cart_product"),
        CheckConstraint("quantity > 0", name="ck_cart_items_quantity_positive"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    cart_id: Mapped[int] = mapped_column(ForeignKey("shopping_carts.id", ondelete="CASCADE"), index=True)
    product_id: Mapped[int] = mapped_column(ForeignKey("products.id", ondelete="CASCADE"), index=True)
    quantity: Mapped[int] = mapped_column(Integer)
    cart: Mapped[ShoppingCart] = relationship(back_populates="items")
    product: Mapped[Product] = relationship()


class SavedList(Base):
    __tablename__ = "saved_lists"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    name: Mapped[str] = mapped_column(String(100))
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    items: Mapped[list["SavedListItem"]] = relationship(
        back_populates="saved_list", cascade="all, delete-orphan", order_by="SavedListItem.id"
    )
    share_code: Mapped[str | None] = mapped_column(String(12), unique=True, nullable=True)
    owner: Mapped[User] = relationship()
    members: Mapped[list["SavedListMember"]] = relationship(cascade="all, delete-orphan")


class SavedListMember(Base):
    """A family member who can read and edit someone else's list."""
    __tablename__ = "saved_list_members"
    __table_args__ = (UniqueConstraint("saved_list_id", "user_id", name="uq_saved_list_member"),)
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    saved_list_id: Mapped[int] = mapped_column(ForeignKey("saved_lists.id", ondelete="CASCADE"), index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)


class SavedListItem(Base):
    __tablename__ = "saved_list_items"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    saved_list_id: Mapped[int] = mapped_column(ForeignKey("saved_lists.id", ondelete="CASCADE"), index=True)
    name: Mapped[str] = mapped_column(String(140))
    quantity: Mapped[float] = mapped_column(Float, default=1)
    unit: Mapped[str] = mapped_column(String(24), default="piece")
    brand_preference: Mapped[str | None] = mapped_column(String(80), nullable=True)
    allow_substitution: Mapped[bool] = mapped_column(Boolean, default=True)
    saved_list: Mapped[SavedList] = relationship(back_populates="items")


class MarketplaceOrder(Base):
    __tablename__ = "orders"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    checkout_id: Mapped[int | None] = mapped_column(
        ForeignKey("checkouts.id", ondelete="CASCADE"), nullable=True, index=True
    )
    shop_id: Mapped[int | None] = mapped_column(
        ForeignKey("shops.id"), nullable=True, index=True
    )
    rider_id: Mapped[int | None] = mapped_column(
        ForeignKey("users.id"), nullable=True, index=True
    )
    status: Mapped[OrderStatus] = mapped_column(Enum(OrderStatus), default=OrderStatus.pending)
    subtotal_paise: Mapped[int] = mapped_column(Integer, default=0)
    delivery_fee_paise: Mapped[int] = mapped_column(Integer, default=0)
    shop_delivery_contribution_paise: Mapped[int] = mapped_column(Integer, default=0)
    discount_paise: Mapped[int] = mapped_column(Integer, default=0)
    total_paise: Mapped[int] = mapped_column(Integer, default=0)
    rejection_reason: Mapped[str | None] = mapped_column(String(240), nullable=True)
    # When the shop is expected to finish packing; drives ETA and delay notices.
    ready_by: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    delay_notified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    invoice_number: Mapped[str | None] = mapped_column(String(24), unique=True, nullable=True)
    invoiced_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    items: Mapped[list["OrderItem"]] = relationship(
        back_populates="order", cascade="all, delete-orphan", order_by="OrderItem.id"
    )
    events: Mapped[list["OrderEvent"]] = relationship(
        back_populates="order", cascade="all, delete-orphan", order_by="OrderEvent.created_at"
    )
    checkout: Mapped["Checkout | None"] = relationship(back_populates="orders")
    shop: Mapped["Shop | None"] = relationship()
    customer: Mapped[User] = relationship(foreign_keys=[customer_id])
    rider: Mapped["User | None"] = relationship(foreign_keys=[rider_id])


class OrderItem(Base):
    __tablename__ = "order_items"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    order_id: Mapped[int] = mapped_column(ForeignKey("orders.id", ondelete="CASCADE"), index=True)
    product_id: Mapped[int | None] = mapped_column(ForeignKey("products.id"), nullable=True)
    shop_id: Mapped[int] = mapped_column(ForeignKey("shops.id"), index=True)
    product_name: Mapped[str] = mapped_column(String(140))
    brand: Mapped[str] = mapped_column(String(80), default="", server_default="")
    quantity: Mapped[float] = mapped_column(Float)
    unit: Mapped[str] = mapped_column(String(24))
    unit_price_paise: Mapped[int] = mapped_column(Integer)
    stock_deducted: Mapped[bool] = mapped_column(Boolean, default=False)
    gst_percent: Mapped[int] = mapped_column(Integer, default=0, server_default="0")
    is_packed: Mapped[bool] = mapped_column(Boolean, default=False, server_default=false())
    # A replacement the shop has offered and the customer has not answered yet.
    substitute_product_id: Mapped[int | None] = mapped_column(ForeignKey("products.id"), nullable=True)
    substitute_quantity: Mapped[int | None] = mapped_column(Integer, nullable=True)
    substitute_price_paise: Mapped[int | None] = mapped_column(Integer, nullable=True)
    substitute: Mapped["Product | None"] = relationship(foreign_keys=[substitute_product_id])
    order: Mapped[MarketplaceOrder] = relationship(back_populates="items")


class Checkout(Base):
    __tablename__ = "checkouts"
    __table_args__ = (
        CheckConstraint(
            "subtotal_paise >= 0 AND discount_paise >= 0 AND "
            "customer_delivery_fee_paise >= 0 AND shop_contribution_paise >= 0 "
            "AND total_paise >= 0",
            name="ck_checkouts_amounts_nonnegative",
        ),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    address_id: Mapped[int | None] = mapped_column(
        ForeignKey("addresses.id", ondelete="SET NULL"), nullable=True
    )
    address_label: Mapped[str] = mapped_column(String(40))
    address_line: Mapped[str] = mapped_column(String(240))
    address_area: Mapped[str] = mapped_column(String(120))
    delivery_slot: Mapped[str] = mapped_column(String(40))
    payment_method: Mapped[str] = mapped_column(String(16))
    status: Mapped[str] = mapped_column(String(32), default="pending_confirmation", index=True)
    coupon_code: Mapped[str | None] = mapped_column(String(40), nullable=True)
    subtotal_paise: Mapped[int] = mapped_column(Integer)
    discount_paise: Mapped[int] = mapped_column(Integer, default=0)
    customer_delivery_fee_paise: Mapped[int] = mapped_column(Integer)
    shop_contribution_paise: Mapped[int] = mapped_column(Integer)
    total_paise: Mapped[int] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    orders: Mapped[list[MarketplaceOrder]] = relationship(
        back_populates="checkout", cascade="all, delete-orphan", order_by="MarketplaceOrder.id"
    )
    payment: Mapped["Payment | None"] = relationship(
        back_populates="checkout", cascade="all, delete-orphan", uselist=False
    )


class OrderEvent(Base):
    __tablename__ = "order_events"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    order_id: Mapped[int] = mapped_column(
        ForeignKey("orders.id", ondelete="CASCADE"), index=True
    )
    status: Mapped[str] = mapped_column(String(24))
    message: Mapped[str] = mapped_column(String(240))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    order: Mapped[MarketplaceOrder] = relationship(back_populates="events")


class Payment(Base):
    __tablename__ = "payments"
    __table_args__ = (
        CheckConstraint("amount_paise >= 0", name="ck_payments_amount_nonnegative"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    checkout_id: Mapped[int] = mapped_column(
        ForeignKey("checkouts.id", ondelete="CASCADE"), unique=True, index=True
    )
    method: Mapped[str] = mapped_column(String(16))
    provider: Mapped[str] = mapped_column(String(24))
    status: Mapped[str] = mapped_column(String(24))
    amount_paise: Mapped[int] = mapped_column(Integer)
    transaction_ref: Mapped[str | None] = mapped_column(String(80), nullable=True)
    provider_order_id: Mapped[str | None] = mapped_column(String(80), nullable=True, index=True)
    refunded_paise: Mapped[int] = mapped_column(Integer, default=0, server_default="0")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    checkout: Mapped[Checkout] = relationship(back_populates="payment")


class Coupon(Base):
    __tablename__ = "coupons"
    __table_args__ = (
        CheckConstraint("discount_percent > 0 AND discount_percent <= 100", name="ck_coupons_percent"),
        CheckConstraint("max_discount_paise >= 0 AND minimum_subtotal_paise >= 0", name="ck_coupons_amounts"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    code: Mapped[str] = mapped_column(String(40), unique=True, index=True)
    discount_percent: Mapped[int] = mapped_column(Integer)
    max_discount_paise: Mapped[int] = mapped_column(Integer)
    minimum_subtotal_paise: Mapped[int] = mapped_column(Integer, default=0)
    # Personal coupons (referral rewards) belong to one customer and run out.
    user_id: Mapped[int | None] = mapped_column(ForeignKey("users.id"), nullable=True, index=True)
    max_uses: Mapped[int | None] = mapped_column(Integer, nullable=True)
    used_count: Mapped[int] = mapped_column(Integer, default=0, server_default="0")
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)


class Review(Base):
    __tablename__ = "reviews"
    __table_args__ = (
        UniqueConstraint("shop_id", "customer_id", name="uq_review_shop_customer"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    shop_id: Mapped[int] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), index=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    rating: Mapped[int] = mapped_column(Integer)
    comment: Mapped[str] = mapped_column(Text, default="")
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)


class BrandRating(Base):
    """One customer's stars for a brand of one item, from any shop."""
    __tablename__ = "brand_ratings"
    __table_args__ = (
        UniqueConstraint("customer_id", "item_name", "brand", name="uq_brand_rating_customer"),
        CheckConstraint("rating BETWEEN 1 AND 5", name="ck_brand_ratings_rating"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("users.id"))
    # Both in small letters: see services/brands.py.
    item_name: Mapped[str] = mapped_column(String(140), index=True)
    brand: Mapped[str] = mapped_column(String(80))
    rating: Mapped[int] = mapped_column(Integer)
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)


class Supplier(Base):
    __tablename__ = "suppliers"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    name: Mapped[str] = mapped_column(String(140))
    phone: Mapped[str] = mapped_column(String(16), default="")
    area: Mapped[str] = mapped_column(String(120), default="Greater Noida")
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)


class PurchaseOrder(Base):
    __tablename__ = "purchase_orders"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    shop_id: Mapped[int] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), index=True)
    supplier_id: Mapped[int] = mapped_column(ForeignKey("suppliers.id"), index=True)
    status: Mapped[str] = mapped_column(String(16), default="pending", index=True)
    total_paise: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    received_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    items: Mapped[list["PurchaseOrderItem"]] = relationship(
        back_populates="purchase_order",
        cascade="all, delete-orphan",
        order_by="PurchaseOrderItem.id",
    )
    supplier: Mapped[Supplier] = relationship()


class PurchaseOrderItem(Base):
    __tablename__ = "purchase_order_items"
    __table_args__ = (
        CheckConstraint(
            "quantity > 0 AND received_quantity >= 0 AND received_quantity <= quantity",
            name="ck_purchase_order_items_quantity",
        ),
        CheckConstraint("unit_cost_paise >= 0", name="ck_purchase_order_items_cost"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    purchase_order_id: Mapped[int] = mapped_column(
        ForeignKey("purchase_orders.id", ondelete="CASCADE"),
        index=True,
    )
    product_id: Mapped[int] = mapped_column(ForeignKey("products.id"), index=True)
    product_name: Mapped[str] = mapped_column(String(140))
    quantity: Mapped[int] = mapped_column(Integer)
    received_quantity: Mapped[int] = mapped_column(Integer, default=0)
    unit: Mapped[str] = mapped_column(String(24))
    unit_cost_paise: Mapped[int] = mapped_column(Integer)
    purchase_order: Mapped[PurchaseOrder] = relationship(back_populates="items")
    product: Mapped[Product] = relationship()


class ShopStaff(Base):
    __tablename__ = "shop_staff"
    __table_args__ = (
        UniqueConstraint("shop_id", "user_id", name="uq_shop_staff_member"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    shop_id: Mapped[int] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id"), index=True)
    designation: Mapped[str] = mapped_column(String(60), default="staff")
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)


class MissedDemand(Base):
    __tablename__ = "missed_demands"
    __table_args__ = (
        UniqueConstraint("shop_id", "normalized_name", name="uq_shop_missed_demand"),
    )
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    shop_id: Mapped[int] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), index=True)
    normalized_name: Mapped[str] = mapped_column(String(140))
    display_name: Mapped[str] = mapped_column(String(140))
    demand_count: Mapped[int] = mapped_column(Integer, default=1)
    last_demand_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    is_sample: Mapped[bool] = mapped_column(Boolean, default=False)


class CreditAccount(Base):
    """A customer who buys on credit from one shop. Not linked to an app account."""
    __tablename__ = "credit_accounts"
    __table_args__ = (UniqueConstraint("shop_id", "phone", name="uq_credit_account_phone"),)
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    shop_id: Mapped[int] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), index=True)
    name: Mapped[str] = mapped_column(String(120))
    phone: Mapped[str] = mapped_column(String(16))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    entries: Mapped[list["CreditEntry"]] = relationship(
        cascade="all, delete-orphan", order_by="CreditEntry.id"
    )


class CreditEntry(Base):
    """Goods given on credit (above zero) or money received (below zero)."""
    __tablename__ = "credit_entries"
    __table_args__ = (CheckConstraint("amount_paise <> 0", name="ck_credit_entries_amount"),)
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    account_id: Mapped[int] = mapped_column(
        ForeignKey("credit_accounts.id", ondelete="CASCADE"), index=True
    )
    amount_paise: Mapped[int] = mapped_column(Integer)
    note: Mapped[str] = mapped_column(String(140), default="")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class Notification(Base):
    __tablename__ = "notifications"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    title: Mapped[str] = mapped_column(String(140))
    body: Mapped[str] = mapped_column(Text)
    is_read: Mapped[bool] = mapped_column(Boolean, default=False)
    pushed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class DeviceToken(Base):
    __tablename__ = "device_tokens"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    token: Mapped[str] = mapped_column(String(400), unique=True)
    platform: Mapped[str] = mapped_column(String(16))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)


class FavouriteShop(Base):
    __tablename__ = "favourite_shops"
    __table_args__ = (UniqueConstraint("user_id", "shop_id", name="uq_favourite_shop"),)
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    shop_id: Mapped[int] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), index=True)


class QuoteRequest(Base):
    """A custom list item a customer asked one shop to price."""
    __tablename__ = "quote_requests"
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    shop_id: Mapped[int] = mapped_column(ForeignKey("shops.id", ondelete="CASCADE"), index=True)
    name: Mapped[str] = mapped_column(String(140))
    quantity: Mapped[int] = mapped_column(Integer)
    unit: Mapped[str | None] = mapped_column(String(24), nullable=True)
    status: Mapped[str] = mapped_column(String(16), default="open", index=True)
    product_id: Mapped[int | None] = mapped_column(
        ForeignKey("products.id", ondelete="SET NULL"), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    shop: Mapped[Shop] = relationship()
    product: Mapped["Product | None"] = relationship()


class SupportTicket(Base):
    __tablename__ = "support_tickets"
    __table_args__ = (CheckConstraint("refund_paise >= 0", name="ck_support_tickets_refund"),)
    id: Mapped[int] = mapped_column(Integer, primary_key=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    checkout_id: Mapped[int | None] = mapped_column(
        ForeignKey("checkouts.id", ondelete="CASCADE"), nullable=True, index=True
    )
    kind: Mapped[str] = mapped_column(String(24))
    message: Mapped[str] = mapped_column(Text)
    status: Mapped[str] = mapped_column(String(16), default="open", index=True)
    reply: Mapped[str] = mapped_column(Text, default="")
    refund_paise: Mapped[int] = mapped_column(Integer, default=0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    resolved_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    user: Mapped[User] = relationship()
    checkout: Mapped["Checkout | None"] = relationship()
