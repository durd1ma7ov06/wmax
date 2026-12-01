"""Real route and relationship/consent regressions on disposable PostgreSQL only."""

from __future__ import annotations

import os
import re

from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
from unittest.mock import AsyncMock

import httpx
import pytest
from sqlalchemy import func, select, text

from app.models import (
    PatientAccess,
    PatientAllergy,
    PatientConsent,
    PatientMeasurement,
    PatientRiskFactor,
    PatientSubscription,
)
from app.services import patient_assistant as service
from app.tests.pg_support import World, bearer, requires_pg, rollback_session

pytestmark = requires_pg


@pytest.fixture
async def ctx(monkeypatch):
    from app.api.patient_assistant import chat_limiter, global_limiter
    from app.core.db import get_session
    from app.main import app

    async with rollback_session() as session:
        application_role = os.getenv("WMAX_TEST_APPLICATION_ROLE")
        if application_role and not re.fullmatch(
            r"[A-Za-z_][A-Za-z0-9_]*", application_role
        ):
            raise ValueError(
                "WMAX_TEST_APPLICATION_ROLE must be a PostgreSQL role identifier"
            )

        async def _session():
            # Only fixture graph creation uses the connection owner. Every HTTP
            # request executes as the restricted application role, with real RLS.
            if application_role:
                await session.execute(text(f'SET LOCAL ROLE "{application_role}"'))
            try:
                yield session
            finally:
                if not session.is_active:
                    await session.rollback()
                if application_role:
                    await session.execute(text("RESET ROLE"))

        app.dependency_overrides[get_session] = _session
        chat_limiter.clear()
        global_limiter.clear()
        provider = SimpleNamespace(
            generate_text=AsyncMock(
                return_value="Saqlangan kartada yangi o‘lchovlar yo‘q."
            )
        )
        monkeypatch.setattr(service, "_configured_provider", lambda: provider)
        try:
            async with httpx.AsyncClient(
                transport=httpx.ASGITransport(app=app), base_url="http://test"
            ) as client:
                yield World(session), client, provider
        finally:
            app.dependency_overrides.pop(get_session, None)


def headers(account, patient):
    return {
        "Authorization": f"Bearer {bearer(account, 'relative', patient_ids=[patient.id])}"
    }


async def test_assistant_family_access_and_revocation_use_current_relationships(ctx):
    world, client, provider = ctx
    patient = await world.patient(None)
    family = await world.caregiver(patient)
    other = await world.patient(None)
    path = f"/api/v1/patients/{patient.id}/assistant"
    auth = headers(family, patient)
    world.session.add(
        PatientSubscription(
            patient_id=patient.id,
            plan="premium",
            status="active",
            period_end=datetime.now(timezone.utc) + timedelta(days=1),
        )
    )
    await world.session.flush()

    allowed = await client.get(path + "/analysis", headers=auth)
    assert allowed.status_code == 200
    assert allowed.json()["source"] == "observed_data"
    measurement = await client.post(
        f"/api/v1/patients/{patient.id}/measurements",
        headers=auth,
        json={"weight_kg": 68.5, "source": "patient"},
    )
    assert measurement.status_code == 201
    allergy = await client.post(
        f"/api/v1/patients/{patient.id}/allergies",
        headers=auth,
        json={"substance": "Synthetic substance", "severity": "mild"},
    )
    assert allergy.status_code == 201
    refreshed = await client.get(path + "/analysis", headers=auth)
    assert refreshed.status_code == 200
    facts = " ".join(refreshed.json()["evidence"])
    assert "68.5" in facts
    assert "Synthetic substance" in facts
    assert (
        await client.get(
            f"/api/v1/patients/{other.id}/assistant/analysis", headers=auth
        )
    ).status_code in {403, 404}
    chat = await client.post(
        path + "/chat",
        headers=auth,
        json={"message": "Kartamni tushuntiring", "context_consent": True},
    )
    assert chat.status_code == 200
    assert chat.json()["source"] == "ai"
    provider.generate_text.assert_awaited_once()

    access = (
        await world.session.execute(
            select(PatientAccess).where(
                PatientAccess.patient_id == patient.id,
                PatientAccess.account_id == family.id,
            )
        )
    ).scalar_one()
    access.revoked_at = datetime.now(timezone.utc)
    await world.session.flush()
    # Signed claims still include the patient, but the runtime relationship is gone.
    assert (await client.get(path + "/analysis", headers=auth)).status_code in {
        401,
        403,
        404,
    }
    assert (
        await client.post(
            path + "/chat",
            headers=auth,
            json={"message": "hello", "context_consent": True},
        )
    ).status_code in {401, 403, 404}
    provider.generate_text.assert_awaited_once()


async def test_assistant_consent_revocation_and_deceased_block_new_explanations(ctx):
    world, client, provider = ctx
    patient = await world.patient(None)
    family = await world.caregiver(patient)
    auth = headers(family, patient)
    world.session.add(
        PatientSubscription(
            patient_id=patient.id,
            plan="premium",
            status="active",
            period_end=datetime.now(timezone.utc) + timedelta(days=1),
        )
    )
    await world.session.flush()
    path = f"/api/v1/patients/{patient.id}/assistant/analysis"
    consent = (
        await world.session.execute(
            select(PatientConsent).where(
                PatientConsent.patient_id == patient.id,
                PatientConsent.target_account_id == family.id,
                PatientConsent.scope == "family_access",
            )
        )
    ).scalar_one()
    consent.revoked_at = datetime.now(timezone.utc)
    consent.granted = False
    await world.session.flush()
    assert (await client.get(path, headers=auth)).status_code in {401, 403, 404}
    provider.generate_text.assert_not_awaited()

    consent.revoked_at = None
    consent.granted = True
    patient.deceased_at = datetime.now(timezone.utc)
    await world.session.flush()
    # Historical profile access is separate; new assistant generation is disabled.
    assert (await client.get(path, headers=auth)).status_code == 409


async def test_chat_does_not_return_provider_answer_after_inflight_consent_revocation(
    ctx,
):
    world, client, provider = ctx
    patient = await world.patient(None)
    family = await world.caregiver(patient)
    world.session.add(
        PatientSubscription(
            patient_id=patient.id,
            plan="premium",
            status="active",
            period_end=datetime.now(timezone.utc) + timedelta(days=1),
        )
    )
    await world.session.flush()
    consent = (
        await world.session.execute(
            select(PatientConsent).where(
                PatientConsent.patient_id == patient.id,
                PatientConsent.target_account_id == family.id,
                PatientConsent.scope == "family_access",
            )
        )
    ).scalar_one()

    async def revoke_while_generating(**_kwargs):
        consent.revoked_at = datetime.now(timezone.utc)
        consent.granted = False
        await world.session.flush()
        return "Synthetic response that must stay private"

    provider.generate_text.side_effect = revoke_while_generating
    response = await client.post(
        f"/api/v1/patients/{patient.id}/assistant/chat",
        headers=headers(family, patient),
        json={"message": "Tushuntiring", "context_consent": True},
    )
    assert response.status_code == 403
    assert "Synthetic response" not in response.text
    provider.generate_text.assert_awaited_once()


async def test_assistant_subscription_expiry_is_enforced_without_creating_trials(ctx):
    world, client, _provider = ctx
    patient = await world.patient(None)
    family = await world.caregiver(patient)
    path = f"/api/v1/patients/{patient.id}/assistant/analysis"
    auth = headers(family, patient)
    assert (await client.get(path, headers=auth)).status_code == 402
    subscription_query = select(PatientSubscription).where(
        PatientSubscription.patient_id == patient.id
    )
    assert (
        await world.session.execute(subscription_query)
    ).scalar_one_or_none() is None
    subscription = PatientSubscription(
        patient_id=patient.id,
        plan="free",
        status="trialing",
        trial_ends_at=datetime.now(timezone.utc) - timedelta(seconds=1),
    )
    world.session.add(subscription)
    await world.session.flush()
    assert (await client.get(path, headers=auth)).status_code == 402
    subscription.trial_ends_at = datetime.now(timezone.utc) + timedelta(days=1)
    await world.session.flush()
    assert (await client.get(path, headers=auth)).status_code == 200
    subscription.status = "active"
    subscription.period_end = datetime.now(timezone.utc) + timedelta(days=1)
    await world.session.flush()
    assert (await client.get(path, headers=auth)).status_code == 402


async def test_clinician_current_scope_is_required_but_not_family_subscription(ctx):
    world, client, _provider = ctx
    clinic = await world.tenant()
    doctor, _member = await world.member(clinic, "doctor")
    patient = await world.patient(clinic)
    other_clinic = await world.tenant()
    other_patient = await world.patient(other_clinic)
    auth = {
        "Authorization": f"Bearer {bearer(doctor, 'doctor', tenant_ids=[clinic.id])}"
    }
    assert (
        await client.get(
            f"/api/v1/patients/{patient.id}/assistant/analysis", headers=auth
        )
    ).status_code == 200
    assert (
        await client.get(
            f"/api/v1/patients/{other_patient.id}/assistant/analysis", headers=auth
        )
    ).status_code in {403, 404}


async def test_deceased_profile_keeps_history_but_rejects_new_family_self_reports(ctx):
    world, client, _provider = ctx
    patient = await world.patient(None)
    family = await world.caregiver(patient)
    patient.deceased_at = datetime.now(timezone.utc)
    await world.session.flush()
    auth = headers(family, patient)
    base = f"/api/v1/patients/{patient.id}"
    assert (await client.get(base + "/profile", headers=auth)).status_code == 200
    for suffix, payload, method in (
        ("/measurements", {"weight_kg": 67.0}, "post"),
        ("/allergies", {"substance": "Synthetic rejected allergy"}, "post"),
        ("/risk-factors", {"smoking": "never"}, "put"),
    ):
        response = await getattr(client, method)(
            base + suffix, headers=auth, json=payload
        )
        assert response.status_code == 409
    for model in (PatientMeasurement, PatientAllergy, PatientRiskFactor):
        count = (
            await world.session.execute(
                select(func.count())
                .select_from(model)
                .where(model.patient_id == patient.id)
            )
        ).scalar_one()
        assert count == 0
