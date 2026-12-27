"""node_deregister 로직 (event · context 를 받지 않음).

노드는 wg-quick@wg0 이 떠 있는 동안 <등록 경로>/<인스턴스 ID> 에 자기 공인 IP 를 둔다 (wg-endpoint).
인스턴스가 꺼질 때는 노드가 스스로 지울 수 없어 이 함수가 지운다. hvpn-admin 은 등록된 노드만 고른다.
"""

from __future__ import annotations

from typing import Any

from botocore.exceptions import ClientError
from common.errors import ExternalServiceError


def parameter_name(endpoint_path: str, instance_id: str) -> str:
    return f"{endpoint_path}/{instance_id}"


def _code(e: ClientError) -> str:
    return str(e.response.get("Error", {}).get("Code", ""))


def deregister(ssm: Any, endpoint_path: str, instance_id: str) -> dict[str, Any]:
    """등록을 지운다. 없으면 (노드가 아닌 인스턴스, 이미 지움) 이유만 돌려준다."""
    name = parameter_name(endpoint_path, instance_id)
    try:
        ssm.delete_parameter(Name=name)
    except ClientError as e:
        if _code(e) == "ParameterNotFound":
            return {"deleted": False, "reason": "not_registered"}
        raise ExternalServiceError("DeleteParameter failed", details={"code": _code(e), "name": name}) from e
    return {"deleted": True, "parameter": name}
