# ==============================================================================
# Laboratório: Vault Enterprise PKI External CA (ACME) + Vault Agent + NGINX
# ==============================================================================

# 1. Infraestrutura de Rede (VPC, Subnet Pública, Internet Gateway, Security Group)
module "network" {
  source = "./modules/network"
}

# 2. Configuração do Vault (PKI External CA + Let's Encrypt + AWS Auth)
module "vault" {
  source = "./vault"

  vault_addr                = var.vault_addr
  vault_namespace           = var.vault_namespace
  pki_mount_path            = var.pki_mount_path
  domain_name               = var.domain_name
  aws_region                = var.aws_region
  route53_zone_id           = var.route53_zone_id
  letsencrypt_environment   = var.letsencrypt_environment
  letsencrypt_contact_email = var.letsencrypt_contact_email
  direct_iam_role_arn       = module.workload_direct.iam_role_arn
}

# 3. Servidor Web Workload (EC2 + Vault Agent + NGINX)
module "workload_direct" {
  source = "./modules/workload_direct"

  vpc_id           = module.network.vpc_id
  subnet_id        = module.network.public_subnet_id_primary
  instance_type    = var.instance_type
  domain_name      = var.domain_name
  direct_subdomain = var.direct_subdomain
  vault_addr       = var.vault_addr
  vault_namespace  = var.vault_namespace
  pki_mount_path   = module.vault.pki_mount_path
  vault_role_name  = module.vault.pki_role_name
}

# 4. Configuração de DNS (Registro A no Route 53)
module "dns" {
  source = "./modules/dns"

  domain_name      = var.domain_name
  route53_zone_id  = var.route53_zone_id
  direct_subdomain = var.direct_subdomain
  direct_public_ip = module.workload_direct.public_ip
}
