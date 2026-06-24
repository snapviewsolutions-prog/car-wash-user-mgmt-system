data "aws_ami" "al2023_arm" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023*-arm64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  ecr_image = "${aws_ecr_repository.api.repository_url}:latest"
  user_data = file("${path.module}/../scripts/user-data.sh.tpl")
}

resource "aws_instance" "api" {
  ami                    = data.aws_ami.al2023_arm.id
  instance_type          = var.instance_type
  iam_instance_profile   = aws_iam_instance_profile.api_ec2.name
  vpc_security_group_ids = [aws_security_group.api.id]
  key_name               = var.ssh_key_name != "" ? var.ssh_key_name : null

  user_data = local.user_data

  root_block_device {
    volume_size = var.root_volume_gb
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  tags = {
    Name      = "${var.name_prefix}-api"
    ManagedBy = "carwash-ec2-terraform"
  }

  lifecycle {
    ignore_changes = [ami]
  }
}

resource "aws_eip" "api" {
  count  = var.enable_elastic_ip ? 1 : 0
  domain = "vpc"

  tags = {
    Name = "${var.name_prefix}-api"
  }
}

resource "aws_eip_association" "api" {
  count         = var.enable_elastic_ip ? 1 : 0
  instance_id   = aws_instance.api.id
  allocation_id = aws_eip.api[0].id
}
