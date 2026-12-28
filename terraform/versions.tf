terraform {
  required_version = ">= 1.10.0, < 1.16.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.55"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.1"
    }
    # Amazon Managed Grafana content (data sources, folder, dashboards) - grafana_mode = "managed"
    grafana = {
      source  = "grafana/grafana"
      version = ">= 4.0.0, < 5.0.0"
    }
  }
}
