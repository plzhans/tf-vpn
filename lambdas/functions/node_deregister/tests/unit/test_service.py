"""node_deregister service: event parsing and DeleteParameter on the endpoint registry (moto SSM)."""

from __future__ import annotations

from typing import Any
from unittest.mock import MagicMock

import boto3
import pytest
from botocore.exceptions import ClientError
from common.errors import ExternalServiceError
from models import parse_event
from moto import mock_aws
from service import deregister, parameter_name

pytestmark = pytest.mark.unit

PATH = "/HVPN-PRD/CP/WIREGUARD/ENDPOINTS/ap-south-1"
INSTANCE = "i-0a1b2c3d4e5f60718"


def event(**detail: Any) -> dict[str, Any]:
    return {
        "version": "0",
        "id": "7bf73129-1428-4cd3-a780-95db273d1602",
        "detail-type": "EC2 Instance State-change Notification",
        "source": "aws.ec2",
        "account": "123456789012",
        "time": "2026-12-24T10:00:00Z",
        "region": "ap-south-1",
        "resources": [f"arn:aws:ec2:ap-south-1:123456789012:instance/{INSTANCE}"],
        "detail": {"instance-id": INSTANCE, "state": "shutting-down", **detail},
    }


def test_parses_the_instance_and_state() -> None:
    parsed = parse_event(event())
    assert (parsed.detail.instance_id, parsed.detail.state) == (INSTANCE, "shutting-down")


@pytest.mark.parametrize(
    "bad",
    [
        {"source": "aws.autoscaling"},
        {"detail-type": "EC2 Instance Terminate Successful"},
        {"detail": {"instance-id": "vol-0123", "state": "stopping"}},
        {"detail": {"state": "stopping"}},
    ],
)
def test_malformed_events_do_not_parse(bad: dict[str, Any]) -> None:
    with pytest.raises(ValueError):
        parse_event({**event(), **bad})


def test_parameter_name_is_under_the_region_path() -> None:
    assert parameter_name(PATH, INSTANCE) == f"{PATH}/{INSTANCE}"


@mock_aws
def test_a_registered_node_is_removed_and_others_stay() -> None:
    ssm = boto3.client("ssm", region_name="ap-south-1")
    ssm.put_parameter(Name=f"{PATH}/{INSTANCE}", Value="203.0.113.10", Type="String")
    ssm.put_parameter(Name=f"{PATH}/i-0fffffffffffffff0", Value="203.0.113.11", Type="String")

    assert deregister(ssm, PATH, INSTANCE) == {"deleted": True, "parameter": f"{PATH}/{INSTANCE}"}
    left = ssm.get_parameters_by_path(Path=PATH)["Parameters"]
    assert [p["Name"] for p in left] == [f"{PATH}/i-0fffffffffffffff0"]


@mock_aws
def test_a_repeated_event_is_a_no_op() -> None:
    ssm = boto3.client("ssm", region_name="ap-south-1")
    ssm.put_parameter(Name=f"{PATH}/{INSTANCE}", Value="203.0.113.10", Type="String")

    assert deregister(ssm, PATH, INSTANCE)["deleted"] is True
    assert deregister(ssm, PATH, INSTANCE) == {"deleted": False, "reason": "not_registered"}


@mock_aws
def test_an_instance_that_is_not_a_node_is_ignored() -> None:
    ssm = boto3.client("ssm", region_name="ap-south-1")
    assert deregister(ssm, PATH, INSTANCE) == {"deleted": False, "reason": "not_registered"}


def test_other_errors_raise() -> None:
    ssm = MagicMock()
    ssm.delete_parameter.side_effect = ClientError({"Error": {"Code": "AccessDeniedException"}}, "DeleteParameter")
    with pytest.raises(ExternalServiceError, match="DeleteParameter"):
        deregister(ssm, PATH, INSTANCE)
