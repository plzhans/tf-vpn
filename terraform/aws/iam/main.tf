module "iam_role" {
  source   = "../../modules/aws/iam-role"
  for_each = var.roles

  name                 = each.value.name
  description          = each.value.description
  assume_role_services = each.value.assume_role_services
  managed_policy_arns  = each.value.managed_policy_arns
  tags                 = each.value.tags
}

module "iam_instance_profile" {
  source   = "../../modules/aws/iam-instance-profile"
  for_each = var.instance_profiles

  name = each.value.name
  role = module.iam_role[each.value.role_key].name
  tags = each.value.tags
}
