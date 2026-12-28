# EKS Observability: Prometheus (AMP), Grafana, Loki and Tempo with Terraform

Production-style observability for an **Amazon EKS** cluster on **real AWS**, built with Terraform and Helm.
It adds metrics, logs and traces to the cluster from the
[EKS Foundations with Terraform](https://github.com/lm-academy/eks-foundations-starter) course. It works with any
EKS cluster that uses access entries.

| Signal | Collected by (in the cluster) | Stored in | Viewed in |
|---|---|---|---|
| **Metrics** | Prometheus **agent** (Prometheus Operator), node-exporter, kube-state-metrics | **Amazon Managed Service for Prometheus** (AMP): storage, rules, Alertmanager | Grafana |
| **Logs** | **OpenTelemetry Collector** DaemonSet (pod log files) | **Loki** → S3 | Grafana |
| **Traces** | OpenTelemetry SDK → **OpenTelemetry Collector** (OTLP) | **Tempo** → S3 | Grafana |

You choose where Grafana runs with one variable:

| `grafana_mode` | Grafana | Sign-in | How Grafana reaches Loki / Tempo |
|---|---|---|---|
| `managed` (default) | **Amazon Managed Grafana** workspace | AWS IAM Identity Center (SSO) | Workspace VPC connection → **internal** NLBs |
| `self-managed` | Grafana OSS **in the cluster** (kube-prometheus-stack) | Grafana `admin` user | ClusterIP Services (nothing exposed) |

Both modes use the same dashboards, alert rules and data pipeline. The only difference is where Grafana runs.

![EKS Foundations - Overview](docs/images/dashboard-overview.png)
![EKS Foundations - best-bags: metrics, logs and traces](docs/images/dashboard-logs-traces.png)

## Architecture

```
 EKS cluster (namespace monitoring)                          AWS managed / regional services
 ───────────────────────────────────────────────────         ──────────────────────────────────────────────
 PrometheusAgent ── remote_write (SigV4, Pod Identity) ───►  Amazon Managed Service for Prometheus
   scrapes: kubelet/cAdvisor, API server, CoreDNS,             ├─ metrics (150 days)
   node-exporter, kube-state-metrics, nginx, best-bags         ├─ alerting + recording rules
                                                               └─ Alertmanager
 OpenTelemetry Collector (DaemonSet)
   pod logs (filelog) ──► Loki  ──(Pod Identity)──────────►  S3 bucket  <cluster>-loki-*
   OTLP traces        ──► Tempo ──(Pod Identity)──────────►  S3 bucket  <cluster>-tempo-*

 best-bags demo app: /metrics, OTel traces, JSON logs with trace_id

 Grafana
   managed:      Amazon Managed Grafana ─ AMP (workspace IAM role) ─ Loki/Tempo via internal NLB (VPC connection)
   self-managed: grafana pod ─ AMP (Pod Identity, read-only) ─ Loki/Tempo via ClusterIP
```

There are no access keys anywhere in the cluster. Each component gets its own least-privilege IAM role through
**EKS Pod Identity**.

## Quick start

```bash
# 0. an EKS cluster you can reach with kubectl (e.g. the EKS Foundations course cluster), AWS_REGION set
aws eks update-kubeconfig --name eks-foundations

# 1. configure
cd terraform
cp terraform.tfvars.example terraform.tfvars     # pick grafana_mode, your Identity Center user, ...

# 2. deploy (about 10-15 minutes)
terraform init -backend-config="bucket=YOUR_STATE_BUCKET"
terraform apply

# 3. sample workload with a Prometheus exporter
kubectl apply -f ../k8s/

# 4. where is everything
bash ../monitoring/urls.sh
```

Then open Grafana and go to **Dashboards > EKS Foundations**.

## Manuals

| # | Manual | What it covers |
|---|---|---|
| 1 | [Prerequisites](docs/01-prerequisites.md) | Cluster, node size, tools, state bucket, IAM Identity Center |
| 2 | [Metrics: Prometheus agent + AMP](docs/02-metrics-prometheus-amp.md) | Deploy and verify the metrics pipeline |
| 3 | [Grafana: Amazon Managed Grafana](docs/03-grafana-managed.md) | `grafana_mode = "managed"`: SSO, VPC connection, dashboards as code |
| 4 | [Grafana: self-managed in the cluster](docs/04-grafana-self-managed.md) | `grafana_mode = "self-managed"`: port-forward, admin password |
| 5 | [Logs and traces: Loki, Tempo, OpenTelemetry](docs/05-logs-traces-loki-tempo.md) | S3 storage, collector, demo app, log ↔ trace links |
| 6 | [Alerts and recording rules](docs/06-alerts-and-rules.md) | Rules in AMP, Alertmanager, SNS, promtool tests |
| 7 | [Operations, cost and teardown](docs/07-operations-cost-teardown.md) | Stop/start, switching modes, costs, destroy |
| 8 | [Troubleshooting](docs/08-troubleshooting.md) | "No data" checklist and common errors |

## Repository layout

```
terraform/                     root module (state: S3 backend)
  amp.tf                       AMP workspace, rule groups, Alertmanager definition
  pod_identity.tf              Pod Identity add-on, IAM roles + associations (agent, Grafana, Loki, Tempo)
  storage.tf                   S3 buckets for Loki and Tempo (private, encrypted, TLS-only, lifecycle)
  agent.tf                     kube-prometheus-stack + lab-monitoring (Prometheus agent) with Helm
  logs_traces.tf               lab-logs-traces chart (Loki, Tempo, OTel Collector, best-bags)
  grafana_managed.tf           Amazon Managed Grafana workspace, VPC connection, SSO users, data sources, dashboards
monitoring/
  kube-prometheus-stack.values.yaml          operator + exporters only (agent pattern)
  grafana-self-managed.values.yaml.tftpl     Grafana in the cluster (self-managed mode)
  lab-monitoring/                            PrometheusAgent, RBAC, nginx ServiceMonitor, dashboard ConfigMaps
  lab-logs-traces/                           Loki, Tempo, OpenTelemetry Collector, best-bags demo app
  rules/, tests/, alertmanager.yaml          alerting + recording rules and their promtool unit tests
  dashboards/                                Grafana dashboards (JSON, dashboards as code)
  urls.sh, query.sh, load.sh, test-rules.sh  helper scripts
k8s/                           nginx with the Prometheus exporter sidecar (+ its metrics Service)
docs/                          the manuals
```

## Cost

This creates billable resources: AMP (samples ingested and stored), Amazon Managed Grafana (per active user),
two internal NLBs (managed mode), S3, and the extra pods on your nodes. See
[Operations, cost and teardown](docs/07-operations-cost-teardown.md), and run `terraform destroy` when you are done.

## Credits

The cluster and the learning path come from Lauro Müller's
[EKS Foundations with Terraform](https://www.lauromueller.com/courses/eks-terraform) course
([starter repo](https://github.com/lm-academy/eks-foundations-starter)). The observability concepts come from the
courses *Kubernetes Monitoring with Prometheus*, *Prometheus and Grafana: Visualizing Application Performance* and
*DevOps Foundations: Monitoring and Observability*. This repository is a personal extension and is not affiliated
with those courses and I did the integration for this project.
