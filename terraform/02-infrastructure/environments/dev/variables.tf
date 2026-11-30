variable "environment" {
  description = "Environment name"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be dev, staging, or prod."
  }
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for VPC"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "VPC CIDR must be a valid IPv4 CIDR block."
  }
}

variable "availability_zones" {
  description = "Availability zones"
  type        = list(string)

  validation {
    condition = (
      length(var.availability_zones) >= 2 &&
      length(distinct(var.availability_zones)) == length(var.availability_zones)
    )
    error_message = "At least two distinct availability zones are required."
  }
}

variable "private_subnet_cidrs" {
  description = "IPv4 CIDR blocks for private subnets"
  type        = list(string)

  validation {
    condition = alltrue([
      for cidr in var.private_subnet_cidrs :
      can(cidrnetmask(cidr))
    ])
    error_message = "All private subnet CIDRs must be valid IPv4 CIDR blocks."
  }

  validation {
    condition     = length(var.private_subnet_cidrs) == length(var.availability_zones)
    error_message = "Provide one private subnet CIDR per availability zone."
  }
}

variable "public_subnet_cidrs" {
  description = "IPv4 CIDR blocks for public subnets"
  type        = list(string)

  validation {
    condition = alltrue([
      for cidr in var.public_subnet_cidrs :
      can(cidrnetmask(cidr))
    ])
    error_message = "All public subnet CIDRs must be valid IPv4 CIDR blocks."
  }

  validation {
    condition     = length(var.public_subnet_cidrs) == length(var.availability_zones)
    error_message = "Provide one public subnet CIDR per availability zone."
  }
}

variable "cluster_version" {
  description = "Kubernetes version"
  type        = string

  validation {
    condition     = can(regex("^1\\.[0-9]+$", var.cluster_version))
    error_message = "Kubernetes version must use major.minor format, such as 1.33."
  }
}

variable "node_groups" {
  description = "EKS node group configuration"

  type = map(object({
    instance_types = list(string)
    capacity_type  = string

    scaling_config = object({
      desired_size = number
      max_size     = number
      min_size     = number
    })
  }))

  validation {
    condition     = length(var.node_groups) > 0
    error_message = "At least one node group must be configured."
  }

  validation {
    condition = alltrue([
      for ng in values(var.node_groups) :
      contains(["ON_DEMAND", "SPOT"], ng.capacity_type)
    ])
    error_message = "Node group capacity type must be ON_DEMAND or SPOT."
  }

  validation {
    condition = alltrue([
      for ng in values(var.node_groups) :
      length(ng.instance_types) > 0
    ])
    error_message = "Each node group must specify at least one instance type."
  }

  validation {
    condition = alltrue([
      for ng in values(var.node_groups) :
      ng.scaling_config.min_size >= 0 &&
      ng.scaling_config.max_size >= 1 &&
      ng.scaling_config.min_size <= ng.scaling_config.desired_size &&
      ng.scaling_config.desired_size <= ng.scaling_config.max_size
    ])
    error_message = "Node group scaling must satisfy 0 <= min_size <= desired_size <= max_size, with max_size >= 1."
  }

  validation {
    condition = alltrue(flatten([
      for ng in values(var.node_groups) : [
        for size in values(ng.scaling_config) :
        size == floor(size)
      ]
    ]))
    error_message = "Node group scaling values must be whole numbers."
  }
}
