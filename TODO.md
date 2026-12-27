# TODO: 노드 동적 제어 (admin-cli → Lambda)

리전 노드를 terraform apply / destroy 없이 admin-cli 로 켜고 끈다. 지금은 리전 폴더 stack `egress` + apply 로만 노드가 생기고, 지울 때마다 DNS 레코드 NXDOMAIN 캐시 문제가 있다.

## 목표

- 노드 켜기 / 끄기 1~2분, terraform 없이
- 꺼져 있는 동안 비용 0
- 클라이언트 설정은 한 번 받으면 노드를 껐다 켜도 그대로
- 노드가 실제로 WireGuard 를 서비스 중인지 CLI 가 즉시 안다

## 역할

| 담당 | 하는 일 | 비용 |
|---|---|---|
| Terraform | 리전 기반: VPC / 서브넷 / IGW / SG / IAM / 시작 템플릿 / ASG (대수 0), 리전별 종료 이벤트 규칙, Lambda 자체 | 무료 |
| Lambda (메인 리전) | EIP 할당 / 반납, Cloudflare A 레코드, ASG 대수 0 ↔ 1, 감시 | 무료 티어 |
| 노드 | WireGuard 기동, EIP 연결, 자기 상태 기록 (STATUS / heartbeat) | 켜진 동안만 |
| admin-cli | Lambda 호출, peer 관리, 상태 읽기 / 판정 | - |

## 데이터

| 데이터 | 쓰는 쪽 | 위치 |
|---|---|---|
| 기반이 깔린 리전 목록, 리전별 정적 설정 (ASG 이름, EIP 이름, 엔드포인트 이름) | Terraform | SSM `CP/...` |
| 노드 상태 `{status, instance_id, public_ip, wg_started_at, heartbeat}` | 노드 (정상 종료 / 이상 종료는 Lambda) | SSM `DP/NODES/<리전>/STATUS` |
| 실제 리소스 (EIP 유무, ASG 대수, 인스턴스) | AWS | 저장 안 함, 매번 조회 |

- Lambda 가 만드는 EIP 태그: `Name` (userdata 가 찾는 이름, 지금 그대로), `Project`, `Environment`, `ManagedBy = Application`, `CreatedBy = <함수 이름>`, `NodeId`
- IAM: EIP 생성은 `aws:RequestTag`, 반납 / 연결은 `ec2:ResourceTag/ManagedBy` = `Application` 조건으로 제한
- Cloudflare 레코드는 이름 규칙(`<숏코드>-001.<도메인>`)으로 식별, comment 에 `managed-by-lambda`

## 시나리오

### 노드 켜기 `hvpn-admin node up --region <리전>`

1. Lambda: 기반 리전 목록에 없으면 거절 ("리전 추가 먼저")
2. 태그로 EIP 조회, 없으면 할당
3. Cloudflare A 레코드를 EIP 로 갱신 (지우지 않고 값만 바꾼다)
4. ASG 대수 1. 이미 1 이면 아무것도 안 함 (멱등)
5. 노드 부팅: 수명 주기 훅 `Pending:Wait` → WireGuard 기동 → EIP 연결 → 자체 점검 → STATUS `up` + 첫 heartbeat → 훅 완료 → `InService`

### 노드 끄기 `hvpn-admin node down --region <리전>`

1. Lambda: ASG 대수 0
2. 노드 정상 종료: `ExecStop` 이 STATUS `down`
3. 종료 이벤트 (아래) 에서 EIP 반납. Lambda 가 종료를 기다리지 않는다

### 기기 추가 `hvpn-admin peer add --region <리전>`

1. 기반 리전 목록에 없으면 실패
2. STATUS 읽기: `up` 이고 heartbeat 3분 안이 아니면 실패 ("node up 먼저"). `--offline` 이면 건너뛰고 등록만
3. SSM 등록 → 떠 있으면 push
4. 엔드포인트는 DNS 이름이라 노드를 껐다 켜도 설정을 다시 받지 않는다

### 노드가 그냥 죽음 (손으로 삭제, 장애)

1. EventBridge (노드 리전마다): EC2 상태 변경 `terminated` → 메인 리전 Lambda
2. Lambda: STATUS `down`, ASG 대수가 0 이면 EIP 반납
3. 이벤트를 놓쳐도 heartbeat 나이로 판정되어 CLI 는 꺼진 것으로 본다 (최대 3분 지연)

### 감시 (EventBridge Scheduler, 5분마다)

- 기반 리전만 조회 (35개 전부 아님)
- 대수 0 인데 남은 `ManagedBy = Application` EIP → 반납 (월 $3.6 / 개 누수 방지)
- STATUS `up` 인데 heartbeat 오래됨 → `down` 으로 정리
- 비용: 월 8,640 회, 약 5,400 GB-초 → 무료 한도의 1~2%. 로그 그룹 보존 기간 지정 (예: 7일)

### 리전 추가 (기반이 없는 리전)

- SSM 리전 목록에 추가 → CI apply (`gh workflow run`) → 기반 생성 후 node up
- opt-in 리전은 account-region 유닛이 켜므로 시간이 더 걸린다
- 켜기 기준이 stack `egress` → SSM 으로 바뀌면 CLAUDE.md / README.md / DEVELOP.md 규칙 수정

### 매일 밤 끄기

- `destroy-node-nightly` 의 terragrunt destroy 대신 Lambda `down --all` (EventBridge 스케줄). VPC 등 기반은 무료라 남긴다

## 정한 것

- 리전당 노드 0 또는 1. 늘리지 않는다 (EIP 짝짓기, 클라이언트 엔드포인트 고정, 터널 주소 충돌)
- ASG 는 Terraform 이 미리 대수 0 으로 만든다. `desired_capacity` 는 `ignore_changes`
- Lambda 가 ASG / 시작 템플릿을 만들지 않는다 (Terraform 중복)
- 상태 확인에 SSM Run Command 는 쓰지 않는다 (2~5초). `node status --deep` 같은 진단에만
- Lambda 동시 실행 1 (같은 리전 up 중복 → EIP 두 개 방지, 잠금 불필요)
- DynamoDB 는 이력 / 사용 시간 기록이 필요해질 때

## 순서

1. vpn-node 를 vpn-network (기반) / vpn-node (시작 템플릿 / ASG / EIP) 로 분리
2. ASG 대수를 입력으로 (기본 0 / 1), `ignore_changes`
3. 노드 STATUS / heartbeat (userdata + systemd 타이머, 노드 IAM 에 자기 경로 `ssm:PutParameter`), 수명 주기 훅
4. EIP / DNS 레코드를 terraform 에서 빼고 Lambda 유닛 추가 (up / down / status), 종료 이벤트 규칙
5. admin-cli `node up / down / status / list`, `peer add` 상태 확인
6. 감시 스케줄, nightly 를 Lambda 로
7. 리전 추가를 SSM 목록 + CI apply 로

## 열린 질문

- STATUS 를 SSM 파라미터 하나 (JSON) 로 둘지, 필드별로 나눌지
- Lambda 를 admin-cli 와 같은 패키지(코드 공유)로 둘지
- 꺼져 있을 때 A 레코드를 예전 IP 로 둘지, TEST-NET 주소로 바꿀지
