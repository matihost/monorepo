#cloud-config
# EC2 location of cloud-init configuration: /var/lib/cloud/instance/cloud-config.txt
# Cloud-init output logs: /var/log/cloud-init-output.log
---
repo_update: true
repo_upgrade: all

packages:
 - tinyproxy
 - postgresql-client
 - unzip
 - awscli

write_files:
 - path: /usr/local/bin/install-software.sh
   permissions: '0755'
   content: |
     #!/usr/bin/env bash
     # software.zip is present on the bucket only when software_zip variable is set.
     # software-install.sh is run when software.zip contains it in its root.
     if aws s3api head-object --region ${region} --bucket ${software_bucket} --key software.zip >/dev/null 2>&1; then
       mkdir -p /opt/software
       if aws s3 cp --region ${region} s3://${software_bucket}/software.zip /opt/software/software.zip &&
         unzip -o /opt/software/software.zip -d /opt/software; then
         if [ -f /opt/software/software-install.sh ]; then
           chmod +x /opt/software/software-install.sh
           # a failing install script must not fail the rest of the init
           (cd /opt/software && ./software-install.sh) || echo "software-install.sh failed with exit code $?"
         else
           echo "software-install.sh not present in software.zip, skipping"
         fi
       else
         echo "software.zip download or unpack failed, skipping"
       fi
     else
       echo "software.zip not present in s3://${software_bucket}, skipping"
     fi
 - path: /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
   permissions: '0644'
   content: |
     {
       "agent": { "metrics_collection_interval": 60, "run_as_user": "root" },
       "logs": {
         "logs_collected": {
           "files": {
             "collect_list": [
               { "file_path": "/var/log/syslog", "log_group_name": "${log_group}", "log_stream_name": "{instance_id}/syslog" },
               { "file_path": "/var/log/auth.log", "log_group_name": "${log_group}", "log_stream_name": "{instance_id}/auth" },
               { "file_path": "/var/log/cloud-init-output.log", "log_group_name": "${log_group}", "log_stream_name": "{instance_id}/cloud-init-output" },
               { "file_path": "/var/log/amazon/ssm/amazon-ssm-agent.log", "log_group_name": "${log_group}", "log_stream_name": "{instance_id}/ssm-agent" }
             ]
           }
         }
       },
       "metrics": {
         "append_dimensions": { "InstanceId": "$${aws:InstanceId}" },
         "metrics_collected": {
           "mem": { "measurement": ["mem_used_percent"] },
           "disk": { "measurement": ["used_percent"], "resources": ["/"] }
         }
       }
     }

# cloud-init creates a final script in: /var/lib/cloud/instance/scripts/runcmd
# Every command is a separate step so one failure (for example missing software.zip) does not skip the rest
runcmd:
 - echo -n "${ssh_pub}" |base64 -d > /home/ubuntu/.ssh/id_rsa.pub
 - cat /home/ubuntu/.ssh/id_rsa.pub >> /home/ubuntu/.ssh/authorized_keys
 - aws ssm get-parameter --region ${region} --name "${ssh_key_parameter}" --with-decryption --query Parameter.Value --output text > /home/ubuntu/.ssh/id_rsa
 - 'chown ubuntu:ubuntu /home/ubuntu/.ssh/id_rsa*'
 - chmod 400 /home/ubuntu/.ssh/id_rsa
 # CloudWatch agent from AWS regional S3 bucket (reachable via NAT instance)
 - 'ARCH=$(dpkg --print-architecture); curl -sS --fail -o /tmp/amazon-cloudwatch-agent.deb "https://amazoncloudwatch-agent-${region}.s3.${region}.amazonaws.com/ubuntu/$ARCH/latest/amazon-cloudwatch-agent.deb" && dpkg -i -E /tmp/amazon-cloudwatch-agent.deb'
 - /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a fetch-config -m ec2 -s -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
 # software.zip and software-install.sh inside it are optional
 - /usr/local/bin/install-software.sh
