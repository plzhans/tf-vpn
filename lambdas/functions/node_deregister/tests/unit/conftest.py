from __future__ import annotations

import pytest

PATH = "/HVPN-PRD/CP/WIREGUARD/ENDPOINTS/ap-south-1"
REGION = "ap-south-1"


@pytest.fixture(autouse=True)
def _env(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("ENDPOINT_PATH", PATH)
    monkeypatch.setenv("PARAMETER_REGION", REGION)
    monkeypatch.setenv("AWS_DEFAULT_REGION", REGION)
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    monkeypatch.setenv("POWERTOOLS_SERVICE_NAME", "node_deregister")
