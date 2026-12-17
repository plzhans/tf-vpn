#!/usr/bin/env bash
# Register GitHub OIDC in AWS so GitHub Actions (CI) can deploy (once per account)
#
# Usage:
#   aws login --region <deploy region>
#   ./scripts/setup-aws-github-oidc.sh
set -euo pipefail

ROLE_NAME="github-actions-tf-vpn"
OIDC_URL="token.actions.githubusercontent.com"

# GitHub repository: always ask
read -r -p "GitHub repository (owner/repo or URL): " GITHUB_REPO

# Accept any of these and turn them into owner/repo:
#   owner/repo, /owner/repo
#   https://github.com/owner/repo(.git)
#   github.com/owner/repo
#   git@github.com:owner/repo.git
#   ssh://git@github.com/owner/repo.git
GITHUB_REPO=$(echo "${GITHUB_REPO}" | sed -E \
  -e 's#^[[:space:]]+|[[:space:]]+$##g' \
  -e 's#^[a-z+]+://##' \
  -e 's#^[^@/]+@##' \
  -e 's#^github\.com[:/]##' \
  -e 's#\.git/?$##' \
  -e 's#^/+|/+$##g')

if [[ ! "${GITHUB_REPO}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
  echo "Invalid repository: '${GITHUB_REPO}' (expected owner/repo)" >&2
  exit 1
fi

# AWS account: the one you are logged in to
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
OIDC_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:oidc-provider/${OIDC_URL}"

echo "AWS account : ${AWS_ACCOUNT_ID}"
echo "Repository  : ${GITHUB_REPO}"
read -r -p "Continue? [y/N]: " ANSWER
if [[ ! "${ANSWER}" =~ ^[Yy]$ ]]; then
  echo "Aborted"
  exit 1
fi
echo

# 1. Identity provider (lets AWS trust GitHub Actions tokens)
echo "[1/3] Identity provider"
if aws iam get-open-id-connect-provider --open-id-connect-provider-arn "${OIDC_ARN}" > /dev/null 2>&1; then
  echo "      already exists"
else
  aws iam create-open-id-connect-provider \
    --url "https://${OIDC_URL}" \
    --client-id-list sts.amazonaws.com > /dev/null
  echo "      created"
fi

# 2. Deploy role (usable only from the repo's main branch and production environment)
TRUST_POLICY=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Federated": "${OIDC_ARN}" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": { "${OIDC_URL}:aud": "sts.amazonaws.com" },
      "StringLike": { "${OIDC_URL}:sub": [
        "repo:${GITHUB_REPO}:ref:refs/heads/main",
        "repo:${GITHUB_REPO}:environment:production"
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

# 3. Permissions
echo "[3/3] Policy AdministratorAccess"
aws iam attach-role-policy --role-name "${ROLE_NAME}" --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
echo "      attached"

DEPLOY_REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-$(aws configure get region 2> /dev/null || true)}}"

echo
echo "Done. Values for GitHub Variables (step 3)."
if [ -z "${DEPLOY_REGION}" ]; then
  echo "AWS_REGION is unknown: set it to your deploy region after pasting."
fi
echo "Paste into your terminal to use them as shell variables:"
echo
echo "export GITHUB_REPO=${GITHUB_REPO}"
echo "export AWS_ROLE_ARN=arn:aws:iam::${AWS_ACCOUNT_ID}:role/${ROLE_NAME}"
echo "export AWS_ACCOUNT_ID=${AWS_ACCOUNT_ID}"
echo "export AWS_REGION=${DEPLOY_REGION}"
