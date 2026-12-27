# DEVELOP

구현 설명. 사용 방법(런북)은 [README.md](README.md), 생기는 리소스 목록은 [RESOURCES.md](RESOURCES.md).

## 구조

Gruntwork 표준 구조다 ([catalog 예제](https://github.com/gruntwork-io/terragrunt-infrastructure-catalog-example), [live 예제](https://github.com/gruntwork-io/terragrunt-infrastructure-live-stacks-example)). 두 저장소를 이 저장소 하나에 넣어 `terraform/catalog` (정의) 와 `terraform/accounts` (호출) 로 나눈다.

```
terraform/
├── catalog/                                 # 정의 (직접 실행하지 않는다)
│   ├── modules/                             # 범용 모듈 (참고: universe-cp-tf-modules). tests/ (make tf-test WORKING_DIR=terraform/catalog/modules)
│   │   ├── aws/vpc/                         # VPC + IGW + 퍼블릭 서브넷 (map) + 라우트 (+ flow_log 를 켜면 Flow Logs). vpc_id 를 주면 그 VPC 에 보조 대역만
│   │   ├── aws/availability-zones/          # AZ 이름 (instance_type 을 주면 그 타입을 파는 AZ 만)
│   │   ├── aws/security-group/              # SG + ingress / egress 규칙 map
│   │   ├── aws/ec2-asg/                     # IAM 역할 + instance profile + 시작 템플릿 + ASG + 로그 그룹. user_data 는 렌더링된 문자열
│   │   ├── aws/lambda-function/             # Lambda + 로그 그룹 (+ role_arn 이 없으면 실행 역할). zip 또는 S3
│   │   ├── aws/eventbridge-rule/            # EventBridge 규칙 + 대상 (lambda_permission 이면 호출 권한)
│   │   ├── aws/account-region/              # opt-in 리전 켜기 (opt-in 리전만 골라서, 끄지 않는다)
│   │   ├── aws/iam-service-linked-role/     # 서비스 연결 역할. 이미 있으면 import
│   │   ├── aws/iam/                         # IAM 역할 + instance profile (지금 안 씀)
│   │   ├── aws/kms/                         # KMS 키 + alias map
│   │   ├── aws/budget/                      # AWS Budgets 예산 + 메일 알림
│   │   └── aws/ssm-parameter/               # 파라미터 map. retain = true 면 처음 값만, 삭제 방지. generate 면 랜덤 값 (write-only)
│   ├── units/                               # stack 이 찍는 유닛 (terragrunt.hcl 한 장 + lock 파일). 이름 / 정책 / 패턴 조합
│   │   └── aws/vpn-node/                    # vpn-node stack 이 찍는 유닛. 폴더 = 모듈 (인프라 종류), <종류>_<이름>.hcl = 인스턴스 설정
│   │       ├── availability-zones/ kms/ vpc/ security-group/
│   │       ├── ec2-asg/userdata/            # 노드 userdata 템플릿, agent 설정, files/ (노드에 놓을 스크립트 / systemd)
│   │       └── lambda/ eventbridge-rule/    # lambda_node_deregister.hcl (코드는 저장소 lambdas/), eventbridge_node_deregister.hcl
│   └── stacks/
│       └── vpn-node/terragrunt.stack.hcl    # 리전 VPN 한 벌: azs, kms → network, security_group → node_deregister → node_deregister_rule → node
└── accounts/                                # 호출 (여기서 run --all)
    ├── root.hcl                             # remote state (모든 클라우드 공통, AWS S3)
    ├── aws.hcl                              # aws provider / 버전 생성 (리전 = values.provider_region > 메인 리전 > state 리전)
    ├── regions.hcl                          # 리전 표: 숏코드, 대역 번호 (모든 계정 공통)
    └── main/                                # 계정 폴더. 통째로 복사해 계정을 늘린다 (그 폴더에서 make)
        ├── account.hcl                      # 계정 값: 계정 ID, state 리전 / 버킷, budget
        ├── Makefile .env.example .envrc     # 루트 Makefile 로 넘김 / 로컬 설정 예시 / direnv
        ├── _global/                         # 계정 전역 (환경 층 없음, 리전 = state 리전)
        │   ├── iam/terragrunt.hcl           # 서비스 연결 역할 (destroy 제외)
        │   └── budget/terragrunt.hcl        # 비용 예산 (destroy 제외)
        └── prd/                             # 환경
            ├── env.hcl                      # env, name_prefix, 메인 리전, vpn 대역 (+ 리전별 vpn_networks) / wireguard / 노드 기본값, lambda 로그 보관
            ├── account-region/              # vpn.regions 의 opt-in 리전 켜기 (메인 리전)
            ├── ssm-parameter/               # 서버 키, DEFAULT-REGION, CONFIG/NODES/<리전> (메인 리전, destroy 제외)
            ├── kms/                         # 메인 리전 로그 키 (logs_cmk_enabled + vpc_flow_logs 일 때만)
            ├── vpc/                         # 상시 VPC (메인 리전, 다른 서비스용)
            ├── vpn-node-marker/             # 리전 배포 기록 CP/REGIONS/<리전> (리전 유닛 뒤, destroy 제외)
            └── vpn-node/                    # terragrunt.stack.hcl: 리전마다 catalog/stacks/vpn-node, deployed_regions.hcl: 대상 리전 (env.hcl + 기록)
.github/
├── workflows/terraform.yml                  # CI (배포)
├── workflows/destroy.yml                    # 수동 삭제
└── actions/setup-tools/                     # terraform / terragrunt 설치 + 캐시
apps/                                        # 실행 단위 프로그램. 종류는 이름 접미사로 (-cli, -api, -web)
└── hvpn-admin-cli/                          # hvpn-admin 관리 명령 (uv 프로젝트, Typer)
    ├── pyproject.toml / uv.lock / .python-version
    ├── src/hvpn_admin/
    │   ├── app.py                           # 최상위 명령. 묶음을 add_typer 로 붙인다
    │   ├── commands/peer.py                 # peer add / config / remove / list / gc (SSM 에 바로, 공개키만)
    │   ├── peers.py                         # SSM 피어 저장 + host 예약 (명령과 분리)
    │   ├── client.py                        # 기기 설정 .conf / QR / zip (권한 600)
    │   └── keys.py / push.py                # 키 생성, 노드에 즉시 반영 (Run Command)
    └── tests/                               # pytest (make cli-test)
nuke/                                        # terraform 밖 리소스 매일 삭제: aws-nuke.sh (실행), aws-nuke.yaml (남길 것)
lambdas/                                     # Lambda 함수 (uv 워크스페이스, make lambda-ci / lambda-build)
├── pyproject.toml / uv.lock / Makefile      # ruff / mypy strict / pytest 설정, 워크스페이스 멤버 = shared, functions/*
├── scripts/build.sh                         # dist/<함수>/fn_<함수>.zip (arm64, uv.lock 버전, 같은 내용이면 같은 바이트)
├── shared/src/common/                       # hvpn-common: 예외, 로깅 (powertools, 민감 키 가림), boto3 client. 함수 zip 에 같이 들어간다
└── functions/<함수>/                        # 함수 하나 = 폴더 하나 (README 에 이벤트 / 환경 변수 / 권한)
    ├── src/handler.py                       # 진입점 (얇게: 파싱, 로그, 예외 → 재시도)
    ├── src/service.py / models.py / config.py # 로직 (event 를 모른다) / 이벤트 모델 (pydantic) / 환경 변수 (pydantic-settings)
    └── tests/unit/                          # 함수 폴더에서 따로 돈다 (import 경로 = 런타임과 같은 src)
```

층마다 하는 일:

| 층 | 하는 일 | 계산 |
|---|---|---|
| `catalog/modules` | 범용 리소스. 프로젝트를 모른다 | 리소스 자체의 기본값 / 파생값. tftest 로 검사 |
| `catalog/units` | 모듈 하나 + 이 프로젝트의 조합 (`include` + `terraform.source` + inputs + `exclude`) | 이름, IAM 정책, 이벤트 패턴, AZ → 서브넷 |
| `catalog/stacks` | 리전마다 반복되는 묶음, 유닛 사이 의존 (`autoinclude`) | 리전 대역, 리전 번호, 켜기 |
| `accounts` | 실제 값. 한 번만 만드는 건 일반 unit, 반복되는 건 stack 호출 | 없음 |

계층 `accounts/<계정>/<리전>/<환경>/<컴포넌트>` 에서 값은 그 층 파일에 둔다. 유닛은 `find_in_parent_folders` 로 위로 올라가며 읽는다:

| 파일 | 값 |
|---|---|
| `account.hcl` | `aws_account_id`, `terraform_role_arn`, `state_region`, `state_bucket`, `budget` |
| `regions.hcl` | `aws_regions` (리전 → `short_code`, `octet` 대역 세 번째 옥텟) |
| `env.hcl` | `project`, `prefix`, `env`, `name_prefix` (`<prefix>-<env>`), `aws_main_region`, `vpn.regions`, `vpn.vpc_cidr`, `vpn.tunnel_cidr`, `vpn.tunnel_port`, `vpn.tunnel_dns`, `vpn.node` (노드 기본값, `skip`), `vpn_networks` (리전별 VPC / 터널 대역, DNS: regions.hcl `octet` 으로 계산), `vpc_flow_logs` (기본 끔), `logs_cmk_enabled` (기본 끔) |
| stack `values` | 리전마다 다른 것: `egress = { enabled, instance_type, ami_ssm_parameter }` |

모듈 규칙 (참고: `/Users/plzhans/work/snet/universe-epic-oam/universe-cp-tf-modules`):

- 파일은 `main.tf` / `variable.tf` / `output.tf` / `versions.tf`, 검사는 `tests/` (mock provider).
- 범용으로 둔다. 리소스 관심사 하나 (Lambda 와 EventBridge 규칙은 따로). 프로젝트 이름 / 정책 / 패턴은 unit 이 넘긴다.
- 고정값을 박지 않는다. optional 입력에 지금 값을 기본값으로 두고, 이름 같은 파생값은 `null` → 기본 (예: `role_arn` 이 없으면 역할을 만들고 이름은 `<function_name>-role`).
- 컬렉션은 `map(object({ ... optional(...) }))`.
- 끄기는 `enabled` + `count`. 꺼지면 data 조회도 하지 않는다 (안 켠 opt-in 리전).
- 모듈은 terraform.source 로 루트가 되므로 기존 리소스 조회 + 조건 `import` 도 모듈 안에 둔다.
- 공통 태그는 `tags`.

unit 규칙:

- `catalog/units/<cloud>/<유닛>/terragrunt.hcl`: `include "root"` + `include "aws"`, `terraform.source = "${find_in_parent_folders("catalog/modules")}//<cloud>/<모듈>"` 모듈 하나. 이름 / IAM 정책 / 환경 변수 / 이벤트 패턴 / 서브넷 계산처럼 이 프로젝트의 조합은 유닛 inputs 에 둔다.
- stack 이 유닛을 `.terragrunt-stack/<path>/` 로 복사한다 (git 제외, `run --all` 이 매번 만든다). 복사본도 계정 폴더 아래라 `find_in_parent_folders` 가 account / region / env 를 찾는다.
- 유닛 사이 dependency 는 stack 의 `autoinclude` 에 (`unit.<이름>.path`). 유닛 inputs 가 `dependency.<이름>.outputs` 를 바로 쓴다 (vpc 유닛이 `dependency.azs.outputs.names` 로 서브넷 계산). autoinclude 안의 `values` / `local` 은 stack 값으로 생성 때 풀린다.
- stack 유닛은 노드 리전 것만 둔다 (메인 리전 것은 환경 폴더의 일반 unit: `account-region`, `ssm-parameter` 의 `CONFIG/NODES/<리전>`). stack 유닛 provider 리전은 `values.provider_region`. [aws.hcl](terraform/accounts/aws.hcl) 이 유닛의 `terragrunt.values.hcl` 에서 읽는다 (같은 이름 generate 는 include 와 유닛에서 겹칠 수 없어서).
- 한 번만 만드는 것 (`_global/*`, 환경 폴더의 `ssm-parameter`, `vpc`) 은 계정 폴더의 일반 unit 이다. `terraform.source` 로 모듈을 바로 가리키고 inputs 를 그 파일에 적는다.
- 계정 안 다른 유닛 경로는 `dirname(find_in_parent_folders("account.hcl"))` 기준. `../` 상대 경로는 쓰지 않는다.

네트워크는 수명이 다른 두 가지다:

| | 상시 VPC (`vpc`) | VPN VPC (stack `network`) |
|---|---|---|
| 리전 | 메인 리전 (env.hcl) | `vpn.regions` 리전마다 |
| 쓰는 곳 | 앞으로 붙을 다른 서비스 | 그 리전 VPN 노드만 |
| 수명 | 상시 | `vpn.regions` 에 있는 동안 (destroy 제외, `DESTROY_ALL` 만) |
| 서브넷 | 퍼블릭, AZ 2개 | 퍼블릭, 노드 타입을 파는 AZ 마다 하나 |

NAT Gateway 는 두지 않는다 (월 $30+). 인터넷이 필요한 리소스는 퍼블릭 서브넷에서 IGW 로 바로 나간다. VPC / 서브넷 / IGW / 라우트 테이블은 무료.

VPC Flow Logs 는 env.hcl `vpc_flow_logs.retention_days` (보관 일수) 가 1 이상이면 상시 VPC 와 모든 노드 VPC 에 같이 만든다. 기본 0 = 안 만든다 (CloudWatch Logs 수집 과금). 기록 대상 `traffic_type` (기본 `ALL`, 줄이려면 `REJECT`).

- 로그 그룹: 상시 VPC `/<PREFIX>-<ENV>/VPC`, 노드 VPC `/<PREFIX>-<ENV>/VPC-EGRESS` (리전마다). 끄고 apply 하면 쌓인 로그도 같이 지워진다.
- VPN 사용자가 접속한 목적지 IP 가 남는다.
- 네트워크 쪽이라 야간 destroy 로 노드가 지워져도 남는다 (트래픽이 없으면 로그도 거의 없다).

로그 그룹 암호화 키는 env.hcl `logs_cmk_enabled` 로 고른다. 기본 끔 = AWS 관리 키 (무료). 켜면 직접 만든 KMS 키 (CMK) 를 쓴다.

- 키: VPN 리전마다 하나 (Lambda / 노드 / Flow Logs 로그 그룹이 같이 쓴다), `vpc_flow_logs` 도 켜면 메인 리전 상시 VPC 용 하나 더. 키마다 월 $1 (자동 교체로 1, 2년째에 키마다 월 $1 씩 는다) + 호출 요금.
- 야간 destroy 에서는 남는다 (`make tf-destroy-all` 만 지운다). 끄거나 리전을 빼면 7일 뒤 삭제되고 대기 중에는 과금이 없다. 그 키로 쌓인 로그는 끈 순간부터 못 읽는다.

대역 계획 (VPC 끼리 나중에 이어도 겹치지 않게 용도별로 나눈다):

| 대역 | 용도 |
|---|---|
| `10.0.0.0/16` | 상시 VPC (메인 리전 `vpc`) |
| `10.64.0.0/16` | VPN 노드 VPC ([env.hcl](terraform/accounts/main/prd/env.hcl) `vpn.vpc_cidr`). 리전마다 `octet` 번째 `/24` |
| `10.65.0.0/16` | WireGuard 터널 (`vpn.tunnel_cidr`). 리전마다 `octet` 번째 `/24` |

주소만 보고 용도(두 번째 옥텟)와 리전(세 번째 옥텟 = `octet`)을 안다 (계산은 [vpn-node stack](terraform/catalog/stacks/vpn-node/terragrunt.stack.hcl)):

| 대역 | 용도 | 뭄바이 (`octet` 21) |
|---|---|---|
| `10.64.<octet>.0/24` | VPN 노드 VPC | `10.64.21.0/24` |
| `/27` × AZ | AZ 별 노드 서브넷. AZ 글자 순서로 고정 (a = `.0`, b = `.32`, ... f = `.160`). 없는 AZ 는 비워 둔다 | `10.64.21.32/27` (1b) |
| `10.65.<octet>.0/24` | WireGuard 터널 (서버 `.1`, 클라이언트 `.<host>`) | `10.65.21.0/24` |

- `tunnel_dns = null` 이면 노드 VPC 의 AWS DNS (`10.64.<octet>.2`).
- 터널은 VPC CIDR 밖에 둔다. 출구 전용 VPN 이라 클라이언트는 밖에서 닿으면 안 된다: AWS 라우팅 / 피어링 / SG 의 VPC 대역 규칙 어디에도 터널 대역이 없다.
- `172.16.0.0/12`, `192.168.0.0/16`, `100.64.0.0/10` 은 클라이언트 쪽 LAN / Docker / 통신사 CGNAT 와 겹치기 쉬워 쓰지 않는다.
- 같은 계정에 환경을 더 두면 `vpn.vpc_cidr` / `vpn.tunnel_cidr` 를 겹치지 않게 바꾼다.

리전 옥텟 ([regions.hcl](terraform/accounts/regions.hcl) `octet`) 는 리전마다 고정이다 (켜는 순서로 매기면 리전을 추가 / 삭제할 때 밀려서 VPC 가 교체된다). 지역 그룹 x 10 + 리전 끝자리 (그룹은 0 부터). 새 지역 그룹은 다음 10 단위. 세 번째 옥텟이라 255 까지. 새 리전은 regions.hcl 에 이 규칙으로 넣는다 (중복 검사는 없다):

| 그룹 | 리전 = octet |
|---|---|
| ap-east | ap-east-1 (홍콩) 1, ap-east-2 (타이베이) 2 |
| ap-northeast | ap-northeast-1 (도쿄) 11, -2 (서울) 12, -3 (오사카) 13 |
| ap-south | ap-south-1 (뭄바이) 21, ap-south-2 (하이데라바드) 22 |
| ap-southeast | -1 (싱가포르) 31, -2 (시드니) 32, -3 (자카르타) 33, -4 (멜버른) 34, -5 (쿠알라룸푸르) 35, -6 (오클랜드) 36, -7 (방콕) 37 |
| eu-central | -1 (프랑크푸르트) 41, -2 (취리히) 42 |
| eu-north | eu-north-1 (스톡홀름) 51 |
| eu-south | -1 (밀라노) 61, -2 (스페인) 62 |
| eu-west | -1 (아일랜드) 71, -2 (런던) 72, -3 (파리) 73 |
| af / il / me | af-south-1 (케이프타운) 81, il-central-1 (텔아비브) 91, me-central-1 (UAE) 101, me-south-1 (바레인) 111 |
| ca / mx / sa | ca-central-1 121, ca-west-1 131, mx-central-1 141, sa-east-1 (상파울루) 151, sa-west-1 (산티아고) 161 |
| us | us-east-1 171, us-east-2 172, us-west-1 181, us-west-2 182 |

숏코드는 `<지역><방향 머리글자><번호>` (ap-northeast-2 → apne2). hvpn-admin 도 같은 규칙을 쓰고, 테스트가 regions.hcl 과 대조한다.

VPN 한 벌 ([catalog/stacks/vpn-node](terraform/catalog/stacks/vpn-node/terragrunt.stack.hcl), 노드 key `EGRESS` 하나):

```
azs:                  노드 타입을 파는 AZ                                                      ← <환경>/account-region 뒤
kms:                  로그 그룹 키 (logs_cmk_enabled 일 때만)                                   ← <환경>/account-region 뒤
network:              vpc, igw, AZ 별 subnet, rtb 0.0.0.0/0 → igw                              ← azs, kms output
security_group:       WireGuard UDP                                                             ← network output
node_deregister:      ENDPOINTS 등록을 지우는 Lambda
node_deregister_rule: EC2 shutting-down / stopping → Lambda                                     ← node_deregister output
node:                 역할 + 시작 템플릿 + ASG(min/max/desired, network 서브넷 전부 / sg)       ← network, security_group output, rule 뒤
```

- 터널 대역이 리전 단위라 노드는 리전당 하나다.
- 이름: `<PREFIX>-<ENV>-<종류>-<KEY>`, 대문자. 리전에 묶인 리소스는 리전 숏코드까지 (예: `HVPN-PRD-SG-EGRESS-APS1`, `HVPN-PRD-EC2-EGRESS-APS1`). ASG 가 띄우는 노드의 Name 은 userdata 가 `<이 이름>-<인스턴스 ID 끝 8자리>` 로 바꾼다 (IMDS 로 처음 Name 을 읽는다). 딸린 루트 볼륨 / ENI 도 같은 끝 8자리를 붙인다 (`<PREFIX>-<ENV>-EBS-EGRESS-<숏코드>-<끝 8자리>-ROOT`, `...-ENI-EGRESS-<숏코드>-<끝 8자리>`). 노드 역할은 이 노드 그룹 것 (인스턴스 = 자기 ASG, 볼륨 / ENI = 시작 템플릿이 붙인 Name) 의 Name 태그만 바꿀 수 있다. Run Command 대상은 ASG 가 붙이는 `aws:autoscaling:groupName` (`<이 이름>-ASG`). SSM 경로 / 로그 그룹도 `/<PREFIX>-<ENV>/...` 대문자. 계정 전역(`_global`)은 특정 환경 것이 아니라 prefix 없이 종류만 (예: `BUDGET-DAILY`). state 버킷 이름만 기존 버킷이라 예외.
- 소문자만 되는 곳(S3 버킷)만 `lower()`. prefix / env 가 안 들어가는 값(DNS 이름, 숏코드)은 소문자.
- 네트워크도 종류가 앞이다. 상시 VPC 는 메인 리전에 하나라 숏코드가 없다: `HVPN-PRD-VPC`, `-IGW`, `-SBN-PUBLIC-A`, `-RTB-PUBLIC`, `-SG-DEFAULT-UNUSED`. VPN 쪽은 `EGRESS-<숏코드>`: `HVPN-PRD-VPC-EGRESS-APS1`, `-IGW-EGRESS-APS1`, `-SBN-EGRESS-APS1-PUBLIC-<AZ>`, `-RTB-EGRESS-APS1-PUBLIC`, `-SG-EGRESS-APS1-DEFAULT-UNUSED`.
- 노드는 인스턴스 1대짜리 ASG 로 띄운다. 서브넷을 AZ 마다 주어 AWS 가 자리 있는 AZ 를 고른다 (한 AZ 의 `InsufficientInstanceCapacity` 를 피한다). 모든 AZ 가 막히면 ASG 가 뒤에서 계속 시도하고, apply 는 `wait_for_capacity_timeout`(5분) 뒤 실패로 알린다. 노드가 죽으면 ASG 가 다시 띄운다.
- 노드 대수는 리전마다 ASG: env.hcl `vpn.regions.<리전>.egress` 의 `min` / `max` (빠지면 1) / `desired` (빠지면 min). 유닛이 min = 셋 중 최소, max = 셋 중 최대, desired 는 그 사이로 맞춘다. 노드는 모두 같은 서버 키 / 피어 / 터널 /24 를 쓰는 복제본 (NAT 로 나가 경로가 섞이지 않는다). 클라이언트는 노드 하나의 공인 IP 로 붙는다.
- EIP / DNS 는 없다. 노드는 시작 템플릿이 요청한 공인 IP 를 그대로 쓴다 (서브넷 자동 할당은 끔. EIP 와 같은 시간당 요금, 쓰지 않는 EIP 가 남지 않는다). 노드를 바꾸면 IP 가 바뀐다. hvpn-admin 이 기기 설정을 만들 때 (`peer add`, `peer config`) 그 리전 `ENDPOINTS/<리전>` 에 등록된 노드 하나를 골라 `Endpoint` 에 넣는다.
- 노드 등록 (`/<PREFIX>-<ENV>/CP/WIREGUARD/ENDPOINTS/<리전>/<인스턴스 ID>` = 공인 IP): 준비된 노드만 고르려고 둔다 (ASG 는 설치가 실패한 노드도 정상으로 본다).
  - 쓰기 / 지우기: `wg-quick@wg0` drop-in ([wg-quick-endpoint.conf](terraform/catalog/units/aws/vpn-node/ec2-asg/userdata/files/wg-quick-endpoint.conf)) 이 뜬 직후 `wg-endpoint register`, 멈춘 직후 (실패 / stop / 인스턴스 종료) `wg-endpoint deregister` 를 부른다. 폴링이 없어 바로 반영된다. 등록 API 실패는 WireGuard 를 내리지 않는다 (몇 번 다시 시도). 노드 role 은 `ENDPOINTS/<자기 리전>/*` 만 쓰고 지운다.
  - 자동 재시작은 없다: `wg-quick@wg0` 은 인터페이스를 올리고 끝나는 oneshot 이라 지켜볼 프로세스가 없고, 기동 실패는 대개 설정 오류라 다시 해도 실패한다. 실패한 노드는 등록이 지워진 채 디버깅용으로 남는다.
  - 꺼질 때: 노드가 스스로 못 지워서 [node_deregister](lambdas/functions/node_deregister/README.md) 함수가 지운다 (노드 리전 EventBridge, EC2 상태 `shutting-down` / `stopping`). 노드 유닛이 규칙 유닛 (→ 함수 유닛) 에 의존해, 함수 / 규칙이 먼저 생기고 노드가 먼저 지워진다.
  - `wg-quick@wg0` 은 active 인데 `wg0` 만 사라지는 경우는 잡지 않는다 (인터페이스는 커널에 있어 드물다). 노드 교체 뒤 기기는 `peer config --force` 로 설정을 다시 받는다 (앱이 생기면 접속 직전에 API 로 받는다).
- AMI 는 시작 템플릿이 `resolve:ssm:` 으로 띄울 때 읽는다 (plan 에 AMI 변경이 안 생긴다). userdata 를 바꾸면 시작 템플릿 새 버전 → instance refresh 로 노드를 바꾼다. 기본은 끄고 띄운다 (수 분 끊김). env.hcl `vpn.node.refresh_min_healthy_percentage` / `refresh_max_healthy_percentage` (기본 0 / 100) 를 100 / 200 으로 두면 새 노드를 먼저 띄우고 `refresh_instance_warmup` (기본 300초) 뒤에 이전 노드를 끈다 (교체하는 몇 분은 2대 과금). 어느 쪽이든 노드 IP 가 바뀌어 기기 설정을 다시 받는다.
- 순서: node 가 받는 서브넷은 network (vpc 모듈) 의 `public_subnet_ids` (라우트 / 연결 뒤에 나온다) 라 ASG 는 인터넷 라우트가 붙은 뒤에 만들어진다. node 는 `_global/iam` (서비스 연결 역할) 과 메인 리전 `ssm-parameter` (서버 키) 뒤에 돈다 (`dependencies`).
- EC2 역할은 `<EC2 이름>-ROLE`, instance profile 은 `<EC2 이름>-PROFILE`. IAM 은 글로벌이라 EC2 이름의 숏코드가 리전끼리 겹치지 않게 한다.
- VPN 과 관계없는 서비스는 vpn stack 에 넣지 않고 별도 유닛으로 만들고, 네트워크는 `vpc` output 을 dependency 로 받는다.

다른 클라우드를 추가할 때는 `terraform/accounts/<cloud>.hcl` (provider 생성), `catalog/modules/<cloud>/`, `catalog/units/<cloud>/` 를 aws 와 같은 방식으로 만든다. state 는 root.hcl 하나다. 클라우드 간 참조는 dependency output 으로만 한다.

## 환경 값

계정마다 다른 비밀 / 외부 값만 환경 변수로 받는다. 로컬은 계정 폴더의 `.env` (`.envrc` / direnv 가 로드), CI 는 Repository Variables / Secrets. 환경 변수는 `account.hcl` / `env.hcl` 만 읽는다. 실행하는 계정 폴더의 모든 환경에 같이 들어가므로, 환경마다 다른 값은 그 환경 env.hcl 기본값으로 둔다.

| 변수 | 기본값 | 설명 |
|---|---|---|
| `AWS_ACCOUNT_ID` | (필수) | 배포 계정. provider `allowed_account_ids`, state 버킷 이름 |
| `STATE_REGION` | `ap-northeast-2` | state 버킷 리전 (account.hcl `state_region`). `_global` / provider STS 도 이 리전. opt-in 이 아닌 리전이어야 하고, 바꾸면 버킷 이름도 바뀌어 기존 state 를 못 찾는다 |
| `PREFIX` | `HVPN` | env.hcl `prefix` (대문자로). 리소스 이름 / SSM 경로 `<PREFIX>-<ENV>` |
| `ENV` | `PRD` | env.hcl `env` (대문자로) |
| `AWS_MAIN_REGION` | `ap-south-1` | env.hcl `aws_main_region`. vpc / ssm-parameter 리전. vpc 를 destroy 한 뒤 바꾼다 |
| `BUDGET_EMAIL` | (메일 없음) | 비용 알림 메일 (account.hcl `budget.email`). `_global/budget` 은 예산 `BUDGET-<기간>` (account.hcl `budget.period` DAILY, `budget.limit_usd` $0.01 / 비우면 예산 없음, 크레딧을 뺀 실제 청구 기준) 을 만들고, 메일이 있으면 넘었을 때 알림 |
| `TERRAFORM_ROLE_ARN` | (없음) | terraform 실행 역할 (`TerraformExecutionRole`, 스크립트가 만든다). CI 는 GitHub 변수로 OIDC 에서 바로 assume (job env 로는 안 넘긴다), 로컬은 `.env` 로 provider / state 가 SSO 자격 증명에서 assume. 비우면 받은 자격 증명 그대로 |
| `VPN_NODE_SKIP` | `false` | 노드 / DNS 를 plan / apply 에서 건너뛴다 (아래 멀티 리전) |

hvpn-admin 과 scripts/ 도 같은 `PREFIX` / `ENV` / `AWS_MAIN_REGION` 으로 대상을 정한다 (없으면 묻는다). 그래서 `.env` 에 두면 terraform 과 어긋나지 않는다.

state 버킷: 계정마다 하나, account.hcl `state_bucket` / `state_region` (`STATE_REGION`, 기본 서울, S3 native lock `use_lockfile`). 환경 메인 리전과 따로라 메인 리전을 옮겨도 버킷은 그대로다. [root.hcl](terraform/accounts/root.hcl) `remote_state` 에 있고 모든 클라우드의 유닛이 같이 쓴다. key 는 accounts/ 기준 유닛 경로 (`main/prd/vpn-node/.terragrunt-stack/ap-south-1/.terragrunt-stack/node/terraform.tfstate`). 계정 폴더를 복사하면 key 도 폴더 이름으로 갈린다. `state_bucket` / `state_region` 을 바꾸면 기존 state 를 못 찾는다.

## 멀티 리전

- [prd/vpn-node/terragrunt.stack.hcl](terraform/accounts/main/prd/vpn-node/terragrunt.stack.hcl) 이 [deployed_regions.hcl](terraform/accounts/main/prd/vpn-node/deployed_regions.hcl) 의 리전만 `expansion` 으로 `.terragrunt-stack/<리전>/` 에 만든다 (리전마다 vpn-node stack 한 벌). 대상 = env.hcl `vpn.regions` + 배포 기록 `/<PREFIX>-<ENV>/CP/REGIONS/<리전>` (메인 리전 SSM, stack 생성 때 aws CLI 로 읽는다. 자격 증명이 없으면 실패한다). 쓰지 않는 리전은 plan 에 안 나온다.
- 배포 기록: [vpn-node-marker](terraform/accounts/main/prd/vpn-node-marker/terragrunt.hcl) 유닛이 env.hcl 리전마다 쓴다. 이 유닛은 리전 유닛 전부에 의존해서, 리전을 빼면 같은 apply 에서 리전 유닛이 리소스를 지운 뒤에 기록을 지운다. 리전 apply 가 실패하면 기록이 남아 다음 apply 가 다시 지운다. destroy 에서는 지우지 않는다 (`destroy-all-ssm-parameters.sh`).
- validate / lock / scan (`DEPENDENCY_OUTPUTS_SKIP=true`) 은 자격 증명이 없어 기록을 읽지 않고 env.hcl 리전만 만든다 (리전 유닛끼리는 values 만 다르다). `stack generate` 는 대상에서 빠진 리전 폴더를 지우지 않아서 `make tf-init` / `tf-clean` 과 tf-scan 이 먼저 지운다.
- 리전 켜기 = env.hcl `vpn.regions` 에 리전 이름을 넣는다. 있으면 network (무료), `egress.enabled = true` 면 노드까지. 표에 없는 이름은 아무 일도 안 한다.
- 메인 리전 = env.hcl `aws_main_region` (vpc, ssm-parameter, account-region). 다 내렸다가 다른 리전으로 올릴 때 바꾼다. vpc 를 destroy 한 뒤 바꾼다 (아니면 옛 리전에 남는다). 서버 키는 새 리전에 새로 생겨 기기 설정을 다시 만들어야 한다.
- `vpn.regions.<리전>.egress`: `instance_type` / `ami_ssm_parameter` 를 리전마다 바꿀 수 있다 (x86 타입이면 AMI 도 amd64).
- 노드만 끄기: `egress.enabled = false` 로 두고 apply → node 입력과 ssm-parameter 의 `CONFIG/NODES/<리전>` 이 비어 지워지고 네트워크는 남는다 (리전이 env.hcl 에 있어 유닛은 그대로 있고 apply 가 지운다).
- 리전 제거: `vpn.regions` 에서 지우고 apply → 기록이 남아 있어 stack 이 생기고 network / node / `CONFIG/NODES/<리전>` 이 지워진 뒤 기록도 지워진다. 노드가 있으면 먼저 `egress.enabled = false` 로 노드를 지운 뒤 뺀다 (network 가 노드보다 먼저 돈다). opt-in 리전은 켜진 채로 둔다.
- 꺼진 리전 유닛은 리전 API 를 부르지 않는다 (`azs` 유닛 `enabled = false` 면 AZ 조회도 안 함). 아직 안 켠 opt-in 리전도 plan 이 된다.
- Terraform 은 리전마다 다른 provider 를 `for_each` 로 줄 수 없어서 리전을 유닛으로 나눴다. 리전 유닛의 provider 리전은 stack 의 `values.provider_region`, STS 는 state 리전 (아직 안 켠 opt-in 리전도 인증된다), `skip_region_validation` (provider 가 모르는 신규 리전).
- AZ 는 정하지 않는다: network 가 노드 타입을 파는 AZ 전부에 서브넷을 만든다 (`aws_ec2_instance_type_offerings`). 그래서 노드 타입을 바꾸면 서브넷도 바뀔 수 있다.
- 야간 destroy 는 전 리전 node 유닛만 지운다 (`--filter name=node`, `make tf-destroy-node` 와 같은 대상).
- env.hcl `vpn.node.skip` (`VPN_NODE_SKIP=true`, 로컬 `.env` 에서만): node 유닛을 plan / apply / refresh / import 에서 건너뛴다 (`exclude`). 노드 없이 ssm-parameter 등만 올려 기기 등록을 확인할 때 쓴다. 건너뛸 뿐이라 이미 있는 노드는 지우지 않는다. destroy / validate / init / output 은 평소대로 돈다. `CONFIG/NODES` 는 node_parameter 라 그대로 기록된다.
- opt-in 리전(하이데라바드, 홍콩 등): 환경 폴더의 `account-region` 유닛이 (메인 리전에서) 계정에서 켜고 (AWS 에 opt-in 여부를 물어 opt-in 리전만, 몇 분 걸림) 네트워크 / 노드가 그 뒤에 만들어진다. destroy 해도 리전은 끄지 않는다 (provider 의 삭제가 아무것도 안 한다). 끄려면 콘솔 / `aws account disable-region`.
- stack 의 values 와 env.hcl 의 `get_env` 는 stack 을 만들 때 풀린다. `run --all` 이 매번 다시 만들지만, 유닛 하나만 돌릴 때 `.env` 를 바꿨으면 `terragrunt stack generate` 를 먼저 한다.
- 오프라인 명령(`make tf-validate`, `tf-scan`)은 `DEPENDENCY_OUTPUTS_SKIP=true` 로 다른 유닛 state 를 읽지 않고 mock 을 쓴다.

## 로컬 실행

처음 한 번 `git config core.hooksPath .githooks` 를 실행하면 커밋 전에 포맷 검사가 돈다 (`.githooks/pre-commit`, `terraform/` 아래 `.tf`/`.hcl` 이 staged 일 때만). 고칠 때는 루트에서 `make tf-fmt WORKING_DIR=terraform`.

`make tf-scan` (`scripts/tf-scan.sh`, 인자가 없으면 지금 폴더) 은 trivy 와 jq 가 필요하다 (`brew install trivy jq`, 버전은 `.trivy-version`).

루트 [Makefile](Makefile) 은 경로 변수 `WORKING_DIR` 하나로 돈다 (그 아래 유닛 전체). `WORKING_DIR` 이 없으면 멈춘다. 보통은 계정 폴더에서 돌린다: 계정 폴더의 [Makefile](terraform/accounts/main/Makefile) 은 받은 명령을 `WORKING_DIR=<이 폴더>` 와 같이 루트로 넘기기만 한다. `terraform/` 이나 `terraform/catalog` 를 `WORKING_DIR` 로 주면 catalog/units 원본이 values 없이 잡혀 실패한다 (fmt / test 만 된다).

`.env` 는 계정 폴더에 만든다. 계정 폴더에 들어가면 [.envrc](terraform/accounts/main/.envrc) (direnv) 가 불러온다 (처음 한 번 `direnv allow`). make 는 `.env` 를 읽지 않는다.

```bash
cd terraform/accounts/main
cp .env.example .env
```

순서: `make tf-fmt` → `make tf-validate` → `make tf-test` → `make tf-scan` → `make tf-bootstrap` (처음 한 번) → `make tf-plan` → `make tf-apply` → `make tf-destroy`

| 명령 | 내용 |
|---|---|
| `make tf-fmt` | 포맷 수정 (`WORKING_DIR` 아래만, catalog 까지는 루트에서 `WORKING_DIR=terraform`) |
| `make tf-fmt-check` | 포맷 검사만 (고치지 않는다) |
| `make tf-validate` | 포맷 검사 + validate (인프라 접속 없음, `DEPENDENCY_OUTPUTS_SKIP=true`) |
| `make tf-test` | 모듈 테스트 (`terraform test` + mock provider). 루트에서 `WORKING_DIR=terraform/catalog/modules` |
| `make cli-test` | `apps/hvpn-admin-cli/` pytest (uv 필요, `WORKING_DIR` 없음) |
| `make lambda-ci` | `lambdas/` ruff + mypy strict + pytest (uv 필요, `WORKING_DIR` 없음) |
| `make lambda-build` | `lambdas/dist/<함수>/fn_<함수>.zip`. `tf-plan` / `tf-apply` 가 먼저 돌린다. `VPN_NODE_SKIP=true` 면 함수 유닛도 건너뛰어 zip 이 없어도 된다 |
| `make tf-scan` | 보안 스캔 (trivy, 인프라 접속 없음, CI 와 같음). 생성된 코드를 유닛 입력값과 함께 스캔한다. 의도한 예외는 [.trivyignore.yaml](.trivyignore.yaml) 에 이유와 함께 |
| `make tf-bootstrap` | state 버킷 생성 (처음 한 번, 있으면 설정만 맞춘다) |
| `make tf-init` | backend 붙여 init (`-reconfigure`). plan / apply / destroy / output 이 먼저 돈다 |
| `make tf-plan` | 변경 확인 |
| `make tf-apply` | 배포 |
| `make tf-destroy` | 삭제 (exclude 된 것은 남는다) |
| `make tf-destroy-node` | 노드 (전 리전 node 유닛, `--filter name=node`) 만 삭제. 다시 켤 때는 `make tf-apply`. 확인 없이: `TG_NON_INTERACTIVE=true` |
| `make tf-destroy-all` | 평소 남기는 vpc, network, kms, budget, iam 까지 삭제 (`DESTROY_ALL=true`). ssm-parameter 는 빠진다 |
| `make tf-clean` | `WORKING_DIR` 아래 `.terragrunt-cache`, `.terraform` 삭제. 캐시가 꼬였을 때 |

일부만 (계정 폴더 기준 경로): `make tf-plan WORKING_DIR=prd/vpn-node/.terragrunt-stack/ap-south-1` (그 리전, stack 을 만든 뒤), `make tf-plan WORKING_DIR=_global`.

state 버킷은 `make tf-bootstrap` 으로 처음 한 번 만든다. CI 는 plan / apply 에 `--backend-bootstrap` 을 붙여 없으면 만든다.

## WireGuard

- 서버 설정은 [env.hcl](terraform/accounts/main/prd/env.hcl): 포트는 `vpn.tunnel_port`, DNS 는 `vpn.tunnel_dns`, 터널 대역은 `vpn.tunnel_cidr` 의 `octet` 번째 `/24` (위 대역 계획). SG 포트도 같은 값을 쓴다.
- 파라미터 경로는 역할로 나눈다: 메인 리전에서 모든 리전 것을 관리하는 값은 `/<PREFIX>-<ENV>/CP/` (control plane), 노드 리전에만 두는 값이 생기면 `/<PREFIX>-<ENV>/DP/` (data plane). 메인 리전과 노드 리전이 같아도 섞이지 않는다. `CP/USERS` (사용자 / 기기) 는 WireGuard 를 모르고, `CP/WIREGUARD` 가 user id / device id 로 가리킨다.
- 키는 메인 리전 (env.hcl `aws_main_region`) 의 SSM Parameter Store 에 둔다. Terraform 은 키를 다루지 않는다 (state / userdata 에 키가 없다).

  | 경로 | 타입 | 내용 |
  |---|---|---|
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/SERVER/PRIVATE-KEY` | SecureString (`aws/ssm`) | 서버 개인키 (모든 리전 공용). 메인 리전 `ssm-parameter` 처음 apply 때 Terraform 이 만든다 (ephemeral `random_password` → `base64sha256` → `value_wo`, plan / state 에 값 없음) |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/SERVER/PUBLIC-KEY` | String | 서버 공개키. Terraform 이 `UNSET` 으로 만들고, apply 뒤 훅 [scripts/server-public-key.sh](scripts/server-public-key.sh) 가 개인키에서 계산해 채운다 (Terraform 엔 X25519 함수가 없다. openssl + aws CLI 필요) |
  | `/<PREFIX>-<ENV>/CP/SEQ/USERS`, `SEQ/DEVICES` | String | 번호 발급기. 덮어쓸 때마다 SSM 이 올리는 파라미터 버전이 다음 번호 (원자적, 지운 번호를 다시 쓰지 않는다). 지우지 않는다 |
  | `/<PREFIX>-<ENV>/CP/USERS/<user id>` | String | `{"username":"..."}`. 나중에 표시 이름 등을 여기에 |
  | `/<PREFIX>-<ENV>/CP/USERS/BY-USERNAME/<username>` | String | `<user id>`. username 은 여기서만 경로에 들어간다 (중복 방지) |
  | `/<PREFIX>-<ENV>/CP/USERS/<user id>/DEVICES/<device id>` | String | `{"name":"device-<device id>"}`. 기기 이름은 형식만 (사람이 붙인 이름은 모호하다) |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/HOSTS/<리전>/<host>` | String | `<user id>/<device id>`. host 번호 예약 (노드는 읽지 않는다) |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/CLIENTS/<user id>/<device id>/PRIVATE-KEY` | SecureString (`aws/ssm`) | 기기 개인키. `peer add` 가 만들고 `peer config` 가 읽는다 (노드는 못 읽는다). 사용자별 경로라 나중에 사용자 권한을 자기 경로로 좁힐 수 있다 |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/PEERS/<리전>/<user id>/<device id>` | String | `{"public_key":"...","host":10}`. 노드가 읽는다 |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/CONFIG/DEFAULT-REGION` | String | 리전을 비웠을 때. 메인 리전 (메인 리전 `ssm-parameter`) |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/CONFIG/NODES/<리전>` | String | `{"port","tunnel_cidr","dns","allowed_ips"}`. 노드를 켠 리전마다 `ssm-parameter` 유닛이 쓴다 (env.hcl `vpn_networks`). 이 파라미터가 있는 리전 = 노드를 켠 리전 (hvpn-admin 이 경로를 나열해 리전 목록으로 쓴다). 모두 규칙으로 정해져 노드 없이 미리 쓴다. 접속 주소는 없다 (아래 ENDPOINTS) |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/ENDPOINTS/<리전>/<인스턴스 ID>` | String | 노드 공인 IP. `wg-quick@wg0` 이 뜨면 노드가 쓰고 멈추면 지운다 (`wg-endpoint`), 꺼지는 노드는 node_deregister 함수가 지운다 (terraform 이 관리하지 않는다) |

- 노드 role 의 인라인 정책 `WIREGUARD-KEYS` ([ec2-asg 유닛](terraform/catalog/units/aws/vpn-node/ec2-asg/terragrunt.hcl)): `SERVER/PRIVATE-KEY` GetParameter, `PEERS/<자기 리전>` GetParametersByPath (다른 리전 피어, `CLIENTS` 는 못 읽는다), `ENDPOINTS/<자기 리전>/*` PutParameter / DeleteParameter.
- 클라이언트 주소 = 리전 터널 대역 + `host` (리전마다 대역이 달라도 기기별 번호는 같다).
- 메인 리전 [ssm-parameter](terraform/accounts/main/prd/ssm-parameter/terragrunt.hcl) 는 서버 키 두 개와 `DEFAULT-REGION`. 리전마다 다른 값 (`CONFIG/NODES/<리전>`) 은 리전 stack 이 같은 ssm-parameter 모듈로 따로 쓴다 (`region` = 메인 리전). 리전을 늘려도 메인 리전 파일은 그대로다.
  - 서버 키 두 개는 `retain = true`: 값 수정은 추적하지 않고 (`ignore_changes`), 개인키는 write-only(`value_wo`) 라 state 에 값이 없다.
  - `CONFIG/*` 는 retain 이 아니라 hcl 을 바꾸고 apply 하면 따라 바뀐다.
- `ssm-parameter` 는 destroy 에서 제외 (`exclude { actions = ["destroy"] }`), 서버 키는 `prevent_destroy` 도. CI destroy / 야간 destroy 후에도 서버 키가 남아 클라이언트 설정이 그대로고, 노드가 없을 때도 `CONFIG` 가 있어 기기를 등록할 수 있다. `tf-destroy-all` 에서도 빠진다. 완전히 지우려면 [scripts/destroy-all-ssm-parameters.sh](scripts/destroy-all-ssm-parameters.sh) (아래).
- 피어는 terraform 이 관리하지 않는다. `hvpn-admin` ([apps/hvpn-admin-cli](apps/hvpn-admin-cli)) 이 SSM 에 바로 쓰고 지운다 (destroy 와 무관하게 남는다).
  - 식별: 사용자는 `username` (고유 문자열) 으로 받아 user id (번호) 로 바꾼다. 경로에는 번호만 (username 을 바꾸거나 다른 문자를 받게 되어도 경로는 그대로). 기기는 device id 로만 부른다 (전체에서 하나).
  - 만드는 순서: (새 사용자면) `USERS/<id>` → `BY-USERNAME` → `DEVICES/<id>` → `HOSTS` 예약 → `CLIENTS` 키 → `PEERS`. 지우는 순서는 그 반대 (`PEERS` 를 먼저 지워 노드가 먼저 끊는다). 중간에 실패하면 그 실행이 만든 것을 역순으로 지운다. 번호와 색인은 덮어쓰기 없이 만들어, 같은 username 을 동시에 만들면 늦은 쪽이 먼저 만든 사용자에 붙는다.
  - 사용자는 마지막 기기를 지워도 남는다 (다시 추가하면 같은 user id). 사용자까지 지우려면 `peer remove --username` (기기 없이).
  - 검사: username 문자 (`A-Za-z0-9_.-`), host 2~254, 리전에 `CONFIG/NODES/<리전>` 이 있는지.
  - `peer add`: `--username` / `--region` 중 빠진 것만 묻는다. 설정 파일(`.conf`, QR `.png` + 터미널, `--zip`)을 실행한 폴더의 `temp/peers/<name_prefix>/` (`--out`, `HVPN_PEERS_DIR`, `temp/` 는 git 제외) 에 600 으로 쓴다. 파일 이름 `<username>-device-<device id>`. 개인키는 이 파일과 `CLIENTS/` 에 둔다 (`PEERS` / 로그에 없음). 노드 정보 / 서버 공개키(`UNSET` 이면 훅이 안 돈 것) 문제는 파라미터를 만들기 전에 멈춘다. 저장소 안 폴더가 git 제외가 아니면 번호를 발급하기 전에 멈춘다 (번호는 다시 쓰지 않으니 버리지 않게). 같은 이름 파일이 이미 있으면 (이름에 device id 가 있어 발급 뒤에야 안다) 기기는 남기고 파일만 건너뛴다: `peer config --device-id <id> --force`. 저장소 안 폴더는 git 제외일 때만.
  - `peer config --device-id`: 설정을 다시 만든다 (파일을 잃어버렸을 때, 노드가 바뀌어 IP 가 달라졌을 때). 개인키는 `CLIENTS/` 에서, `--from` 이면 예전 `.conf` / `.zip` 에서 (키 저장 전에 만든 기기). 개인키가 `PEERS` 공개키와 짝인지 확인한다. `--print` 는 파일 대신 화면에 출력한다. 기기 하나 = 리전 하나 (노드를 켠 리전 중, 비우면 `CONFIG/DEFAULT-REGION`). `--dry-run` 은 검사와 배정될 host 를 보여준다 (remove 는 지울 파라미터를 지우는 순서대로).
  - host 배정: 그 리전에서 비어 있는 가장 작은 번호. `HOSTS/<리전>/<host>` 를 덮어쓰기 없이 만들어 예약한다 (동시에 추가해도 먼저 만든 쪽만 번호를 갖는다, 실패하면 다음 번호). 지운 번호는 다시 쓴다.
  - `peer rotate` (`--device-id` / `--username`·`--user-id` / `--all` 중 하나): 키 유출 대비. 새 키 쌍으로 `CLIENTS` 키 → `PEERS` 공개키 순서로 덮어쓴다 (PEERS 에서 실패하면 예전 키를 돌려놓는다). device id / host 는 그대로, 설정 파일은 같은 이름으로 덮어쓴다. 확인 한 번 (`-y`, `--non-interactive` 면 생략).
  - `peer reset users`: 모든 사용자 / 기기 / 피어 / 키 / 예약을 `remove` 와 같은 순서로 지운다 (경로로 모아서 짝 없는 것도). 서버 키 / `CONFIG` / `SEQ` 는 남긴다.
  - 추가 / 삭제가 중간에 끊기면 짝이 안 맞는 파라미터(피어 없는 키 / 예약 / 기기, 짝 없는 username 색인 / 사용자)가 남는다: `peer list` 가 알리고 `peer gc` 가 지우는 순서대로 지운다. 기기 없는 사용자는 정상이라 남긴다.
  - 반영: 추가 / 삭제 뒤 Run Command 로 그 리전 노드 전부(`aws:autoscaling:groupName` = `<PREFIX>-<ENV>-EC2-EGRESS-<숏코드>-ASG`)에 `wg-sync` 를 바로 돌린다 (`--no-push` 로 끈다). 실패해도 5분 타이머가 반영한다.
  - 형식: 명령만 띄어쓰기 서브커맨드 (`peer add`), 값은 전부 `--옵션` (위치 인자 없음, `--username` / `--user-id` / `--device-id`).
  - 값은 scripts/ 와 같은 규칙: 옵션 > 환경 변수 (지금 폴더의 `.env` 도, 이미 있는 환경 변수가 이긴다) > 입력. `--non-interactive` 면 묻지 않고 기본값, 기본값 없는 필수 값(`--username`, `--device-id`)이 없으면 실패, 확인은 yes.
  - 대상 배포 = env.hcl `name_prefix` = `upper(PREFIX)-upper(ENV)` (`--prefix` / `--env`, 기본 `HVPN` / `PRD`). 파라미터 리전은 `--main-region` / `AWS_MAIN_REGION` (기본 ap-south-1). 계정에 무엇이 배포됐는지 찾지 않는다 (같은 계정의 다른 배포를 잘못 건드리지 않게). peer 명령은 시작할 때 `CONFIG/DEFAULT-REGION` 을 읽어 없으면 멈춘다. `hvpn-admin show` 로 확인.
  - 인증은 boto3 기본 순서 (`--profile` / `AWS_PROFILE`).
  - 경로 / 노드 이름 규칙(`/<name_prefix>/CP/WIREGUARD`, `<name_prefix>-EC2-EGRESS-<숏코드>-ASG`, 숏코드 규칙)은 CLI 에도 있다 (숏코드는 테스트가 regions.hcl 과 대조) ([settings.py](apps/hvpn-admin-cli/src/hvpn_admin/settings.py)). terraform 쪽을 바꾸면 같이 바꾼다.
- destroy 에서 빠지는 것: 평소 network, security_group, kms, vpc, `_global/budget`, `_global/iam` (`DESTROY_ALL=true` 면 풀린다, `make tf-destroy-all`), 늘 ssm-parameter. 지울 큐 미리 보기: `DESTROY_ALL=true terragrunt find --queue-construct-as destroy`.
- 전체 삭제는 Terraform 과 파라미터를 나눈다 (계정 폴더에서, state 버킷 / OIDC 역할은 남긴다):
  1. `vpn.regions` 를 비우고 apply (network, 노드, `CONFIG/NODES/<리전>` 삭제).
  2. `make tf-destroy-all` (또는 CI destroy-all job): Terraform 리소스 (budget, iam 포함, 의존 순서: 노드 → network).
  3. [scripts/destroy-all-ssm-parameters.sh](scripts/destroy-all-ssm-parameters.sh): `/<PREFIX>-<ENV>/` 아래 파라미터 전부 (서버 키, `CONFIG`, hvpn-admin 이 만든 것). 목록 → 확인 한 번 (`--non-interactive` 면 생략). Terraform 은 건드리지 않는다: state 에 기록이 남고, 다음 apply 가 없어진 것을 다시 만든다 (서버 키는 새로 생성). 서버 키의 `prevent_destroy` 는 변수로 끌 수 없어 ssm-parameter 는 Terraform destroy 에 넣지 않는다.
- 노드의 `wg-sync.timer` 가 부팅 때와 5분마다 돈다 (`/usr/local/sbin/wg-sync`, `journalctl -u wg-sync`). 설정 (서버 키, 피어) 만 맞춘다: wg0 이 떠 있으면 `wg syncconf`, 아니면 파일만 쓴다 (띄우기 / 등록은 `wg-quick@wg0`).
  - 서버 키: 평소에는 파라미터 버전만 본다 (복호화 / KMS 요청 없음). 버전이 바뀌면 다시 읽어 `wg syncconf` 로 반영 → 키 교체가 5분 안에 모든 노드에 반영된다. 노드는 키를 만들거나 쓰지 않는다 (IAM 도 읽기만). 키 형식이 아니면 실패한다.
  - 피어: `PEERS/<자기 리전>/` 아래 전부를 `[Peer]` 로 반영 (주석 `# <user id>/<device id>`) (연결 유지, 재배포 불필요). 값이 잘못되었거나 `host` 가 범위 밖 / 중복이면 그 항목은 건너뛴다 (중복은 겹친 항목 모두).
- userdata 는 ec2-asg 유닛이 [userdata/](terraform/catalog/units/aws/vpn-node/ec2-asg/userdata) 를 `templatefile` 로 렌더링해 모듈 `user_data` 로 넘긴다 (모듈은 그대로 시작 템플릿에 넣는다). 템플릿 값은 stack values (EIP 이름 / 로그 그룹 / 터널 주소는 stack locals 가 계산해 모듈과 userdata 에 같은 값을 준다). [userdata.sh.tftpl](terraform/catalog/units/aws/vpn-node/ec2-asg/userdata/userdata.sh.tftpl) 은 Terraform 주입 값을 대문자 템플릿 변수로 받아 `/etc/default/wg-node` 에 쓰고, 이후에는 그 환경변수만 쓴다. 키는 로그에 남지 않는다.
- 노드에 놓을 스크립트 / systemd 유닛은 [userdata/files/](terraform/catalog/units/aws/vpn-node/ec2-asg/userdata/files) 에 그대로의 파일로 두고 (`wg-sync.sh` → `/usr/local/sbin/wg-sync`, `wg-peers.py`, `wg0.interface` → `/usr/local/lib/wg-node/`, `wg-sync.service` / `.timer`, `wg-endpoint.sh` → `/usr/local/sbin/wg-endpoint`, `wg-quick-endpoint.conf` → `/etc/systemd/system/wg-quick@wg0.service.d/endpoint.conf`), 유닛이 `file()` 로 읽어 템플릿 `NODE_FILES` (노드 경로 => 내용) 로 끼운다. 템플릿이 아니라 `$` 이스케이프가 필요 없다. `wg0.interface` 는 실제 설정 모양 그대로 두고, 노드에서만 아는 값(개인키, NIC)이 있어 wg-sync 가 `envsubst` 로 `${...}` 를 채운다 (변수 목록을 정해 `%i` 는 그대로). userdata 한도는 16KB (지금 약 7.2KB), 넘으면 S3 에서 받아오는 방식으로 바꾼다.
- userdata (userdata/ 아래 파일 포함) 가 바뀌면 시작 템플릿 새 버전 → ASG instance refresh 로 노드를 교체한다. 서버 키는 Parameter Store 에서 다시 읽지만 노드 IP 가 바뀌어 기기 설정은 다시 받는다. 로그는 `/var/log/user-data.log`.
- 비용: 표준 파라미터 / 표준 처리량 API / `aws/ssm` 키는 무료. 복호화는 키 버전이 바뀔 때만 한다.
- 서버 키 교체: 계정 폴더에서 새 개인키를 넣고 공개키 스크립트를 돌린다 (인자가 없으면 그 폴더 `.env` 의 PREFIX / ENV / AWS_MAIN_REGION). 노드는 5분 안에 반영하고, 모든 클라이언트의 피어 공개키를 고쳐야 한다 (`peer config --force`):
  ```bash
  cd terraform/accounts/main
  aws ssm put-parameter --name /HVPN-PRD/CP/WIREGUARD/SERVER/PRIVATE-KEY --type SecureString --value "$(wg genkey)" --overwrite
  ../../../scripts/server-public-key.sh
  ```
- 터널 DNS 는 env.hcl `vpn.tunnel_dns` (기본 `1.1.1.1`). 공인 주소라 클라이언트 LAN 과 겹치지 않고, 터널로 가서 노드 IP 로 나가므로 리전 기준 응답이 온다. `null` 이면 노드 VPC 의 AWS DNS (VPC 대역 .2) 인데, 클라이언트 LAN 이 그 대역이면 질의가 LAN 으로 빠져 실패한다. `client_allowed_ips` 를 일부 대역만으로 줄이면 DNS 주소도 포함해야 한다.
- CloudWatch: env.hcl `vpn.node.cloudwatch_enabled` 하나로 지표 + 로그를 같이 켠다. 기본 끔 (개인용이라 비용 0 이 기본, 개발 중 필요할 때만 켠다).
  - 끄면 agent 설치, `CloudWatchAgentServerPolicy`, 로그 그룹이 모두 없다. 로그는 SSM 세션으로 노드의 `/var/log/user-data.log`, `/var/log/wg-sync.log` 를 본다 (destroy 하면 같이 사라진다). CPU / 네트워크는 무료 기본 EC2 지표로 본다.
  - 켜면 userdata 가 agent 를 설치하고 [userdata/cloudwatch-agent.json.tftpl](terraform/catalog/units/aws/vpn-node/ec2-asg/userdata/cloudwatch-agent.json.tftpl) 에 로그 그룹만 채워 쓴다: 지표 `mem_used_percent`, `disk_used_percent` (`/`, `CWAgent`, 사용자 지정 지표 과금), 로그 스트림 `<인스턴스ID>/user-data`, `<인스턴스ID>/wg-sync`.
  - 로그 그룹 `/<PREFIX>-<ENV>/EGRESS` (리전마다 하나, 노드와 같이 생기고 지워진다) 는 ec2-asg 모듈이 먼저 만들고 (보관 일수 `cloudwatch_retention_days`) 그 이름을 agent 설정에 채운다. agent 가 직접 만들게 두면 보관 기한 없는 그룹이 destroy 후에도 남는다.
- 인스턴스 접속은 SSM Session Manager 만 (instance profile 에 SSM 권한). SSH 포트와 키페어는 없다.

## 주의

- 저장소가 public 이면 Actions 로그와 `plan.log` 를 누구나 볼 수 있다. VPN 키는 서버 안에서만 만들어져 로그에 나오지 않지만, 계정 ID 와 리소스 구성은 보인다.
- prefix 는 env.hcl (`prefix`), 환경은 env.hcl (`env`) 과 환경 폴더, 메인 리전은 env.hcl `aws_main_region`, VPN 리전은 env.hcl `vpn.regions` 로 바꾼다. prefix / 환경을 바꾸면 README 의 파라미터 경로(`/HVPN-PRD/CP/WIREGUARD/...`)도 바뀐다.
- 모든 리소스에 `ManagedBy = "Terraform"` 태그: provider `default_tags`. 예외 처리: EC2 `volume_tags` 는 `aws_default_tags` 를 직접 합치고, state 버킷(terragrunt 생성)은 `s3_bucket_tags`.
- terraform 밖에서 만든 것의 태그: `ManagedBy` = 종류, `CreatedBy` = 실제로 만든 것.
  - `Bootstrap`: terraform 보다 먼저 있어야 하는 것 (`CreatedBy = bootstrap-aws-github-oidc.sh`).
  - `Application`: 배포 후 우리 프로그램이 만드는 것 (`CreatedBy = hvpn-admin-cli`). 노드가 쓰는 `ENDPOINTS` 는 꺼지면 지워져 태그를 안 단다. nuke 는 SSM 파라미터를 태그가 아니라 이름으로 남긴다.

## CI (GitHub Actions)

[.github/workflows/terraform.yml](.github/workflows/terraform.yml). 대상 계정 폴더는 `WORKING_DIR` (기본 `terraform/accounts/main`, 수동 실행 입력 `working_dir` 로 바꾼다). 계정을 늘리면 그 폴더를 넣어 수동 실행한다.

| Job | 언제 | 인프라 접속 | 내용 |
|---|---|---|---|
| fmt-check | 모든 브랜치 push | 안 함 | `make tf-fmt-check WORKING_DIR=terraform` (catalog 포함) |
| validate | fmt-check 성공 후 | 안 함 | `make tf-validate` (계정 폴더, init -backend=false + validate) + `make tf-test WORKING_DIR=terraform/catalog/modules` + `make cli-test` + `make lambda-ci` + `make tf-scan` (trivy) |
| plan | validate 성공 후 (`main` 만) | 함 (OIDC) | `make lambda-build` → `run --all --backend-bootstrap plan` → `plan.log` 아티팩트 + Job Summary |
| apply | plan 성공 후 | 함 (OIDC) | Environment `production` 승인자가 승인해야 실행. `make lambda-build` 를 다시 돌린다 (같은 코드면 같은 zip 이라 plan 과 같다) |

[.github/workflows/destroy.yml](.github/workflows/destroy.yml): 배포와 따로 수동으로만 돌린다 (`main` 만, 입력 `working_dir`).

| Job | 언제 | 내용 |
|---|---|---|
| destroy | Run workflow | 승인 없이 삭제 (exclude 된 것 제외) |
| destroy-all | destroy 성공 후 | Environment `destroy` 승인자가 승인하면 vpc, network, kms, budget, iam 까지 삭제 (`DESTROY_ALL=true`). ssm-parameter 와 리전 기록은 남는다. 승인 안 하면 대기 (30일 후 만료) |

[.github/workflows/destroy-node-nightly.yml](.github/workflows/destroy-node-nightly.yml): 매일 19:00 UTC(04:00 KST) 승인 없이 노드 (전 리전 node 유닛, `make tf-destroy-node` 와 같은 대상) 만 삭제한다. `main` 토큰으로 역할을 쓴다. concurrency 그룹에 넣지 않는다 (승인 대기 중인 apply 에 막히지 않게). apply 가 노드 state 를 잠그고 있으면 15분까지 기다린다.

[.github/workflows/aws-nuke.yml](.github/workflows/aws-nuke.yml): 매일 09:00 UTC(18:00 KST) terraform 이 만들지 않은 리소스를 [aws-nuke](https://github.com/ekristen/aws-nuke) 로 삭제한다 ([nuke/aws-nuke.sh](nuke/aws-nuke.sh)). Repository Variable `AWS_NUKE_ENABLED` 가 `true` 가 아니면 목록만 만든다. 수동 실행은 입력 `delete` 를 켰을 때만 지운다.

- 남길 것은 [nuke/aws-nuke.yaml](nuke/aws-nuke.yaml): `ManagedBy = "Terraform"` 태그 (terraform 이 만든 것), `ManagedBy = "Bootstrap"` 태그 (terraform 보다 먼저 있어야 해서 스크립트나 손으로 만든 것. terraform 밖에서 만들고 남길 것에 이 태그를 단다), 태그를 못 보는 것은 이름 (`<PREFIX>-*` EventBridge 규칙 / 대상, `/<PREFIX>-*` SSM 파라미터, `BUDGET-DAILY`), `TerraformExecutionRole` 과 GitHub OIDC provider.
- **terraform 에 새 리소스 타입을 넣으면** 태그가 붙는지, aws-nuke 가 그 타입의 태그를 읽는지 확인하고 목록 실행으로 본다. 둘 중 하나라도 아니면 이름 필터를 넣는다 (안 넣으면 밤에 지워진다).
- 타입을 통째로 뺀 것: `S3Object` (버킷 태그를 못 봐서 state 가 지워진다), `EC2DHCPOption` (쓰는 중인 기본값이라 늘 실패), IAM 사용자 / 그룹 / SAML provider (로그인).
- 로그와 Summary 에는 지울 것만 나온다 (`--quiet`). 남기는 SSM 파라미터 이름에 사용자 / 기기 이름이 있고 public 저장소 로그는 누구나 본다.
- `terraform-deploy` 그룹이라 CI apply 와 겹치지 않는다. 로컬 `make tf-apply` 는 막지 못하므로 그 시각을 피한다.
- 로컬에서 목록만 보기: 계정 폴더에서 `../../../nuke/aws-nuke.sh` (aws-nuke, jq 필요). `--delete` 면 지운다.
- 버전을 올리면 `AWS_NUKE_VERSION` 과 `AWS_NUKE_SHA256` (릴리스 `checksums.txt` 의 linux-arm64) 을 같이 바꾼다.

- destroy / destroy-all job 은 concurrency 그룹에 넣지 않는다 (승인 대기 중인 apply 에 막히거나, destroy-all 승인 대기가 다음 apply 를 막지 않게). 동시 실행은 state 잠금이 막는다.
- 배포된 것이 없을 때 destroy 가 실패하지 않도록 dependency `mock_outputs_allowed_terraform_commands` 에 `destroy` 포함.
- `destroy` Environment 가 없으면 GitHub 가 보호 규칙 없이 자동 생성해 destroy-all 이 승인 없이 실행된다. 반드시 먼저 만든다.
- plan 은 동시 실행 제한 없음 (`-lock=false`). apply 는 `concurrency: terraform-deploy` (취소 없음) 로 한 번에 하나씩 순서대로 실행한다.
- `--backend-bootstrap`: state 버킷이 없으면 첫 실행 때 만든다.
- plan 파일(`-out`)은 apply 에 재사용하지 않는다. 의존 유닛이 아직 없으면 plan 에 mock 값이 들어가 그대로 apply 할 수 없기 때문 (state 를 유닛별로 나눈 구조의 한계). plan 은 열람용으로 `plan.log` 아티팩트(7일 보관)와 Job Summary 에 남기고, apply 는 `run --all apply` 가 의존 순서대로 실제 값으로 다시 계산한다.
- mock(`mock_outputs`)은 `validate` / `plan` / `init` / `destroy` 에만 허용한다. 유닛 하나만 plan 해도 의존 유닛이 없으면 mock 으로 돌고, `apply` 에는 쓰이지 않는다.
- 모든 job 은 계정 폴더 전체를 실행한다.
- Repository Secrets: `AWS_ACCOUNT_ID`, `BUDGET_EMAIL` (공개 저장소는 로그도 공개라 `***` 로 가린다. 아티팩트는 가려지지 않아 plan job 이 계정 ID 를 직접 가리고, 메일은 budget 모듈이 `sensitive` 로 가린다).
- Repository Variables: `STATE_REGION` (비우면 ap-northeast-2), `PREFIX` / `ENV` / `AWS_MAIN_REGION` (비우면 env.hcl 기본값), `TERRAFORM_ROLE_ARN`, `AWS_REGION` (OIDC 로그인 리전, 기본 ap-south-1), `AWS_NUKE_ENABLED` (`true` 면 aws-nuke 가 매일 삭제).

### OIDC

scripts/ 와 nuke/ 의 스크립트는 값을 인자 > 환경 변수 (실행한 폴더의 `.env` 포함, 이미 있는 환경 변수가 이긴다) > 입력 순으로 정한다 ([scripts/lib.sh](scripts/lib.sh)). `--non-interactive` 면 묻지 않고, 기본값 없는 필수 값이 없으면 실패하며, 확인 질문은 yes 로 본다 (ssm-parameter 훅이 이렇게 부른다).

CI 는 GitHub OIDC 토큰으로 배포 역할을 assume 한다 (장기 액세스 키 없음). Identity provider 와 역할은 [scripts/bootstrap-aws-github-oidc.sh](scripts/bootstrap-aws-github-oidc.sh) 로 사람이 한 번 만든다 (멱등: 있으면 건너뛰고, 역할 신뢰 정책은 덮어씀).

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
- plan / destroy / destroy-node-nightly / aws-nuke 는 environment 가 없으므로 `ref:refs/heads/main`, apply / destroy-all 은 각 environment 이름 (`production` / `destroy`) 으로 토큰이 발급된다.
- 역할을 Terraform(CI) 으로 관리하지 않는 이유: CI 자신의 자격 증명이라 잘못 바꾸면 스스로 잠긴다.

### 캐시

[.github/actions/setup-tools](.github/actions/setup-tools/action.yml)

| 대상 | 방식 | 키 |
|---|---|---|
| terraform / terragrunt 바이너리 | `actions/cache` (`.ci-bin`) | `.terraform-version`, `.terragrunt-version` |
| provider (유닛) | `TG_PROVIDER_CACHE=1` (terragrunt provider cache server) + `actions/cache` | OS + arch + `.terraform.lock.hcl` 해시. 정확히 같을 때만 쓴다 |
| provider (모듈 테스트) | test 단계에서만 `TF_PLUGIN_CACHE_DIR` | 없음 (실행마다 한 번 받아 모듈끼리 같이 쓴다) |

provider cache server 를 쓰는 이유: `TF_PLUGIN_CACHE_DIR` 는 `run --all` 병렬 init 에서 동시 쓰기가 안전하지 않다.

### lock 파일

`.terraform.lock.hcl` 은 CI(linux_arm64, `ubuntu-24.04-arm`) 와 로컬(darwin_arm64) 해시를 담는다. 다른 플랫폼(x86 CI, Intel Mac)을 쓰면 [Makefile](Makefile) `tf-lock` 의 `-platform` 에 더한다. 없으면 CI 에서 provider cache 사용 시 checksum 오류가 난다.

- 커밋하는 곳: 계정 폴더의 일반 unit 폴더, `catalog/units/<cloud>/<유닛>/` (stack 이 생성 때 유닛과 같이 복사한다). `.terragrunt-stack/` 와 모듈 lock 은 git 제외.
- provider 버전은 [aws.hcl](terraform/accounts/aws.hcl) 이 `versions_override.tf` 로 정확히 고정한다 (모듈 `versions.tf` 는 `~>` 범위만).
- 버전을 바꾸면 lock 을 다시 만든다 (유닛마다 플랫폼별로 provider 를 받아 5~10분 걸린다). `catalog/units/aws/vpn-node/*` 에는 `prd/vpc` 의 lock 을 복사한다: 모두 aws provider 만 쓰고, `prd/vpc` 는 `env.hcl` 의 VPN 리전과 상관없이 늘 있다. 다른 provider 를 쓰는 stack 유닛은 `units/<cloud>/` 에 따로 두고, 같은 provider 를 쓰는 일반 유닛의 lock 을 복사하는 줄을 더한다. 모듈 lock 은 git 제외라 만들지 않는다 (tf-test 가 그때 만든다). 접속하지 않으므로 `AWS_ACCOUNT_ID` 가 없으면 더미 값을 쓴다.

```bash
make tf-lock WORKING_DIR=terraform/accounts/main
```
