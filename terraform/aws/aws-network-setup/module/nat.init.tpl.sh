#!/usr/bin/env bash
apt -y update
apt -y install bash-completion vim bind9-dnsutils less plocate iputils-ping ncat firewalld

sysctl -w net.ipv4.ip_forward=1
echo 'net.ipv4.ip_forward=1' >/etc/sysctl.d/30-nat-forward.conf

# Hardening: NAT instance forwards traffic, so it must not accept or send ICMP redirects nor source routed packets,
# and it should resist SYN floods and spoofed sources (log martians)
cat >/etc/sysctl.d/31-nat-hardening.conf <<'SYSCTL'
net.ipv4.conf.all.send_redirects=0
net.ipv4.conf.default.send_redirects=0
net.ipv4.conf.all.accept_redirects=0
net.ipv4.conf.default.accept_redirects=0
net.ipv6.conf.all.accept_redirects=0
net.ipv6.conf.default.accept_redirects=0
net.ipv4.conf.all.accept_source_route=0
net.ipv4.conf.default.accept_source_route=0
net.ipv4.icmp_echo_ignore_broadcasts=1
net.ipv4.tcp_syncookies=1
net.ipv4.conf.all.log_martians=1
SYSCTL
sysctl --system >/dev/null

# Hardening: SSH with keys only, no root login (SSM Session Manager is the main way to access the instance)
cat >/etc/ssh/sshd_config.d/10-hardening.conf <<'SSHD'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
X11Forwarding no
MaxAuthTries 3
SSHD
systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true

# shellcheck disable=SC2034
TOKEN="$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")"
# shellcheck disable=SC2034
external_interface_ip="$(curl -H "X-aws-ec2-metadata-token: $${TOKEN}" -v http://169.254.169.254/latest/meta-data/local-ipv4 2>/dev/null)"

# shellcheck disable=SC2154
firewall-cmd --zone=trusted --add-source="${private_cidr}"
firewall-cmd --direct --add-rule ipv4 nat POSTROUTING 0 -s "${private_cidr}" ! -d "${private_cidr}" -j SNAT --to "$${external_interface_ip}"
firewall-cmd --runtime-to-permanent

apt -y install unzip awscli
# software.zip is optional: it is present on the bucket only when software_zip variable is set.
# software-install.sh is optional too: when software.zip contains it in its root, it is run after unpacking.
# shellcheck disable=SC2154
if aws s3api head-object --region "${region}" --bucket "${software_bucket}" --key software.zip >/dev/null 2>&1; then
  mkdir -p /opt/software
  if aws s3 cp --region "${region}" "s3://${software_bucket}/software.zip" /opt/software/software.zip &&
    unzip -o /opt/software/software.zip -d /opt/software; then
    if [ -f /opt/software/software-install.sh ]; then
      chmod +x /opt/software/software-install.sh
      # a failing install script must not fail the rest of the init script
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
