data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["888995627335", "self", "amazon"]

  filter {
    name   = "name"
    values = ["hc-base-al2023-x86_64-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_security_group" "direct" {
  name        = "vault-pki-demo-direct${var.name_suffix}-sg"
  description = "Security group for direct EC2 host with TLS termination"
  vpc_id      = var.vpc_id

  ingress {
    description = "Allow inbound HTTP from anywhere (redirects to HTTPS)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Allow inbound HTTPS from anywhere"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound traffic (Vault API, ACME, Yum updates)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "vault-pki-demo-direct${var.name_suffix}-sg"
  }
}

# IAM Role for Direct Host (SSM + Vault AWS Auth)
resource "aws_iam_role" "direct" {
  name = "vault-pki-demo-direct${var.name_suffix}-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "vault-pki-demo-direct${var.name_suffix}-role"
  }
}

# Attach SSM Policy for secure terminal access without port 22
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.direct.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "direct" {
  name = "vault-pki-demo-direct${var.name_suffix}-profile"
  role = aws_iam_role.direct.name
}

# User Data Template for Direct Host
locals {
  direct_fqdn = "${var.direct_subdomain}.${var.domain_name}"
}

resource "aws_instance" "direct" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.direct.id]
  iam_instance_profile   = aws_iam_instance_profile.direct.name

  user_data = templatefile("${path.module}/templates/user_data.sh.tftpl", {
    vault_addr      = var.vault_addr
    vault_namespace = var.vault_namespace
    pki_mount_path  = var.pki_mount_path
    vault_role_name = var.vault_role_name
    vault_auth_role = var.vault_auth_role
    direct_fqdn     = local.direct_fqdn
    domain_name     = var.domain_name
  })

  user_data_replace_on_change = true

  # Avoid replacing a running host (and losing its issued certificate) when the
  # "most_recent" AMI or the user_data template changes. To rebuild on purpose, use:
  #   terraform apply -replace=<module path>.aws_instance.direct
  lifecycle {
    ignore_changes = [ami, user_data]
  }

  tags = {
    Name = "vault-pki-demo-direct${var.name_suffix}-host"
    Role = "Direct-TLS-Termination"
  }
}
