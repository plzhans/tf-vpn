# tf-vpn

GitHub Actions 로 내 AWS 계정에 개인 WireGuard VPN 서버를 만든다.
이 저장소를 fork 해서 아래 순서대로 하면 된다. 최초 설정 한 번만 PC 에서 하고, 이후 배포는 GitHub 화면에서 한다.

- 만들어지는 것: VPC, 서브넷, 보안 그룹, EC2 (`t4g.nano`, Ubuntu), 고정 IP(EIP), WireGuard 서버
- 기본 리전: 서울 (`ap-northeast-2`)
- 비용: EC2 `t4g.nano` + 공인 IPv4(EIP) 요금이 시간 단위로 나온다. 안 쓸 때는 [삭제](#삭제)한다.

구현 설명은 [DEVELOP.md](DEVELOP.md).

## 준비물

- AWS 계정 (관리자 권한으로 로그인할 수 있는 사용자. IAM Identity Center(SSO) 권장)
- GitHub 계정
- PC 의 터미널 (최초 설정 때만)

## 1. Fork

1. 이 저장소 오른쪽 위 **Fork**
2. fork 한 저장소의 **Actions** 탭 → **I understand my workflows, go ahead and enable them**
   (fork 는 기본으로 Actions 가 꺼져 있다)

## 2. CLI 설치 (macOS)

```bash
brew install awscli gh
```

아래 환경에서 테스트했다.

| 항목 | 버전 |
|---|---|
| OS | macOS 26.6.2 (Darwin 25.6.0, arm64) |
| AWS CLI | `aws-cli/2.44.2 Python/3.15.3 Darwin/25.6.0 source/arm64` |
| GitHub CLI | `gh version 2.108.0` |

## 3. 로그인

AWS SSO 프로필을 만든다 (처음 한 번). 세션 이름과 프로필 이름은 둘 다 `tf-vpn` 이다.

아래 값을 내 것으로 바꾼다. 모두 AWS 콘솔 **IAM Identity Center** 에 있다.

| 변수 | 값 | 찾는 곳 |
|---|---|---|
| `SSO_START_URL` | `https://<id>.awsapps.com/start` | 대시보드 → AWS access portal URL |
| `SSO_REGION` | IAM Identity Center 를 켠 리전 | 콘솔 오른쪽 위 리전 |
| `AWS_ACCOUNT_ID` | 12자리 계정 번호 | AWS accounts |
| `SSO_ROLE_NAME` | 권한 세트 이름 | Permission sets (예: `AdministratorAccess`) |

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

`aws configure sso --profile tf-vpn` 으로 질문에 답하며 만들어도 된다 (`SSO session name` 에 `tf-vpn` 입력).

로그인하고, 배포할 계정이 맞는지 확인한다.

```bash
aws sso login --profile tf-vpn
aws sts get-caller-identity --profile tf-vpn
```

GitHub 에 로그인한다.

```bash
gh auth login
```

## 4. 최초 설정 (스크립트)

fork 한 저장소를 받아서 스크립트를 한 번 실행한다.

```bash
gh repo clone <내 GitHub 아이디>/tf-vpn
cd tf-vpn
AWS_PROFILE=tf-vpn ./scripts/bootstrap-github-oidc.sh
```

스크립트가 하는 일:

- AWS: GitHub Actions 가 비밀키 없이 들어올 수 있게 OIDC 와 배포 역할을 만든다. 내 저장소의 `main` 브랜치와 `production` 승인 단계에서만 쓸 수 있다.
- GitHub: 저장소 Variables (`AWS_ROLE_ARN`, `AWS_ACCOUNT_ID`) 와 승인 단계 `production` (승인자 = 나) 을 만든다.

여러 번 실행해도 된다. 끝나면 터미널은 더 쓰지 않는다.

### (선택) 리전 / 이름 바꾸기

GitHub 저장소 **Settings → Secrets and variables → Actions → Variables** 에 추가한다. 비우면 기본값.

| 이름 | 기본값 | 설명 |
|---|---|---|
| `AWS_REGION` | `ap-northeast-2` | `ap-northeast-1`, `us-east-1` 도 가능 |
| `RESOURCE_PREFIX` | `hvpn` | AWS 리소스 이름 앞에 붙는 값 |
| `ENVIRONMENT` | `prod` | AWS 태그 |

## 5. 배포

1. **Actions** 탭 → **terraform** → **Run workflow** (branch `main`)
   (`main` 에 커밋해도 실행된다)
2. `plan` 이 끝나면 `apply` 가 승인 대기로 멈춘다. 실행 화면에서 `plan` 의 Summary 로 변경 내용을 확인한다.
3. **Review deployments** → `production` 체크 → **Approve and deploy**
4. `apply` 가 끝나고 1~2분 뒤 서버 설치가 끝난다.

GitHub 모바일 앱에서도 승인할 수 있다.

## 6. VPN 접속 설정 받기

브라우저의 AWS 콘솔에서 한다.

1. AWS 콘솔 → **EC2** → 인스턴스 `hvpn-ec2-wireguard` 선택 → **연결** → **Session Manager** → **연결**
2. 열린 브라우저 터미널에 입력한다.

   휴대폰: QR 코드를 띄워서 스캔한다.
   ```bash
   sudo qrencode -t ansiutf8 < /etc/wireguard/clients/client1.conf
   ```
   PC: 내용을 복사해서 `.conf` 파일로 저장한다.
   ```bash
   sudo cat /etc/wireguard/clients/client1.conf
   ```
3. WireGuard 앱 ([다운로드](https://www.wireguard.com/install/)) 에서 QR 스캔 또는 파일 가져오기 → 연결

파일이 없으면 설치가 아직 안 끝난 것이다. 잠시 뒤 다시 확인한다 (설치 로그: `sudo tail /var/log/user-data.log`).

## 삭제

(작성 예정: Actions 에서 버튼으로 삭제)

## 주의

- 저장소가 public 이면 Actions 로그와 `plan.log` 를 누구나 볼 수 있다. VPN 키는 서버 안에서만 만들어지고 로그에 나오지 않지만, AWS 계정 ID 와 리소스 구성은 보인다.
- 서버 설정이 바뀌는 배포를 하면 서버가 다시 만들어지고 VPN 키도 바뀐다. [6](#6-vpn-접속-설정-받기) 을 다시 한다. 고정 IP 는 유지된다.
- 다른 사람이 내 fork 에 Pull Request 를 보내도 AWS 에 접근할 수 없다 (`main` 과 승인 단계에서만 역할을 쓸 수 있음).
