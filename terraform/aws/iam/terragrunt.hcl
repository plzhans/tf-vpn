include "com_vars" { path = find_in_parent_folders("com.hcl") }
include "env_vars" { path = find_in_parent_folders("env.hcl") }

locals {
  # 이 디렉토리의 iam_*.hcl 파일을 모두 수집
  iam_files = [
    for file in fileset(get_terragrunt_dir(), "iam_*.hcl") :
    read_terragrunt_config("${get_terragrunt_dir()}/${file}").locals
  ]

  roles             = merge({}, [for f in local.iam_files : try(f.role, {})]...)
  instance_profiles = merge({}, [for f in local.iam_files : try(f.instance_profile, {})]...)
}

inputs = {
  roles             = local.roles
  instance_profiles = local.instance_profiles
}
