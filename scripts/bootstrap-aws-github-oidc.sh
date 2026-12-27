#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "$0")/lib.sh"
load_dotenv

usage() {
  echo "Usage: $0 [--profile <profile>] [--repo <owner/repo or URL>] [--non-interactive]" >&2
  exit 1
}
while [ $# -gt 0 ]; do
  case "$1" in
    --profile) [ $# -ge 2 ] || usage; export AWS_PROFILE="$2"; shift 2 ;;
    --repo) [ $# -ge 2 ] || usage; GITHUB_REPO="$2"; shift 2 ;;
    --non-interactive) NON_INTERACTIVE=true; shift ;;
    *) usage ;;
  esac
done

ROLE_NAME="TerraformExecutionRole"
OIDC_URL="token.actions.githubusercontent.com"
# Created before Terraform can run: nuke/aws-nuke.yaml keeps it
BOOTSTRAP_TAGS=("Key=ManagedBy,Value=Bootstrap" "Key=CreatedBy,Value=bootstrap-aws-github-oidc.sh")

# git may not be installed
GIT_CONFIG_FILE="$(dirname "$0")/../.git/config"
DEFAULT_REPO=""
if [ -f "${GIT_CONFIG_FILE}" ]; then
  section=""
  while IFS= read -r line; do
    case "${line}" in
      "["*) section="${line}" ;;
      *=*)
        key=$(echo "${line%%=*}" | tr -d '[:space:]')
        value=$(echo "${line#*=}" | tr -d '[:space:]')
        if [ "${section}" = '[remote "origin"]' ] && [ "${key}" = "url" ]; then
          DEFAULT_REPO="${value}"
          break
        fi
        ;;
    esac
  done < "${GIT_CONFIG_FILE}"
fi
need GITHUB_REPO "GitHub repository (owner/repo or URL)" "${DEFAULT_REPO}"

repo=$(echo "${GITHUB_REPO}" | tr -d '[:space:]')
for front in "https://" "http://" "ssh://" "git@" "github.com/" "github.com:" "/"; do
  repo="${repo#"${front}"}"
done
for back in "/" ".git"; do
  repo="${repo%"${back}"}"
done
GITHUB_REPO="${repo}"

if [[ ! "${GITHUB_REPO}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
  echo "Invalid repository: '${GITHUB_REPO}' (expected owner/repo)" >&2
  exit 1
fi

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
OIDC_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:oidc-provider/${OIDC_URL}"

# Newer repos send sub as repo:owner@<id>/repo@<id>:...
# (immutable subject): allow both. Public repos only (no login)
GITHUB_IDS=$(curl -fsSL "https://api.github.com/repos/${GITHUB_REPO}" 2> /dev/null \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["owner"]["id"], d["id"])' 2> /dev/null || true)
if [ -n "${GITHUB_IDS}" ]; then
  read -r GITHUB_OWNER_ID GITHUB_REPO_ID <<< "${GITHUB_IDS}"
  GITHUB_REPO_IMMUTABLE="${GITHUB_REPO%%/*}@${GITHUB_OWNER_ID}/${GITHUB_REPO#*/}@${GITHUB_REPO_ID}"
else
  echo "Warning: could not read repository IDs from GitHub API. Only repo:${GITHUB_REPO}:... will be allowed." >&2
  GITHUB_REPO_IMMUTABLE="${GITHUB_REPO}"
fi

echo "AWS account : ${AWS_ACCOUNT_ID}"
echo "Repository  : ${GITHUB_REPO} (${GITHUB_REPO_IMMUTABLE})"
confirm "Continue?"
echo

echo "[1/3] Identity provider"
if aws iam get-open-id-connect-provider --open-id-connect-provider-arn "${OIDC_ARN}" > /dev/null 2>&1; then
  echo "      already exists"
else
  aws iam create-open-id-connect-provider \
    --url "https://${OIDC_URL}" \
    --client-id-list sts.amazonaws.com > /dev/null
  echo "      created"
fi
aws iam tag-open-id-connect-provider --open-id-connect-provider-arn "${OIDC_ARN}" --tags "${BOOTSTRAP_TAGS[@]}"

# :root = any principal of this account allowed to assume (SSO admin)
TRUST_POLICY=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "AWS": "arn:aws:iam::${AWS_ACCOUNT_ID}:root" },
    "Action": "sts:AssumeRole"
  }, {
    "Effect": "Allow",
    "Principal": { "Federated": "${OIDC_ARN}" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": { "${OIDC_URL}:aud": "sts.amazonaws.com" },
      "StringLike": { "${OIDC_URL}:sub": [
        "repo:${GITHUB_REPO}:ref:refs/heads/main",
        "repo:${GITHUB_REPO}:environment:production",
        "repo:${GITHUB_REPO}:environment:destroy",
        "repo:${GITHUB_REPO_IMMUTABLE}:ref:refs/heads/main",
        "repo:${GITHUB_REPO_IMMUTABLE}:environment:production",
        "repo:${GITHUB_REPO_IMMUTABLE}:environment:destroy"
      ]}
    }
  }]
}
EOF
)

echo "[2/3] Deploy role ${ROLE_NAME}"
if aws iam get-role --role-name "${ROLE_NAME}" > /dev/null 2>&1; then
  aws iam update-assume-role-policy --role-name "${ROLE_NAME}" --policy-document "${TRUST_POLICY}"
  echo "      already exists, trust policy updated"
else
  aws iam create-role --role-name "${ROLE_NAME}" --assume-role-policy-document "${TRUST_POLICY}" > /dev/null
  echo "      created"
fi
aws iam tag-role --role-name "${ROLE_NAME}" --tags "${BOOTSTRAP_TAGS[@]}"

echo "[3/3] Policy AdministratorAccess"
aws iam attach-role-policy --role-name "${ROLE_NAME}" --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
echo "      attached"

echo
echo "Done. Values for GitHub Variables / Secrets (step 3)."
echo "Paste into your terminal to set them as shell variables:"
echo
echo "GITHUB_REPO=${GITHUB_REPO}"
echo "TERRAFORM_ROLE_ARN=arn:aws:iam::${AWS_ACCOUNT_ID}:role/${ROLE_NAME}"
echo "AWS_ACCOUNT_ID=${AWS_ACCOUNT_ID}"
echo
echo "Same TERRAFORM_ROLE_ARN goes into terraform/accounts/<계정>/.env for local runs."
