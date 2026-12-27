output "asg_name" {
  value = one(aws_autoscaling_group.this[*].name)
}

output "role_name" {
  value = one(aws_iam_role.this[*].name)
}

output "log_group_name" {
  value = one(aws_cloudwatch_log_group.this[*].name)
}
