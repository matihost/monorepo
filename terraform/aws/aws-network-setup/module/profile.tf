# Shared instance profile for bastion, NAT instance and sample webserver.
# Created in aws-iam-linked module (apply it first). It allows:
# SSM Session Manager, read of any S3 object in the account (software.zip), CloudWatch agent, bastion SSM parameters.
data "aws_iam_instance_profile" "ec2-baseline" {
  name = "EC2-Baseline"
}
