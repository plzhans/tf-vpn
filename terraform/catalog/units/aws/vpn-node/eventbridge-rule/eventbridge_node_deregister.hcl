locals {
  eventbridge_rule = {
    name        = "${values.name_prefix}-LMD-${values.name_suffix}-RULE"
    description = "EC2 instances stopping / terminating in this region"

    event_pattern = {
      source        = ["aws.ec2"]
      "detail-type" = ["EC2 Instance State-change Notification"]
      detail        = { state = values.instance_states }
    }
  }
}
