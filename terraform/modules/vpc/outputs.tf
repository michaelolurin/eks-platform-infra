output "vpc_id" {
  value = aws_vpc.this.id
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "azs" {
  value = local.azs
}

output "nat_gateway_ids" {
  value = aws_nat_gateway.this[*].id
}

output "flow_log_group_name" {
  value = try(aws_cloudwatch_log_group.flow[0].name, null)
}
