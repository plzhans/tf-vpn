# RESOURCES

기본 설정으로 배포했을 때 생기는 AWS 리소스 목록이다.

- 메인 리전 / VPN 리전: 인도 뭄바이 (`ap-south-1`)
- 이름 앞부분 `HVPN-PRD` 는 [env.hcl](terraform/accounts/main/prd/env.hcl) `name_prefix` (`prefix`-`env`) 다. 계정 전역 (_global) 은 prefix 가 없다

## _global (계정 전역)

| Type | Name |
|---|---|
| Budget | `BUDGET-DAILY` |
| IAM service-linked role | `AWSServiceRoleForAutoScaling` |

## 메인 리전 (env.hcl `aws_main_region`, ap-south-1)

| Type | Name |
|---|---|
| SSM parameter | `/HVPN-PRD/CP/WIREGUARD/SERVER/PRIVATE-KEY` |
| SSM parameter | `/HVPN-PRD/CP/WIREGUARD/SERVER/PUBLIC-KEY` |
| SSM parameter | `/HVPN-PRD/CP/WIREGUARD/CONFIG/DEFAULT-REGION` |
| VPC (`10.0.0.0/16`) | `HVPN-PRD-VPC` |
| Subnet | `HVPN-PRD-SBN-PUBLIC-A` |
| Subnet | `HVPN-PRD-SBN-PUBLIC-B` |
| Internet gateway | `HVPN-PRD-IGW` |
| Route table | `HVPN-PRD-RTB-PUBLIC` |
| Security group | `HVPN-PRD-SG-DEFAULT-UNUSED` |

## vpn network (env.hcl `vpn.regions` 리전마다, 뭄바이)

| Type | Name |
|---|---|
| VPC (`10.64.21.0/24`) | `HVPN-PRD-VPC-EGRESS-APS1` |
| Subnet | `HVPN-PRD-SBN-EGRESS-APS1-PUBLIC-A` (노드 타입을 파는 AZ 마다, `-B`, `-C`) |
| Internet gateway | `HVPN-PRD-IGW-EGRESS-APS1` |
| Route table | `HVPN-PRD-RTB-EGRESS-APS1-PUBLIC` |
| Security group | `HVPN-PRD-SG-EGRESS-APS1-DEFAULT-UNUSED` |
| Security group | `HVPN-PRD-SG-EGRESS-APS1` |
| Security group rule | `HVPN-PRD-SG-EGRESS-APS1-IN-UDP-51820` |
| Security group rule | `HVPN-PRD-SG-EGRESS-APS1-OUT-ALL` |

opt-in 리전(하이데라바드 등)이면 Account region (opt-in 켜기) 도 생긴다.

## VPC Flow Logs (env.hcl `vpc_flow_logs.retention_days` 가 1 이상일 때만, 기본 0)

| Type | Name |
|---|---|
| Flow log (메인 리전 VPC) | `HVPN-PRD-VPC-FLOW-LOG` |
| IAM role | `HVPN-PRD-VPC-FLOW-LOG-ROLE` |
| CloudWatch log group | `/HVPN-PRD/VPC` |
| Flow log (VPN 리전마다) | `HVPN-PRD-VPC-EGRESS-APS1-FLOW-LOG` |
| IAM role | `HVPN-PRD-VPC-EGRESS-APS1-FLOW-LOG-ROLE` |
| CloudWatch log group | `/HVPN-PRD/VPC-EGRESS` |

## 로그 암호화 키 (env.hcl `logs_cmk_enabled = true` 일 때만, 기본 끔)

| Type | Name |
|---|---|
| KMS key + alias (VPN 리전마다) | `alias/HVPN-PRD-KMS-EGRESS-APS1-LOGS` |
| KMS key + alias (메인 리전, `vpc_flow_logs` 도 켤 때만) | `alias/HVPN-PRD-KMS-LOGS` |

## vpn node (리전마다, 뭄바이, `egress.enabled = true`)

| Type | Name |
|---|---|
| IAM role | `HVPN-PRD-EC2-EGRESS-APS1-ROLE` |
| IAM instance profile | `HVPN-PRD-EC2-EGRESS-APS1-PROFILE` |
| Launch template | `HVPN-PRD-EC2-EGRESS-APS1-LT` |
| Auto Scaling group | `HVPN-PRD-EC2-EGRESS-APS1-ASG` |
| EC2 instance (ASG 가 egress desired 대수만큼, 공인 IP 자동) | `HVPN-PRD-EC2-EGRESS-APS1-<인스턴스 ID 끝 8자리>` |
| EBS volume (노드 루트) | `HVPN-PRD-EBS-EGRESS-APS1-<인스턴스 ID 끝 8자리>-ROOT` |
| Network interface (노드) | `HVPN-PRD-ENI-EGRESS-APS1-<인스턴스 ID 끝 8자리>` |
| SSM parameter (메인 리전) | `/HVPN-PRD/CP/WIREGUARD/CONFIG/NODES/ap-south-1` |
| SSM parameter (메인 리전, 리전 배포 기록) | `/HVPN-PRD/CP/REGIONS/ap-south-1` |
| Lambda function (node_deregister) | `HVPN-PRD-LMD-NODE-DEREGISTER-APS1` |
| IAM role (Lambda) | `HVPN-PRD-LMD-NODE-DEREGISTER-APS1-ROLE` |
| EventBridge rule | `HVPN-PRD-LMD-NODE-DEREGISTER-APS1-RULE` |
| CloudWatch log group (Lambda) | `/HVPN-PRD/LMD-NODE-DEREGISTER` |

노드가 직접 쓰는 `/HVPN-PRD/CP/WIREGUARD/ENDPOINTS/ap-south-1/<인스턴스 ID>` (SSM, 메인 리전) 는 terraform 리소스가 아니다 (꺼질 때 Lambda 가 지운다).

## Terraform state

| Type | Name |
|---|---|
| S3 bucket (ap-northeast-2) | `hvpn-prd-tfstate-<ACCOUNT_ID>-apne2` |
