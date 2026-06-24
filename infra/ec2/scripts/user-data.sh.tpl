#!/bin/bash
# EC2 first-boot — installs Docker and prepares /opt/carwash (Amazon Linux 2023 aarch64).
set -euxo pipefail

dnf update -y
dnf install -y docker docker-compose-plugin aws-cli curl jq
systemctl enable --now docker
usermod -aG docker ec2-user

mkdir -p /opt/carwash
chown ec2-user:ec2-user /opt/carwash

touch /opt/carwash/.env
chmod 600 /opt/carwash/.env
chown ec2-user:ec2-user /opt/carwash/.env

echo "Car Wash API host ready. Copy compose + .env then run deploy.sh." >> /var/log/carwash-bootstrap.log
