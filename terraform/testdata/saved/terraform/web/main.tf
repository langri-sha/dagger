terraform {
  required_version = "1.17.3"

  backend "local" {
    path = "/run/state/terraform.tfstate"
  }
}

variable "token" {
  type      = string
  sensitive = true
  default   = "token-value-1234"
}

resource "terraform_data" "created" {
  input = "created-value-5678"
}

resource "terraform_data" "updated" {
  input = "after-value-9012"
}

resource "terraform_data" "sensitive" {
  input = var.token
}

output "created_input" {
  value = terraform_data.created.input
}

output "token" {
  value     = var.token
  sensitive = true
}

resource "terraform_data" "replaced" {
  input            = "kept-value-1111"
  triggers_replace = "trigger-2"
}

resource "terraform_data" "replaced_first" {
  input            = "kept-value-2222"
  triggers_replace = "trigger-2"

  lifecycle {
    create_before_destroy = true
  }
}

resource "terraform_data" "new_name" {
  input = "moved-value-3333"
}

moved {
  from = terraform_data.old_name
  to   = terraform_data.new_name
}
