# ---------------------------------------------------------
# 값을 처음 한 번만 넣고 계속 유지하는 SSM 파라미터
#   - 이후 값 수정은 추적하지 않는다 (노드 / 사람이 바꿔도 Terraform 이 되돌리지 않는다)
#   - 삭제 방지 (prevent_destroy). 지우려면 이 블록을 고치거나 state 에서 빼고 직접 지운다
#   - write_only = true 면 값을 write-only(value_wo) 로 넣어 state 에 남기지 않는다 (SecureString 용)
#   ※ lifecycle 은 변수로 켜고 끌 수 없어서 이 동작을 모듈 이름으로 고정한다
# ---------------------------------------------------------
resource "aws_ssm_parameter" "this" {
  for_each = var.parameters

  name        = each.value.name
  description = each.value.description
  type        = each.value.type

  value            = each.value.write_only ? null : each.value.initial_value
  value_wo         = each.value.write_only ? each.value.initial_value : null
  value_wo_version = each.value.write_only ? 1 : null

  tags = merge(var.tags, each.value.tags)

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [value]
  }
}
