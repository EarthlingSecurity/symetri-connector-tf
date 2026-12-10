provider "aws" {
  region = "us-east-1" # Change as needed  
  profile = "" # Change profile as needed
}

# ARN of the Symetri backend role that is allowed to assume the role below.
# Ask the Symetri team for this value: they give you the full ARN of the role
# your Symetri environment uses (for example arn:aws:iam::<account-id>:role/<role-name>).
# Only that role is trusted. Set it in terraform.tfvars, with
# -var="symetri_trusted_principal_arn=...", or enter it when Terraform asks.
variable "symetri_trusted_principal_arn" {
  description = "Full ARN of the Symetri backend role to trust. Ask the Symetri team for it."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", var.symetri_trusted_principal_arn))
    error_message = "Enter the full IAM role ARN the Symetri team gave you, e.g. arn:aws:iam::<account-id>:role/<role-name>."
  }
}

# External ID that Symetri must send when it assumes the role below.
# Choose your own hard-to-guess value (for example the output of `uuidgen`) and
# keep it: you enter the same value in Symetri, together with the role ARN,
# when you add the AWS connector. Set it in terraform.tfvars, with
# -var="symetri_external_id=...", or enter it when Terraform asks.
variable "symetri_external_id" {
  description = "External ID Symetri must send to assume the role. Enter the same value in Symetri when you add the AWS connector."
  type        = string
  sensitive   = true

  validation {
    condition = (
      length(var.symetri_external_id) >= 8 &&
      length(var.symetri_external_id) <= 1224 &&
      can(regex("^[A-Za-z0-9+=,.@:/_-]+$", var.symetri_external_id)) &&
      var.symetri_external_id != "unique-external-id-value"
    )
    error_message = "Enter your own external ID: 8 to 1224 characters (letters, digits and + = , . @ : / _ -), not the example placeholder."
  }
}

resource "aws_iam_role" "symetri-role" {
  name = "symetri-audit-scan-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          # Trusts only the Symetri backend role given in symetri_trusted_principal_arn (ask the Symetri team).
          AWS = var.symetri_trusted_principal_arn
        }
        Action = "sts:AssumeRole"
        Condition = {
          StringEquals = {
            # Symetri must send this external ID (symetri_external_id) to assume the role.
            "sts:ExternalId" = var.symetri_external_id
          }
        }
      }
    ]
  })
}



# Partition of the provider's region: "aws" for commercial regions, "aws-us-gov" for
# GovCloud (us-gov-west-1, us-gov-east-1), "aws-cn" for China. AWS managed policy ARNs
# include it, so build them from it rather than hard-coding "arn:aws:".
data "aws_partition" "current" {}

resource "aws_iam_role_policy_attachment" "security_audit_policy" {
  role = aws_iam_role.symetri-role.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/SecurityAudit"
}

resource "aws_iam_role_policy_attachment" "view_only_policy" {
  role = aws_iam_role.symetri-role.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/job-function/ViewOnlyAccess"
}

resource "aws_iam_policy" "inventory_collect_policy" {
  name = "inventory_collect_policy"
  description = "Allows inventory collection operations"
  policy = file("${path.module}/inventory_collect_policy.json")
}

resource "aws_iam_policy" "inventory_collect_policy_2" {
  name = "inventory_collect_policy_2"
  description = "Allows inventory collection operations"
  policy = file("${path.module}/inventory_collect_policy_2.json")
}

resource "aws_iam_role_policy_attachment" "attach_inventory_collect" {
  role = aws_iam_role.symetri-role.name
  policy_arn = aws_iam_policy.inventory_collect_policy.arn
}

resource "aws_iam_role_policy_attachment" "attach_inventory_collect_2" {
  role = aws_iam_role.symetri-role.name
  policy_arn = aws_iam_policy.inventory_collect_policy_2.arn
}

# Read-only actions for the inventory enrichment collectors that SecurityAudit, ViewOnlyAccess and
# the two policies above do not grant. Keyspaces is limited to its system tables.
resource "aws_iam_policy" "inventory_collect_policy_3" {
  name = "inventory_collect_policy_3"
  description = "Allows inventory collection operations"
  policy = file("${path.module}/inventory_collect_policy_3.json")
}

resource "aws_iam_role_policy_attachment" "attach_inventory_collect_3" {
  role = aws_iam_role.symetri-role.name
  policy_arn = aws_iam_policy.inventory_collect_policy_3.arn
}

resource "aws_iam_policy" "inventory_collect_policy_4" {
  name = "inventory_collect_policy_4"
  description = "Allows inventory collection operations"
  policy = file("${path.module}/inventory_collect_policy_4.json")
}

resource "aws_iam_role_policy_attachment" "attach_inventory_collect_4" {
  role = aws_iam_role.symetri-role.name
  policy_arn = aws_iam_policy.inventory_collect_policy_4.arn
} 
