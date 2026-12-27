resource "aws_kms_key" "this" {
  for_each = var.keys

  description             = each.value.description
  policy                  = each.value.policy
  enable_key_rotation     = each.value.enable_key_rotation
  deletion_window_in_days = each.value.deletion_window_in_days

  tags = merge(var.tags, { Name = each.value.name })
}

resource "aws_kms_alias" "this" {
  for_each = var.keys

  name          = "alias/${each.value.name}"
  target_key_id = aws_kms_key.this[each.key].key_id
}
