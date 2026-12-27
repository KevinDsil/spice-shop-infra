variable "admin_cidr" {
  type        = string
  description = "Your public IP as x.x.x.x/32"
}

module "eks" {
  source     = "../modules/eks"
  name       = "spice-shop-${var.environment}"
  subnet_ids = module.network.private_subnet_ids
  admin_cidr = var.admin_cidr

  # NAT and routes must exist before nodes, and outlive them
  depends_on = [module.network]
}

output "cluster_name" { value = module.eks.cluster_name }
