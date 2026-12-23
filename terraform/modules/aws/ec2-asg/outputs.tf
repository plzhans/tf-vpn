output "groups" {
  description = "key → { name, arn, launch_template_id, role_name, role_arn, instance_profile_name }"
  value = { for k, v in aws_autoscaling_group.this : k => {
    name                  = v.name
    arn                   = v.arn
    launch_template_id    = aws_launch_template.this[k].id
    role_name             = aws_iam_instance_profile.this[k].role
    role_arn              = try(aws_iam_role.this[k].arn, var.groups[k].iam.role_arn)
    instance_profile_name = aws_iam_instance_profile.this[k].name
  } }
}
