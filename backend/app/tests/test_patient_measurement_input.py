"""Manual input must not persist empty, partial or non-finite observations."""
import pytest
from pydantic import ValidationError

from app.schemas.profile import MeasurementCreate


@pytest.mark.parametrize("values", [
    {}, {"note": "synthetic note"}, {"weight_kg": 0}, {"height_cm": -1},
    {"glucose_mmol": float("inf")}, {"weight_kg": float("nan")},
    {"sbp_mmhg": 120}, {"dbp_mmhg": 80},
])
def test_invalid_manual_measurements_rejected(values):
    with pytest.raises(ValidationError):
        MeasurementCreate(**values)


def test_manual_measurements_keep_units_and_no_inferred_values():
    result = MeasurementCreate(weight_kg=72.5, sbp_mmhg=120, dbp_mmhg=80)
    assert result.weight_kg == 72.5
    assert result.height_cm is None
    assert result.glucose_mmol is None
    assert result.source == "patient"
