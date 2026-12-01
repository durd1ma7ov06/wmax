from __future__ import annotations

import uuid
from unittest.mock import AsyncMock, MagicMock, patch
import pytest

from app.auth.service import AuthService
from app.core.config import settings
from app.core.exceptions import AuthenticationException
from app.core.security import (
    create_access_token,
    create_refresh_token,
    hash_password,
)
from app.models.patient import Patient
from app.models.relative import Relative
from app.models.user import User, Account
from app.schemas.auth import LoginRequest, PatientLoginRequest, RelativeLoginRequest


@pytest.fixture
def mock_session():
    session = AsyncMock()
    return session


@pytest.mark.asyncio
async def test_relative_login_rejects_unknown_phone(mock_session):
    auth_service = AuthService(mock_session)
    auth_service.relative_repo.get_assigned_patients = AsyncMock(return_value=[])

    req = RelativeLoginRequest(phone="+998909999999", pin="112233")
    with pytest.raises(AuthenticationException, match="PIN-kod yoki telefon raqami"):
        await auth_service.relative_login(req)


@pytest.mark.asyncio
async def test_relative_login_rejects_wrong_pin(mock_session):
    auth_service = AuthService(mock_session)
    rel_id = uuid.uuid4()
    pat_id = uuid.uuid4()
    correct_pin_hash = hash_password("112233")

    mock_rel = Relative(
        id=rel_id,
        patient_id=pat_id,
        full_name="Farzand",
        relationship="farzandi",
        phone="+998901110011",
        pin_hash=correct_pin_hash,
        access_token="tok123",
    )
    mock_pat = Patient(
        id=pat_id,
        full_name="Otabek",
        age=65,
        sex="m",
        diagnosis="HF",
        district="Urganch",
    )

    auth_service.relative_repo.get_assigned_patients = AsyncMock(
        return_value=[(mock_rel, mock_pat)]
    )

    req = RelativeLoginRequest(phone="+998901110011", pin="999999")
    with pytest.raises(AuthenticationException, match="PIN-kod yoki telefon raqami"):
        await auth_service.relative_login(req)


@pytest.mark.asyncio
async def test_relative_login_issues_relative_role(mock_session):
    auth_service = AuthService(mock_session)
    rel_id = uuid.uuid4()
    pat_id = uuid.uuid4()
    pin_hash = hash_password("112233")

    mock_rel = Relative(
        id=rel_id,
        patient_id=pat_id,
        full_name="Farzand",
        relationship="farzandi",
        phone="+998901110011",
        pin_hash=pin_hash,
        access_token="tok123",
    )
    mock_pat = Patient(
        id=pat_id,
        full_name="Otabek",
        age=65,
        sex="m",
        diagnosis="HF",
        district="Urganch",
    )

    auth_service.relative_repo.get_assigned_patients = AsyncMock(
        return_value=[(mock_rel, mock_pat)]
    )
    auth_service.token_repo.save = AsyncMock()

    with patch("app.auth.service.AlertRepository") as MockAlertRepo:
        mock_alert_repo = MockAlertRepo.return_value
        mock_alert_repo.get_latest = AsyncMock(return_value=None)

        req = RelativeLoginRequest(phone="+998901110011", pin="112233")
        res = await auth_service.relative_login(req)

        # F2 regression check: Caregiver MUST receive role "relative", NEVER "doctor"
        assert res.role == "relative"
        assert len(res.patients) == 1
        assert res.patients[0].id == pat_id
        assert res.patients[0].access_token == "tok123"


@pytest.mark.asyncio
async def test_relative_login_returns_linked_patients(mock_session):
    auth_service = AuthService(mock_session)
    rel_id1 = uuid.uuid4()
    rel_id2 = uuid.uuid4()
    pat_id1 = uuid.uuid4()
    pat_id2 = uuid.uuid4()
    pin_hash = hash_password("112233")

    rel1 = Relative(
        id=rel_id1, patient_id=pat_id1, full_name="Farzand", relationship="o'g'li",
        phone="+998901110011", pin_hash=pin_hash, access_token="tok1"
    )
    pat1 = Patient(id=pat_id1, full_name="Otabek", age=65, sex="m", diagnosis="HF", district="Urganch")

    rel2 = Relative(
        id=rel_id2, patient_id=pat_id2, full_name="Farzand", relationship="o'g'li",
        phone="+998901110011", pin_hash=pin_hash, access_token="tok2"
    )
    pat2 = Patient(id=pat_id2, full_name="Salomat", age=62, sex="f", diagnosis="COPD", district="Xiva")

    auth_service.relative_repo.get_assigned_patients = AsyncMock(
        return_value=[(rel1, pat1), (rel2, pat2)]
    )
    auth_service.token_repo.save = AsyncMock()

    with patch("app.auth.service.AlertRepository") as MockAlertRepo:
        mock_alert_repo = MockAlertRepo.return_value
        mock_alert_repo.get_latest = AsyncMock(return_value=None)

        req = RelativeLoginRequest(phone="+998901110011", pin="112233")
        res = await auth_service.relative_login(req)

        assert len(res.patients) == 2
        patient_ids = {p.id for p in res.patients}
        assert patient_ids == {pat_id1, pat_id2}


@pytest.mark.asyncio
async def test_demo_credentials_rejected_when_disabled(mock_session, monkeypatch):
    monkeypatch.setattr(settings, "ENABLE_DEMO_ACCOUNTS", False)
    auth_service = AuthService(mock_session)
    auth_service.user_repo.get_by_phone = AsyncMock(return_value=None)

    req = LoginRequest(phone="+998901234567", password="wmax123")
    with pytest.raises(AuthenticationException, match="Telefon raqami yoki parol noto'g'ri"):
        await auth_service.login(req)


@pytest.mark.asyncio
async def test_demo_credentials_accepted_when_enabled(mock_session, monkeypatch):
    monkeypatch.setattr(settings, "ENABLE_DEMO_ACCOUNTS", True)
    auth_service = AuthService(mock_session)
    auth_service.user_repo.get_by_phone = AsyncMock(return_value=None)
    auth_service.token_repo.save = AsyncMock()

    req = LoginRequest(phone="+998901234567", password="wmax123")
    res = await auth_service.login(req)

    assert res.role == "doctor"
    assert res.full_name == "Dr. Bahrom Alimov"


@pytest.mark.asyncio
async def test_inactive_user_cannot_login(mock_session):
    auth_service = AuthService(mock_session)
    inactive_user = User(
        id=uuid.uuid4(),
        full_name="Deactivated Doctor",
        phone="+998905555555",
        password_hash=hash_password("secret123"),
        role="doctor",
        district="Urganch",
        is_active=False,
    )
    auth_service.user_repo.get_by_phone = AsyncMock(return_value=inactive_user)

    req = LoginRequest(phone="+998905555555", password="secret123")
    with pytest.raises(AuthenticationException, match="Hisob faol emas"):
        await auth_service.login(req)


@pytest.mark.asyncio
async def test_refresh_token_rejected_as_access_token(mock_session):
    auth_service = AuthService(mock_session)
    # create an access token instead of a refresh token
    access_tok = create_access_token(
        subject=str(uuid.uuid4()),
        claims={"role": "doctor", "full_name": "Dr. Test"},
    )

    with pytest.raises(AuthenticationException, match="Yaroqsiz refresh token turi"):
        await auth_service.refresh_tokens(access_tok)


@pytest.mark.asyncio
async def test_refresh_preserves_relative_role(mock_session):
    auth_service = AuthService(mock_session)
    rel_id = uuid.uuid4()
    refresh_tok, _, _ = create_refresh_token(
        subject=str(rel_id),
        claims={"role": "relative", "full_name": "Test Caregiver", "phone": "+998901110011"},
    )

    mock_record = MagicMock()
    mock_record.user_id = rel_id
    auth_service.token_repo.get_valid = AsyncMock(return_value=mock_record)
    auth_service.token_repo.revoke = AsyncMock()
    auth_service.token_repo.save = AsyncMock()

    res = await auth_service.refresh_tokens(refresh_tok)
    assert res.role == "relative"
    assert res.full_name == "Test Caregiver"


@pytest.mark.asyncio
async def test_account_with_self_patient_and_relatives(mock_session):
    auth_service = AuthService(mock_session)
    account_id = uuid.uuid4()
    self_patient_id = uuid.uuid4()
    rel_patient_id = uuid.uuid4()
    rel_access_id = uuid.uuid4()
    pin = "123456"
    pin_hash = hash_password(pin)

    # 1. Self patient
    self_patient = Patient(
        id=self_patient_id,
        full_name="Bemor O'zim",
        age=35,
        sex="m",
        diagnosis="Hypertension",
        district="Urganch",
        phone="+998901112233",
    )

    # 2. Account linked to self_patient_id
    account = Account(
        id=account_id,
        phone="+998901112233",
        full_name="Bemor O'zim",
        password_hash=pin_hash,
        self_patient_id=self_patient_id,
        is_active=True,
    )

    # 3. Relative patient (e.g. father)
    father_patient = Patient(
        id=rel_patient_id,
        full_name="Otam Alisher",
        age=68,
        sex="m",
        diagnosis="Heart Failure",
        district="Urganch",
        phone="+998907778899",
    )
    rel_access = Relative(
        id=rel_access_id,
        patient_id=rel_patient_id,
        full_name="Bemor O'zim",
        relationship="otasi",
        phone="+998901112233",
        pin_hash=pin_hash,
        access_token="tok_father",
    )

    auth_service.user_repo.get_by_phone = AsyncMock(return_value=account)
    auth_service.patient_repo.get_by_id = AsyncMock(
        side_effect=lambda pid: self_patient if pid == self_patient_id else father_patient
    )
    auth_service.relative_repo.get_assigned_patients = AsyncMock(
        return_value=[(rel_access, father_patient)]
    )

    with patch("app.auth.service.AlertRepository") as MockAlertRepo:
        mock_alert_repo = MockAlertRepo.return_value
        mock_alert_repo.get_latest = AsyncMock(return_value=None)

        req = RelativeLoginRequest(phone="+998901112233", pin=pin)
        res = await auth_service.relative_login(req)

        assert res.role == "relative"
        assert res.self_patient_id == self_patient_id
        # Both self and relative patients must be present
        assert len(res.patients) == 2

        # Self patient must be prepended first with is_self=True and relationship="O'zi"
        assert res.patients[0].id == self_patient_id
        assert res.patients[0].is_self is True
        assert res.patients[0].relationship == "O'zi"

        # Relative patient follows with is_self=False
        assert res.patients[1].id == rel_patient_id
        assert res.patients[1].is_self is False
        assert res.patients[1].relationship == "otasi"

        # Check decoded access token claims for patient_ids
        from app.core.security import decode_token
        claims = decode_token(res.access_token)
        claimed_patient_ids = [uuid.UUID(p) for p in claims["patient_ids"]]
        assert self_patient_id in claimed_patient_ids
        assert rel_patient_id in claimed_patient_ids
        assert claims["self_patient_id"] == str(self_patient_id)


@pytest.mark.asyncio
async def test_patient_login_resolves_account(mock_session):
    auth_service = AuthService(mock_session)
    account_id = uuid.uuid4()
    patient_id = uuid.uuid4()
    pin = "4321"
    pin_hash = hash_password(pin)

    patient = Patient(
        id=patient_id,
        full_name="Bemor Ali",
        phone="+998905554433",
        pin_hash=pin_hash,
        district="Xiva",
    )
    account = Account(
        id=account_id,
        phone="+998905554433",
        full_name="Bemor Ali",
        password_hash=pin_hash,
        self_patient_id=patient_id,
        is_active=True,
    )

    auth_service.patient_repo.get_by_phone = AsyncMock(return_value=patient)
    auth_service.user_repo.get_by_phone = AsyncMock(return_value=account)
    auth_service.relative_repo.get_assigned_patients = AsyncMock(return_value=[])

    req = PatientLoginRequest(phone="+998905554433", pin=pin)
    res = await auth_service.patient_login(req)

    assert res.role == "patient"
    assert res.self_patient_id == patient_id
    from app.core.security import decode_token
    claims = decode_token(res.access_token)
    assert claims["sub"] == str(account_id)
    assert claims["patient_ids"] == [str(patient_id)]


@pytest.mark.asyncio
async def test_verify_code_returns_self_and_relatives(mock_session):
    auth_service = AuthService(mock_session)
    account_id = uuid.uuid4()
    self_patient_id = uuid.uuid4()
    rel_patient_id = uuid.uuid4()

    account = Account(
        id=account_id,
        phone="+998901239999",
        full_name="Foydalanuvchi",
        self_patient_id=self_patient_id,
        is_active=True,
    )
    rel_patient = Patient(
        id=rel_patient_id,
        full_name="Qarindosh",
    )
    mock_rel = Relative(
        id=uuid.uuid4(),
        patient_id=rel_patient_id,
        phone="+998901239999",
    )

    auth_service.user_repo.get_by_phone = AsyncMock(return_value=account)
    auth_service.user_repo.accounts.get_active_tenant_roles = AsyncMock(return_value=[])
    auth_service.relative_repo.get_assigned_patients = AsyncMock(
        return_value=[(mock_rel, rel_patient)]
    )

    with patch("app.auth.service._verify_sms_code", return_value=True):
        res = await auth_service.verify_code("+998901239999", "123456")
        assert res.role == "relative"
        assert res.self_patient_id == self_patient_id
        from app.core.security import decode_token
        claims = decode_token(res.access_token)
        assert set(claims["patient_ids"]) == {str(self_patient_id), str(rel_patient_id)}


@pytest.mark.asyncio
async def test_apply_rls_context_combines_self_and_relatives():
    from app.auth.deps import _apply_rls_context
    from app.schemas.auth import CurrentUser

    account_id = uuid.uuid4()
    self_patient_id = uuid.uuid4()
    rel_patient_id = uuid.uuid4()

    mock_db = AsyncMock()
    account = Account(
        id=account_id,
        phone="+998901112233",
        full_name="User",
        self_patient_id=self_patient_id,
    )
    mock_db.get = AsyncMock(return_value=account)
    mock_res = MagicMock()
    mock_res.scalars.return_value.all.return_value = [rel_patient_id]
    mock_db.execute = AsyncMock(return_value=mock_res)

    principal = CurrentUser(
        id=account_id,
        full_name="User",
        role="relative",
        patient_ids=[],
    )

    updated = await _apply_rls_context(principal, mock_db)
    assert updated.self_patient_id == self_patient_id
    assert self_patient_id in updated.patient_ids
    assert rel_patient_id in updated.patient_ids


@pytest.mark.asyncio
async def test_claim_self_patient_flow():
    from app.api.profile import claim_self_patient, ClaimSelfPatientRequest
    from app.schemas.auth import CurrentUser

    account_id = uuid.uuid4()
    account = Account(
        id=account_id,
        phone="+998901112233",
        full_name="New Patient User",
        self_patient_id=None,
    )

    mock_db = AsyncMock()
    mock_db.get = AsyncMock(return_value=account)
    mock_res = MagicMock()
    mock_res.scalars.return_value.first.return_value = None
    mock_db.execute = AsyncMock(return_value=mock_res)

    principal = CurrentUser(
        id=account_id,
        full_name="New Patient User",
        role="relative",
    )

    resp = await claim_self_patient(
        req=ClaimSelfPatientRequest(full_name="New Patient User", sex="m"),
        principal=principal,
        db=mock_db,
    )

    assert resp.already_claimed is False
    assert resp.full_name == "New Patient User"
    assert account.self_patient_id == resp.patient_id
    mock_db.commit.assert_awaited_once()

    # If called again when already claimed:
    claimed_patient = Patient(
        id=account.self_patient_id,
        full_name="New Patient User",
        phone="+998901112233",
    )
    mock_db.get = AsyncMock(side_effect=lambda model, mid: account if model == Account else claimed_patient)
    resp2 = await claim_self_patient(
        req=ClaimSelfPatientRequest(),
        principal=principal,
        db=mock_db,
    )
    assert resp2.already_claimed is True
    assert resp2.patient_id == account.self_patient_id

