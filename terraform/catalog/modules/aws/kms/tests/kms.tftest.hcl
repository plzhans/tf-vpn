mock_provider "aws" {}

run "empty" {
  command = plan

  assert {
    condition     = length(aws_kms_key.this) == 0 && length(aws_kms_alias.this) == 0 && length(output.key_arns) == 0
    error_message = "keys 가 비면 리소스 없음, output 은 빈 map"
  }
}

run "defaults" {
  command = plan

  variables {
    keys = { LOGS = { name = "T-KMS-LOGS" } }
  }

  assert {
    condition     = aws_kms_alias.this["LOGS"].name == "alias/T-KMS-LOGS" && aws_kms_key.this["LOGS"].tags.Name == "T-KMS-LOGS"
    error_message = "name 은 alias 와 Name 태그"
  }
  assert {
    condition     = aws_kms_key.this["LOGS"].enable_key_rotation && aws_kms_key.this["LOGS"].deletion_window_in_days == 30
    error_message = "기본은 자동 교체, 삭제 대기 30일"
  }
}
