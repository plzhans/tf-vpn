.PHONY: install fmt lint type test test-shared test-functions security ci build

install:      ## 의존성 설치 (lock 기반)
	uv sync

fmt:
	uv run ruff format .

lint:         ## 포맷 검사 + 린트 + 보안 룰
	uv run ruff format --check .
	uv run ruff check .

# 함수마다 handler / service / models 모듈 이름이 같아 패키지별로
type:
	uv run mypy shared
	@for d in functions/*/ ; do \
	  echo "== type $$d" ; \
	  ( cd "$$d" && uv run mypy src tests ) || exit 1 ; \
	done

test-shared:
	uv run pytest shared/tests

# 함수 디렉터리에서 격리 실행 (import 경로 = 런타임과 같게 src)
test-functions:
	@for d in functions/*/ ; do \
	  echo "== test $$d" ; \
	  ( cd "$$d" && uv run pytest ) || exit 1 ; \
	done

test: test-shared test-functions

security:
	uv run pip-audit

ci: lint type test

build:        ## dist/<함수>/fn_<함수>.zip (terraform 이 읽는다)
	bash scripts/build.sh
