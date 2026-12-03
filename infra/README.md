# FinSig AWS infrastructure

Target: account `623588627433`, region `us-east-1` (Northern Virginia), environment `dev-use1`. Terraform state remains in the encrypted S3 backend in `eu-central-1`; the backend location is separate from the resource region. This is the AWS baseline from the product plan, not an application deployment. It provisions a single EC2 host; private PostgreSQL RDS; private S3 uploads; Cognito; a Secrets Manager app-secret shell; CloudWatch log group; and time-limited weekend schedules. The existing account-wide budget remains global. The stack does not yet install Docker, deploy the app, configure DNS/TLS, create a least-privilege PostgreSQL application user, or populate application secrets.

## Layout

```text
infra/
  bootstrap/           S3 state bucket, local bootstrap state
  deploy-identity/     GitHub OIDC provider and FinSig_admin deploy role
  envs/dev/            retired Frankfurt environment (do not initialize/apply)
  envs/dev-use1/       active Northern Virginia composition and separate remote state
  modules/
    network/           VPC, public app subnet, two private DB subnets, security groups
    app/               EC2, EIP, SSM role, app secret shell, log group
    database/          private PostgreSQL, RDS-managed master secret
    storage/           private, versioned S3 uploads
    identity/          invite-only Cognito user pool and OAuth code client
    budget/            account-wide monthly actual/forecast alerts
    weekend-pause/     time-limited EC2/RDS weekend schedule
```

```mermaid
flowchart LR
  Internet -->|80/443| EIP --> EC2[EC2: Next.js + worker + Caddy]
  EC2 -->|5432| RDS[(Private RDS PostgreSQL)]
  EC2 --> S3[(Private S3)]
  EC2 --> Secrets[Secrets Manager]
  EC2 --> Logs[CloudWatch Logs]
  Browser --> Cognito[Cognito User Pool]
```

The EC2 subnet has an internet gateway and no NAT gateway. RDS uses private subnets in two Availability Zones, has no public endpoint, and accepts PostgreSQL only from the EC2 security group. The instance has no SSH ingress and requires IMDSv2; use Systems Manager Session Manager. The RDS master password is generated and stored by RDS in Secrets Manager, so it does not enter Terraform variables or state as a plaintext value. The EC2 role can read only its application configuration secret, not the RDS master secret. The application secret is created without a value; fill it outside Terraform after creating an application DB role.

## Apply sequence

The [GitHub deployment identity](deploy-identity/README.md) is an independent
Terraform root. `bootstrap/` creates the encrypted, versioned S3 state bucket;
`deploy-identity/` stores its state in that bucket. After the required `ci-gate`
passes on a commit to `main`, `.github/workflows/infra-deploy.yml` applies the
`envs/dev-use1/` stack with GitHub OIDC and the S3 backend. The AWS provider
uses `us-east-1`; the S3 backend continues to use `eu-central-1`. It only runs for commits
that change `infra/` or the deployment workflow. The account-wide monthly AWS
Budget is retained in the account, but is intentionally outside the regional
`dev-use1` Terraform state to avoid creating a duplicate global budget. The same
workflow supports a manual recovery run from `main`; AWS and Render deployments
are separate explicit inputs.

1. The CI deploy job assumes `arn:aws:iam::623588627433:role/finsig/FinSig_admin`. Its trust policy is restricted to GitHub Actions for `dmrvcodes/finsig` on `main`; AWS role credentials are short-lived OIDC credentials. Local AWS CLI commands must explicitly select `us-east-1` for resources and `eu-central-1` for the state bucket.
2. From the repository root, run `./scripts/aws-finsig terraform -chdir=infra/bootstrap init`, then `plan`, then review and `apply`. This creates the S3 state bucket. Bootstrap's local state is gitignored; keep a secure backup of it. Do not delete the state bucket while other Terraform states exist.
3. Copy `infra/envs/dev-use1/backend.hcl.example` to `infra/envs/dev-use1/backend.hcl` and `terraform.tfvars.example` to `terraform.tfvars`. The snapshot identifier in the example is the cross-region copy used for cutover. An HTTPS origin is required for Cognito callbacks even though the app is not deployed yet. Do not use the retired `infra/envs/dev` root; it has no active resources and exists only as a migration record.
4. For the deploy identity, copy `infra/deploy-identity/backend.hcl.example` to `infra/deploy-identity/backend.hcl`, then initialize it with the project AWS profile. For local application-stack work, initialize `infra/envs/dev-use1` with its backend config, then run `plan -out=dev-use1.tfplan`. Review the plan before applying. Plan files are gitignored because they can contain sensitive infrastructure data.

For syntax checks without AWS credentials, use `terraform -chdir=infra/bootstrap init -backend=false`, `terraform -chdir=infra/envs/dev-use1 init -backend=false`, then `terraform fmt -check -recursive infra` and `terraform -chdir=infra/envs/dev-use1 validate`. These commands do not create AWS resources.

The S3 backend uses S3 lock files, versioning and server-side encryption. Terraform 1.14's backend does not consume `aws login` directly; the ignored project-local `finsig-terraform` profile delegates to `aws configure export-credentials` for the project-local login profile. The config and login cache never use the global AWS profile. Do not put access keys in `.tfvars`, backend config or Git.

## Decisions and follow-up

- `app_base_url` is an HTTPS origin. Create its DNS A record pointing at `app_public_ip`, then deploy Caddy and the app. Cognito's callback is `${app_base_url}/auth/callback`; implement this route before user sign-in.
- The Cognito pool is invite-only. Its public client is configured for authorization code flow without a client secret; the app must use PKCE. Cognito is for FinSig login; it does not grant PayPal reporting access.
- The `app-config` secret is metadata only. Set its value through a guarded AWS command after DB application-user creation. Keep PayPal credentials out of Terraform.
- CloudWatch creates a 14-day log group, but the app must be configured to publish logs to it. EC2 is initially an empty Amazon Linux host; SSM Agent availability and deployment still need an integration check.
- The EC2 image is selected from the latest Amazon Linux SSM parameter on first creation. A newer image does not replace an existing host during routine Terraform applies; rebuild it in a reviewed maintenance change. The provider can read the attached Elastic IP as a public IPv4 association, so this post-launch attribute is also ignored. The automatic deploy job rejects plans that delete or replace resources.
- RDS has deletion protection, seven-day backups and a final snapshot. S3 versioning retains previous objects. These protections can continue to incur charges after the app is stopped.
- The budget is **account-wide** and sends alerts; it is not a hard spending cap. EC2, RDS, IPv4, S3, snapshots, Secrets Manager and CloudWatch can incur charges as soon as they are created. Set or verify billing alerts before applying the dev stack.
- The AWS setup does not resolve PayPal delegated access. Current FinSig reporting is verified only for the first-party sandbox merchant.

## Weekend pause during judging

The AWS baseline is not used by the public FinSig demo, which runs on Render. The EC2 instance is a clean Amazon Linux host; no FinSig application or container is deployed there yet. The RDS instance is a restored PostgreSQL snapshot, has network access limited to the VPC app security group, and currently has no application tables.
To reduce credit consumption without changing the hosted demo, EventBridge
Scheduler pauses only the `finsig-dev-use1` EC2 and RDS instances on the remaining
weekends of the judging period (December 5–6 and 12–13, 2026). Times are in
`America/New_York` (Northern Virginia local time, EST on these dates). The stack
and its schedules are in `us-east-1`:

| Action    | Time           |
| --------- | -------------- |
| Stop EC2  | Saturday 00:00 |
| Stop RDS  | Saturday 00:05 |
| Start RDS | Monday 00:00   |
| Start EC2 | Monday 01:00   |

The schedules end on December 15 at 18:00 Kyiv time. Their execution role is
limited to these two instance ARNs and the FinSig schedule group. Scheduler
retries a failed invocation three times within one hour. Check the EC2 and RDS
states on Monday morning; a target API failure may leave a resource stopped.
This pause saves only compute hours: EBS, the public IPv4 address, RDS storage,
backups, and Secrets Manager can continue to accrue charges. No Render service
is stopped or scheduled.

Provider and service references: [S3 backend and lock file](https://developer.hashicorp.com/terraform/language/backend/s3), [RDS subnet groups](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_CreateDBInstance.html), [EC2 SSM permissions](https://docs.aws.amazon.com/systems-manager/latest/userguide/setup-instance-permissions.html), [AWS login credential process](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sign-in.html).
