# Region: AWS_REGION (or AWS_DEFAULT_REGION / your profile), the same region as the cluster.
provider "aws" {
  default_tags {
    tags = local.tags
  }
}

# Helm talks to the existing EKS cluster with a short-lived token (aws eks get-token). The identity
# running Terraform needs cluster-admin on it: the cluster creator has it by default (access entries, API mode).
provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.this.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.this.name, "--region", local.region]
    }
  }
}

# Only used with grafana_mode = "managed": the Amazon Managed Grafana workspace API, authenticated with a service
# account token Terraform creates (grafana_managed.tf).
provider "grafana" {
  url  = local.managed ? "https://${aws_grafana_workspace.this[0].endpoint}" : "https://localhost"
  auth = local.managed ? aws_grafana_workspace_service_account_token.terraform[0].key : "unused"
}
