output "eips" {
  description = "key → { allocation_id, public_ip, instance_id, network_interface_id }"
  value = { for k, v in aws_eip.this : k => {
    allocation_id        = v.allocation_id
    public_ip            = v.public_ip
    instance_id          = v.instance
    network_interface_id = v.network_interface
  } }
}
