locals {
  count   = var.enabled ? 1 : 0
  azs     = flatten(data.aws_availability_zones.this[*].names)
  offered = flatten(data.aws_ec2_instance_type_offerings.this[*].locations)
  names   = sort(var.instance_type == null ? local.azs : setintersection(local.azs, local.offered))
}

data "aws_availability_zones" "this" {
  count = local.count

  state = var.state

  filter {
    name   = "zone-type"
    values = var.zone_types
  }
}

data "aws_ec2_instance_type_offerings" "this" {
  count = var.enabled && var.instance_type != null ? 1 : 0

  location_type = "availability-zone"

  filter {
    name   = "instance-type"
    values = [var.instance_type]
  }
}
