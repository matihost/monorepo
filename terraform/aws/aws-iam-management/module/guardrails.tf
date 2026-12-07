# Guardrails for member accounts, inspired by AWS Landing Zone Accelerator.
# All are free of charge.
# SCPs/RCPs do not affect the management account.
#
# Organization root accepts max 5 SCPs (FullAWSAccess included), so the deny statements are grouped:
# FullAWSAccess + free-tier-ec2-only (org.tf) + org-guardrails + allowed-regions = 4

# https://github.com/aws-samples/service-control-policy-examples
data "aws_iam_policy_document" "org-guardrails" {
  # Member accounts have no use of root user - centralized root access (RootSessions) is enabled instead
  dynamic "statement" {
    for_each = var.deny_member_root_user ? [1] : []

    content {
      sid       = "DenyRootUser"
      effect    = "Deny"
      actions   = ["*"]
      resources = ["*"]

      condition {
        test     = "StringLike"
        variable = "aws:PrincipalArn"
        values   = ["arn:aws:iam::*:root"]
      }
    }
  }

  statement {
    sid       = "DenyLeavingOrganization"
    effect    = "Deny"
    actions   = ["organizations:LeaveOrganization"]
    resources = ["*"]
  }

  # Humans are managed by IAM Identity Center, not by IAM users
  statement {
    sid       = "DenyIamUsers"
    effect    = "Deny"
    actions   = ["iam:CreateUser"]
    resources = ["*"]
  }

  statement {
    sid    = "ProtectCloudTrail"
    effect = "Deny"
    actions = [
      "cloudtrail:StopLogging",
      "cloudtrail:DeleteTrail",
      "cloudtrail:UpdateTrail",
      "cloudtrail:PutEventSelectors",
      "cloudtrail:PutInsightSelectors",
      "cloudtrail:RemoveTags",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "ProtectEbsEncryptionByDefault"
    effect    = "Deny"
    actions   = ["ec2:DisableEbsEncryptionByDefault"]
    resources = ["*"]
  }
}

resource "aws_organizations_policy" "org-guardrails" {
  name        = "org-guardrails"
  description = "Deny root user, leaving organization, IAM users creation; protect CloudTrail and EBS encryption by default"
  content     = data.aws_iam_policy_document.org-guardrails.minified_json
  type        = "SERVICE_CONTROL_POLICY"
}

resource "aws_organizations_policy_attachment" "org-guardrails" {
  policy_id = aws_organizations_policy.org-guardrails.id
  target_id = aws_organizations_organization.org.roots[0].id
}


# Deny everything outside allowed regions, except global services which live in us-east-1 or have no region
data "aws_iam_policy_document" "allowed-regions" {
  statement {
    sid    = "DenyOutsideAllowedRegions"
    effect = "Deny"
    not_actions = [
      "account:*",
      "aws-portal:*",
      "billing:*",
      "budgets:*",
      "ce:*",
      "cloudfront:*",
      "cur:*",
      "globalaccelerator:*",
      "health:*",
      "iam:*",
      "organizations:*",
      "pricing:*",
      "route53:*",
      "route53domains:*",
      "route53resolver:*",
      "shield:*",
      "sts:*",
      "support:*",
      "tax:*",
      "trustedadvisor:*",
      "waf:*",
      "wafv2:*",
    ]
    resources = ["*"]

    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestedRegion"
      values   = var.allowed_regions
    }
  }
}

resource "aws_organizations_policy" "allowed-regions" {
  count = length(var.allowed_regions) > 0 ? 1 : 0

  name        = "allowed-regions"
  description = "Deny use of regions other than ${join(", ", var.allowed_regions)}"
  content     = data.aws_iam_policy_document.allowed-regions.minified_json
  type        = "SERVICE_CONTROL_POLICY"
}

resource "aws_organizations_policy_attachment" "allowed-regions" {
  count = length(var.allowed_regions) > 0 ? 1 : 0

  policy_id = aws_organizations_policy.allowed-regions[0].id
  target_id = aws_organizations_organization.org.roots[0].id
}


# RCP: TLS only access to resources
# RCP does not support * for actions, see supported services:
# https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_rcps.html#rcp-supported-services
data "aws_iam_policy_document" "enforce-tls" {
  statement {
    sid     = "EnforceTLS"
    effect  = "Deny"
    actions = ["s3:*", "sqs:*", "kms:*", "secretsmanager:*", "sts:*"]

    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "BoolIfExists"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_organizations_policy" "enforce-tls" {
  name        = "EnforceTLS"
  description = "Deny not encrypted in transit (non HTTPS) access to resources"
  content     = data.aws_iam_policy_document.enforce-tls.minified_json
  type        = "RESOURCE_CONTROL_POLICY"
}

resource "aws_organizations_policy_attachment" "enforce-tls" {
  policy_id = aws_organizations_policy.enforce-tls.id
  target_id = aws_organizations_organization.org.roots[0].id
}


# Declarative policy: enforced at the service level, account admins cannot change it
# https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_declarative_syntax.html
locals {
  ec2_declarative_policy = {
    ec2_attributes = merge(
      {
        exception_message = {
          "@@assign" = "Blocked by organization EC2 declarative policy, see aws-iam-management Terraform module."
        }
        # EBS snapshots cannot be shared publicly - existing public snapshots are treated as private
        snapshot_block_public_access = {
          state = { "@@assign" = "block_all_sharing" }
        }
      },
      var.vpc_block_public_access == "off" ? {} : {
        vpc_block_public_access = {
          internet_gateway_block = {
            mode               = { "@@assign" = var.vpc_block_public_access }
            exclusions_allowed = { "@@assign" = "enabled" }
          }
        }
      }
    )
  }
}

resource "aws_organizations_policy" "ec2-declarative" {
  name        = "ec2-declarative"
  description = "Block public sharing of EBS snapshots${var.vpc_block_public_access == "off" ? "" : " and VPC public access (${var.vpc_block_public_access})"}"
  content     = jsonencode(local.ec2_declarative_policy)
  type        = "DECLARATIVE_POLICY_EC2"

  depends_on = [aws_organizations_organization.org]
}

resource "aws_organizations_policy_attachment" "ec2-declarative" {
  policy_id = aws_organizations_policy.ec2-declarative.id
  target_id = aws_organizations_organization.org.roots[0].id
}
