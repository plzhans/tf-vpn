from typing import Any


class CommonError(Exception):
    """공통 예외 베이스. code 는 로그에서 분기하는 식별자."""

    code: str = "INTERNAL_ERROR"

    def __init__(self, message: str | None = None, *, details: dict[str, Any] | None = None) -> None:
        super().__init__(message or self.code)
        self.message = message or self.code
        self.details = details or {}


class InputValidationError(CommonError):
    """외부 입력 검증 실패"""

    code = "INPUT_VALIDATION_ERROR"


class ConfigError(CommonError):
    """환경 변수 로딩 / 검증 실패"""

    code = "CONFIG_ERROR"


class ExternalServiceError(CommonError):
    """AWS API 등 외부 호출 실패"""

    code = "EXTERNAL_SERVICE_ERROR"
