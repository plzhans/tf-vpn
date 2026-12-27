# .env 는 make 가 안 읽는다: 로컬은 계정 폴더 .envrc (direnv)
WORKING_DIR ?=

# 비우면 terragrunt 가 저장소 전체를 잡는다 (catalog/units 원본은 values 가 없어 실패)
check-working-dir:
	@test -n "$(WORKING_DIR)" || { echo "WORKING_DIR is not set: run make in an account folder (or pass WORKING_DIR=<dir>)" >&2; exit 1; }

# SSO 프로필이면 자격 증명을 한 번 받아 넘긴다 (유닛마다 terraform 이 SSO 를 부르면 429 TooManyRequests)
# 이미 키가 있으면 (CI OIDC 등) 그대로
AWS_CREDS = [ -n "$$AWS_ACCESS_KEY_ID" ] || eval "$$(aws configure export-credentials --format env 2>/dev/null)";

.PHONY: check-working-dir cli-test lambda-ci lambda-build tf-fmt tf-fmt-check tf-validate tf-test tf-scan tf-bootstrap tf-init tf-plan tf-apply tf-destroy tf-destroy-node tf-destroy-all tf-lock tf-clean

# catalog/ 는 계정 밖: 루트에서 WORKING_DIR=terraform
tf-fmt: check-working-dir
	terraform fmt -recursive $(WORKING_DIR)
	terragrunt hcl fmt --working-dir $(WORKING_DIR)

tf-fmt-check: check-working-dir
	terraform fmt -check -diff -recursive $(WORKING_DIR)
	terragrunt hcl fmt --check --diff --working-dir $(WORKING_DIR)

# plan / apply 가 backend 로 init 한 캐시는 -backend=false 여도 backend 를 쓴다 (자격 증명 없으면 실패)
tf-validate: check-working-dir tf-clean tf-fmt-check
	@set -e; export AWS_ACCOUNT_ID=$${AWS_ACCOUNT_ID:-000000000000} DEPENDENCY_OUTPUTS_SKIP=true; \
	terragrunt run --all --working-dir $(WORKING_DIR) -- init -backend=false; \
	terragrunt run --all --no-auto-init --working-dir $(WORKING_DIR) -- validate

# 모듈은 계정 밖: WORKING_DIR=terraform/catalog/modules
tf-test: check-working-dir
	@set -e; for d in $$(find $(WORKING_DIR) -type d -name tests -not -path "*/.terraform/*" -not -path "*/.terragrunt-cache/*" -exec dirname {} \; | sort); do \
		echo "== test $$d"; \
		terraform -chdir=$$d init -backend=false -input=false >/dev/null; \
		terraform -chdir=$$d test; \
	done

cli-test:
	uv run --project apps/hvpn-admin-cli pytest -q apps/hvpn-admin-cli

# lint + type + test (lambdas/Makefile)
lambda-ci:
	$(MAKE) -C lambdas ci

# lambdas/dist/<함수>/fn_<함수>.zip. node_deregister 유닛이 읽는다
lambda-build:
	$(MAKE) -C lambdas build

tf-scan: check-working-dir
	@scripts/tf-scan.sh $(WORKING_DIR)

tf-bootstrap: check-working-dir
	$(AWS_CREDS) terragrunt backend bootstrap --all --non-interactive --working-dir $(WORKING_DIR)

# tf-validate / tf-scan 이 backend 없이 init 한 캐시면 terragrunt 가 init 을
# 건너뛰어 plan 이 "Backend initialization required" 로 실패한다
# stack generate 는 대상에서 빠진 리전 폴더를 지우지 않는다 (validate / lock 은 리전 전부를 만든다)
tf-init: check-working-dir
	terragrunt stack clean --working-dir $(WORKING_DIR) >/dev/null
	$(AWS_CREDS) terragrunt run --all --non-interactive --working-dir $(WORKING_DIR) -- init -reconfigure -input=false

tf-plan: lambda-build tf-init
	$(AWS_CREDS) terragrunt run --all --non-interactive --working-dir $(WORKING_DIR) -- plan

tf-apply: lambda-build tf-init
	$(AWS_CREDS) terragrunt run --all --non-interactive --working-dir $(WORKING_DIR) -- apply

tf-destroy: tf-init
	$(AWS_CREDS) terragrunt run --all --working-dir $(WORKING_DIR) -- destroy

# 노드 (전 리전) 만. 네트워크 / vpc / ssm-parameter / budget / iam 은 남는다
tf-destroy-node: tf-init
	$(AWS_CREDS) terragrunt run --all --filter name=node --working-dir $(WORKING_DIR) -- destroy

# vpc, 네트워크, budget, iam 까지. ssm-parameter 는 빠진다 (scripts/destroy-all-ssm-parameters.sh)
tf-destroy-all: tf-init
	$(AWS_CREDS) DESTROY_ALL=true terragrunt run --all --working-dir $(WORKING_DIR) -- destroy

# stack 유닛은 모두 aws provider 만 쓴다: env.hcl 리전과 상관없이 늘 있는 prd/vpc lock 을 원본에 복사
tf-lock: check-working-dir tf-clean
	@set -e; export AWS_ACCOUNT_ID=$${AWS_ACCOUNT_ID:-000000000000} DEPENDENCY_OUTPUTS_SKIP=true TG_PROVIDER_CACHE=1; \
	terragrunt run --all --non-interactive --working-dir $(WORKING_DIR) -- init -backend=false -upgrade; \
	terragrunt run --all --no-auto-init --non-interactive --working-dir $(WORKING_DIR) -- providers lock -platform=darwin_arm64 -platform=linux_arm64; \
	for d in terraform/catalog/units/aws/vpn-node/*/; do cp $(WORKING_DIR)/prd/vpc/.terraform.lock.hcl $$d; done

tf-clean: check-working-dir
	find $(WORKING_DIR) -type d -name .terragrunt-stack -prune -exec rm -rf {} +
	find $(WORKING_DIR) -type d -name .terragrunt-cache -prune -exec rm -rf {} +
	find $(WORKING_DIR) -type d -name .terraform -prune -exec rm -rf {} +
