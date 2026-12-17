# ---------------------------------------------------------------------------
# 사용법: make <target> [CLOUD=aws]
#   예) make plan / make apply / make destroy CLOUD=aws
# ---------------------------------------------------------------------------
# .env 를 환경변수로 불러온다 (direnv 없이 make 로 실행할 때)
-include .env
export

CLOUD   ?= aws
TF_DIR  := terraform
ENV_DIR := $(TF_DIR)/$(CLOUD)

.PHONY: hooks fmt fmt-fix validate plan apply destroy output

# 커밋 전 fmt 검사 훅 켜기 (clone 마다 한 번)
hooks:
	git config core.hooksPath .githooks

fmt:
	terraform fmt -check -diff -recursive $(TF_DIR)
	terragrunt hcl fmt --check --diff --working-dir $(TF_DIR)

fmt-fix:
	terraform fmt -recursive $(TF_DIR)
	terragrunt hcl fmt --working-dir $(TF_DIR)

validate:
	terragrunt run --all --working-dir $(ENV_DIR) -- init -backend=false
	terragrunt run --all --no-auto-init --working-dir $(ENV_DIR) -- validate

plan:
	terragrunt run --all --non-interactive --working-dir $(ENV_DIR) -- plan

apply:
	terragrunt run --all --non-interactive --working-dir $(ENV_DIR) -- apply

destroy:
	terragrunt run --all --working-dir $(ENV_DIR) -- destroy

output:
	terragrunt output --working-dir $(ENV_DIR)/vpn-node
