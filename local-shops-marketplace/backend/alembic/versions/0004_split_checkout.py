"""Persist split checkouts, payments, and order timelines.

Revision ID: 0004_split_checkout
Revises: 0003_product_photos
"""
from alembic import op
import sqlalchemy as sa

revision = "0004_split_checkout"
down_revision = "0003_product_photos"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "checkouts",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("customer_id", sa.Integer(), nullable=False),
        sa.Column("address_id", sa.Integer(), nullable=True),
        sa.Column("address_label", sa.String(length=40), nullable=False),
        sa.Column("address_line", sa.String(length=240), nullable=False),
        sa.Column("address_area", sa.String(length=120), nullable=False),
        sa.Column("delivery_slot", sa.String(length=40), nullable=False),
        sa.Column("payment_method", sa.String(length=16), nullable=False),
        sa.Column("status", sa.String(length=32), nullable=False),
        sa.Column("coupon_code", sa.String(length=40), nullable=True),
        sa.Column("subtotal_paise", sa.Integer(), nullable=False),
        sa.Column("discount_paise", sa.Integer(), nullable=False),
        sa.Column("customer_delivery_fee_paise", sa.Integer(), nullable=False),
        sa.Column("shop_contribution_paise", sa.Integer(), nullable=False),
        sa.Column("total_paise", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.CheckConstraint(
            "subtotal_paise >= 0 AND discount_paise >= 0 AND "
            "customer_delivery_fee_paise >= 0 AND shop_contribution_paise >= 0 "
            "AND total_paise >= 0",
            name="ck_checkouts_amounts_nonnegative",
        ),
        sa.ForeignKeyConstraint(["address_id"], ["addresses.id"], ondelete="SET NULL"),
        sa.ForeignKeyConstraint(["customer_id"], ["users.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_checkouts_customer_id", "checkouts", ["customer_id"])
    op.create_index("ix_checkouts_status", "checkouts", ["status"])

    with op.batch_alter_table("orders") as batch:
        batch.add_column(sa.Column("checkout_id", sa.Integer(), nullable=True))
        batch.create_foreign_key(
            "fk_orders_checkout_id_checkouts",
            "checkouts",
            ["checkout_id"],
            ["id"],
            ondelete="CASCADE",
        )
        batch.add_column(sa.Column("shop_id", sa.Integer(), nullable=True))
        batch.create_foreign_key(
            "fk_orders_shop_id_shops", "shops", ["shop_id"], ["id"]
        )
    op.add_column("orders", sa.Column("shop_delivery_contribution_paise", sa.Integer(), nullable=False, server_default="0"))
    op.add_column("orders", sa.Column("discount_paise", sa.Integer(), nullable=False, server_default="0"))
    op.add_column("orders", sa.Column("rejection_reason", sa.String(length=240), nullable=True))
    op.create_index("ix_orders_checkout_id", "orders", ["checkout_id"])
    op.create_index("ix_orders_shop_id", "orders", ["shop_id"])

    op.add_column("order_items", sa.Column("stock_deducted", sa.Boolean(), nullable=False, server_default=sa.false()))
    op.create_table(
        "order_events",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("order_id", sa.Integer(), nullable=False),
        sa.Column("status", sa.String(length=24), nullable=False),
        sa.Column("message", sa.String(length=240), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.ForeignKeyConstraint(["order_id"], ["orders.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_order_events_order_id", "order_events", ["order_id"])
    op.create_table(
        "payments",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("checkout_id", sa.Integer(), nullable=False),
        sa.Column("method", sa.String(length=16), nullable=False),
        sa.Column("provider", sa.String(length=24), nullable=False),
        sa.Column("status", sa.String(length=24), nullable=False),
        sa.Column("amount_paise", sa.Integer(), nullable=False),
        sa.Column("transaction_ref", sa.String(length=80), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.CheckConstraint("amount_paise >= 0", name="ck_payments_amount_nonnegative"),
        sa.ForeignKeyConstraint(["checkout_id"], ["checkouts.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("checkout_id"),
    )
    op.create_index("ix_payments_checkout_id", "payments", ["checkout_id"])
    op.create_table(
        "coupons",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("code", sa.String(length=40), nullable=False),
        sa.Column("discount_percent", sa.Integer(), nullable=False),
        sa.Column("max_discount_paise", sa.Integer(), nullable=False),
        sa.Column("minimum_subtotal_paise", sa.Integer(), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("is_sample", sa.Boolean(), nullable=False),
        sa.CheckConstraint("discount_percent > 0 AND discount_percent <= 100", name="ck_coupons_percent"),
        sa.CheckConstraint(
            "max_discount_paise >= 0 AND minimum_subtotal_paise >= 0",
            name="ck_coupons_amounts",
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("code"),
    )
    op.create_index("ix_coupons_code", "coupons", ["code"])


def downgrade() -> None:
    op.drop_index("ix_coupons_code", table_name="coupons")
    op.drop_table("coupons")
    op.drop_index("ix_payments_checkout_id", table_name="payments")
    op.drop_table("payments")
    op.drop_index("ix_order_events_order_id", table_name="order_events")
    op.drop_table("order_events")
    op.drop_column("order_items", "stock_deducted")
    op.drop_index("ix_orders_shop_id", table_name="orders")
    op.drop_index("ix_orders_checkout_id", table_name="orders")
    op.drop_column("orders", "rejection_reason")
    op.drop_column("orders", "discount_paise")
    op.drop_column("orders", "shop_delivery_contribution_paise")
    with op.batch_alter_table("orders") as batch:
        batch.drop_constraint("fk_orders_shop_id_shops", type_="foreignkey")
        batch.drop_constraint("fk_orders_checkout_id_checkouts", type_="foreignkey")
        batch.drop_column("shop_id")
        batch.drop_column("checkout_id")
    op.drop_index("ix_checkouts_status", table_name="checkouts")
    op.drop_index("ix_checkouts_customer_id", table_name="checkouts")
    op.drop_table("checkouts")
