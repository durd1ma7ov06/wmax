"""Authorized patient-facing record explanations and opt-in contextual chat."""

from __future__ import annotations

import uuid
from typing import Literal

from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.auth.deps import CurrentUser, get_current_principal
from app.auth.scope import assert_patient_access
from app.core.db import get_session
from app.core.exceptions import NotFoundException
from app.core.rate_limit import SlidingWindowRateLimiter
from app.domain.entitlement import Feature, family_features
from app.domain.types import PatientState
from app.models import PatientSubscription
from app.models.patient import Patient
from app.schemas.patient_assistant import (
    AssistantAnalysis,
    AssistantAnalysisRequest,
    AssistantChatRequest,
    AssistantChatResponse,
)
from app.services.patient_assistant import (
    AssistantUnavailable,
    answer_chat,
    input_is_allowed,
    observed_analysis,
)
from app.services.patient_context import PatientContext, PatientContextBuilder

router = APIRouter(prefix="/api/v1/patients/{id}/assistant", tags=["patient-assistant"])
chat_limiter = SlidingWindowRateLimiter(max_attempts=20, window_seconds=600)
global_limiter = SlidingWindowRateLimiter(max_attempts=600, window_seconds=3600)


async def _authorize_patient(
    id: uuid.UUID, principal: CurrentUser, db: AsyncSession
) -> None:
    # Recompute relationship/consent scope on every request and after the external
    # round trip. A still-valid JWT alone never grants access to another person.
    await assert_patient_access(db, principal, id)
    patient = await db.get(Patient, id, populate_existing=True)
    if patient is None:
        raise NotFoundException("Bemor")
    if patient.deceased_at is not None:
        raise HTTPException(
            409, detail="Bu profil uchun yangi yordamchi tahlili o‘chirilgan."
        )

    if principal.role in {"patient", "relative"}:
        subscription = (
            await db.execute(
                select(PatientSubscription)
                .where(
                    PatientSubscription.patient_id == id,
                )
                .execution_options(populate_existing=True)
            )
        ).scalar_one_or_none()
        now = datetime.now(timezone.utc)
        active = False
        if subscription is not None:
            if subscription.status == "trialing":
                active = (
                    subscription.trial_ends_at is not None
                    and subscription.trial_ends_at > now
                )
            elif subscription.status == "active" and subscription.plan in {
                "premium",
                "premium_doc",
            }:
                active = (
                    subscription.period_end is not None
                    and subscription.period_end > now
                )
        state = PatientState(patient_id=id, care_owner=None, subscription_active=active)
        if Feature.AI_SUMMARY not in family_features(state):
            raise HTTPException(
                402, detail="Bu profil uchun AI yordamchi obunasi faol emas."
            )


async def _context(
    id: uuid.UUID, principal: CurrentUser, db: AsyncSession, *, metered: bool = False
) -> PatientContext:
    await _authorize_patient(id, principal, db)
    if metered:
        _check_rate(principal)
    context = await PatientContextBuilder(db).build(id)
    if context is None:
        raise NotFoundException("Bemor")
    return context


@router.get("/analysis", response_model=AssistantAnalysis)
async def get_assistant_analysis(
    id: uuid.UUID,
    language: Literal["uz", "ru"] = "uz",
    principal: CurrentUser = Depends(get_current_principal),
    db: AsyncSession = Depends(get_session),
) -> AssistantAnalysis:
    """Factual record summary; no external AI request and no prognosis."""
    context = await _context(id, principal, db)
    return observed_analysis(context, language)


def _check_rate(principal: CurrentUser) -> None:
    for limiter, key in ((chat_limiter, str(principal.id)), (global_limiter, "all")):
        retry = limiter.check(key)
        if retry:
            raise HTTPException(
                429,
                detail="Birozdan so‘ng qayta urinib ko‘ring.",
                headers={"Retry-After": str(retry)},
            )


@router.post("/analysis", response_model=AssistantChatResponse)
async def post_assistant_analysis(
    id: uuid.UUID,
    req: AssistantAnalysisRequest,
    principal: CurrentUser = Depends(get_current_principal),
    db: AsyncSession = Depends(get_session),
) -> AssistantChatResponse:
    """Opt-in AI explanation of recorded facts, distinct from the factual GET."""
    context = await _context(id, principal, db, metered=True)
    question = (
        "Saqlangan tibbiy karta va o‘lchovlardagi faktlarni sodda tushuntiring. Qaysi ma’lumot yetishmayapti yoki eskirganini va shifokor bilan muhokama qilish uchun savollarni ayting. Tashxis yoki davolash tavsiyasi bermang."
        if req.language == "uz"
        else "Объясните факты из сохранённой медицинской карты и измерений простыми словами. Укажите недостающие или устаревшие данные и вопросы для обсуждения с врачом. Не ставьте диагноз и не назначайте лечение."
    )
    request = AssistantChatRequest(
        message=question, language=req.language, context_consent=True
    )
    try:
        response = await answer_chat(context, request)
    except AssistantUnavailable as exc:
        raise HTTPException(
            503, detail="AI yordamchi hozir mavjud emas. Keyinroq qayta urinib ko‘ring."
        ) from exc
    await _authorize_patient(id, principal, db)
    return response


@router.post("/chat", response_model=AssistantChatResponse)
async def post_assistant_chat(
    id: uuid.UUID,
    req: AssistantChatRequest,
    principal: CurrentUser = Depends(get_current_principal),
    db: AsyncSession = Depends(get_session),
) -> AssistantChatResponse:
    """Explain an authorized record, only after explicit health-context consent."""
    context = await _context(id, principal, db, metered=True)
    if not input_is_allowed(req):
        raise HTTPException(400, detail="Savolni qayta yozing.")
    try:
        response = await answer_chat(context, req)
    except AssistantUnavailable as exc:
        raise HTTPException(
            503, detail="AI yordamchi hozir mavjud emas. Keyinroq qayta urinib ko‘ring."
        ) from exc
    await _authorize_patient(id, principal, db)
    return response
