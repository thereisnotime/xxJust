# Provider-free fixture for the CI smoke test. Works with Terraform >= 1.5 and OpenTofu >= 1.6.

terraform {
  required_version = ">= 1.5"
}

variable "greeting" {
  type    = string
  default = "hello"
}

resource "terraform_data" "hello" {
  input = var.greeting
}

resource "terraform_data" "world" {
  input = "${terraform_data.hello.output} world"
}

module "pet" {
  source = "./modules/pet"
  name   = "rex"
}

output "message" {
  value = terraform_data.world.output
}

output "pet" {
  value = module.pet.name
}

# Set from a SOPS-encrypted secrets.sops.tfvars in the smoke test, see tests/smoke-terraform.sh
variable "api_token" {
  type      = string
  sensitive = true
  default   = "not-set"
}

output "api_token" {
  value     = var.api_token
  sensitive = true
}
