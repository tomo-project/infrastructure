terraform {
  required_version = ">= 1.9.0"

  cloud {
    organization = "tomo-project"

    workspaces {
      name = "tomo-prod-backend"
    }
  }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
  }
}
