from __future__ import annotations

from functools import cache

from common.errors import ConfigError
from pydantic import Field, ValidationError
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Terraform 이 넣는 환경 변수 (접두사 없음)."""

    model_config = SettingsConfigDict(env_prefix="", extra="ignore")

    # 이 리전 노드의 Endpoint 등록 경로. 노드 하나 = <경로>/<인스턴스 ID>
    endpoint_path: str = Field(pattern=r"^/[A-Za-z0-9_./-]+[^/]$")
    # 등록이 있는 리전 (메인 리전). 함수는 노드 리전에서 돈다
    parameter_region: str = Field(pattern=r"^[a-z]{2}(-[a-z]+)+-\d$")


@cache
def get_settings() -> Settings:
    """환경 변수를 1회 읽어 검증한다. 잘못되면 ConfigError."""
    try:
        return Settings()  # type: ignore[call-arg]
    except ValidationError as exc:
        raise ConfigError(
            "invalid node_deregister settings",
            details={"errors": exc.errors(include_url=False, include_input=False)},
        ) from exc
