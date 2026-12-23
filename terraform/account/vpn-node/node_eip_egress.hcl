locals {
  root_dir = dirname(find_in_parent_folders("env.hcl"))

  conf        = read_terragrunt_config("${local.root_dir}/vpn-node/node_config.hcl").locals
  node_region = basename(get_original_terragrunt_dir())
  node        = local.conf.regions[local.node_region]

  eip = {
    # userdata 가 이 이름으로 찾아 붙인다 (node_ec2_egress.hcl eip_name)
    (local.conf.node_key) = { name = "${local.conf.name_prefix}-EIP-${local.conf.node_key}-${local.node.node_id}" }
  }
}
