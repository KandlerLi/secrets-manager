terraform {
  required_version = ">= 1.11.0"

  backend "s3" {
    bucket       = "jkandler-terraform-state"
    key          = "secrets-manager/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
