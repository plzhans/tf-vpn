"""node_deregister handler: golden path, a malformed event and a failed delete."""

from __future__ import annotations

from unittest.mock import MagicMock, patch

import pytest
from common.errors import ExternalServiceError
from test_service import INSTANCE, PATH, event

pytestmark = pytest.mark.unit


def _ctx() -> MagicMock:
    c = MagicMock()
    c.function_name, c.memory_limit_in_mb, c.aws_request_id = "f", 128, "r"
    c.invoked_function_arn = "arn:aws:lambda:ap-south-1:123456789012:function:f"
    return c


def test_deregisters_the_instance() -> None:
    import handler as h

    with patch.object(h, "ssm") as ssm:
        assert h.handler(event(), _ctx()) == {"deleted": True, "parameter": f"{PATH}/{INSTANCE}"}
    ssm.delete_parameter.assert_called_once_with(Name=f"{PATH}/{INSTANCE}")


def test_malformed_event_is_dropped_without_retry() -> None:
    import handler as h

    with patch.object(h, "deregister") as run:
        assert h.handler({**event(), "source": "aws.autoscaling"}, _ctx())["reason"] == "invalid_event"
    run.assert_not_called()


def test_a_failed_delete_raises_for_the_async_retry() -> None:
    import handler as h

    with patch.object(h, "deregister", side_effect=ExternalServiceError("DeleteParameter failed")):
        with pytest.raises(ExternalServiceError):
            h.handler(event(), _ctx())
