output "subnets" {
  description = "key → { id, cidr_block, availability_zone }"
  value = { for k, v in aws_subnet.this : k => {
    id                = v.id
    cidr_block        = v.cidr_block
    availability_zone = v.availability_zone
  } }
}
