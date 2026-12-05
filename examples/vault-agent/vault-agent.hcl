# ==============================================================================
# Configuração do Vault Agent (Autenticação AppRole ou Cloud IAM)
# ==============================================================================
# Este arquivo roda no servidor web (NGINX, Envoy, Apache, etc.).
# O Vault Agent gerencia a autenticação automática, renovação de token
# e a renderização dinâmica do certificado e da chave privada.

vault {
  address   = "https://<SEU_VAULT_ADDRESS>:8200"
  namespace = "admin" # Omitir se estiver utilizando Vault Open Source sem namespaces
}

# ------------------------------------------------------------------------------
# 1. Autenticação Automática (Auto-Auth)
# ------------------------------------------------------------------------------
# Opção A: AppRole (Funciona em qualquer ambiente: Docker, Bare Metal, AWS, GCP, Azure)
auto_auth {
  method "approle" {
    mount_path = "auth/approle"
    config = {
      role_id_file_path                   = "/etc/vault.d/role-id"
      secret_id_file_path                 = "/etc/vault.d/secret-id"
      remove_secret_id_file_after_reading = false
    }
  }

  # Grava o token em arquivo protegido (somente root pode ler)
  sink "file" {
    config = {
      path = "/etc/vault.d/.vault-token"
      mode = 0600
    }
  }
}

# Opção B: AWS IAM Auth (Descomente caso sua VM esteja na AWS EC2)
# auto_auth {
#   method "aws" {
#     mount_path = "auth/aws"
#     config = {
#       type = "iam"
#       role = "workload-web-role"
#     }
#   }
#   sink "file" {
#     config = {
#       path = "/etc/vault.d/.vault-token"
#       mode = 0600
#     }
#   }
# }

# ------------------------------------------------------------------------------
# 2. Configuração de Cache e Intervalo de Consulta
# ------------------------------------------------------------------------------
cache {
  use_auto_auth_token = true
}

# Intervalo para verificar se um novo certificado foi emitido no Vault
static_secret_render_interval = "15s"

# ------------------------------------------------------------------------------
# 3. Template 1: Certificado Público + Cadeia de Autoridades Intermediárias
# ------------------------------------------------------------------------------
template {
  source      = "/etc/vault.d/cert-template.ctmpl"
  destination = "/etc/ssl/certs/app-cert.pem"
  perms       = 0644

  # Recarrega o NGINX com Zero Downtime SOMENTE quando o conteúdo do certificado mudar
  command = "systemctl reload nginx"
}

# ------------------------------------------------------------------------------
# 4. Template 2: Chave Privada (Permissão restrita para Root / Master Process)
# ------------------------------------------------------------------------------
template {
  source      = "/etc/vault.d/key-template.ctmpl"
  destination = "/etc/ssl/private/app-key.pem"
  perms       = 0600

  # Recarrega o NGINX se a chave privada for renovada
  command = "systemctl reload nginx"
}
