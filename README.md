# tf-vpn

내 AWS 계정에 WireGuard VPN 서버를 Terraform 으로 만든다.

- **리전만 고르면 된다.** VPC, 네트워크, EC2, 고정 IP, WireGuard 설치까지 한 번에 만들고, 필요 없으면 통째로 지운다.
- **접속할 사용자와 기기를 미리 정해둔다.** WireGuard 는 키 쌍(개인키 / 공개키)으로 인증한다. 사용자나 기기별로 키 쌍을 미리 만들어 두고 공개키만 등록하면, 서버를 새로 만들어도 같은 키로 바로 접속한다. 개인키는 내 기기에만 있고 서버나 저장소에 올라가지 않는다.

GitHub Actions 로 배포한다. 브라우저(GitHub, AWS 콘솔)만 있으면 되고 PC 에 설치할 것은 없다. 내 PC 에서 직접 돌리려면 [번외: 로컬에서 직접 실행](#번외-로컬에서-직접-실행). 구현 설명은 [DEVELOP.md](DEVELOP.md).

## 사용 방법

### 1. Fork

1. 이 저장소 오른쪽 위 **Fork** → **Create fork**
2. fork 한 저장소의 **Actions** 탭 → **I understand my workflows, go ahead and enable them**

### 2. AWS 설정

터미널(또는 AWS CloudShell)에서 한다. 리전은 기본값인 인도 뭄바이(`ap-south-1`)다.

```bash
aws login --region ap-south-1
```

```bash
git clone https://github.com/plzhans/tf-vpn.git
cd tf-vpn
./scripts/setup-aws-github-oidc.sh
```

`GitHub repository` 에 내 fork 저장소를 입력하고 (`plzhans/tf-vpn`, HTTPS 주소, SSH 주소 모두 가능), 계정이 맞으면 `y`. 마지막에 3단계에서 등록할 값이 출력된다. 여러 번 실행해도 된다.

### 3. GitHub 설정

방법이 2가지다. **A 또는 B 중 하나만 한다.** 값은 2단계에서 출력된 것을 쓴다.

#### 방법 A: 웹 화면

fork 한 저장소 **Settings** 에서:

1. **Secrets and variables → Actions → Variables** → `AWS_ROLE_ARN`, `AWS_ACCOUNT_ID`, `AWS_REGION` 추가
2. **Environments → New environment** → `production` → **Required reviewers** 에 나를 추가
3. 같은 방법으로 `destroy` 도 만든다

#### 방법 B: gh 명령 (A 대신)

`gh auth login` 이 되어 있어야 한다. 2단계 마지막에 출력된 4줄(`GITHUB_REPO=...` 등)을 터미널에 붙여넣은 뒤 실행한다.

```bash
gh variable set AWS_ROLE_ARN --repo "$GITHUB_REPO" --body "$AWS_ROLE_ARN"
gh variable set AWS_ACCOUNT_ID --repo "$GITHUB_REPO" --body "$AWS_ACCOUNT_ID"
gh variable set AWS_REGION --repo "$GITHUB_REPO" --body "$AWS_REGION"
```

`production`, `destroy` 를 만들고 승인자를 나로 지정한다.

```bash
gh api -X PUT "repos/$GITHUB_REPO/environments/production" -F 'reviewers[][type]=User' -F "reviewers[][id]=$(gh api user --jq .id)"
gh api -X PUT "repos/$GITHUB_REPO/environments/destroy" -F 'reviewers[][type]=User' -F "reviewers[][id]=$(gh api user --jq .id)"
```

### 4. 클라이언트 등록

기기마다 한 번. 키 쌍은 기기에서 만들고, 공개키만 등록한다. 배포 전후 언제든 되고, 실행 중인 노드는 5분 안에 반영한다.

1. WireGuard 앱 → 터널 추가 → **직접 만들기** → 키 쌍 생성 → 공개키 복사
2. 인도 뭄바이(`ap-south-1`) 리전의 AWS CloudShell 에서 등록한다. `phone` 은 기기 이름, `host` 는 기기마다 다른 번호(2~254)

```bash
aws ssm put-parameter --name /hvpn/prod/wireguard/clients/phone --type String --value '{"public_key":"복사한 공개키","host":10}'
```

기기를 빼려면:

```bash
aws ssm delete-parameter --name /hvpn/prod/wireguard/clients/phone
```

### 5. 배포

기본 리전과 VPN 리전 모두 인도 뭄바이(`ap-south-1`)다. VPN 리전을 바꾸거나 늘리려면 [terraform/aws/env.hcl](terraform/aws/env.hcl) 의 `vpn_regions` 를 고쳐 `main` 에 커밋한다 (도쿄 예시가 주석으로 있다).

1. **Actions → terraform → Run workflow** (`main`)
2. `apply` 가 승인 대기로 멈추면 **Review deployments → Approve and deploy**

### 6. 클라이언트 설정

배포가 끝나고 1~2분 뒤, 인도 뭄바이(`ap-south-1`) 리전의 AWS CloudShell 에서 서버 공개키와 IP 를 확인한다.

```bash
aws ssm get-parameter --name /hvpn/prod/wireguard/server/public-key --query Parameter.Value --output text
aws ec2 describe-addresses --region ap-south-1 --filters Name=tag:Name,Values=hvpn-eip-wireguard --query 'Addresses[0].PublicIp' --output text
```

4단계에서 만든 앱의 터널에 채운다 (기본 설정 기준).

| 항목 | 값 |
|---|---|
| 인터페이스 → 주소 | `10.8.0.<host>/32` (예: `10.8.0.10/32`) |
| 인터페이스 → DNS | `10.10.0.2` |
| 피어 → 공개키 | 첫 번째 명령의 출력 |
| 피어 → 엔드포인트 | 두 번째 명령의 출력 `:51820` |
| 피어 → 허용된 IP | `0.0.0.0/0` |
| 피어 → Keepalive | `25` |

서버 키는 다시 배포해도 유지된다. IP 는 삭제 후 다시 배포하면 바뀌므로 엔드포인트만 고친다.

### 7. 삭제

셋 중 아무거나:

- 배포한 실행 화면에서 `destroy` 가 승인 대기 중이다. **Review deployments → destroy → Approve and deploy**
- **Actions → destroy-nightly → Run workflow** (승인 없이 바로 삭제)
- 아무것도 안 해도 매일 새벽 4시(KST)에 자동으로 삭제된다

서버 키와 등록한 클라이언트(SSM Parameter Store `/hvpn/prod/wireguard/*`)는 지워지지 않고 다음 배포에 다시 쓰인다.

## 번외: 로컬에서 직접 실행

CI 대신 내 PC 에서 terragrunt 를 직접 실행한다. 개발이나 디버깅용.

### 1. 설치

terraform 은 `.terraform-version`, terragrunt 는 `.terragrunt-version` 버전을 쓴다.

```bash
brew install awscli tfenv terragrunt
tfenv install
```

### 2. AWS 로그인

#### IAM Identity Center 켜기 (처음 한 번, AWS 콘솔)

1. **IAM Identity Center** → **Enable**
2. **Users** → **Add user** → 초대 메일에서 비밀번호 설정
3. **Permission sets** → **Create permission set** → **Predefined** → `AdministratorAccess`
4. **AWS accounts** → 내 계정 선택 → **Assign users or groups** → 2의 사용자, 3의 권한 세트
5. **Dashboard** 의 **AWS access portal URL** 을 복사해 둔다

#### CLI 프로필 만들기 (처음 한 번)

```bash
aws configure sso --profile tf-vpn
```

| 질문 | 입력 |
|---|---|
| SSO session name | `tf-vpn` |
| SSO start URL | 위 5번의 AWS access portal URL |
| SSO region | IAM Identity Center 를 켠 리전 (예: `ap-south-1`) |
| SSO registration scopes | Enter |

브라우저가 열리면 로그인 후 **Allow**. 터미널로 돌아와서:

| 질문 | 입력 |
|---|---|
| 계정 / 역할 | 내 계정, `AdministratorAccess` (하나면 자동 선택) |
| Default client Region | `ap-south-1` |
| CLI default output format | Enter |
| Profile name | Enter (`tf-vpn`) |

#### 로그인

다음부터는 이것만 한다.

```bash
aws sso login --profile tf-vpn
export AWS_PROFILE=tf-vpn
```

### 3. 받기

```bash
git clone https://github.com/plzhans/tf-vpn.git
cd tf-vpn
```

### 4. 설정

```bash
echo "AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)" > .env
echo "AWS_PROFILE=tf-vpn" >> .env
```

### 5. 배포

```bash
make plan
make apply
```

### 6. 삭제

```bash
make destroy
```

### 7. 클라이언트 설정

[사용 방법 4단계](#4-클라이언트-등록), [6단계](#6-클라이언트-설정)의 명령을 내 터미널에서 실행한다 (`ap-south-1` 프로필). `make output` 에도 리전별 Endpoint, DNS, 서버 공개키 파라미터가 나온다.

### 테스트 환경

| 항목 | 버전 |
|---|---|
| OS | macOS 26.6.2 (arm64) |
| AWS CLI | 2.44.2 |
| Terraform | 1.14.8 |
| Terragrunt | 1.1.6 |
