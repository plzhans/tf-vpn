import pytest
from common.errors import CommonError, ConfigError, ExternalServiceError, InputValidationError


@pytest.mark.unit
def test_inheritance() -> None:
    for cls in (InputValidationError, ConfigError, ExternalServiceError):
        assert issubclass(cls, CommonError)


@pytest.mark.unit
def test_message_and_details() -> None:
    err = ExternalServiceError("DeleteParameter failed", details={"code": "AccessDenied"})
    assert err.message == "DeleteParameter failed"
    assert err.details == {"code": "AccessDenied"}


@pytest.mark.unit
def test_default_message_falls_back_to_code() -> None:
    assert ConfigError().message == "CONFIG_ERROR"
