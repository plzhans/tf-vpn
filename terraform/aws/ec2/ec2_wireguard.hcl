locals {
  env_vars = read_terragrunt_config(find_in_parent_folders("env.hcl"))
  prefix   = local.env_vars.locals.prefix

  # WireGuard 설정 (userdata 템플릿 변수. sg/sg_wireguard.hcl 도 port 를 여기서 읽는다)
  wireguard_conf = {
    port         = 51820
    tunnel_cidr  = "10.8.0.0/24" # VPN 내부 대역 (서버 = .1, 자동 생성 클라이언트 = .2 부터)
    client_count = 1             # 서버에서 키와 설정을 자동 생성할 클라이언트 수
    client_dns   = "1.1.1.1"

    # 클라이언트가 VPN 으로 보낼 대역 (0.0.0.0/0 = 전체 트래픽)
    client_allowed_ips = "0.0.0.0/0"

    # 직접 키를 만든 클라이언트 (공개키만 등록). 자동 생성 대역과 안 겹치게
    # peers = [{ name = "phone", public_key = "xxxx=", address = "10.8.0.100" }]
    peers = []
  }

  ec2 = {
    wireguard = {
      name = "${local.prefix}-ec2-wireguard"

      # 다른 유닛의 key
      subnet_key           = "vpn-public-a" # subnet/subnet_*.hcl
      sg_keys              = ["wireguard"]  # sg/sg_*.hcl
      instance_profile_key = "wireguard"    # iam/iam_*.hcl 의 instance_profile
      eip_key              = "wireguard"    # eip/eip_*.hcl

      instance_type     = "t4g.nano" # 가장 저렴한 인스턴스 (arm64)
      ami_ssm_parameter = "/aws/service/canonical/ubuntu/server/24.04/stable/current/arm64/hvm/ebs-gp3/ami-id"
      key_name          = null # SSH 키페어 (기본 비활성)

      # templates/ 아래 파일. 변수에 public_ip(EIP) 가 자동으로 추가된다
      user_data_template = "wireguard.sh.tftpl"
      user_data_vars     = local.wireguard_conf
    }
  }
}
