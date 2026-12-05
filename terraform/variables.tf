variable "aws_region" {
  description = "Região da AWS para provisionamento da infraestrutura"
  type        = string
  default     = "us-east-1"
}

variable "domain_name" {
  description = "Nome de domínio público base gerenciado no Route 53 (ex: seu-dominio.com)"
  type        = string
  default     = "seu-dominio.com"
}

variable "route53_zone_id" {
  description = "ID da Hosted Zone no AWS Route 53 para o domínio"
  type        = string
  default     = ""
}

variable "direct_subdomain" {
  description = "Prefixo do subdomínio para a aplicação web (ex: app)"
  type        = string
  default     = "app"
}

variable "letsencrypt_environment" {
  description = "Ambiente do Let's Encrypt: 'staging' (testes) ou 'production' (certificados válidos)"
  type        = string
  default     = "production"
}

variable "letsencrypt_contact_email" {
  description = "E-mail de contato cadastrado na conta ACME do Let's Encrypt"
  type        = string
  default     = "admin@seu-dominio.com"
}

variable "vault_addr" {
  description = "Endereço HTTP/HTTPS do cluster HCP Vault ou Vault Enterprise"
  type        = string
  default     = "https://<seu-cluster-vault>:8200"
}

variable "vault_token" {
  description = "Token administrativo do Vault para execução do Terraform"
  type        = string
  sensitive   = true
  default     = null
}

variable "vault_namespace" {
  description = "Namespace do Vault Enterprise (ex: 'admin' no HCP Vault ou vazio no Open Source)"
  type        = string
  default     = "admin"
}

variable "pki_mount_path" {
  description = "Caminho de montagem do secrets engine PKI External CA"
  type        = string
  default     = "pki_external"
}

variable "instance_type" {
  description = "Tipo da instância EC2 para o servidor web"
  type        = string
  default     = "t3.micro"
}
