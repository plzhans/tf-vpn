# DEVELOP

구현 설명. 사용 방법(런북)은 [README.md](README.md).

## 구조

```
terraform/
├── com.hcl                      # 공통: AWS 리전 코드, state 버킷 이름 규칙, remote state, terraform.source
├── modules/aws/                 # 기본 모듈 (인프라 객체 하나 단위)
│   ├── vpc/  subnet/  internet-gateway/  route-table/
│   ├── security-group/
│   ├── iam-role/  iam-instance-profile/
│   └── eip/  eip-association/  ec2-instance/
└── aws/                         # 조합 (서비스 단위 유닛)
    ├── env.hcl                  # 환경 값 (환경변수 / .env 에서 읽음) + versions/provider 생성
    ├── vpc/     vpc_vpn.hcl
    ├── subnet/  subnet_vpn.hcl         → vpc
    ├── igw/     igw_vpn.hcl            → vpc
    ├── rtb/     rtb_vpn.hcl            → vpc, subnet, igw
    ├── sg/      sg_wireguard.hcl       → vpc
    ├── iam/     iam_wireguard.hcl      (role + instance profile)
    ├── eip/     eip_wireguard.hcl
    └── ec2/     ec2_wireguard.hcl      → subnet, sg, iam, eip (rtb 이후 실행)
        └── templates/wireguard.sh.tftpl
.github/
├── workflows/terraform.yml      # CI
└── actions/setup-tools/         # terraform / terragrunt 설치 + 캐시
```

유닛 폴더 규칙:

| 파일 | 역할 |
|---|---|
| `<서비스>_<이름>.hcl` | 리소스 정의. 다른 유닛은 key 로 가리킨다 (예: `sg_keys = ["wireguard"]`) |
| `terragrunt.hcl` | 구현: `*_*.hcl` 수집, dependency output 으로 key → ID 변환, 템플릿 렌더링 |
| `main.tf` | 모듈 연결만 (`each.value.x` 전달, 같은 유닛 모듈 간 참조) |
| `variable.tf` / `output.tf` | 선언만 (output 은 `module.x` 를 그대로 노출) |

리소스를 추가할 때는 해당 유닛 폴더에 `<서비스>_<이름>.hcl` 을 하나 더 만든다 (예: `sg/sg_bastion.hcl`).

다른 인프라를 추가할 때는 `terraform/<cloud>/env.hcl` 과 `terraform/modules/<cloud>/` 를 같은 방식으로 만든다.

## 환경 값

[terraform/aws/env.hcl](terraform/aws/env.hcl) 이 환경변수에서 읽는다. 로컬은 `.env` (direnv 또는 Makefile 이 로드), CI 는 Repository Variables.

| 변수 | 기본값 | 설명 |
|---|---|---|
| `AWS_ACCOUNT_ID` | (필수) | 배포 계정. provider `allowed_account_ids`, state 버킷 이름 |
| `AWS_REGION` | `ap-northeast-2` | [com.hcl](terraform/com.hcl) `aws_region_codes` 에 있어야 함 |
| `ENVIRONMENT` | `prod` | `Environment` 태그 |
| `RESOURCE_PREFIX` | `hvpn` | 리소스 이름 접두사 |

state 버킷: `<RESOURCE_PREFIX>-tfstate-<AWS_ACCOUNT_ID>-<리전코드>` (S3 native lock, `use_lockfile`).

## 로컬 실행

`.env` 를 만들고 `AWS_ACCOUNT_ID`, `AWS_PROFILE` 등을 채운다.

```bash
cp .env.example .env
```

| 명령 | 내용 |
|---|---|
| `make fmt` / `make fmt-fix` | 포맷 검사 / 수정 |
| `make validate` | 검증 (인프라 접속 없음) |
| `make plan` | 변경 확인 |
| `make apply` | 배포 |
| `make output` | ec2 output (EIP 는 `terragrunt output --working-dir terraform/aws/eip`) |
| `make destroy` | 삭제 |

state 버킷이 없으면 첫 실행 때 terragrunt 가 생성 여부를 묻는다.

## WireGuard

- 설정(포트, 터널 대역, 클라이언트 수, DNS, AllowedIPs, 수동 peer)은 [ec2_wireguard.hcl](terraform/aws/ec2/ec2_wireguard.hcl) 의 `wireguard_conf`. SG 포트도 여기서 읽는다.
- userdata([wireguard.sh.tftpl](terraform/aws/ec2/templates/wireguard.sh.tftpl)) 가 서버/클라이언트 키를 생성하고 `/etc/wireguard/clients/client<N>.conf` 를 만든다. 로그는 `/var/log/user-data.log`.
- userdata 가 바뀌면 인스턴스를 다시 만든다 (`user_data_replace_on_change`). 키도 새로 생성되므로 클라이언트 설정을 다시 받아야 한다.
- EIP 는 별도 유닛이라 인스턴스를 다시 만들어도 Endpoint 는 바뀌지 않는다.
- 인스턴스 접속은 SSH 없이 SSM (instance profile 에 SSM 권한).

## 주의

- 저장소가 public 이면 Actions 로그와 `plan.log` 를 누구나 볼 수 있다. VPN 키는 서버 안에서만 만들어져 로그에 나오지 않지만, 계정 ID 와 리소스 구성은 보인다.
- 리전 / 이름은 Repository Variables (`AWS_REGION`, `RESOURCE_PREFIX`, `ENVIRONMENT`) 로 바꾼다. `RESOURCE_PREFIX` 를 바꾸면 README 6단계의 인스턴스 이름(`hvpn-ec2-wireguard`)도 바뀐다.
- README 6단계는 `aws ssm send-command` 로 conf 를 읽는다. 출력은 SSM 명령 기록(Run Command)에 남는다.
- 모든 리소스에 `ManagedByTerraform = "True"` 태그: provider `default_tags`. 예외 처리: EC2 `volume_tags` 는 `aws_default_tags` 를 직접 합치고, state 버킷(terragrunt 생성)은 `s3_bucket_tags`.
- 받은 `client1.conf` 는 `.gitignore` (`*.conf`) 로 커밋되지 않는다.

## CI (GitHub Actions)

[.github/workflows/terraform.yml](.github/workflows/terraform.yml)

| Job | 언제 | 인프라 접속 | 내용 |
|---|---|---|---|
| validate | 모든 브랜치 push | 안 함 | `make fmt` + `make validate` (init -backend=false) |
| plan | main push | 함 (OIDC) | `run --all --backend-bootstrap plan` → `plan.log` 아티팩트 + Job Summary |
| apply | plan 성공 후 | 함 (OIDC) | Environment `production` 승인자가 승인해야 실행 |
| destroy | apply 성공 후 | 함 (OIDC) | Environment `destroy` 승인자가 승인하면 전체 삭제. 승인 안 하면 대기 (30일 후 만료) |

[.github/workflows/destroy-nightly.yml](.github/workflows/destroy-nightly.yml): 매일 19:00 UTC(04:00 KST) 승인 없이 전체 삭제. 수동 실행 가능. `main` 토큰으로 역할을 쓴다.

- destroy job 은 concurrency 그룹에 넣지 않는다 (승인 대기가 다음 plan / apply 를 막지 않게). 동시 실행은 state 잠금이 막는다.
- 배포된 것이 없을 때 destroy 가 실패하지 않도록 dependency `mock_outputs_allowed_terraform_commands` 에 `destroy` 포함.
- `destroy` Environment 가 없으면 GitHub 가 보호 규칙 없이 자동 생성해 승인 없이 실행된다. 반드시 먼저 만든다.

- plan 은 동시 실행 제한 없음 (`-lock=false`). apply 는 `concurrency: terraform-deploy` (취소 없음) 로 한 번에 하나씩 순서대로 실행한다.
- `--backend-bootstrap`: state 버킷이 없으면 첫 실행 때 만든다.
- plan 파일(`-out`)은 apply 에 재사용하지 않는다. 의존 유닛이 아직 없으면 plan 에 mock 값이 들어가 그대로 apply 할 수 없기 때문 (state 를 유닛별로 나눈 구조의 한계). plan 은 열람용으로 `plan.log` 아티팩트(7일 보관)와 Job Summary 에 남기고, apply 는 `run --all apply` 가 의존 순서대로 실제 값으로 다시 계산한다.
- mock(`mock_outputs`)은 `validate` / `plan` / `init` / `destroy` 에만 허용한다. 유닛 하나만 plan 해도 의존 유닛이 없으면 mock 으로 돌고, `apply` 에는 쓰이지 않는다.

### OIDC

CI 는 GitHub OIDC 토큰으로 배포 역할을 assume 한다 (장기 액세스 키 없음). Identity provider 와 역할은 [scripts/setup-aws-github-oidc.sh](scripts/setup-aws-github-oidc.sh) 로 사람이 한 번 만든다 (멱등: 있으면 건너뛰고, 역할 신뢰 정책은 덮어씀).

신뢰 정책은 아래 `sub` 만 허용한다 (다른 브랜치 / fork / PR 은 assume 불가):

```json
"StringEquals": { "token.actions.githubusercontent.com:aud": "sts.amazonaws.com" },
"StringLike": { "token.actions.githubusercontent.com:sub": [
  "repo:<owner>/<repo>:ref:refs/heads/main",
  "repo:<owner>/<repo>:environment:production",
  "repo:<owner>/<repo>:environment:destroy",
  "repo:<owner>@<owner id>/<repo>@<repo id>:ref:refs/heads/main",
  "repo:<owner>@<owner id>/<repo>@<repo id>:environment:production",
  "repo:<owner>@<owner id>/<repo>@<repo id>:environment:destroy"
]}
```

- 최근 저장소는 GitHub immutable subject 가 켜져 있어 `sub` 가 `repo:owner@<id>/repo@<id>:...` 로 온다 (`gh api repos/<owner>/<repo>/actions/oidc/customization/sub` 로 확인). 스크립트가 GitHub API 에서 ID 를 읽어 두 형식을 모두 넣는다.

- plan / destroy-nightly 는 environment 가 없으므로 `ref:refs/heads/main`, apply / destroy 는 각 environment 이름으로 토큰이 발급된다.
- 역할을 Terraform(CI) 으로 관리하지 않는 이유: CI 자신의 자격 증명이라 잘못 바꾸면 스스로 잠긴다.

### 캐시

[.github/actions/setup-tools](.github/actions/setup-tools/action.yml)

| 대상 | 방식 | 키 |
|---|---|---|
| terraform / terragrunt 바이너리 | `actions/cache` (`.ci-bin`) | `.terraform-version`, `.terragrunt-version` |
| provider | `TG_PROVIDER_CACHE=1` (terragrunt provider cache server) + `actions/cache` | `.terraform.lock.hcl` 해시 |

provider cache server 를 쓰는 이유: `TF_PLUGIN_CACHE_DIR` 는 `run --all` 병렬 init 에서 동시 쓰기가 안전하지 않다.

### lock 파일

`.terraform.lock.hcl` 은 CI(linux_amd64) 와 로컬(darwin) 해시를 모두 담아야 한다. 없으면 CI 에서 provider cache 사용 시 checksum 오류가 난다.

provider 버전을 바꾸면 의존성 없는 유닛(`vpc`) 하나에서 lock 파일을 만든다. `run --all` 로 하면 dependency output 이 필요한 유닛이 실패한다. `AWS_ACCOUNT_ID` 는 접속하지 않으므로 더미 값이다.

```bash
cd terraform/aws/vpc
AWS_ACCOUNT_ID=000000000000 terragrunt init -backend=false
AWS_ACCOUNT_ID=000000000000 terragrunt providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=darwin_amd64
```

모든 유닛이 같은 provider 를 쓰므로 나머지 유닛에 복사한다.

```bash
for u in ../*/; do cp .terraform.lock.hcl "$u"; done
```
