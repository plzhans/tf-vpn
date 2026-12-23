# tf-vpn

내 AWS 계정에 WireGuard VPN 서버를 Terraform 으로 만든다.

- **리전만 고르면 된다.** VPC, 네트워크, EC2, 고정 IP, WireGuard 설치까지 한 번에 만들고, 필요 없으면 VPN 을 지운다 (기본 VPC 는 다른 서비스용으로 남는다, 무료).
- **접속할 사용자와 기기를 미리 정해둔다.** WireGuard 는 키 쌍(개인키 / 공개키)으로 인증한다. 사용자나 기기별로 키 쌍을 미리 만들어 두고 공개키만 등록하면, 서버를 새로 만들어도 같은 키로 바로 접속한다. 개인키는 기기 설정 파일과, 다시 받을 수 있게 Parameter Store (암호화, VPN 서버는 못 읽음)에만 둔다. 저장소에는 올라가지 않는다.

GitHub Actions 로 배포한다. 브라우저(GitHub, AWS 콘솔)만 있으면 되고 PC 에 설치할 것은 없다. 내 PC 에서 직접 돌리려면 [번외: 로컬에서 직접 실행](#번외-로컬에서-직접-실행). 구현 설명은 [DEVELOP.md](DEVELOP.md), 배포하면 생기는 리소스는 [RESOURCES.md](RESOURCES.md).

## 사용 방법

### 1. Fork

1. 이 저장소 오른쪽 위 **Fork** → **Create fork**
2. fork 한 저장소의 **Actions** 탭 → **I understand my workflows, go ahead and enable them**

### 2. AWS 설정

터미널(또는 AWS CloudShell)에서 한다. 리전은 기본값인 인도 뭄바이(`ap-south-1`)다.

새 가입 방식(프로젝트) 계정은 리전이 하나로 고정되어 뭄바이를 쓸 수 없다. 먼저 콘솔 **AWS Settings** 에서 advanced features 를 켜고 (무료, 되돌릴 수 없다), 리전을 막는 SCP 의 `RegionFloor` 에 `ap-south-1` 을 추가한다 ([AWS 문서](https://docs.aws.amazon.com/accounts/latest/reference/activate-advanced-features.html)). advanced 방식으로 가입한 계정은 건너뛴다.

`hvpn` 프로필로 로그인한다. 브라우저에서 콘솔 계정으로 로그인하면 `~/.aws/config` 에 저장되고, 만료되면 같은 명령을 다시 실행한다. `AWS_REGION` 은 aws CLI 기본 리전일 뿐이다. 인프라 메인 리전은 `AWS_MAIN_REGION` (기본 `ap-south-1`) 으로 따로 정한다.

```bash
aws login --profile hvpn --region ap-south-1
export AWS_PROFILE=hvpn
export AWS_REGION=ap-south-1
```

```bash
git clone https://github.com/plzhans/tf-vpn.git
cd tf-vpn
./scripts/setup-aws-github-oidc.sh
```

`GitHub repository` 에 내 fork 저장소를 입력하고 (`plzhans/tf-vpn`, HTTPS 주소, SSH 주소 모두 가능. 비우면 이 폴더의 `origin`), 계정이 맞으면 `y`. 마지막에 3단계에서 등록할 값이 출력된다. 여러 번 실행해도 된다.

terraform 이 도는 역할 `TerraformExecutionRole` 을 만든다. CI(GitHub Actions, 이 저장소의 main / production / destroy 만)와 이 계정의 관리자(로컬 SSO)가 같이 assume 한다.

(선택) AWS 가 리전마다 만들어 둔 default VPC 는 쓰지 않는다. 지우려면 아래를 실행한다. 대상 목록을 보여주고 `y` 를 받은 뒤 지운다. 사용 중인 VPC 는 건너뛴다. 리전은 `--region` (여러 번 가능), 없으면 `AWS_REGION`, 그것도 없으면 묻는다. 프로필은 `--profile`, 없으면 `AWS_PROFILE`. 되돌리기: `aws ec2 create-default-vpc --region <리전>`.

```bash
./scripts/delete-aws-default-vpcs.sh --region ap-south-1
```

### 3. GitHub 설정

방법이 2가지다. **A 또는 B 중 하나만 한다.** 값은 2단계에서 출력된 것을 쓴다.

Variables / secrets (**Settings → Secrets and variables → Actions**):

| Type | Name | Required | Description | Note |
|---|---|---|---|---|
| Variable | `TERRAFORM_ROLE_ARN` | Yes | terraform 실행 AWS role ARN | Step 2 output |
| Variable | `AWS_ACCOUNT_ID` | Yes | 배포할 AWS 계정 ID | Step 2 output |
| Variable | `AWS_MAIN_REGION` | | 메인 리전 (기본 VPC, SSM 파라미터) | Default `ap-south-1` (Mumbai) |
| Variable | `VPN_NODE_DOMAIN` | | 노드 도메인. 예: `hvpn.example.com` ([3-1](#3-1-도메인-연결-선택)) | Default none: no DNS, endpoint is the IP |
| Secret | `CLOUDFLARE_API_TOKEN` | If `VPN_NODE_DOMAIN` is set | Cloudflare API 토큰 ([3-1](#3-1-도메인-연결-선택)) | |
| Variable | `CLOUDFLARE_ZONE` | | 도메인이 속한 Cloudflare zone | Default: last two labels (`hvpn.example.com` → `example.com`). Set only for zones like `example.co.kr` |
| Variable | `BUDGET_EMAIL` | | 비용 알림 메일 ([3-2](#3-2-비용-알림-메일-선택)) | Default none: budget without email |
| Variable | `ENV` | | 환경 이름 (DEV / STG / PRD) | Default `PRD` |
| Variable | `PREFIX` | | 리소스 이름 접두사 | Default `HVPN` |
| Variable | `STATE_BUCKET` | | state 버킷 이름 | Default `<prefix>-<env>-tfstate-<account id>-apne2` |
| Variable | `STATE_REGION` | | state 버킷 리전 | Default `ap-northeast-2` (Seoul) |

#### 방법 A: 웹 화면

fork 한 저장소 **Settings** 에서:

1. **Secrets and variables → Actions → Variables** → `TERRAFORM_ROLE_ARN`, `AWS_ACCOUNT_ID`, `AWS_MAIN_REGION` 추가
2. **Environments → New environment** → `production` → **Required reviewers** 에 나를 추가
3. 같은 방법으로 `destroy` 도 만든다

#### 방법 B: gh 명령 (A 대신)

`gh auth login` 이 되어 있어야 한다. 2단계 마지막에 출력된 4줄(`GITHUB_REPO=...` 등)을 터미널에 붙여넣은 뒤 실행한다.

```bash
gh variable set TERRAFORM_ROLE_ARN --repo "$GITHUB_REPO" --body "$TERRAFORM_ROLE_ARN"
gh variable set AWS_ACCOUNT_ID --repo "$GITHUB_REPO" --body "$AWS_ACCOUNT_ID"
gh variable set AWS_MAIN_REGION --repo "$GITHUB_REPO" --body "$AWS_MAIN_REGION"
```

`production`, `destroy` 를 만들고 승인자를 나로 지정한다.

```bash
gh api -X PUT "repos/$GITHUB_REPO/environments/production" -F 'reviewers[][type]=User' -F "reviewers[][id]=$(gh api user --jq .id)"
gh api -X PUT "repos/$GITHUB_REPO/environments/destroy" -F 'reviewers[][type]=User' -F "reviewers[][id]=$(gh api user --jq .id)"
```

### 3-1. 도메인 연결 (선택)

Cloudflare 에 도메인이 있으면, 배포할 때마다 리전별 주소(`aps1-001.<VPN_NODE_DOMAIN>`)가 새 IP 로 바뀐다. 클라이언트 엔드포인트를 다시 고칠 필요가 없다. 안 하면 건너뛴다.

1. Cloudflare → **My Profile → API Tokens → Create Token → Edit zone DNS** 템플릿 → **Zone Resources** 에 내 도메인 → 권한에 `Zone / Zone / Read` 추가 → 토큰 복사
2. 등록한다 (`example.com` 은 내 도메인)

```bash
gh secret set CLOUDFLARE_API_TOKEN --repo "$GITHUB_REPO"
gh variable set VPN_NODE_DOMAIN --repo "$GITHUB_REPO" --body hvpn.example.com
```

zone 이 `example.co.kr` 처럼 마지막 두 라벨이 아니면 zone 도 준다:

```bash
gh variable set CLOUDFLARE_ZONE --repo "$GITHUB_REPO" --body example.co.kr
```

로컬에서 실행할 때는 토큰을 GitHub 대신 `terraform/account/.env` 에 둔다 ([번외 4](#4-설정)).

레코드는 노드를 삭제해도 남는다 (없어지면 기기가 이름을 못 찾는 상태를 30분 기억한다). 같은 이름의 레코드가 이미 있으면 그대로 가져와 쓴다. 끌 때는 Cloudflare 에서 레코드를 지운 뒤 `VPN_NODE_DOMAIN` 을 지운다.

### 3-2. 비용 알림 메일 (선택)

배포하면 일 예산 $0.01 (AWS Budgets, `HVPN-PRD-BUDGET-DAILY`) 이 만들어진다. 메일을 등록하면 실제로 1센트라도 청구된 날마다 메일이 온다. 크레딧으로 낸 비용은 빼고 보므로 크레딧이 남아 있는 동안은 오지 않는다. 예산은 매일 삭제에서 빠진다. 안 하면 건너뛴다 (예산만 있고 메일은 없다).

```bash
gh variable set BUDGET_EMAIL --repo "$GITHUB_REPO" --body me@example.com
```

메일을 끌 때는 변수를 지우고 다시 배포한다. 기간과 금액은 [env.hcl](terraform/account/env.hcl) `budget` (`period`, `limit_usd`). `limit_usd` 를 비우면 예산을 만들지 않는다.

### 4. 배포

기본 리전과 VPN 리전 모두 인도 뭄바이(`ap-south-1`)다. VPN 리전을 바꾸거나 늘리려면 [terraform/account/env.hcl](terraform/account/env.hcl) 의 `vpn.regions` 를 고쳐 `main` 에 커밋한다 (도쿄 예시가 주석으로 있다). 리전만 적으면 네트워크만 만들고, `egress = { enabled = true }` 를 적어야 VPN 노드를 띄운다. 계정에서 꺼져 있는 리전(opt-in, 예: 하이데라바드 `ap-south-2`)도 넣기만 하면 배포가 켠다 (몇 분 더 걸린다). 다른 리전에서 쓰려면 기기를 그 리전으로 다시 추가한다 (5단계).

1. **Actions → terraform → Run workflow** (`main`)
2. `apply` 가 승인 대기로 멈추면 **Review deployments → Approve and deploy**

### 5. 기기 등록

접속을 허용할 기기를 `hvpn-admin` 으로 Parameter Store 에 바로 등록한다 (`/<name_prefix>/CP/...`, name_prefix 예: `HVPN-PRD`). 2단계에서 로그인한 터미널에서 실행한다 (`AWS_PROFILE`, 또는 `--profile hvpn`). 실행 중인 노드는 바로 반영한다 (늦어도 5분). `brew install uv` 는 처음 한 번

사용자는 `username` (고유 문자열) 으로 부르고, 시스템은 번호(user id)를 발급해 그 번호로 저장한다. 기기는 추가할 때마다 번호(device id)를 발급하고 이름은 `device-<번호>` 로 붙는다. 지운 번호는 다시 쓰지 않는다.

1. 기기를 추가한다. 실행하면 username 과 리전을 묻는다. 처음 보는 username 이면 사용자를 만든다. 키 쌍을 만들어 공개키를 등록하고, 기기에 넣을 설정 파일(`.conf`)과 QR 을 만든다. 4단계 배포가 끝나고 1~2분 뒤에 쓸 수 있다 (서버 키는 배포 때 만들어진다)

```bash
brew install uv
uv run --project apps/hvpn-admin-cli hvpn-admin peer add
```

| 질문 | 옵션 | 비우면 |
|---|---|---|
| Username | `--username` | 다시 묻는다 (필수) |
| Region | `--region` (켜진 리전 중 하나, 질문에 목록이 나온다) | 메인 리전, 메인 리전에 노드가 없으면 켠 리전 중 첫 번째 (배포가 기록한 `CONFIG/DEFAULT-REGION`) |

옵션으로 준 값은 묻지 않는다. `--dry-run` 을 붙이면 검사와 배정될 host 만 보여주고 아무것도 만들지 않는다. 다른 리전에서도 쓰려면 기기를 한 번 더 추가한다.

```bash
uv run --project apps/hvpn-admin-cli hvpn-admin peer add --username alice --region ap-south-1
```

만드는 파일 (실행한 폴더의 `temp/peers/<name_prefix>/`, git 제외, 권한 600, 개인키가 들어 있다):

| 파일 | 옵션 |
|---|---|
| `<username>-device-<device id>.conf` | 항상 |
| `<username>-device-<device id>.png` (QR) + 터미널에 QR | `--no-qr` 면 안 만든다 |
| `<username>-device-<device id>.zip` (위 파일을 묶음) | `--zip` |

폴더는 `--out` 으로 바꾼다. 파일을 잃어버리면 device id 로 다시 받는다 (개인키는 Parameter Store 에 암호화해 둔다). `--print` 는 파일 없이 화면에 설정을 보여준다.

```bash
uv run --project apps/hvpn-admin-cli hvpn-admin peer config --device-id 1
uv run --project apps/hvpn-admin-cli hvpn-admin peer config --device-id 1 --print
```

목록은 `peer list` (user id, username, device id 가 나온다). 기기 하나는 `--device-id` 로, 사용자와 모든 기기는 `--username` (또는 `--user-id`) 만 주고 지운다. 마지막 기기를 지워도 사용자는 남아 다시 추가하면 같은 user id 를 쓴다.

```bash
uv run --project apps/hvpn-admin-cli hvpn-admin peer list
uv run --project apps/hvpn-admin-cli hvpn-admin peer remove --device-id 1
uv run --project apps/hvpn-admin-cli hvpn-admin peer remove --username alice
```

키가 유출되면 새 키로 바꾼다 (`rotate`). 번호와 주소는 그대로, 예전 설정은 노드가 반영하면 (늦어도 5분) 못 쓴다. 새 설정 파일을 같은 이름으로 덮어 만든다. 기기 하나, 사용자의 모든 기기, 전체 중 하나를 고른다.

```bash
uv run --project apps/hvpn-admin-cli hvpn-admin peer rotate --device-id 1
uv run --project apps/hvpn-admin-cli hvpn-admin peer rotate --username alice
uv run --project apps/hvpn-admin-cli hvpn-admin peer rotate --all
```

모든 사용자를 지우려면 `peer reset users` (서버 키와 배포 설정은 남아 바로 다시 추가할 수 있다).

계정 폴더(`terraform/account`)에서는 direnv 가 `hvpn-admin` 을 PATH 에 넣어 `uv run ...` 없이 `hvpn-admin peer list` 로 쓴다.

대상 배포(`/<PREFIX>-<ENV>/CP`, 메인 리전)는 env.hcl 과 같은 이름으로 정한다: 옵션 `--prefix` / `--env` / `--main-region` > 환경 변수 `PREFIX` / `ENV` / `AWS_MAIN_REGION` (지금 폴더의 `.env` 도 읽는다) > 묻는다 (Enter 는 기본값 `HVPN` / `PRD` / `ap-south-1`). `--non-interactive` 면 묻지 않고 기본값을 쓴다 (필수 값인 `--username` 이 없으면 실패, 확인 질문은 yes). 지금 무엇을 보는지는 `show`.

```bash
uv run --project apps/hvpn-admin-cli hvpn-admin show
uv run --project apps/hvpn-admin-cli hvpn-admin --prefix hvpn --env dev peer list
```

### 6. 클라이언트 설정

5단계에서 만든 설정을 기기 WireGuard 앱에 가져온다.

- 휴대폰: 터널 추가 → **QR 코드에서 생성** → 터미널이나 `.png` 의 QR 을 찍는다
- PC: 터널 추가 → **파일에서 가져오기** → `.conf`

서버 키는 다시 배포해도 유지된다. 3-1 을 했으면 엔드포인트가 도메인이라 재배포 후에도 그대로 쓴다 (앱에서 터널을 껐다 켠다). 안 했으면 엔드포인트가 그때의 IP 라 배포할 때마다 바뀐다. 이때는 설정을 다시 만든다:

```bash
uv run --project apps/hvpn-admin-cli hvpn-admin peer config --device-id 1 --force
```

### 7. 삭제

셋 중 아무거나:

- 배포한 실행 화면에서 `destroy` 가 승인 대기 중이다. **Review deployments → destroy → Approve and deploy**
- **Actions → destroy-nightly → Run workflow** (승인 없이 바로 삭제)
- 아무것도 안 해도 매일 새벽 4시(KST)에 자동으로 삭제된다

서버 키와 등록한 기기(SSM Parameter Store `/HVPN-PRD/CP/*`)는 지워지지 않고 다음 배포에 다시 쓰인다. 비용 알림(budget), Auto Scaling 서비스 역할(iam), 노드 네트워크(VPC / 서브넷 / 보안 그룹, 무료), 노드 DNS 레코드도 남는다. DNS 레코드는 전체 삭제에서도 남는다.

남는 것까지 모두 지우려면 계정 폴더에서 두 단계로 실행한다. state 버킷과 GitHub OIDC 역할은 남긴다.

1. Terraform 리소스: 평소 남기는 budget, iam, 노드 네트워크까지 지운다
2. SSM 파라미터: 서버 키와 등록한 기기. 지울 목록을 보여주고 한 번 묻는다 (`--non-interactive` 면 묻지 않는다). 서버 키도 지워져 다음 배포 뒤 모든 기기 설정을 다시 받아야 한다

```bash
cd terraform/account
make tf-destroy-all
../../scripts/delete-ssm-parameters.sh
```

## FAQ

### 배포가 `InsufficientInstanceCapacity` / `waiting for capacity` 로 실패한다

설정 문제가 아니다. 그 리전의 AZ(데이터센터)에 지금 그 인스턴스 타입 자리가 없다는 뜻이다. 미리 알 수 있는 방법은 없다.

노드는 그 타입을 파는 AZ 전부에 서브넷을 두고 Auto Scaling Group 이 자리 있는 AZ 에 띄운다. 그래서 이 오류는 리전의 모든 AZ 가 막혔을 때만 난다. apply 는 5분 기다린 뒤 실패로 끝나지만 ASG 는 뒤에서 계속 시도해 자리가 나면 노드를 띄운다. 이유는 AWS 콘솔 EC2 → Auto Scaling 그룹 → `<PREFIX>-<ENV>-EC2-EGRESS-<숏코드>-001-ASG` → 활동에서 본다.

오래 안 풀리면 그 리전만 다른 인스턴스 타입으로 바꾼다. [terraform/account/env.hcl](terraform/account/env.hcl) `vpn.regions` 에서 그 리전 `egress` 에 넣고 `main` 에 커밋한다. x86 타입(`t3.*`)이면 AMI 도 amd64 로 바꾼다.

```hcl
"ap-south-1" = { egress = { enabled = true, instance_type = "t4g.micro" } }
```

### 첫 배포가 `Authentication Failure. Launching EC2 instance failed.` 로 실패한다

계정에서 Auto Scaling 을 처음 쓸 때 AWS 가 만드는 역할이 반영되기 전에 첫 시작을 해서 생긴다. 배포가 이 역할(`iam` 유닛)을 노드보다 먼저 만들므로 보통은 안 난다. 이미 났다면 노드는 1분쯤 뒤 스스로 뜬다. 다시 배포하면 terraform 이 실패한 ASG 를 지우고 새로 만든다.

## 번외: 로컬에서 직접 실행

CI 대신 내 PC 에서 terragrunt 를 직접 실행한다. 개발이나 디버깅용.

### 1. 설치

terraform 은 `.terraform-version`, terragrunt 는 `.terragrunt-version` 버전을 쓴다.

```bash
brew install awscli tfenv terragrunt
tfenv install
```

### 2. AWS 로그인

사용 방법 2단계와 같다. 만료되면 다시 실행한다.

```bash
aws login --profile hvpn --region ap-south-1
export AWS_PROFILE=hvpn
export AWS_REGION=ap-south-1
```

#### IAM Identity Center (SSO) 를 쓰는 경우 (위 대신)

같은 `hvpn` 프로필 이름으로 만든다.

##### IAM Identity Center 켜기 (처음 한 번, AWS 콘솔)

1. **IAM Identity Center** → **Enable**
2. **Users** → **Add user** → 초대 메일에서 비밀번호 설정
3. **Permission sets** → **Create permission set** → **Predefined** → `AdministratorAccess`
4. **AWS accounts** → 내 계정 선택 → **Assign users or groups** → 2의 사용자, 3의 권한 세트
5. **Dashboard** 의 **AWS access portal URL** 을 복사해 둔다

##### CLI 프로필 만들기 (처음 한 번)

```bash
aws configure sso --profile hvpn
```

| 질문 | 입력 |
|---|---|
| SSO session name | `hvpn` |
| SSO start URL | 위 5번의 AWS access portal URL |
| SSO region | IAM Identity Center 를 켠 리전 (예: `ap-south-1`) |
| SSO registration scopes | Enter |

브라우저가 열리면 로그인 후 **Allow**. 터미널로 돌아와서:

| 질문 | 입력 |
|---|---|
| 계정 / 역할 | 내 계정, `AdministratorAccess` (하나면 자동 선택) |
| Default client Region | `ap-south-1` |
| CLI default output format | Enter |
| Profile name | Enter (`hvpn`) |

##### 로그인

다음부터는 이것만 한다.

```bash
aws sso login --profile hvpn
export AWS_PROFILE=hvpn
```

### 3. 받기

```bash
git clone https://github.com/plzhans/tf-vpn.git
cd tf-vpn/terraform/account
```

이후 명령은 모두 계정 폴더(`terraform/account`)에서 한다. `.env` 도 여기 둔다. 들어올 때 [direnv](https://direnv.net) 가 `.env` 를 불러온다 (`brew install direnv`, 셸 hook 설정, `.env` 를 만든 뒤 `direnv allow` 한 번). 이 폴더의 `make` 는 저장소 루트 Makefile 로 이 폴더 경로를 넘겨 돈다.

### 4. 설정

로그인한 프로필을 넣어 두면 이 폴더에서는 매번 export 하지 않아도 된다.

```bash
echo "AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)" > .env
echo "AWS_PROFILE=$AWS_PROFILE" >> .env
```

도메인 연결(3-1)을 쓰면 추가한다. 토큰은 입력해도 화면과 셸 기록에 남지 않는다 (붙여넣고 Enter).

```bash
echo "VPN_NODE_DOMAIN=hvpn.example.com" >> .env
read -rs CF_TOKEN && echo "CLOUDFLARE_API_TOKEN=$CF_TOKEN" >> .env && unset CF_TOKEN
```

비용 알림 메일(3-2)을 쓰면 추가한다.

```bash
echo "BUDGET_EMAIL=me@example.com" >> .env
```

CI 와 같은 역할(`TerraformExecutionRole`, 2단계 스크립트가 만든다)로 terraform 을 돌린다. terraform 은 지금 터미널의 자격 증명(로그인한 프로필)에서 이 역할을 assume 한다.

```bash
echo "TERRAFORM_ROLE_ARN=arn:aws:iam::$(aws sts get-caller-identity --query Account --output text):role/TerraformExecutionRole" >> .env
```

VPN 노드 없이 나머지만 올려 기기 등록부터 확인하려면 추가한다. 지우고 다시 배포하면 노드가 생긴다. 켜 둬도 이미 있는 노드는 지우지 않는다.

```bash
echo "VPN_NODE_SKIP=true" >> .env
```

### 5. 배포

처음 한 번 `make tf-bootstrap` 으로 state 버킷을 만든다.

```bash
make tf-bootstrap
make tf-plan
make tf-apply
```

### 6. 삭제

```bash
make tf-destroy
```

노드만 지울 때 (네트워크, 서버 키, 등록 기기, DNS 레코드는 남는다. 다시 켤 때는 `make tf-apply`):

```bash
make tf-destroy-node
```

### 7. 클라이언트 설정

[사용 방법 5단계](#5-기기-등록), [6단계](#6-클라이언트-설정)의 명령을 내 터미널에서 실행한다 (`ap-south-1` 프로필). `make tf-output` 에도 리전별 Endpoint, DNS, 서버 공개키 파라미터가 나온다.

### 테스트 환경

| 항목 | 버전 |
|---|---|
| OS | macOS 26.6.2 (arm64) |
| AWS CLI | 2.44.2 |
| Terraform | 1.17.3 |
| Terragrunt | 1.2.4 |
