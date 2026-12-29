"""Rate brands, and keep the brand of every ordered item.

Revision ID: 0011_brand_ratings
Revises: 0010_credit_book
"""
from alembic import op
import sqlalchemy as sa

revision = "0011_brand_ratings"
down_revision = "0010_credit_book"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "order_items", sa.Column("brand", sa.String(80), nullable=False, server_default="")
    )
    op.execute(
        "UPDATE order_items SET brand = COALESCE("
        "(SELECT products.brand FROM products WHERE products.id = order_items.product_id), '')"
    )
    op.create_table(
        "brand_ratings",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("customer_id", sa.Integer(), sa.ForeignKey("users.id"), nullable=False),
        sa.Column("item_name", sa.String(140), nullable=False),
        sa.Column("brand", sa.String(80), nullable=False),
        sa.Column("rating", sa.Integer(), nullable=False),
        sa.Column("is_sample", sa.Boolean(), nullable=False),
        sa.UniqueConstraint("customer_id", "item_name", "brand", name="uq_brand_rating_customer"),
        sa.CheckConstraint("rating BETWEEN 1 AND 5", name="ck_brand_ratings_rating"),
    )
    op.create_index("ix_brand_ratings_item_name", "brand_ratings", ["item_name"])


def downgrade() -> None:
    op.drop_table("brand_ratings")
    op.drop_column("order_items", "brand")
