# HCP provider authenticates via HCP_CLIENT_ID and HCP_CLIENT_SECRET env vars
provider "hcp" {
  project_id = var.hcp_project_id
}

# Generate a fresh 6-hour admin token dynamically before execution
resource "hcp_vault_cluster_admin_token" "bootstrap" {
  cluster_id = var.hcp_vault_cluster_id
}

provider "vault" {
  address   = var.vault_addr
  token     = hcp_vault_cluster_admin_token.bootstrap.token
  namespace = var.vault_namespace
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Environment = "Demo"
      Project     = "Vault-PKI-Certificates-Scenario-A"
      ManagedBy   = "Terraform"
    }
  }
}
