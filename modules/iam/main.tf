variable "name" { type = string }
variable "cluster_name" { type = string }
variable "db_secret_arn" { type = string }

locals {
  pod_trust = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = ["sts:AssumeRole", "sts:TagSession"]
      Principal = { Service = "pods.eks.amazonaws.com" }
    }]
  })
}

# AWS Load Balancer Controller
resource "aws_iam_role" "lbc" {
  name               = "${var.name}-lbc"
  assume_role_policy = local.pod_trust
}

resource "aws_iam_policy" "lbc" {
  name   = "${var.name}-lbc"
  policy = file("${path.module}/lbc-policy.json")
}

resource "aws_iam_role_policy_attachment" "lbc" {
  role       = aws_iam_role.lbc.name
  policy_arn = aws_iam_policy.lbc.arn
}

resource "aws_eks_pod_identity_association" "lbc" {
  cluster_name    = var.cluster_name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.lbc.arn
}

# External Secrets Operator: may read the database secret only
resource "aws_iam_role" "eso" {
  name               = "${var.name}-external-secrets"
  assume_role_policy = local.pod_trust
}

resource "aws_iam_role_policy" "eso" {
  name = "read-db-secret"
  role = aws_iam_role.eso.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
      Resource = var.db_secret_arn
    }]
  })
}

resource "aws_eks_pod_identity_association" "eso" {
  cluster_name    = var.cluster_name
  namespace       = "external-secrets"
  service_account = "external-secrets"
  role_arn        = aws_iam_role.eso.arn
}
