#!/usr/bin/env bash
# GitHub Actions(CI) 가 AWS 에 배포할 수 있게 GitHub OIDC 를 등록한다 (계정당 한 번)
#
# 사용법:
#   aws login --region <배포 리전>
#   ./scripts/setup-aws-github-oidc.sh <GitHub 저장소>
#
# 예:
#   ./scripts/setup-aws-github-oidc.sh plzhans/tf-vpn
set -euo pipefail

GITHUB_REPO="${1:?GitHub 저장소를 넣어주세요. 예: ./scripts/setup-aws-github-oidc.sh plzhans/tf-vpn}"
ROLE_NAME="github-actions-tf-vpn"
OIDC_URL="token.actions.githubusercontent.com"

AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
OIDC_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:oidc-provider/${OIDC_URL}"

echo "AWS 계정 : ${AWS_ACCOUNT_ID}"
echo "저장소   : ${GITHUB_REPO}"
echo

# 1. Identity provider (GitHub Actions 토큰을 AWS 가 믿게 한다)
echo "[1/3] Identity provider"
if aws iam get-open-id-connect-provider --open-id-connect-provider-arn "${OIDC_ARN}" > /dev/null 2>&1; then
  echo "      이미 있음"
else
  aws iam create-open-id-connect-provider \
    --url "https://${OIDC_URL}" \
    --client-id-list sts.amazonaws.com > /dev/null
  echo "      만듦"
fi

# 2. 배포 역할 (내 저장소의 main 브랜치, production 승인 단계에서만 사용 가능)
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

echo "[2/3] 배포 역할 ${ROLE_NAME}"
if aws iam get-role --role-name "${ROLE_NAME}" > /dev/null 2>&1; then
  aws iam update-assume-role-policy --role-name "${ROLE_NAME}" --policy-document "${TRUST_POLICY}"
  echo "      이미 있음 → 신뢰 정책 갱신"
else
  aws iam create-role --role-name "${ROLE_NAME}" --assume-role-policy-document "${TRUST_POLICY}" > /dev/null
  echo "      만듦"
fi

# 3. 권한
echo "[3/3] 권한 AdministratorAccess"
aws iam attach-role-policy --role-name "${ROLE_NAME}" --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
echo "      연결함"

echo
echo "GitHub 저장소 Settings → Secrets and variables → Actions → Variables 에 등록:"
echo "  AWS_ROLE_ARN   = arn:aws:iam::${AWS_ACCOUNT_ID}:role/${ROLE_NAME}"
echo "  AWS_ACCOUNT_ID = ${AWS_ACCOUNT_ID}"
echo "  AWS_REGION     = ${AWS_REGION:-$(aws configure get region || echo '<배포 리전>')}"
