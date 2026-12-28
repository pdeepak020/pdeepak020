from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    HttpUrl,
    field_validator,
    model_validator,
)

from app.models import Role, ShopCategory


class OtpRequest(BaseModel):
    phone: str = Field(pattern=r"^\+?[0-9]{10,15}$")


class OtpRequested(BaseModel):
    challenge_id: str
    expires_in_seconds: int
    dev_otp: str | None = None


class OtpVerify(BaseModel):
    challenge_id: str
    phone: str = Field(pattern=r"^\+?[0-9]{10,15}$")
    code: str = Field(pattern=r"^[0-9]{6}$")


class UserRead(BaseModel):
    id: int
    phone: str
    full_name: str
    role: Role
    model_config = ConfigDict(from_attributes=True)


class TokenRead(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserRead


class ProductRead(BaseModel):
    id: int
    shop_id: int
    name: str
    brand: str
    image_url: HttpUrl | None = None
    unit: str
    price_paise: int
    mrp_paise: int
    stock_quantity: int
    is_available: bool
    is_sample: bool
    model_config = ConfigDict(from_attributes=True)


class InventoryProductRead(ProductRead):
    low_stock_threshold: int
    expiry_date: str | None
    bulk_min_quantity: int | None
    bulk_price_paise: int | None


class ProductCreate(BaseModel):
    name: str = Field(min_length=1, max_length=140)
    brand: str = Field(default="Local", max_length=80)
    image_url: HttpUrl | None = None
    unit: str = Field(min_length=1, max_length=24)
    price_paise: int = Field(ge=0)
    mrp_paise: int = Field(ge=0)
    stock_quantity: int = Field(ge=0, le=1000000)
    low_stock_threshold: int = Field(default=5, ge=0, le=1000000)
    is_available: bool = True
    expiry_date: str | None = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    bulk_min_quantity: int | None = Field(default=None, gt=0, le=1000000)
    bulk_price_paise: int | None = Field(default=None, ge=0)

    @model_validator(mode="after")
    def validate_prices(self):
        if self.mrp_paise < self.price_paise:
            raise ValueError("MRP must be equal to or higher than the selling price.")
        if (self.bulk_min_quantity is None) != (self.bulk_price_paise is None):
            raise ValueError("Wholesale MOQ and bulk price must be entered together.")
        if self.bulk_price_paise is not None and self.bulk_price_paise > self.price_paise:
            raise ValueError("Bulk price cannot be higher than the regular selling price.")
        return self


class ProductUpdate(ProductCreate):
    pass


class StockAdjustment(BaseModel):
    delta: int = Field(ge=-1000000, le=1000000)

    @field_validator("delta")
    @classmethod
    def reject_zero_adjustment(cls, value: int) -> int:
        if value == 0:
            raise ValueError("Stock adjustment must not be zero.")
        return value


class ProductOfferRead(BaseModel):
    product: ProductRead
    shop_name: str
    discount_percent: int = Field(ge=1, le=100)


class ParsedListItemRead(BaseModel):
    name: str
    normalized_name: str
    quantity: float
    unit: str | None = None


class ParsedListResponse(BaseModel):
    items: list[ParsedListItemRead]


class ListTextInput(BaseModel):
    text: str = Field(min_length=1, max_length=10000)


class MatchItemInput(BaseModel):
    name: str = Field(min_length=1, max_length=140)
    quantity: float = Field(gt=0, le=10000)
    unit: str | None = Field(default=None, max_length=24)
    brand_preference: str | None = Field(default=None, max_length=80)
    allow_substitution: bool = True


class MatchRequest(BaseModel):
    items: list[MatchItemInput] = Field(min_length=1, max_length=50)


class MatchLineRead(BaseModel):
    requested_name: str
    requested_quantity: float
    requested_unit: str | None
    product: ProductRead | None
    product_quantity: float | None
    line_total_paise: int | None


class ShopMatchRead(BaseModel):
    shop: ShopRead
    matched_items: int
    item_count: int
    completeness_percent: int
    subtotal_paise: int
    missing_items: list[str]
    lines: list[MatchLineRead]
    is_complete: bool


class SplitShopRead(BaseModel):
    shop: ShopRead
    subtotal_paise: int
    lines: list[MatchLineRead]


class SplitMatchRead(BaseModel):
    shops: list[SplitShopRead]
    matched_items: int
    item_count: int
    completeness_percent: int
    subtotal_paise: int
    missing_items: list[str]
    saved_paise_vs_best_single: int | None


class MatchResponse(BaseModel):
    item_count: int
    best_shop: ShopMatchRead | None
    cheapest_split: SplitMatchRead | None
    fastest_nearby: ShopMatchRead | None
    comparisons: list[ShopMatchRead]
    estimate_note: str


class ShopRead(BaseModel):
    id: int
    name: str
    category: ShopCategory
    description: str
    address: str
    distance_km: float
    rating: float
    opening_time: str
    closing_time: str
    is_approved: bool
    is_sample: bool
    model_config = ConfigDict(from_attributes=True)


class CartItemInput(BaseModel):
    product_id: int = Field(gt=0)
    quantity: int = Field(gt=0, le=10000)


class CartBulkInput(BaseModel):
    items: list[CartItemInput] = Field(min_length=1, max_length=50)


class CartQuantityInput(BaseModel):
    quantity: int = Field(gt=0, le=10000)


class CartItemRead(BaseModel):
    id: int
    product_id: int
    shop_id: int
    shop_name: str
    product_name: str
    brand: str
    unit: str
    quantity: int
    unit_price_paise: int
    line_total_paise: int
    available_quantity: int
    is_available: bool


class CartRead(BaseModel):
    items: list[CartItemRead]
    item_count: int
    subtotal_paise: int


class SavedListItemInput(BaseModel):
    name: str = Field(min_length=1, max_length=140)
    quantity: float = Field(gt=0, le=10000)
    unit: str = Field(default="piece", min_length=1, max_length=24)
    brand_preference: str | None = Field(default=None, max_length=80)
    allow_substitution: bool = True


class SavedListCreate(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    items: list[SavedListItemInput] = Field(default_factory=list, max_length=200)


class SavedListReadItem(SavedListItemInput):
    id: int
    model_config = ConfigDict(from_attributes=True)


class SavedListRead(BaseModel):
    id: int
    name: str
    items: list[SavedListReadItem]
    model_config = ConfigDict(from_attributes=True)


class SavedListUpdate(SavedListCreate):
    pass


class ShopApproval(BaseModel):
    approved: bool


class AddressCreate(BaseModel):
    label: str = Field(default="Home", min_length=1, max_length=40)
    line: str = Field(min_length=4, max_length=240)
    area: str = Field(default="Delta 1, Greater Noida", min_length=2, max_length=120)
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
    is_default: bool = False


class AddressRead(BaseModel):
    id: int
    label: str
    line: str
    area: str
    latitude: float | None
    longitude: float | None
    is_default: bool
    model_config = ConfigDict(from_attributes=True)


class CheckoutCreate(BaseModel):
    address_id: int = Field(gt=0)
    delivery_slot: Literal["asap", "10:00-12:00", "12:00-14:00", "16:00-18:00", "18:00-20:00"]
    payment_method: Literal["cod", "upi", "card"]
    coupon_code: str | None = Field(default=None, max_length=40)


class PaymentRead(BaseModel):
    method: str
    provider: str
    status: str
    amount_paise: int
    transaction_ref: str | None
    created_at: datetime
    model_config = ConfigDict(from_attributes=True)


class OrderEventRead(BaseModel):
    status: str
    message: str
    created_at: datetime


class OrderItemRead(BaseModel):
    product_name: str
    quantity: float
    unit: str
    unit_price_paise: int
    line_total_paise: int


class ShopOrderRead(BaseModel):
    id: int
    shop_id: int
    shop_name: str
    status: str
    subtotal_paise: int
    discount_paise: int
    delivery_fee_paise: int
    shop_delivery_contribution_paise: int
    total_paise: int
    rejection_reason: str | None
    items: list[OrderItemRead]
    events: list[OrderEventRead]


class CheckoutRead(BaseModel):
    id: int
    status: str
    is_sample: bool
    address_label: str
    address_line: str
    address_area: str
    delivery_slot: str
    payment_method: str
    coupon_code: str | None
    subtotal_paise: int
    discount_paise: int
    customer_delivery_fee_paise: int
    shop_contribution_paise: int
    total_paise: int
    created_at: datetime
    payment: PaymentRead | None
    orders: list[ShopOrderRead]


class CouponQuote(BaseModel):
    code: str = Field(min_length=1, max_length=40)
    subtotal_paise: int = Field(ge=0)


class CouponQuoteRead(BaseModel):
    code: str
    discount_paise: int
    message: str


class ShopOrderDecision(BaseModel):
    decision: Literal["accept", "reject"]
    reason: str | None = Field(default=None, max_length=240)


class ShopOrderStatusUpdate(BaseModel):
    status: Literal["packing", "ready"]


class ShopProfileRead(BaseModel):
    id: int
    name: str
    category: ShopCategory
    description: str
    address: str
    opening_time: str
    closing_time: str
    delivery_radius_km: float
    gstin: str | None
    pan: str | None
    fssai_license: str | None
    bank_ifsc: str | None
    account_holder_name: str | None
    is_approved: bool
    is_sample: bool
    model_config = ConfigDict(from_attributes=True)


class ShopProfileUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=140)
    description: str | None = Field(default=None, max_length=2000)
    address: str | None = Field(default=None, min_length=4, max_length=240)
    opening_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    closing_time: str | None = Field(default=None, pattern=r"^\d{2}:\d{2}$")
    delivery_radius_km: float | None = Field(default=None, ge=0.1, le=50)
    gstin: str | None = Field(default=None, pattern=r"^[0-9A-Z]{15}$")
    pan: str | None = Field(default=None, pattern=r"^[A-Z]{5}[0-9]{4}[A-Z]$")
    fssai_license: str | None = Field(default=None, min_length=5, max_length=20)
    bank_ifsc: str | None = Field(default=None, pattern=r"^[A-Z]{4}0[A-Z0-9]{6}$")
    account_holder_name: str | None = Field(default=None, max_length=120)

    @model_validator(mode="after")
    def require_profile_change(self):
        if not self.model_fields_set:
            raise ValueError("Provide at least one shop profile field to update.")
        return self


class MissedDemandRead(BaseModel):
    display_name: str
    demand_count: int
    last_demand_at: datetime


class ShopDashboardRead(BaseModel):
    shop_id: int
    shop_name: str
    today_orders: int
    today_sales_paise: int
    pending_orders: int
    low_stock: list[InventoryProductRead]
    out_of_stock: list[InventoryProductRead]
    expiring_soon: list[InventoryProductRead]
    dead_stock: list[InventoryProductRead]
    missed_demand: list[MissedDemandRead]


class SupplierRead(BaseModel):
    id: int
    name: str
    phone: str
    area: str
    model_config = ConfigDict(from_attributes=True)


class PurchaseOrderItemInput(BaseModel):
    product_id: int = Field(gt=0)
    quantity: int = Field(gt=0, le=1000000)
    unit_cost_paise: int = Field(ge=0)


class PurchaseOrderCreate(BaseModel):
    supplier_id: int = Field(gt=0)
    items: list[PurchaseOrderItemInput] = Field(min_length=1, max_length=100)


class PurchaseOrderItemRead(BaseModel):
    product_id: int
    product_name: str
    quantity: int
    received_quantity: int
    unit: str
    unit_cost_paise: int
    line_total_paise: int


class PurchaseOrderRead(BaseModel):
    id: int
    supplier_id: int
    supplier_name: str
    status: str
    total_paise: int
    created_at: datetime
    received_at: datetime | None
    items: list[PurchaseOrderItemRead]


class ShopStaffCreate(BaseModel):
    phone: str = Field(pattern=r"^\+?[0-9]{10,15}$")
    full_name: str = Field(min_length=2, max_length=120)
    designation: str = Field(min_length=2, max_length=60)


class ShopStaffRead(BaseModel):
    id: int
    user_id: int
    phone: str
    full_name: str
    designation: str


class SalesDayRead(BaseModel):
    date: str
    order_count: int
    gross_sales_paise: int
    commission_paise: int
    payout_estimate_paise: int


class ShopEarningsRead(BaseModel):
    period_days: int
    commission_percent: int
    delivered_orders: int
    gross_sales_paise: int
    commission_paise: int
    payout_estimate_paise: int
    daily_sales: list[SalesDayRead]


class NotificationRead(BaseModel):
    id: int
    title: str
    body: str
    is_read: bool
    created_at: datetime
    model_config = ConfigDict(from_attributes=True)
