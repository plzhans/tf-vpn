# RESOURCES

기본 설정으로 배포했을 때 생기는 AWS 리소스 목록이다.

- 기본 리전 / VPN 리전: 인도 뭄바이 (`ap-south-1`)
- 이름 앞부분 `HVPN-PRD` 는 `PREFIX`, `ENV` 값이다

## Common

| Type | Name |
|---|---|
| SSM parameter | `/HVPN-PRD/CP/WIREGUARD/SERVER/PRIVATE-KEY` |
| SSM parameter | `/HVPN-PRD/CP/WIREGUARD/SERVER/PUBLIC-KEY` |
| SSM parameter | `/HVPN-PRD/CP/WIREGUARD/CONFIG/REGIONS` |
| SSM parameter | `/HVPN-PRD/CP/WIREGUARD/CONFIG/DEFAULT-REGION` |
| SSM parameter | `/HVPN-PRD/CP/WIREGUARD/CONFIG/NODES/ap-south-1` |
| Budget | `HVPN-PRD-BUDGET-DAILY` |
| IAM service-linked role | `AWSServiceRoleForAutoScaling` |
| VPC | `HVPN-PRD-VPC` |
| Subnet | `HVPN-PRD-SBN-PUBLIC-A` |
| Subnet | `HVPN-PRD-SBN-PUBLIC-B` |
| Internet gateway | `HVPN-PRD-IGW` |
| Route table | `HVPN-PRD-RTB-PUBLIC` |
| Security group | `HVPN-PRD-SG-DEFAULT-UNUSED` |

## vpn-network (ap-south-1, 뭄바이)

| Type | Name |
|---|---|
| VPC CIDR (기본 VPC 보조 대역) | `10.64.31.0/24` |
| Subnet | `HVPN-PRD-SBN-EGRESS-APS1-PUBLIC-A` (AZ 마다, `-B`, `-C`) |
| Route table | `HVPN-PRD-RTB-EGRESS-APS1-PUBLIC` |
| Security group | `HVPN-PRD-SG-EGRESS-APS1` |
| Security group rule | `HVPN-PRD-SG-EGRESS-APS1-IN-UDP-51820` |
| Security group rule | `HVPN-PRD-SG-EGRESS-APS1-OUT-ALL` |

기본 리전이 아닌 VPN 리전은 전용 VPC 를 만든다: `HVPN-PRD-VPC-EGRESS-<숏코드>`, `HVPN-PRD-IGW-EGRESS-<숏코드>`, `HVPN-PRD-SG-EGRESS-<숏코드>-DEFAULT-UNUSED` 가 더 생긴다. opt-in 리전(하이데라바드 등)이면 Account region (opt-in 켜기) 도 생긴다.

## vpn-node (ap-south-1, 뭄바이, `egress.enabled = true`)

| Type | Name |
|---|---|
| IAM role | `HVPN-PRD-EC2-EGRESS-APS1-001-ROLE` |
| IAM instance profile | `HVPN-PRD-EC2-EGRESS-APS1-001-PROFILE` |
| Launch template | `HVPN-PRD-EC2-EGRESS-APS1-001-LT` |
| Auto Scaling group | `HVPN-PRD-EC2-EGRESS-APS1-001-ASG` |
| EC2 instance (ASG 가 띄움) | `HVPN-PRD-EC2-EGRESS-APS1-001` |
| EBS volume | `HVPN-PRD-EBS-EGRESS-APS1-001-ROOT` |
| Elastic IP | `HVPN-PRD-EIP-EGRESS-APS1-001` |

## Cloudflare (VPN_NODE_DOMAIN 설정 시)

| Type | Name |
|---|---|
| DNS A record | `aps1-001.<VPN_NODE_DOMAIN>` |

## Terraform state

| Type | Name |
|---|---|
| S3 bucket | `hvpn-prd-tfstate-<ACCOUNT_ID>-apne2` |
