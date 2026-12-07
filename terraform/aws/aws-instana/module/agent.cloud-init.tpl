#cloud-config
# EC2 location of cloud-init configuration: /var/lib/cloud/instance/cloud-config.txt
# Cloud-init output logs: /var/log/cloud-init-output.log
---
repo_update: true
repo_upgrade: all

packages:
 - plocate

write_files:
  - path: /usr/local/bin/install-software.sh
    permissions: '0755'
    content: |
      #!/usr/bin/env bash
      # Optional step, it never fails the instance init:
      # download software.zip from the software bucket, unpack it and run software-install.sh (if the package has one)
      BUCKET="${software_bucket}"
      REGION="${region}"
      DIR=/opt/software

      if ! command -v aws >/dev/null 2>&1 || ! command -v unzip >/dev/null 2>&1; then
        apt-get install -y unzip awscli >/dev/null 2>&1 || true
      fi
      if ! command -v aws >/dev/null 2>&1 || ! command -v unzip >/dev/null 2>&1; then
        echo "aws cli or unzip not available, skipping software install"
        exit 0
      fi
      if ! aws s3api head-object --region "$REGION" --bucket "$BUCKET" --key software.zip >/dev/null 2>&1; then
        echo "software.zip not present in s3://$BUCKET (or bucket not accessible), skipping"
        exit 0
      fi
      mkdir -p "$DIR"
      if ! aws s3 cp --region "$REGION" "s3://$BUCKET/software.zip" "$DIR/software.zip" || ! unzip -o "$DIR/software.zip" -d "$DIR"; then
        echo "software.zip download or unpack failed, skipping"
        exit 0
      fi
      if [ ! -f "$DIR/software-install.sh" ]; then
        echo "software-install.sh not present in software.zip, skipping"
        exit 0
      fi
      chmod +x "$DIR/software-install.sh"
      (cd "$DIR" && ./software-install.sh) || echo "software-install.sh failed with exit code $?"
      exit 0
  - path: /tmp/init.sh
    content: |
      # install Instana Agent
      INSTANA_TOKEN="${vars[0]}"
      INSTANA_ENDPOINT="${vars[1]}"
      curl -o setup_agent.sh https://setup.instana.io/agent \
        && chmod 700 ./setup_agent.sh \
        && sudo ./setup_agent.sh -y -a "$${INSTANA_TOKEN}" -m aws -t dynamic -e "$${INSTANA_ENDPOINT}" -s

# cloud-init creates a final script in: /var/lib/cloud/instance/scripts/runcmd
runcmd:
 - echo -n "${ssh_pub}" |base64 -d > /home/ubuntu/.ssh/id_rsa.pub
 - echo -n "${ssh_key}" |base64 -d > /home/ubuntu/.ssh/id_rsa
 - cat /home/ubuntu/.ssh/id_rsa.pub >> /home/ubuntu/.ssh/authorized_keys
 - 'chown ubuntu:ubuntu /home/ubuntu/.ssh/id_rsa*'
 - chmod 400 /home/ubuntu/.ssh/id_rsa
 - chmod +x /tmp/init.sh
 - /tmp/init.sh
 - /usr/local/bin/install-software.sh
