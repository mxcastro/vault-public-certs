# 🌐 Guia Prático: Automação do Ciclo de Vida de Certificados TLS com HashiCorp Vault

Neste guia prático, você aprenderá como construir uma arquitetura moderna e segura para **emissão, entrega e renovação automática de certificados públicos X.509/TLS (Let's Encrypt / ACME)** utilizando o **HashiCorp Vault** e o **Vault Agent**.

Este laboratório é agnóstico a provedor de nuvem: você pode reproduzi-lo na AWS, Google Cloud, Microsoft Azure, bare metal ou até mesmo no seu ambiente local com máquinas virtuais Linux ou Docker.

---

> ⚠️ **Aviso:** Este material é uma opinião pessoal de Maxwell Castro e **não é uma referência, documentação ou posicionamento oficial da HashiCorp, an IBM Company**.

---

## 🎯 Visão Geral da Arquitetura

O princípio fundamental desta arquitetura é separar a responsabilidade de **adquirir e gerenciar certificados** da responsabilidade de **servir a aplicação**:

- **O que os servidores web (NGINX/Envoy/Apache) NÃO fazem:** Eles não rodam clientes ACME (como `certbot`), não possuem permissão de escrita no DNS e não armazenam credenciais sensíveis ou tokens estáticos.
- **O que o Vault faz:** O cluster Vault atua como cliente ACME corporativo centralizado, comunica-se com a CA pública, assume permissões temporárias no provedor DNS para cumprir o desafio `DNS-01` e armazena os certificados emitidos em cache seguro.
- **O que o Vault Agent faz:** Roda localmente na máquina virtual ou container, autentica-se dinamicamente (via AppRole ou Cloud IAM), monitora o cache do Vault e renderiza o par de chaves e o certificado em disco com permissões restritas, disparando o recarregamento do NGINX (`systemctl reload nginx`) sem downtime.

```mermaid
flowchart TD
    subgraph Orquestrador / Pipeline
        OP[Operador, CronJob ou Pipeline CI/CD]
    end

    subgraph HashiCorp Vault Enterprise / HCP Vault
        PKI[PKI External CA Engine]
        ACME_ACC[Conta ACME Let's Encrypt]
        DNS_CONF[Configuração de Provedor DNS]
        ROLE[PKI Role: Domínios Autorizados]
        CACHE[Cache Seguro de Certificados + Chaves]
    end

    subgraph Provedor DNS
        DNS_SRV[Cloudflare / Route 53 / Azure DNS / Google Cloud DNS / BIND]
    end

    subgraph Autoridade Certificadora
        LE[Let's Encrypt / DigiCert / Sectigo]
    end

    subgraph Servidor de Aplicação
        VA[Vault Agent]
        NGINX[Servidor Web NGINX]
        APP[Aplicação HTTPS :443]
    end

    OP -->|1. Solicita emissão| ROLE
    ROLE -->|2. Inicia Ordem ACME| LE
    LE -->|3. Requisita Desafio DNS-01| PKI
    PKI -->|4. Cria TXT _acme-challenge| DNS_SRV
    LE -->|5. Valida TXT no DNS| DNS_SRV
    LE -->|6. Emite Certificado Assinado| PKI
    PKI -->|7. Armazena Certificado e Chave| CACHE

    VA -->|8. Autentica dinamicamente via AppRole/IAM| Vault
    VA -->|9. Consulta /cached periodicamente| CACHE
    VA -->|10. Renderiza cert.pem e privkey.pem| NGINX
    VA -->|11. Dispara reload automático| NGINX
    APP -->|12. Serve tráfego TLS seguro| Client[Navegadores e Clientes]
```

---

## 📋 Pré-requisitos e Recursos Necessários

Antes de iniciar, certifique-se de ter os seguintes componentes disponíveis:

### 1. HashiCorp Vault
- **HCP Vault:** Você pode criar um cluster gerenciado no [HashiCorp Cloud Platform (HCP)](https://portal.cloud.hashicorp.com/). A HashiCorp oferece $500 de créditos para utilizar a plataforma.
- **Self-Hosted:** Caso prefira instalar o Vault em suas próprias VMs ou containers, siga o [Guia Oficial de Instalação do Vault](https://developer.hashicorp.com/vault/install) (necessita da versão Vault Enterprise 1.16+ ou HCP Vault para o secrets engine `pki-external-ca`).
- **Vault CLI:** Ferramenta de linha de comando instalada na sua máquina de administração ([Download Vault CLI](https://developer.hashicorp.com/vault/downloads)).

### 2. Domínio Público e Zona DNS
Você precisará de um domínio público registrado (ex: `seu-dominio.com`) hospedado em um provedor DNS com suporte à API:
- [Cloudflare DNS](https://developers.cloudflare.com/dns/) — *Recomendado pela simplicidade do token de API.*
- [AWS Route 53](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/)
- [Google Cloud DNS](https://cloud.google.com/dns/docs)
- [Microsoft Azure DNS](https://learn.microsoft.com/azure/dns/)

### 3. Servidor Linux (Workload)
Uma instância virtual (EC2, Google Compute Engine, Azure VM, droplet ou máquina virtual local):
- **Sistema Operacional:** Ubuntu 22.04+, Debian 12+, RHEL 9+ ou Amazon Linux 2023.
- **Portas de Rede:**
  - `80/TCP` (HTTP) aberta na internet (para redirecionar para HTTPS).
  - `443/TCP` (HTTPS) aberta na internet para servir a aplicação.
  - Saída liberada para o endereço do seu cluster Vault (porta `8200/TCP`).
- **Pacotes:** `nginx`, `openssl`, `jq`, `curl` e `vault`.

### 4. Permissões e Credenciais do Provedor DNS
- Uma credencial (Token de API, Service Account ou IAM Role) com permissão estrita para criar e remover registros `TXT` na zona DNS correspondente ao seu domínio (ex: permissão `Zone.DNS Edit` no Cloudflare ou `route53:ChangeResourceRecordSets` na AWS).

---

## 🚀 Passo a Passo de Configuração do Vault

### Passo 1: Habilitar o Secrets Engine PKI External CA

Abra o terminal com acesso administrativo ao cluster Vault e defina as variáveis de conexão:

```bash
# 1. Definir variáveis de ambiente do Vault
export VAULT_ADDR="https://<seu-cluster-vault>:8200"
export VAULT_NAMESPACE="admin" # Obrigatório se estiver no HCP Vault; omita no Vault Open Source
export VAULT_TOKEN="<seu-token-de-admin>"

# 2. Habilitar o engine PKI External CA no caminho 'pki_external'
export PKI="pki_external"
vault secrets enable -path=${PKI} pki-external-ca
```

---

### Passo 2: Registrar a Conta ACME no Let's Encrypt

O Vault precisa registrar uma conta ACME na autoridade certificadora. 

> 💡 **Staging vs. Produção:**
> - O endpoint de **Staging** do Let's Encrypt é ideal para você testar toda a automação sem se preocupar com os limites de requisições (*rate limits* da CA). Porém, o certificado emitido em Staging é assinado por uma CA intermediária de teste não reconhecida pelos navegadores (gerando aviso de certificado inválido).
> - Quando o fluxo estiver validado, utilize o endpoint de **Produção** (`acme-v02.api.letsencrypt.org/directory`) para que o navegador exiba o cadeado de segurança verde sem nenhum aviso.

```bash
# Opção A: Staging (recomendado para testes iniciais)
vault write ${PKI}/config/acme-account/letsencrypt \
  directory_url="https://acme-staging-v02.api.letsencrypt.org/directory" \
  email_contacts="admin@seu-dominio.com" \
  default_nameserver="8.8.8.8:53" \
  key_type="ec-256"
```

```bash
# Opção B: Produção (para certificados confiáveis em qualquer navegador)
vault write ${PKI}/config/acme-account/letsencrypt \
  directory_url="https://acme-v02.api.letsencrypt.org/directory" \
  email_contacts="admin@seu-dominio.com" \
  default_nameserver="8.8.8.8:53" \
  key_type="ec-256"
```

---

### Passo 3: Configurar o Provedor de DNS para o Desafio DNS-01

O Vault utilizará este provedor para criar temporariamente o registro `TXT _acme-challenge.<seu-dominio>` exigido pela CA. Escolha o seu provedor:

#### Opção A: Cloudflare
```bash
vault write ${PKI}/config/dns/cloudflare/production \
  identifiers="*.seu-dominio.com,seu-dominio.com" \
  api_token="<SEU_CLOUDFLARE_API_TOKEN>"
```

#### Opção B: AWS Route 53
```bash
vault write ${PKI}/config/dns/aws-route53/production \
  identifiers="*.seu-dominio.com,seu-dominio.com" \
  region="us-east-1" \
  hosted_zone_id="<SUA_HOSTED_ZONE_ID>" \
  assume_role_arn="arn:aws:iam::<ACCOUNT_ID>:role/vault-dns-acme-role"
```

#### Opção C: Google Cloud DNS
```bash
vault write ${PKI}/config/dns/google-clouddns/production \
  identifiers="*.seu-dominio.com,seu-dominio.com" \
  project="<GCP_PROJECT_ID>" \
  zone="<GCP_DNS_ZONE_NAME>"
```

#### Opção D: Azure DNS
```bash
vault write ${PKI}/config/dns/azure-dns/production \
  identifiers="*.seu-dominio.com,seu-dominio.com" \
  subscription_id="<SUBSCRIPTION_ID>" \
  resource_group_name="<RESOURCE_GROUP_NAME>" \
  hosted_zone_name="seu-dominio.com"
```

---

### Passo 4: Criar a PKI Role com Governança de Domínio

A Role funciona como a cerca de segurança: ela define quais domínios podem ser solicitados, quais tipos de desafios são aceitos e qual algoritmo criptográfico utilizar:

```bash
export ROLE="demo-web"
export DOMAIN_NAME="seu-dominio.com"

vault write ${PKI}/role/${ROLE} \
  acme_account_name="letsencrypt" \
  allowed_domains="${DOMAIN_NAME}" \
  allowed_domain_options="bare_domains,subdomains,wildcards" \
  allowed_challenge_types="dns-01" \
  csr_generate_key_type="ec-256" # ou "rsa-2048"
```

---

### Passo 5: Configurar Política de Menor Privilégio e Autenticação

Para que o servidor web obtenha o certificado com segurança sem credenciais humanas estáticas:

#### 1. Criar a Política (Least Privilege)
Esta política permite que o servidor consulte apenas os certificados cacheados da sua aplicação:

```bash
vault policy write demo-workload-policy - <<EOF
path "${PKI}/role/${ROLE}/cached" {
  capabilities = ["read"]
}
path "${PKI}/cert/*" {
  capabilities = ["read"]
}
EOF
```

#### 2. Configurar o Método de Autenticação (AppRole)
O método **AppRole** é a forma mais recomendada para ambientes agnósticos:

```bash
# 1. Habilitar o método AppRole
vault auth enable approle || true

# 2. Criar a Role vinculada à política
vault write auth/approle/role/demo-web-workload \
  token_policies="demo-workload-policy" \
  token_ttl="1h" \
  token_max_ttl="24h"

# 3. Obter o Role ID
vault read -format=json auth/approle/role/demo-web-workload/role-id | jq -r .data.role_id > /tmp/role-id

# 4. Gerar o Secret ID (entregue ao servidor de forma segura)
vault write -format=json -f auth/approle/role/demo-web-workload/secret-id | jq -r .data.secret_id > /tmp/secret-id
```

> 💡 **Nota sobre métodos de autenticação nativos da nuvem:**
> O NGINX e os arquivos de template (`.ctmpl`) permanecem exatamente os mesmos. Caso você prefira utilizar autenticação nativa (como AWS IAM Auth, Azure Managed Identity Auth ou GCP IAM Auth) em vez de AppRole, basta alterar o bloco `auto_auth` dentro do arquivo `vault-agent.hcl` da máquina virtual para o método correspondente.

---

## 🖥️ Configuração do Servidor Web e do Vault Agent

Acesse o servidor Linux para configurar o ambiente:

### 1. Instalar NGINX e Vault
```bash
# Exemplo para distribuições Debian / Ubuntu:
sudo apt-get update
sudo apt-get install -y nginx jq openssl curl

# Instalar o binário do Vault
curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install -y vault
```

### 2. Criar Diretórios e Certificado de Bootstrap
Crie as pastas necessárias e um certificado autoassinado temporário para permitir que o NGINX inicie na porta 443 antes do primeiro certificado do Let's Encrypt ser emitido:

```bash
sudo mkdir -p /etc/vault.d /etc/ssl/demo /var/www/html
sudo chmod 700 /etc/ssl/demo

# Certificado temporário autoassinado
sudo openssl req -x509 -nodes -days 1 -newkey rsa:2048 \
  -keyout /etc/ssl/demo/privkey.pem \
  -out /etc/ssl/demo/cert.pem \
  -subj "/CN=app.seu-dominio.com/O=Bootstrap"
sudo chmod 600 /etc/ssl/demo/privkey.pem
sudo chmod 644 /etc/ssl/demo/cert.pem
```

### 3. Copiar as Credenciais do AppRole
Copie os arquivos `/tmp/role-id` e `/tmp/secret-id` gerados no Passo 5 para a pasta `/etc/vault.d/` do servidor com permissões restritas:

```bash
sudo chmod 600 /etc/vault.d/role-id /etc/vault.d/secret-id
```

### 4. Configurar o NGINX (`/etc/nginx/conf.d/app.conf`)
```nginx
server {
    listen 80;
    server_name app.seu-dominio.com;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl http2;
    server_name app.seu-dominio.com;

    ssl_certificate     /etc/ssl/demo/cert.pem;
    ssl_certificate_key /etc/ssl/demo/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;

    root /var/www/html;
    index index.html;

    location / {
        try_files $uri $uri/ =404;
    }
}
```

### 5. Configurar Templates e o Vault Agent (`/etc/vault.d/vault-agent.hcl`)

Crie o template do certificado público:
```hcl
# /etc/vault.d/cert-template.ctmpl
{{ with secret "pki_external/role/demo-web/cached?identifiers=app.seu-dominio.com&min_validity_duration=1h" }}
{{ .Data.certificate }}
{{ range .Data.ca_chain }}{{ . }}
{{ end }}{{ end }}
```

Crie o template da chave privada:
```hcl
# /etc/vault.d/key-template.ctmpl
{{ with secret "pki_external/role/demo-web/cached?identifiers=app.seu-dominio.com&min_validity_duration=1h" }}
{{ .Data.private_key }}
{{ end }}
```

Crie o arquivo principal de configuração do Vault Agent:
```hcl
# /etc/vault.d/vault-agent.hcl
pid_file = "/var/run/vault-agent.pid"

vault {
  address   = "https://<seu-cluster-vault>:8200"
  namespace = "admin" # Se aplicável
}

auto_auth {
  method "approle" {
    mount_path = "auth/approle"
    config = {
      role_id_file_path   = "/etc/vault.d/role-id"
      secret_id_file_path = "/etc/vault.d/secret-id"
      remove_secret_id_file_after_reading = false
    }
  }

  sink "file" {
    config = {
      path = "/etc/vault.d/.vault-token"
      mode = 0600
    }
  }
}

template_config {
  static_secret_render_interval = "15s"
}

template {
  source      = "/etc/vault.d/cert-template.ctmpl"
  destination = "/etc/ssl/demo/cert.pem"
  perms       = 0644
  command     = "systemctl reload nginx"
}

template {
  source      = "/etc/vault.d/key-template.ctmpl"
  destination = "/etc/ssl/demo/privkey.pem"
  perms       = 0600
  command     = "systemctl reload nginx"
}
```

Inicie os serviços:
```bash
sudo systemctl enable --now nginx
sudo systemctl enable --now vault-agent
```

---

## 🎬 Solicitando Certificados e Testando a Rotação

### 1. Solicitar um Novo Certificado (Ordem ACME)
No seu terminal de administração com acesso ao Vault:

```bash
ORDER_ID=$(vault write -format=json ${PKI}/role/${ROLE}/new-order identifiers="app.seu-dominio.com" | jq -r .data.order_id)
echo "Ordem ACME disparada com ID: $ORDER_ID"

# Acompanhar o status até 'completed'
vault read -format=json ${PKI}/lookup/order/${ORDER_ID} | jq '.data | {order_status, identifiers, serial_number, last_error}'
```

### 2. A Mágica da Rotação Automática (Zero Downtime)
Em cerca de 15 a 30 segundos:
1. O Vault cria o registro TXT no DNS, o Let's Encrypt valida e assina o certificado.
2. O Vault armazena o novo par de chaves no endpoint seguro `/cached`.
3. O **Vault Agent** na VM detecta a novidade na próxima consulta de 15s.
4. O Agent grava os arquivos `/etc/ssl/demo/cert.pem` e `/etc/ssl/demo/privkey.pem` com permissões seguras.
5. O Agent executa o comando `systemctl reload nginx`, recarregando os workers a quente **sem derrubar nenhuma conexão ativa**.

### 3. Validar a Conexão TLS
```bash
openssl s_client -connect app.seu-dominio.com:443 -servername app.seu-dominio.com </dev/null | openssl x509 -noout -serial -issuer -subject -dates
```

---

## ⚙️ Como Automatizar em Produção

Para manter o ambiente 100% autônomo sem intervenção manual, existem várias abordagens:

1. **Script de Renovação Programada (Cron / Systemd Timer):**
   Um script agendado roda diariamente checando a validade restante no cache do Vault (`min_validity_duration="720h"`) e disparando `new-order` quando faltarem menos de 30 dias para expirar:
   ```bash
   #!/usr/bin/env bash
   set -euo pipefail
   PKI="pki_external"
   ROLE="demo-web"
   HOST="app.seu-dominio.com"

   # Dispara nova ordem apenas se o certificado atual tiver menos de 30 dias de validade
   if ! vault read -format=json ${PKI}/role/${ROLE}/cached identifiers="${HOST}" min_validity_duration="720h" >/dev/null 2>&1; then
     echo "Certificado próximo do vencimento (< 30 dias). Solicitando renovação..."
     vault write -format=json ${PKI}/role/${ROLE}/new-order identifiers="${HOST}"
   else
     echo "Certificado válido e seguro."
   fi
   ```

2. **Pipeline de CI/CD / GitOps:**
   Um workflow no GitHub Actions, GitLab CI ou Terraform Cloud que gerencia o ciclo de vida e dispara a ordem ACME.

3. **Orquestração de Nuvem e Load Balancers:**
   Para certificados instalados em balanceadores de carga de nuvem (como AWS ALB, Google Cloud HTTPS Load Balancer ou Azure Application Gateway), um script ou função serverless pode consultar o Vault e atualizar o certificado diretamente pela CLI ou SDK do provedor de nuvem.
