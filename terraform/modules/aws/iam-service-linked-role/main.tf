resource "aws_iam_service_linked_role" "this" {
  for_each = var.roles

  aws_service_name = each.value.aws_service_name
  custom_suffix    = each.value.custom_suffix
  description      = each.value.description

  tags = each.value.tags
}
