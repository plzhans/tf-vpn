#!/usr/bin/env bash
# mark: settings.json 의 `if` 로 terraform/ 아래 Edit|Write 때만 불린다
# stop: exit 2 = Claude 의 종료를 막고 stderr 를 돌려준다
set -uo pipefail

root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel)}"
cd "$root" || exit 0
input=$(cat 2>/dev/null || true)
[ -z "$input" ] && input='{}'

session=$(jq -r '.session_id // "manual"' <<<"$input")
list="$(git rev-parse --git-dir)/claude-tf-verify-$session"

verify() {
  local units=() all=0 modules=0 f u s
  while IFS= read -r f; do
    u=$(dirname "$f")
    case "$f" in
      terraform/modules/*) all=1 modules=1; continue ;;
      # 유닛 구현은 그걸 쓰는 스택 (terragrunt.stack.hcl source) 으로 검증
      terraform/units/*)
        while [ "$u" != terraform/units ] && [ ! -f "$u/terragrunt.hcl" ]; do u=$(dirname "$u"); done
        for s in $(grep -rl --include=terragrunt.stack.hcl "${u#terraform/}\"" terraform); do units+=("$(dirname "${s#terraform/}")"); done
        continue ;;
    esac
    while [ "$u" != terraform ] && [ "$u" != . ] && [ ! -f "$u/terragrunt.hcl" ] && [ ! -f "$u/terragrunt.stack.hcl" ]; do u=$(dirname "$u"); done
    case "$u" in
      terraform/*) units+=("${u#terraform/}") ;;
      *) all=1 ;;
    esac
  done < <(sort -u "$1")
  if [ "$all" = 1 ]; then
    units=()
    while IFS= read -r u; do units+=("${u#terraform/}"); done < <(find terraform \( -name terragrunt.hcl -o -name terragrunt.stack.hcl \) -not -path '*/.terragrunt-cache/*' -not -path '*/.terragrunt-stack/*' -not -path 'terraform/modules/*' -not -path 'terraform/units/*' -exec dirname {} \;)
  fi
  # validate 는 접속 안 해서 더미
  export AWS_ACCOUNT_ID="${AWS_ACCOUNT_ID:-000000000000}"
  local rc=0
  terraform fmt -check -recursive terraform 2>&1 || rc=1
  terragrunt hcl fmt --check --working-dir terraform 2>&1 || rc=1
  for u in $(printf '%s\n' "${units[@]}" | sort -u); do
    # 스택은 리전 유닛이 모두 같은 코드라 만든 것 중 하나만
    if [ -f "terraform/$u/terragrunt.stack.hcl" ]; then
      terragrunt stack generate --log-level error --working-dir "terraform/$u" >/dev/null 2>&1 || rc=1
      u=$(ls -d "terraform/$u"/.terragrunt-stack/*/ 2>/dev/null | head -1); u=${u%/}; u=${u#terraform/}
      [ -n "$u" ] || continue
    fi
    [ -f "terraform/$u/terragrunt.hcl" ] || continue
    echo "== validate $u"
    terragrunt run --log-level error --working-dir "terraform/$u" -- init -backend=false >/dev/null 2>&1
    terragrunt run --no-auto-init --log-level error --working-dir "terraform/$u" -- validate -no-color 2>&1 || rc=1
  done
  if [ "$modules" = 1 ]; then
    make -s tf-test WORKING_DIR=terraform/modules 2>&1 || rc=1
  fi
  return $rc
}

case "${1:-}" in
  mark)
    f=$(jq -r '.tool_input.file_path // empty' <<<"$input")
    [ -z "$f" ] && exit 0
    case "$f" in
      *.tf) terraform fmt "$f" >/dev/null 2>&1 || true ;;
      *.hcl) terragrunt hcl fmt --file "$f" >/dev/null 2>&1 || true ;;
    esac
    echo "${f#"$root"/}" >>"$list"
    exit 0
    ;;

  stop)
    [ -s "$list" ] || exit 0
    # 이미 한 번 막았으면 통과 (무한 루프 방지). 목록은 남긴다
    if [ "$(jq -r '.stop_hook_active // false' <<<"$input")" = "true" ]; then
      exit 0
    fi
    if ! out=$(verify "$list"); then
      {
        echo "tf-verify: 검증 실패. 고친 뒤 다시 확인하세요."
        echo "$out" | sed 's/\x1b\[[0-9;]*m//g' | tail -40
      } >&2
      exit 2
    fi
    rm -f "$list"
    exit 0
    ;;
esac
exit 0
