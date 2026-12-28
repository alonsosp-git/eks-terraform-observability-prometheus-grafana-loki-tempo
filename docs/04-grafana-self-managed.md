# 4. Grafana: self-managed in the cluster (`grafana_mode = "self-managed"`)

Grafana OSS runs as a pod in the `monitoring` namespace and is installed by kube-prometheus-stack. Choose this
mode when you don't have IAM Identity Center, want no per-user cost, or want full control of Grafana (plugins,
`grafana.ini`, version).

## What changes compared to managed mode

| | self-managed |
|---|---|
| Grafana | Chart `kube-prometheus-stack` with `grafana.enabled = true` (`monitoring/grafana-self-managed.values.yaml.tftpl`) |
| AMP access | IAM role `<cluster>-grafana-query` (query only) through **Pod Identity**, service account `monitoring/grafana` |
| Loki / Tempo | `http://loki.monitoring.svc:3100`, `http://tempo.monitoring.svc:3200`: ClusterIP only, no load balancers |
| Data sources | Provisioned from the values file (uids `amp`, `loki`, `tempo`) and read-only in the UI |
| Dashboards | ConfigMaps labelled `grafana_dashboard=1`, loaded by the Grafana sidecar into the folder **EKS Foundations** |
| Sign-in | User `admin`. The chart generates a random password once and keeps it in the Secret `grafana` |

## Deploy

```hcl
# terraform.tfvars
grafana_mode = "self-managed"
```

```bash
terraform apply
```

## Open Grafana

```bash
kubectl -n monitoring port-forward svc/grafana 3000:80
# in another terminal: the admin password
eval "$(terraform output -raw grafana_admin_password_command)"
```

Browse to **http://localhost:3000** and sign in as `admin`. In a Codespace or devcontainer, the forwarded port opens
from the Ports tab.

> Grafana deliberately has no public load balancer. To share it with a team, put it behind an internal ALB/Ingress
> with SSO (OIDC), or use managed mode.

## Verify

```bash
kubectl -n monitoring get pods -l app.kubernetes.io/name=grafana     # 3/3 Running (grafana + 2 sidecars)
kubectl -n monitoring logs deploy/grafana -c grafana | grep -i -E "plugin|sigv4|error" | tail
```

In Grafana: **Connections > Data sources > Amazon Managed Prometheus > Save & test** should show *Successfully
queried*. Then open **Dashboards > EKS Foundations**.
