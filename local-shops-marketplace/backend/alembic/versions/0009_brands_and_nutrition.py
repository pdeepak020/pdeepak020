"""Let a shop stock several brands of one item, and store pack size and nutrition.

Revision ID: 0009_brands_and_nutrition
Revises: 0008_registration
"""
from alembic import op
import sqlalchemy as sa

revision = "0009_brands_and_nutrition"
down_revision = "0008_registration"
branch_labels = None
depends_on = None


def upgrade() -> None:
    with op.batch_alter_table("products") as batch:
        batch.add_column(sa.Column("pack_size", sa.String(24), nullable=False, server_default=""))
        batch.add_column(sa.Column("nutrition", sa.JSON()))
        batch.drop_constraint("uq_shop_product_unit", type_="unique")
        batch.create_unique_constraint(
            "uq_shop_product_pack", ["shop_id", "name", "brand", "unit", "pack_size"]
        )


def downgrade() -> None:
    # Fails if a shop already stocks two brands of one item: remove one of them first.
    with op.batch_alter_table("products") as batch:
        batch.drop_constraint("uq_shop_product_pack", type_="unique")
        batch.create_unique_constraint("uq_shop_product_unit", ["shop_id", "name", "unit"])
        batch.drop_column("nutrition")
        batch.drop_column("pack_size")
