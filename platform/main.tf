terraform {
  required_version = ">= 1.15"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.23"
    }
  }
  # bucket comes from backend.hcl, key from the init command
  backend "s3" {
    region       = "ap-southeast-2"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "ap-southeast-2"
  default_tags {
    tags = { Project = "spice-shop", Environment = var.environment, ManagedBy = "terraform" }
  }
}

variable "environment" { type = string }
variable "vpc_cidr" { type = string }

module "network" {
  source = "../modules/network"
  name   = "spice-shop-${var.environment}"
  cidr   = var.vpc_cidr
}

output "vpc_id" { value = module.network.vpc_id }
