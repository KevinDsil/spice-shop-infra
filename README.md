# Spice Shop Infrastructure — AWS Terraform Platform

Modular Terraform infrastructure for provisioning a VPC, Amazon EKS cluster, private RDS PostgreSQL instance, and IAM/Pod Identity roles on AWS (`ap-southeast-2`), paired with Checkov scanning and OIDC-authenticated GitHub Actions workflows.

## Repository Layout

- `bootstrap/` — Separate Terraform state setup for the S3 bucket (with versioning, encryption, public-access blocks, and S3 native lockfile support).
- `modules/` — Reusable Terraform modules (`network`, `eks`, `database`).
- `platform/` — Environment composition with `dev.tfvars` and `prod.tfvars`.
- `pipeline/` — IAM OIDC roles and trust policies for GitHub Actions plan/apply workflows.
- `.github/workflows/` — Formatting, validation, Checkov scans, and approval-gated `deploy.yml`.

> _Architecture diagram placeholder: add diagram once generated._

## Key Engineering Highlights

- **Isolated State Lifecycle:** Bootstrapping S3 state separately prevents `terraform destroy` from deleting the backend record.
- **Network Segmentation:** Multi-AZ VPC with public and private subnets, NAT routing, and private RDS access scoped to cluster security groups.
- **Keyless CI/CD & Approval Gates:** Uses GitHub Actions OIDC federation (after hitting a CodeBuild concurrency quota of `0` on the account), PR plans, and a protected `aws` environment requiring manual approval before `apply` or `destroy`.
- **Policy-as-Code:** Checkov runs in CI with inline `#checkov:skip=` justifications documented for intentional dev/cost trade-offs.

## Notes & Trade-Offs

- **Ephemeral Cost Control:** Dev EKS/RDS stacks are provisioned for validation sessions and destroyed afterward to avoid continuous compute charges.
- **Operational Detour:** An initial CodeBuild webhook/connection setup was replaced with GitHub OIDC once IAM OIDC provider creation was verified on the account.

## Screenshots

- _Add screenshot: VPC resource map / subnets & route tables._
- _Add screenshot: GitHub Actions `deploy` workflow with manual environment approval._