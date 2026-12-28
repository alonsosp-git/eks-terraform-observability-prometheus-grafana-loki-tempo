###############################################################################
# Amazon Managed Service for Prometheus: central metrics storage, rule evaluation and Alertmanager
###############################################################################
resource "aws_prometheus_workspace" "this" {
  alias = local.name
}

# alerting + recording rules (the same file promtool unit-tests: monitoring/tests)
resource "aws_prometheus_rule_group_namespace" "lab" {
  name         = "eks-foundations"
  workspace_id = aws_prometheus_workspace.this.id
  data         = file("${path.module}/../monitoring/rules/lab-alerts.rules.yaml")
}

resource "aws_prometheus_alert_manager_definition" "this" {
  workspace_id = aws_prometheus_workspace.this.id
  definition   = file("${path.module}/../monitoring/alertmanager.yaml")
}
