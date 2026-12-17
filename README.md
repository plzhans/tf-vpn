# tf-vpn

내 AWS 계정에 WireGuard VPN 서버를 만든다. GitHub Actions 로 배포하거나([CI](#ci-로-배포)), 내 PC 에서 배포한다([로컬](#로컬에서-배포)). 구현 설명은 [DEVELOP.md](DEVELOP.md).

## 설치

용도에 맞는 것만 설치한다.

AWS 로그인 (공통)

```bash
brew install awscli
```

로컬 배포 (terraform `.terraform-version`, terragrunt `.terragrunt-version` 버전 사용)

```bash
brew install tfenv terragrunt
tfenv install
```

VPN 설정 QR 코드

```bash
brew install qrencode
```

## AWS 로그인

```bash
aws configure sso --profile tf-vpn
```

질문에는 아래처럼 답하고 나머지는 Enter. 브라우저가 열리면 로그인 후 허용한다.

| 질문 | 입력 |
|---|---|
| SSO session name | `tf-vpn` |
| SSO start URL | IAM Identity Center 의 AWS access portal URL |
| SSO region | IAM Identity Center 를 켠 리전 (예: `ap-northeast-2`) |
| 계정 / 역할 | 배포할 계정, `AdministratorAccess` 선택 |

다음부터는 로그인만 한다.

```bash
aws sso login --profile tf-vpn
export AWS_PROFILE=tf-vpn
```

## CI 로 배포

### 1. Fork

1. 이 저장소 오른쪽 위 **Fork** → **Create fork**
2. fork 한 저장소의 **Actions** 탭 → **I understand my workflows, go ahead and enable them**

### 2. AWS 설정

GitHub Actions 가 쓸 배포 역할을 만든다. 끝나면 `AWS_ROLE_ARN`, `AWS_ACCOUNT_ID` 값이 출력된다.

```bash
git clone https://github.com/<내 GitHub 아이디>/tf-vpn.git
cd tf-vpn
./scripts/bootstrap-github-oidc.sh
```

### 3. GitHub 설정

fork 한 저장소 **Settings** 에서:

1. **Secrets and variables → Actions → Variables** → `AWS_ROLE_ARN`, `AWS_ACCOUNT_ID` 추가 (2단계 출력 값)
2. **Environments → New environment** → `production` → **Required reviewers** 에 나를 추가

### 4. 배포

1. **Actions → terraform → Run workflow** (`main`)
2. `apply` 가 승인 대기로 멈추면 **Review deployments → Approve and deploy**

### 5. 삭제

(작성 예정)

## 로컬에서 배포

### 1. 받기

```bash
git clone https://github.com/plzhans/tf-vpn.git
cd tf-vpn
```

### 2. 설정

```bash
echo "AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)" > .env
echo "AWS_PROFILE=tf-vpn" >> .env
```

### 3. 배포

```bash
make plan
make apply
```

### 4. 삭제

```bash
make destroy
```

## VPN 설정 받기

배포가 끝나고 1~2분 뒤에 실행한다.

```bash
ID=$(aws ec2 describe-instances --filters Name=tag:Name,Values=hvpn-ec2-wireguard Name=instance-state-name,Values=running --query 'Reservations[0].Instances[0].InstanceId' --output text)
CMD=$(aws ssm send-command --instance-ids "$ID" --document-name AWS-RunShellScript --parameters 'commands=["cat /etc/wireguard/clients/client1.conf"]' --query Command.CommandId --output text)
sleep 5
aws ssm get-command-invocation --command-id "$CMD" --instance-id "$ID" --query StandardOutputContent --output text > client1.conf
```

휴대폰은 QR 을 스캔하고, PC 는 `client1.conf` 를 WireGuard 앱에서 가져온다.

```bash
qrencode -t ansiutf8 < client1.conf
```

## 테스트 환경

| 항목 | 버전 |
|---|---|
| OS | macOS 26.6.2 (arm64) |
| AWS CLI | 2.44.2 |
| Terraform | 1.14.8 |
| Terragrunt | 1.1.6 |
