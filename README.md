# vpn-infra

Terragrunt + Terraform으로 AWS에 WireGuard VPN 서버(EC2)를 올린다.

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
    ├── env.hcl                  # 환경 값 (.env 에서 읽음) + versions/provider 생성
    ├── vpc/     vpc_vpn.hcl
    ├── subnet/  subnet_vpn.hcl         → vpc
    ├── igw/     igw_vpn.hcl            → vpc
    ├── rtb/     rtb_vpn.hcl            → vpc, subnet, igw
    ├── sg/      sg_wireguard.hcl       → vpc
    ├── iam/     iam_wireguard.hcl      (role + instance profile)
    ├── eip/     eip_wireguard.hcl
    └── ec2/     ec2_wireguard.hcl      → subnet, sg, iam, eip (rtb 이후 실행)
        └── templates/wireguard.sh.tftpl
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

## 배포

```bash
cp .env.example .env     # AWS_ACCOUNT_ID 등 채우기
export AWS_PROFILE=...   # 대상 계정 자격 증명
make plan
make apply
make output              # ec2 output (instance id 등). EIP 는 terragrunt output --working-dir terraform/aws/eip
```

state 버킷(`<RESOURCE_PREFIX>-tfstate-<AWS_ACCOUNT_ID>-<리전코드>`)이 없으면 첫 실행 때 terragrunt가 생성 여부를 묻는다.

## 클라이언트 설정 받기

userdata가 서버 설치를 마치면 `/etc/wireguard/clients/client1.conf` 가 만들어진다 (부팅 후 1~2분).

```bash
aws ssm start-session --target <instance_id>
sudo cat /etc/wireguard/clients/client1.conf     # 복사해서 WireGuard 앱에 import
sudo qrencode -t ansiutf8 < /etc/wireguard/clients/client1.conf   # 모바일용 QR
```

설치 로그: `/var/log/user-data.log`. 설치 도구: `ping`, `nc`, `dig`, `wg`.

## 주의

- WireGuard 설정(포트, 터널 대역, 클라이언트 수)은 `aws/ec2/ec2_wireguard.hcl` 의 `wireguard_conf`. SG 포트도 여기서 읽는다.
- userdata가 바뀌면 인스턴스를 다시 만든다 (`user_data_replace_on_change`). 서버/클라이언트 키도 새로 생성되므로 클라이언트 설정을 다시 받아야 한다.
- EIP는 별도 유닛이라 인스턴스를 다시 만들어도 Endpoint는 바뀌지 않는다.

## CI (GitHub Actions)

[.github/workflows/terraform.yml](.github/workflows/terraform.yml)

| Job | 언제 | 인프라 접속 | 내용 |
|---|---|---|---|
| validate | 모든 브랜치 push | 안 함 | `make fmt` + `make validate` (init -backend=false) |
| plan | main push | 함 (OIDC) | `run --all plan` → `plan.log` 아티팩트 + Job Summary |
| apply | plan 성공 후 | 함 (OIDC) | Environment `production` 승인자가 승인해야 실행 |

### 최초 설정 (CLI)

AWS(OIDC provider + 배포 역할)와 GitHub(Variables + Environment) 설정을 스크립트 하나로 한다. 로컬에서 관리자 자격 증명으로 한 번만 실행한다.

#### 1. CLI 설치 (macOS)

```bash
brew install awscli gh
brew install --cask session-manager-plugin   # (선택) EC2 접속용 SSM
```

#### 2. 로그인

```bash
# AWS: IAM Identity Center(SSO) 프로필 생성 후 로그인
aws configure sso --profile tf-vpn     # SSO start URL, 리전, 계정, 권한 세트(AdministratorAccess) 선택
aws sso login --profile tf-vpn
aws sts get-caller-identity --profile tf-vpn   # 대상 계정인지 확인

# GitHub
gh auth login
```

#### 3. 부트스트랩 스크립트 실행

```bash
AWS_PROFILE=tf-vpn ./scripts/bootstrap-github-oidc.sh
```

[scripts/bootstrap-github-oidc.sh](scripts/bootstrap-github-oidc.sh) 가 하는 일 (여러 번 실행해도 됨):

| 단계 | 대상 | 내용 |
|---|---|---|
| 1 | AWS | IAM OIDC provider `token.actions.githubusercontent.com` (audience `sts.amazonaws.com`) |
| 2 | AWS | 배포 역할 `github-actions-<repo>` 생성 / 신뢰 정책 갱신 |
| 3 | AWS | 권한 정책 연결 (기본 `AdministratorAccess`) |
| 4 | GitHub | Repository Variables `AWS_ROLE_ARN`, `AWS_ACCOUNT_ID` |
| 5 | GitHub | Environment `production` 생성, 승인자 = `gh` 로그인 사용자 |

신뢰 정책은 아래 두 경우에만 역할을 assume 하도록 제한한다 (다른 브랜치 / fork 는 불가):

```json
"StringEquals": { "token.actions.githubusercontent.com:aud": "sts.amazonaws.com" },
"StringLike": { "token.actions.githubusercontent.com:sub": [
  "repo:<owner>/<repo>:ref:refs/heads/main",          // plan
  "repo:<owner>/<repo>:environment:production"        // apply
]}
```

옵션 (환경변수):

| 변수 | 기본값 | 설명 |
|---|---|---|
| `GITHUB_REPO` | git remote origin | `owner/repo` |
| `ROLE_NAME` | `github-actions-<repo>` | 배포 역할 이름 |
| `POLICY_ARN` | `arn:aws:iam::aws:policy/AdministratorAccess` | 역할에 연결할 정책 |
| `GH_ENV_NAME` | `production` | apply 용 Environment |
| `SKIP_GH` | - | `1` 이면 GitHub 설정 생략 (출력된 값을 직접 등록) |

#### 4. (선택) 추가 Variables

비우면 `.env` 와 같은 기본값을 쓴다.

```bash
gh variable set AWS_REGION      --body ap-northeast-2
gh variable set ENVIRONMENT     --body prod
gh variable set RESOURCE_PREFIX --body hvpn
```

#### 5. 실행

```bash
gh workflow run terraform --ref main     # 또는 main 에 push
gh run watch                             # plan 후 apply 는 승인 대기 → Actions 화면에서 Approve
```

첫 plan 때 state 버킷이 없으면 `--backend-bootstrap` 으로 만든다.

### 캐시

[.github/actions/setup-tools](.github/actions/setup-tools/action.yml)

- terraform / terragrunt 바이너리: `.terraform-version`, `.terragrunt-version` 기준
- provider: `TG_PROVIDER_CACHE=1` (terragrunt provider cache) + `actions/cache`. 키는 `.terraform.lock.hcl` 해시

lock 파일은 CI(linux_amd64) 와 로컬(darwin) 해시를 모두 담아야 한다 (없으면 CI 에서 checksum 오류). provider 버전을 바꾸면:

```bash
cd terraform/aws/vpc
terragrunt init -backend=false
terragrunt providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=darwin_amd64
# 모든 유닛이 같은 provider 를 쓰므로 나머지 유닛에 복사
for u in ../*/; do cp .terraform.lock.hcl "$u"; done
```
