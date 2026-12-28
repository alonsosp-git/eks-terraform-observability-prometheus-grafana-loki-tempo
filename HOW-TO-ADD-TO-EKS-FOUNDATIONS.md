# How to add the observability and telemetry files to eks-foundations-starter (real AWS)

This repository contains **only** the observability and telemetry files (Prometheus agent, Amazon Managed Service for Prometheus,
Grafana, Loki, Tempo, OpenTelemetry). The course project itself belongs to its author and is not included: get it from
https://github.com/lm-academy/eks-foundations-starter and build its cluster first (`infra/`, labs up to
"Connect and deploy nginx").

## How to add them to the project

1. **Copy the folders `terraform/` and `monitoring/` of this repository into `eks-foundations-starter/`**, next to
   its `infra/` folder (optionally `docs/` too). Nothing of the course is replaced: every file is new.

```bash
# in the folder that holds both repositories
git clone https://github.com/YOUR_USER/eks-observability-amp-grafana-loki-tempo_for_real_AWS.git obs
cp -r obs/terraform obs/monitoring eks-foundations-starter/
cp -r obs/docs eks-foundations-starter/          # optional
```

   On Windows you can drag the two folders into `eks-foundations-starter` in File Explorer instead.

2. **Change one course file by hand:** `infra/variables.tf`, default of `node_group_instance_types` =
   `["t3.medium", "t3a.medium"]`, then `terraform apply` in `infra/` (t3.small nodes are too small for the stack).
3. **Configure:** `cp terraform/terraform.tfvars.example terraform/terraform.tfvars` and edit it
   (`grafana_mode`, `grafana_admin_usernames`, `enable_logs_traces`).
4. **Deploy**, from `eks-foundations-starter/terraform`:

```bash
cd eks-foundations-starter/terraform
setopt interactivecomments                      # zsh in the devcontainer: allow # comments
export AWS_REGION=us-east-1
aws eks update-kubeconfig --name eks-foundations
terraform init -backend-config="bucket=YOUR_STATE_BUCKET"
terraform apply
kubectl apply -f ../k8s/                        # the course nginx (unchanged)
bash ../monitoring/nginx/enable-nginx-metrics.sh # adds its Prometheus exporter
bash ../monitoring/query.sh 'count by (job) (up)'
bash ../monitoring/urls.sh                      # where Grafana is
```

5. **Logs and traces (Part 2):** set `enable_logs_traces = true` in `terraform.tfvars` and run `terraform apply` again.

Step-by-step guides: `Prometheus-Grafana-Observability-Next-Steps-AWS.docx` and
`Loki-Tempo-Logs-Traces-Next-Steps-AWS.docx`.

## Check after copying

```bash
cd eks-foundations-starter
ls infra k8s terraform monitoring               # four folders side by side
ls terraform/*.tf | wc -l                       # 12
ls monitoring/nginx monitoring/lab-monitoring monitoring/lab-logs-traces
```

## Every file

"Part" says which guide uses it. Copy all of them, also the Part 2 files: Terraform reads them even while logs
and traces are turned off.

| File in this repository | Goes to | New or replaces | Part | What it is |
|---|---|---|---|---|
| `terraform/versions.tf` | `eks-foundations-starter/terraform/versions.tf` | new | Part 1 | Terraform 1.10-1.15 and the providers aws, helm and grafana |
| `terraform/backend.tf` | `eks-foundations-starter/terraform/backend.tf` | new | Part 1 | Remote state in your S3 bucket, own key eks-observability/terraform.tfstate (never touches the course state) |
| `terraform/providers.tf` | `eks-foundations-starter/terraform/providers.tf` | new | Part 1 | AWS provider (region from AWS_REGION), Helm connected to the cluster with aws eks get-token, Grafana API provider (managed mode) |
| `terraform/variables.tf` | `eks-foundations-starter/terraform/variables.tf` | new | Part 1 | Settings: cluster_name, grafana_mode, enable_logs_traces, logs_traces_storage, retention, grafana_admin_usernames ... |
| `terraform/locals.tf` | `eks-foundations-starter/terraform/locals.tf` | new | Part 1 | Finds the existing cluster by name (data "aws_eks_cluster"), its VPC and subnets; shared names and tags |
| `terraform/amp.tf` | `eks-foundations-starter/terraform/amp.tf` | new | Part 1 | Amazon Managed Service for Prometheus workspace, rule groups namespace, Alertmanager definition |
| `terraform/pod_identity.tf` | `eks-foundations-starter/terraform/pod_identity.tf` | new | Parts 1 and 2 | eks-pod-identity-agent add-on; IAM roles + Pod Identity associations: agent (write), self-managed Grafana (read), Loki and Tempo (their S3 bucket) |
| `terraform/agent.tf` | `eks-foundations-starter/terraform/agent.tf` | new | Part 1 | Helm releases kube-prometheus-stack (operator, exporters; Grafana in self-managed mode) and lab-monitoring (the agent) |
| `terraform/grafana_managed.tf` | `eks-foundations-starter/terraform/grafana_managed.tf` | new | Parts 1 and 2 | Amazon Managed Grafana: workspace, IAM role, Identity Center admins, VPC connection, token; data sources and dashboards as code |
| `terraform/logs_traces.tf` | `eks-foundations-starter/terraform/logs_traces.tf` | new | Part 2 | Helm release lab-logs-traces (Loki, Tempo, OpenTelemetry Collector, best-bags) and the internal NLB lookup |
| `terraform/storage.tf` | `eks-foundations-starter/terraform/storage.tf` | new | Part 2 | S3 buckets for Loki and Tempo: private, encrypted, TLS only, lifecycle expiry |
| `terraform/outputs.tf` | `eks-foundations-starter/terraform/outputs.tf` | new | Part 1 | grafana_url, amp_* URLs, loki_url, tempo_url, bucket names, Grafana password command |
| `terraform/terraform.tfvars.example` | `eks-foundations-starter/terraform/terraform.tfvars.example` | new | Part 1 | Example settings: copy to terraform.tfvars and edit (terraform.tfvars is never committed) |
| `monitoring/kube-prometheus-stack.values.yaml` | `eks-foundations-starter/monitoring/kube-prometheus-stack.values.yaml` | new | Part 1 | Agent pattern: operator, node-exporter, kube-state-metrics, ServiceMonitors; no in-cluster Prometheus server or Alertmanager |
| `monitoring/grafana-self-managed.values.yaml.tftpl` | `eks-foundations-starter/monitoring/grafana-self-managed.values.yaml.tftpl` | new | Parts 1 and 2 | Self-managed Grafana: Pod Identity SigV4, AMP plugin, provisioned data sources (AMP; Loki and Tempo in Part 2), dashboard sidecar |
| `monitoring/lab-monitoring/Chart.yaml` | `eks-foundations-starter/monitoring/lab-monitoring/Chart.yaml` | new | Part 1 | Helm chart lab-monitoring: metadata |
| `monitoring/lab-monitoring/values.yaml` | `eks-foundations-starter/monitoring/lab-monitoring/values.yaml` | new | Part 1 | Chart settings (remote-write URL, region and cluster are set by Terraform) |
| `monitoring/lab-monitoring/templates/agent.yaml` | `eks-foundations-starter/monitoring/lab-monitoring/templates/agent.yaml` | new | Part 1 | The PrometheusAgent (scrape + remote_write with SigV4), its service account and RBAC |
| `monitoring/lab-monitoring/templates/servicemonitor-nginx.yaml` | `eks-foundations-starter/monitoring/lab-monitoring/templates/servicemonitor-nginx.yaml` | new | Part 1 | Tells the agent to scrape the nginx exporter (Service nginx-metrics, port metrics) |
| `monitoring/lab-monitoring/templates/dashboards.yaml` | `eks-foundations-starter/monitoring/lab-monitoring/templates/dashboards.yaml` | new | Part 1 | Self-managed mode: dashboards as ConfigMaps for the Grafana sidecar |
| `monitoring/rules/lab-alerts.rules.yaml` | `eks-foundations-starter/monitoring/rules/lab-alerts.rules.yaml` | new | Part 1 | Alerting and recording rules (nodes, workloads, nginx), uploaded to the AMP workspace |
| `monitoring/tests/lab-alerts.test.yaml` | `eks-foundations-starter/monitoring/tests/lab-alerts.test.yaml` | new | Part 1 | promtool unit tests of the rules |
| `monitoring/alertmanager.yaml` | `eks-foundations-starter/monitoring/alertmanager.yaml` | new | Part 1 | Alertmanager definition of the workspace (add an SNS receiver for notifications) |
| `monitoring/dashboards/eks-foundations-overview.json` | `eks-foundations-starter/monitoring/dashboards/eks-foundations-overview.json` | new | Part 1 | Dashboard EKS Foundations - Overview (cluster, nodes, namespaces, nginx) |
| `monitoring/dashboards/eks-foundations-logs-traces.json` | `eks-foundations-starter/monitoring/dashboards/eks-foundations-logs-traces.json` | new | Part 2 | Dashboard best-bags: metrics, logs and traces |
| `monitoring/nginx/nginx-status-configmap.yaml` | `eks-foundations-starter/monitoring/nginx/nginx-status-configmap.yaml` | new | Part 1 | nginx stub_status on port 8080 for the exporter (mounted into the course nginx) |
| `monitoring/nginx/nginx-exporter-patch.yaml` | `eks-foundations-starter/monitoring/nginx/nginx-exporter-patch.yaml` | new | Part 1 | Patch for the course nginx Deployment: mounts stub_status, adds the exporter sidecar (course file stays unchanged) |
| `monitoring/nginx/nginx-metrics-service.yaml` | `eks-foundations-starter/monitoring/nginx/nginx-metrics-service.yaml` | new | Part 1 | ClusterIP Service nginx-metrics that the ServiceMonitor selects |
| `monitoring/nginx/enable-nginx-metrics.sh` | `eks-foundations-starter/monitoring/nginx/enable-nginx-metrics.sh` | new | Part 1 | Applies the three files above to the running nginx |
| `monitoring/nginx/disable-nginx-metrics.sh` | `eks-foundations-starter/monitoring/nginx/disable-nginx-metrics.sh` | new | Part 1 | Removes the exporter again |
| `monitoring/query.sh` | `eks-foundations-starter/monitoring/query.sh` | new | Part 1 | Runs a PromQL query against AMP, signed with your AWS credentials |
| `monitoring/urls.sh` | `eks-foundations-starter/monitoring/urls.sh` | new | Part 1 | Prints where everything is (Terraform outputs, explained) |
| `monitoring/load.sh` | `eks-foundations-starter/monitoring/load.sh` | new | Part 1 | Sends traffic to nginx from inside the cluster (fires NginxHighRequestRate) |
| `monitoring/test-rules.sh` | `eks-foundations-starter/monitoring/test-rules.sh` | new | Part 1 | Runs promtool (rule check + tests) inside the agent pod |
| `monitoring/lab-logs-traces/Chart.yaml` | `eks-foundations-starter/monitoring/lab-logs-traces/Chart.yaml` | new | Part 2 | Helm chart lab-logs-traces: metadata |
| `monitoring/lab-logs-traces/values.yaml` | `eks-foundations-starter/monitoring/lab-logs-traces/values.yaml` | new | Part 2 | Images, storage (s3 / local), retention, gateway, demo app settings |
| `monitoring/lab-logs-traces/templates/loki.yaml` | `eks-foundations-starter/monitoring/lab-logs-traces/templates/loki.yaml` | new | Part 2 | Loki: service account, configuration (S3 or filesystem), Deployment, Service, internal gateway |
| `monitoring/lab-logs-traces/templates/tempo.yaml` | `eks-foundations-starter/monitoring/lab-logs-traces/templates/tempo.yaml` | new | Part 2 | Tempo: service account, configuration (S3 or local), Deployment, Service, internal gateway |
| `monitoring/lab-logs-traces/templates/collector.yaml` | `eks-foundations-starter/monitoring/lab-logs-traces/templates/collector.yaml` | new | Part 2 | OpenTelemetry Collector DaemonSet: pod logs to Loki, OTLP traces to Tempo |
| `monitoring/lab-logs-traces/templates/_gateway.tpl` | `eks-foundations-starter/monitoring/lab-logs-traces/templates/_gateway.tpl` | new | Part 2 | Internal Network Load Balancer Service (managed Grafana only) |
| `monitoring/lab-logs-traces/templates/app.yaml` | `eks-foundations-starter/monitoring/lab-logs-traces/templates/app.yaml` | new | Part 2 | best-bags Deployment (with shopper), Service, ServiceMonitor |
| `monitoring/lab-logs-traces/app/app.js` | `eks-foundations-starter/monitoring/lab-logs-traces/app/app.js` | new | Part 2 | best-bags demo shop: metrics, custom spans, JSON logs with trace_id |
| `monitoring/lab-logs-traces/app/tracing.js` | `eks-foundations-starter/monitoring/lab-logs-traces/app/tracing.js` | new | Part 2 | OpenTelemetry SDK setup (http + express instrumentation) |
| `monitoring/lab-logs-traces/app/package.json` | `eks-foundations-starter/monitoring/lab-logs-traces/app/package.json` | new | Part 2 | best-bags npm dependencies |
| `docs/01-prerequisites.md ... 08-troubleshooting.md` | `eks-foundations-starter/docs/01-prerequisites.md` | new | docs | The eight manuals (optional) |
| `docs/images/dashboard-overview.png, dashboard-logs-traces.png` | `eks-foundations-starter/docs/images/dashboard-overview.png` | new | docs | Screenshots used by the README (optional) |

## Course files

| Course file | What to do |
|---|---|
| `infra/variables.tf` | Change by hand: `node_group_instance_types` default `["t3.medium", "t3a.medium"]` |
| `infra/*` (everything else), `k8s/*`, `.devcontainer/*`, `_labs/*`, `README.md` | Leave unchanged |

Do not copy `.terraform/` folders or a `terraform.tfvars` from anywhere else: keep your own.
