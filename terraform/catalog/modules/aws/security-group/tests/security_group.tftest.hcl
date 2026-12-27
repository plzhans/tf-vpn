mock_provider "aws" {}

variables {
  name   = "T-SG"
  vpc_id = "vpc-1"
  ingress_rules = {
    IN-UDP-51820 = { ip_protocol = "udp", from_port = 51820, to_port = 51820, cidr_ipv4 = "0.0.0.0/0" }
  }
  egress_rules = {
    all = { ip_protocol = "-1", cidr_ipv4 = "0.0.0.0/0", name = "T-SG-OUT-ALL" }
  }
}

run "rules" {
  command = plan

  assert {
    condition     = aws_security_group.this[0].name == "T-SG" && aws_vpc_security_group_ingress_rule.this["IN-UDP-51820"].tags.Name == "T-SG-IN-UDP-51820"
    error_message = "규칙 Name 기본값 <name>-<key>"
  }

  assert {
    condition     = aws_vpc_security_group_egress_rule.this["all"].tags.Name == "T-SG-OUT-ALL"
    error_message = "규칙 Name 을 주면 그대로"
  }
}

run "disabled" {
  command = plan

  variables {
    enabled = false
  }

  assert {
    condition     = length(aws_security_group.this) == 0 && length(aws_vpc_security_group_ingress_rule.this) == 0
    error_message = "끄면 아무것도 없다"
  }
}
