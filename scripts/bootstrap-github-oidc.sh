#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# GitHub Actions → AWS OIDC 부트스트랩 (로컬에서 한 번, 관리자 자격 증명으로)
#   1. IAM OIDC provider (token.actions.githubusercontent.com) 생성
#   2. 배포 역할 생성 / 신뢰 정책 갱신
#        - main 브랜치 push (plan)
#        - Environment "production" (apply)
#      에서만 assume 가능
#   3. 권한 정책 연결
#   4. (gh 로그인 상태면) Repository Variables 등록: AWS_ROLE_ARN, AWS_ACCOUNT_ID
#   5. (gh 로그인 상태면) Environment "production" 생성 + 승인자(gh 로그인 사용자) 지정
#
# 여러 번 실행해도 된다 (있으면 건너뛰고, 신뢰 정책 / 승인자는 덮어씀)
#
# 사용법:
#   aws sso login --profile <프로필>
#   AWS_PROFILE=<프로필> ./scripts/bootstrap-github-oidc.sh
#
# 환경변수 (선택):
#   GITHUB_REPO   owner/repo        (기본: git remote origin 에서 추출)
#   ROLE_NAME     배포 역할 이름     (기본: github-actions-<repo>)
#   POLICY_ARN    연결할 권한 정책   (기본: AdministratorAccess)
#   GH_ENV_NAME   apply 용 Environment (기본: production)
#   SKIP_GH       1 이면 GitHub 설정(Variables, Environment) 안 함
# ---------------------------------------------------------------------------
set -euo pipefail

OIDC_HOST="token.actions.githubusercontent.com"

if [[ -z "${GITHUB_REPO:-}" ]]; then
  url=$(git remote get-url origin)
  GITHUB_REPO=$(echo "$url" | sed -E 's#(git@github\.com:|https://github\.com/)##; s#\.git$##')
fi
ROLE_NAME="${ROLE_NAME:-github-actions-${GITHUB_REPO#*/}}"
POLICY_ARN="${POLICY_ARN:-arn:aws:iam::aws:policy/AdministratorAccess}"
GH_ENV_NAME="${GH_ENV_NAME:-production}"

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
CALLER=$(aws sts get-caller-identity --query Arn --output text)
PROVIDER_ARN="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/${OIDC_HOST}"

echo "account : ${ACCOUNT_ID} (${CALLER})"
echo "repo    : ${GITHUB_REPO}"
echo "role    : ${ROLE_NAME}"
echo "policy  : ${POLICY_ARN}"
echo

# AWS_ACCOUNT_ID(.env) 가 있으면 대상 계정이 맞는지 확인
if [[ -n "${AWS_ACCOUNT_ID:-}" && "${AWS_ACCOUNT_ID}" != "000000000000" && "${AWS_ACCOUNT_ID}" != "${ACCOUNT_ID}" ]]; then
  echo "ERROR: .env AWS_ACCOUNT_ID(${AWS_ACCOUNT_ID}) 와 현재 자격 증명 계정(${ACCOUNT_ID}) 이 다르다" >&2
  exit 1
fi

# 1. OIDC provider
if aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$PROVIDER_ARN" >/dev/null 2>&1; then
  echo "[skip] OIDC provider 있음"
else
  # thumbprint 는 GitHub 의 경우 AWS 가 무시하지만, 구버전 API 가 필수로 요구해서 넣어둔다
  aws iam create-open-id-connect-provider \
    --url "https://${OIDC_HOST}" \
    --client-id-list sts.amazonaws.com \
    --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1 >/dev/null
  echo "[ok]   OIDC provider 생성"
fi

# 2. 역할 + 신뢰 정책
TRUST=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Federated": "${PROVIDER_ARN}" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": { "${OIDC_HOST}:aud": "sts.amazonaws.com" },
      "StringLike": {
        "${OIDC_HOST}:sub": [
          "repo:${GITHUB_REPO}:ref:refs/heads/main",
          "repo:${GITHUB_REPO}:environment:${GH_ENV_NAME}"
        ]
      }
    }
  }]
}
EOF
)

if aws iam get-role --role-name "$ROLE_NAME" >/dev/null 2>&1; then
  aws iam update-assume-role-policy --role-name "$ROLE_NAME" --policy-document "$TRUST"
  echo "[ok]   역할 있음 → 신뢰 정책 갱신"
else
  aws iam create-role --role-name "$ROLE_NAME" \
    --description "GitHub Actions deploy role for ${GITHUB_REPO}" \
    --assume-role-policy-document "$TRUST" \
    --max-session-duration 3600 >/dev/null
  echo "[ok]   역할 생성"
fi

# 3. 권한 정책
aws iam attach-role-policy --role-name "$ROLE_NAME" --policy-arn "$POLICY_ARN"
echo "[ok]   정책 연결"

ROLE_ARN="arn:aws:iam::${ACCOUNT_ID}:role/${ROLE_NAME}"

# 4~5. GitHub (Variables, Environment)
if [[ "${SKIP_GH:-}" != "1" ]] && command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
  gh variable set AWS_ROLE_ARN   --repo "$GITHUB_REPO" --body "$ROLE_ARN"
  gh variable set AWS_ACCOUNT_ID --repo "$GITHUB_REPO" --body "$ACCOUNT_ID"
  echo "[ok]   GitHub Variables 등록 (AWS_ROLE_ARN, AWS_ACCOUNT_ID)"

  GH_LOGIN=$(gh api user --jq .login)
  GH_USER_ID=$(gh api user --jq .id)
  echo "{\"reviewers\":[{\"type\":\"User\",\"id\":${GH_USER_ID}}]}" \
    | gh api -X PUT "repos/${GITHUB_REPO}/environments/${GH_ENV_NAME}" --input - >/dev/null
  echo "[ok]   GitHub Environment '${GH_ENV_NAME}' (승인자: ${GH_LOGIN})"
else
  echo "[skip] GitHub 설정: 직접 등록 필요"
  echo "       Variables  : AWS_ROLE_ARN=${ROLE_ARN}, AWS_ACCOUNT_ID=${ACCOUNT_ID}"
  echo "       Environment: ${GH_ENV_NAME} (Required reviewers 지정)"
fi

echo
echo "done: ${ROLE_ARN}"
