#!/bin/bash
# set -x 금지: 개인키가 로그(CloudWatch)에 남는다
set -euo pipefail
set -a
. /etc/default/wg-node
set +a
umask 077
WG_DIR=/etc/wireguard
KEY_PARAM="$WG_PARAM_PATH/SERVER/PRIVATE-KEY"
mkdir -p $WG_DIR

ssm() { aws ssm "$@" --region "$PARAM_REGION"; }

# 평소엔 버전만 본다 (복호화 = KMS 요청)
VERSION=$(ssm get-parameter --name "$KEY_PARAM" --query Parameter.Version --output text)
if [ ! -f $WG_DIR/wg0.interface ] || [ "$VERSION" != "$(cat $WG_DIR/server-key.version 2>/dev/null)" ]; then
  SERVER_PRIV=$(ssm get-parameter --name "$KEY_PARAM" --with-decryption --query Parameter.Value --output text)
  if ! SERVER_PUB=$(echo "$SERVER_PRIV" | wg pubkey 2>/dev/null); then
    echo "server key: invalid value in $KEY_PARAM (version $VERSION)" >&2
    exit 1
  fi
  NIC=$(ip -4 route show default | awk '{print $5; exit}')

  SERVER_PRIV="$SERVER_PRIV" NIC="$NIC" envsubst '$WG_SERVER_ADDRESS $WG_PORT $SERVER_PRIV $WG_TUNNEL_CIDR $NIC' \
    < /usr/local/lib/wg-node/wg0.interface > $WG_DIR/wg0.interface
  unset SERVER_PRIV
  echo "$VERSION" > $WG_DIR/server-key.version

  echo "server key: version $VERSION, public $SERVER_PUB"
fi

ssm get-parameters-by-path --path "$WG_PARAM_PATH/PEERS/$NODE_REGION" --recursive \
  --query 'Parameters[].[Name,Value]' --output json > $WG_DIR/peers.json

python3 /usr/local/lib/wg-node/wg-peers.py "$WG_TUNNEL_CIDR" $WG_DIR/peers.json > $WG_DIR/peers.conf

# syncconf: 연결을 끊지 않는다
cat $WG_DIR/wg0.interface $WG_DIR/peers.conf > $WG_DIR/wg0.conf.new
if cmp -s $WG_DIR/wg0.conf.new $WG_DIR/wg0.conf; then
  rm -f $WG_DIR/wg0.conf.new
  exit 0
fi
mv $WG_DIR/wg0.conf.new $WG_DIR/wg0.conf
if ip link show wg0 >/dev/null 2>&1; then
  wg syncconf wg0 <(wg-quick strip wg0)
fi
echo "peers: $(grep -c '^\[Peer\]' $WG_DIR/peers.conf || true)"
