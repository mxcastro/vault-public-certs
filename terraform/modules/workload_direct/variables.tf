variable "vpc_id" {
  description = "ID of the VPC"
  type        = string
}

variable "subnet_id" {
  description = "Public Subnet ID where the direct EC2 instance will be deployed"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "domain_name" {
  description = "Base domain name"
  type        = string
}

variable "direct_subdomain" {
  description = "Subdomain for direct host (e.g. direct)"
  type        = string
  default     = "direct"
}

variable "vault_addr" {
  description = "Address of the HCP Vault / Vault Enterprise cluster"
  type        = string
}

variable "vault_namespace" {
  description = "Vault namespace"
  type        = string
  default     = "admin"
}

variable "pki_mount_path" {
  description = "Mount path of the PKI External CA"
  type        = string
  default     = "pki_external"
}

variable "vault_role_name" {
  description = "Vault PKI role name for issuing certificates"
  type        = string
  default     = "demo-web"
}

variable "name_suffix" {
  description = "Suffix appended to AWS resource names so the module can be instantiated more than once (e.g. \"-secondary\"). Keep empty for the original host."
  type        = string
  default     = ""
}

variable "vault_auth_role" {
  description = "Vault AWS auth role the Vault Agent logs in with"
  type        = string
  default     = "demo-direct-role"
}

