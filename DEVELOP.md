# DEVELOP

구현 설명. 사용 방법(런북)은 [README.md](README.md).

## 구조

```
terraform/
├── com.hcl                      # 공통 상수 (AWS 리전 코드), terraform.source. 다른 파일을 읽지 않는다
├── modules/aws/
│   ├── vpc/  subnet/  internet-gateway/  route-table/     # 기본 모듈 (map → for_each)
│   ├── security-group/  cloudwatch-log-group/
│   ├── eip/                     # instance_id 가 있으면 붙인다
│   ├── ec2/                     # EC2 + IAM 역할(<이름>-role) + instance profile. 외부 역할 ARN 주입 가능
│   ├── iam/                     # IAM 역할 + instance profile
│   ├── ssm-parameter-retained/  # 값은 처음에만 넣고 수정 추적 안 함, 삭제 방지
│   └── vpn-node/                # 컴포지트: VPN 서버 (nodes 의 key 마다 network + instance 연결)
│       ├── network/             # vpc, subnet, igw, rtb (생성 플래그 / 기존 vpc_id, subnet_id)
│       └── instance/            # sg, ec2(+ 역할), eip
│           └── templates/wireguard.sh.tftpl
└── aws/                         # 유닛
    ├── env.hcl                  # 환경 값, VPN 리전 표, remote state, provider / 리전별 모듈 생성 (com.hcl 을 읽는다)
    ├── vpn-server-key/ vpn_server_key.hcl  # 서버 키 파라미터 (기본 리전, destroy 제외). key → 파라미터
    └── vpn-node/  vpn_node.hcl         → vpn-server-key. VPN 리전마다 vpn-node 한 벌
.github/
├── workflows/terraform.yml      # CI
└── actions/setup-tools/         # terraform / terragrunt 설치 + 캐시
```

모듈 규칙:

- 모든 모듈은 `for_each` 기반이다. 입력은 "논리 key → 설정" map (`vpcs`, `subnets`, `instances`, `nodes` ...) 이고, 한 번에 여러 개를 만든다. output 도 같은 key 의 map (`module.vpc.vpcs["<key>"].id`).
- 공통 태그는 모듈의 `tags`, 항목별 태그는 항목의 `tags` (합쳐서 붙인다).
- 기본 모듈은 다른 모듈을 참조하지 않는다. 모듈을 조합하는 건 컴포지트(`vpn-node`) 뿐이다.
- 만들지 않을 때는 빈 map 을 넘긴다 (`count` 를 쓰지 않는다).

VPN 노드 한 벌 (노드 key 마다. 유닛은 리전마다 key `wireguard` 하나):

```
vpc → subnet → igw → rtb(0.0.0.0/0 → igw) → sg(WireGuard UDP) → ec2(userdata, IAM 역할) → eip(ec2 에 연결)
```

- [vpn_node.hcl](terraform/aws/vpn-node/vpn_node.hcl) 은 `network` / `instance` 두 블록으로 나뉘고, 모듈 입력도 `nodes[*].network` / `nodes[*].instance` 로 나뉜다.
- 이름: `<prefix>-<종류>-<key>` (예: `hvpn-sg-wireguard`, `hvpn-eip-wireguard`). 네트워크 리소스는 VPC 이름을 접두사로 맞춘다: `hvpn-vpc-wireguard`, `hvpn-vpc-wireguard-igw`, `hvpn-vpc-wireguard-sbn-public`, `hvpn-vpc-wireguard-rtb-public` (기존 VPC 면 그 VPC 의 Name 태그).
- 네트워크는 [env.hcl](terraform/aws/env.hcl) `vpn_regions` 의 리전마다 `network` 에 `vpc_cidr` (vpc / subnet / igw / rtb 새로 생성. 유닛이 모듈의 `create` 플래그를 켠다), `vpc_id` (그 VPC 에 서브넷 + 라우트 테이블만, IGW 필요), `subnet_id` (그대로 사용, 퍼블릭 서브넷. VPC 는 서브넷에서 알아냄) 로 지정한다. `vpc_id` 와 `subnet_id` 를 같이 쓰면 서브넷의 VPC 와 같은지 검사한다. 빈 값, 지정 누락, `vpc_cidr` 와 기존 ID 를 섞은 경우는 plan 에서 에러 (실수로 VPC 를 만들지 않도록).
- 노드마다 EIP(고정 공인 IP) 하나. 클라이언트 설정의 `Endpoint` 가 된다. EIP 는 EC2 와 별개 리소스라 인스턴스를 다시 만들어도 주소가 유지된다 (새 인스턴스로 다시 붙는다).
- 노드 안의 순서는 Terraform 이 모듈 참조로 처리한다. 유닛 간에는 `vpn-node` → `vpn-server-key` 순서만 있다 (`dependencies`, output / mock 없음).
- EC2 역할은 `ec2` 모듈이 `<EC2 이름>-role` 로 만든다 (instance profile 은 `<EC2 이름>-profile`). IAM 은 글로벌이라 EC2 이름에 리전을 넣는다 (`hvpn-ec2-wireguard-ap-south-1` → `hvpn-ec2-wireguard-ap-south-1-role`). 외부 역할을 쓰려면 `iam.role_arn` 을 준다 (역할을 만들지 않고, 정책도 붙이지 않는다).
- VPN 과 관계없는 노드는 `vpn-node` 에 넣지 않고 별도 모듈 / 유닛으로 만든다 (같은 기본 모듈을 조합). 다른 노드와 네트워크를 같이 쓰려면 네트워크를 따로 만들고 `vpn_regions` 의 `network` 에 `vpc_id` / `subnet_id` 로 넘긴다.

유닛 폴더 규칙:

| 파일 | 역할 |
|---|---|
| `<서비스>_<이름>.hcl` | 설정 값 (예: `vpn_node.hcl`) |
| `terragrunt.hcl` | 구현: 설정 수집, dependency output 으로 key → 이름/ID 변환 |
| `main.tftpl` | 리전별 유닛의 모듈 연결. VPN 리전마다 렌더링해 이어 붙여 `main.tf` 가 된다 |
| `outputs.tftpl` | 리전별 유닛의 output. 리전 → `module.x` map (`outputs.tf` 로 생성) |
| `variable.tf` | 선언만 |

다른 인프라를 추가할 때는 `terraform/<cloud>/env.hcl` 과 `terraform/modules/<cloud>/` 를 같은 방식으로 만든다.

## 환경 값

[terraform/aws/env.hcl](terraform/aws/env.hcl) 이 환경변수에서 읽는다. 로컬은 `.env` (direnv 또는 Makefile 이 로드), CI 는 Repository Variables.

| 변수 | 기본값 | 설명 |
|---|---|---|
| `AWS_ACCOUNT_ID` | (필수) | 배포 계정. provider `allowed_account_ids`, state 버킷 이름 |
| `AWS_REGION` | `ap-northeast-2` | 기본 리전. state 버킷, 기본 provider, WireGuard 키(Parameter Store). [com.hcl](terraform/com.hcl) `aws_region_codes` 에 있어야 함 |
| `ENVIRONMENT` | `prod` | `Environment` 태그 |
| `RESOURCE_PREFIX` | `hvpn` | 리소스 이름 접두사 |

state 버킷: `<RESOURCE_PREFIX>-tfstate-<AWS_ACCOUNT_ID>-<기본 리전코드>` (S3 native lock, `use_lockfile`). 모든 VPN 리전의 state 가 이 버킷 하나에 들어간다.

VPN 리전과 리전별 대역(network, tunnel_cidr) 은 env.hcl `vpn_regions`, WireGuard 공통 값(port, client_dns) 은 env.hcl `wireguard_server`. 인스턴스 타입 / AMI / WireGuard 허용 대역은 [vpn_node.hcl](terraform/aws/vpn-node/vpn_node.hcl). 클라이언트는 Parameter Store (아래 WireGuard).

## 멀티 리전

- VPN 리전은 [env.hcl](terraform/aws/env.hcl) 의 `vpn_regions` 표 (리전 → `network`, `tunnel_cidr`). 블록이 있으면 그 리전에 노드를 만든다. 리전마다 대역을 고정해 두면 리전 순서와 상관없이 대역이 유지되고, 나중에 리전끼리 연결해도 겹치지 않는다.
- 참조 방향은 env.hcl → com.hcl 한쪽뿐이다. com.hcl 은 공통 상수(`aws_region_codes`)와 `terraform.source` 만 두고, 환경 값이 필요한 설정은 env.hcl 이 한다.
- [env.hcl](terraform/aws/env.hcl) 이 `provider.tf` 를 만든다: 기본 provider (`AWS_REGION`) + `vpn_regions` 표의 리전 alias (`aws.<리전코드>`, 예: `aws.aps1`).
- Terraform 은 `for_each` 모듈에 리전마다 다른 provider 를 줄 수 없어서, `vpn-node` 유닛은 `main.tftpl` 을 `vpn_regions` 의 리전마다 렌더링해 모듈 블록을 만든다 (`module "vpn_node_aps1"`, `module "vpn_node_apne1"` ...). 템플릿 변수는 `region`, `vpn_region_code`.
- 리전 공통 값은 `vpn_node.hcl`. 서브넷 AZ 는 `network.az_suffix` (생략하면 리전 + `a`).
- 모든 리전의 노드가 `vpn-node` state 하나에 들어간다.
- 리전을 추가하면 다음 apply 에서 그 리전에 노드 한 벌이 만들어진다.
- 리전 삭제: `vpn_regions` 에서 블록을 지우고 apply → 그 리전의 노드가 지워진다. provider 는 com.hcl 의 모든 리전에 미리 만들어 두므로 (쓰지 않는 provider 는 실행되지 않는다) 모듈이 없어져도 삭제할 수 있다. plan 에서 destroy 대상을 확인한다.
- 야간 destroy 는 state 에 있는 리소스를 지우므로, 아직 지우지 않은 리전의 블록은 남겨 둬야 한다.
- opt-in 리전(홍콩, 자카르타 등)은 계정에서 활성화한 뒤 `aws_region_codes` 에 한 줄 추가한다.

## 로컬 실행

처음 한 번 `make hooks` 를 실행하면 커밋 전에 `make fmt` 검사가 돈다 (`.githooks/pre-commit`, `.tf`/`.hcl` 이 staged 일 때만). 고칠 때는 `make fmt-fix`. CI 도 `tf:validate` 에서 같은 검사를 한다.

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
| `make output` | VPN 노드 output (리전별 public_ip, endpoint, instance_id) |
| `make destroy` | 삭제 |

state 버킷이 없으면 첫 실행 때 terragrunt 가 생성 여부를 묻는다.

## WireGuard

- 서버 설정은 [env.hcl](terraform/aws/env.hcl): 포트 / DNS 는 `wireguard_server`, 터널 대역은 `vpn_regions` 의 `tunnel_cidr`. SG 포트도 같은 값을 쓴다.
- 키는 기본 리전(`AWS_REGION`) 의 SSM Parameter Store 에 둔다. Terraform 은 키를 다루지 않는다 (state / userdata 에 키가 없다).

  | 경로 | 타입 | 내용 |
  |---|---|---|
  | `/<prefix>/<env>/wireguard/server/private-key` | SecureString (`aws/ssm`) | 서버 개인키 (모든 리전 공용). Terraform(`vpn-server-key`) 이 `UNSET` 으로 만들고, 처음 뜬 노드가 키를 채운다 |
  | `/<prefix>/<env>/wireguard/server/public-key` | String | 서버 공개키. Terraform 이 만들고 노드가 개인키에 맞춰 갱신 |
  | `/<prefix>/<env>/wireguard/clients/<이름>` | String | `{"public_key":"...","host":10}`. 사용자가 등록 |

- 노드 role 의 인라인 정책 `wireguard-keys`: `server/*` Get/Put, `clients/*` GetParametersByPath ([instance/main.tf](terraform/modules/aws/vpn-node/instance/main.tf)).
- 클라이언트 주소 = `tunnel_cidr` + `host` (리전마다 대역이 달라도 기기별 번호는 같다). 개인키는 기기 밖으로 나가지 않는다.
- `vpn-server-key` 유닛은 파라미터만 만든다: [vpn_server_key.hcl](terraform/aws/vpn-server-key/vpn_server_key.hcl) 에 key(논리 이름) → 파라미터로 선언하고 `ssm-parameter-retained` 모듈에 map 그대로 넘긴다. output `parameters["<key>"]` 로 조회. 값 수정은 추적하지 않고 (`ignore_changes`), 개인키는 write-only(`value_wo`) 라 state 에 값이 없다.
- `vpn-server-key` 는 destroy 에서 제외 (`exclude { actions = ["destroy"] }`) + `prevent_destroy`. CI destroy / 야간 destroy 후에도 서버 키가 남아 클라이언트 설정이 그대로다. 완전히 지우려면 콘솔 / CLI 로 파라미터를 지우고 state 에서 뺀다.
- 노드의 `wg-sync.timer` 가 부팅 때와 5분마다 돈다 (`/usr/local/sbin/wg-sync`, `journalctl -u wg-sync`).
  - 서버 키: 평소에는 파라미터 버전만 본다 (복호화 / KMS 요청 없음). 버전이 바뀌면 다시 읽어 `wg syncconf` 로 반영 → 키 교체가 5분 안에 모든 노드에 반영된다. 값이 `UNSET` 이면 키를 만들어 채운다 (여러 리전이 동시에 채우면 마지막 값으로 다음 동기화 때 맞춰진다). 키 형식이 아닌 값은 덮어쓰지 않고 실패한다.
  - 클라이언트: `clients/*` 를 `[Peer]` 로 반영 (연결 유지, 재배포 불필요). 값이 잘못되었거나 `host` 가 범위 밖 / 중복이면 그 항목은 건너뛴다 (중복은 겹친 항목 모두).
- userdata([wireguard.sh.tftpl](terraform/modules/aws/vpn-node/instance/templates/wireguard.sh.tftpl)) 는 Terraform 주입 값을 대문자 템플릿 변수로 받아 `/etc/default/wg-node` 에 쓰고, 이후에는 그 환경변수만 쓴다. 키는 로그에 남지 않는다.
- 비용: 표준 파라미터 / 표준 처리량 API / `aws/ssm` 키는 무료. 복호화는 키 버전이 바뀔 때만 한다.
- 서버 키 교체: 개인키 파라미터 값을 `UNSET` 으로 바꾸면 노드가 새 키를 만든다 (모든 클라이언트의 피어 공개키를 고쳐야 한다): `aws ssm put-parameter --name /hvpn/prod/wireguard/server/private-key --type SecureString --value UNSET --overwrite`
- userdata 가 바뀌면 인스턴스를 다시 만든다 (`user_data_replace_on_change`). 서버 키는 Parameter Store 에서 다시 읽으므로 클라이언트 설정은 그대로다. 로그는 `/var/log/user-data.log`.
- EIP 는 EC2 와 별개 리소스라 인스턴스를 다시 만들어도 Endpoint 는 바뀌지 않는다.
- 클라이언트 DNS 는 기본(`client_dns = null`) 이 노드 VPC 의 AWS DNS (VPC 대역 .2). 요청이 터널 → 서버 NAT → VPC DNS 로 가서 AWS 밖으로 나가지 않고 비용도 없다. `client_allowed_ips` 를 일부 대역만으로 줄이면 DNS 주소(VPC 대역)도 포함해야 한다.
- CloudWatch Agent: 모듈 기본은 끔, 이 저장소의 노드는 [vpn_node.hcl](terraform/aws/vpn-node/vpn_node.hcl) 에서 켠다 (`cloudwatch_agent.enabled = true`). 켜면 userdata 가 설치하고, 로그 그룹을 만들고, 노드 role 에 `CloudWatchAgentServerPolicy` 를 붙인다. 끄면 셋 다 없다 (로그는 인스턴스의 파일로만 남는다).
  - 지표 (`CWAgent` 네임스페이스, `InstanceId` 차원): `mem_used_percent`, `disk_used_percent` (`/`). CPU / 네트워크는 기본 EC2 지표로 본다.
  - 로그: `/var/log/user-data.log`, `/var/log/wg-sync.log` → 로그 그룹 `/<prefix>/<env>/vpn-node` (노드 리전, Terraform 이 생성, 보관 7일), 스트림 `<인스턴스ID>/user-data`, `<인스턴스ID>/wg-sync`. 설정은 `cloudwatch_agent.log_group_name`, `cloudwatch_agent.log_retention_days`.
  - 비용: 사용자 지정 지표는 노드당 2개 (시간 단위 비례 과금, 매일 destroy 되므로 월 요금보다 훨씬 적다). 로그는 양이 적다.
- 인스턴스 접속은 SSM Session Manager 만 (instance profile 에 SSM 권한). SSH 포트와 키페어는 없다.

## 주의

- 저장소가 public 이면 Actions 로그와 `plan.log` 를 누구나 볼 수 있다. VPN 키는 서버 안에서만 만들어져 로그에 나오지 않지만, 계정 ID 와 리소스 구성은 보인다.
- 기본 리전 / 이름은 Repository Variables (`AWS_REGION`, `RESOURCE_PREFIX`, `ENVIRONMENT`) 로, VPN 리전은 env.hcl `vpn_regions` 로 바꾼다. `RESOURCE_PREFIX` / `ENVIRONMENT` 를 바꾸면 README 4, 6단계의 파라미터 경로(`/hvpn/prod/wireguard/...`)와 EIP 이름(`hvpn-eip-wireguard`)도 바뀐다.
- 모든 리소스에 `ManagedByTerraform = "True"` 태그: provider `default_tags`. 예외 처리: EC2 `volume_tags` 는 `aws_default_tags` 를 직접 합치고, state 버킷(terragrunt 생성)은 `s3_bucket_tags`.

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

provider 버전을 바꾸면 의존성 없는 유닛(`vpn-server-key`) 에서 lock 파일을 만든다. `AWS_ACCOUNT_ID` 는 접속하지 않으므로 더미 값이다.

```bash
cd terraform/aws/vpn-server-key
AWS_ACCOUNT_ID=000000000000 terragrunt init -backend=false
AWS_ACCOUNT_ID=000000000000 terragrunt providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=darwin_amd64
```

모든 유닛이 같은 provider 를 쓰므로 나머지 유닛에 복사한다.

```bash
for u in ../*/; do cp .terraform.lock.hcl "$u"; done
```
