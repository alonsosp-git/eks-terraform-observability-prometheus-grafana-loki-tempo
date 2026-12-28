###############################################################################
# In-cluster collection: kube-prometheus-stack (Prometheus Operator + exporters; plus Grafana in self-managed mode)
# and lab-monitoring (the Prometheus AGENT that remote-writes to AMP)
###############################################################################
resource "helm_release" "kube_prometheus_stack" {
  name             = "kube-prometheus-stack"
  namespace        = local.namespace
  create_namespace = true
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = var.kube_prometheus_stack_version
  timeout          = 1200
  wait             = true

  values = concat(
    [file("${path.module}/../monitoring/kube-prometheus-stack.values.yaml")],
    local.self_managed ? [templatefile("${path.module}/../monitoring/grafana-self-managed.values.yaml.tftpl", {
      amp_query_url = local.amp_query_url
      region        = local.region
      namespace     = local.namespace
      logs_traces   = local.lt
    })] : []
  )

  # Grafana's Pod Identity association must exist before its pod starts (credentials are injected at pod creation)
  depends_on = [
    aws_eks_addon.pod_identity_agent,
    aws_eks_pod_identity_association.grafana_query,
    aws_iam_role_policy.grafana_query,
  ]
}

resource "helm_release" "lab_monitoring" {
  name      = "lab-monitoring"
  namespace = local.namespace
  chart     = "${path.module}/../monitoring/lab-monitoring"
  timeout   = 600

  values = [yamlencode({
    remoteWriteUrl = "${aws_prometheus_workspace.this.prometheus_endpoint}api/v1/remote_write"
    region         = local.region
    cluster        = local.name
    # self-managed Grafana: the dashboards as ConfigMaps for its sidecar (managed: uploaded by grafana_managed.tf)
    dashboards = local.self_managed ? merge(
      { "eks-foundations-overview" = file("${path.module}/../monitoring/dashboards/eks-foundations-overview.json") },
      local.lt ? { "eks-foundations-logs-traces" = file("${path.module}/../monitoring/dashboards/eks-foundations-logs-traces.json") } : {}
    ) : {}
  })]

  depends_on = [
    helm_release.kube_prometheus_stack, # PrometheusAgent / ServiceMonitor CRDs
    aws_eks_addon.pod_identity_agent,
    aws_eks_pod_identity_association.amp_ingest,
    aws_iam_role_policy.amp_ingest,
  ]
}
