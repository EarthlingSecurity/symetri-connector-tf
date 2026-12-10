# AWS IAM Role Terraform Configuration

This repository contains Terraform configuration for creating an AWS IAM role with audit and inventory scanning capabilities.

## Prerequisites

- Terraform installed on your local machine
- AWS CLI configured with appropriate credentials
- Access to create IAM roles and policies in your AWS account

## Deployment Steps

### Before you start: two values Terraform needs

| Variable | What it is | Where it comes from |
| --- | --- | --- |
| `symetri_trusted_principal_arn` | The Symetri backend role the IAM role trusts, and nothing else. It looks like `arn:aws:iam::<account-id>:role/<role-name>`. | Ask the Symetri team. |
| `symetri_external_id` | The value Symetri must send to assume the role. Use 8 to 1224 characters: letters, digits and `+ = , . @ : / _ -`. | You choose it, for example with `uuidgen`. Keep it: you enter the same value in Symetri when you add the AWS connector. |

Give them to Terraform in one of these ways:

- Add them to a `terraform.tfvars` file next to `main.tf`. Don't commit this file, because it holds your external ID:

  ```hcl
  symetri_trusted_principal_arn = "<ARN from the Symetri team>"
  symetri_external_id           = "<your external ID>"
  ```

- Pass them on the command line: `terraform apply -var="symetri_trusted_principal_arn=<ARN>" -var="symetri_external_id=<your external ID>"`
- Or enter them when `terraform plan` / `terraform apply` asks.

Terraform stops with an error if either one is missing or invalid, including the old `unique-external-id-value` placeholder.

### AWS GovCloud

Set `region` in the `provider "aws"` block of `main.tf` to your GovCloud region (`us-gov-west-1` or `us-gov-east-1`) and use a profile with GovCloud credentials. The AWS managed policy ARNs (`SecurityAudit`, `ViewOnlyAccess`) are built from that region's partition (`aws-us-gov`), so nothing else changes.

### 1. Initialize the Terraform Configuration

Once you have the `.tf` file, navigate to the directory containing the Terraform code and run the following command to initialize Terraform. This will install the necessary provider plugins (AWS in this case).

```bash
terraform init
```

This command prepares your working directory by initializing the backend and downloading the required provider plugins.

### 2. Review the Plan

Before applying the configuration, you should review what Terraform is planning to do. Run the following command to generate an execution plan:

```bash
terraform plan
```

This will display the actions Terraform will take (e.g., creating the IAM role and attaching policies).

### 3. Apply the Terraform Configuration

After reviewing the plan, you can apply the configuration by running:

```bash
terraform apply
```

Terraform will ask for confirmation before proceeding. Type `yes` to allow it to create the IAM role and attach the policies.

### 4. Verify the Changes

Once Terraform has applied the configuration, verify that the IAM role and policies were created successfully in the AWS Management Console:

- **IAM Role**: Go to the IAM section in the AWS Console, and you should see the role `symetri-audit-scan-role` listed under "Roles."
- **Attached Policies**: Verify that the SecurityAudit, ViewOnlyAccess and Inventory policies are attached to the role.
- **External ID**: Open the Trust Relationships tab of the IAM role and confirm that the external ID condition is present in the AssumeRole policy.

## Files in this Repository

- `main.tf` - Main Terraform configuration file
- `inventory_collect_policy.json` - IAM policy for inventory collection
- `inventory_collect_policy_2.json` - Additional inventory collection policy
- `inventory_collect_policy_3.json` - Read-only permissions for the inventory enrichment collectors (Keyspaces limited to its system tables)
- `inventory_collect_policy_4.json` - Read-only permissions for the inventory enrichment collectors' security-configuration reads (continues policy 3, which is at its size limit)

## Cleanup

To remove the created resources, run:

```bash
terraform destroy
```
