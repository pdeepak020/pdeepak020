"""Add shop operations, purchasing, and demand insights.

Revision ID: 0005_shopkeeper_workspace
Revises: 0004_split_checkout
"""
from alembic import op
import sqlalchemy as sa

revision = "0005_shopkeeper_workspace"
down_revision = "0004_split_checkout"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "shops",
        sa.Column("delivery_radius_km", sa.Float(), nullable=False, server_default="3.0"),
    )
    op.add_column("shops", sa.Column("gstin", sa.String(length=15), nullable=True))
    op.add_column("shops", sa.Column("pan", sa.String(length=10), nullable=True))
    op.add_column("shops", sa.Column("fssai_license", sa.String(length=20), nullable=True))
    op.add_column("shops", sa.Column("bank_ifsc", sa.String(length=11), nullable=True))
    op.add_column(
        "shops",
        sa.Column("account_holder_name", sa.String(length=120), nullable=True),
    )
    with op.batch_alter_table("shop_staff") as batch:
        batch.create_unique_constraint(
            "uq_shop_staff_member",
            ["shop_id", "user_id"],
        )

    op.create_table(
        "purchase_orders",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("shop_id", sa.Integer(), nullable=False),
        sa.Column("supplier_id", sa.Integer(), nullable=False),
        sa.Column("status", sa.String(length=16), nullable=False, server_default="pending"),
        sa.Column("total_paise", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column("received_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(["shop_id"], ["shops.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["supplier_id"], ["suppliers.id"]),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_purchase_orders_shop_id", "purchase_orders", ["shop_id"])
    op.create_index("ix_purchase_orders_supplier_id", "purchase_orders", ["supplier_id"])
    op.create_index("ix_purchase_orders_status", "purchase_orders", ["status"])

    op.create_table(
        "purchase_order_items",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("purchase_order_id", sa.Integer(), nullable=False),
        sa.Column("product_id", sa.Integer(), nullable=False),
        sa.Column("product_name", sa.String(length=140), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False),
        sa.Column("received_quantity", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("unit", sa.String(length=24), nullable=False),
        sa.Column("unit_cost_paise", sa.Integer(), nullable=False),
        sa.CheckConstraint(
            "quantity > 0 AND received_quantity >= 0 AND received_quantity <= quantity",
            name="ck_purchase_order_items_quantity",
        ),
        sa.CheckConstraint("unit_cost_paise >= 0", name="ck_purchase_order_items_cost"),
        sa.ForeignKeyConstraint(["product_id"], ["products.id"]),
        sa.ForeignKeyConstraint(
            ["purchase_order_id"],
            ["purchase_orders.id"],
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(
        "ix_purchase_order_items_purchase_order_id",
        "purchase_order_items",
        ["purchase_order_id"],
    )
    op.create_index(
        "ix_purchase_order_items_product_id",
        "purchase_order_items",
        ["product_id"],
    )

    op.create_table(
        "missed_demands",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("shop_id", sa.Integer(), nullable=False),
        sa.Column("normalized_name", sa.String(length=140), nullable=False),
        sa.Column("display_name", sa.String(length=140), nullable=False),
        sa.Column("demand_count", sa.Integer(), nullable=False, server_default="1"),
        sa.Column("last_demand_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column("is_sample", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.CheckConstraint("demand_count > 0", name="ck_missed_demands_count"),
        sa.ForeignKeyConstraint(["shop_id"], ["shops.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("shop_id", "normalized_name", name="uq_shop_missed_demand"),
    )
    op.create_index("ix_missed_demands_shop_id", "missed_demands", ["shop_id"])


def downgrade() -> None:
    op.drop_index("ix_missed_demands_shop_id", table_name="missed_demands")
    op.drop_table("missed_demands")
    op.drop_index(
        "ix_purchase_order_items_product_id",
        table_name="purchase_order_items",
    )
    op.drop_index(
        "ix_purchase_order_items_purchase_order_id",
        table_name="purchase_order_items",
    )
    op.drop_table("purchase_order_items")
    op.drop_index("ix_purchase_orders_status", table_name="purchase_orders")
    op.drop_index("ix_purchase_orders_supplier_id", table_name="purchase_orders")
    op.drop_index("ix_purchase_orders_shop_id", table_name="purchase_orders")
    op.drop_table("purchase_orders")
    with op.batch_alter_table("shop_staff") as batch:
        batch.drop_constraint("uq_shop_staff_member", type_="unique")
    op.drop_column("shops", "account_holder_name")
    op.drop_column("shops", "bank_ifsc")
    op.drop_column("shops", "fssai_license")
    op.drop_column("shops", "pan")
    op.drop_column("shops", "gstin")
    op.drop_column("shops", "delivery_radius_km")
