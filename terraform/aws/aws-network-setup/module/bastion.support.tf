# Resources the bastion depends on: SSH key in SSM Parameter Store, CloudWatch Log Group,
# S3 bucket with software to install and bastion uses all of them via shared EC2-Baseline instance profile.

# SSH private key is NOT passed via user_data (it would be readable by anyone able to describe the instance
# and it would be exposed in plain text in EC2 metadata). Bastion reads it from SSM Parameter Store on boot.
# SecureString uses AWS managed key alias/aws/ssm - free of charge, unlike customer managed KMS key.
# The parameter value still lands in Terraform state (as ssh_key variable did before).
resource "aws_ssm_parameter" "bastion_ssh_key" {
  name        = "/${var.env}/${var.region}/bastion/ssh-private-key"
  description = "SSH private key placed on bastion, to connect to other private instances"
  type        = "SecureString"
  value       = var.ssh_key

  tags = {
    Name = "${local.prefix}-bastion-ssh-key"
  }
}

# Created by Terraform upfront, so that CloudWatch agent does not create it with never expiring retention
resource "aws_cloudwatch_log_group" "bastion" {
  name              = "/${var.env}/${var.region}/bastion"
  retention_in_days = var.bastion_log_retention_days

  tags = {
    Name = "${local.prefix}-bastion"
  }
}


# Bucket with software to be installed on bastion
resource "aws_s3_bucket" "software" {
  bucket = "${local.account_id}-${local.prefix}-software"

  force_destroy = true

  tags = {
    Name = "${local.prefix}-software"
  }
}

resource "aws_s3_bucket_public_access_block" "software" {
  bucket = aws_s3_bucket.software.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "software" {
  bucket = aws_s3_bucket.software.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_object" "software" {
  count = var.software_zip != "" ? 1 : 0

  bucket = aws_s3_bucket.software.id
  key    = "software.zip"
  source = var.software_zip
  etag   = filemd5(var.software_zip)

  content_type = "application/zip"
}


# Bastion and NAT instance use the shared EC2-Baseline instance profile (see profile.tf):
# SSM Session Manager, read access to S3, CloudWatch agent and bastion SSM parameters.

output "software_bucket" {
  description = "S3 bucket with software to be installed on bastion"
  value       = aws_s3_bucket.software.id
}

output "bastion_log_group" {
  description = "CloudWatch Log Group with bastion logs"
  value       = aws_cloudwatch_log_group.bastion.name
}
