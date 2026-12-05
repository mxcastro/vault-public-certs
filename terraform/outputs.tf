output "direct_url" {
  description = "URL HTTPS da aplicação com terminação TLS gerenciada pelo Vault Agent"
  value       = "https://${module.dns.direct_fqdn}"
}

output "direct_instance_id" {
  description = "ID da Instância EC2 do servidor web"
  value       = module.workload_direct.instance_id
}

output "direct_public_ip" {
  description = "Endereço IP público do servidor web"
  value       = module.workload_direct.public_ip
}

output "vault_pki_mount" {
  description = "Caminho de montagem do secrets engine PKI External CA no Vault"
  value       = module.vault.pki_mount_path
}

output "validation_commands" {
  description = "Comandos úteis para validar o certificado TLS e o endpoint HTTPS"
  value = {
    test_https  = "curl -Iv https://${module.dns.direct_fqdn}"
    inspect_tls = "echo | openssl s_client -connect ${module.dns.direct_fqdn}:443 -servername ${module.dns.direct_fqdn} 2>/dev/null | openssl x509 -noout -issuer -subject -dates -serial"
  }
}
