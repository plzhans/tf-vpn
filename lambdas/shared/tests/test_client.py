import pytest
from common.aws.client import get_client, get_ssm_client


@pytest.mark.unit
def test_clients_are_cached_per_region(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("AWS_DEFAULT_REGION", "ap-south-1")
    assert get_ssm_client(region_name="ap-south-1") is get_ssm_client(region_name="ap-south-1")
    assert get_ssm_client(region_name="ap-south-1") is not get_ssm_client(region_name="ap-northeast-2")
    assert get_client("ssm", region_name="ap-south-1") is get_ssm_client(region_name="ap-south-1")
