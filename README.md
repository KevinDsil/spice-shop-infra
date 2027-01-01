# Spice Shop Infrastructure — AWS Terraform Platform

Modular Terraform infrastructure for provisioning a VPC, Amazon EKS cluster, private RDS PostgreSQL instance, and IAM/Pod Identity roles on AWS (`ap-southeast-2`), paired with Checkov scanning and OIDC-authenticated GitHub Actions workflows.

## Repository Layout

- `bootstrap/` — Separate Terraform state setup for the S3 bucket (with versioning, encryption, public-access blocks, and S3 native lockfile support).
- `modules/` — Reusable Terraform modules (`network`, `eks`, `database`).
- `platform/` — Environment composition with `dev.tfvars` and `prod.tfvars`.
- `pipeline/` — IAM OIDC roles and trust policies for GitHub Actions plan/apply workflows.
- `.github/workflows/` — Formatting, validation, Checkov scans, and approval-gated `deploy.yml`.

```mermaid
flowchart TB
  Dev["PR / Push"] --> GHA["GitHub Actions<br/>(Checkov + Plan)"]
  GHA -->|"OIDC + Manual Approval"| AWSAccount["AWS Account<br/>(ap-southeast-2)"]

  subgraph AWSBox["AWS Environment"]
    S3[("S3 State Bucket<br/>Versioning + Lockfile")]
    subgraph VPC["VPC (Multi-AZ)"]
      Pub["Public Subnets<br/>+ NAT"]
      Priv["Private Subnets"]
      EKS["Amazon EKS Cluster<br/>(IAM / Pod Identity)"]
      RDS[("Private RDS<br/>PostgreSQL")]
      Priv --> EKS
      EKS -->|"SG Scoped"| RDS
    end
  end
  AWSAccount --> AWSBox
```

## Key Engineering Highlights

- **Isolated State Lifecycle:** Bootstrapping S3 state separately prevents `terraform destroy` from deleting the backend record.
- **Network Segmentation:** Multi-AZ VPC with public and private subnets, NAT routing, and private RDS access scoped to cluster security groups.
- **Keyless CI/CD & Approval Gates:** Uses GitHub Actions OIDC federation (after hitting a CodeBuild concurrency quota of `0` on the account), PR plans, and a protected `aws` environment requiring manual approval before `apply` or `destroy`.
- **Policy-as-Code:** Checkov runs in CI with inline `#checkov:skip=` justifications documented for intentional dev/cost trade-offs.

## Notes & Trade-Offs

- **Ephemeral Cost Control:** Dev EKS/RDS stacks are provisioned for validation sessions and destroyed afterward to avoid continuous compute charges.
- **Operational Detour:** An initial CodeBuild webhook/connection setup was replaced with GitHub OIDC once IAM OIDC provider creation was verified on the account.

## Screenshots

<img width="1524" height="495" alt="image" src="https://github.com/user-attachments/assets/fa8f24a3-8433-496d-a197-3c3c07a9829d" />


<img width="1113" height="460" alt="image" src="https://github.com/user-attachments/assets/4e3344f5-7316-4994-912f-44ffd3b5c53c" />
