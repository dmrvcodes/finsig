# AWS regional migration: Frankfurt to Northern Virginia

Completed 2026-12-03 for the FinSig personal AWS account. Resource region is now `us-east-1`; Terraform's encrypted, versioned S3 backend remains in `eu-central-1`.

## Data cutover

- Copied the latest available PostgreSQL 17.9 automated backup from Frankfurt to an encrypted snapshot in the destination region.
- Restored `finsig-dev-use1-postgres` in Virginia as encrypted `db.t4g.micro`, 20 GiB, private-only, with seven-day backups and deletion protection.
- Enabled RDS-managed master credentials in Secrets Manager after restore. The current plan and infrastructure state agree.
- Queried the restored RDS through an SSM port-forward from the target EC2 host. PostgreSQL reported version 17.9; the `finsig` database exists and has zero application tables. The AWS RDS copy/restore preserved the snapshot contents; this is infrastructure data, not the hosted demo's data store.

## Active resources and schedules

- EC2: `t3a.small` in `us-east-1a`, SSM-managed, running. It is a clean Amazon Linux host; the Next.js application is not deployed on it.
- RDS: private, encrypted, protected from deletion; master secret active in Secrets Manager.
- VPC, private database subnets, security groups, private versioned S3 bucket, Cognito pool, app-secret shell, IAM roles and CloudWatch log group are in Virginia.
- Weekend schedules use `America/New_York`: EC2 stops Saturday 00:00, RDS stops 00:05, RDS starts Monday 00:00, EC2 starts Monday 01:00. They target only the Virginia resource IDs and end on December 15, 2026.
- The account-wide `$100/month` AWS Budget is still active. It is global and is intentionally not duplicated in the Virginia regional state.
- Frankfurt FinSig EC2, RDS, Cognito, S3 uploads bucket, VPC, Scheduler group and role/policies were removed. The RDS deletion produced final snapshot `finsig-dev-final`; the Virginia migration snapshot `finsig-dev-use1-postgres-migration` also remains available.

## Verification

- Target Terraform apply: 39 resources created, no target resources destroyed; follow-up plan: **No changes**.
- SSM tunnel to RDS: SQL connectivity succeeded; PostgreSQL 17.9; database list includes `finsig`; zero user tables.
- Public Render smoke: `/`, `/login`, `/demo`, `/app/insights` each returned HTTP 200.
- Repository checks: lint, typecheck, 34 tests and production build passed before the infrastructure-only final edits. Terraform formatting and diff whitespace checks passed.
- The public product remains hosted on Render. These checks validate the AWS infrastructure and public route availability; they are not a browser-driven application E2E suite, and no AWS application deployment was performed.
