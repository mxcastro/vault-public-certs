# Enable PKI External CA secrets engine
resource "vault_mount" "pki_external" {
  path        = var.pki_mount_path
  type        = "pki-external-ca"
  description = "Vault PKI External CA secrets engine (Let's Encrypt ACME)"
}

locals {
  acme_directory_url = var.letsencrypt_environment == "production" ? "https://acme-v02.api.letsencrypt.org/directory" : "https://acme-staging-v02.api.letsencrypt.org/directory"
}

# Configure ACME Account with Let's Encrypt
resource "vault_generic_endpoint" "acme_account" {
  path                 = "${vault_mount.pki_external.path}/config/acme-account/letsencrypt"
  ignore_absent_fields = true

  data_json = jsonencode({
    directory_url      = local.acme_directory_url
    email_contacts     = [var.letsencrypt_contact_email]
    default_nameserver = "8.8.8.8:53"
    key_type           = "ec-256"
  })

  depends_on = [vault_mount.pki_external]
}

# IAM Role for Vault Route 53 DNS-01 ACME Challenge fulfillment
resource "aws_iam_role" "vault_route53" {
  name = "vault-pki-acme-route53-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          AWS = [
            "arn:aws:iam::<AWS_ACCOUNT_ID_1>:root",
            "arn:aws:iam::<AWS_ACCOUNT_ID_2>:root"
          ]
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = {
    Name = "vault-pki-acme-route53-role"
  }
}

resource "aws_iam_role_policy" "vault_route53" {
  name = "vault-route53-dns01-policy"
  role = aws_iam_role.vault_route53.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "route53:GetChange",
          "route53:ListHostedZones",
          "route53:ListHostedZonesByName"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "route53:ChangeResourceRecordSets",
          "route53:ListResourceRecordSets"
        ]
        Resource = "arn:aws:route53:::hostedzone/*"
      }
    ]
  })
}

# Configure DNS Provider (Route 53) for automatic DNS-01 challenges
resource "vault_generic_endpoint" "dns_provider" {
  path                 = "${vault_mount.pki_external.path}/config/dns/aws-route53/production"
  ignore_absent_fields = true

  data_json = jsonencode({
    identifiers     = ["*.${var.domain_name}", var.domain_name]
    region          = var.aws_region
    hosted_zone_id  = var.route53_zone_id
    assume_role_arn = aws_iam_role.vault_route53.arn
  })

  depends_on = [vault_mount.pki_external, aws_iam_role_policy.vault_route53]
}

# Configure Role for issuing certificates under allowed domain
resource "vault_generic_endpoint" "pki_role" {
  path                 = "${vault_mount.pki_external.path}/role/demo-web"
  ignore_absent_fields = true

  data_json = jsonencode({
    acme_account_name       = "letsencrypt"
    allowed_domains         = var.domain_name
    allowed_domain_options  = "bare_domains,subdomains"
    allowed_challenge_types = "http-01,dns-01"
  })

  depends_on = [vault_mount.pki_external, vault_generic_endpoint.acme_account, vault_generic_endpoint.dns_provider]
}
