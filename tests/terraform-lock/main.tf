# Fixture for the held-lock unlock test. The http backend (the one GitLab's managed state uses)
# supports locking and force-unlock with both Terraform and OpenTofu. The address comes from
# TF_HTTP_ADDRESS / TF_HTTP_LOCK_ADDRESS / TF_HTTP_UNLOCK_ADDRESS, served by state_server.py.

terraform {
  required_version = ">= 1.5"

  backend "http" {}
}

resource "terraform_data" "locked" {
  input = "lock me"
}
