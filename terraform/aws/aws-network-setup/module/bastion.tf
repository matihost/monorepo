resource "aws_key_pair" "vm_key" {
  key_name   = "${local.prefix}-bastion-ssh"
  public_key = var.ssh_pub_key
}

locals {
  # Canonical's public SSM parameter uses Debian architecture names
  ubuntu_ami_architecture = var.ec2_architecture == "arm64" ? "arm64" : "amd64"
}

# Latest Ubuntu AMI published by Canonical as public SSM parameter:
# https://documentation.ubuntu.com/aws/aws-how-to/instances/find-ubuntu-images/
# aws ssm get-parameters --names /aws/service/canonical/ubuntu/server/26.04/stable/current/arm64/hvm/ebs-gp3/ami-id
data "aws_ssm_parameter" "ubuntu_ami" {
  count = var.ami_id == "" ? 1 : 0

  name = "/aws/service/canonical/ubuntu/server/${var.ubuntu_release}/stable/current/${local.ubuntu_ami_architecture}/hvm/ebs-gp3/ami-id"
}

locals {
  ami_id = var.ami_id != "" ? var.ami_id : nonsensitive(data.aws_ssm_parameter.ubuntu_ami[0].value)
}

resource "aws_security_group" "internal_access" {
  name        = "${local.prefix}-ssh-http-from-internal"
  description = "Allow HTTP(s) & SSH access from internal only"

  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${local.prefix}-ssh-http-from-vpc"
  }

  ingress {
    description = "HTTP from internal"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]
  }
  ingress {
    description = "HTTPS from internal"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]
  }
  ingress {
    description = "SSH from internal"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"]
  }

  # Terraform removed default egress ALLOW_ALL rule
  # It has to be explicitely added
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}


resource "aws_instance" "bastion_vm" {
  ami           = local.ami_id
  instance_type = var.ec2_instance_type
  # private subnet, no public IP: reachable only over SSM Session Manager
  # outbound traffic (SSM, SSM Parameter Store, S3, CloudWatch, apt) goes via the NAT instance
  subnet_id = aws_subnet.private[var.zone].id
  # Terraform ignores associate_public_ip_address = false when the subnet assigns public IPs (private subnet does not)
  associate_public_ip_address = false
  key_name                    = aws_key_pair.vm_key.key_name
  vpc_security_group_ids      = [aws_security_group.internal_access.id]
  iam_instance_profile        = data.aws_iam_instance_profile.ec2-baseline.name

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required" # IMDSv2 only
    # 1: only processes on the instance itself need IMDS (no containers)
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted = true
  }

  user_data = templatefile("${path.module}/bastion.cloud-init.tpl", {
    ssh_key_parameter = aws_ssm_parameter.bastion_ssh_key.name,
    ssh_pub           = base64encode(var.ssh_pub_key),
    log_group         = aws_cloudwatch_log_group.bastion.name,
    software_bucket   = aws_s3_bucket.software.id,
    region            = var.region,
    }
  )
  # replace instance when init script changes, otherwise cloud-init does not rerun
  user_data_replace_on_change = true

  tags = {
    Name = "${local.prefix}-bastion"
  }

  # NAT instance has to be up and routed before bastion boots - the init script needs internet and AWS APIs
  depends_on = [
    aws_route_table_association.private,
    aws_route.nat-nat,
    aws_ssm_parameter.bastion_ssh_key,
  ]
}

output "bastion_id" {
  value = aws_instance.bastion_vm.id
}

output "bastion_private_ip" {
  value = aws_instance.bastion_vm.private_ip
}

output "bastion_ssh" {
  description = "Connect to bastion over SSM Session Manager (no public IP, no inbound ports)"
  value = format(
    "ssh -o ServerAliveInterval=60 -o ServerAliveCountMax=3 -o StrictHostKeyChecking=accept-new -i ~/.ssh/id_rsa.aws.vm -o ProxyCommand=\"aws ssm start-session --region %s --target %%h --document-name AWS-StartSSHSession --parameters portNumber=%%p\" ubuntu@%s",
    var.region, aws_instance.bastion_vm.id
  )
}

output "bastion_ssm" {
  description = "Open SSM Session Manager shell on bastion (no SSH key needed)"
  value       = format("aws ssm start-session --region %s --target %s", var.region, aws_instance.bastion_vm.id)
}

output "expose_bastion_proxy_locally" {
  description = "Exposes bastion tinyproxy on localhost:8888 over SSM port forwarding (no SSH), sample: HTTP_PROXY=localhost:8888 curl http://private_server"
  value = format(
    "aws ssm start-session --region %s --target %s --document-name AWS-StartPortForwardingSession --parameters portNumber=8888,localPortNumber=%d",
    var.region, aws_instance.bastion_vm.id, var.bastion_proxy_local_port
  )
}
