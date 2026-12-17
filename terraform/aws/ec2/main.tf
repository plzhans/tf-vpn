module "ec2" {
  source   = "../../modules/aws/ec2-instance"
  for_each = var.ec2s

  name                 = each.value.name
  ami_id               = each.value.ami_id
  ami_ssm_parameter    = each.value.ami_ssm_parameter
  instance_type        = each.value.instance_type
  subnet_id            = each.value.subnet_id
  security_group_ids   = each.value.security_group_ids
  key_name             = each.value.key_name
  iam_instance_profile = each.value.iam_instance_profile
  root_volume_size     = each.value.root_volume_size
  user_data            = each.value.user_data
  tags                 = each.value.tags
}

module "eip_association" {
  source   = "../../modules/aws/eip-association"
  for_each = var.eip_associations

  instance_id   = module.ec2[each.value.ec2_key].id
  allocation_id = each.value.allocation_id
}
