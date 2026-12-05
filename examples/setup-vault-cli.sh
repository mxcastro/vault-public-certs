#!/usr/bin/env bash
# ==============================================================================
# Script de Configuração do Vault CLI (Passo a Passo Agnóstico)
# ==============================================================================
# Este script demonstra os comandos necessários para configurar o engine
# PKI External CA, a conta ACME (Let's Encrypt), o provedor de DNS,
# as policies e a autenticação AppRole.

set -euo pipefail

# 1. Variáveis Básicas (Ajuste para o seu ambiente)
export VAULT_ADDR="${VAULT_ADDR:-https://seu-vault:8200}"
export VAULT_NAMESPACE="${VAULT_NAMESPACE:-admin}"
export VAULT_TOKEN="${VAULT_TOKEN:-seu-token}"
export DOMAIN="${DOMAIN:-seu-dominio.com}"
export PKI="pki_external"
export ROLE="demo-web"

echo "--> [1/6] Habilitando o Secrets Engine PKI External CA..."
vault secrets enable -path="${PKI}" pki-external-ca || true

echo "--> [2/6] Configurando Conta ACME no Let's Encrypt (Staging para testes)..."
vault write "${PKI}/config/acme-account/letsencrypt" \
  directory_url="https://acme-staging-v02.api.letsencrypt.org/directory" \
  email_contacts="admin@${DOMAIN}" \
  key_type="ec-256"

# Para produção (quando o domínio e o DNS estiverem testados):
# vault write "${PKI}/config/acme-account/letsencrypt" \
#   directory_url="https://acme-v02.api.letsencrypt.org/directory" \
#   email_contacts="admin@${DOMAIN}" \
#   key_type="ec-256"

echo "--> [3/6] Configurando Provedor DNS para o desafio DNS-01..."
# Exemplo A: Cloudflare (Token de API com permissão Zone.DNS Edit)
# vault write "${PKI}/config/dns/cloudflare/production" \
#   identifiers="*.${DOMAIN},${DOMAIN}" \
#   api_token="<SEU_CLOUDFLARE_API_TOKEN>"

# Exemplo B: AWS Route 53 (usando IAM Role ou Access Keys)
# vault write "${PKI}/config/dns/aws-route53/production" \
#   hosted_zone_id="<SUA_HOSTED_ZONE_ID>" \
#   identifiers="*.${DOMAIN},${DOMAIN}" \
#   access_key_id="<SUA_ACCESS_KEY>" \
#   secret_access_key="<SUA_SECRET_KEY>"

echo "--> [4/6] Criando Role PKI com restrições de domínio..."
vault write "${PKI}/role/${ROLE}" \
  acme_account_name="letsencrypt" \
  allowed_domains="${DOMAIN}" \
  allowed_domain_options="bare_domains,subdomains" \
  allowed_challenge_types="dns-01" \
  key_type="ec" \
  key_bits="256" \
  not_after_duration="2160h" # 90 dias

echo "--> [5/6] Criando Policy de Leitura para o Workload (Vault Agent)..."
vault policy write workload-pki-policy - <<EOF
path "${PKI}/role/${ROLE}/*" {
  capabilities = ["read", "list"]
}
path "${PKI}/lookup/*" {
  capabilities = ["read", "list"]
}
EOF

echo "--> [6/6] Configurando Autenticação AppRole..."
vault auth enable approle || true
vault write auth/approle/role/demo-web-workload \
  token_policies="workload-pki-policy" \
  token_ttl="1h" \
  token_max_ttl="24h"

echo ""
echo "=== Configuração Concluída com Sucesso! ==="
echo "Role ID do AppRole:"
vault read -field=role_id auth/approle/role/demo-web-workload/role-id
echo ""
echo "Gere o Secret ID para a sua aplicação com:"
echo "vault write -f -field=secret_id auth/approle/role/demo-web-workload/secret-id"
