# EKS Observability on AWS: Prometheus (AMP), Grafana, Loki and Tempo with Terraform

This project is based on the **EKS Foundations with Terraform** starter repository:
**https://github.com/lm-academy/eks-foundations-starter/tree/main**.

Following that course, I built an Amazon EKS cluster with Terraform: VPC, IAM roles, control plane, networking
add-ons, a Spot managed node group and CoreDNS. **On top of it, I added a complete observability stack** that
covers all three signals (metrics, logs and traces). It follows the pattern enterprises use on AWS: lightweight
agents in the cluster, managed or durable storage outside it, and everything defined as code.

## Screenshots

**EKS Foundations - Overview**: cluster health, node CPU and memory, CPU and memory by namespace, nginx

![EKS Foundations - Overview](docs/images/dashboard-overview.png)

**EKS Foundations - best-bags: metrics, logs and traces**: request rate, error rate, latency, Loki logs, Tempo traces

![EKS Foundations - best-bags: metrics, logs and traces](docs/images/dashboard-logs-traces.png)

## What I implemented

| Area | What I built |
|---|---|
| **Metrics** | A **Prometheus agent** (Prometheus Operator, agent mode) that scrapes the kubelet/cAdvisor, API server, CoreDNS, node-exporter, kube-state-metrics, nginx and the demo app, and **remote-writes** to **Amazon Managed Service for Prometheus (AMP)** with SigV4 |
| **Logs** | An **OpenTelemetry Collector** DaemonSet that reads every pod's log files, enriches them with Kubernetes metadata and sends them to **Loki** (OTLP), stored in **S3** |
| **Traces** | Applications send OTLP traces to the same **OpenTelemetry Collector**, which forwards them to **Tempo**, stored in **S3** |
| **Dashboards** | **Grafana** with two dashboards as code: a cluster/nginx **Overview** and an application dashboard that puts metrics, logs and traces side by side |
| **Grafana, two ways** | A switch, `grafana_mode`: **Amazon Managed Grafana** (SSO with IAM Identity Center, VPC connection) or **self-managed Grafana** in the cluster |
| **Correlation** | Click a `trace_id` in a log line to open the trace in Tempo; from a span, jump to its logs in Loki or its metrics in AMP |
| **Alerting** | Alerting and recording rules evaluated **in AMP**, routed by AMP's **Alertmanager** (SNS-ready), and unit-tested with **promtool** |
| **Security** | **EKS Pod Identity** for every component: no access keys in the cluster, one least-privilege IAM role per component (write metrics, query metrics, one S3 bucket each). Private, encrypted, TLS-only S3 buckets. Loki and Tempo are never exposed to the internet |
| **Demo app** | **best-bags**, a small Node.js shop instrumented with Prometheus metrics, OpenTelemetry traces and JSON logs carrying the trace ID, plus nginx with a Prometheus exporter sidecar |
| **Infrastructure as code** | One Terraform root module (S3 remote state) that installs everything, including the Helm releases, and removes it with `terraform destroy` |
| **Documentation** | Eight step-by-step manuals, from prerequisites to troubleshooting (below) |

### Tech stack

Terraform · AWS (EKS, Amazon Managed Service for Prometheus, Amazon Managed Grafana, IAM, EKS Pod Identity, S3,
IAM Identity Center, Network Load Balancer) · Helm · Kubernetes · Prometheus Operator / kube-prometheus-stack ·
Prometheus (agent mode) · node-exporter · kube-state-metrics · Grafana · Loki · Tempo · OpenTelemetry Collector and
SDK · Node.js · promtool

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

### Choosing where Grafana runs

| `grafana_mode` | Grafana | Sign-in | How Grafana reaches Loki / Tempo |
|---|---|---|---|
| `managed` (default) | **Amazon Managed Grafana** workspace | AWS IAM Identity Center (SSO) | Workspace VPC connection → **internal** NLBs |
| `self-managed` | Grafana OSS **in the cluster** (kube-prometheus-stack) | Grafana `admin` user | ClusterIP Services (nothing exposed) |

Both modes use the same dashboards, data sources, alert rules and data pipeline.

## Design decisions

- **Agent pattern instead of a full in-cluster Prometheus.** Only collectors run in the cluster. AMP stores the
  metrics and evaluates the rules, so losing a node doesn't lose metric history or alerting.
- **Pod Identity rather than IRSA or access keys.** It needs no OIDC provider, and each service account maps to
  exactly one role.
- **S3 for Loki and Tempo.** Logs and traces survive pod restarts, node replacement and stopping the node group.
  Lifecycle rules cap the cost.
- **OpenTelemetry as the single pipeline** for logs and traces, so applications stay vendor-neutral.
- **Both Grafana options, switchable.** Amazon Managed Grafana is the AWS-native enterprise option. Self-managed
  Grafana avoids the Identity Center requirement and per-user cost, which suits labs and small teams.
- **Everything as code.** Dashboards, data sources, alert rules and their unit tests are versioned files, not
  manual clicks in the console.

## What is in this repository

Only the observability and telemetry I added: `terraform/`, `monitoring/` and `docs/`. The EKS cluster project
itself (VPC, IAM, cluster, node group, the `k8s/` nginx manifests) belongs to the course and is **not** included.
Get it from the [starter repository](https://github.com/lm-academy/eks-foundations-starter), then copy `terraform/`
and `monitoring/` from this repository into it, next to its `infra/` folder:

```
eks-foundations-starter/      (from the course, unchanged except infra/variables.tf: t3.medium nodes)
  infra/  k8s/  ...
  terraform/                  <- from this repository
  monitoring/                 <- from this repository
```

**File by file** (where each file goes and what it does) and the exact steps: [HOW-TO-ADD-TO-EKS-FOUNDATIONS.md](HOW-TO-ADD-TO-EKS-FOUNDATIONS.md).

`terraform/` finds the cluster by name and keeps its own state, so nothing in the course files has to change.
The nginx exporter is added to the course's running nginx Deployment with a patch
(`monitoring/nginx/enable-nginx-metrics.sh`), not by editing its manifest.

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

# 3. sample workload: the course's nginx (k8s/ in eks-foundations-starter), then add its Prometheus exporter
kubectl apply -f ../k8s/                          # course files, unchanged
bash ../monitoring/nginx/enable-nginx-metrics.sh  # this repo: exporter sidecar + metrics Service

# 4. where is everything
bash ../monitoring/urls.sh
```

Then open Grafana and go to **Dashboards > EKS Foundations**.

**Requirements:** Terraform 1.10–1.15, AWS CLI v2, kubectl, and an EKS cluster with access entries, nodes in
private subnets with outbound internet (NAT), and `t3.medium` nodes or larger (`t3.small` allows only 11 pods per
node). Managed mode also needs **IAM Identity Center** enabled. Details in
[Prerequisites](docs/01-prerequisites.md).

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
  nginx/                                     exporter patch for the course's nginx + its metrics Service
docs/                          the manuals and screenshots
```

## What I learned along the way

These are lessons from running the stack through repeated stop/start cycles:

- **Node sizing matters.** On 2 GB nodes, the monitoring stack pushed nodes into memory pressure. Health checks
  then timed out, and the restarts cascaded through CoreDNS and the agent. 4 GB nodes and pods spread across
  nodes fixed it.
- **Pod Identity credentials are injected when the pod is created.** The association must exist before the agent
  pod starts, and a stuck pod should be deleted normally, not force-deleted.
- **In-pod storage loses data on restart.** That is why this version stores Loki and Tempo data in S3.
- **"No data" usually starts upstream.** Check, in order: nodes Ready → agent running → `query.sh` → data source
  test. The checklist is in [Troubleshooting](docs/08-troubleshooting.md).

## Status

I developed and tested the dashboards, charts and alert rules in a local AWS emulator lab, which is where the
screenshots come from. The Terraform targets real AWS. It passes `terraform validate`, and the Helm charts render
to valid Kubernetes manifests. Run the "Verify" steps in each manual on your first deployment.

## Cost

This creates billable resources: AMP (samples ingested and stored), Amazon Managed Grafana (per active user),
two internal NLBs (managed mode), S3, and the extra pods on your nodes. See
[Operations, cost and teardown](docs/07-operations-cost-teardown.md), and run `terraform destroy` when you are done.

## Credits

The EKS cluster and the learning path come from Lauro Müller's
[EKS Foundations with Terraform](https://www.lauromueller.com/courses/eks-terraform) course
([starter repo](https://github.com/lm-academy/eks-foundations-starter)). The observability concepts come from the
courses *Kubernetes Monitoring with Prometheus*, *Prometheus and Grafana: Visualizing Application Performance* and
*DevOps Foundations: Monitoring and Observability*. This repository is my personal extension and is not
affiliated with those courses.
