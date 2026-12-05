# ❓ Perguntas Frequentes & Boas Práticas (FAQ)

Este documento reúne respostas para as dúvidas mais comuns sobre a arquitetura de **Automação do Ciclo de Vida de Certificados com HashiCorp Vault**, abrangendo detalhes operacionais, limites, segurança e integração em produção.

---

> ⚠️ **Aviso:** Este material é uma opinião pessoal de Maxwell Castro e **não é uma referência, documentação ou posicionamento oficial da HashiCorp, an IBM Company**.

---

## Índice

1. [Como o Vault Agent detecta que um novo certificado foi emitido?](#1-como-o-vault-agent-detecta-que-um-novo-certificado-foi-emitido)
2. [Como automatizar o disparo da renovação antes que o certificado expire?](#2-como-automatizar-o-disparo-da-renovação-antes-que-o-certificado-expire)
3. [É possível alterar a validade (TTL) de certificados emitidos pelo Let's Encrypt?](#3-é-possível-alterar-a-validade-ttl-de-certificados-emitidos-pelo-lets-encrypt)
4. [Como revogar um certificado emitido pelo Vault?](#4-como-revogar-um-certificado-emitido-pelo-vault)
5. [Como validar a revogação na CA pública (Let's Encrypt / CRL)?](#5-como-validar-a-revogação-na-ca-pública-lets-encrypt--crl)
6. [A chave privada fica armazenada no Vault? Isso é seguro?](#6-a-chave-privada-fica-armazenada-no-vault-isso-é-seguro)
7. [Quais são os limites de requisição (Rate Limits) do Let's Encrypt?](#7-quais-são-os-limites-de-requisição-rate-limits-do-lets-encrypt)
8. [O que acontece se o cluster Vault ficar temporariamente indisponível?](#8-o-que-acontece-se-o-cluster-vault-ficar-temporariamente-indisponível)
9. [A solução suporta domínios Wildcard, outras CAs e outros provedores de DNS?](#9-a-solução-suporta-domínios-wildcard-outras-cas-e-outros-provedores-de-dns)
10. [Como lidar com múltiplas instâncias atrás de um balanceador de carga?](#10-como-lidar-com-múltiplas-instâncias-atrás-de-um-balanceador-de-carga)
11. [Como auditar quem solicitou, renovou ou revogou um certificado?](#11-como-auditar-quem-solicitou-renovou-ou-revogou-um-certificado)
12. [Qual a diferença entre o PKI External CA e o PKI (CA Interna) do Vault?](#12-qual-a-diferença-entre-o-pki-external-ca-e-o-pki-ca-interna-do-vault)

---

## 1. Como o Vault Agent detecta que um novo certificado foi emitido?

O Vault Agent funciona no modelo de **consulta periódica (*polling*)**:
1. O Agent realiza consultas em intervalos regulares configurados em `static_secret_render_interval` (por exemplo, a cada 15 segundos) no endpoint do cache do Vault (`/pki_external/role/<ROLE>/cached?identifiers=...`).
2. O Agent compara o certificado retornado com os arquivos locais gravados em disco (`/etc/ssl/.../cert.pem`).
3. **Somente se o conteúdo do certificado ou da chave tiver mudado**, o Agent, neste laboratório, reescreve os arquivos em disco e dispara o comando de reload do servidor web (`systemctl reload nginx`).
4. Caso o certificado no Vault seja o mesmo, o Agent não realiza nenhuma escrita em disco e não executa o comando de reload.

---

## 2. Como automatizar o disparo da renovação antes que o certificado expire?

Neste laboratório, o Vault Agent atua como o consumidor que lê o cache e entrega os arquivos na aplicação. A solicitação de novas ordens ACME (`new-order`) pode ser automatizada das seguintes formas:

### Opção A: Script de Renovação Agendada (Cron / Systemd Timer)
Você pode agendar um script diário que consulta a validade restante no cache (`min_validity_duration="720h"`) e solicita a renovação apenas se restarem menos de X dias:

```bash
#!/usr/bin/env bash
set -euo pipefail

PKI="pki_external"
ROLE="demo-web"
TARGET_HOST="app.seu-dominio.com"

# Verifica se o certificado em cache tem pelo menos X dias (720h) de validade restante
if ! vault read -format=json ${PKI}/role/${ROLE}/cached identifiers="${TARGET_HOST}" min_validity_duration="720h" >/dev/null 2>&1; then
  echo "Certificado próximo do vencimento (< X dias). Solicitando nova ordem ACME..."
  vault write -format=json ${PKI}/role/${ROLE}/new-order identifiers="${TARGET_HOST}"
else
  echo "Certificado em cache válido por mais de X dias. Nenhuma ação necessária."
fi
```

### Opção B: Pipeline de CI/CD ou GitOps
Integrar o comando `vault write pki_external/role/<ROLE>/new-order` ou chamada de API (https://developer.hashicorp.com/vault/api-docs/secret/pki-external-ca#certificate-order-workflow) a uma pipeline agendada (GitHub Actions, GitLab CI, Terraform Cloud, etc.).

---

## 3. É possível alterar a validade (TTL) de certificados emitidos pelo Let's Encrypt?

**Não no PKI External CA.** A validade é determinada exclusivamente pela Autoridade Certificadora pública (Let's Encrypt emite com validade padrão de 90 dias).

O que você controla na configuração do Vault:
- **Critério de renovação (`min_validity_duration` ou `min_validity_percentage`):** define a partir de qual momento o cache deve ser considerado "antigo" para disparar nova emissão.
- **Frequência de checagem do Vault Agent:** ajustável no bloco `template_config { static_secret_render_interval = "15s" }`.
- **Tipo de chave criptográfica:** `ec-256`, `ec-384`, `rsa-2048` ou `rsa-4096` na configuração da PKI Role.

*(Nota: Para emitir certificados com validades customizadas de minutos, horas ou dias para mTLS e comunicação interna entre microserviços, utilize o **PKI Secrets Engine Interno** do Vault).*

---

## 4. Como revogar um certificado emitido pelo Vault?

A revogação de uma ordem ACME pode ser feita diretamente pelo Vault CLI/API usando o identificador da ordem:

```bash
vault write pki_external/role/demo-web/order/<ORDER_ID>/revoke reason="key_compromise"
```

Caso você tenha apenas o número de série do certificado:
```bash
# Descobre o order_id a partir do serial (formato com ':')
ORDER_ID=$(vault read -format=json pki_external/lookup/cert/<SERIAL> | jq -r .data.order_id)

# Executa a revogação
vault write pki_external/role/demo-web/order/${ORDER_ID}/revoke reason="superseded"
```

**Motivos de revogação aceitos pelo Let's Encrypt:**
- `keyCompromise` (ou `key_compromise`)
- `superseded`
- `cessationOfOperation`
- `unspecified`

---

## 5. Como validar a revogação na CA pública (Let's Encrypt / CRL)?

O Let's Encrypt **descontinuou o suporte ao protocolo OCSP em agosto de 2025** e publica o estado de revogação exclusivamente via **Listas de Revogação de Certificados (CRL - Certificate Revocation List)**.

Para auditar se um certificado revogado já consta na CRL pública:

```bash
# 1. Extrair o serial e a URL de distribuição da CRL do certificado
SERIAL_HEX=$(openssl x509 -in cert.pem -noout -serial | cut -d= -f2)
CRL_URL=$(openssl x509 -in cert.pem -noout -text | grep -A4 "CRL Distribution" | grep -o 'http[^ ]*' | head -1)

# 2. Baixar a CRL da CA e verificar a presença do número de série
curl -s -o le.crl "$CRL_URL"
openssl crl -inform DER -in le.crl -noout -text | grep -A6 "Serial Number: ${SERIAL_HEX}"
```

*(Nota: As CAs públicas publicam novas versões de suas CRLs em lotes periódicos, podendo levar alguns minutos para que o número de série conste na lista).*

---

## 6. A chave privada fica armazenada no Vault? Isso é seguro?

Sim. O secrets engine `pki-external-ca` suporta dois modos:
1. **Modo Identifier (Padrão):** O Vault gera o par de chaves, monta o CSR, interage com a CA e guarda o par criptografado no seu storage. Isso permite que múltiplos servidores ou instâncias consumam o mesmo certificado de forma centralizada.
2. **Modo CSR:** O cliente gera a chave privada localmente e envia apenas o CSR ao Vault; neste caso, a chave privada nunca sai da máquina de origem.

**Boas práticas de segurança:**
- Acesso ao endpoint `/cached` protegido por política de menor privilégio (*Least Privilege*).
- Autenticação sem senhas fixas via AppRole ou Cloud IAM.
- Permissão do arquivo de chave privada em disco gravada restritamente com `chmod 0600` (somente `root` pode ler).

---

## 7. Quais são os limites de requisição (Rate Limits) do Let's Encrypt?

O Let's Encrypt aplica limites em produção para evitar sobrecarga:
- **Certificados por conjunto exato de domínios:** Máximo de 5 emissões por período de 7 dias para o mesmo hostname exato.
- **Certificados por domínio registrado (ex: `seu-dominio.com`):** Máximo de 50 emissões por período de 7 dias.
- **Falhas de autorização DNS:** Máximo de 5 falhas por hostname por hora.

> 💡 **Recomendação:** Para testes de integração, pipelines e ensaios, utilize o endpoint de **Staging** do Let's Encrypt (`acme-staging-v02.api.letsencrypt.org/directory`), que possui limites de requisição muito maiores.

---

## 8. O que acontece se o cluster Vault ficar temporariamente indisponível?

- **A aplicação continua funcionando normalmente:** O servidor web (NGINX/Envoy) utiliza os certificados e chaves já gravados em disco e mantidos na memória. Nenhuma requisição de usuário final depende do Vault em tempo real.
- **Comportamento do Vault Agent:** O Agent tentará reconectar periodicamente com estratégia de *backoff* exponencial e manterá os certificados atuais até que o cluster Vault retorne.
- **Mitigação:** Renovar certificados com antecedência para garantir tolerância a janelas de manutenção.

---

## 9. A solução suporta domínios Wildcard, outras CAs e outros provedores de DNS?

- **Domínios Wildcard (`*.seu-dominio.com`):** Totalmente suportado via desafio `DNS-01`. Basta incluir `wildcards` no campo `allowed_domain_options` da PKI Role.
- **Outras CAs públicas:** Compatível com qualquer autoridade com suporte a ACME (DigiCert, Sectigo, GlobalSign, ZeroSSL), inclusive com suporte a chaves EAB (*External Account Binding*).
- **Provedores de DNS suportados para DNS-01:** Google Cloud DNS, Cloudflare, AWS Route 53, Azure DNS e servidores RFC2136 (BIND).

---

## 10. Como lidar com múltiplas instâncias atrás de um balanceador de carga?

Para arquiteturas com múltiplas máquinas virtuais ou containers:
1. **Terminação TLS no Servidor Web (Auto Scaling Groups / Pods):** O orquestrador central emite o certificado uma única vez no Vault. Todas as instâncias rodam o Vault Agent e leem o mesmo endpoint `/cached`, evitando atingir os rate limits da CA.
2. **Terminação TLS no Balanceador de Carga da Nuvem (ALB, GCP Cloud Load Balancing, Azure App Gateway):** Um script, função serverless ou pipeline pode consultar o certificado emitido no Vault e importá-lo no serviço de certificados do provedor de nuvem via CLI ou SDK.

---

## 11. Como auditar quem solicitou, renovou ou revogou um certificado?

- **Logs de Auditoria do Vault (*Audit Devices*):** Toda chamada para `new-order`, `/cached`, `fetch-cert` ou `revoke` é registrada com autenticação, IP de origem, entidade solicitante e timestamp.
- **Logs de Certificate Transparency (CT Logs):** Todo certificado público emitido é publicado obrigatoriamente nos logs globais de transparência da web (consultáveis via [crt.sh](https://crt.sh)).
- **Histórico Interno de Ordens:** O comando `vault list pki_external/lookup/orders` lista todas as ordens e seus respectivos status.

---

## 12. Qual a diferença entre o PKI External CA e o PKI (CA Interna) do Vault?

| Característica | PKI External CA (Este Laboratório) | PKI Interno do Vault |
| :--- | :--- | :--- |
| **Emissor / Assinatura** | CA Pública (Let's Encrypt, DigiCert) | O próprio Vault (Root ou Intermediária) |
| **Confiabilidade** | Pública (reconhecida por qualquer navegador) | Privada (exige distribuição do certificado raiz) |
| **Validade (TTL)** | Fixada pela CA (ex: 90 dias) | Totalmente configurável (segundos, horas, dias) |
| **Casos de Uso** | Portais web, APIs públicas, domínios expostos | mTLS entre microserviços, VPNs, banco de dados |
| **Protocolo** | Cliente ACME integrado | API REST nativa do Vault / Vault Agent |
