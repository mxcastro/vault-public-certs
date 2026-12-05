# 🔐 HashiCorp Vault: Automação do Ciclo de Vida de Certificados TLS (Let's Encrypt / ACME + Vault Agent)

Este repositório contém todo o material prático, guias arquiteturais, arquivos de configuração e exemplos de código para você reproduzir **do zero** e de forma **agnóstica a provedor de nuvem** o laboratório de gestão automatizada de certificados públicos TLS utilizando o protocolo **ACME** com **HashiCorp Vault Enterprise / HCP Vault**.

Apresentado por **Maxwell Castro** durante o GDG Santos 2026.

> ⚠️ **Aviso:** Este material é uma opinião pessoal de Maxwell Castro e **não é uma referência, documentação ou posicionamento oficial da HashiCorp, an IBM Company**.

---

## 🎯 Por que automatizar a gestão de certificados?

Com a proposta do **CA/Browser Forum** reduzindo a validade máxima de certificados TLS para **47 dias** (com etapas intermediárias de 200 e 100 dias) e a descontinuação do protocolo OCSP pelas principais autoridades certificadoras (como Let's Encrypt), renovar certificados manualmente tornou-se inviável.

Neste laboratório prático, você implementa a arquitetura corporativa moderna:
1. **HashiCorp Vault como Cliente ACME Corporativo:** O Vault centraliza a emissão com CAs públicas (Let's Encrypt, DigiCert, Sectigo, etc.).
2. **Desafio DNS-01 sem expor credenciais:** O Vault se autentica no provedor de DNS (Cloudflare, Route 53, Azure DNS, Google Cloud DNS ou BIND) para criar o registro `TXT _acme-challenge` temporário. Os servidores de aplicação **não possuem nenhuma credencial de DNS**.
3. **Distribuição Segura via Vault Agent:** O Vault Agent roda no servidor web (NGINX, Envoy, Apache), autentica-se dinamicamente (AppRole ou Cloud IAM) e renderiza o par de chaves e o certificado em disco com permissões restritas.
4. **Zero Downtime Reload:** O NGINX recarrega os workers a quente (`systemctl reload nginx`) automaticamente apenas quando um novo certificado é emitido.

---

## 📂 Estrutura do Repositório

```text
├── docs/                                  # Guias e Apresentação
│   ├── GUIA-REPRODUCAO.md                 # Passo a passo detalhado do zero (Blog Post / Tutorial)
│   ├── FAQ-CLIENTE.md                     # Perguntas Frequentes, Limites e Melhores Práticas
│   └── TrilhaVerde-Lab3-MaxwellCastro-AutomatizandoCertificados.pdf  # Slides oficiais da apresentação
│
├── examples/                              # Modelos de Configuração Prontos para Uso
│   ├── vault-agent/                       # Configuração do Vault Agent e templates Consul Template
│   │   ├── vault-agent.hcl                # Configuração do Agent (AppRole ou Cloud IAM)
│   │   ├── cert-template.ctmpl            # Template para Certificado + Cadeia de CAs
│   │   └── key-template.ctmpl             # Template para Chave Privada
│   ├── nginx/                             # Exemplo de configuração segura de NGINX com TLS
│   │   └── nginx.conf
│   ├── systemd/                           # Unidade systemd para o Vault Agent
│   │   └── vault-agent.service
│   └── setup-vault-cli.sh                 # Script com comandos Vault CLI comentados
│
├── scripts/                               # Scripts Utilitários
│   └── test-tls.sh                        # Script para testar HTTPS, redirecionamento e detalhes X.509
│
└── terraform/                             # Código Terraform Opcional (Provisionamento na AWS)
    ├── main.tf                            # Orquestração do laboratório
    ├── variables.tf                       # Variáveis parametrizadas
    ├── outputs.tf                         # URLs e comandos de validação
    └── terraform.tfvars.example           # Modelo de preenchimento
```

---

## 🚀 Como Começar

1. **Apresentação e Contexto Teórico:**
   - Consulte os slides em [`docs/TrilhaVerde-Lab3-MaxwellCastro-AutomatizandoCertificados.pdf`](docs/TrilhaVerde-Lab3-MaxwellCastro-AutomatizandoCertificados.pdf) para entender o contexto do CA/B Forum, autoridades certificadoras raiz vs intermediárias e o fluxo de sequência.

2. **Guia Passo a Passo de Reprodução:**
   - Siga as instruções do [`docs/GUIA-REPRODUCAO.md`](docs/GUIA-REPRODUCAO.md) para configurar o seu cluster Vault, o seu provedor DNS (Cloudflare, AWS, etc.) e o seu servidor Linux.

3. **Arquivos de Exemplo:**
   - Utilize os modelos na pasta [`examples/`](examples/) para configurar o Vault Agent e o NGINX no seu servidor.

4. **Perguntas Frequentes & Boas Práticas:**
   - Consulte [`docs/FAQ-CLIENTE.md`](docs/FAQ-CLIENTE.md) para detalhes sobre limites do Let's Encrypt, revogação via CRL, segurança de chaves privadas e automação em produção.

5. **Validação:**
   - Execute [`scripts/test-tls.sh`](scripts/test-tls.sh) para validar o funcionamento do seu endpoint HTTPS e a cadeia de confiança X.509.

---

## 📄 Licença

- **Código** (Terraform, scripts, exemplos): [MIT](LICENSE).
- **Documentação e slides** (`docs/`): [CC BY 4.0](LICENSE-CC-BY-4.0.md). Você pode reutilizar e adaptar, desde que cite o autor, Maxwell Castro.
