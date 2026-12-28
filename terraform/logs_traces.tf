###############################################################################
# Logs and traces: Loki, Tempo, the OpenTelemetry Collector (DaemonSet) and the best-bags demo app
###############################################################################
resource "helm_release" "lab_logs_traces" {
  count     = local.lt ? 1 : 0
  name      = "lab-logs-traces"
  namespace = local.namespace
  chart     = "${path.module}/../monitoring/lab-logs-traces"
  timeout   = 900
  wait      = true # with Amazon Managed Grafana also waits until both internal NLBs have an address

  values = [yamlencode({
    cluster = local.name
    storage = {
      type        = var.logs_traces_storage
      region      = local.region
      lokiBucket  = local.s3 ? aws_s3_bucket.store["loki"].id : ""
      tempoBucket = local.s3 ? aws_s3_bucket.store["tempo"].id : ""
    }
    loki  = { retention = "${var.loki_retention_days * 24}h" }
    tempo = { retention = "${var.tempo_retention_hours}h" }
    # Amazon Managed Grafana reaches Loki / Tempo through internal NLBs (VPC only); self-managed uses ClusterIP
    gateway = {
      enabled      = local.managed
      sourceRanges = [local.vpc_cidr]
    }
  })]

  depends_on = [
    helm_release.lab_monitoring, # ServiceMonitor CRD, namespace
    aws_eks_pod_identity_association.store,
    aws_iam_role_policy.store,
    aws_s3_bucket_policy.store,
  ]
}

# the internal NLBs the AWS cloud provider created for the two gateway Services (managed mode only)
data "aws_lb" "gateway" {
  for_each = local.managed && local.lt ? toset(["loki", "tempo"]) : toset([])
  tags = {
    "kubernetes.io/service-name"                = "${local.namespace}/${each.key}-gateway"
    "kubernetes.io/cluster/${var.cluster_name}" = "owned"
  }
  depends_on = [helm_release.lab_logs_traces]
}
