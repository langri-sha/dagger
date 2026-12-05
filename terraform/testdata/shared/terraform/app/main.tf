terraform {
  required_version = "1.17.3"
}

module "network" {
  source = "../modules/network"
}

output "cidr" {
  value = module.network.cidr
}
