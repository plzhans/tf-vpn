mock_provider "aws" {}

variables {
  name = "T-VPC"
  cidr = "10.0.0.0/16"
  public_subnets = {
    a = { name = "T-SBN-A", cidr = "10.0.0.0/24", az = "ap-south-1a" }
    b = { name = "T-SBN-B", cidr = "10.0.1.0/24", az = "ap-south-1b" }
  }
}

run "new_vpc" {
  command = plan

  assert {
    condition     = length(aws_flow_log.this) == 0 && length(aws_cloudwatch_log_group.flow_log) == 0 && length(aws_iam_role.flow_log) == 0
    error_message = "Flow Logs 는 기본 끔"
  }
  assert {
    condition     = length(aws_vpc.this) == 1 && length(aws_internet_gateway.this) == 1 && length(aws_vpc_ipv4_cidr_block_association.this) == 0
    error_message = "새 VPC 면 VPC / IGW 를 만들고 보조 대역은 없다"
  }
  assert {
    condition     = aws_internet_gateway.this["this"].tags.Name == "T-VPC" && aws_route_table.public["this"].tags.Name == "T-VPC"
    error_message = "이름을 안 주면 name"
  }
  assert {
    condition     = length(aws_route_table_association.public) == 2 && aws_route.public_internet["this"].destination_cidr_block == "0.0.0.0/0"
    error_message = "서브넷마다 퍼블릭 라우트 테이블 연결, 기본 라우트 하나"
  }
}

run "default_subnet_name" {
  command = plan

  variables {
    public_subnets = { a = { cidr = "10.0.0.0/24", az = "ap-south-1a", map_public_ip_on_launch = true } }
  }

  assert {
    condition     = aws_subnet.public["a"].tags.Name == "T-VPC-public-a" && aws_subnet.public["a"].map_public_ip_on_launch
    error_message = "서브넷 이름을 안 주면 <name>-public-<key>"
  }
}

run "existing_vpc" {
  command = plan

  variables {
    cidr           = "10.65.0.0/24"
    vpc_id         = "vpc-1"
    igw_id         = "igw-1"
    public_subnets = { public = { name = "T-SBN", cidr = "10.65.0.0/24", az = "ap-south-1a" } }
  }

  assert {
    condition     = length(aws_vpc.this) == 0 && length(aws_internet_gateway.this) == 0 && length(aws_default_security_group.this) == 0
    error_message = "기존 VPC 면 VPC / IGW / 기본 SG 를 만들지 않는다"
  }
  assert {
    condition     = aws_vpc_ipv4_cidr_block_association.this["this"].cidr_block == "10.65.0.0/24" && aws_vpc_ipv4_cidr_block_association.this["this"].vpc_id == "vpc-1"
    error_message = "cidr 를 보조 대역으로 붙인다"
  }
  assert {
    condition     = aws_route.public_internet["this"].gateway_id == "igw-1"
    error_message = "기존 IGW 로 나간다"
  }
}

run "disabled" {
  command = plan

  variables {
    enabled  = false
    flow_log = { enabled = true }
  }

  assert {
    condition     = length(aws_vpc.this) == 0 && length(aws_subnet.public) == 0 && length(aws_flow_log.this) == 0 && length(aws_cloudwatch_log_group.flow_log) == 0
    error_message = "꺼지면 리소스 없음"
  }
}

run "flow_log" {
  command = plan

  variables {
    flow_log = { enabled = true }
  }

  assert {
    condition     = aws_flow_log.this["this"].traffic_type == "ALL" && aws_flow_log.this["this"].max_aggregation_interval == 600
    error_message = "기본은 전체 트래픽, 10분 단위"
  }
  assert {
    condition     = aws_cloudwatch_log_group.flow_log["this"].name == "/aws/vpc/T-VPC/flow-log" && aws_cloudwatch_log_group.flow_log["this"].retention_in_days == 1
    error_message = "이름을 안 주면 name 에서 만들고 보관은 1일"
  }
  assert {
    condition     = aws_iam_role.flow_log["this"].name == "T-VPC-flow-log-role"
    error_message = "역할 이름을 안 주면 <name>-flow-log-role"
  }
}

run "no_subnets" {
  command = plan

  variables {
    public_subnets = {}
  }

  assert {
    condition     = length(aws_route_table.public) == 0
    error_message = "서브넷이 없으면 라우트 테이블도 없다"
  }
}

run "vpc_without_igw" {
  command = plan

  variables {
    vpc_id = "vpc-1"
  }

  expect_failures = [var.igw_id]
}
