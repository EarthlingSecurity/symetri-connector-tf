provider "aws" {
  region = "us-east-1" # Change as needed  
  profile = "" # Change profile as needed
}

resource "aws_iam_role" "symetri-role" {
  name = "symetri-audit-scan-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::<AWS_ACCOUNT_ID>:user/backend_user"
        }
        Action = "sts:AssumeRole"
        Condition = {
          StringEquals = {
            "sts:ExternalId" = "unique-external-id-value" # Replace with your actual external ID  
          }
        }
      }
    ]
  })
}



resource "aws_iam_role_policy_attachment" "security_audit_policy" {
  role = aws_iam_role.symetri-role.name
  policy_arn = "arn:aws:iam::aws:policy/SecurityAudit"
}

resource "aws_iam_role_policy_attachment" "view_only_policy" {
  role = aws_iam_role.symetri-role.name
  policy_arn = "arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"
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
