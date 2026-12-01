from __future__ import annotations

from uuid import UUID

from pydantic import BaseModel, Field

from app.schemas.common import AuthRole


class LoginRequest(BaseModel):
    phone: str = Field(..., description="Phone number e.g. +998901234567")
    password: str = Field(..., min_length=4, description="User password")


class RelativeLoginRequest(BaseModel):
    phone: str = Field(..., description="Relative phone number")
    pin: str = Field(
        ..., min_length=4, max_length=10, description="Access PIN code"
    )


class PatientLoginRequest(BaseModel):
    phone: str = Field(..., description="Patient phone number e.g. +998901234567")
    pin: str = Field(
        ..., min_length=4, max_length=10, description="Patient access PIN code"
    )


class RefreshRequest(BaseModel):
    refresh_token: str = Field(..., description="Valid refresh token")


class RequestCodeRequest(BaseModel):
    phone: str = Field(..., description="Phone number e.g. +998901234567")


class RequestCodeResponse(BaseModel):
    expires_in: int
    dev_code: str | None = None


class VerifyCodeRequest(BaseModel):
    phone: str = Field(..., description="Phone number e.g. +998901234567")
    code: str = Field(..., min_length=4, max_length=10)


class TokenPair(BaseModel):
    access_token: str
    refresh_token: str
    expires_in: int
    role: AuthRole
    full_name: str
    self_patient_id: UUID | None = None


class CurrentUser(BaseModel):
    id: UUID
    full_name: str
    role: AuthRole
    district: str | None = None
    phone: str | None = None
    self_patient_id: UUID | None = None
    tenant_ids: list[UUID] = Field(default_factory=list)
    patient_ids: list[UUID] = Field(default_factory=list)
    # Current per-clinic roles loaded from the database on every request; the
    # token role is only a display hint and never authorizes a clinic action.
    tenant_roles: dict[UUID, str] = Field(default_factory=dict)


class LogoutResponse(BaseModel):
    success: bool
    message: str
