locals {
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  # 메인 리전 로그 그룹은 Flow Logs 뿐이라, 꺼져 있으면 키 값(월 $1)을 내지 않는다
  keys = { for k, v in local.all : k => v if local.env.logs_cmk_enabled && local.env.vpc_flow_logs_enabled }

  all = {
    LOGS = {
      name        = "${local.env.name_prefix}-KMS-LOGS"
      description = "CloudWatch Logs ${local.env.name_prefix}"
      # 삭제 대기 중에는 과금 없음
      deletion_window_in_days = 7
      policy = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Sid       = "Account"
            Effect    = "Allow"
            Principal = { AWS = "arn:aws:iam::${local.account.aws_account_id}:root" }
            Action    = "kms:*"
            Resource  = "*"
          },
          {
            Sid       = "CloudWatchLogs"
            Effect    = "Allow"
            Principal = { Service = "logs.${local.env.aws_main_region}.amazonaws.com" }
            Action    = ["kms:Encrypt*", "kms:Decrypt*", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:Describe*"]
            Resource  = "*"
            Condition = {
              ArnLike = { "kms:EncryptionContext:aws:logs:arn" = "arn:aws:logs:${local.env.aws_main_region}:${local.account.aws_account_id}:log-group:/${local.env.name_prefix}/*" }
            }
          },
        ]
      })
    }
  }
}
