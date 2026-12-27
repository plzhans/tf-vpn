include "root" { path = find_in_parent_folders("root.hcl") }
include "aws" { path = find_in_parent_folders("aws.hcl") }

terraform {
  source = "${find_in_parent_folders("catalog/modules")}//aws/availability-zones"
}

inputs = {
  enabled = values.enabled
  # ASG 가 자리 있는 AZ 에 띄우게 노드 타입을 파는 AZ 전부
  instance_type = values.instance_type
}
