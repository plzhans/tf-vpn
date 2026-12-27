#!/usr/bin/env bash
# 유닛 폴더만 스캔하면 생성 코드와 입력값이 없어 대부분 놓친다
# 그래서 terragrunt 캐시를 입력값(tfvars)과 함께 스캔
set -euo pipefail

dir=${1:-.}
root=$(cd "$(dirname "$0")/.." && pwd)
export AWS_ACCOUNT_ID="${AWS_ACCOUNT_ID:-000000000000}"
export DEPENDENCY_OUTPUTS_SKIP=true
rc=0

# 대상에서 빠진 리전 폴더가 남지 않게
terragrunt stack clean --log-level error --working-dir "$dir" >/dev/null
terragrunt stack generate --log-level error --working-dir "$dir" >/dev/null

while IFS= read -r unit; do
  echo "== scan ${unit#*terraform/}"
  terragrunt run --log-level error --working-dir "$unit" -- init -backend=false >/dev/null
  rendered=$(terragrunt render --log-level error --working-dir "$unit" --format json)
  # 실행 위치 = .terragrunt-cache/<해시>/<해시>/<cloud>/<모듈> (생성 파일이 있는 곳)
  cache=$(find "$unit/.terragrunt-cache" -name provider.tf -not -path '*/.terraform/*' -exec dirname {} \; | head -1)
  [ -n "$cache" ] && [ -f "$cache/provider.tf" ] || { echo "캐시를 못 찾음: $unit"; rc=1; continue; }
  # terraform.tfvars.json 금지: plan / apply 가 자동으로 읽어
  # terragrunt 입력을 덮는다 (더미 계정 / 옛 값으로 배포)
  jq '.inputs' <<<"$rendered" >"$cache/scan.tfvars.json"
  trivy config --quiet --exit-code 1 --ignorefile "$root/.trivyignore.yaml" \
    --tf-vars "$cache/scan.tfvars.json" "$cache" || rc=1
done < <(find "$dir" -name terragrunt.hcl -not -path '*/.terragrunt-cache/*' -exec dirname {} \; | sort)

exit $rc
