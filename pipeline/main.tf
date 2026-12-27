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

variable "admin_cidr" { type = string }
variable "github_actor_id" { type = string }

data "aws_caller_identity" "current" {}

locals {
  repo   = "https://github.com/kevindsil/spice-shop-infra.git"
  bucket = "spice-shop-tfstate-${data.aws_caller_identity.current.account_id}"
  # plan can only read; apply creates IAM roles, so it needs admin
  jobs = {
    plan  = "arn:aws:iam::aws:policy/ReadOnlyAccess"
    apply = "arn:aws:iam::aws:policy/AdministratorAccess"
  }
}

# created as PENDING: finish the GitHub authorisation in the console
resource "aws_codeconnections_connection" "github" {
  name          = "spice-shop-github"
  provider_type = "GitHub"
}

resource "aws_codebuild_source_credential" "github" {
  auth_type   = "CODECONNECTIONS"
  server_type = "GITHUB"
  token       = aws_codeconnections_connection.github.arn
}

resource "aws_cloudwatch_log_group" "build" {
  #checkov:skip=CKV_AWS_158:AWS default encryption is enough for a demo
  #checkov:skip=CKV_AWS_338:Short retention keeps demo costs low
  for_each          = local.jobs
  name              = "/aws/codebuild/spice-shop-${each.key}"
  retention_in_days = 7
}

resource "aws_iam_role" "build" {
  for_each = local.jobs
  name     = "spice-shop-codebuild-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "codebuild.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "build" {
  #checkov:skip=CKV_AWS_274:Apply role creates IAM roles; it only runs by hand
  for_each   = local.jobs
  role       = aws_iam_role.build[each.key].name
  policy_arn = each.value
}

resource "aws_iam_role_policy" "build" {
  for_each = local.jobs
  name     = "build-basics"
  role     = aws_iam_role.build[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "codeconnections:GetConnection", "codeconnections:GetConnectionToken", "codeconnections:UseConnection",
          "codestar-connections:GetConnection", "codestar-connections:GetConnectionToken", "codestar-connections:UseConnection",
        ]
        Resource = aws_codeconnections_connection.github.arn
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.build[each.key].arn}:*"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject"]
        Resource = "arn:aws:s3:::${local.bucket}/*.tflock"
      },
    ]
  })
}

resource "aws_codebuild_project" "this" {
  #checkov:skip=CKV_AWS_147:No artifacts are stored
  for_each      = local.jobs
  name          = "spice-shop-${each.key}"
  service_role  = aws_iam_role.build[each.key].arn
  build_timeout = 60

  artifacts {
    type = "NO_ARTIFACTS"
  }

  environment {
    compute_type = "BUILD_GENERAL1_SMALL"
    image        = "aws/codebuild/amazonlinux-x86_64-standard:5.0"
    type         = "LINUX_CONTAINER"

    # both default to plan, so a stray click never creates anything
    environment_variable {
      name  = "TF_ACTION"
      value = "plan"
    }
    environment_variable {
      name  = "TF_STATE_BUCKET"
      value = local.bucket
    }
    environment_variable {
      name  = "TF_VAR_admin_cidr"
      value = var.admin_cidr
    }
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.build[each.key].name
    }
  }

  source {
    type                = "GITHUB"
    location            = local.repo
    buildspec           = "buildspec.yml"
    report_build_status = true
  }

  source_version = "main"

  depends_on = [aws_codebuild_source_credential.github, aws_iam_role_policy.build]
}

# only PRs opened or updated by you can run code with AWS access
resource "aws_codebuild_webhook" "plan" {
  project_name = aws_codebuild_project.this["plan"].name

  filter_group {
    filter {
      type    = "EVENT"
      pattern = "PULL_REQUEST_CREATED,PULL_REQUEST_UPDATED,PULL_REQUEST_REOPENED"
    }
    filter {
      type    = "BASE_REF"
      pattern = "^refs/heads/main$"
    }
    filter {
      type    = "ACTOR_ACCOUNT_ID"
      pattern = "^${var.github_actor_id}$"
    }
  }
}
