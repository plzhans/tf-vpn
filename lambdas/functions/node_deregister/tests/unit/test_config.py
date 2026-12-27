from __future__ import annotations

import pytest
from common.errors import ConfigError
from config import Settings, get_settings

pytestmark = pytest.mark.unit


@pytest.mark.parametrize(
    "name,value",
    [("ENDPOINT_PATH", "HVPN-PRD/CP"), ("ENDPOINT_PATH", "/HVPN-PRD/CP/"), ("PARAMETER_REGION", "mumbai")],
)
def test_bad_settings_raise_config_error(monkeypatch: pytest.MonkeyPatch, name: str, value: str) -> None:
    monkeypatch.setenv(name, value)
    get_settings.cache_clear()
    try:
        with pytest.raises(ConfigError):
            get_settings()
    finally:
        get_settings.cache_clear()


def test_settings_read_the_environment() -> None:
    s = Settings()  # type: ignore[call-arg]
    assert (s.endpoint_path, s.parameter_region) == ("/HVPN-PRD/CP/WIREGUARD/ENDPOINTS/ap-south-1", "ap-south-1")
