# node_deregister (`<PREFIX>-<ENV>-LMD-NODE-DEREGISTER-<숏코드>`)

꺼지는 VPN 노드를 Endpoint 등록에서 지운다. 노드 리전마다 하나 (vpn-node stack 의 `node_deregister` 유닛).

- 노드는 `wg-quick@wg0` 이 뜨면 `/<PREFIX>-<ENV>/CP/WIREGUARD/ENDPOINTS/<리전>/<인스턴스 ID>` 에 자기 공인 IP 를 쓰고, 멈추면 지운다 (`wg-endpoint`, systemd drop-in).
- 인스턴스가 꺼질 때는 노드의 지우기가 늦거나 실패할 수 있어 (종료 중 네트워크) 이 함수가 확실히 지운다.
- hvpn-admin 은 등록된 노드만 Endpoint 로 고른다.

## 호출

노드 리전 기본 버스의 규칙 `<함수 이름>-RULE` 이 비동기로 호출한다.
규칙 조건은 source `aws.ec2`, detail-type `EC2 Instance State-change Notification`, `detail.state` = `shutting-down` / `stopping` 이다.
이벤트에 태그가 없어서 이 리전의 모든 인스턴스가 들어온다. 등록이 없는 인스턴스는 무시한다.

```json
{
  "id": "7bf73129-1428-4cd3-a780-95db273d1602",
  "detail-type": "EC2 Instance State-change Notification",
  "source": "aws.ec2",
  "region": "ap-south-1",
  "detail": { "instance-id": "i-0a1b2c3d4e5f60718", "state": "shutting-down" }
}
```

| 결과 | 반환 |
|---|---|
| 지움 | `{"deleted": true, "parameter": "<파라미터>"}` |
| 등록 없음 | `{"deleted": false, "reason": "not_registered"}` |
| 형식 틀림 (버림) | `{"deleted": false, "reason": "invalid_event"}` |
| 그 밖의 DeleteParameter 실패 | 예외. Lambda 비동기 재시도 (2회) |

## 환경 변수

| 이름 | 설명 |
|---|---|
| `ENDPOINT_PATH` | 이 리전 등록 경로 (`/<PREFIX>-<ENV>/CP/WIREGUARD/ENDPOINTS/<리전>`) |
| `PARAMETER_REGION` | 등록이 있는 리전 (메인 리전) |
| `POWERTOOLS_SERVICE_NAME` | 로그 서비스 이름 |

## 실행 역할 권한

| 액션 | 리소스 |
|---|---|
| `ssm:DeleteParameter` | `<ENDPOINT_PATH>/*` (메인 리전) |
| `logs:CreateLogStream`, `logs:PutLogEvents` | 함수 로그 그룹 `/<PREFIX>-<ENV>/LMD-NODE-DEREGISTER` |

## 배포 값

| 항목 | 값 |
|---|---|
| Runtime / Architecture / Memory / Timeout | [lambda_node_deregister.hcl](../../../terraform/catalog/units/aws/vpn-node/lambda/lambda_node_deregister.hcl) (runtime = [.python-version](.python-version) 3.13 → `python3.13`, 빌드도 같은 파일 / `arm64` / 128MB / 15초) |
| Handler | `handler.handler` |
| 코드 | `lambdas/dist/node_deregister/fn_node_deregister.zip` (`make lambda-build`) |
