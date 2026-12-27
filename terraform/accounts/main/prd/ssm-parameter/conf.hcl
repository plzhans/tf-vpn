locals {
  env = read_terragrunt_config(find_in_parent_folders("env.hcl")).locals

  # hvpn-admin 이 만드는 경로
  #   HOSTS/<리전>/<host>
  #   CLIENTS/<user>/<device>/PRIVATE-KEY
  #   PEERS/<리전>/<user>/<device> (노드가 읽음)
  path = "/${local.env.name_prefix}/CP/WIREGUARD"
}
