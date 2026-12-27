#!/usr/bin/env bash
# terraform destroy keeps these on purpose. State is not touched:
# the next apply makes them again (new server key)
# Run from terraform/accounts/<account> (reads its .env)
set -euo pipefail
. "$(dirname "$0")/lib.sh"
load_dotenv

usage() {
  echo "Usage: $0 [--profile <profile>] [--prefix <prefix>] [--env <env>] [--region <main region>] [--non-interactive]" >&2
  exit 1
}

while [ $# -gt 0 ]; do
  case "$1" in
    --profile) [ $# -ge 2 ] || usage; export AWS_PROFILE="$2"; shift 2 ;;
    --prefix) [ $# -ge 2 ] || usage; PREFIX="$2"; shift 2 ;;
    --env) [ $# -ge 2 ] || usage; ENV="$2"; shift 2 ;;
    --region) [ $# -ge 2 ] || usage; AWS_MAIN_REGION="$2"; shift 2 ;;
    --non-interactive) NON_INTERACTIVE=true; shift ;;
    *) usage ;;
  esac
done

need PREFIX "Prefix" HVPN
need ENV "Environment" PRD
need AWS_MAIN_REGION "Main region (holds the parameters)" ap-south-1

NAME_PREFIX="$(echo "${PREFIX}-${ENV}" | tr '[:lower:]' '[:upper:]')"
PARAM_PATH="/${NAME_PREFIX}"

NAMES=$(aws ssm get-parameters-by-path --region "${AWS_MAIN_REGION}" --path "${PARAM_PATH}" --recursive \
  --query 'Parameters[].Name' --output text | tr '\t' '\n' | sed '/^$/d')
if [ -z "${NAMES}" ]; then
  echo "Nothing under ${PARAM_PATH}/ in ${AWS_MAIN_REGION}"
  exit 0
fi

printf '%s\n' "${NAMES}" | sed 's/^/  /'
echo
echo "AWS account : $(aws sts get-caller-identity --query Account --output text) (profile: ${AWS_PROFILE:-default})"
echo "Server keys go too: every client needs a new config after the next deploy"
confirm "Delete these $(printf '%s\n' "${NAMES}" | wc -l | tr -d ' ') parameters of ${NAME_PREFIX} in ${AWS_MAIN_REGION}?"

# delete-parameters takes 10 at a time
printf '%s\n' "${NAMES}" | xargs -n 10 aws ssm delete-parameters --region "${AWS_MAIN_REGION}" \
  --query 'DeletedParameters' --output text --names >/dev/null
echo "Deleted"
