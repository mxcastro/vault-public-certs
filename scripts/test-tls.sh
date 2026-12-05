#!/usr/bin/env bash
# ==============================================================================
# Script de Validação de Certificado TLS e Rotação
# ==============================================================================
# Uso: ./test-tls.sh [dominio.exemplo.com]

set -euo pipefail

TARGET_DOMAIN="${1:-}"

if [[ -z "$TARGET_DOMAIN" ]]; then
    read -rp "Informe o domínio para testar (ex: app.meudominio.com): " TARGET_DOMAIN
fi

echo "================================================================="
echo "  Testando Conexão e Certificado TLS para: ${TARGET_DOMAIN}"
echo "================================================================="
echo ""

echo "--> [1/3] Testando Redirecionamento HTTP (Porta 80)..."
curl -s -o /dev/null -w "  HTTP Status: %{http_code} -> Destino: %{redirect_url}\n" "http://${TARGET_DOMAIN}" || echo "  Porta 80 inacessível ou sem redirecionamento"
echo ""

echo "--> [2/3] Testando Endpoint HTTPS (Porta 443)..."
curl -s -o /dev/null -w "  HTTPS Status: %{http_code} (SSL Verify: %{ssl_verify_result})\n" "https://${TARGET_DOMAIN}"
echo ""

echo "--> [3/3] Inspecionando Detalhes do Certificado X.509..."
echo | openssl s_client -connect "${TARGET_DOMAIN}:443" -servername "${TARGET_DOMAIN}" 2>/dev/null | openssl x509 -noout -subject -issuer -dates -serial
echo ""

echo "================================================================="
echo "  Validação Concluída!"
echo "================================================================="
