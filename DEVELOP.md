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
scripts/
└── bootstrap-github-oidc.sh     # GitHub Actions ↔ AWS OIDC 최초 설정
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
- 받은 `client1.conf` 는 `.gitignore` (`*.conf`) 로 커밋되지 않는다.

## CI (GitHub Actions)

[.github/workflows/terraform.yml](.github/workflows/terraform.yml)

| Job | 언제 | 인프라 접속 | 내용 |
|---|---|---|---|
| validate | 모든 브랜치 push | 안 함 | `make fmt` + `make validate` (init -backend=false) |
| plan | main push | 함 (OIDC) | `run --all --backend-bootstrap plan` → `plan.log` 아티팩트 + Job Summary |
| apply | plan 성공 후 | 함 (OIDC) | Environment `production` 승인자가 승인해야 실행 |

- plan / apply 는 `concurrency: terraform-deploy` 로 동시 실행을 막는다.
- `--backend-bootstrap`: state 버킷이 없으면 첫 실행 때 만든다.

### OIDC 부트스트랩

[scripts/bootstrap-github-oidc.sh](scripts/bootstrap-github-oidc.sh). 여러 번 실행해도 된다 (있으면 건너뛰고, 신뢰 정책 / 승인자는 덮어씀).

| 단계 | 대상 | 내용 |
|---|---|---|
| 1 | AWS | IAM OIDC provider `token.actions.githubusercontent.com` (audience `sts.amazonaws.com`) |
| 2 | AWS | 배포 역할 `github-actions-<repo>` 생성 / 신뢰 정책 갱신 |
| 3 | AWS | 권한 정책 연결 (기본 `AdministratorAccess`) |
| 4 | GitHub (gh 로그인 시) | Repository Variables `AWS_ROLE_ARN`, `AWS_ACCOUNT_ID` |
| 5 | GitHub (gh 로그인 시) | Environment `production` 생성, 승인자 = `gh` 로그인 사용자 |

신뢰 정책은 아래 두 `sub` 만 허용한다 (다른 브랜치 / fork 는 assume 불가):

```json
"StringEquals": { "token.actions.githubusercontent.com:aud": "sts.amazonaws.com" },
"StringLike": { "token.actions.githubusercontent.com:sub": [
  "repo:<owner>/<repo>:ref:refs/heads/main",
  "repo:<owner>/<repo>:environment:production"
]}
```

- plan job 은 environment 가 없으므로 `ref:refs/heads/main`, apply job 은 `environment: production` 이므로 `environment:production` 으로 토큰이 발급된다.
- 역할을 CI 가 관리하지 않는 이유: CI 자신의 자격 증명이라 잘못 바꾸면 스스로 잠긴다. 리소스도 2개뿐이라 state 없이 CLI 로 둔다.

옵션 (환경변수):

| 변수 | 기본값 | 설명 |
|---|---|---|
| `GITHUB_REPO` | git remote origin | `owner/repo` |
| `ROLE_NAME` | `github-actions-<repo>` | 배포 역할 이름 |
| `POLICY_ARN` | `arn:aws:iam::aws:policy/AdministratorAccess` | 역할에 연결할 정책 |
| `GH_ENV_NAME` | `production` | apply 용 Environment |
| `SKIP_GH` | - | `1` 이면 GitHub 설정 생략 (출력된 값을 직접 등록) |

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
