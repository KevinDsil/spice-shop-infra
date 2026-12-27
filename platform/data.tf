module "database" {
  source       = "../modules/database"
  name         = "spice-shop-${var.environment}"
  vpc_id       = module.network.vpc_id
  subnet_ids   = module.network.private_subnet_ids
  client_sg_id = module.eks.cluster_security_group_id
}

module "iam" {
  source        = "../modules/iam"
  name          = "spice-shop-${var.environment}"
  cluster_name  = module.eks.cluster_name
  db_secret_arn = module.database.secret_arn
}

output "db_address" { value = module.database.address }
output "db_secret_arn" { value = module.database.secret_arn }
