# Gateway endpoints are free (no hourly and no data processing charge) and keep S3 / DynamoDB traffic off the NAT instance,
# so they are always created. They are attached to both route tables: private (via NAT) and public.
locals {
  gateway_endpoint_services = toset(["s3", "dynamodb"])
  gateway_endpoint_route_tables = {
    private = aws_route_table.nat.id
    public  = aws_vpc.main.default_route_table_id
  }
  # service x route table
  gateway_endpoint_associations = {
    for pair in setproduct(local.gateway_endpoint_services, keys(local.gateway_endpoint_route_tables)) :
    "${pair[0]}-${pair[1]}" => { service = pair[0], route_table_id = local.gateway_endpoint_route_tables[pair[1]] }
  }
}

resource "aws_vpc_endpoint" "gateway" {
  for_each = local.gateway_endpoint_services

  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.${each.key}"
  vpc_endpoint_type = "Gateway"

  tags = {
    Name = "${local.prefix}-${each.key}"
  }
}

resource "aws_vpc_endpoint_route_table_association" "gateway" {
  for_each = local.gateway_endpoint_associations

  route_table_id  = each.value.route_table_id
  vpc_endpoint_id = aws_vpc_endpoint.gateway[each.value.service].id
}
