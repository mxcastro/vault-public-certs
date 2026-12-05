variable "domain_name" {
  description = "Nome de domínio público base gerenciado no Route 53"
  type        = string
}

variable "route53_zone_id" {
  description = "ID da Hosted Zone no AWS Route 53 (opcional)"
  type        = string
  default     = ""
}

variable "direct_subdomain" {
  description = "Prefixo do subdomínio para a aplicação web (ex: app)"
  type        = string
  default     = "app"
}

variable "direct_public_ip" {
  description = "Endereço IP público da instância EC2"
  type        = string
  default     = ""
}
