mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["ap-south-1c", "ap-south-1a", "ap-south-1b"] }
  }
  mock_data "aws_ec2_instance_type_offerings" {
    defaults = { locations = ["ap-south-1c", "ap-south-1a", "ap-south-1-del-1a"] }
  }
}

run "all" {
  command = plan

  assert {
    condition     = join(",", output.names) == "ap-south-1a,ap-south-1b,ap-south-1c" && length(data.aws_ec2_instance_type_offerings.this) == 0
    error_message = "타입이 없으면 AZ 전부 (정렬), 판매 조회 없음"
  }
}

run "instance_type" {
  command = plan

  variables {
    instance_type = "t4g.nano"
  }

  assert {
    condition     = join(",", output.names) == "ap-south-1a,ap-south-1c"
    error_message = "타입을 파는 AZ 만 (로컬 존 제외)"
  }
}

run "disabled" {
  command = plan

  variables {
    enabled       = false
    instance_type = "t4g.nano"
  }

  assert {
    condition     = length(output.names) == 0 && length(data.aws_availability_zones.this) == 0 && length(data.aws_ec2_instance_type_offerings.this) == 0
    error_message = "꺼지면 조회 없음"
  }
}
