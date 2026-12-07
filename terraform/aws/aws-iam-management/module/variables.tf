data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
}

# tflint-ignore: terraform_unused_declarations
variable "zone" {
  default     = "us-east-1a"
  type        = string
  description = "Preffered AWS AZ where resources need to placed, has to be compatible with region variable"
}

# tflint-ignore: terraform_unused_declarations
variable "region" {
  default     = "us-east-1"
  type        = string
  description = "Preffered AWS region where resource need to be placed"
}

variable "allowed_regions" {
  default     = ["us-east-1", "eu-central-1"]
  type        = list(string)
  description = "AWS regions allowed in member accounts (SCP denies all other regions, except global services). Empty list disables the region SCP."
}

variable "deny_member_root_user" {
  default     = true
  type        = bool
  description = "SCP denying the root user in member accounts. WARNING: it may also block centralized root access sessions (sts:AssumeRoot) - set to false to be able to use them."
}

variable "vpc_block_public_access" {
  default     = "off"
  type        = string
  description = "VPC Block Public Access mode enforced by EC2 declarative policy: off, block_ingress or block_bidirectional. WARNING: public instances (i.e. NAT instance) lose internet access unless excluded in the account owning the VPC (and exclusions are allowed by this policy)."

  validation {
    condition     = contains(["off", "block_ingress", "block_bidirectional"], var.vpc_block_public_access)
    error_message = "vpc_block_public_access has to be one of: off, block_ingress, block_bidirectional."
  }
}

variable "security_account_id" {
  default     = ""
  type        = string
  description = "ID of the member account which stores organization logs. When set, Organization CloudTrail is created and delivers to S3 bucket in this account. Empty (default) disables it."

  validation {
    condition     = var.security_account_id == "" || can(regex("^[0-9]{12}$", var.security_account_id))
    error_message = "security_account_id has to be empty or 12 digit AWS account ID."
  }
}

variable "security_account_role_name" {
  default     = "OrganizationAccountAccessRole"
  type        = string
  description = "Role in the security account which management account assumes to create the S3 bucket (OrganizationAccountAccessRole exists in accounts created via AWS Organizations)."
}

variable "cloudtrail_retention_days" {
  default     = 365
  type        = number
  description = "Number of days after which Organization CloudTrail logs are deleted from the S3 bucket"
}
