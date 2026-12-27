locals {
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals

  assume_role = merge([for arn in [local.account.terraform_role_arn] : { assume_role = { role_arn = arn } } if arn != ""]...)
}

remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = merge({
    bucket = local.account.state_bucket
    key    = "${path_relative_to_include()}/terraform.tfstate"
    region = local.account.state_region

    encrypt      = true
    use_lockfile = true

    # terragrunt 가 만드는 버킷이라 default_tags 가 안 붙는다
    disable_bucket_update = false
    s3_bucket_tags = {
      ManagedBy = "Terraform"
    }
  }, local.assume_role)
}
