# DEVELOP

구현 설명. 사용 방법(런북)은 [README.md](README.md), 생기는 리소스 목록은 [RESOURCES.md](RESOURCES.md).

## 구조

```
terraform/
├── com.hcl                      # 모든 유닛이 include: 공통 상수 (AWS 리전 숏코드), remote state (모든 클라우드 공통, AWS S3). 다른 파일을 읽지 않는다
├── modules/cloudflare/
│   └── dns-record/              # zone 이름 → zone ID, 레코드 map → for_each. tests/ (make tf-test WORKING_DIR=terraform/modules)
├── modules/aws/
│   ├── vpc/                     # 컴포지트 예외: VPC 하나 (호출 쪽 for_each) = VPC, IGW, 퍼블릭 서브넷, 라우트. vpc_id 를 주면 그 VPC 에 보조 대역만. tests/
│   ├── vpc-security-group/
│   ├── cloudwatch/              # CloudWatch 기본 기능을 종류별 map 으로 (지금은 log_groups)
│   ├── eip/                     # instance_id 또는 network_interface_id 가 있으면 붙인다. tests/
│   ├── ec2-asg/                 # 인스턴스 1대 ASG + 시작 템플릿 + IAM 역할(<이름>-ROLE) + instance profile. 서브넷 여러 개 = 자리 있는 AZ 에 띄움. 외부 역할 ARN 주입 가능. tests/
│   ├── iam/                     # IAM 역할 + instance profile
│   ├── iam-service-linked-role/ # 서비스 연결 역할. tests/
│   ├── account-region/          # opt-in 리전 켜기 (끄지 않는다). tests/
│   ├── budget/                  # AWS Budgets 비용 예산 + 메일 알림. tests/
│   └── ssm-parameter/           # 항목별 retain = true 면 처음 값만 넣고 수정 추적 안 함, 삭제 방지. tests/
└── account/                     # 환경 / 계정 단위. 통째로 복사해 늘린다 (그 폴더에서 make)
    ├── Makefile                 # 받은 명령을 이 폴더 경로와 같이 루트 Makefile 로 넘긴다
    ├── .env.example             # 로컬 설정 예시 (.env 는 git 제외)
    ├── .envrc                   # direnv: 이 폴더에 들어오면 .env 로드, hvpn-admin 을 PATH 에
    ├── env.hcl                  # aws: 환경 값, 켤 VPN 리전 (com.hcl 을 읽는다), aws provider / 버전
    ├── vpc/ vpc_main.hcl        # 기본(서비스) VPC (기본 리전). vpc 모듈 호출 하나
    ├── ssm-parameter/           # SSM 파라미터 (기본 리전, destroy 제외)
    │   ├── conf.hcl             # 경로 `path` (vpn-node 도 읽는다)
    │   └── ssm_<용도>.hcl       # 용도별 파라미터 (자동 수집): ssm_server_key (서버 키), ssm_vpn_config (켜진 리전, 기본 리전)
    ├── budget/ budget_cost.hcl  # 비용 예산 (destroy 제외). BUDGET_EMAIL 이 비면 메일 없이 예산만
    ├── iam/ iam_aws_service.hcl # 서비스 연결 역할 (destroy 제외, vpn-node 보다 먼저). 이미 있으면 import 블록으로 가져온다
    ├── account-region/ region_vpn.hcl # vpn.regions 중 opt-in 리전을 계정에서 켠다 (vpn-network 보다 먼저). destroy 해도 리전은 켜진 채
    ├── vpn-network/             # 리전 유닛 묶음: 노드 네트워크 (VPC / 서브넷 / SG). 무료라 destroy 제외 (DESTROY_ALL 만)
    │   ├── terragrunt.stack.hcl # com.hcl 리전마다 units/aws/vpn-network 로 .terragrunt-stack/<리전> 유닛을 만든다 (git 제외, run --all 이 자동 생성)
    │   └── network_vpc_egress.hcl # 모듈 입력 (처리 중인 리전 하나 기준): vpc, vpc_security_group
    ├── vpn-node/                # 리전 유닛 묶음: 노드 (같은 리전 vpn-network 에 의존). egress.enabled 인 리전만
    │   ├── terragrunt.stack.hcl # 같은 모양, units/aws/vpn-node
    │   ├── node_config.hcl      # 공통 값 + 전 리전 표 (vpn-network, ssm-parameter 도 읽는다)
    │   ├── node_<종류>_egress.hcl  # 모듈 입력 (처리 중인 리전 하나 기준): ec2, eip, cloudwatch
    │   └── templates/           # userdata.sh.tftpl + 노드에 놓을 파일, cloudwatch-agent.json
    └── cloudflare/              # 도메인 사용 시 (VPN_NODE_DOMAIN)
        ├── provider.hcl         # cloudflare provider / 버전 (env.hcl 은 읽지 않는다)
        └── vpn-node-dns/        # 같은 모양: conf.hcl, terragrunt.stack.hcl → 같은 리전 vpn-node (output endpoints). 노드마다 A 레코드
terraform/units/                 # 리전 유닛 원본 (계정 밖이라 run --all 이 직접 잡지 않는다)
├── aws/region.hcl               # 리전 유닛 공통 include: provider (리전 = 만든 폴더 이름, STS 는 메인 리전) / 버전
├── aws/vpn-network/
│   ├── terragrunt.hcl           # source (이 폴더), dependency (기본 리전만 vpc), inputs (계정 vpn-network/ 설정 hcl)
│   ├── main.tf                  # 모듈 연결: vpc (기본 리전은 vpc 유닛 VPC 에 보조 대역), sg
│   ├── locals.tf                # AZ 조회 → 서브넷, vpc output → SG, output 값
│   ├── variable.tf              # 입력 검사 (리전 번호 중복)
│   └── output.tf                # vpc_id, subnet_ids, security_group_ids
├── aws/vpn-node/
│   ├── terragrunt.hcl           # source, dependency (같은 리전 vpn-network: 서브넷 / SG 를 inputs 에서 ASG 에), inputs (계정 vpn-node/ 설정 hcl)
│   ├── main.tf                  # 모듈 연결: cloudwatch, eip, ec2_asg(+ 역할)
│   ├── locals.tf                # 모듈 output → output 값 (endpoints, nodes)
│   ├── variable.tf              # 입력 검사 (노드 번호)
│   └── output.tf
└── cloudflare/vpn-node-dns/     # terragrunt.hcl, main.tf (기존 레코드 import), variable.tf, output.tf
.github/
├── workflows/terraform.yml      # CI
└── actions/setup-tools/         # terraform / terragrunt 설치 + 캐시
apps/                            # 실행 단위 프로그램. 종류는 이름 접미사로 (-cli, -api, -web)
└── hvpn-admin-cli/              # hvpn-admin 관리 명령 (uv 프로젝트, Typer)
    ├── pyproject.toml / uv.lock / .python-version
    ├── src/hvpn_admin/
    │   ├── app.py               # 최상위 명령. 묶음을 add_typer 로 붙인다
    │   ├── commands/peer.py     # peer add / config / remove / list / gc (SSM 에 바로, 공개키만)
    │   ├── peers.py             # SSM 피어 저장 + host 예약 (명령과 분리)
    │   ├── client.py            # 기기 설정 .conf / QR / zip (권한 600)
    │   └── keys.py / push.py    # 키 생성, 노드에 즉시 반영 (Run Command)
    └── tests/                   # pytest (make cli-test)
```

모듈 규칙:

- 모든 모듈은 `for_each` 기반이다. 입력은 "논리 key → 설정" map (`vpcs`, `subnets`, `instances` ...) 이고, 한 번에 여러 개를 만든다. output 도 같은 key 의 map (`module.vpc.vpcs["<key>"].id`).
- 공통 태그는 모듈의 `tags`, 항목별 태그는 항목의 `tags` (합쳐서 붙인다).
- 모듈은 다른 모듈을 참조하지 않는다 (모듈을 조합하는 모듈을 두지 않는다). 조합은 유닛에서 한다 (예: `vpc` 유닛, `vpn-network`).
- 모듈 하나의 계산 / 검사 로직은 모듈에 두고 모듈 옆 `tests/` 로 검사한다 (mock provider, `make tf-test WORKING_DIR=terraform/modules`). 조합의 계산 / 검사는 유닛의 locals / variable validation 에 둔다 (유닛엔 테스트 없음).
- 만들지 않을 때는 빈 map 을 넘긴다 (`count` 를 쓰지 않는다).

네트워크는 수명이 다른 두 가지다. 기본 리전 VPN 노드만 기본 VPC 를 같이 쓴다 (VPC / IGW 공유, 대역 / 서브넷 / 라우트 테이블 / SG 는 따로):

| | 기본 VPC (`vpc` 유닛) | VPN 전용 VPC (vpn-network 리전 유닛) |
|---|---|---|
| 리전 | 메인 리전 (`AWS_MAIN_REGION`) | `vpn.regions` 의 기본 리전 외 리전 |
| 쓰는 곳 | 앞으로 붙을 다른 서비스 + 기본 리전 VPN 노드 | 그 리전 VPN 노드만 |
| 수명 | 상시 (destroy 제외) | 리전이 vpn.regions 에 있는 동안 (destroy 제외, `DESTROY_ALL` 만) |
| 서브넷 | 퍼블릭, AZ 2개 ([vpc/vpc_main.hcl](terraform/account/vpc/vpc_main.hcl)). 기본 리전 VPN 노드는 VPN VPC 대역 `10.64.<number>.0/24` 를 보조 CIDR 로 붙여 자기 서브넷을 만든다 (vpn-network) | 퍼블릭, 노드 타입을 파는 AZ 마다 하나 |

NAT Gateway 는 두지 않는다 (월 $30+). 인터넷이 필요한 리소스는 퍼블릭 서브넷에서 IGW 로 바로 나간다. VPC / 서브넷 / IGW / 라우트 테이블은 무료.

대역 계획 (VPC 끼리 나중에 이어도 겹치지 않게 용도별로 나눈다):

| 대역 | 용도 |
|---|---|
| `10.0.0.0/13` | 기본(서비스) VPC. 기본 리전 `10.0.0.0/16` |
| `10.64.0.0/16` | VPN 노드 VPC ([env.hcl](terraform/account/env.hcl) `vpn.pool.vpc`). 리전마다 `number` 번째 `/24` |
| `10.65.0.0/16` | WireGuard 터널 (`vpn.pool.tunnel`). 리전마다 `number` 번째 `/24` |

위치는 고정이다 ([vpn-node/node_config.hcl](terraform/account/vpn-node/node_config.hcl)). 주소만 보고 용도(두 번째 옥텟)와 리전(세 번째 옥텟 = `number`)을 안다:

| 대역 | 용도 | 하이데라바드 (`number` 32) |
|---|---|---|
| `10.64.<number>.0/24` | VPN 노드 VPC 대역. 기본 리전은 기본 VPC 의 보조 CIDR | `10.64.32.0/24` |
| `/27` × AZ | AZ 별 노드 서브넷. AZ 글자 순서로 고정 (a = `.0`, b = `.32`, ... f = `.160`). 없는 AZ 는 비워 둔다 | `10.64.32.32/27` (2b) |
| `10.65.<number>.0/24` | WireGuard 터널 (서버 `.1`, 클라이언트 `.<host>`) | `10.65.32.0/24` |

- `client_dns = null` 이면 노드 VPC 의 AWS DNS (기본 대역 + 2): 기본 리전은 기본 VPC 라 `10.0.0.2`, 다른 리전은 `10.64.<number>.2`. 보조 CIDR 의 `+2` 에는 DNS 가 없어서 VPC 기본 대역으로 계산한다.
- 터널은 VPC CIDR 밖에 둔다. 출구 전용 VPN 이라 클라이언트는 밖에서 닿으면 안 된다: AWS 라우팅 / 피어링 / SG 의 VPC 대역 규칙 어디에도 터널 대역이 없다.
- `172.16.0.0/12`, `192.168.0.0/16`, `100.64.0.0/10` 은 클라이언트 쪽 LAN / Docker / 통신사 CGNAT 와 겹치기 쉬워 쓰지 않는다.
- `number` 는 [com.hcl](terraform/com.hcl) `aws_regions` 에 리전마다 고정이다 (켜는 순서로 매기면 리전을 추가 / 삭제할 때 밀려서 VPC 가 교체된다). 지역 그룹(ap-east, ap-northeast, ... us-west) x 10 + 리전 끝자리 (예: ap-south-2 = 32, us-west-1 = 191). 새 지역 그룹은 다음 10 단위. 세 번째 옥텟이라 255 까지. 노드 서브넷 `/27` 은 AZ 마다 27 대.

VPN 노드 한 벌 (리전마다 vpn-network + vpn-node 유닛, 노드 key `EGRESS` 하나):

```
vpn-network: AZ 조회(노드 타입을 파는 AZ) → vpc 모듈(vpc, igw, AZ 별 subnet, rtb 0.0.0.0/0 → igw. 기본 리전은 보조 대역 + subnet, rtb) → sg(WireGuard UDP)
vpn-node:    eip(할당만) → ec2_asg(시작 템플릿, 1대, vpn-network 서브넷 전부 / sg, IAM 역할)
```

- 대역 계산은 [vpn-node/node_config.hcl](terraform/account/vpn-node/node_config.hcl), 리전 사이 번호 중복 검사는 [variable.tf](terraform/units/aws/vpn-network/variable.tf) validation (`region_numbers`: 리전 유닛마다 켠 리전 전체의 번호를 받는다).
- 터널 대역이 리전 단위라 노드는 리전당 하나다.
- 이름: `<PREFIX>-<ENV>-<종류>-<KEY>`, 대문자. 리전에 묶인 리소스는 리전 숏코드, 노드에 붙는 리소스는 노드 번호까지 (예: `HVPN-PRD-SG-EGRESS-APS1`, `HVPN-PRD-EC2-EGRESS-APS1-001`). SSM 경로 / 로그 그룹도 `/<PREFIX>-<ENV>/...` 대문자.
- 소문자만 되는 곳(S3 버킷)만 `lower()`. prefix / env 가 안 들어가는 값(DNS 이름, 숏코드)은 소문자.
- 네트워크도 종류가 앞이다. 기본 VPC 는 기본 리전에 하나라 숏코드가 없다: `HVPN-PRD-VPC`, `-IGW`, `-SBN-PUBLIC-A`, `-RTB-PUBLIC`, `-SG-DEFAULT-UNUSED`. VPN 노드 쪽은 `EGRESS-<숏코드>` 를 붙인다: `HVPN-PRD-SBN-EGRESS-APS1-PUBLIC`, `HVPN-PRD-RTB-EGRESS-APS1-PUBLIC` (기본 리전 아닌 곳은 `HVPN-PRD-VPC-EGRESS-<숏코드>`, `HVPN-PRD-IGW-EGRESS-<숏코드>`, `HVPN-PRD-SG-EGRESS-<숏코드>-DEFAULT-UNUSED` 도).
- 노드는 인스턴스 1대짜리 ASG 로 띄운다. 서브넷을 AZ 마다 주어 AWS 가 자리 있는 AZ 를 고른다 (한 AZ 의 `InsufficientInstanceCapacity` 를 피한다). 모든 AZ 가 막히면 ASG 가 뒤에서 계속 시도하고, apply 는 `wait_for_capacity_timeout`(5분) 뒤 실패로 알린다. 노드가 죽으면 ASG 가 다시 띄운다.
- 노드마다 EIP(고정 공인 IP) 하나. 클라이언트 설정의 `Endpoint` 가 된다. ASG 가 띄워서 EIP 를 미리 붙일 수 없어, 서브넷이 부팅 때 임시 공인 IP 를 주고 (설치용) userdata 가 설치 뒤 EIP 를 이름 태그로 찾아 자기에게 붙인다 (`--allow-reassociation`). 노드 역할은 `ec2:DescribeAddresses` 와, 자기 Name 태그 인스턴스에만 `ec2:AssociateAddress`. 인스턴스를 다시 띄워도 EIP 는 남아 주소가 유지된다.
- AMI 는 시작 템플릿이 `resolve:ssm:` 으로 띄울 때 읽는다 (plan 에 AMI 변경이 안 생긴다). userdata 를 바꾸면 시작 템플릿 새 버전 → instance refresh 로 노드를 끄고 다시 띄운다.
- 순서: vpn-network 의 `subnet_ids` output 은 vpc 모듈의 `public_subnet_ids` (라우트 / 연결 뒤에 나온다) 라 vpn-node 의 ASG 는 인터넷 라우트가 붙은 뒤에 만들어진다. EIP 와 ASG 는 순서가 없다 (userdata 가 EIP 가 생길 때까지 기다린다). 유닛 간에는 vpn-network → `account-region` (순서만), 기본 리전만 → `vpc` (dependency: `vpc_ids` / `igw_ids` 의 `main`, units/aws/vpn-network/terragrunt.hcl inputs 가 vpc 입력에 `vpc_id` / `igw_id` 로 넣는다). vpn-node → 같은 리전 vpn-network (dependency: 서브넷 / SG, 노드를 켠 리전만), `ssm-parameter`, `iam` (순서만). 새 계정 첫 plan 은 vpc 가 없어 mock 이다 (apply 는 plan 파일 없이 vpc 를 먼저 만들고 실제 값으로 돈다).
- EC2 역할은 `ec2-asg` 모듈이 `<EC2 이름>-ROLE` 로 만든다 (instance profile 은 `<EC2 이름>-PROFILE`). IAM 은 글로벌이라 EC2 이름의 숏코드가 리전끼리 겹치지 않게 한다 (`HVPN-PRD-EC2-EGRESS-APS1-001` → `...-ROLE`). 외부 역할을 쓰려면 `iam.role_arn` 을 준다 (역할을 만들지 않고, 정책도 붙이지 않는다).
- VPN 과 관계없는 서비스는 `vpn-network` / `vpn-node` 에 넣지 않고 별도 유닛으로 만들고, 네트워크는 `vpc` 유닛 output 을 dependency 로 받는다.

유닛 폴더 규칙:

| 파일 | 역할 |
|---|---|
| `<종류>_<용도>.hcl` | 용도 하나의 설정 (모든 계산은 여기). `locals.<모듈>` 에 단일 유닛은 key → 설정, 리전 유닛은 처리 중인 리전 하나 기준 key → 설정 (`basename(get_original_terragrunt_dir())`). 하위 모듈도 같은 파일에 (예: vpn-network `network_vpc_egress.hcl` → `locals.vpc`, `locals.vpc_security_group`. vpn-network 는 `network_`, vpn-node 는 `node_` 접두사). 파일을 넣으면 대상이 된다 |
| `conf.hcl` (vpn-node 는 `node_config.hcl`, vpn-network 도 읽는다) | 리전 유닛 묶음의 설정 값 (모듈 입력 파일들이 `conf` 로 읽는다). 단일 유닛은 다른 유닛이 읽는 고정값만 (ssm-parameter `path`) |
| `terragrunt.hcl` | 단일 유닛: 폴더의 `<종류>_*.hcl` 을 `fileset` 으로 모아 `merge` 해서 inputs 로 넘긴다 (모든 단일 유닛이 같은 모양, 계산 없음). key 가 파일 사이에 겹치면 뒤 파일이 덮어쓴다 |
| `main.tf` | 모듈 선언 + 연결만. 입력은 `var.<이름>` / `local.<이름>`, for_each 모듈(vpc)은 `each.value.<이름>` (for / 조건식 / 다른 모듈 output 참조는 locals.tf) |
| `locals.tf` | vpn-network / vpn-node 만: 같은 apply 의 모듈 output 을 거쳐야 하는 모듈 입력 (vpn-network: AZ 조회 `data` → 서브넷, vpc → SG) 과 output 값. 다른 유닛은 없다 |
| `variable.tf` | 선언 + 입력 검사(validation) |
| `output.tf` | output. 계산 없이 모듈 output / local 연결만 |
| `terragrunt.stack.hcl` | 리전 유닛 묶음(`vpn-network`, `vpn-node`, `cloudflare/vpn-node-dns`). com.hcl 리전마다 `expansion` 으로 `terraform/units/<cloud>/<유닛>` 을 복사해 `.terragrunt-stack/<리전>/` 유닛을 만든다. 설정 hcl / templates 는 이 폴더, 구현(`terragrunt.hcl`, `*.tf`)은 units/ 원본 하나. 켜지 않은 리전은 모듈 입력이 빈 map |
| `provider.hcl` | 다른 클라우드의 provider 생성 (`<cloud>/provider.hcl`). aws provider 는 기본 리전 유닛은 env.hcl, 리전 유닛은 [units/aws/region.hcl](terraform/units/aws/region.hcl) (폴더 리전) 을 include 해 만든다. 같은 이름 generate 는 include 끼리 겹칠 수 없어 리전 유닛은 env.hcl 을 include 하지 않는다. 버전은 env.hcl `aws_provider_version` 하나 |
| `terraform/units/<cloud>/<유닛>/terragrunt.hcl` | 리전 유닛 원본. 리전 = 만든 폴더 이름. com (aws 는 + `units/aws/region.hcl`, cloudflare 는 + `provider.hcl`) 을 include. env.hcl 은 include 하지 않는다: 기본 리전 provider 와 이름이 겹쳐서, 여기서 provider / 버전을 만들고 env.hcl 은 값만 읽는다. 계정 안에 두면 run --all 이 원본도 유닛으로 잡아 계정 밖에 둔다 |

다른 인프라를 추가할 때는 `terraform/<account>/<cloud>/provider.hcl` 과 `terraform/modules/<cloud>/` 를 같은 방식으로 만든다 (예: cloudflare). aws 유닛은 `com_vars`, `env_vars` (provider 포함, 리전 유닛은 `com_vars`), 다른 클라우드 유닛은 `com_vars`, `provider` 를 include 한다 (state 는 com.hcl 에 있다).

클라우드 간 참조는 dependency output 으로만 한다. cloudflare 유닛은 aws env.hcl 을 읽지 않는다 (`cloudflare/vpn-node-dns/.terragrunt-stack/<리전>` → `vpn-node/.terragrunt-stack/<리전>` 한쪽으로만, aws 는 DNS 를 모른다).

## 환경 값

[terraform/account/env.hcl](terraform/account/env.hcl), [units/cloudflare/vpn-node-dns/terragrunt.hcl](terraform/units/cloudflare/vpn-node-dns/terragrunt.hcl) (`VPN_NODE_DOMAIN`), [terraform/com.hcl](terraform/com.hcl) (state) 이 환경변수에서 읽는다. 로컬은 계정 폴더의 `.env` (`.envrc` / direnv 가 로드), CI 는 Repository Variables / Secrets.

| 변수 | 기본값 | 설명 |
|---|---|---|
| `AWS_ACCOUNT_ID` | (필수) | 배포 계정. provider `allowed_account_ids`, state 버킷 이름 |
| `AWS_MAIN_REGION` | `ap-south-1` | 메인 리전. 기본 provider, 기본 VPC, WireGuard 키(Parameter Store). AWS SDK 의 `AWS_REGION` 과 따로 (terraform 은 `AWS_REGION` 을 안 읽는다). [com.hcl](terraform/com.hcl) `aws_regions` 에 있어야 함 |
| `ENV` | `PRD` | `Environment` 태그 (대문자로 바꿔 쓴다) |
| `PREFIX` | `HVPN` | 리소스 이름 접두사 (대문자로 바꿔 쓴다) |
| `VPN_NODE_DOMAIN` | (사용 안 함) | VPN 노드 전용 도메인 (Cloudflare zone 이거나 그 하위, 예: `hvpn.example.com`). 있으면 노드 DNS 레코드, 비어 있으면 `cloudflare/` 유닛은 plan / apply / destroy 에서 빠진다 |
| `CLOUDFLARE_API_TOKEN` | | 로컬은 `.env` (git 제외), CI 는 Secret. provider 가 직접 읽는다. zone 의 Zone:Read + DNS:Edit |
| `BUDGET_EMAIL` | (메일 없음) | 비용 알림 메일 (env.hcl `budget.email` 이 읽는다). `budget` 유닛은 예산 `<PREFIX>-<ENV>-BUDGET-<기간>` (env.hcl `budget.period` DAILY, `budget.limit_usd` $0.01 / 비우면 예산 없음, 크레딧을 뺀 실제 청구 기준) 을 만들고, 메일이 있으면 넘었을 때 알림 |
| `TERRAFORM_ROLE_ARN` | (없음) | terraform 실행 역할 (`TerraformExecutionRole`, 스크립트가 만든다). CI 는 GitHub 변수로 OIDC 에서 바로 assume (job env 로는 안 넘긴다), 로컬은 `.env` 로 provider / state 가 SSO 자격 증명에서 assume. 비우면 받은 자격 증명 그대로 |
| `STATE_BUCKET` | (아래 규칙) | state 버킷 고정 |
| `STATE_REGION` | `ap-northeast-2` | state 버킷 리전 (서울). `AWS_MAIN_REGION` 과 따로 |

state 버킷: `<prefix>-<env>-tfstate-<AWS_ACCOUNT_ID>-<state 리전숏코드>` (소문자) (S3 native lock, `use_lockfile`). `STATE_REGION` / `PREFIX` / `ENV` 를 바꾸면 버킷 이름도 바뀌어 기존 state 를 못 찾으므로, 바꿀 때는 `STATE_BUCKET` / `STATE_REGION` 에 기존 값을 넣는다. [com.hcl](terraform/com.hcl) `remote_state` 에 있고 모든 클라우드의 유닛이 같이 쓴다. key 는 terraform/ 기준 유닛 경로 (`account/vpn-node/regions/ap-south-1/terraform.tfstate`, `account/cloudflare/vpn-node-dns/regions/ap-south-1/terraform.tfstate`). 스택이 만든 리전 유닛은 경로의 `.terragrunt-stack` 을 `regions` 로 바꿔 쓴다 (리전 폴더를 손으로 두던 때의 state 를 그대로 읽는다). 리전마다 state 가 따로다. account 폴더를 복사하면 key 도 폴더 이름으로 갈린다.

VPN 설정은 env.hcl `vpn` 에 모여 있다: 리전 `vpn.regions`, VPN 대역 `vpn.pool` (`vpc` / `tunnel`). 리전별 대역 번호는 com.hcl `aws_regions`, 기본 VPC 는 [vpc/vpc_main.hcl](terraform/account/vpc/vpc_main.hcl), WireGuard 공통 값(port, client_dns) 은 `vpn.wireguard`, 키 / 클라이언트 파라미터 경로는 [ssm-parameter/conf.hcl](terraform/account/ssm-parameter/conf.hcl) `path` (vpn-node 도 읽는다). 인스턴스 타입 / AMI 는 `vpn.node` (`instance_type`, `ami_ssm_parameter`), CloudWatch 는 `vpn.node.cloudwatch_enabled`, WireGuard 허용 대역은 [vpn-node/node_config.hcl](terraform/account/vpn-node/node_config.hcl). 클라이언트는 Parameter Store (아래 WireGuard).

## 멀티 리전

- VPN 리전은 [env.hcl](terraform/account/env.hcl) 의 `vpn.regions` 표. 리전이 있으면 네트워크 (vpn-network: VPC / 서브넷 / SG, 무료), `egress = { enabled = true }` 면 노드까지 (vpn-node). `enabled` 는 `true` 로 적었을 때만 켠다 (없거나 `false` 면 네트워크만). `egress` 에서 `instance_type` / `ami_ssm_parameter` 를 리전마다 바꿀 수 있다 (x86 타입이면 AMI 도 amd64). 기본 리전은 기본 VPC 에 보조 대역, 다른 리전은 VPN 전용 VPC 를 만든다.
- 리전 유닛은 `terragrunt.stack.hcl` 이 com.hcl `aws_regions` 의 모든 리전에 만든다 (`vpn-network/.terragrunt-stack/<리전>/`, `vpn-node/...`, `cloudflare/vpn-node-dns/...`). 폴더를 손으로 만들지 않는다. 표에 없는 리전 유닛도 매번 돌지만 만들 것이 없다 (for_each 에 빈 map). 그래서 vpn.regions 에서 빼면 다음 apply 가 그 리전 리소스를 지운다.
- Terraform 은 리전마다 다른 provider 를 `for_each` 로 줄 수 없어서 리전을 유닛으로 나눴다. 코드는 [units/aws/vpn-network/](terraform/units/aws/vpn-network), [units/aws/vpn-node/](terraform/units/aws/vpn-node) 이고, 리전 유닛은 스택이 그걸 리전 이름 폴더로 복사한 것이다.
- 참조 방향은 env.hcl → com.hcl 한쪽뿐이다. com.hcl 은 공통 상수(`aws_regions`: 숏코드, 대역 번호)와 remote state 만 두고, 환경 값이 필요한 설정은 env.hcl 이 한다.
- terragrunt 1.x 는 유닛 코드를 `<유닛>/.terragrunt-cache/<해시>/<해시>/` 로 복사해 거기서 돈다. 그래서 `.tf` 의 모듈 경로는 원본이 아니라 이 실행 위치 기준이다: 일반 유닛 `../../../../../modules` (원본 기준 `../../` + 3), 리전 유닛 `../../../../../../../modules` (`.terragrunt-stack/<리전>/` 만큼 더 깊다, cloudflare 는 한 단계 더). 리전 유닛의 `source` 는 units/ 원본 폴더다. `TG_DOWNLOAD_DIR` 로 캐시 위치를 바꾸면 경로가 깨진다.
- 리전 유닛의 `provider.tf` 는 [units/aws/region.hcl](terraform/units/aws/region.hcl) 이 만든다 (두 리전 유닛이 include): provider 하나, 리전 = 유닛 폴더 이름, STS 는 메인 리전 (아직 안 켠 opt-in 리전도 인증된다). alias 는 없다 (한 번 실행이 리전 하나). 파일은 실행할 때 `.terragrunt-cache` 안에 생겨 저장소엔 없다.
- 리전 공통 값은 `vpn-node/node_config.hcl`. AZ 는 정하지 않는다: vpn-network 가 노드 타입을 파는 AZ 전부에 서브넷을 만든다 (`aws_ec2_instance_type_offerings`). 그래서 노드 타입을 바꾸면 서브넷도 바뀔 수 있다.
- 기본 VPC 는 기본 리전 하나라 `vpc` 유닛은 리전 유닛이 아니다.
- 리전을 추가하면 다음 apply 에서 그 리전에 네트워크가, `egress.enabled = true` 면 노드까지 만들어진다.
- 노드만 끄기: `egress.enabled` 를 지우거나 `false` 로 하고 apply → 노드만 지워지고 네트워크는 남는다. 리전 삭제: `vpn.regions` 에서 리전을 지우고 apply → 네트워크까지 지워진다. plan 에서 destroy 대상을 확인한다.
- 야간 destroy 는 vpn-node 리전 유닛의 리소스를 지운다. vpn-network 는 `DESTROY_ALL` 일 때만.
- env.hcl `vpn.node.skip` (`VPN_NODE_SKIP=true`, 로컬 `.env` 에서만. CI 에는 없고 없으면 false): vpn-node 와 vpn-node-dns 리전 유닛 (같은 환경 변수) 가 노드 / DNS 리전 유닛을 plan / apply / refresh / import 에서 건너뛴다 (`exclude`). 노드 없이 ssm-parameter / vpc / budget 만 올려 기기 등록을 확인할 때 쓴다. 건너뛸 뿐이라 이미 있는 노드는 지우지 않는다 (켜 둔 채 잊어도 노드가 사라지지 않는다). destroy / validate / init / output 은 평소대로 돈다. `CONFIG/NODES` 는 ssm-parameter 라 그대로 기록된다.
- 리전 유닛이 35개라 `run --all` 이 리전마다 init / plan 을 한다 (빈 리전은 빠르게 끝난다).
- opt-in 리전(하이데라바드, 홍콩 등)도 com.hcl 표에 있다. vpn.regions 에 넣으면 `account-region` 유닛이 계정에서 켜고 (AWS 에 opt-in 여부를 물어 opt-in 리전만, 몇 분 걸림) 네트워크 / 노드가 그 뒤에 만들어진다. 빼거나 destroy 해도 리전은 끄지 않는다 (provider 의 삭제가 아무것도 안 한다). 끄려면 콘솔 / `aws account disable-region`.

## 도메인 (Cloudflare)

- 노드마다 A 레코드: `<리전숏코드>-<번호 3자리>.<VPN_NODE_DOMAIN>` (예: `VPN_NODE_DOMAIN=hvpn.example.com` → `aps1-001.hvpn.example.com`). `VPN_NODE_DOMAIN` 은 zone 이거나 그 하위이고, zone 은 마지막 두 라벨 (`hvpn.example.com` → `example.com`). `example.co.kr` 처럼 두 라벨이 아닌 zone 은 `CLOUDFLARE_ZONE` 으로 직접 준다. 클라이언트 `Endpoint` 로 쓰면 재배포로 IP 가 바뀌어도 설정이 그대로다.
- 리전숏코드는 com.hcl `aws_regions`, `ttl`(60) 은 [vpn-node-dns/conf.hcl](terraform/account/cloudflare/vpn-node-dns/conf.hcl). 노드 번호는 [vpn-node/node_config.hcl](terraform/account/vpn-node/node_config.hcl) `node_number` 를 vpn-node output `endpoints` 로 받는다.
- 번호는 노드 key 마다 고정한다 (배포 순서로 매기면 노드를 지웠을 때 다른 노드 주소가 바뀐다). 숫자로 받아 `format("%03d")` 로 3자리 (`1`, `01`, `"001"` → `001`). 1 ~ 999 정수 (vpn-node variable.tf), 이름 중복은 dns-record 모듈이 plan 에서 에러.
- `proxied = false` (DNS 전용). Cloudflare 프록시는 UDP(WireGuard) 를 통과시키지 않는다.
- 순서: apply 는 vpn-node 뒤에 레코드 생성 / 갱신.
- destroy (야간, `DESTROY_ALL` 포함) 에서 늘 빠진다: 레코드가 없으면 기기가 NXDOMAIN 을 SOA minimum (무료 존 1800초, 바꿀 수 없음) 만큼 캐시해 노드를 올려도 붙지 않는다. 노드가 없는 동안은 예전 EIP 를 가리킨다. 그 리전 노드를 끄고 (egress) apply 하면 레코드는 지워진다.
- 같은 이름의 레코드가 있으면 (state 유실, 손으로 만든 것) [main.tf](terraform/units/cloudflare/vpn-node-dns/main.tf) 의 import 블록이 가져와 값을 맞춘다. 같은 이름의 다른 타입 (CNAME 등) 은 못 가져와 apply 가 실패한다.
- `VPN_NODE_DOMAIN` 이 비어 있으면 `exclude` 로 유닛 전체를 건너뛴다 (validate / init 은 돈다). 사용 여부 변수는 따로 없다. 비울 때는 먼저 노드를 끄고 (egress) apply 해 레코드를 지운다.
- 리전 유닛 하나가 같은 리전 vpn-node 유닛의 노드 레코드를 관리한다 (노드가 없는 리전은 레코드 없음). 단일 모듈 [dns-record](terraform/modules/cloudflare/dns-record) 만 쓴다. 호스트 이름 / zone 이름은 [node.hcl](terraform/account/cloudflare/vpn-node-dns/node.hcl) (dependency 는 locals 에서 못 써서 레코드는 inputs 에서 만든다).
- 오프라인 명령(validate / init / providers / render)은 `skip_outputs` 로 aws state 를 읽지 않고 mock 을 쓴다. mock 은 빈 노드라 vpn-node 를 처음 apply 하기 전의 plan 에는 레코드가 안 보인다 (aws env.hcl 을 읽지 않아 리전이 켜졌는지 모른다).
- zone 은 Cloudflare 에서 사람이 만든다 (이름으로 조회만). WireGuard 클라이언트는 터널을 켤 때만 DNS 를 조회하므로 재배포 후 터널을 껐다 켠다.

## 로컬 실행

처음 한 번 `git config core.hooksPath .githooks` 를 실행하면 커밋 전에 포맷 검사가 돈다 (`.githooks/pre-commit`, `.tf`/`.hcl` 이 staged 일 때만). 고칠 때는 루트에서 `make tf-fmt WORKING_DIR=terraform` (계정 폴더에서 `make tf-fmt` 은 그 폴더만, modules/ 는 빠진다). CI 도 `make tf-validate WORKING_DIR=terraform` 에서 같은 검사를 한다.

`make tf-scan` (`scripts/tf-scan.sh`, 인자가 없으면 지금 폴더) 은 trivy 와 jq 가 필요하다 (`brew install trivy jq`, 버전은 `.trivy-version`).

루트 [Makefile](Makefile) 은 경로 변수 `WORKING_DIR` 하나로 돈다 (그 아래 유닛 전체, 구조는 모른다). `WORKING_DIR` 이 없으면 멈춘다 (기본값 없음). 보통은 계정 폴더에서 돌린다: 계정 폴더의 [Makefile](terraform/account/Makefile) 은 받은 명령을 `WORKING_DIR=<이 폴더>` 와 같이 루트로 넘기기만 한다. account 폴더를 복사해 계정을 늘려도 Makefile 은 그대로다. 모든 terraform 명령이 `WORKING_DIR` 아래만 본다 (계정끼리는 별개). 모듈은 계정 밖이라 루트에서 `WORKING_DIR=terraform/modules` (또는 `terraform` 전체). `cli-test` 만 경로와 상관없다.

`.env` 는 계정 폴더에 만든다 (`AWS_ACCOUNT_ID`, `AWS_PROFILE` 등). 계정 폴더에 들어가면 [.envrc](terraform/account/.envrc) (direnv) 가 불러온다 (처음 한 번 `direnv allow`). make 는 `.env` 를 읽지 않는다. CI 는 러너가 GitHub Variables / Secrets 를 넣는다.

```bash
cd terraform/account
cp .env.example .env
```

순서: `make tf-fmt` → `make tf-validate` → `make tf-test` → `make tf-scan` → `make tf-bootstrap` (처음 한 번) → `make tf-plan` → `make tf-apply` → `make tf-destroy`

| 명령 | 내용 |
|---|---|
| `make tf-fmt` | 포맷 수정 (`WORKING_DIR` 아래만) |
| `make tf-validate` | 포맷 검사 + validate (`WORKING_DIR` 아래, 인프라 접속 없음). CI 는 `WORKING_DIR=terraform` (모든 계정 + modules/) |
| `make tf-test` | 모듈 테스트 (`terraform test` + mock provider, 인프라 접속 없음). `WORKING_DIR` 아래 `tests/*.tftest.hcl` 을 찾아 돈다 (모듈은 `WORKING_DIR=terraform/modules`) |
| `make cli-test` | `apps/hvpn-admin-cli/` pytest (uv 필요, `WORKING_DIR` 없음) |
| `make tf-scan` | 보안 스캔 (trivy, 인프라 접속 없음, CI 와 같음). 생성된 코드를 유닛 입력값과 함께 스캔한다. 의도한 예외는 [.trivyignore.yaml](.trivyignore.yaml) 에 이유와 함께 |
| `make tf-bootstrap` | state 버킷 생성 (처음 한 번, 있으면 설정만 맞춘다). 없으면 plan / apply 의 init 이 실패한다 |
| `make tf-init` | backend 붙여 init (`-reconfigure`). plan / apply / destroy / output 이 먼저 돈다. tf-validate / tf-scan 이 같은 캐시를 backend 없이 init 해 두기 때문 |
| `make tf-plan` | 변경 확인 |
| `make tf-apply` | 배포 |
| `make tf-destroy` | 삭제 |
| `make tf-destroy-node` | 노드 (vpn-node 전 리전) 만 삭제. 네트워크 (vpn-network) 는 남는다. 다시 켤 때는 `make tf-apply`. 확인 없이: `TG_NON_INTERACTIVE=true` (CI 는 워크플로가 이미 설정) |
| `make tf-destroy-all` | 평소 남기는 budget, iam, vpn-network 까지 삭제 (`DESTROY_ALL=true`). ssm-parameter 는 빠진다 |
| `make tf-clean` | `WORKING_DIR` 아래 로컬 작업 폴더(`.terragrunt-cache`, `.terraform`) 삭제. 캐시가 꼬였을 때. state(S3)는 그대로, 다음 명령이 provider 까지 다시 받는다 |
| `make tf-output` | 노드가 있는 리전마다 `nodes` (EIP, port, endpoint, DNS, 터널 주소 ...) + `VPN_NODE_DOMAIN` 이 있으면 DNS 레코드 (hostname). 리전 유닛마다 state 를 읽어 조금 걸린다 |

기본은 계정 폴더 전체. 일부만 (계정 폴더 기준 경로): `make tf-plan WORKING_DIR=vpn-node` (모든 리전), `make tf-plan WORKING_DIR=vpn-node/.terragrunt-stack/ap-south-1` (스택을 한 번 만든 뒤), `make tf-plan WORKING_DIR=cloudflare`. 루트에서는 `make tf-plan WORKING_DIR=terraform/account/vpn-node`. `tf-output` 은 계정 폴더여야 한다 (vpn-node / cloudflare 경로를 안다).

state 버킷은 `make tf-bootstrap` 으로 처음 한 번 만든다. CI 는 plan / apply 에 `--backend-bootstrap` 을 붙여 없으면 만든다.

## WireGuard

- 서버 설정은 [env.hcl](terraform/account/env.hcl): 포트 / DNS 는 `vpn.wireguard`, 터널 대역은 `vpn.pool.tunnel` 의 `number` 번째 `/24` (위 대역 계획). SG 포트도 같은 값을 쓴다.
- 파라미터 경로는 역할로 나눈다: 메인 리전에서 모든 리전 것을 관리하는 값은 `/<PREFIX>-<ENV>/CP/` (control plane), 노드 리전에만 두는 값이 생기면 `/<PREFIX>-<ENV>/DP/` (data plane). 메인 리전과 노드 리전이 같아도 섞이지 않는다. `CP/USERS` (사용자 / 기기) 는 WireGuard 를 모르고, `CP/WIREGUARD` 가 user id / device id 로 가리킨다.
- 키는 메인 리전(`AWS_MAIN_REGION`) 의 SSM Parameter Store 에 둔다. Terraform 은 키를 다루지 않는다 (state / userdata 에 키가 없다).

  | 경로 | 타입 | 내용 |
  |---|---|---|
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/SERVER/PRIVATE-KEY` | SecureString (`aws/ssm`) | 서버 개인키 (모든 리전 공용). `ssm-parameter` 처음 apply 때 Terraform 이 만든다 (ephemeral `random_password` → `base64sha256` → `value_wo`, plan / state 에 값 없음) |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/SERVER/PUBLIC-KEY` | String | 서버 공개키. Terraform 이 `UNSET` 으로 만들고, apply 뒤 훅 [scripts/server-public-key.sh](scripts/server-public-key.sh) 가 개인키에서 계산해 채운다 (Terraform 엔 X25519 함수가 없다. openssl + aws CLI 필요) |
  | `/<PREFIX>-<ENV>/CP/SEQ/USERS`, `SEQ/DEVICES` | String | 번호 발급기. 덮어쓸 때마다 SSM 이 올리는 파라미터 버전이 다음 번호 (원자적, 지운 번호를 다시 쓰지 않는다). 지우지 않는다 |
  | `/<PREFIX>-<ENV>/CP/USERS/<user id>` | String | `{"username":"..."}`. 나중에 표시 이름 등을 여기에 |
  | `/<PREFIX>-<ENV>/CP/USERS/BY-USERNAME/<username>` | String | `<user id>`. username 은 여기서만 경로에 들어간다 (중복 방지) |
  | `/<PREFIX>-<ENV>/CP/USERS/<user id>/DEVICES/<device id>` | String | `{"name":"device-<device id>"}`. 기기 이름은 형식만 (사람이 붙인 이름은 모호하다) |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/HOSTS/<리전>/<host>` | String | `<user id>/<device id>`. host 번호 예약 (노드는 읽지 않는다) |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/CLIENTS/<user id>/<device id>/PRIVATE-KEY` | SecureString (`aws/ssm`) | 기기 개인키. `peer add` 가 만들고 `peer config` 가 읽는다 (노드는 못 읽는다). 사용자별 경로라 나중에 사용자 권한을 자기 경로로 좁힐 수 있다 |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/PEERS/<리전>/<user id>/<device id>` | String | `{"public_key":"...","host":10}`. 노드가 읽는다 |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/CONFIG/REGIONS` | StringList | 노드를 켠 VPN 리전 (env.hcl `vpn.regions` 의 `egress.enabled`, 없으면 `NONE`). `ssm-parameter` 가 apply 때 맞춘다. hvpn-admin 이 읽는다 |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/CONFIG/DEFAULT-REGION` | String | 리전을 비웠을 때. env.hcl `aws_main_region`, 그 리전에 노드가 없으면 REGIONS 중 첫 번째 |
  | `/<PREFIX>-<ENV>/CP/WIREGUARD/CONFIG/NODES/<리전>` | String | `{"endpoint","port","tunnel_cidr","dns","allowed_ips"}`. 노드를 켠 리전마다 ([ssm_vpn_node.hcl](terraform/account/ssm-parameter/ssm_vpn_node.hcl)). 모두 규칙으로 정해져 노드 없이 미리 쓴다. endpoint 는 `<숏코드>-<번호>.<VPN_NODE_DOMAIN>` (vpn-node-dns 와 같은 규칙), 도메인이 없으면 빈 값 (CLI 가 EIP 를 조회). `VPN_NODE_DOMAIN` 을 바꾸면 ssm-parameter 도 apply 한다 |

- 노드 role 의 인라인 정책 `WIREGUARD-KEYS` ([node_ec2_egress.hcl](terraform/account/vpn-node/node_ec2_egress.hcl)): `SERVER/PRIVATE-KEY` GetParameter, `PEERS/<자기 리전>` GetParametersByPath (다른 리전 피어, `CLIENTS` 는 못 읽는다).
- 클라이언트 주소 = 리전 터널 대역 + `host` (리전마다 대역이 달라도 기기별 번호는 같다).
- `ssm-parameter` 유닛은 파라미터만 만든다: 용도마다 `ssm_<용도>.hcl` 에 key(논리 이름) → 파라미터로 선언한다. 각 파일은 `locals.parameter` 에 두고, terragrunt.hcl 이 폴더의 `ssm_*.hcl` 을 모두 모아 합친 map 을 `ssm-parameter` 모듈에 넘긴다. 용도를 늘리면 파일만 추가한다 (terragrunt.hcl 수정 없음). key 가 파일 사이에 겹치면 뒤 파일이 덮어쓰니 key 는 겹치지 않게. output `parameters["<key>"]` 로 조회. 리소스 종류별 유닛이라 SSM 파라미터는 여기에 모은다 (유닛 컴포지트는 vpn-node 뿐).
  - 서버 키 두 개는 `retain = true`: 값 수정은 추적하지 않고 (`ignore_changes`), 개인키는 write-only(`value_wo`) 라 state 에 값이 없다.
  - `CONFIG/*` 는 retain 이 아니라 env.hcl 을 바꾸고 apply 하면 따라 바뀐다.
- `ssm-parameter` 는 destroy 에서 제외 (`exclude { actions = ["destroy"] }`), 서버 키는 `prevent_destroy` 도. CI destroy / 야간 destroy 후에도 서버 키가 남아 클라이언트 설정이 그대로고, 노드가 없을 때도 `CONFIG` 가 있어 기기를 등록할 수 있다. `tf-destroy-all` 에서도 빠진다. 완전히 지우려면 [scripts/delete-ssm-parameters.sh](scripts/delete-ssm-parameters.sh) (아래).
- 피어는 terraform 이 관리하지 않는다. `hvpn-admin` ([apps/hvpn-admin-cli](apps/hvpn-admin-cli)) 이 SSM 에 바로 쓰고 지운다 (destroy 와 무관하게 남는다).
  - 식별: 사용자는 `username` (고유 문자열) 으로 받아 user id (번호) 로 바꾼다. 경로에는 번호만 (username 을 바꾸거나 다른 문자를 받게 되어도 경로는 그대로). 기기는 device id 로만 부른다 (전체에서 하나).
  - 만드는 순서: (새 사용자면) `USERS/<id>` → `BY-USERNAME` → `DEVICES/<id>` → `HOSTS` 예약 → `CLIENTS` 키 → `PEERS`. 지우는 순서는 그 반대 (`PEERS` 를 먼저 지워 노드가 먼저 끊는다). 중간에 실패하면 그 실행이 만든 것을 역순으로 지운다. 번호와 색인은 덮어쓰기 없이 만들어, 같은 username 을 동시에 만들면 늦은 쪽이 먼저 만든 사용자에 붙는다.
  - 사용자는 마지막 기기를 지워도 남는다 (다시 추가하면 같은 user id). 사용자까지 지우려면 `peer remove --username` (기기 없이).
  - 검사: username 문자 (`A-Za-z0-9_.-`), host 2~254, 리전이 `CONFIG/REGIONS` 에 있는지.
  - `peer add`: `--username` / `--region` 중 빠진 것만 묻는다. 설정 파일(`.conf`, QR `.png` + 터미널, `--zip`)을 실행한 폴더의 `temp/peers/<name_prefix>/` (`--out`, `HVPN_PEERS_DIR`, `temp/` 는 git 제외) 에 600 으로 쓴다. 파일 이름 `<username>-device-<device id>`. 개인키는 이 파일과 `CLIENTS/` 에 둔다 (`PEERS` / 로그에 없음). 노드 정보 / 서버 공개키(`UNSET` 이면 훅이 안 돈 것) 문제는 파라미터를 만들기 전에 멈춘다. 저장소 안 폴더가 git 제외가 아니면 번호를 발급하기 전에 멈춘다 (번호는 다시 쓰지 않으니 버리지 않게). 같은 이름 파일이 이미 있으면 (이름에 device id 가 있어 발급 뒤에야 안다) 기기는 남기고 파일만 건너뛴다: `peer config --device-id <id> --force`. 저장소 안 폴더는 git 제외일 때만.
  - `peer config --device-id`: 설정을 다시 만든다 (파일을 잃어버렸을 때, endpoint 가 바뀌었을 때). 개인키는 `CLIENTS/` 에서, `--from` 이면 예전 `.conf` / `.zip` 에서 (키 저장 전에 만든 기기). 개인키가 `PEERS` 공개키와 짝인지 확인한다. `--print` 는 파일 대신 화면에 출력한다. 기기 하나 = 리전 하나 (`CONFIG/REGIONS` 중, 비우면 `CONFIG/DEFAULT-REGION`). `--dry-run` 은 검사와 배정될 host 를 보여준다 (remove 는 지울 파라미터를 지우는 순서대로).
  - host 배정: 그 리전에서 비어 있는 가장 작은 번호. `HOSTS/<리전>/<host>` 를 덮어쓰기 없이 만들어 예약한다 (동시에 추가해도 먼저 만든 쪽만 번호를 갖는다, 실패하면 다음 번호). 지운 번호는 다시 쓴다.
  - `peer rotate` (`--device-id` / `--username`·`--user-id` / `--all` 중 하나): 키 유출 대비. 새 키 쌍으로 `CLIENTS` 키 → `PEERS` 공개키 순서로 덮어쓴다 (PEERS 에서 실패하면 예전 키를 돌려놓는다). device id / host 는 그대로, 설정 파일은 같은 이름으로 덮어쓴다. 확인 한 번 (`-y`, `--non-interactive` 면 생략).
  - `peer reset users`: 모든 사용자 / 기기 / 피어 / 키 / 예약을 `remove` 와 같은 순서로 지운다 (경로로 모아서 짝 없는 것도). 서버 키 / `CONFIG` / `SEQ` 는 남긴다.
  - 추가 / 삭제가 중간에 끊기면 짝이 안 맞는 파라미터(피어 없는 키 / 예약 / 기기, 짝 없는 username 색인 / 사용자)가 남는다: `peer list` 가 알리고 `peer gc` 가 지우는 순서대로 지운다. 기기 없는 사용자는 정상이라 남긴다.
  - 반영: 추가 / 삭제 뒤 Run Command 로 그 리전 노드(`<PREFIX>-<ENV>-EC2-EGRESS-<숏코드>-001` Name 태그)에 `wg-sync` 를 바로 돌린다 (`--no-push` 로 끈다). 실패해도 5분 타이머가 반영한다.
  - 형식: 명령만 띄어쓰기 서브커맨드 (`peer add`), 값은 전부 `--옵션` (위치 인자 없음, `--username` / `--user-id` / `--device-id`).
  - 값은 scripts/ 와 같은 규칙: 옵션 > 환경 변수 (지금 폴더의 `.env` 도, 이미 있는 환경 변수가 이긴다) > 입력. `--non-interactive` 면 묻지 않고 기본값, 기본값 없는 필수 값(`--username`, `--device-id`)이 없으면 실패, 확인은 yes.
  - 대상 배포 = env.hcl `name_prefix` = `upper(PREFIX)-upper(ENV)` (`--prefix` / `--env`, 기본 `HVPN` / `PRD`). 파라미터 리전은 `--main-region` / `AWS_MAIN_REGION` (기본 ap-south-1). 계정에 무엇이 배포됐는지 찾지 않는다 (같은 계정의 다른 배포를 잘못 건드리지 않게). 없는 배포면 `CONFIG not found` 로 멈춘다. `hvpn-admin show` 로 확인.
  - 인증은 boto3 기본 순서 (`--profile` / `AWS_PROFILE`).
  - 배포 찾기: `/<name_prefix>/CP/WIREGUARD/CONFIG/REGIONS` 가 있는 name_prefix (terraform 이 배포 때 만든다). peer 명령은 시작할 때 그 `CONFIG` 를 확인해 없는 name_prefix 면 멈춘다.
  - 경로 / 노드 이름 규칙(`/<name_prefix>/CP/WIREGUARD`, `<name_prefix>-EC2-EGRESS-<숏코드>-<번호>`, EIP 이름, 숏코드 규칙)은 CLI 에도 있다 (숏코드는 테스트가 com.hcl 과 대조) ([settings.py](apps/hvpn-admin-cli/src/hvpn_admin/settings.py)). terraform 쪽을 바꾸면 같이 바꾼다.
- `vpc` 는 평소 destroy 에 포함된다 (이 Terraform 이 만드는 것만 붙고, Terragrunt 가 의존 순서대로 노드 다음에 지운다). `budget`, `iam` 의 `exclude` 는 `DESTROY_ALL=true` 일 때만 풀린다 (`make tf-destroy-all`). 지울 큐 미리 보기: `DESTROY_ALL=true terragrunt find --queue-construct-as destroy`.
- 전체 삭제는 Terraform 과 파라미터를 나눈다 (계정 폴더에서, state 버킷 / OIDC 역할은 남긴다):
  1. `make tf-destroy-all`: Terraform 리소스 (budget, iam 포함, 의존 순서: 노드 → vpc. DNS 레코드는 남는다).
  2. [scripts/delete-ssm-parameters.sh](scripts/delete-ssm-parameters.sh): `/<PREFIX>-<ENV>/` 아래 파라미터 전부 (서버 키, `CONFIG`, hvpn-admin 이 만든 것). 목록 → 확인 한 번 (`--non-interactive` 면 생략). Terraform 은 건드리지 않는다: ssm-parameter state 에 기록이 남고, 다음 apply 가 없어진 것을 다시 만든다 (서버 키는 새로 생성). 서버 키의 `prevent_destroy` 는 변수로 끌 수 없어 ssm-parameter 는 Terraform destroy 에 넣지 않는다.
- 노드의 `wg-sync.timer` 가 부팅 때와 5분마다 돈다 (`/usr/local/sbin/wg-sync`, `journalctl -u wg-sync`).
  - 서버 키: 평소에는 파라미터 버전만 본다 (복호화 / KMS 요청 없음). 버전이 바뀌면 다시 읽어 `wg syncconf` 로 반영 → 키 교체가 5분 안에 모든 노드에 반영된다. 노드는 키를 만들거나 쓰지 않는다 (IAM 도 읽기만). 키 형식이 아니면 실패한다.
  - 피어: `PEERS/<자기 리전>/` 아래 전부를 `[Peer]` 로 반영 (주석 `# <user id>/<device id>`) (연결 유지, 재배포 불필요). 값이 잘못되었거나 `host` 가 범위 밖 / 중복이면 그 항목은 건너뛴다 (중복은 겹친 항목 모두).
- userdata([userdata.sh.tftpl](terraform/account/vpn-node/templates/userdata.sh.tftpl)) 는 Terraform 주입 값을 대문자 템플릿 변수로 받아 `/etc/default/wg-node` 에 쓰고, 이후에는 그 환경변수만 쓴다. 키는 로그에 남지 않는다.
- 노드에 놓을 스크립트 / systemd 유닛은 [templates/](terraform/account/vpn-node/templates) 에 그대로의 파일로 두고 (`wg-sync.sh` → `/usr/local/sbin/wg-sync`, `wg-peers.py`, `wg0.interface` → `/usr/local/lib/wg-node/`, `wg-sync.service` / `.timer`), Terraform 이 `file()` 로 userdata 에 끼운다. 템플릿이 아니라 `$` 이스케이프가 필요 없다. `wg0.interface` 는 실제 설정 모양 그대로 두고, 노드에서만 아는 값(개인키, NIC)이 있어 wg-sync 가 `envsubst` 로 `${...}` 를 채운다 (변수 목록을 정해 `%i` 는 그대로). 이 파일을 고쳐도 userdata 가 바뀌어 인스턴스를 다시 만든다. userdata 한도는 16KB (지금 약 7.2KB), 넘으면 S3 에서 받아오는 방식으로 바꾼다.
- 비용: 표준 파라미터 / 표준 처리량 API / `aws/ssm` 키는 무료. 복호화는 키 버전이 바뀔 때만 한다.
- 서버 키 교체: 계정 폴더에서 새 개인키를 넣고 공개키 스크립트를 돌린다 (인자가 없으면 그 폴더 `.env` 의 PREFIX / ENV / AWS_MAIN_REGION). 노드는 5분 안에 반영하고, 모든 클라이언트의 피어 공개키를 고쳐야 한다 (`peer config --force`):
  ```bash
  cd terraform/account
  aws ssm put-parameter --name /HVPN-PRD/CP/WIREGUARD/SERVER/PRIVATE-KEY --type SecureString --value "$(wg genkey)" --overwrite
  ../../scripts/server-public-key.sh
  ```
- userdata 가 바뀌면 인스턴스를 다시 만든다 (`user_data_replace_on_change`). 서버 키는 Parameter Store 에서 다시 읽으므로 클라이언트 설정은 그대로다. 로그는 `/var/log/user-data.log`.
- EIP 는 EC2 와 별개 리소스라 인스턴스를 다시 만들어도 Endpoint 는 바뀌지 않는다.
- 클라이언트 DNS 는 env.hcl `client_dns` (기본 `1.1.1.1`). 공인 주소라 클라이언트 LAN 과 겹치지 않고, 터널로 가서 노드 IP 로 나가므로 리전 기준 응답이 온다. `null` 이면 노드 VPC 의 AWS DNS (VPC 대역 .2) 인데, 클라이언트 LAN 이 그 대역이면 질의가 LAN 으로 빠져 실패한다. `client_allowed_ips` 를 일부 대역만으로 줄이면 DNS 주소도 포함해야 한다.
- CloudWatch: [env.hcl](terraform/account/env.hcl) `vpn.node.cloudwatch_enabled` 하나로 지표 + 로그를 같이 켠다. 기본 끔 (개인용이라 비용 0 이 기본, 개발 중 필요할 때만 켠다).
  - 끄면 agent 설치, `CloudWatchAgentServerPolicy`, 로그 그룹이 모두 없다. 로그는 SSM 세션으로 노드의 `/var/log/user-data.log`, `/var/log/wg-sync.log` 를 본다 (destroy 하면 같이 사라진다). CPU / 네트워크는 무료 기본 EC2 지표로 본다.
  - 켜면 userdata 가 agent 를 설치하고 [templates/cloudwatch-agent.json](terraform/account/vpn-node/templates/cloudwatch-agent.json) 을 그대로 쓴다: 지표 `mem_used_percent`, `disk_used_percent` (`/`, `CWAgent`, 사용자 지정 지표 과금), 로그 스트림 `<인스턴스ID>/user-data`, `<인스턴스ID>/wg-sync`.
  - 로그 그룹 `/<PREFIX>-<ENV>/EGRESS` ([node_cloudwatch_egress.hcl](terraform/account/vpn-node/node_cloudwatch_egress.hcl), 리전마다 하나, 노드와 같이 생기고 지워진다) 는 Terraform 이 먼저 만들고 (보관 일수 `cloudwatch_logs_retention_days`) [node_ec2_egress.hcl](terraform/account/vpn-node/node_ec2_egress.hcl) 이 그 이름을 agent 설정에 채운다. agent 가 직접 만들게 두면 보관 기한 없는 그룹이 destroy 후에도 남는다.
- 인스턴스 접속은 SSM Session Manager 만 (instance profile 에 SSM 권한). SSH 포트와 키페어는 없다.

## 주의

- 저장소가 public 이면 Actions 로그와 `plan.log` 를 누구나 볼 수 있다. VPN 키는 서버 안에서만 만들어져 로그에 나오지 않지만, 계정 ID 와 리소스 구성은 보인다.
- 기본 리전 / 이름은 Repository Variables (`AWS_MAIN_REGION`, `PREFIX`, `ENV`) 로, VPN 리전은 env.hcl `vpn.regions` (노드는 `egress.enabled`) 로 바꾼다. `PREFIX` / `ENV` 를 바꾸면 README 6단계의 파라미터 경로(`/HVPN-PRD/CP/WIREGUARD/...`)와 EIP 이름(`HVPN-PRD-EIP-EGRESS-APS1-001`)도 바뀐다.
- 모든 리소스에 `ManagedByTerraform = "True"` 태그: provider `default_tags`. 예외 처리: EC2 `volume_tags` 는 `aws_default_tags` 를 직접 합치고, state 버킷(terragrunt 생성)은 `s3_bucket_tags`.

## CI (GitHub Actions)

[.github/workflows/terraform.yml](.github/workflows/terraform.yml)

| Job | 언제 | 인프라 접속 | 내용 |
|---|---|---|---|
| validate | 모든 브랜치 push | 안 함 | `make tf-validate WORKING_DIR=terraform` (포맷 검사 + init -backend=false + validate) + `make tf-test WORKING_DIR=terraform` + `make cli-test` + `make -C terraform/account tf-scan` (trivy) |
| plan | main push | 함 (OIDC) | `run --all --backend-bootstrap plan` → `plan.log` 아티팩트 + Job Summary |
| apply | plan 성공 후 | 함 (OIDC) | Environment `production` 승인자가 승인해야 실행 |
| destroy | apply 성공 후 | 함 (OIDC) | Environment `destroy` 승인자가 승인하면 삭제 (기본 VPC, 서버 키 제외). 승인 안 하면 대기 (30일 후 만료) |

[.github/workflows/destroy-nightly.yml](.github/workflows/destroy-nightly.yml): 매일 19:00 UTC(04:00 KST) 승인 없이 삭제 (기본 VPC, 서버 키 제외). 수동 실행 가능. `main` 토큰으로 역할을 쓴다.

- destroy job 은 concurrency 그룹에 넣지 않는다 (승인 대기가 다음 plan / apply 를 막지 않게). 동시 실행은 state 잠금이 막는다.
- 배포된 것이 없을 때 destroy 가 실패하지 않도록 dependency `mock_outputs_allowed_terraform_commands` 에 `destroy` 포함.
- `destroy` Environment 가 없으면 GitHub 가 보호 규칙 없이 자동 생성해 승인 없이 실행된다. 반드시 먼저 만든다.

- plan 은 동시 실행 제한 없음 (`-lock=false`). apply 는 `concurrency: terraform-deploy` (취소 없음) 로 한 번에 하나씩 순서대로 실행한다.
- `--backend-bootstrap`: state 버킷이 없으면 첫 실행 때 만든다.
- plan 파일(`-out`)은 apply 에 재사용하지 않는다. 의존 유닛이 아직 없으면 plan 에 mock 값이 들어가 그대로 apply 할 수 없기 때문 (state 를 유닛별로 나눈 구조의 한계). plan 은 열람용으로 `plan.log` 아티팩트(7일 보관)와 Job Summary 에 남기고, apply 는 `run --all apply` 가 의존 순서대로 실제 값으로 다시 계산한다.
- mock(`mock_outputs`)은 `validate` / `plan` / `init` / `destroy` 에만 허용한다. 유닛 하나만 plan 해도 의존 유닛이 없으면 mock 으로 돌고, `apply` 에는 쓰이지 않는다.
- 모든 job 은 `terraform/` 전체(aws + cloudflare)를 실행한다. cloudflare 유닛은 `VPN_NODE_DOMAIN` Variable 이 있을 때만 돌고, 토큰은 Secret `CLOUDFLARE_API_TOKEN` (plan / apply / destroy / destroy-nightly 에만 넘긴다).

### OIDC

scripts/ 의 스크립트는 값을 인자 > 환경 변수 (실행한 폴더의 `.env` 포함, 이미 있는 환경 변수가 이긴다) > 입력 순으로 정한다 ([scripts/lib.sh](scripts/lib.sh)). `--non-interactive` 면 묻지 않고, 기본값 없는 필수 값이 없으면 실패하며, 확인 질문은 yes 로 본다 (ssm-parameter 훅이 이렇게 부른다).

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

provider 버전을 바꾸면 lock 파일을 다시 만든다. 클라우드마다 유닛 하나에서 만들어 같은 클라우드 유닛(리전 유닛 포함)에 복사하고, 모듈(tf-test 용) lock 도 갱신한다. 접속하지 않으므로 `AWS_ACCOUNT_ID` 가 없으면 더미 값을 쓴다.

```bash
make tf-lock WORKING_DIR=terraform/account
```
