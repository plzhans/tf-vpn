from typing import Any

from aws_lambda_powertools import Logger

_SENSITIVE_KEYS = frozenset({"password", "secret", "token", "authorization", "private_key", "privatekey"})
_MASK = "***REDACTED***"

# 서비스 이름은 POWERTOOLS_SERVICE_NAME (terraform 이 함수마다 넣는다)
logger = Logger()


def get_logger() -> Logger:
    return logger


def mask_sensitive(data: dict[str, Any]) -> dict[str, Any]:
    """로그 직전에 민감 키를 재귀적으로 가린 새 dict."""
    masked: dict[str, Any] = {}
    for key, value in data.items():
        if key.lower() in _SENSITIVE_KEYS:
            masked[key] = _MASK
        elif isinstance(value, dict):
            masked[key] = mask_sensitive(value)
        else:
            masked[key] = value
    return masked
