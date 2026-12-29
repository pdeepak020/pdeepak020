"""Add tracking, substitutions, quotes, sharing, support, invoices and provider fields.

Revision ID: 0007_marketplace_features
Revises: 0006_delivery_and_reviews
"""
from alembic import op
import sqlalchemy as sa

revision = "0007_marketplace_features"
down_revision = "0006_delivery_and_reviews"
branch_labels = None
depends_on = None


def _when() -> sa.DateTime:
    return sa.DateTime(timezone=True)


# table -> (columns, foreign keys (name, column, target), indexes (column, unique))
_CHANGES = {
    "users": (
        lambda: [
            sa.Column("business_name", sa.String(140)),
            sa.Column("gstin", sa.String(15)),
            sa.Column("referral_code", sa.String(12)),
            sa.Column("referred_by_id", sa.Integer()),
        ],
        [("fk_users_referred_by_id", "referred_by_id", "users")],
        ["referred_by_id"],
        ["referral_code"],
    ),
    "shops": (
        lambda: [
            sa.Column("latitude", sa.Float()),
            sa.Column("longitude", sa.Float()),
            sa.Column("prep_minutes", sa.Integer(), nullable=False, server_default="15"),
            sa.Column("invoice_counter", sa.Integer(), nullable=False, server_default="0"),
        ],
        [], [], [],
    ),
    "products": (
        lambda: [
            sa.Column("barcode", sa.String(32)),
            sa.Column("gst_percent", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("is_blocked", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("block_reason", sa.String(240)),
            sa.Column("stock_updated_at", _when()),
        ],
        [], ["barcode"], [],
    ),
    "saved_lists": (
        lambda: [sa.Column("share_code", sa.String(12))], [], [], ["share_code"],
    ),
    "orders": (
        lambda: [
            sa.Column("ready_by", _when()),
            sa.Column("delay_notified_at", _when()),
            sa.Column("invoice_number", sa.String(24)),
            sa.Column("invoiced_at", _when()),
        ],
        [], [], ["invoice_number"],
    ),
    "order_items": (
        lambda: [
            sa.Column("gst_percent", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("is_packed", sa.Boolean(), nullable=False, server_default=sa.false()),
            sa.Column("substitute_product_id", sa.Integer()),
            sa.Column("substitute_quantity", sa.Integer()),
            sa.Column("substitute_price_paise", sa.Integer()),
        ],
        [("fk_order_items_substitute_product_id", "substitute_product_id", "products")],
        [], [],
    ),
    "payments": (
        lambda: [
            sa.Column("provider_order_id", sa.String(80)),
            sa.Column("refunded_paise", sa.Integer(), nullable=False, server_default="0"),
        ],
        [], ["provider_order_id"], [],
    ),
    "coupons": (
        lambda: [
            sa.Column("user_id", sa.Integer()),
            sa.Column("max_uses", sa.Integer()),
            sa.Column("used_count", sa.Integer(), nullable=False, server_default="0"),
        ],
        [("fk_coupons_user_id", "user_id", "users")],
        ["user_id"], [],
    ),
    "notifications": (lambda: [sa.Column("pushed_at", _when())], [], [], []),
}


def _fk(name: str, target: str, ondelete: str = "CASCADE", nullable: bool = False) -> sa.Column:
    return sa.Column(
        name, sa.Integer(), sa.ForeignKey(f"{target}.id", ondelete=ondelete), nullable=nullable
    )


def upgrade() -> None:
    for table, (columns, foreign_keys, indexes, uniques) in _CHANGES.items():
        with op.batch_alter_table(table) as batch:
            for column in columns():
                batch.add_column(column)
            for name, column, target in foreign_keys:
                batch.create_foreign_key(name, target, [column], ["id"])
            for column in uniques:
                batch.create_unique_constraint(f"uq_{table}_{column}", [column])
        for column in indexes:
            op.create_index(f"ix_{table}_{column}", table, [column])
    # Notices from before push existed must not all be sent at once later.
    op.execute("UPDATE notifications SET pushed_at = created_at")

    op.create_table(
        "saved_list_members",
        sa.Column("id", sa.Integer(), primary_key=True),
        _fk("saved_list_id", "saved_lists"),
        _fk("user_id", "users"),
        sa.UniqueConstraint("saved_list_id", "user_id", name="uq_saved_list_member"),
    )
    op.create_table(
        "device_tokens",
        sa.Column("id", sa.Integer(), primary_key=True),
        _fk("user_id", "users"),
        sa.Column("token", sa.String(400), nullable=False, unique=True),
        sa.Column("platform", sa.String(16), nullable=False),
        sa.Column("created_at", _when(), nullable=False),
    )
    op.create_table(
        "favourite_shops",
        sa.Column("id", sa.Integer(), primary_key=True),
        _fk("user_id", "users"),
        _fk("shop_id", "shops"),
        sa.UniqueConstraint("user_id", "shop_id", name="uq_favourite_shop"),
    )
    op.create_table(
        "quote_requests",
        sa.Column("id", sa.Integer(), primary_key=True),
        _fk("customer_id", "users"),
        _fk("shop_id", "shops"),
        sa.Column("name", sa.String(140), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("unit", sa.String(24)),
        sa.Column("status", sa.String(16), nullable=False),
        _fk("product_id", "products", "SET NULL", nullable=True),
        sa.Column("created_at", _when(), nullable=False),
    )
    op.create_table(
        "support_tickets",
        sa.Column("id", sa.Integer(), primary_key=True),
        _fk("user_id", "users"),
        _fk("checkout_id", "checkouts", nullable=True),
        sa.Column("kind", sa.String(24), nullable=False),
        sa.Column("message", sa.Text(), nullable=False),
        sa.Column("status", sa.String(16), nullable=False),
        sa.Column("reply", sa.Text(), nullable=False),
        sa.Column("refund_paise", sa.Integer(), nullable=False),
        sa.Column("created_at", _when(), nullable=False),
        sa.Column("resolved_at", _when()),
        sa.CheckConstraint("refund_paise >= 0", name="ck_support_tickets_refund"),
    )
    for table, column in _NEW_INDEXES:
        op.create_index(f"ix_{table}_{column}", table, [column])


_NEW_INDEXES = [
    ("saved_list_members", "saved_list_id"), ("saved_list_members", "user_id"),
    ("device_tokens", "user_id"),
    ("favourite_shops", "user_id"), ("favourite_shops", "shop_id"),
    ("quote_requests", "customer_id"), ("quote_requests", "shop_id"),
    ("quote_requests", "status"),
    ("support_tickets", "user_id"), ("support_tickets", "checkout_id"),
    ("support_tickets", "status"),
]


def downgrade() -> None:
    for table in (
        "support_tickets", "quote_requests", "favourite_shops", "device_tokens",
        "saved_list_members",
    ):
        op.drop_table(table)
    for table, (columns, foreign_keys, indexes, uniques) in reversed(_CHANGES.items()):
        for column in indexes:
            op.drop_index(f"ix_{table}_{column}", table_name=table)
        with op.batch_alter_table(table) as batch:
            for name, _, _ in foreign_keys:
                batch.drop_constraint(name, type_="foreignkey")
            for column in uniques:
                batch.drop_constraint(f"uq_{table}_{column}", type_="unique")
            for column in columns():
                batch.drop_column(column.name)
