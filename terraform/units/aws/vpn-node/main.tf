module "cloudwatch" {
  source = "../../../../../../../modules/aws/cloudwatch"

  log_groups = var.cloudwatch
}

module "eip" {
  source = "../../../../../../../modules/aws/eip"

  eips = var.eip
}

module "ec2_asg" {
  source = "../../../../../../../modules/aws/ec2-asg"

  groups = var.ec2_asg
}
