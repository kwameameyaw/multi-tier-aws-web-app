data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name      = "${var.project_name}-${var.environment}"
  azs       = slice(data.aws_availability_zones.available.names, 0, var.az_count)
  nat_count = var.single_nat_gateway ? 1 : var.az_count
}
