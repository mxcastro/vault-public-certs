# Least-privilege policy for Workloads consuming PKI External CA certificates
resource "vault_policy" "workload" {
  name = "demo-workload-policy"

  policy = <<EOT
# Allow ACME operations and certificate retrieval for demo-web role
path "${var.pki_mount_path}/role/demo-web/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

path "${var.pki_mount_path}/acme/*" {
  capabilities = ["create", "read", "update", "delete", "list"]
}

path "${var.pki_mount_path}/lookup/*" {
  capabilities = ["read", "list"]
}

path "${var.pki_mount_path}/certs" {
  capabilities = ["list"]
}

path "${var.pki_mount_path}/cert/*" {
  capabilities = ["read"]
}
EOT
}
