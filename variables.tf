variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short project name used as a prefix for resource names"
  type        = string
  default     = "three-tier"

  validation {
    condition     = length(var.project_name) <= 20 && can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "project_name must be <= 20 chars, lowercase letters, numbers and hyphens (ALB/TG names max out at 32)."
  }
}

variable "environment" {
  description = "Environment name (dev, staging, prod)"
  type        = string
  default     = "dev"
}

# ---------- Network ----------
variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "Number of Availability Zones to span (minimum 2 for HA and for the RDS subnet group)"
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2
    error_message = "az_count must be at least 2."
  }
}

variable "single_nat_gateway" {
  description = "true = one NAT gateway (cheaper, single point of failure). false = one NAT per AZ (true HA)."
  type        = bool
  default     = false
}

# ---------- App tier ----------
variable "instance_type" {
  description = "EC2 instance type for the web/app tier"
  type        = string
  default     = "t3.micro"
}

variable "asg_min_size" {
  type    = number
  default = 2
}

variable "asg_desired_capacity" {
  type    = number
  default = 2
}

variable "asg_max_size" {
  type    = number
  default = 4
}

variable "cpu_target_percent" {
  description = "Target average CPU % for auto scaling"
  type        = number
  default     = 50
}

# ---------- Database tier ----------
variable "db_engine_version" {
  description = "MySQL engine version (major.minor lets AWS pick the latest patch)"
  type        = string
  default     = "8.0"
}

variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "db_allocated_storage" {
  description = "Initial storage in GiB"
  type        = number
  default     = 20
}

variable "db_name" {
  type    = string
  default = "appdb"
}

variable "db_username" {
  description = "Master username (password is generated and stored in Secrets Manager by RDS)"
  type        = string
  default     = "admin"
}

variable "db_multi_az" {
  description = "Run RDS with a synchronous standby in a second AZ"
  type        = bool
  default     = true
}

variable "db_skip_final_snapshot" {
  description = "Skip the final snapshot on destroy. Keep true for dev/demo, set false for prod."
  type        = bool
  default     = true
}

variable "db_deletion_protection" {
  type    = bool
  default = false
}
