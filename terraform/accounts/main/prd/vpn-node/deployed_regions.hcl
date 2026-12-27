locals {
  env     = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  regions = read_terragrunt_config(find_in_parent_folders("regions.hcl")).locals.aws_regions

  # vpn-node-marker 유닛이 리전 유닛 apply 가 끝난 뒤 쓰고 지운다
  marker_path = "/${local.env.name_prefix}/CP/REGIONS"

  # validate / lock / scan 은 자격 증명이 없어 기록을 안 읽는다 (env.hcl 리전만)
  offline = get_env("DEPENDENCY_OUTPUTS_SKIP", "false") == "true"
  marker_names = run_cmd("--terragrunt-quiet", "sh", "-c", local.offline ? "true" : join(" ", [
    "aws ssm get-parameters-by-path",
    "--region ${local.env.aws_main_region}",
    "--path ${local.marker_path}",
    "--query 'Parameters[].Name' --output text",
  ]))
  marked = [for m in regexall("${local.marker_path}/([a-z0-9-]+)", local.marker_names) : m[0]]

  # env.hcl 에 있는 리전 + env.hcl 에서 빠졌지만 아직 리소스가 남은 리전 (apply 가 지운다)
  stack_regions = { for r, v in local.regions : r => v if contains(keys(local.env.vpn.regions), r) || contains(local.marked, r) }
}
