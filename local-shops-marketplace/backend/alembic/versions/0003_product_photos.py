"""Add optional product photo URLs.

Revision ID: 0003_product_photos
Revises: 0002_cart
"""
from alembic import op
import sqlalchemy as sa

revision = "0003_product_photos"
down_revision = "0002_cart"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("products", sa.Column("image_url", sa.String(length=500), nullable=True))


def downgrade() -> None:
    op.drop_column("products", "image_url")
