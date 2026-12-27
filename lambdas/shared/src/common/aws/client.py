from functools import cache
from typing import TYPE_CHECKING, Any, cast

import boto3
from botocore.config import Config

if TYPE_CHECKING:
    from mypy_boto3_ssm import SSMClient

_DEFAULT_CONFIG = Config(
    retries={"max_attempts": 3, "mode": "adaptive"},
    connect_timeout=5,
    read_timeout=30,
)


@cache
def _client(service_name: str, region_name: str | None = None) -> object:
    factory: Any = boto3.client
    return factory(service_name, region_name=region_name, config=_DEFAULT_CONFIG)


def get_client(service_name: str, *, region_name: str | None = None) -> Any:
    """타입 접근자가 없는 서비스용"""
    return _client(service_name, region_name)


def get_ssm_client(*, region_name: str | None = None) -> "SSMClient":
    """region_name: 함수 리전이 아닌 곳 (메인 리전 Parameter Store)"""
    return cast("SSMClient", _client("ssm", region_name))
