"""Let shops keep a credit book for their regular customers.

Revision ID: 0010_credit_book
Revises: 0009_brands_and_nutrition
"""
from alembic import op
import sqlalchemy as sa

revision = "0010_credit_book"
down_revision = "0009_brands_and_nutrition"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "credit_accounts",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("shop_id", sa.Integer(), sa.ForeignKey("shops.id", ondelete="CASCADE"), nullable=False),
        sa.Column("name", sa.String(120), nullable=False),
        sa.Column("phone", sa.String(16), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.UniqueConstraint("shop_id", "phone", name="uq_credit_account_phone"),
    )
    op.create_index("ix_credit_accounts_shop_id", "credit_accounts", ["shop_id"])
    op.create_table(
        "credit_entries",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column(
            "account_id", sa.Integer(), sa.ForeignKey("credit_accounts.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("amount_paise", sa.Integer(), nullable=False),
        sa.Column("note", sa.String(140), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint("amount_paise <> 0", name="ck_credit_entries_amount"),
    )
    op.create_index("ix_credit_entries_account_id", "credit_entries", ["account_id"])


def downgrade() -> None:
    op.drop_table("credit_entries")
    op.drop_table("credit_accounts")
