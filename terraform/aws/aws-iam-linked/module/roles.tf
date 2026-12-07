
resource "aws_iam_role" "s3all" {
  name = "s3all"

  assume_role_policy = <<-EOF
  {
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Principal": {
          "Service": "ec2.amazonaws.com"
        },
        "Action": "sts:AssumeRole"
      },
      {
        "Effect": "Allow",
        "Principal": {
          "Service": "pods.eks.amazonaws.com"
        },
        "Action": [
          "sts:AssumeRole",
          "sts:TagSession"
        ]
      }
    ]
  }
  EOF
}

resource "aws_iam_role_policy_attachment" "s3all-attach" {
  role       = aws_iam_role.s3all.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/AmazonS3FullAccess"
}

resource "aws_iam_instance_profile" "s3all" {
  name = "s3all"
  role = aws_iam_role.s3all.name
}

resource "aws_iam_role" "s3reader" {
  name = "s3reader"

  assume_role_policy = <<-EOF
  {
    "Version": "2012-10-17",
    "Statement": [
      {
        "Effect": "Allow",
        "Principal": {
          "Service": "ec2.amazonaws.com"
        },
        "Action": "sts:AssumeRole"
      }
    ]
  }
  EOF
}

resource "aws_iam_role_policy_attachment" "s3reader-attach" {
  role       = aws_iam_role.s3reader.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

resource "aws_iam_instance_profile" "s3reader" {
  name = "s3reader"
  role = aws_iam_role.s3reader.name
}


resource "aws_iam_role" "lambda-basic" {
  name               = "lambda-basic"
  description        = "Allow lambda to access VPC resources, S3 objects, and CloudWatch logs"
  assume_role_policy = <<-EOF
  {
    "Version": "2012-10-17",
    "Statement": [
      {
        "Action": "sts:AssumeRole",
        "Principal": {
          "Service": "lambda.amazonaws.com"
        },
        "Effect": "Allow",
        "Sid": ""
      }
    ]
  }
  EOF
}

# Provides Put, Get access to S3 and full access to CloudWatch Logs.
resource "aws_iam_role_policy_attachment" "lambda-basic-lambda-execute" {
  role       = aws_iam_role.lambda-basic.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/AWSLambdaExecute"
}

# Provides minimum permissions for a Lambda function to execute while accessing a resource within a VPC - create, describe, delete network interfaces and write permissions to CloudWatch Logs.
resource "aws_iam_role_policy_attachment" "lambda-basic-vpc-access" {
  role       = aws_iam_role.lambda-basic.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}





# Role ami-builder which can be assumed by any user in the account or EC2 instance profiles
resource "aws_iam_role" "amiBuilder" {
  name = "ami-builder"

  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "",
      "Effect": "Allow",
      "Principal": {
        "AWS": "${local.account_id}"
      },
      "Action": "sts:AssumeRole"
    },
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "ec2.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF
}

resource "aws_iam_role_policy_attachment" "amiBuilderPolicyAttachment" {
  role       = aws_iam_role.amiBuilder.name
  policy_arn = aws_iam_policy.amiBuilder.arn
}


resource "aws_iam_role_policy_attachment" "amiBuilderToPassInstanceProfile" {
  role       = aws_iam_role.amiBuilder.name
  policy_arn = aws_iam_policy.passInstanceProfile.arn
}


# Allowing access from current and management account
# Lack of MFA presence - b/c with SSO it is not present:
# Details:
#  https://repost.aws/questions/QUqgjWSTfJRweHXaD1keQC0A/cross-account-access-not-possible-to-switch-role-when-this-one-has-mfa-enabled
resource "aws_iam_role" "read-only" {
  name = "ReadOnlyAccess"

  assume_role_policy = <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": [ "${local.account_id}", "${local.org_management_account_id}" ]
            },
            "Action": "sts:AssumeRole"
        },
        {
          "Effect": "Allow",
          "Principal": {
            "Service": "ts.amazonaws.com"
          },
          "Action": "sts:AssumeRole"
        }
    ]
}
EOF
}

resource "aws_iam_role_policy_attachment" "read-only-attachment" {
  role       = aws_iam_role.read-only.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "support-attachment" {
  role       = aws_iam_role.read-only.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/AWSSupportAccess"
}

resource "aws_iam_role_policy_attachment" "tools-attachment" {
  role       = aws_iam_role.read-only.name
  policy_arn = aws_iam_policy.tools-access.arn
}


resource "aws_iam_role" "admin" {
  name = "FullAdminAccess"

  assume_role_policy = <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": "${local.account_id}"
            },
            "Action": "sts:AssumeRole",
            "Condition": {
                "Bool": {
                    "aws:MultiFactorAuthPresent": "true"
                }
            }
        }
    ]
}
EOF
}

resource "aws_iam_role_policy_attachment" "admin-attachment" {
  role       = aws_iam_role.admin.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/AdministratorAccess"
}


resource "aws_iam_role" "default_host_management" {
  name = "DefaultHostManagement"

  assume_role_policy = <<-EOF
  {
      "Version": "2012-10-17",
      "Statement": [
          {
              "Effect": "Allow",
              "Principal": {
                  "Service": "ssm.amazonaws.com"
              },
              "Action": "sts:AssumeRole"
          }
      ]
  }
  EOF
}

resource "aws_iam_role_policy_attachment" "default_host_management" {
  role       = aws_iam_role.default_host_management.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/AmazonSSMManagedEC2InstanceDefaultPolicy"
}


# To connect/ssh to EC2 via SSM
# EC2 has to be either:
# public facing (be in public subnet)
# or
# it can be private only but
# DefaultHostManagement is configured in the region (defined in aws-network-setup module)
# (so that instance profile attached to EC2 instance automatically has necessary permission to use SSM
# or explicitely add instance profile to EC2 containing minimally AmazonSSMManagedInstanceCore policy (like this EC2-Baseline role)
#
# WARNING:
# Depending on SSM settings:
# https://us-east-1.console.aws.amazon.com/systems-manager/session-manager/preferences?region=us-east-1#
# whether SSM populates logs to CloudWatch or encrypted S3
# then more IAM privileges needed to be applied on either DefaultHostManagement role or instance profile attached to EC2:
# https://repost.aws/knowledge-center/ssm-session-manager-failures
resource "aws_iam_role" "ec2-baseline" {
  name               = "EC2-Baseline"
  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": {
    "Effect": "Allow",
    "Principal": {"Service": "ec2.amazonaws.com"},
    "Action": "sts:AssumeRole"
  }
}
EOF
}

resource "aws_iam_instance_profile" "ec2-baseline" {
  name = "EC2-Baseline"
  role = aws_iam_role.ec2-baseline.name
}


resource "aws_iam_role_policy_attachment" "ec2-baseline" {
  role       = aws_iam_role.ec2-baseline.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# Read any object from any S3 bucket in the account,
# i.e. software.zip from <accountid>-<env>-<region>-software bucket downloaded by instances init scripts
resource "aws_iam_role_policy_attachment" "ec2-baseline-s3-read" {
  role       = aws_iam_role.ec2-baseline.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

# CloudWatch Agent: ship metrics and logs (including creating Log Groups/Streams)
resource "aws_iam_role_policy_attachment" "ec2-baseline-cloudwatch" {
  role       = aws_iam_role.ec2-baseline.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/CloudWatchAgentServerPolicy"
}

# Read any SSM parameter in the account - i.e. bastion init script obtains its SSH key this way.
# SecureString encrypted with AWS managed key alias/aws/ssm needs no explicit kms:Decrypt
# (customer managed KMS key would require kms:Decrypt on that key as well).
data "aws_iam_policy_document" "ec2-baseline" {
  statement {
    sid       = "ReadSsmParameters"
    actions   = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
    resources = ["arn:${var.partition}:ssm:*:${local.account_id}:parameter/*"]
  }
}

# Custom part of the EC2 baseline, kept as managed policy so that roles of other EC2 instances
# (which need own role, i.e. aws-instana) can attach it as well
resource "aws_iam_policy" "ec2-baseline" {
  name        = "EC2-Baseline"
  description = "EC2 baseline: read any SSM parameter in the account. Complements AWS managed SSM, S3 read-only and CloudWatch agent policies"
  policy      = data.aws_iam_policy_document.ec2-baseline.json
}

resource "aws_iam_role_policy_attachment" "ec2-baseline-custom" {
  role       = aws_iam_role.ec2-baseline.name
  policy_arn = aws_iam_policy.ec2-baseline.arn
}


resource "aws_iam_policy" "iam-permissions-boundary" {
  description = "Permission boundary policy to prevent privilege escalation"
  name        = "IAMFullAccessPermissionsBoundary"

  policy = <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "IAMAccess",
            "Effect": "Allow",
            "Action": "iam:*",
            "Resource": "*"
        },
        {
            "Sid": "DenyPermBoundaryIAMPolicyAlteration",
            "Effect": "Deny",
            "Action": [
                "iam:DeletePolicy",
                "iam:DeletePolicyVersion",
                "iam:CreatePolicyVersion",
                "iam:SetDefaultPolicyVersion"
            ],
            "Resource": [
                "arn:${var.partition}:iam::${local.account_id}:policy/IAMFullAccessPermissionsBoundary"
            ]
        },
        {
            "Sid": "DenyRemovalOfPermBoundaryFromAnyUserOrRole",
            "Effect": "Deny",
            "Action": [
                "iam:DeleteUserPermissionsBoundary",
                "iam:DeleteRolePermissionsBoundary"
            ],
            "Resource": [
                "arn:${var.partition}:iam::${local.account_id}:user/*",
                "arn:${var.partition}:iam::${local.account_id}:role/*"
            ],
            "Condition": {
                "StringEquals": {
                    "iam:PermissionsBoundary": "arn:${var.partition}:iam::${local.account_id}:policy/IAMFullAccessPermissionsBoundary"
                }
            }
        },
        {
            "Sid": "DenyAccessIfRequiredPermBoundaryIsNotBeingApplied",
            "Effect": "Deny",
            "Action": [
                "iam:PutUserPermissionsBoundary",
                "iam:PutRolePermissionsBoundary"
            ],
            "Resource": [
                "arn:${var.partition}:iam::${local.account_id}:user/*",
                "arn:${var.partition}:iam::${local.account_id}:role/*"
            ],
            "Condition": {
                "StringNotEquals": {
                    "iam:PermissionsBoundary": "arn:${var.partition}:iam::${local.account_id}:policy/IAMFullAccessPermissionsBoundary"
                }
            }
        },
        {
            "Sid": "DenyUserAndRoleCreationWithOutPermBoundary",
            "Effect": "Deny",
            "Action": [
                "iam:CreateUser",
                "iam:CreateRole"
            ],
            "Resource": [
                "arn:${var.partition}:iam::${local.account_id}:user/*",
                "arn:${var.partition}:iam::${local.account_id}:role/*"
            ],
            "Condition": {
                "StringNotEquals": {
                    "iam:PermissionsBoundary": "arn:${var.partition}:iam::${local.account_id}:policy/IAMFullAccessPermissionsBoundary"
                }
            }
        }
    ]
}
EOF
}


resource "aws_iam_role" "iam-admin" {
  name = "IAMAdminAccess"

  assume_role_policy = <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "AWS": "${local.account_id}"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF

  permissions_boundary = aws_iam_policy.iam-permissions-boundary.arn
}

resource "aws_iam_role_policy_attachment" "iam-admin-fullaccess" {
  role       = aws_iam_role.iam-admin.name
  policy_arn = "arn:${var.partition}:iam::aws:policy/IAMFullAccess"
}
