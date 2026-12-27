"""EventBridge 의 EC2 Instance State-change Notification.

규칙이 state 로 거른다 (shutting-down, stopping). 계정 · 리전의 모든 인스턴스가 오고, 노드인지는 등록 유무로 안다.
"""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class StateChangeDetail(BaseModel):
    model_config = ConfigDict(extra="ignore", populate_by_name=True)

    instance_id: str = Field(alias="instance-id", pattern=r"^i-[0-9a-f]{8,17}$")
    state: str = Field(min_length=1, max_length=32)


class StateChangeEvent(BaseModel):
    model_config = ConfigDict(extra="ignore", populate_by_name=True)

    id: str = Field(pattern=r"^[A-Za-z0-9-]{1,80}$")
    detail_type: Literal["EC2 Instance State-change Notification"] = Field(alias="detail-type")
    source: Literal["aws.ec2"]
    detail: StateChangeDetail


def parse_event(raw: dict[str, object]) -> StateChangeEvent:
    """형식이 틀리면 pydantic.ValidationError."""
    return StateChangeEvent.model_validate(raw)
