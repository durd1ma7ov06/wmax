from __future__ import annotations

import uuid
from typing import Any

from fastapi import APIRouter, Depends, Query
from sqlalchemy import exists, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.deps import CurrentUser, get_current_principal
from app.auth.scope import assert_patient_access
from app.core.db import get_session
from app.models import PatientMembership
from app.models.alert import Alert
from app.schemas.common import AlertLevel

router = APIRouter(prefix="/api/v1/alerts", tags=["alerts"])


@router.get("", summary="List clinical alerts with optional filters")
async def list_alerts(
    patient_id: uuid.UUID | None = Query(None),
    level: AlertLevel | None = Query(None),
    limit: int = Query(100, ge=1, le=100),
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(get_current_principal),
) -> list[dict[str, Any]]:
    stmt = select(Alert).order_by(Alert.ts.desc()).limit(limit)

    if current_user.role == "patient":
        stmt = stmt.where(Alert.patient_id == current_user.id)
    elif current_user.role == "relative":
        allowed_ids = current_user.patient_ids
        if patient_id is not None:
            await assert_patient_access(session, current_user, patient_id)
            stmt = stmt.where(Alert.patient_id == patient_id)
        else:
            stmt = stmt.where(Alert.patient_id.in_(allowed_ids))
    else:
        stmt = stmt.where(
            exists().where(
                PatientMembership.patient_id == Alert.patient_id,
                PatientMembership.tenant_id.in_(current_user.tenant_ids),
                PatientMembership.revoked_at.is_(None),
            )
        )
        if patient_id is not None:
            stmt = stmt.where(Alert.patient_id == patient_id)

    if level is not None:
        stmt = stmt.where(Alert.level == level)
    res = await session.execute(stmt)
    return [
        {
            "id": item.id,
            "patient_id": str(item.patient_id),
            "ts": item.ts.isoformat(),
            "level": item.level,
            "composite_score": item.composite_score,
            "triggered_params": item.triggered_params,
            "anomaly_score": item.anomaly_score,
            "reason": item.reason,
            "data_quality": item.data_quality,
        }
        for item in res.scalars().all()
    ]
