locals {
  path = read_terragrunt_config("${get_terragrunt_dir()}/conf.hcl").locals.path

  parameter = {
    server-private-key = {
      name        = "${local.path}/SERVER/PRIVATE-KEY"
      description = "WireGuard server private key (all regions)"
      type        = "SecureString"
      retain      = true
      generate    = true
      # WireGuard 개인키 = 32바이트 base64
      generate_encoding = "base64sha256"
      write_only        = true
    }

    # 값은 apply 뒤 훅이 개인키에서 계산해 덮어쓴다
    server-public-key = {
      name        = "${local.path}/SERVER/PUBLIC-KEY"
      description = "WireGuard server public key (all regions)"
      type        = "String"
      value       = "UNSET"
      retain      = true
    }
  }
}
