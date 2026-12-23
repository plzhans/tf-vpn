locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))

  conf        = read_terragrunt_config("${local.root_dir}/vpn-node/node_config.hcl").locals
  node_region = basename(get_original_terragrunt_dir())
  node        = local.conf.regions[local.node_region]

  cloudwatch = local.conf.cloudwatch.enabled ? {
    (local.conf.node_key) = {
      name              = local.conf.cloudwatch.log_group_name
      retention_in_days = local.conf.cloudwatch.retention_days
    }
  } : {}
}
