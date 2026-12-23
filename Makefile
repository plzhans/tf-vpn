# .env 는 make 가 안 읽는다: 로컬은 계정 폴더 .envrc (direnv)
WORKING_DIR ?=

# 비우면 terragrunt 가 저장소 전체(모든 계정)를 잡는다
check-working-dir:
	@test -n "$(WORKING_DIR)" || { echo "WORKING_DIR is not set: run make in an account folder (or pass WORKING_DIR=<dir>)" >&2; exit 1; }

.PHONY: check-working-dir cli-test tf-fmt tf-validate tf-test tf-scan tf-bootstrap tf-init tf-plan tf-apply tf-destroy tf-destroy-node tf-destroy-all tf-output tf-lock tf-clean

# modules/ 는 계정 밖: 루트에서 WORKING_DIR=terraform
tf-fmt: check-working-dir
	terraform fmt -recursive $(WORKING_DIR)
	terragrunt hcl fmt --working-dir $(WORKING_DIR)

tf-validate: check-working-dir
	terraform fmt -check -diff -recursive $(WORKING_DIR)
	terragrunt hcl fmt --check --diff --working-dir $(WORKING_DIR)
	AWS_ACCOUNT_ID=$${AWS_ACCOUNT_ID:-000000000000} terragrunt run --all --working-dir $(WORKING_DIR) -- init -backend=false
	AWS_ACCOUNT_ID=$${AWS_ACCOUNT_ID:-000000000000} terragrunt run --all --no-auto-init --working-dir $(WORKING_DIR) -- validate

# 모듈은 계정 밖: WORKING_DIR=terraform/modules
tf-test: check-working-dir
	@set -e; for d in $$(find $(WORKING_DIR) -type d -name tests -not -path "*/.terraform/*" -not -path "*/.terragrunt-cache/*" -exec dirname {} \; | sort); do \
		echo "== test $$d"; \
		terraform -chdir=$$d init -backend=false -input=false >/dev/null; \
		terraform -chdir=$$d test; \
	done

cli-test:
	uv run --project apps/hvpn-admin-cli pytest -q apps/hvpn-admin-cli

tf-scan: check-working-dir
	@scripts/tf-scan.sh $(WORKING_DIR)

tf-bootstrap: check-working-dir
	terragrunt backend bootstrap --all --non-interactive --working-dir $(WORKING_DIR)

# tf-validate / tf-scan 이 backend 없이 init 한 캐시면 terragrunt 가 init 을
# 건너뛰어 plan 이 "Backend initialization required" 로 실패한다
tf-init: check-working-dir
	terragrunt run --all --non-interactive --working-dir $(WORKING_DIR) -- init -reconfigure -input=false

tf-plan: tf-init
	terragrunt run --all --non-interactive --working-dir $(WORKING_DIR) -- plan

tf-apply: tf-init
	terragrunt run --all --non-interactive --working-dir $(WORKING_DIR) -- apply

tf-destroy: tf-init
	terragrunt run --all --working-dir $(WORKING_DIR) -- destroy

# 노드 (전 리전) 만. vpn-network / vpc / ssm-parameter / budget / iam / DNS 레코드는 남는다
tf-destroy-node: tf-init
	terragrunt run --all --working-dir $(WORKING_DIR)/vpn-node -- destroy

# budget, iam 까지. ssm-parameter 는 빠진다 (scripts/delete-ssm-parameters.sh)
tf-destroy-all: tf-init
	DESTROY_ALL=true terragrunt run --all --working-dir $(WORKING_DIR) -- destroy

# WORKING_DIR 은 계정 폴더여야 한다
tf-output: tf-init
	@for d in $(WORKING_DIR)/vpn-node/.terragrunt-stack/*/terragrunt.hcl; do d=$${d%/terragrunt.hcl}; r=$${d##*/}; \
		o=$$(terragrunt output -json nodes --working-dir $$d --log-level error 2>/dev/null); \
		if [ -n "$$o" ] && [ "$$o" != "{}" ]; then echo "== $$r"; echo "$$o"; \
			if [ -n "$(strip $(VPN_NODE_DOMAIN))" ]; then terragrunt output -json records --working-dir $(WORKING_DIR)/cloudflare/vpn-node-dns/.terragrunt-stack/$$r --log-level error; fi; \
		fi; \
	done

# WORKING_DIR 은 계정 폴더. 클라우드마다 유닛 하나에서 만들어 같은 클라우드 유닛과 terraform/units/<cloud>/ 에 복사
LOCK_PLATFORMS = -platform=linux_amd64 -platform=darwin_arm64 -platform=darwin_amd64
tf-lock: check-working-dir
	@set -e; export AWS_ACCOUNT_ID=$${AWS_ACCOUNT_ID:-000000000000}; \
	terragrunt stack generate --non-interactive --working-dir $(WORKING_DIR) >/dev/null; \
	for cloud in aws cloudflare; do \
		if [ $$cloud = aws ]; then units=$$(find $(WORKING_DIR) -name terragrunt.hcl -not -path "*/.terragrunt-cache/*" -not -path "*/.terragrunt-stack/*" -not -path "$(WORKING_DIR)/cloudflare/*" -exec dirname {} \; | sort); \
		else units=$$(find $(WORKING_DIR)/cloudflare -name terragrunt.hcl -not -path "*/.terragrunt-cache/*" -exec dirname {} \; | sort); fi; \
		src=$$(echo "$$units" | head -1); \
		echo "== $$cloud: $$src"; \
		terragrunt run --non-interactive --working-dir $$src -- init -backend=false -upgrade >/dev/null; \
		terragrunt run --non-interactive --no-auto-init --working-dir $$src -- providers lock $(LOCK_PLATFORMS); \
		for d in $$(echo "$$units" | grep -v /.terragrunt-stack/) $$(ls -d terraform/units/$$cloud/*/); do d=$${d%/}; [ $$d = $$src ] || cp $$src/.terraform.lock.hcl $$d/; done; \
	done; \
	for d in $$(find terraform/modules -name versions.tf -not -path "*/.terraform/*" -exec dirname {} \; | sort); do \
		echo "== $$d"; terraform -chdir=$$d providers lock $(LOCK_PLATFORMS) >/dev/null; \
	done

tf-clean: check-working-dir
	find $(WORKING_DIR) -type d -name .terragrunt-cache -prune -exec rm -rf {} +
	find $(WORKING_DIR) -type d -name .terraform -prune -exec rm -rf {} +
