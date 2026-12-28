variable "cluster_name" {
  description = "Name of the existing EKS cluster to observe (the EKS Foundations course default is eks-foundations)."
  type        = string
  default     = "eks-foundations"
}

variable "grafana_mode" {
  description = <<-EOT
    Where Grafana runs:
      "managed"      - Amazon Managed Grafana workspace (AWS-managed, SSO sign-in through IAM Identity Center, VPC
                       connection to reach Loki / Tempo through internal NLBs). The usual enterprise choice on AWS.
      "self-managed" - Grafana OSS inside the cluster (kube-prometheus-stack), opened with kubectl port-forward;
                       Loki / Tempo stay ClusterIP-only. No Identity Center needed, no per-user license.
  EOT
  type        = string
  default     = "managed"

  validation {
    condition     = contains(["managed", "self-managed"], var.grafana_mode)
    error_message = "The grafana_mode must be \"managed\" or \"self-managed\"."
  }
}

variable "enable_logs_traces" {
  description = "Also run Loki (logs), Tempo (traces), the OpenTelemetry Collector and the best-bags demo app."
  type        = bool
  default     = true
}

variable "logs_traces_storage" {
  description = "\"s3\" (default: Loki chunks and Tempo blocks in S3, kept across restarts) or \"local\" (emptyDir, lost when a pod moves)."
  type        = string
  default     = "s3"

  validation {
    condition     = contains(["s3", "local"], var.logs_traces_storage)
    error_message = "The logs_traces_storage must be \"s3\" or \"local\"."
  }
}

variable "loki_retention_days" {
  description = "Days of logs Loki keeps."
  type        = number
  default     = 7
}

variable "tempo_retention_hours" {
  description = "Hours of traces Tempo keeps."
  type        = number
  default     = 48
}

variable "grafana_admin_usernames" {
  description = <<-EOT
    grafana_mode = "managed": IAM Identity Center user names (e.g. "jane.doe") that get the ADMIN role in the workspace.
    Leave empty to assign users later in the console (Amazon Managed Grafana > workspace > Authentication).
  EOT
  type        = list(string)
  default     = []
}

variable "grafana_version" {
  description = "Amazon Managed Grafana version (12.4 includes the Amazon Managed Service for Prometheus data source plugin)."
  type        = string
  default     = "12.4"
}

variable "create_pod_identity_agent" {
  description = "Install the eks-pod-identity-agent add-on. Set false if the cluster already has it (e.g. added in infra/)."
  type        = bool
  default     = true
}

variable "kube_prometheus_stack_version" {
  description = "kube-prometheus-stack Helm chart version (prometheus-community)."
  type        = string
  default     = "87.19.0"
}

variable "s3_force_destroy" {
  description = "Let terraform destroy delete the Loki / Tempo buckets even when they still hold data (lab: true; production: false)."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Extra tags for every AWS resource."
  type        = map(string)
  default     = {}
}
