#!/usr/bin/env bash
# 함수마다 dist/<함수>/fn_<함수>.zip (함수 src + hvpn-common + 의존성. boto3 는 런타임 내장)
# 이름이 고정이라 terraform 이 이 경로를 읽는다. 내용이 같으면 zip 도 같은 바이트 (source_code_hash 가 안 바뀜)
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

DIST_DIR="$ROOT_DIR/dist"
# 함수 유닛 lambda_<함수>.hcl 의 architecture 와 같게 (runtime 은 유닛이 함수 .python-version 을 읽는다)
PLATFORM="aarch64-manylinux2014"

rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

for fn_dir in functions/*/ ; do
  fn_name="$(basename "$fn_dir")"
  echo ">> $fn_name"
  build="$(mktemp -d)"
  py_version="$(tr -d '[:space:]' < "$fn_dir/.python-version")"

  cp -R "$fn_dir/src/." "$build/"
  # uv.lock 버전 그대로 (함수 pyproject dependencies + hvpn-common 의존성)
  pkg="$(sed -n 's/^name = "\(.*\)"/\1/p' "$fn_dir/pyproject.toml" | head -1)"
  uv export --quiet --frozen --no-dev --no-emit-workspace --no-hashes --package "$pkg" -o "$build/.requirements.txt"
  uv pip install --quiet --python-platform "$PLATFORM" --python-version "$py_version" \
    --target "$build" -r "$build/.requirements.txt"
  uv pip install --quiet --python-platform "$PLATFORM" --python-version "$py_version" \
    --target "$build" --no-deps "$ROOT_DIR/shared"
  rm "$build/.requirements.txt"

  find "$build" -type d \( -name "__pycache__" -o -name "*.dist-info" -o -name "tests" \) -prune -exec rm -rf {} +

  mkdir -p "$DIST_DIR/$fn_name"
  uv run --no-project python - "$build" "$DIST_DIR/$fn_name/fn_${fn_name}.zip" <<'PY'
import os
import sys
import zipfile

src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, dirs, files in os.walk(src):
        dirs.sort()
        for f in sorted(files):
            path = os.path.join(root, f)
            info = zipfile.ZipInfo(os.path.relpath(path, src), date_time=(1980, 1, 1, 0, 0, 0))
            info.external_attr = 0o644 << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(path, "rb") as fh:
                z.writestr(info, fh.read())
PY
  rm -rf "$build"
  echo "   -> dist/$fn_name/fn_${fn_name}.zip"
done
