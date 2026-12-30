terraform {
  required_version = ">= 1.9.0"

  cloud {
    organization = "tomo-project"

    workspaces {
      name = "tomo-dev-frontend"
    }
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
