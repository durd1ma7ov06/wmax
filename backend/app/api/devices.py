from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.deps import CurrentUser, get_current_principal, require_clinician
from app.schemas.common import CLINICIAN_ROLES
from app.core.db import get_session
from app.core.exceptions import ForbiddenException, ValidationException
from app.services.device_service import DeviceService

router = APIRouter(prefix="/api/v1/devices", tags=["devices"])


class DeviceCreateRequest(BaseModel):
    tenant_id: uuid.UUID | None = None
    serial_number: str = Field(..., description="Serial or IMEI of smart watch / band")
    model_name: str = Field(..., description="E.g. Galaxy Watch 5, Xiaomi Watch 2, Medical Band")
    tier: Literal["tier1_wearos", "tier2_wearos_budget", "tier3_ble_band"] = "tier1_wearos"
    ownership: str = Field("owned", description="owned | leased | patient_owned")
    battery_health_pct: int = Field(100, ge=0, le=100)


class DeviceAssignRequest(BaseModel):
    patient_id: uuid.UUID
    deposit_uzs: int = Field(500_000, ge=0, description="Refundable security deposit")
    rental_uzs_month: int = Field(180_000, ge=0, description="Monthly rental fee")


class DeviceReturnRequest(BaseModel):
    battery_health_pct: int | None = Field(None, ge=0, le=100)
    return_notes: str | None = None
    refund_deposit: bool = False


class DeviceEnrollRequest(BaseModel):
    device_id: uuid.UUID
    ttl_minutes: int = Field(10, ge=1, le=60)


class DeviceClaimRequest(BaseModel):
    device_id: uuid.UUID
    code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")


class DeviceEnrollResponse(BaseModel):
    device_id: uuid.UUID
    enrollment_id: uuid.UUID
    code: str = Field(..., pattern=r"^\d{6}$")
    expires_at: datetime


class DeviceClaimResponse(BaseModel):
    device_id: uuid.UUID
    device_token: str


def _tenant_scope(current_user: CurrentUser) -> list[uuid.UUID] | None:
    return current_user.tenant_ids


def _resolve_device_tenant(current_user: CurrentUser, tenant_id: uuid.UUID | None) -> uuid.UUID:
    if tenant_id is not None:
        if tenant_id not in current_user.tenant_ids:
            raise ForbiddenException("Bu klinikaga qurilma qo'shish huquqi yo'q")
        return tenant_id
    if len(current_user.tenant_ids) == 1:
        return current_user.tenant_ids[0]
    raise ValidationException("Qurilma qo'shish uchun tenant_id talab qilinadi")


@router.get("", summary="List device inventory with battery health and assignment status")
async def list_devices(
    status_filter: str | None = Query(None, alias="status", description="in_stock | assigned | active | maintenance | retired"),
    tier_filter: str | None = Query(None, alias="tier", description="tier1_wearos | tier2_wearos_budget | tier3_ble_band"),
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(require_clinician),
) -> list[dict[str, Any]]:
    service = DeviceService(session)
    return await service.list_devices(
        tenant_ids=_tenant_scope(current_user),
        status=status_filter,
        tier=tier_filter,
    )


@router.post("", status_code=status.HTTP_201_CREATED, summary="Register a new device into clinic inventory")
async def register_device(
    req: DeviceCreateRequest,
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(require_clinician),
) -> dict[str, Any]:
    service = DeviceService(session)
    tenant_id = _resolve_device_tenant(current_user, req.tenant_id)
    device = await service.register_device(
        serial_number=req.serial_number,
        model_name=req.model_name,
        tier=req.tier,
        tenant_id=tenant_id,
        ownership=req.ownership,
        battery_health_pct=req.battery_health_pct,
    )
    await session.commit()
    return {
        "id": str(device.id),
        "serial": device.serial,
        "serial_number": getattr(device, "serial_number", device.serial),
        "model": device.model,
        "model_name": getattr(device, "model_name", device.model),
        "tier": getattr(device, "tier", None),
        "status": device.status,
    }


@router.post(
    "/enroll",
    summary="Create one-time device enrollment code",
    response_model=DeviceEnrollResponse,
)
async def enroll_device(
    req: DeviceEnrollRequest,
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(require_clinician),
) -> dict[str, Any]:
    service = DeviceService(session)
    try:
        res = await service.create_enrollment(
            req.device_id,
            ttl_minutes=req.ttl_minutes,
            tenant_ids=_tenant_scope(current_user),
        )
        await session.commit()
        return res
    except ValueError as err:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(err))


@router.post(
    "/claim",
    summary="Exchange a one-time enrollment code for a device token",
    response_model=DeviceClaimResponse,
)
async def claim_device(
    req: DeviceClaimRequest,
    session: AsyncSession = Depends(get_session),
) -> dict[str, str]:
    service = DeviceService(session)
    result = await service.claim_enrollment(req.device_id, req.code)
    await session.commit()
    if result is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Kod noto'g'ri, muddati o'tgan yoki ishlatilgan",
        )
    return result


@router.post(
    "/patient/{patient_id}/auto-pair",
    summary="One-tap Bluetooth pairing for patient smartwatch",
)
async def auto_pair_patient_device(
    patient_id: uuid.UUID,
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(get_current_principal),
) -> dict[str, Any]:
    if current_user.role in CLINICIAN_ROLES:
        from app.auth.clinical_scope import clinician_patient_ids
        from sqlalchemy import select
        visible = (
            await session.execute(
                select(1).where(
                    patient_id.in_(
                        select(clinician_patient_ids(current_user.id, current_user.tenant_ids).c.patient_id)
                    )
                )
            )
        ).scalar()
        if not visible and current_user.role != "superadmin":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Ushbu bemorga kirish huquqingiz yo'q",
            )
    elif current_user.role in ("relative", "patient"):
        allowed_ids = {str(item) for item in current_user.patient_ids}
        if current_user.self_patient_id:
            allowed_ids.add(str(current_user.self_patient_id))
        if str(patient_id) not in allowed_ids:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Ushbu bemorga qurilma ulash huquqingiz yo'q",
            )
    else:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Ruxsat berilmagan rol",
        )

    service = DeviceService(session)
    try:
        result = await service.get_or_create_patient_device_token(
            patient_id,
            assigned_by=current_user.id,
        )
        await session.commit()
        return result
    except ValueError as err:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(err))


@router.post("/{device_id}/assign", summary="Assign an in-stock device to a patient for rental monitoring")
async def assign_device(
    device_id: uuid.UUID,
    req: DeviceAssignRequest,
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(require_clinician),
) -> dict[str, Any]:
    service = DeviceService(session)
    try:
        res = await service.assign_device_to_patient(
            device_id=device_id,
            patient_id=req.patient_id,
            assigned_by=current_user.id,
            deposit_uzs=req.deposit_uzs,
            rental_uzs_month=req.rental_uzs_month,
            tenant_ids=_tenant_scope(current_user),
        )
        await session.commit()
        return res
    except ValueError as err:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(err))


@router.post("/{device_id}/return", summary="Process device return from patient, inspect battery and refund deposit")
async def return_device(
    device_id: uuid.UUID,
    req: DeviceReturnRequest,
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(require_clinician),
) -> dict[str, Any]:
    service = DeviceService(session)
    try:
        res = await service.return_device(
            device_id=device_id,
            battery_health_pct=req.battery_health_pct,
            return_notes=req.return_notes,
            refund_deposit=req.refund_deposit,
            tenant_ids=_tenant_scope(current_user),
        )
        await session.commit()
        return res
    except ValueError as err:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(err))


@router.post("/{device_id}/release", summary="Close active device assignment")
async def release_device(
    device_id: uuid.UUID,
    req: DeviceReturnRequest,
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(require_clinician),
) -> dict[str, Any]:
    return await return_device(device_id, req, session, current_user)


@router.post("/{device_id}/revoke-credential", summary="Revoke current device credential")
async def revoke_device_credential(
    device_id: uuid.UUID,
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(require_clinician),
) -> dict[str, Any]:
    service = DeviceService(session)
    try:
        res = await service.revoke_credential(device_id, tenant_ids=_tenant_scope(current_user))
        await session.commit()
        return res
    except ValueError as err:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(err))


@router.get("/{device_id}/health", summary="Get device battery and connection health")
async def get_device_health(
    device_id: uuid.UUID,
    session: AsyncSession = Depends(get_session),
    current_user: CurrentUser = Depends(require_clinician),
) -> dict[str, Any]:
    service = DeviceService(session)
    try:
        return await service.get_health(device_id, tenant_ids=_tenant_scope(current_user))
    except ValueError as err:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(err))
