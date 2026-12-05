# ==============================================================================
# Método de Autenticação AWS IAM no Vault
# ==============================================================================

# Habilita o método de autenticação AWS no Vault
resource "vault_auth_backend" "aws" {
  type        = "aws"
  path        = "aws"
  description = "Autenticação AWS IAM para Instâncias EC2"
}

# Configura o papel de autenticação IAM para o Servidor Web
resource "vault_aws_auth_backend_role" "direct_host" {
  backend                  = vault_auth_backend.aws.path
  role                     = "demo-direct-role"
  auth_type                = "iam"
  bound_iam_principal_arns = [var.direct_iam_role_arn]
  token_policies           = [vault_policy.workload.name]
  token_ttl                = 3600  # 1 hora
  token_max_ttl            = 86400 # 24 horas
  resolve_aws_unique_ids   = false
}
