# Optional Organization CloudTrail: logs management events of all accounts in the organization
# (including the management account) into S3 bucket in the security account.
# Enabled only when security_account_id variable is set.
#
# First copy of management events is free (CloudTrail Event history is free as well), S3 storage is paid (pennies, see lifecycle).

locals {
  cloudtrail_enabled = var.security_account_id != ""
  cloudtrail_name    = "organization"
  cloudtrail_bucket  = "${var.security_account_id}-organization-cloudtrail"
  # ARN built by hand (instead of aws_cloudtrail.org.arn) to avoid dependency cycle with bucket policy
  cloudtrail_arn = "arn:aws:cloudtrail:${var.region}:${local.account_id}:trail/${local.cloudtrail_name}"
}

# Provider operating in the security account: management account assumes a role there
# (OrganizationAccountAccessRole exists in every account created via AWS Organizations)
provider "aws" {
  alias  = "security"
  region = var.region

  dynamic "assume_role" {
    for_each = local.cloudtrail_enabled ? [1] : []

    content {
      role_arn     = "arn:aws:iam::${var.security_account_id}:role/${var.security_account_role_name}"
      session_name = "aws-iam-management-cloudtrail"
    }
  }
}

resource "aws_s3_bucket" "cloudtrail" {
  count    = local.cloudtrail_enabled ? 1 : 0
  provider = aws.security

  bucket        = local.cloudtrail_bucket
  force_destroy = false

  tags = {
    Name = "organization-cloudtrail"
  }
}

resource "aws_s3_bucket_public_access_block" "cloudtrail" {
  count    = local.cloudtrail_enabled ? 1 : 0
  provider = aws.security

  bucket = aws_s3_bucket.cloudtrail[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "cloudtrail" {
  count    = local.cloudtrail_enabled ? 1 : 0
  provider = aws.security

  bucket = aws_s3_bucket.cloudtrail[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "cloudtrail" {
  count    = local.cloudtrail_enabled ? 1 : 0
  provider = aws.security

  bucket = aws_s3_bucket.cloudtrail[0].id

  rule {
    id     = "expire-logs"
    status = "Enabled"

    filter {}

    expiration {
      days = var.cloudtrail_retention_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "cloudtrail_bucket" {
  count = local.cloudtrail_enabled ? 1 : 0

  statement {
    sid       = "AWSCloudTrailAclCheck"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.cloudtrail[0].arn]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.cloudtrail_arn]
    }
  }

  statement {
    sid     = "AWSCloudTrailWrite"
    actions = ["s3:PutObject"]
    resources = [
      "${aws_s3_bucket.cloudtrail[0].arn}/AWSLogs/${local.account_id}/*",
      "${aws_s3_bucket.cloudtrail[0].arn}/AWSLogs/${aws_organizations_organization.org.id}/*",
    ]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.cloudtrail_arn]
    }
  }

  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.cloudtrail[0].arn, "${aws_s3_bucket.cloudtrail[0].arn}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "cloudtrail" {
  count    = local.cloudtrail_enabled ? 1 : 0
  provider = aws.security

  bucket = aws_s3_bucket.cloudtrail[0].id
  policy = data.aws_iam_policy_document.cloudtrail_bucket[0].json

  depends_on = [aws_s3_bucket_public_access_block.cloudtrail]
}

resource "aws_cloudtrail" "organization" {
  count = local.cloudtrail_enabled ? 1 : 0

  name                          = local.cloudtrail_name
  s3_bucket_name                = aws_s3_bucket.cloudtrail[0].id
  is_organization_trail         = true
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  depends_on = [
    aws_s3_bucket_policy.cloudtrail,
    aws_organizations_organization.org,
  ]
}

output "organization_cloudtrail_bucket" {
  description = "S3 bucket in the security account with Organization CloudTrail logs (empty when disabled)"
  value       = local.cloudtrail_enabled ? aws_s3_bucket.cloudtrail[0].id : ""
}
