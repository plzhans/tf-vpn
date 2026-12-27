#!/usr/bin/env bash
# Delete everything in the account that Terraform did not create (nuke/aws-nuke.yaml).
# Without --delete it only lists.
set -euo pipefail
. "$(dirname "$0")/../scripts/lib.sh"
load_dotenv

usage() {
  echo "Usage: $0 [--profile <profile>] [--delete] [--non-interactive]" >&2
  exit 1
}

DELETE=false
while [ $# -gt 0 ]; do
  case "$1" in
    --profile) [ $# -ge 2 ] || usage; export AWS_PROFILE="$2"; unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN; shift 2 ;;
    --delete) DELETE=true; shift ;;
    --non-interactive) NON_INTERACTIVE=true; shift ;;
    *) usage ;;
  esac
done

for cmd in aws-nuke jq; do
  command -v "${cmd}" > /dev/null || { echo "${cmd} is not installed" >&2; exit 1; }
done

need AWS_ACCOUNT_ID "AWS account ID"
# Not asked: a typo would delete the server key and peers. Same default as env.hcl
PREFIX=$(echo "${PREFIX:-HVPN}" | tr '[:lower:]' '[:upper:]')
# An odd value would silently break the keep filters
[[ "${AWS_ACCOUNT_ID}" =~ ^[0-9]{12}$ ]] || { echo "Invalid AWS_ACCOUNT_ID: '${AWS_ACCOUNT_ID}'" >&2; exit 1; }
[[ "${PREFIX}" =~ ^[A-Z0-9-]+$ ]] || { echo "Invalid PREFIX: '${PREFIX}'" >&2; exit 1; }

if [ -z "${AWS_ACCESS_KEY_ID:-}" ]; then
  creds=$(aws configure export-credentials --format env)
  eval "${creds}"
fi
# aws-nuke rejects a profile together with keys
unset AWS_PROFILE

WORK_DIR=$(mktemp -d)
trap 'rm -rf "${WORK_DIR}"' EXIT
CONFIG="${WORK_DIR}/config.yaml"
LOG="${WORK_DIR}/nuke.jsonl"
sed -e "s/__ACCOUNT_ID__/${AWS_ACCOUNT_ID}/g" -e "s/__PREFIX__/${PREFIX}/g" \
  "$(dirname "$0")/aws-nuke.yaml" > "${CONFIG}"

echo "AWS account : ${AWS_ACCOUNT_ID}"
echo "Keep        : ManagedBy=Terraform / Bootstrap, ${PREFIX}-*"
args=()
if [ "${DELETE}" = true ]; then
  confirm "Delete everything else?"
  args+=(--no-dry-run)
fi

# --quiet: kept SSM parameters carry user / device names and CI logs are public
status=0
aws-nuke run --config "${CONFIG}" --default-region us-east-1 \
  --no-prompt --no-alias-check --quiet --json --max-wait-retries 120 \
  ${args[@]+"${args[@]}"} > "${LOG}" 2>&1 || status=$?

# Last state of each resource
REPORT=$(jq -rRn '
  [inputs | fromjson? | select(type == "object" and has("state_code") and .state != "filtered")]
  | group_by([.type, .owner, .name, (with_entries(select(.key | startswith("prop:"))))])
  | map(last)
  | (map(.msg) | group_by(.) | map("\(.[0]): \(length)") | join(", ")) as $total
  | "Total \(length)" + (if length > 0 then " (\($total))" else "" end),
    "",
    (if length > 0 then "| Result | Type | Region | Name |", "|---|---|---|---|" else empty end),
    (.[] | "| \(.msg) | \(.type) | \(.owner) | \(.name // .["prop:Name"] // "" | gsub("\\|"; "\\|")) |")
' "${LOG}")
echo
echo "${REPORT}"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  # Summary limit is 1 MiB
  { [ "${DELETE}" = true ] && echo "## aws-nuke" || echo "## aws-nuke (dry-run)"; echo; echo "${REPORT}" | head -n 3000; } >> "${GITHUB_STEP_SUMMARY}"
fi

if [ "${status}" -ne 0 ]; then
  echo >&2
  echo "aws-nuke failed (exit ${status})" >&2
  jq -rR '. as $line | (fromjson? // {msg: $line, level: "error"}) | select((has("state_code") | not) and (.level == "error" or .level == "fatal")) | [.msg, .error] | map(select(. != null)) | join(": ")' "${LOG}" | tail -n 50 >&2
  exit "${status}"
fi
