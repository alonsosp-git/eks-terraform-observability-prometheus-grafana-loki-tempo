data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# the cluster built by the EKS Foundations course (or any EKS cluster): endpoint, CA, VPC and subnets
data "aws_eks_cluster" "this" {
  name = var.cluster_name
}

data "aws_vpc" "cluster" {
  id = data.aws_eks_cluster.this.vpc_config[0].vpc_id
}

locals {
  name      = var.cluster_name
  region    = data.aws_region.current.region
  account   = data.aws_caller_identity.current.account_id
  namespace = "monitoring"

  managed      = var.grafana_mode == "managed"
  self_managed = var.grafana_mode == "self-managed"
  lt           = var.enable_logs_traces
  s3           = var.enable_logs_traces && var.logs_traces_storage == "s3"

  # the cluster's subnets (the course puts the control plane ENIs and nodes in the private subnets): the Amazon
  # Managed Grafana VPC connection goes there too
  private_subnet_ids = tolist(data.aws_eks_cluster.this.vpc_config[0].subnet_ids)
  vpc_cidr           = data.aws_vpc.cluster.cidr_block

  amp_query_url = trimsuffix(aws_prometheus_workspace.this.prometheus_endpoint, "/")

  tags = merge({
    project   = "eks-observability"
    cluster   = var.cluster_name
    ManagedBy = "terraform"
  }, var.tags)
}
