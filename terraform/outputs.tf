output "grafana_mode" {
  value = var.grafana_mode
}

output "grafana_url" {
  description = "Where to open Grafana"
  value       = local.managed ? "https://${aws_grafana_workspace.this[0].endpoint}" : "http://localhost:3000  (first run: kubectl -n monitoring port-forward svc/grafana 3000:80)"
}

output "grafana_admin_password_command" {
  description = "Self-managed Grafana: prints the password of the user admin (generated once by the Grafana chart)"
  value       = local.self_managed ? "kubectl -n ${local.namespace} get secret grafana -o jsonpath='{.data.admin-password}' | base64 -d; echo" : ""
}

output "amp_workspace_id" {
  value = aws_prometheus_workspace.this.id
}

output "amp_remote_write_url" {
  value = "${aws_prometheus_workspace.this.prometheus_endpoint}api/v1/remote_write"
}

output "amp_query_url" {
  value = "${aws_prometheus_workspace.this.prometheus_endpoint}api/v1/query"
}

output "loki_url" {
  description = "Loki as Grafana reaches it"
  value       = !local.lt ? "" : (local.managed ? "http://${data.aws_lb.gateway["loki"].dns_name}:3100" : "http://loki.${local.namespace}.svc:3100")
}

output "tempo_url" {
  description = "Tempo as Grafana reaches it"
  value       = !local.lt ? "" : (local.managed ? "http://${data.aws_lb.gateway["tempo"].dns_name}:3200" : "http://tempo.${local.namespace}.svc:3200")
}

output "loki_bucket" {
  value = local.s3 ? aws_s3_bucket.store["loki"].id : ""
}

output "tempo_bucket" {
  value = local.s3 ? aws_s3_bucket.store["tempo"].id : ""
}
