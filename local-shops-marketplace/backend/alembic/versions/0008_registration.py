"""Add rider IDs that an admin issues and a rider registers with.

Revision ID: 0008_registration
Revises: 0007_marketplace_features
"""
from alembic import op
import sqlalchemy as sa

revision = "0008_registration"
down_revision = "0007_marketplace_features"
branch_labels = None
depends_on = None


def upgrade() -> None:
    with op.batch_alter_table("users") as batch:
        batch.add_column(sa.Column("rider_code", sa.String(12)))
        batch.create_unique_constraint("uq_users_rider_code", ["rider_code"])
    op.create_table(
        "rider_invites",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("phone", sa.String(16), nullable=False, unique=True),
        sa.Column("full_name", sa.String(120), nullable=False),
        sa.Column("rider_code", sa.String(12), nullable=False, unique=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )


def downgrade() -> None:
    op.drop_table("rider_invites")
    with op.batch_alter_table("users") as batch:
        batch.drop_constraint("uq_users_rider_code", type_="unique")
        batch.drop_column("rider_code")
