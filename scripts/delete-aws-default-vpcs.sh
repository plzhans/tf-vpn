#!/usr/bin/env bash
# Undo per region: aws ec2 create-default-vpc --region <region>
set -euo pipefail
. "$(dirname "$0")/lib.sh"
load_dotenv

usage() {
  echo "Usage: $0 [--profile <profile>] [--region <region> ...] [--non-interactive]" >&2
  exit 1
}

REGIONS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --region) [ $# -ge 2 ] || usage; REGIONS="${REGIONS} $2"; shift 2 ;;
    --profile) [ $# -ge 2 ] || usage; export AWS_PROFILE="$2"; shift 2 ;;
    --non-interactive) NON_INTERACTIVE=true; shift ;;
    *) usage ;;
  esac
done
REGIONS="${REGIONS:-${AWS_REGION:-}}"
need REGIONS "Regions (space separated)"

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

TARGETS=""
for region in ${REGIONS}; do
  vpc=$(aws ec2 describe-vpcs --region "${region}" \
    --filters Name=is-default,Values=true --query 'Vpcs[0].VpcId' --output text)
  if [ "${vpc}" = "None" ]; then
    echo "${region}: no default VPC"
    continue
  fi
  # In use: deleting would fail midway
  enis=$(aws ec2 describe-network-interfaces --region "${region}" \
    --filters Name=vpc-id,Values="${vpc}" --query 'length(NetworkInterfaces)' --output text)
  if [ "${enis}" != "0" ]; then
    echo "${region}: ${vpc} in use (${enis} network interfaces), skipped"
    continue
  fi
  echo "${region}: ${vpc}"
  TARGETS="${TARGETS} ${region}:${vpc}"
done

if [ -z "${TARGETS}" ]; then
  echo "Nothing to delete"
  exit 0
fi

echo
echo "AWS account : ${AWS_ACCOUNT_ID} (profile: ${AWS_PROFILE:-default})"
confirm "Delete the default VPCs above?"

for target in ${TARGETS}; do
  region=${target%%:*}
  vpc=${target#*:}
  ec2() { aws ec2 "$@" --region "${region}"; }

  for igw in $(ec2 describe-internet-gateways \
    --filters Name=attachment.vpc-id,Values="${vpc}" --query 'InternetGateways[].InternetGatewayId' --output text); do
    ec2 detach-internet-gateway --internet-gateway-id "${igw}" --vpc-id "${vpc}"
    ec2 delete-internet-gateway --internet-gateway-id "${igw}"
  done
  for subnet in $(ec2 describe-subnets \
    --filters Name=vpc-id,Values="${vpc}" --query 'Subnets[].SubnetId' --output text); do
    ec2 delete-subnet --subnet-id "${subnet}"
  done
  ec2 delete-vpc --vpc-id "${vpc}"
  echo "${region}: ${vpc} deleted"
done
