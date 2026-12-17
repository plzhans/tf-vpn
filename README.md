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

터미널(또는 AWS CloudShell)에서 한다.

AWS 에 로그인한다. 리전은 배포할 리전이다.

```bash
aws login --region ap-northeast-2
```

GitHub Actions 용 Identity provider 를 만든다.

```bash
aws iam create-open-id-connect-provider --url https://token.actions.githubusercontent.com --client-id-list sts.amazonaws.com
```

`EntityAlreadyExists` 가 나오면 이미 있는 것이니 넘어간다.

배포 역할을 만든다. `GITHUB_REPO` 를 내 저장소로 바꾼다. 출력되는 ARN 을 복사해 둔다.

```bash
GITHUB_REPO=plzhans/tf-vpn
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
```

```bash
aws iam create-role --role-name github-actions-tf-vpn --query Role.Arn --output text --assume-role-policy-document "$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Federated": "arn:aws:iam::${AWS_ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com" },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringEquals": { "token.actions.githubusercontent.com:aud": "sts.amazonaws.com" },
      "StringLike": { "token.actions.githubusercontent.com:sub": [
        "repo:${GITHUB_REPO}:ref:refs/heads/main",
        "repo:${GITHUB_REPO}:environment:production"
      ]}
    }
  }]
}
EOF
)"
```

```bash
aws iam attach-role-policy --role-name github-actions-tf-vpn --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
```

### 3. GitHub 설정

fork 한 저장소 **Settings** 에서:

1. **Secrets and variables → Actions → Variables** → `AWS_ROLE_ARN` (2단계 역할 ARN), `AWS_ACCOUNT_ID` (계정 ID), `AWS_REGION` (배포 리전) 추가
2. **Environments → New environment** → `production` → **Required reviewers** 에 나를 추가

### 4. 배포

1. **Actions → terraform → Run workflow** (`main`)
2. `apply` 가 승인 대기로 멈추면 **Review deployments → Approve and deploy**

### 5. VPN 설정 받기

배포가 끝나고 1~2분 뒤, 배포 리전의 AWS CloudShell 에서 실행한다.

```bash
ID=$(aws ec2 describe-instances --filters Name=tag:Name,Values=hvpn-ec2-wireguard Name=instance-state-name,Values=running --query 'Reservations[0].Instances[0].InstanceId' --output text)
CMD=$(aws ssm send-command --instance-ids "$ID" --document-name AWS-RunShellScript --parameters 'commands=["cat /etc/wireguard/clients/client1.conf"]' --query Command.CommandId --output text)
sleep 5
aws ssm get-command-invocation --command-id "$CMD" --instance-id "$ID" --query StandardOutputContent --output text | tee client1.conf
```

출력된 내용을 WireGuard 앱에 붙여넣거나 `client1.conf` 파일로 가져온다.

### 6. 삭제

(작성 예정)

## 번외: 로컬에서 직접 실행

CI 대신 내 PC 에서 terragrunt 를 직접 실행한다. 개발이나 디버깅용.

### 1. 설치

terraform 은 `.terraform-version`, terragrunt 는 `.terragrunt-version` 버전을 쓴다.

```bash
brew install awscli tfenv terragrunt qrencode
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
| SSO region | IAM Identity Center 를 켠 리전 (예: `ap-northeast-2`) |
| SSO registration scopes | Enter |

브라우저가 열리면 로그인 후 **Allow**. 터미널로 돌아와서:

| 질문 | 입력 |
|---|---|
| 계정 / 역할 | 내 계정, `AdministratorAccess` (하나면 자동 선택) |
| Default client Region | `ap-northeast-2` |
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

### 7. VPN 설정 받기

[사용 방법 5단계](#5-vpn-설정-받기)의 명령을 내 터미널에서 실행한다. 휴대폰용 QR 도 띄울 수 있다.

```bash
qrencode -t ansiutf8 < client1.conf
```

### 테스트 환경

| 항목 | 버전 |
|---|---|
| OS | macOS 26.6.2 (arm64) |
| AWS CLI | 2.44.2 |
| Terraform | 1.14.8 |
| Terragrunt | 1.1.6 |
