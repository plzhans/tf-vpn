import pytest
from common.logging import get_logger, mask_sensitive


@pytest.mark.unit
def test_get_logger_returns_same_instance() -> None:
    assert get_logger() is get_logger()


@pytest.mark.unit
def test_mask_is_recursive() -> None:
    out = mask_sensitive({"token": "t", "outer": {"private_key": "k", "ok": 1}})
    assert out == {"token": "***REDACTED***", "outer": {"private_key": "***REDACTED***", "ok": 1}}


@pytest.mark.unit
def test_mask_does_not_mutate_original() -> None:
    original = {"secret": "s"}
    mask_sensitive(original)
    assert original["secret"] == "s"
