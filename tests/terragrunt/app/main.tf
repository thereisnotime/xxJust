variable "cidr" {
  type = string
}

resource "terraform_data" "app" {
  input = "app in ${var.cidr}"
}

output "placement" {
  value = terraform_data.app.output
}
