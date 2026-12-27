# 함수 계약 (환경 변수, 권한, 이벤트) = lambdas/functions/node_deregister/README.md
locals {
  account = read_terragrunt_config(find_in_parent_folders("account.hcl")).locals

  # IAM 이름에도 쓴다 (글로벌이라 숏코드 필요)
  function_name = "${values.name_prefix}-LMD-${values.name_suffix}"
  endpoint_arn  = "arn:aws:ssm:${values.parameter_region}:${local.account.aws_account_id}:parameter${values.endpoint_path}"

  # make lambda-build (CI 는 plan / apply 전에) 가 만든다. validate 는 zip 없이 된다
  package_path = "${get_repo_root()}/lambdas/dist/node_deregister/fn_node_deregister.zip"
  # 빌드 (scripts/build.sh) 와 같은 파일
  python_version = trimspace(file("${get_repo_root()}/lambdas/functions/node_deregister/.python-version"))

  lambda = {
    function_name    = local.function_name
    description      = "Removes stopped / terminated VPN nodes from ${values.endpoint_path}"
    role_name        = "${local.function_name}-ROLE"
    role_description = "Lambda ${local.function_name}"
    policy_name      = "NODE-DEREGISTER"
    filename         = local.package_path
    source_code_hash = fileexists(local.package_path) ? filebase64sha256(local.package_path) : null
    runtime          = "python${local.python_version}"
    # scripts/build.sh 플랫폼과 같게
    architecture = "arm64"
    memory_size  = 128
    timeout      = 15

    environment_variables = {
      ENDPOINT_PATH           = values.endpoint_path
      PARAMETER_REGION        = values.parameter_region
      POWERTOOLS_SERVICE_NAME = "node_deregister"
    }

    policy_statements = [{
      actions   = ["ssm:DeleteParameter"]
      resources = ["${local.endpoint_arn}/*"]
    }]
  }
}
