###############################################################################
# EKS Pod Identity: each in-cluster component gets its own least-privilege IAM role - no access keys in the cluster
#   prometheus-agent -> AMP remote write          loki / tempo -> their own S3 bucket
#   grafana (self-managed only) -> AMP query
###############################################################################
resource "aws_eks_addon" "pod_identity_agent" {
  count                       = var.create_pod_identity_agent ? 1 : 0
  cluster_name                = data.aws_eks_cluster.this.name
  addon_name                  = "eks-pod-identity-agent"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
}

data "aws_iam_policy_document" "pod_identity_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
    # only pods of this cluster
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account]
    }
    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [data.aws_eks_cluster.this.arn]
    }
  }
}

# ------------------------------------------------------------------ Prometheus agent -> AMP (write only)
resource "aws_iam_role" "amp_ingest" {
  name               = "${local.name}-amp-ingest"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json
}

resource "aws_iam_role_policy" "amp_ingest" {
  name = "remote-write"
  role = aws_iam_role.amp_ingest.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["aps:RemoteWrite"]
      Resource = aws_prometheus_workspace.this.arn
    }]
  })
}

resource "aws_eks_pod_identity_association" "amp_ingest" {
  cluster_name    = data.aws_eks_cluster.this.name
  namespace       = local.namespace
  service_account = "prometheus-agent"
  role_arn        = aws_iam_role.amp_ingest.arn
}

# ------------------------------------------------------------------ self-managed Grafana -> AMP (query only)
resource "aws_iam_role" "grafana_query" {
  count              = local.self_managed ? 1 : 0
  name               = "${local.name}-grafana-query"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json
}

resource "aws_iam_role_policy" "grafana_query" {
  count = local.self_managed ? 1 : 0
  name  = "query"
  role  = aws_iam_role.grafana_query[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["aps:QueryMetrics", "aps:GetSeries", "aps:GetLabels", "aps:GetMetricMetadata"]
      Resource = aws_prometheus_workspace.this.arn
    }]
  })
}

resource "aws_eks_pod_identity_association" "grafana_query" {
  count           = local.self_managed ? 1 : 0
  cluster_name    = data.aws_eks_cluster.this.name
  namespace       = local.namespace
  service_account = "grafana"
  role_arn        = aws_iam_role.grafana_query[0].arn
}

# ------------------------------------------------------------------ Loki / Tempo -> S3
resource "aws_iam_role" "store" {
  for_each           = local.s3 ? toset(["loki", "tempo"]) : toset([])
  name               = "${local.name}-${each.key}-s3"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json
}

resource "aws_iam_role_policy" "store" {
  for_each = local.s3 ? toset(["loki", "tempo"]) : toset([])
  name     = "bucket"
  role     = aws_iam_role.store[each.key].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket", "s3:GetBucketLocation"]
        Resource = aws_s3_bucket.store[each.key].arn
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:GetObjectTagging", "s3:PutObjectTagging"]
        Resource = "${aws_s3_bucket.store[each.key].arn}/*"
      },
    ]
  })
}

resource "aws_eks_pod_identity_association" "store" {
  for_each        = local.s3 ? toset(["loki", "tempo"]) : toset([])
  cluster_name    = data.aws_eks_cluster.this.name
  namespace       = local.namespace
  service_account = each.key
  role_arn        = aws_iam_role.store[each.key].arn
}
