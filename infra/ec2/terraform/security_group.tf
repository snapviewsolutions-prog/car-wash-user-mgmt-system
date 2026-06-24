resource "aws_security_group" "api" {
  name        = "${var.name_prefix}-api-ec2"
  description = "Car Wash API EC2 - no public API port; optional SSH"

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name      = "${var.name_prefix}-api-ec2"
    ManagedBy = "carwash-ec2-terraform"
  }
}

resource "aws_security_group_rule" "ssh" {
  count = var.admin_ssh_cidr != "" && var.ssh_key_name != "" ? 1 : 0

  type              = "ingress"
  from_port         = 22
  to_port           = 22
  protocol          = "tcp"
  cidr_blocks       = [var.admin_ssh_cidr]
  security_group_id = aws_security_group.api.id
}
