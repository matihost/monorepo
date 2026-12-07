# Minimal AWS recommended setup with private subnet

Terraform scripts creating:

- private subnet

- bastion in private subnet, without public IP. It is reachable only over SSM Session Manager (SSH and HTTP proxy tunnelled via SSM).
  Bastion's SSH private key is stored in SSM Parameter Store (SecureString) and downloaded by bastion init script, it is not part of EC2 user data.
  Bastion ships its logs to CloudWatch Log Group created by Terraform, and downloads optional `software.zip` from S3 bucket created by Terraform.

- NAT instance (`t4g.small` by default, 2 GB of memory is enough for NAT init script, `t4g.nano` with 0.5 GB may not be, `nat_instance_type` variable) in public subnet to allow private subnet access internet.
  In production NAT Gateway should be used. NAT instance is the cheapest option: NAT Gateway costs 0.045$ per hour plus 0.045$ per GB.
  The instance type has to be allowed by organization SCP (see `aws-iam-management` `free-tier-ec2-only`).

- Free S3 and DynamoDB gateway VPC endpoints, always created. Both public and private subnets use them.

- SSM enablemend.

- (Optionally) SSM related VPC interface endpoints (`ssm`, `ssmmessages`, `ec2messages`) in a single AZ - to be able to SSM to private only EC2 instances
  when there is no NAT instance.

  **Warning**: off by default, enabled via `create_ssm_private_access_vpc_endpoints` variable flag.
  VPC interface endpoint costs 0.01$ per endpoint per AZ per hour, so 3 endpoints in one AZ cost about 22$ per month.
  It is not needed when private instances reach SSM through the NAT instance.

- VPC default security group has no rules (locked down). `external_access_range` is empty by default, which means no access
  from outside to NAT instance. Set it to your IP, for example `1.2.3.4/32`, to allow SSH to NAT instance.

- Ubuntu AMI is looked up in Canonical's public SSM parameter (`/aws/service/canonical/ubuntu/server/<ubuntu_release>/stable/current/<arch>/hvm/ebs-gp3/ami-id`).
  Set `ami_id` to use a specific AMI instead, for example where Canonical does not publish the parameter.

- (Optionally) VPC Flow Logs (`create_flow_logs` variable, off by default) delivered to an encrypted private S3 bucket `<account>-<env>-<region>-flow-logs`
  (Parquet, hourly partitions, deleted after `flow_logs_retention_days`, 30 by default). Only rejected traffic is captured by default (`flow_logs_traffic_type`: `REJECT`, `ACCEPT` or `ALL`).
  **Warning**: flow logs are not free (about 0.25$ per GB delivered to S3 plus storage), `ALL` traffic of a busy NAT instance can be costly.

- NAT instance hardening: IMDSv2 only (hop limit 1), encrypted root volume, security group allowing only VPC traffic (and `external_access_range` for SSH if set),
  sysctl hardening (no ICMP redirects, no source routing, SYN cookies, martians logging) and SSH with keys only and no root login.
  Access to the instance is possible over SSM Session Manager (`make nat-ssm-ssh`), so `external_access_range` can stay empty.

- (Optionally) plus sample webserver instance in private subnet.

Bastion node has no public IP and no inbound rules. It is reachable only via SSM Session Manager.
It reaches the Internet and AWS APIs (SSM, SSM Parameter Store, S3, CloudWatch) via the NAT instance.

Access to private webserver via HTTP is possible via tinyproxy on bastion - which can be accessed after setup SSM port forwarding to bastion (`make expose_bastion_proxy_locally`).

The setup is almost Free Tier: the NAT instance, bastion and all of the endpoints used by default are cheap, but not all of them are AWS Free Tier eligible (`t4g.small` NAT instance, public IPv4 address of NAT instance: about 3.65$ per month per region, EBS volumes and S3 storage above the free limits).

## Prerequisites

- Logged to AWS Account

```bash
aws configure
```

- Latest Terraform installed

## Usage

```bash
# setup VPC
make run ENV=dev MODE=apply

# ssh to bastion EC2 instance, tunnelled over SSM, uses ~/.ssh/id_rsa.aws.vm
make ssh

# SSM shell on bastion (no SSH key involved)
make bastion-ssm-ssh

# expose bastion's HTTP proxy on localhost:8888 (SSM port forwarding in the background), change port with PROXY_PORT=...
make expose_bastion_proxy_locally
make shutdown_local_bastion_proxy

# test private webserver, it creates tunnel to Bastion's Proxy and connects via it to private webserver intance
make test

# ssh to NAT EC2 instance
make nat-ssh

# shell on NAT EC2 instance over SSM
make nat-ssm-ssh

# ssh to webserver instance over SSM
make webserver-ssm-ssh

# show Terraform state
make show-state

# terminates all AWS resource created with apply task
make destroy
```

## Setup VPC peering

In order to setup VPC peering between all VPC within environment (within single AWS account only),
you need to:

```bash
# deploy all VPC w/o peering first
make run ENV=dev MODE=apply

# change stage/dev/us-east-1/terragrunt.hcl by uncommenting vpc_peering_regions
# then
make run-one ENV=dev REGION=us-east-1 MODE=apply

# change stage/dev/us-central-1/terragrunt.hcl by uncommenting   vpc_peering_acceptance_regions
# then
make run-one ENV=dev REGION=us-central-1 MODE=apply

# change stage/dev/us-east-1/terragrunt.hcl by uncommenting finish_peering
# then
make run-one ENV=dev REGION=us-east-1 MODE=apply
```

## Local prerequisites for SSM access

- [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) for AWS CLI.

## Bastion software.zip

Terraform creates `<account>-<env>-<region>-software` S3 bucket (not public, readable by any instance with the shared `EC2-Baseline` instance profile).
When `software_zip` input is set (see `stage/dev/eu-central-1/terragrunt.hcl`), the file is uploaded to the bucket.
Bastion and NAT instance init scripts download `software.zip` from the bucket if present and unpack it into `/opt/software`.
Bastion and NAT instance use the shared `EC2-Baseline` instance profile created by [aws-iam-linked](../aws-iam-linked) (apply it first). It allows SSM Session Manager, reading any S3 object in the account, CloudWatch agent and reading the bastion SSM parameters.
NAT instance downloads the software only after its NAT rules are in place.

If `software.zip` contains `software-install.sh` in the root of the archive (not inside a directory), the init script makes it executable
and runs it from `/opt/software` after unpacking. A failure of the script is only logged (exit code), it does not stop the rest of the init script.
Output goes to `/var/log/cloud-init-output.log` (and to the bastion's CloudWatch Log Group).
Bastion is replaced when its init script changes (`user_data_replace_on_change`), while changing `software.zip` content
only updates the S3 object - to make bastion or NAT instance pick it up, replace the instance.
