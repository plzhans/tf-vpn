mock_provider "aws" {}

run "network_interface" {
  command = plan

  variables {
    eips = { node = { name = "T-EIP", network_interface_id = "eni-1" } }
  }

  assert {
    condition     = aws_eip.this["node"].network_interface == "eni-1"
    error_message = "ENI 에 붙인다"
  }
}

run "both_targets" {
  command = plan

  variables {
    eips = { node = { name = "T-EIP", instance_id = "i-1", network_interface_id = "eni-1" } }
  }

  expect_failures = [var.eips]
}
