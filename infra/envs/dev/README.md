# Retired Frankfurt environment

The old `eu-central-1` FinSig resources were migrated to `us-east-1` on 2026-12-03 and decommissioned. Do not run Terraform from this directory or recreate this environment.

The historical remote state key is `envs/dev/terraform.tfstate`. Its FinSig-managed resources have been destroyed. The account-wide monthly AWS Budget was deliberately detached from this regional state and remains active in the AWS account.

The active composition root is [`../dev-use1`](../dev-use1), with its own remote state key. The public application remains on Render and is not deployed to this AWS baseline.
