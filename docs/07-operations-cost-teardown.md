# 7. Operations, cost and teardown

## Stopping and starting the cluster

| What you stop | What happens |
|---|---|
| Node group scaled to 0 | Collection stops. AMP keeps every metric, S3 keeps logs and traces (`s3` storage). Dashboards show a gap, then continue after scale-up |
| Whole cluster destroyed (`infra/`) | Destroy **this project first** (see below), because it depends on the cluster |

After nodes come back, allow 2–3 minutes. Pods restart, the agent resumes `remote_write`, and `rate()` panels need
a few samples before they show values. With `local` storage, Loki and Tempo start empty.

## Switching Grafana modes

```bash
terraform apply -var grafana_mode=self-managed   # or managed
```

Terraform removes one Grafana and creates the other. Dashboards and data sources are code, so nothing is lost.
Changing modes also adds or removes the internal NLBs.

## Turning parts off

```bash
terraform apply -var enable_logs_traces=false    # removes Loki, Tempo, the collector, best-bags (and the buckets)
```

## Cost (us-east-1, rough figures at the time of writing; check the pricing pages)

| Item | Driver |
|---|---|
| Amazon Managed Service for Prometheus | Samples ingested, plus storage and query samples. This stack produces a few thousand active series per small cluster |
| Amazon Managed Grafana (managed mode) | Per active user per month (editor/admin cost more than viewer) |
| 2 internal NLBs (managed mode) | Hourly per NLB, plus LCU |
| S3 (Loki, Tempo) | Storage plus requests. Small for a lab |
| Nodes | The stack requests about 0.6 vCPU and 1.5 GiB in total |

Pricing: [AMP](https://aws.amazon.com/prometheus/pricing/), [Amazon Managed Grafana](https://aws.amazon.com/grafana/pricing/),
[Elastic Load Balancing](https://aws.amazon.com/elasticloadbalancing/pricing/), [S3](https://aws.amazon.com/s3/pricing/).

To save money in a lab, use `grafana_mode = "self-managed"` (no Grafana licence, no NLBs) and destroy everything when
you're done.

## Teardown (order matters)

```bash
# 1. sample workload (its public load balancer is not managed by Terraform)
bash monitoring/nginx/disable-nginx-metrics.sh
kubectl delete -f ../eks-foundations-starter/k8s/     # or: cd eks-foundations-starter && kubectl delete -f k8s/

# 2. this project: Helm releases, the internal NLBs (removed with their Services), AMP, Grafana, buckets, roles
cd terraform && terraform destroy

# 3. then the cluster itself (course project)
cd ../../eks-foundations-starter/infra && terraform destroy
```

If you destroy the cluster first, the Helm releases can't be uninstalled. Run
`terraform state rm 'helm_release.lab_logs_traces[0]' helm_release.lab_monitoring helm_release.kube_prometheus_stack`
and then `terraform destroy`. Check **EC2 > Load Balancers** for leftover `k8s-…` NLBs.
