#!/bin/bash
# wg-quick@wg0 이 뜨면 register, 멈추면 (실패 / stop / 종료) deregister (endpoint.conf drop-in)
# hvpn-admin 은 ENDPOINTS 에 등록된 노드만 Endpoint 로 고른다. 꺼지는 인스턴스는 node_deregister 함수도 지운다
set -euo pipefail
. /etc/default/wg-node

token=$(curl -fsS -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
imds() { curl -fsS -H "X-aws-ec2-metadata-token: $token" "http://169.254.169.254/latest/meta-data/$1"; }
name="$WG_PARAM_PATH/ENDPOINTS/$NODE_REGION/$(imds instance-id)"
ssm() { aws ssm "$@" --region "$PARAM_REGION" --cli-connect-timeout 5 --cli-read-timeout 10; }

case "${1:-}" in
  register)
    wg show wg0 >/dev/null
    ip=$(imds public-ipv4)
    # 등록 실패는 WireGuard 를 내리지 않는다 (drop-in 이 - 로 무시). 대신 몇 번 더 시도
    for i in 1 2 3 4 5; do
      ssm put-parameter --name "$name" --type String --value "$ip" --overwrite >/dev/null && { echo "registered $name = $ip"; exit 0; }
      sleep $((i * 5))
    done
    exit 1
    ;;
  deregister)
    ssm delete-parameter --name "$name" 2>/dev/null || true
    echo "deregistered $name"
    ;;
  *)
    echo "usage: $0 register|deregister" >&2
    exit 2
    ;;
esac
