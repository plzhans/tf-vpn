"""node_deregister 진입점.

노드 리전의 EventBridge 규칙이 인스턴스가 꺼지기 시작할 때 비동기로 호출한다.
형식이 틀린 이벤트는 로그를 남기고 버린다 (재시도해도 고쳐지지 않음).
DeleteParameter 가 실패하면 예외를 올려 Lambda 비동기 재시도에 맡긴다.
"""

from __future__ import annotations

from typing import Any

from aws_lambda_powertools.utilities.typing import LambdaContext
from common.aws.client import get_ssm_client
from common.errors import CommonError
from common.logging import get_logger, mask_sensitive
from config import get_settings
from models import parse_event
from pydantic import ValidationError
from service import deregister

logger = get_logger()
settings = get_settings()
ssm = get_ssm_client(region_name=settings.parameter_region)


@logger.inject_lambda_context
def handler(event: dict[str, Any], context: LambdaContext) -> dict[str, Any]:
    logger.info("received event", extra={"event": mask_sensitive(event)})
    try:
        parsed = parse_event(event)
    except ValidationError as exc:
        logger.warning("dropped event: invalid shape", extra={"errors": exc.error_count()})
        return {"deleted": False, "reason": "invalid_event"}
    logger.append_keys(instance_id=parsed.detail.instance_id, state=parsed.detail.state)
    try:
        result = deregister(ssm, settings.endpoint_path, parsed.detail.instance_id)
    except CommonError as exc:
        logger.warning("handled error", extra={"code": exc.code, "error_message": exc.message, "details": exc.details})
        raise
    logger.info("deregister", extra={"result": result})
    return result
