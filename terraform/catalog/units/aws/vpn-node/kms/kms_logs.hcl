locals {
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals

  keys = {
    LOGS = {
      name        = "${values.name_prefix}-KMS-${values.name_suffix}-LOGS"
      description = "CloudWatch Logs ${values.name_suffix}"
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
            Principal = { Service = "logs.${values.provider_region}.amazonaws.com" }
            Action    = ["kms:Encrypt*", "kms:Decrypt*", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:Describe*"]
            Resource  = "*"
            Condition = {
              ArnLike = { "kms:EncryptionContext:aws:logs:arn" = "arn:aws:logs:${values.provider_region}:${local.account.aws_account_id}:log-group:/${values.name_prefix}/*" }
            }
          },
        ]
      })
    }
  }
}
