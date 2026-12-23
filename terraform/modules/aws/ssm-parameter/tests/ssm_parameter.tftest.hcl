mock_provider "aws" {}

variables {
  parameters = {
    plain = { name = "/t/plain", value = "a" }
    kept  = { name = "/t/kept", value = "UNSET", retain = true }
    key   = { name = "/t/key", type = "SecureString", value = "UNSET", retain = true, write_only = true }
    gen   = { name = "/t/gen", type = "SecureString", generate = true, retain = true, write_only = true }
  }
}

run "split_by_retain" {
  command = plan

  assert {
    condition     = toset(keys(aws_ssm_parameter.this)) == toset(["plain"])
    error_message = "retain 없는 항목만 일반 블록"
  }
  assert {
    condition     = toset(keys(aws_ssm_parameter.retained)) == toset(["kept", "key", "gen"])
    error_message = "retain = true 항목은 retained 블록"
  }
  assert {
    condition     = toset(keys(output.parameters)) == toset(["kept", "key", "gen", "plain"])
    error_message = "output 은 두 블록을 합친다"
  }
}

run "write_only_keeps_value_out_of_state" {
  command = plan

  assert {
    condition     = aws_ssm_parameter.retained["key"].value_wo_version == 1
    error_message = "write_only 는 value_wo 로 넣는다 (version 1)"
  }
  assert {
    condition     = aws_ssm_parameter.retained["kept"].value_wo_version == null
    error_message = "write_only 아니면 value_wo 를 쓰지 않는다"
  }
}

run "generate_writes_once" {
  command = plan

  assert {
    condition     = aws_ssm_parameter.retained["gen"].value_wo_version == 1
    error_message = "generate 는 value_wo 로 한 번만 넣는다"
  }
}

run "generate_without_write_only" {
  command = plan

  variables {
    parameters = { bad = { name = "/t/bad", generate = true, retain = true } }
  }

  expect_failures = [var.parameters]
}

run "generate_with_value" {
  command = plan

  variables {
    parameters = { bad = { name = "/t/bad", value = "x", generate = true, retain = true, write_only = true } }
  }

  expect_failures = [var.parameters]
}

run "write_only_without_retain" {
  command = plan

  variables {
    parameters = { bad = { name = "/t/bad", type = "SecureString", value = "x", write_only = true } }
  }

  expect_failures = [var.parameters]
}

run "invalid_type" {
  command = plan

  variables {
    parameters = { bad = { name = "/t/bad", type = "Secure", value = "x" } }
  }

  expect_failures = [var.parameters]
}
