###############################################################################
# grafana_mode = "managed": Amazon Managed Grafana workspace
#   - sign-in: IAM Identity Center (must be enabled in the account / organization)
#   - data source auth: the workspace IAM role (AMP query only)
#   - VPC connection into the cluster's private subnets, so it reaches the internal Loki / Tempo NLBs
#   - content (data sources, folder, dashboards) managed as code with the grafana provider
###############################################################################
data "aws_ssoadmin_instances" "this" {
  count = local.managed ? 1 : 0
}

locals {
  identity_store_id = local.managed && length(try(data.aws_ssoadmin_instances.this[0].identity_store_ids, [])) > 0 ? tolist(data.aws_ssoadmin_instances.this[0].identity_store_ids)[0] : ""
}

data "aws_identitystore_user" "grafana_admin" {
  for_each          = local.managed ? toset(var.grafana_admin_usernames) : toset([])
  identity_store_id = local.identity_store_id
  alternate_identifier {
    unique_attribute {
      attribute_path  = "UserName"
      attribute_value = each.value
    }
  }
}

data "aws_iam_policy_document" "grafana_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["grafana.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account]
    }
  }
}

resource "aws_iam_role" "grafana" {
  count              = local.managed ? 1 : 0
  name               = "${local.name}-grafana-workspace"
  assume_role_policy = data.aws_iam_policy_document.grafana_assume.json
}

resource "aws_iam_role_policy" "grafana" {
  count = local.managed ? 1 : 0
  name  = "amp-query"
  role  = aws_iam_role.grafana[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["aps:QueryMetrics", "aps:GetSeries", "aps:GetLabels", "aps:GetMetricMetadata", "aps:ListRules", "aps:ListAlerts", "aps:ListAlertManagerAlerts", "aps:ListAlertManagerSilences", "aps:GetAlertManagerStatus", "aps:ListAlertManagerAlertGroups", "aps:DescribeWorkspace"]
        Resource = aws_prometheus_workspace.this.arn
      },
      {
        Effect   = "Allow"
        Action   = ["aps:ListWorkspaces"]
        Resource = "*"
      },
    ]
  })
}

# the workspace's network interfaces in the private subnets: outbound only (to the NLBs and, through the NAT
# gateway or an aps-workspaces VPC endpoint, to AMP)
resource "aws_security_group" "grafana" {
  count       = local.managed ? 1 : 0
  name        = "${local.name}-grafana-workspace"
  description = "Amazon Managed Grafana VPC connection (outbound only)"
  vpc_id      = data.aws_vpc.cluster.id

  egress {
    description = "Loki / Tempo NLBs and AWS APIs"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_grafana_workspace" "this" {
  count                    = local.managed ? 1 : 0
  name                     = local.name
  description              = "EKS observability: AMP metrics, Loki logs, Tempo traces"
  account_access_type      = "CURRENT_ACCOUNT"
  authentication_providers = ["AWS_SSO"]
  permission_type          = "CUSTOMER_MANAGED"
  role_arn                 = aws_iam_role.grafana[0].arn
  data_sources             = ["PROMETHEUS"]
  grafana_version          = var.grafana_version

  configuration = jsonencode({
    plugins         = { pluginAdminEnabled = false }
    unifiedAlerting = { enabled = true }
  })

  dynamic "vpc_configuration" {
    for_each = local.lt ? [1] : []
    content {
      subnet_ids         = local.private_subnet_ids
      security_group_ids = [aws_security_group.grafana[0].id]
    }
  }

  lifecycle {
    precondition {
      condition     = local.identity_store_id != ""
      error_message = "Amazon Managed Grafana (grafana_mode = \"managed\") signs users in with IAM Identity Center, which is not enabled in this account/region. Enable it (console: IAM Identity Center > Enable), create your user, then apply again - or use -var grafana_mode=self-managed."
    }
  }
}

resource "aws_grafana_role_association" "admins" {
  count        = local.managed && length(var.grafana_admin_usernames) > 0 ? 1 : 0
  role         = "ADMIN"
  user_ids     = [for u in data.aws_identitystore_user.grafana_admin : u.user_id]
  workspace_id = aws_grafana_workspace.this[0].id
}

# a service account + token so Terraform can manage the workspace's content through the Grafana API
resource "aws_grafana_workspace_service_account" "terraform" {
  count        = local.managed ? 1 : 0
  name         = "terraform"
  grafana_role = "ADMIN"
  workspace_id = aws_grafana_workspace.this[0].id
}

resource "aws_grafana_workspace_service_account_token" "terraform" {
  count              = local.managed ? 1 : 0
  name               = "terraform"
  service_account_id = aws_grafana_workspace_service_account.terraform[0].service_account_id
  seconds_to_live    = 2592000 # 30 days (the maximum): the next apply after that creates a new one
  workspace_id       = aws_grafana_workspace.this[0].id
}

# ------------------------------------------------------------------ content (dashboards as code)
resource "grafana_data_source" "amp" {
  count      = local.managed ? 1 : 0
  type       = "grafana-amazonprometheus-datasource"
  name       = "Amazon Managed Prometheus"
  uid        = "amp"
  url        = local.amp_query_url
  is_default = true
  json_data_encoded = jsonencode({
    httpMethod    = "POST"
    sigV4Auth     = true
    sigV4AuthType = "ec2_iam_role" # "Workspace IAM role"
    sigV4Region   = local.region
  })
  depends_on = [aws_iam_role_policy.grafana]
}

resource "grafana_data_source" "loki" {
  count = local.managed && local.lt ? 1 : 0
  type  = "loki"
  name  = "Loki"
  uid   = "loki"
  url   = "http://${data.aws_lb.gateway["loki"].dns_name}:3100"
  json_data_encoded = jsonencode({
    maxLines = 1000
    derivedFields = [{
      name            = "TraceID"
      matcherRegex    = "\"trace_id\":\"(\\w+)\""
      url             = "$${__value.raw}"
      datasourceUid   = "tempo"
      urlDisplayLabel = "View trace"
    }]
  })
}

resource "grafana_data_source" "tempo" {
  count = local.managed && local.lt ? 1 : 0
  type  = "tempo"
  name  = "Tempo"
  uid   = "tempo"
  url   = "http://${data.aws_lb.gateway["tempo"].dns_name}:3200"
  json_data_encoded = jsonencode({
    tracesToLogsV2 = {
      datasourceUid      = "loki"
      spanStartTimeShift = "-5m"
      spanEndTimeShift   = "5m"
      filterByTraceID    = true
      filterBySpanID     = false
      tags               = [{ key = "k8s.namespace.name", value = "k8s_namespace_name" }]
    }
    tracesToMetrics = { datasourceUid = "amp" }
    lokiSearch      = { datasourceUid = "loki" }
    nodeGraph       = { enabled = true }
    search          = { hide = false }
  })
  depends_on = [grafana_data_source.loki, grafana_data_source.amp]
}

resource "grafana_folder" "eks" {
  count = local.managed ? 1 : 0
  title = "EKS Foundations"
}

resource "grafana_dashboard" "overview" {
  count       = local.managed ? 1 : 0
  folder      = grafana_folder.eks[0].uid
  config_json = file("${path.module}/../monitoring/dashboards/eks-foundations-overview.json")
  overwrite   = true
  depends_on  = [grafana_data_source.amp]
}

resource "grafana_dashboard" "logs_traces" {
  count       = local.managed && local.lt ? 1 : 0
  folder      = grafana_folder.eks[0].uid
  config_json = file("${path.module}/../monitoring/dashboards/eks-foundations-logs-traces.json")
  overwrite   = true
  depends_on  = [grafana_data_source.tempo, grafana_data_source.loki]
}
