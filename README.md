# tf-vpn

GitHub Actions 로 내 AWS 계정에 WireGuard VPN 서버를 만든다. 구현 설명은 [DEVELOP.md](DEVELOP.md).

## 1. Fork

1. 이 저장소 오른쪽 위 **Fork** → **Create fork**
2. fork 한 저장소의 **Actions** 탭 → **I understand my workflows, go ahead and enable them**

## 2. 설치

```bash
brew install awscli gh qrencode
gh auth login
gh repo clone <내 GitHub 아이디>/tf-vpn
cd tf-vpn
```

## 3. AWS 로그인

값 4개를 IAM Identity Center 에서 확인해 바꾼다.

```bash
SSO_START_URL=https://xxxxxxxx.awsapps.com/start
SSO_REGION=ap-northeast-2
AWS_ACCOUNT_ID=123456789012
SSO_ROLE_NAME=AdministratorAccess
```

```bash
aws configure set sso_start_url "$SSO_START_URL" --sso-session tf-vpn
aws configure set sso_region "$SSO_REGION" --sso-session tf-vpn
aws configure set sso_registration_scopes sso:account:access --sso-session tf-vpn
aws configure set sso_session tf-vpn --profile tf-vpn
aws configure set sso_account_id "$AWS_ACCOUNT_ID" --profile tf-vpn
aws configure set sso_role_name "$SSO_ROLE_NAME" --profile tf-vpn
aws configure set region ap-northeast-2 --profile tf-vpn
```

```bash
aws sso login --profile tf-vpn
export AWS_PROFILE=tf-vpn
```

## 4. 최초 설정

AWS(OIDC, 배포 역할)와 GitHub(Variables, 승인 단계 `production`)를 설정한다.

```bash
./scripts/bootstrap-github-oidc.sh
```

## 5. 배포

```bash
gh workflow run terraform --ref main
gh run watch
```

`apply` 가 승인 대기로 멈추면 실행 화면에서 **Review deployments → Approve and deploy**.

## 6. VPN 설정 받기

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

## 7. 삭제

(작성 예정)

## 테스트 환경

| 항목 | 버전 |
|---|---|
| OS | macOS 26.6.2 (arm64) |
| AWS CLI | 2.44.2 |
| GitHub CLI | 2.108.0 |
