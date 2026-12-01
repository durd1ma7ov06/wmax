"""add self_patient_id to accounts

Revision ID: account_self_patient_id
Revises: durable_alert_sos_delivery
Create Date: 2026-11-09 12:00:00.000000
"""
from __future__ import annotations

from typing import Sequence, Union

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = "account_self_patient_id"
down_revision: Union[str, Sequence[str], None] = "durable_alert_sos_delivery"
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column(
        "accounts",
        sa.Column(
            "self_patient_id",
            postgresql.UUID(as_uuid=True),
            sa.ForeignKey("patients.id", ondelete="SET NULL"),
            nullable=True,
        ),
    )
    op.create_index(
        "idx_accounts_self_patient_id",
        "accounts",
        ["self_patient_id"],
        postgresql_where=sa.text("self_patient_id IS NOT NULL"),
    )


def downgrade() -> None:
    op.drop_index("idx_accounts_self_patient_id", table_name="accounts")
    op.drop_column("accounts", "self_patient_id")
