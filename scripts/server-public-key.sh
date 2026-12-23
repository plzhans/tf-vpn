#!/usr/bin/env bash
# 개인키는 파이프로만 (파일 / 인자 / 출력 금지)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
load_dotenv

usage() {
  echo "Usage: $0 [--prefix <prefix>] [--env <env>] [--region <region>] [--profile <profile>] [--non-interactive]" >&2
  exit 1
}
while [ $# -gt 0 ]; do
  case "$1" in
    --prefix) [ $# -ge 2 ] || usage; PREFIX="$2"; shift 2 ;;
    --env) [ $# -ge 2 ] || usage; ENV="$2"; shift 2 ;;
    --region) [ $# -ge 2 ] || usage; AWS_MAIN_REGION="$2"; shift 2 ;;
    --profile) [ $# -ge 2 ] || usage; export AWS_PROFILE="$2"; shift 2 ;;
    --non-interactive) NON_INTERACTIVE=true; shift ;;
    *) usage ;;
  esac
done
need PREFIX "Prefix" HVPN
need ENV "Environment" PRD
need AWS_MAIN_REGION "Main region (holds the parameters)" ap-south-1

prefix=$(echo "${PREFIX}" | tr '[:lower:]' '[:upper:]')
env=$(echo "${ENV}" | tr '[:lower:]' '[:upper:]')
# ssm-parameter/conf.hcl path 와 맞춰야 한다
path="/${prefix}-${env}/CP/WIREGUARD"
region="${AWS_MAIN_REGION}"

ssm() { aws ssm "$@" --region "$region"; }

# PKCS#8 DER 헤더: openssl 은 원시 X25519 키를 못 읽는다
der_prefix='\x30\x2e\x02\x01\x00\x30\x05\x06\x03\x2b\x65\x6e\x04\x22\x04\x20'

pub=$(
  ssm get-parameter --name "$path/SERVER/PRIVATE-KEY" --with-decryption --query Parameter.Value --output text |
    { printf "$der_prefix"; base64 -d; } |
    openssl pkey -inform DER -pubout -outform DER |
    tail -c 32 | base64
)

# 32바이트 base64 = 44자
if [ ${#pub} -ne 44 ]; then
  echo "server key: $path/SERVER/PRIVATE-KEY is not a WireGuard key" >&2
  exit 1
fi

if [ "$(ssm get-parameter --name "$path/SERVER/PUBLIC-KEY" --query Parameter.Value --output text)" = "$pub" ]; then
  exit 0
fi
ssm put-parameter --name "$path/SERVER/PUBLIC-KEY" --type String --value "$pub" --overwrite >/dev/null
echo "server key: public key updated ($pub)"
