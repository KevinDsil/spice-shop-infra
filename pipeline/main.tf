terraform {
  required_version = ">= 1.15"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.23"
    }
  }
  backend "s3" {
    region       = "ap-southeast-2"
    key          = "pipeline/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = "ap-southeast-2"
  default_tags {
    tags = { Project = "spice-shop", ManagedBy = "terraform" }
  }
}

variable "github_owner_id" { type = string }
variable "github_repo_id" { type = string }

data "aws_caller_identity" "current" {}

locals {
  # repos created after 15 July 2026 put numeric IDs in the token subject
  repo   = "repo:KevinDsil@${var.github_owner_id}/spice-shop-infra@${var.github_repo_id}"
  bucket = "spice-shop-tfstate-${data.aws_caller_identity.current.account_id}"
  roles = {
    # any PR in this repo may read; only the protected environment may change
    plan  = { subject = "${local.repo}:pull_request", policy = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
    apply = { subject = "${local.repo}:environment:aws", policy = "arn:aws:iam::aws:policy/AdministratorAccess" }
  }
}

# created by hand to test that it was allowed; now managed here
import {
  to = aws_iam_openid_connect_provider.github
  id = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/token.actions.githubusercontent.com"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "github" {
  for_each = local.roles
  name     = "spice-shop-github-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = each.value.subject
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "github" {
  #checkov:skip=CKV_AWS_274:Apply creates IAM roles; it needs approval to run
  for_each   = local.roles
  role       = aws_iam_role.github[each.key].name
  policy_arn = each.value.policy
}

# both need to create and remove the state lock file
resource "aws_iam_role_policy" "lock" {
  for_each = local.roles
  name     = "state-lock"
  role     = aws_iam_role.github[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["s3:PutObject", "s3:DeleteObject"]
      Resource = "arn:aws:s3:::${local.bucket}/*.tflock"
    }]
  })
}

output "plan_role_arn" { value = aws_iam_role.github["plan"].arn }
output "apply_role_arn" { value = aws_iam_role.github["apply"].arn }
