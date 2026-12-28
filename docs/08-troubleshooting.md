# 8. Troubleshooting

## Dashboards say "No data"

Go through the pipeline from the source to Grafana:

```bash
kubectl get nodes                                         # 1. nodes Ready?
kubectl -n monitoring get pods                            # 2. agent, loki, tempo, otel-collector Running?
kubectl get pods -l app=best-bags                         #    demo app 2/2?
kubectl -n monitoring logs prometheus-agent-agent-0 -c prometheus --tail=20   # 3. remote_write errors?
bash monitoring/query.sh 'count by (job) (up)'            # 4. metrics in AMP?
```

| Symptom | Cause / fix |
|---|---|
| Step 4 empty, agent logs `403` / `no valid credentials` | Pod Identity: is the add-on installed (`kubectl -n kube-system get ds eks-pod-identity-agent`) and does the association exist? The association must exist **before** the pod starts: `kubectl -n monitoring delete pod prometheus-agent-agent-0` |
| Step 4 has data, Grafana "No data" | Check the time range (last 30 min). Data source **Save & test**. Managed: the workspace role needs `aps:QueryMetrics`. Self-managed: Grafana logs (`kubectl -n monitoring logs deploy/grafana -c grafana`) |
| Only the best-bags panels are empty | `kubectl get pods -l app=best-bags`. The init container runs `npm install`, which needs outbound internet (NAT) |
| Loki / Tempo "No data", managed mode | **Save & test** times out: the workspace has no VPC connection (`enable_logs_traces` was false when it was created; apply again), the NLBs are not provisioned yet (`kubectl -n monitoring get svc loki-gateway`), or the node security group blocks the NodePort from the VPC CIDR |
| Loki / Tempo pods `CrashLoopBackOff` with `AccessDenied` | Pod Identity association for `monitoring/loki` / `monitoring/tempo`; restart the pod after creating it |
| Panels empty right after a restart | Wait 2–3 minutes; `rate()` needs several samples |

## Common apply errors

| Error | Fix |
|---|---|
| `IAM Identity Center ... is not enabled` (precondition) | Enable Identity Center (manual 1) or use `grafana_mode = "self-managed"` |
| `Kubernetes cluster unreachable` / `Unauthorized` | `aws sts get-caller-identity` must be an identity with an access entry (cluster creator or `AmazonEKSClusterAdminPolicy`) |
| Pods `Pending`, `Too many pods` | Instance type too small. Use `t3.medium` (manual 1) |
| `eks-pod-identity-agent` already exists | `create_pod_identity_agent = false` |
| Grafana provider `401` after 30 days | The service-account token expired. `terraform apply` creates a new one |
| `data.aws_lb.gateway` not found | The NLBs were not created. `kubectl -n monitoring describe svc loki-gateway` shows events (subnet tags `kubernetes.io/role/internal-elb`) |
