from __future__ import annotations

from datetime import datetime
from typing import Annotated, Literal

from pydantic import (
    AfterValidator,
    BaseModel,
    ConfigDict,
    Field,
    HttpUrl,
    field_validator,
    model_validator,
)

from app.core.clock import as_utc
from app.models import Role, ShopCategory

# Always sent with a timezone so phones show the right local time.
UtcDatetime = Annotated[datetime, AfterValidator(as_utc)]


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
    is_sample: bool = False
    business_name: str | None = None
    gstin: str | None = None
    model_config = ConfigDict(from_attributes=True)


class TokenRead(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserRead


class NutritionFacts(BaseModel):
    """What the pack prints for 100 g, or 100 ml of a drink."""
    energy_kcal: float | None = Field(default=None, ge=0, le=950)
    sugar_g: float | None = Field(default=None, ge=0, le=100)
    saturated_fat_g: float | None = Field(default=None, ge=0, le=100)
    salt_g: float | None = Field(default=None, ge=0, le=100)
    fibre_g: float | None = Field(default=None, ge=0, le=100)
    protein_g: float | None = Field(default=None, ge=0, le=100)


class ProductRead(BaseModel):
    id: int
    shop_id: int
    name: str
    brand: str
    image_url: HttpUrl | None = None
    unit: str
    pack_size: str = ""
    nutrition: NutritionFacts | None = None
    price_paise: int
    mrp_paise: int
    stock_quantity: int
    is_available: bool
    is_sample: bool
    bulk_min_quantity: int | None = None
    bulk_price_paise: int | None = None
    model_config = ConfigDict(from_attributes=True)


class InventoryProductRead(ProductRead):
    low_stock_threshold: int
    expiry_date: str | None
    barcode: str | None
    gst_percent: int
    is_blocked: bool
    block_reason: str | None


class ProductCreate(BaseModel):
    name: str = Field(min_length=1, max_length=140)
    brand: str = Field(default="Local", max_length=80)
    image_url: HttpUrl | None = None
    unit: str = Field(min_length=1, max_length=24)
    pack_size: str = Field(default="", max_length=24)
    nutrition: NutritionFacts | None = None
    price_paise: int = Field(ge=0)
    mrp_paise: int = Field(ge=0)
    stock_quantity: int = Field(ge=0, le=1000000)
    low_stock_threshold: int = Field(default=5, ge=0, le=1000000)
    is_available: bool = True
    expiry_date: str | None = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    bulk_min_quantity: int | None = Field(default=None, gt=0, le=1000000)
    bulk_price_paise: int | None = Field(default=None, ge=0)
    barcode: str | None = Field(default=None, pattern=r"^[0-9A-Za-z\-]{4,32}$")
    gst_percent: int = Field(default=0, ge=0, le=40)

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
    brand_preference: str | None = None


class ParsedListResponse(BaseModel):
    items: list[ParsedListItemRead]


class ListTextInput(BaseModel):
    text: str = Field(min_length=1, max_length=10000)


class MatchItemInput(BaseModel):
    name: str = Field(min_length=1, max_length=140)
    # What the list reader understood, when it differs from the customer's words.
    search_name: str | None = Field(default=None, max_length=140)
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
    # "yours" is the brand the customer named, "best" the one customers like most.
    # "other" means this shop has neither. Empty when there is nothing to choose.
    brand_pick: Literal["best", "yours", "other"] | None = None
    # The brand to have, so "other" can say what is missing.
    wanted_brand: str | None = None
    brand_rating: float | None = None
    brand_rating_count: int = 0
    # Different people who got it delivered in the last 90 days.
    brand_buyers: int = 0
    # Used only to rank plans: what missing the wanted brand is worth.
    brand_gap_paise: int = 0


class ShopMatchRead(BaseModel):
    shop: ShopRead
    matched_items: int
    item_count: int
    completeness_percent: int
    subtotal_paise: int
    missing_items: list[str]
    lines: list[MatchLineRead]
    is_complete: bool
    delivery_fee_paise: int
    shop_contribution_paise: int
    total_paise: int
    eta_minutes: int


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
    delivery_fee_paise: int
    shop_contribution_paise: int
    total_paise: int
    eta_minutes: int
    extra_pickup_minutes: int


class MatchResponse(BaseModel):
    item_count: int
    best_shop: ShopMatchRead | None
    # The lowest price from up to three shops, with any brand the customer did not name.
    cheapest_split: SplitMatchRead | None
    # The best brands from up to three shops.
    best_brand_split: SplitMatchRead | None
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


class HealthRead(BaseModel):
    """A guide worked out from the pack numbers, not medical advice."""
    level: Literal["good", "okay", "limit"]
    nutrient: str
    amount: float
    rating: Literal["low", "medium", "high", "has"]
    per: Literal["100 g", "100 ml"]


class CatalogueItemRead(BaseModel):
    """One product card: the best shop's offer for a brand and pack size."""
    product: ProductRead
    aisle: str
    kind: str | None = None
    health: HealthRead | None = None
    shop_name: str
    distance_km: float
    is_open: bool
    opening_time: str
    eta_minutes: int
    shop_count: int


class AisleRead(BaseModel):
    key: str
    english: str
    hindi: str
    item_count: int


class CatalogueRailRead(BaseModel):
    key: Literal["deals", "healthy", "daily"]
    items: list[CatalogueItemRead]


class CatalogueHomeRead(BaseModel):
    aisles: list[AisleRead]
    rails: list[CatalogueRailRead]
    # The soonest delivery from an open shop, if any shop is open.
    fastest_minutes: int | None = None


class HealthierRead(BaseModel):
    item: CatalogueItemRead
    nutrient: str
    amount: float
    current_amount: float
    # False when it is another kind of item, such as makhana for chips.
    is_same_kind: bool


class ProductDetailRead(BaseModel):
    item: CatalogueItemRead
    other_brands: list[CatalogueItemRead]
    healthier: HealthierRead | None = None


class CartItemInput(BaseModel):
    product_id: int = Field(gt=0)
    quantity: int = Field(gt=0, le=10000)


class CartBulkInput(BaseModel):
    items: list[CartItemInput] = Field(min_length=1, max_length=50)


class DealShopRead(BaseModel):
    id: int
    name: str
    distance_km: float
    rating: float
    is_open: bool
    open_until: str
    item_count: int
    subtotal_paise: int


class DealSwapRead(BaseModel):
    """Another brand of the same item, because the shop does not sell the chosen one."""
    name: str
    from_brand: str
    to_brand: str


class DealLineRead(BaseModel):
    product_id: int
    shop_id: int
    name: str
    brand: str
    pack_size: str
    quantity: int
    paise: int
    # What it costs in the cart now, when the deal buys it from another shop.
    now_paise: int | None


class OtherShopRead(BaseModel):
    """What the same cart, in the same brands, costs at one other shop."""
    name: str
    total_paise: int
    eta_minutes: int


class CartDealRead(BaseModel):
    tags: list[Literal["best", "cheapest", "fastest", "one_shop"]]
    is_current: bool
    # No other way to buy the whole cart costs less.
    is_lowest_price: bool
    subtotal_paise: int
    # The same items at the price printed on the pack.
    mrp_paise: int
    delivery_fee_paise: int
    total_paise: int
    eta_minutes: int
    # Compared with the cart as it is now; negative when it costs more.
    saving_paise: int
    minutes_faster: int
    item_count: int
    missing_items: list[str]
    swaps: list[DealSwapRead]
    all_open: bool
    shops: list[DealShopRead]
    lines: list[DealLineRead]


class CartDealsRead(BaseModel):
    shops_compared: int
    current: CartDealRead | None
    # The recommended deal comes first.
    options: list[CartDealRead]
    # Other open shops that sell the whole cart: how many, and the cheapest few.
    other_shop_count: int
    other_shops: list[OtherShopRead]
    # What the dearest of them asks, so the app can show where a price stands.
    highest_other_paise: int | None


class CartQuantityInput(BaseModel):
    quantity: int = Field(gt=0, le=10000)


class CartItemRead(BaseModel):
    id: int
    product_id: int
    shop_id: int
    shop_name: str
    product_name: str
    brand: str
    image_url: HttpUrl | None = None
    unit: str
    pack_size: str = ""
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
    is_owner: bool = True
    owner_name: str = ""
    share_code: str | None = None
    member_count: int = 0
    items: list[SavedListReadItem]
    model_config = ConfigDict(from_attributes=True)


class SavedListUpdate(SavedListCreate):
    pass


class AdminShopRead(ShopRead):
    owner_name: str
    owner_phone: str
    gstin: str | None
    pan: str | None
    fssai_license: str | None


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
    created_at: UtcDatetime
    model_config = ConfigDict(from_attributes=True)


class OrderEventRead(BaseModel):
    status: str
    message: str
    created_at: UtcDatetime


class SubstituteRead(BaseModel):
    product_name: str
    brand: str = ""
    quantity: int
    unit: str
    unit_price_paise: int
    line_total_paise: int


class OrderItemRead(BaseModel):
    id: int | None = None
    product_id: int | None = None
    is_packed: bool = False
    substitute: SubstituteRead | None = None
    product_name: str
    brand: str = ""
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
    rider_name: str | None = None
    rider_phone: str | None = None
    invoice_number: str | None = None
    ready_by: UtcDatetime | None = None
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
    created_at: UtcDatetime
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
    prep_minutes: int
    latitude: float | None
    longitude: float | None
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
    prep_minutes: int | None = Field(default=None, ge=5, le=240)
    latitude: float | None = Field(default=None, ge=-90, le=90)
    longitude: float | None = Field(default=None, ge=-180, le=180)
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
    last_demand_at: UtcDatetime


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


class SalesPointRead(BaseModel):
    date: str
    sales_paise: int
    order_count: int


class TopItemRead(BaseModel):
    name: str
    quantity: float
    sales_paise: int


class PriceCheckRead(BaseModel):
    """An item that another nearby shop sells for less."""
    product: InventoryProductRead
    lowest_price_paise: int
    cheaper_shops: int


class RestockRead(BaseModel):
    product: InventoryProductRead
    sold_per_day: float
    # Null when the item has not sold lately.
    days_left: int | None
    suggested_quantity: int
    unit_cost_paise: int


class ExpiryOfferRead(BaseModel):
    product: InventoryProductRead
    days_left: int
    # Null once it has expired: it must come off the shelf.
    offer_price_paise: int | None


class ShopInsightsRead(BaseModel):
    sales: list[SalesPointRead]
    week_sales_paise: int
    last_week_sales_paise: int
    top_items: list[TopItemRead]
    customer_count: int
    repeat_customer_count: int
    compared_count: int
    lowest_price_count: int
    price_checks: list[PriceCheckRead]
    restock: list[RestockRead]
    expiry_offers: list[ExpiryOfferRead]
    credit_due_paise: int
    credit_customer_count: int


class PriceUpdate(BaseModel):
    price_paise: int = Field(gt=0, le=100_000_000)


class CreditAccountCreate(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    phone: str = Field(pattern=r"^\+91[6-9]\d{9}$")
    amount_paise: int = Field(gt=0, le=100_000_000)
    note: str = Field(default="", max_length=140)


class CreditEntryCreate(BaseModel):
    kind: Literal["given", "received"]
    amount_paise: int = Field(gt=0, le=100_000_000)
    note: str = Field(default="", max_length=140)


class CreditEntryRead(BaseModel):
    id: int
    amount_paise: int
    note: str
    created_at: UtcDatetime
    model_config = ConfigDict(from_attributes=True)


class CreditAccountRead(BaseModel):
    id: int
    name: str
    phone: str
    due_paise: int
    entries: list[CreditEntryRead]


class CreditBookRead(BaseModel):
    shop_name: str
    total_due_paise: int
    accounts: list[CreditAccountRead]


class RiderSummaryRead(BaseModel):
    today_deliveries: int
    week_deliveries: int
    today_cash_paise: int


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
    created_at: UtcDatetime
    received_at: UtcDatetime | None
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
    created_at: UtcDatetime
    model_config = ConfigDict(from_attributes=True)


class DeliveryRead(BaseModel):
    id: int
    checkout_id: int
    status: str
    shop_name: str
    shop_address: str
    delivery_area: str
    delivery_address: str | None
    customer_name: str | None
    customer_phone: str | None
    delivery_slot: str
    item_count: int
    items: list[OrderItemRead]
    cash_to_collect_paise: int
    created_at: UtcDatetime


class DeliveryStatusUpdate(BaseModel):
    status: Literal["picked_up", "delivered"]
    cash_collected: bool = False


class AdminOverviewRead(BaseModel):
    approved_shops: int
    pending_shops: int
    customers: int
    active_riders: int
    orders_by_status: dict[str, int]
    delivered_sales_paise: int
    commission_paise: int
    active_shops: int
    active_customers: int
    open_tickets: int


class AdminRiderRead(BaseModel):
    id: int
    phone: str
    full_name: str
    is_active: bool
    rider_code: str | None
    active_deliveries: int
    completed_deliveries: int


class _TrimmedInput(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)


class RiderCreate(_TrimmedInput):
    phone: str = Field(pattern=r"^\+91[0-9]{10}$")
    full_name: str = Field(min_length=2, max_length=120)


class RiderActiveUpdate(BaseModel):
    is_active: bool


class UserUpdate(_TrimmedInput):
    full_name: str = Field(min_length=2, max_length=120)
    business_name: str | None = Field(default=None, max_length=140)
    gstin: str | None = Field(default=None, pattern=r"^([0-9]{2}[0-9A-Z]{13})?$")


class ShopRegistration(_TrimmedInput):
    owner_name: str = Field(min_length=2, max_length=120)
    name: str = Field(min_length=2, max_length=140)
    category: ShopCategory
    address: str = Field(min_length=4, max_length=240)
    description: str = Field(default="", max_length=2000)
    opening_time: str = Field(default="09:00", pattern=r"^([01]\d|2[0-3]):[0-5]\d$")
    closing_time: str = Field(default="21:00", pattern=r"^([01]\d|2[0-3]):[0-5]\d$")
    # A shop gives its GST number, or its PAN if it isn't registered for GST.
    gstin: str | None = Field(default=None, max_length=15)
    pan: str | None = Field(default=None, max_length=10)
    fssai_license: str | None = Field(default=None, max_length=20)


class RiderRegistration(_TrimmedInput):
    rider_id: str = Field(min_length=4, max_length=16)


class RiderInviteRead(BaseModel):
    id: int
    phone: str
    full_name: str
    rider_code: str
    model_config = ConfigDict(from_attributes=True)


class ReviewInput(_TrimmedInput):
    rating: int = Field(ge=1, le=5)
    comment: str = Field(default="", max_length=1000)


class BrandRatingInput(BaseModel):
    rating: int = Field(ge=1, le=5)


class ReviewRead(BaseModel):
    id: int
    customer_name: str
    rating: int
    comment: str
    is_sample: bool


class TrackingStopRead(BaseModel):
    order_id: int
    shop_name: str
    shop_address: str
    status: str
    is_late: bool
    leg_km: float | None
    leg_minutes: int | None
    confirmed_at: UtcDatetime | None
    ready_at: UtcDatetime | None
    ready_estimate: UtcDatetime | None
    rider_arrives_at: UtcDatetime | None
    wait_minutes: int
    pickup_estimate: UtcDatetime | None
    picked_up_at: UtcDatetime | None


class TrackingRead(BaseModel):
    checkout_id: int
    status: str
    is_waiting_for_shops: bool
    is_delayed: bool
    rider_name: str | None
    stops: list[TrackingStopRead]
    home_leg_km: float
    home_leg_minutes: int
    total_km: float
    total_pickup_minutes: int
    all_picked_at: UtcDatetime | None
    delivery_eta: UtcDatetime | None
    delivered_at: UtcDatetime | None


class RiderRouteRead(BaseModel):
    tracking: TrackingRead
    delivery_address: str
    delivery_area: str


class SubstitutionProposal(BaseModel):
    product_id: int = Field(gt=0)
    quantity: int = Field(gt=0, le=10000)


class SubstitutionAnswer(BaseModel):
    accept: bool


class PackedUpdate(BaseModel):
    is_packed: bool


class PaymentOrderRead(BaseModel):
    provider: str
    amount_paise: int
    key_id: str | None = None
    provider_order_id: str | None = None


class PaymentVerify(BaseModel):
    provider_order_id: str = Field(min_length=1, max_length=80)
    payment_id: str = Field(min_length=1, max_length=80)
    signature: str = Field(min_length=1, max_length=200)


class ReorderRead(BaseModel):
    added_items: int
    skipped_items: list[str]


class InvoiceLinkRead(BaseModel):
    path: str
    expires_in_seconds: int


class JoinListInput(_TrimmedInput):
    code: str = Field(min_length=6, max_length=12)


class ShareCodeRead(BaseModel):
    share_code: str


class ReferralCouponRead(BaseModel):
    code: str
    discount_percent: int
    max_discount_paise: int
    minimum_subtotal_paise: int
    is_used: bool


class ReferralRead(BaseModel):
    code: str
    invited_count: int
    has_used_code: bool
    coupons: list[ReferralCouponRead]


class ReferralApply(_TrimmedInput):
    code: str = Field(min_length=4, max_length=12)


class TicketCreate(_TrimmedInput):
    kind: Literal["missing_item", "damaged_item", "late_delivery", "payment", "other"]
    message: str = Field(min_length=5, max_length=2000)
    checkout_id: int | None = Field(default=None, gt=0)


class TicketRead(BaseModel):
    id: int
    kind: str
    message: str
    status: str
    reply: str
    refund_paise: int
    checkout_id: int | None
    created_at: UtcDatetime
    resolved_at: UtcDatetime | None
    model_config = ConfigDict(from_attributes=True)


class AdminTicketRead(TicketRead):
    customer_name: str
    customer_phone: str
    refundable_paise: int


class TicketDecision(_TrimmedInput):
    decision: Literal["resolve", "reject"]
    reply: str = Field(min_length=2, max_length=2000)
    refund_paise: int = Field(default=0, ge=0)

    @model_validator(mode="after")
    def refund_only_when_resolved(self):
        if self.decision == "reject" and self.refund_paise:
            raise ValueError("A rejected request cannot include a refund.")
        return self


class QuoteItemInput(_TrimmedInput):
    name: str = Field(min_length=1, max_length=140)
    quantity: int = Field(default=1, gt=0, le=10000)
    unit: str | None = Field(default=None, max_length=24)


class QuoteCreate(BaseModel):
    shop_id: int = Field(gt=0)
    items: list[QuoteItemInput] = Field(min_length=1, max_length=50)


class QuoteReply(_TrimmedInput):
    """Either pick a stocked product, enter a new one, or decline."""
    decline: bool = False
    product_id: int | None = Field(default=None, gt=0)
    unit: str | None = Field(default=None, min_length=1, max_length=24)
    price_paise: int | None = Field(default=None, gt=0, le=100_000_000)

    @model_validator(mode="after")
    def require_one_answer(self):
        has_price = self.price_paise is not None and self.unit is not None
        if [self.decline, self.product_id is not None, has_price].count(True) != 1:
            raise ValueError("Choose a product, enter a price and unit, or decline.")
        return self


class QuoteRead(BaseModel):
    id: int
    shop_id: int
    shop_name: str
    name: str
    quantity: int
    unit: str | None
    status: str
    product: ProductRead | None
    created_at: UtcDatetime


class StockTextRow(BaseModel):
    name: str
    quantity: int
    unit: str | None
    product_id: int | None
    product_name: str | None


class StockTextRead(BaseModel):
    rows: list[StockTextRow]


class StockAddition(BaseModel):
    product_id: int = Field(gt=0)
    quantity: int = Field(gt=0, le=1000000)


class StockAdditions(BaseModel):
    items: list[StockAddition] = Field(min_length=1, max_length=100)


class AdminProductRead(BaseModel):
    id: int
    name: str
    brand: str
    unit: str
    price_paise: int
    shop_name: str
    is_available: bool
    is_blocked: bool
    block_reason: str | None


class ProductModeration(_TrimmedInput):
    is_blocked: bool
    reason: str = Field(default="", max_length=240)

    @model_validator(mode="after")
    def reason_when_blocking(self):
        if self.is_blocked and len(self.reason) < 3:
            raise ValueError("Tell the shop why this item is being hidden.")
        return self


class AdminOrderRead(BaseModel):
    checkout_id: int
    status: str
    area: str
    total_paise: int
    shops: list[str]
    order_statuses: list[str]
    rider_id: int | None
    rider_name: str | None
    is_late: bool
    can_assign: bool
    created_at: UtcDatetime


class RiderAssignment(BaseModel):
    rider_id: int = Field(gt=0)


class DeviceTokenInput(BaseModel):
    token: str = Field(min_length=20, max_length=400)
    platform: Literal["android", "ios", "web"]


class AppConfigRead(BaseModel):
    is_development: bool
    payment_provider: str
    push_enabled: bool
    maps_enabled: bool
