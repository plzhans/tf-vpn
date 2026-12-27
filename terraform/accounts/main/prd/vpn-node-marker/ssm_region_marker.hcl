locals {
  env      = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals
  deployed = read_terragrunt_config("${dirname(find_in_parent_folders("env.hcl"))}/vpn-node/deployed_regions.hcl").locals

  parameter = { for r in keys(local.env.vpn.regions) : "region-${r}" => {
    name        = "${local.deployed.marker_path}/${r}"
    description = "VPN region deployed by terraform (vpn-node stack). Removed after its resources are gone"
    value       = "DEPLOYED"
  } }
}
