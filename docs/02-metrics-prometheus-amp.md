# 2. Metrics: Prometheus agent → Amazon Managed Service for Prometheus

## What gets created

| Resource | File | Notes |
|---|---|---|
| AMP workspace `<cluster>` | `amp.tf` | Stores metrics for 150 days |
| Rule groups namespace `eks-foundations` | `amp.tf` | From `monitoring/rules/lab-alerts.rules.yaml` |
| Alertmanager definition | `amp.tf` | From `monitoring/alertmanager.yaml` |
| `eks-pod-identity-agent` add-on | `pod_identity.tf` | Turn off with `create_pod_identity_agent = false` if the cluster already has it |
| IAM role `<cluster>-amp-ingest` | `pod_identity.tf` | `aps:RemoteWrite` on this workspace only; trusted only by pods of this cluster |
| Pod Identity association | `pod_identity.tf` | `monitoring/prometheus-agent` → that role |
| Helm `kube-prometheus-stack` | `agent.tf` | Prometheus Operator, node-exporter, kube-state-metrics, ServiceMonitors. No Prometheus server or Alertmanager (agent pattern) |
| Helm `lab-monitoring` | `agent.tf` | The `PrometheusAgent` (scrape + `remote_write` with SigV4) and the nginx ServiceMonitor |

This is the **agent pattern** that most enterprises use. Only lightweight collectors run in the cluster. AWS
manages storage, querying, rule evaluation and alert routing, so a node failure doesn't lose metric history.

## Deploy

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # edit
terraform init -backend-config="bucket=YOUR_STATE_BUCKET"
terraform apply
```

Then deploy the sample app: the course's nginx (its `k8s/` folder, unchanged), then add the Prometheus exporter
sidecar and the metrics Service the ServiceMonitor selects. The script patches the running Deployment, so the
course files stay as they are:

```bash
kubectl apply -f ../k8s/                              # course: nginx Deployment + LoadBalancer Service
bash ../monitoring/nginx/enable-nginx-metrics.sh      # this repo: ConfigMap, metrics Service, exporter patch
kubectl get pods -l app=nginx                         # 2/2 Running (nginx + exporter)
```

To remove the exporter again: `bash ../monitoring/nginx/disable-nginx-metrics.sh`. Re-applying the course's
`k8s/nginx-deployment.yaml` also removes it; run the enable script again afterwards.

## Verify

```bash
kubectl -n monitoring get prometheusagent,pods
# prometheus-agent-agent-0 2/2 Running, kps-operator, kube-state-metrics, node-exporter (one per node)

kubectl -n monitoring logs prometheus-agent-agent-0 -c prometheus | grep -iE "remote|error" | tail
# no 403 / "no credentials" errors

bash ../monitoring/query.sh 'count by (job) (up)'
# apiserver, kubelet, coredns, node-exporter, kube-state-metrics, nginx-metrics, best-bags ...
bash ../monitoring/query.sh 'sum(rate(nginx_http_requests_total[1m]))'
```

`query.sh` signs the request with your own AWS credentials (`curl --aws-sigv4`), so nothing else needs to be
installed.

## How the SigV4 signing works

The Pod Identity agent (a DaemonSet) hands the agent pod short-lived credentials for `<cluster>-amp-ingest`.
Prometheus's `remote_write.sigv4` block signs every batch with them. To check:

```bash
aws eks list-pod-identity-associations --cluster-name eks-foundations --namespace monitoring
```
