locals {
  current_ip         = "${run_cmd("--terragrunt-quiet", "dig", "+short", "myip.opendns.com", "@resolver1.opendns.com")}"
  pub_ssh            = try(file("~/.ssh/id_rsa.aws.vm.pub"), get_env("SSH_PUB", ""))
  ssh_key            = try(file("~/.ssh/id_rsa.aws.vm"), get_env("SSH_PRIV", ""))
  user_data_template = file("ec2.cloud-init.tpl")
}

include "root" {
  path = find_in_parent_folders("eusc.hcl")
}

terraform {
  # https://github.com/gruntwork-io/terragrunt/issues/1675
  source = "${find_in_parent_folders("module")}///"
}


inputs = {
  env                   = "dev"
  name                  = "ubuntu"
  vpc                   = "default"
  subnet                = "default"
  region                = "eusc-de-east-1"
  zone                  = "eusc-de-east-1a"
  ssh_pub_key           = local.pub_ssh
  ssh_key               = local.ssh_key
  external_access_range = "${local.current_ip}/32"
  instance_profile      = "EC2-Baseline"
  ec2_instance_type     = "t4g.small" # or t3.micro
  ec2_architecture      = "arm64"     # or x86_64
  ec2_ami_name_query    = "ubuntu/images/hvm-ssd-*/ubuntu-resolute-26.04-*-server-*"
  ec2_ami_account_alias = "amazon"
  user_data_template    = local.user_data_template
  aws_tags = {
    Env    = "dev"
    Region = "eusc-de-east-1"
    Module = "eusc-de-east-1a"
  }
}
