variable "pki_mount_path" {
  description = "Caminho de montagem do secrets engine PKI External CA"
  type        = string
  default     = "pki_external"
}

variable "domain_name" {
  description = "Nome de domínio base para os certificados"
  type        = string
}

variable "letsencrypt_environment" {
  description = "Ambiente do Let's Encrypt ('staging' ou 'production')"
  type        = string
  default     = "production"
}

variable "letsencrypt_contact_email" {
  description = "E-mail de contato cadastrado na conta ACME"
  type        = string
}

variable "direct_iam_role_arn" {
  description = "ARN da IAM Role da instância EC2 do servidor web"
  type        = string
  default     = ""
}

variable "vault_addr" {
  description = "Endereço HTTP/HTTPS do cluster Vault"
  type        = string
}

variable "vault_namespace" {
  description = "Namespace do Vault Enterprise"
  type        = string
  default     = "admin"
}

variable "aws_region" {
  description = "Região da AWS"
  type        = string
  default     = "us-east-1"
}

variable "route53_zone_id" {
  description = "ID da Hosted Zone no AWS Route 53"
  type        = string
  default     = ""
}
