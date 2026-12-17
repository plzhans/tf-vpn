output "instances" {
  description = "key → { id, arn, private_ip, role_name, role_arn, instance_profile_name }"
  value = { for k, v in aws_instance.this : k => {
    id                    = v.id
    arn                   = v.arn
    private_ip            = v.private_ip
    role_name             = aws_iam_instance_profile.this[k].role
    role_arn              = try(aws_iam_role.this[k].arn, var.instances[k].iam.role_arn)
    instance_profile_name = aws_iam_instance_profile.this[k].name
  } }
}
