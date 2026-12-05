output "pki_mount_path" {
  description = "Mount path of the PKI External CA"
  value       = vault_mount.pki_external.path
}

output "pki_role_name" {
  description = "Role name for demo certificate issuance"
  value       = "demo-web"
}

output "policy_name" {
  description = "Name of the workload policy"
  value       = vault_policy.workload.name
}
