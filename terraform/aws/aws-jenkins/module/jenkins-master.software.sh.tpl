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
