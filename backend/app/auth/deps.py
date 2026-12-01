from __future__ import annotations

import uuid
from typing import Literal

from fastapi import Depends, HTTPException, Security, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.clinical_scope import install_clinical_scope, primary_clinician_role, token_role
from app.core.db import get_session
from app.core.rls import set_rls_context
from app.core.security import decode_token
from app.models import Account, Patient, PatientAccess, PatientConsent, TenantMember
from app.schemas.auth import CurrentUser
from app.schemas.common import CLINICIAN_ROLES
from app.services.monitoring_policy import family_history_visible

security_scheme = HTTPBearer(auto_error=False)

Role = Literal["doctor", "nurse", "admin", "dispatcher"]

CREDENTIALS_EXCEPTION = HTTPException(
    status_code=status.HTTP_401_UNAUTHORIZED,
    detail="Token yaroqsiz yoki muddati o'tgan",
    headers={"WWW-Authenticate": "Bearer"},
)


def _uuid_list(raw: object) -> list[uuid.UUID]:
    if not isinstance(raw, list):
        return []
    values: list[uuid.UUID] = []
    for item in raw:
        try:
            values.append(uuid.UUID(str(item)))
        except (ValueError, TypeError):
            continue
    return values


def _decode_bearer(credentials: HTTPAuthorizationCredentials | None) -> CurrentUser:
    """Decodes a Bearer access token into a CurrentUser, or raises 401."""
    if not credentials:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Autentifikatsiya talab qilinadi",
            headers={"WWW-Authenticate": "Bearer"},
        )

    try:
        payload = decode_token(credentials.credentials)
    except Exception as err:
        raise CREDENTIALS_EXCEPTION from err

    # A refresh token must never be accepted where an access token is expected.
    if payload.get("type") != "access":
        raise CREDENTIALS_EXCEPTION

    try:
        user_id = uuid.UUID(payload["sub"])
    except (KeyError, ValueError, TypeError) as err:
        raise CREDENTIALS_EXCEPTION from err

    role = payload.get("role")
    if role not in CLINICIAN_ROLES and role not in {"relative", "patient"}:
        raise CREDENTIALS_EXCEPTION

    tenant_ids = _uuid_list(payload.get("tenant_ids"))
    patient_ids = _uuid_list(payload.get("patient_ids"))
    self_patient_id_raw = payload.get("self_patient_id")
    self_patient_id: uuid.UUID | None = None
    if self_patient_id_raw:
        try:
            self_patient_id = uuid.UUID(str(self_patient_id_raw))
        except (ValueError, TypeError):
            self_patient_id = None

    return CurrentUser(
        id=user_id,
        full_name=payload.get("full_name", "Noma'lum"),
        role=role,
        district=payload.get("district"),
        phone=payload.get("phone"),
        self_patient_id=self_patient_id,
        tenant_ids=tenant_ids,
        patient_ids=patient_ids,
    )


async def _apply_rls_context(
    principal: CurrentUser, session: AsyncSession | object
) -> CurrentUser:
    if hasattr(session, "execute"):
        db = session  # type: ignore[assignment]
        # Bootstrap PostgreSQL RLS with the signed scope so relationship reads
        # below are visible; then replace it with the current database scope.
        await set_rls_context(
            db,
            account_id=principal.id,
            tenant_ids=principal.tenant_ids,
            patient_ids=principal.patient_ids,
        )
        if principal.role in CLINICIAN_ROLES:
            rows = await db.execute(
                select(TenantMember).join(Account, Account.id == TenantMember.account_id).where(
                    TenantMember.account_id == principal.id,
                    TenantMember.left_at.is_(None),
                    Account.is_active.is_(True),
                )
            )
            memberships = list(rows.scalars().all())
            # A removed or demoted clinician loses access on the next request,
            # not when the signed token expires.
            role = primary_clinician_role(memberships)
            if role is None:
                raise CREDENTIALS_EXCEPTION
            principal.role = role
            principal.tenant_ids = [member.tenant_id for member in memberships]
            principal.tenant_roles = {member.tenant_id: member.role for member in memberships}
            install_clinical_scope(db, principal.id, principal.tenant_ids)
        elif principal.role in {"relative", "patient"}:
            combined_patient_ids: list[uuid.UUID] = []
            account = await db.get(Account, principal.id)
            if account:
                principal.self_patient_id = account.self_patient_id
                if account.self_patient_id:
                    combined_patient_ids.append(account.self_patient_id)
                rows = await db.execute(
                    select(PatientAccess.patient_id)
                    .join(
                        PatientConsent,
                        PatientConsent.patient_id == PatientAccess.patient_id,
                    )
                    .join(Patient, Patient.id == PatientAccess.patient_id)
                    .where(
                        family_history_visible(),
                        PatientAccess.account_id == principal.id,
                        PatientAccess.accepted_at.is_not(None),
                        PatientAccess.revoked_at.is_(None),
                        PatientConsent.scope == "family_access",
                        PatientConsent.granted.is_(True),
                        PatientConsent.revoked_at.is_(None),
                        PatientConsent.target_account_id == principal.id,
                    )
                )
                for pid in set(rows.scalars().all()):
                    if pid not in combined_patient_ids:
                        combined_patient_ids.append(pid)
            else:
                pat = await db.get(Patient, principal.id)
                if pat:
                    combined_patient_ids.append(pat.id)
                    principal.self_patient_id = pat.id
                elif principal.self_patient_id:
                    combined_patient_ids.append(principal.self_patient_id)
                elif principal.patient_ids:
                    combined_patient_ids.extend(principal.patient_ids)

            principal.patient_ids = combined_patient_ids

        await set_rls_context(
            session,  # type: ignore[arg-type]
            account_id=principal.id,
            tenant_ids=principal.tenant_ids,
            patient_ids=principal.patient_ids,
        )
    return principal


async def get_current_principal(
    credentials: HTTPAuthorizationCredentials | None = Security(security_scheme),
    session: AsyncSession = Depends(get_session),
) -> CurrentUser:
    """Any authenticated principal — clinician, caregiver, or patient."""
    return await _apply_rls_context(_decode_bearer(credentials), session)


async def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Security(security_scheme),
    session: AsyncSession = Depends(get_session),
) -> CurrentUser:
    """Authenticated clinical staff only (doctor, nurse, admin, dispatcher).

    Caregiver and patient tokens are rejected here: they authenticate against different
    tables/scopes and must never reach the clinician worklist.
    """
    principal = _decode_bearer(credentials)
    if principal.role not in CLINICIAN_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Ushbu amalni bajarish uchun yetarli huquq yo'q",
        )
    return await _apply_rls_context(principal, session)


async def get_current_relative(
    credentials: HTTPAuthorizationCredentials | None = Security(security_scheme),
    session: AsyncSession = Depends(get_session),
) -> CurrentUser:
    """Authenticated caregiver or self-monitoring patient."""
    principal = _decode_bearer(credentials)
    if principal.role not in {"relative", "patient"}:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Ushbu amalni bajarish uchun yetarli huquq yo'q",
        )
    return await _apply_rls_context(principal, session)


async def get_current_patient(
    credentials: HTTPAuthorizationCredentials | None = Security(security_scheme),
    session: AsyncSession = Depends(get_session),
) -> CurrentUser:
    """Authenticated patient only."""
    principal = _decode_bearer(credentials)
    if principal.role != "patient":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Ushbu amalni bajarish uchun yetarli huquq yo'q",
        )
    return await _apply_rls_context(principal, session)


def require_role(*roles: Role):
    """FastAPI dependency factory enforcing RBAC rules: Depends(require_role('doctor')).

    The role is checked per clinic. Being a doctor in clinic A does not grant
    doctor actions for patients of clinic B where the same account is a nurse:
    the principal's tenant scope is narrowed to the clinics where it holds one
    of the required roles, and patient checks then run inside that scope.
    """

    async def _dep(
        current_user: CurrentUser = Depends(get_current_user),
        session: AsyncSession = Depends(get_session),
    ) -> CurrentUser:
        if current_user.tenant_roles:
            allowed_tenants = [
                tenant_id
                for tenant_id, tenant_role in current_user.tenant_roles.items()
                if token_role(tenant_role) in roles
            ]
        else:
            # No database-backed roles (offline unit use): only the token role.
            allowed_tenants = list(current_user.tenant_ids) if current_user.role in roles else []
            if current_user.role in roles and not allowed_tenants:
                return current_user
        if not allowed_tenants:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Ushbu amalni bajarish uchun yetarli huquq yo'q",
            )
        if set(allowed_tenants) == set(current_user.tenant_ids):
            return current_user
        narrowed = current_user.model_copy(update={
            "tenant_ids": allowed_tenants,
            "tenant_roles": {
                tenant_id: tenant_role
                for tenant_id, tenant_role in current_user.tenant_roles.items()
                if tenant_id in allowed_tenants
            },
        })
        if hasattr(session, "execute"):
            install_clinical_scope(session, narrowed.id, allowed_tenants)
            await set_rls_context(session, account_id=narrowed.id, tenant_ids=allowed_tenants)
        return narrowed

    return _dep


require_doctor = require_role("doctor", "admin")
require_clinician = require_role("doctor", "nurse", "admin", "dispatcher")
require_dispatcher = require_role("dispatcher", "doctor", "admin")
require_admin = require_role("admin")
