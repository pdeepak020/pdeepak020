"""Add rider assignment and one-review-per-customer rules.

Revision ID: 0006_delivery_and_reviews
Revises: 0005_shopkeeper_workspace
"""
from alembic import op
import sqlalchemy as sa

revision = "0006_delivery_and_reviews"
down_revision = "0005_shopkeeper_workspace"
branch_labels = None
depends_on = None


def upgrade() -> None:
    with op.batch_alter_table("orders") as batch:
        batch.add_column(sa.Column("rider_id", sa.Integer(), nullable=True))
        batch.create_foreign_key("fk_orders_rider_id_users", "users", ["rider_id"], ["id"])
        batch.create_index("ix_orders_rider_id", ["rider_id"])
    # Keep only the newest review for each customer and shop before enforcing it.
    op.execute(
        "DELETE FROM reviews WHERE id NOT IN "
        "(SELECT keep_id FROM (SELECT MAX(id) AS keep_id FROM reviews "
        "GROUP BY shop_id, customer_id) AS newest)"
    )
    with op.batch_alter_table("reviews") as batch:
        batch.create_unique_constraint("uq_review_shop_customer", ["shop_id", "customer_id"])


def downgrade() -> None:
    with op.batch_alter_table("reviews") as batch:
        batch.drop_constraint("uq_review_shop_customer", type_="unique")
    with op.batch_alter_table("orders") as batch:
        batch.drop_index("ix_orders_rider_id")
        batch.drop_constraint("fk_orders_rider_id_users", type_="foreignkey")
        batch.drop_column("rider_id")
