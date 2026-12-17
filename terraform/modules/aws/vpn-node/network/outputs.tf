# 라우트 테이블 연결 후에 값을 내보낸다
#   → instance 가 이 값을 쓰면 인터넷 라우트가 생긴 뒤에 EC2 가 뜬다 (userdata 의 apt-get)
output "networks" {
  description = "key → { vpc_id, vpc_cidr, subnet_id }"
  value = { for k, n in var.networks : k => {
    vpc_id    = local.vpc_id[k]
    vpc_cidr  = local.vpc_cidr[k]
    subnet_id = local.subnet_id[k]
  } }
  depends_on = [module.rtb]
}
