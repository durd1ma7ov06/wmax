"""Patient-facing explanations: observations, never diagnosis or prescriptions."""

from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator


class AssistantAnalysis(BaseModel):
    summary: str
    evidence: list[str]
    missing_data: list[str]
    limitations: str
    generated_at: datetime
    source: Literal["observed_data"] = "observed_data"


class AssistantTurn(BaseModel):
    model_config = ConfigDict(extra="forbid")
    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=2000)

    @field_validator("content")
    @classmethod
    def nonblank(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("Message must not be blank")
        return value.strip()


class AssistantChatRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    message: str = Field(min_length=1, max_length=2000)
    context_consent: Literal[True]
    language: Literal["uz", "ru"] = "uz"
    history: list[AssistantTurn] = Field(default_factory=list, max_length=10)

    @field_validator("message")
    @classmethod
    def nonblank(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("Message must not be blank")
        return value.strip()


class AssistantAnalysisRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    language: Literal["uz", "ru"] = "uz"
    context_consent: Literal[True]


class AssistantChatResponse(BaseModel):
    answer: str
    source: Literal["ai"] = "ai"
    generated_at: datetime
