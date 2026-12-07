data "aws_caller_identity" "current" {}

locals {
  # tflint-ignore: terraform_unused_declarations
  account_id = data.aws_caller_identity.current.account_id

  prefix = "${var.env}-${var.region}"
}

variable "env" {
  type        = string
  description = "Environment name"
}

variable "ssh_pub_key" {
  type        = string
  description = "The pem encoded SSH pub key for accessing VMs"
}

variable "ssh_key" {
  type        = string
  description = "The pem encoded SSH priv key to place on bastion"
}

variable "external_access_range" {
  default     = ""
  type        = string
  description = "CIDR (for example 1.2.3.4/32) allowed to access NAT instance via SSH and HTTP(S) security group. Empty (default) means no access from outside."
}

variable "create_sample_instance" {
  type        = bool
  default     = false
  description = "Whether to span single instance in private subnet"
}

variable "create_ssm_private_access_vpc_endpoints" {
  type        = bool
  default     = false
  description = "Whether to create VPC interface endpoints (ssm, ssmmessages, ec2messages) required to connect to EC2 instances w/o public IP via Systems Manager when there is no NAT. NAT instance already gives SSM access, so it is off by default. Costs about 0.01$ per endpoint per hour (3 endpoints in one AZ)."
}

variable "ec2_instance_type" {
  type        = string
  description = "Instance type for EC2 deployments"
  default     = "t3.micro"
}

variable "nat_instance_type" {
  type        = string
  description = "Instance type for NAT instance, has to match ec2_architecture"
  default     = "t4g.small"
}

variable "ec2_architecture" {
  type        = string
  description = "CPU architecture of EC2 deployments: arm64 or x86_64"
  default     = "x86_64"
}

variable "zone" {
  default     = "us-east-1a"
  type        = string
  description = "Preffered AWS AZ where resources need to placed, has to be compatible with region variable"
}

# tflint-ignore: terraform_unused_declarations
variable "partition" {
  type        = string
  description = "The AWS partition in which to create resources"
  default     = "aws"
}


# tflint-ignore: terraform_unused_declarations
variable "region" {
  default     = "us-east-1"
  type        = string
  description = "Preffered AWS region where resource need to be placed"
}


variable "vpc_ip_cidr_range" {
  type        = string
  description = "Regional VPC range"
}

variable "zones" {
  type = map(object({
    public_ip_cidr_range  = string
    private_ip_cidr_range = string
  }))
  description = "AWS zones for VPC Subnetworks Deployment"
}

variable "vpc_peering_regions" {
  type        = list(string)
  description = "AWS regions for each VPC peering connection will be created/requested"
  default     = []
}

variable "finish_peering" {
  type        = bool
  description = "Finish requester VPC peering initialization"
  default     = false
}

variable "vpc_peering_acceptance_regions" {
  type        = list(string)
  description = "AWS regions for each VPC peering connection request will be accepted"
  default     = []
}

variable "software_zip" {
  type        = string
  default     = ""
  description = "Path to software.zip uploaded to the software S3 bucket. Bastion downloads it on boot when it is present. Empty means no software.zip."
}

variable "bastion_log_retention_days" {
  type        = number
  default     = 7
  description = "Retention of bastion CloudWatch Log Group"
}

variable "bastion_proxy_local_port" {
  type        = number
  default     = 8888
  description = "Local port on which bastion's tinyproxy (port 8888 on bastion) is exposed via SSM port forwarding"
}

variable "ubuntu_release" {
  type        = string
  default     = "26.04"
  description = "Ubuntu release used to look up AMI in Canonical's public SSM parameters"
}

variable "ami_id" {
  type        = string
  default     = ""
  description = "Use this AMI instead of the Ubuntu AMI from Canonical's SSM parameter, for example in a partition where Canonical does not publish them"
}

variable "create_flow_logs" {
  type        = bool
  default     = false
  description = "Whether to create VPC Flow Logs delivered to a dedicated S3 bucket. Off by default: flow logs are paid (about 0.25$ per GB ingested to S3 plus storage, first 10 GB per month at lower price, public IPv4 and other charges excluded)."
}

variable "flow_logs_traffic_type" {
  type        = string
  default     = "REJECT"
  description = "Traffic captured by VPC Flow Logs: ACCEPT, REJECT or ALL. REJECT is the cheapest and enough to spot port scans and misconfigured access."

  validation {
    condition     = contains(["ACCEPT", "REJECT", "ALL"], var.flow_logs_traffic_type)
    error_message = "flow_logs_traffic_type has to be one of: ACCEPT, REJECT, ALL."
  }
}

variable "flow_logs_retention_days" {
  type        = number
  default     = 30
  description = "Number of days after which VPC Flow Logs are deleted from S3 bucket"
}
