# 5. Logs and traces: Loki, Tempo and the OpenTelemetry Collector

Installed by `terraform/logs_traces.tf` (chart `monitoring/lab-logs-traces`) when `enable_logs_traces = true` (the
default).

```
pods' stdout/stderr ─► OpenTelemetry Collector (DaemonSet, filelog receiver) ─► Loki  ─► S3 (<cluster>-loki-*)
best-bags (OTel SDK) ─► OpenTelemetry Collector (OTLP 4317/4318) ─────────────► Tempo ─► S3 (<cluster>-tempo-*)
best-bags /metrics   ─► Prometheus agent ─► AMP
```

## Components

| Component | What it does |
|---|---|
| **OpenTelemetry Collector** (contrib, DaemonSet) | **logs**: reads `/var/log/pods/*/*/*.log` on each node, parses the containerd format, adds `k8s.namespace.name`, `k8s.pod.name`, `k8s.container.name` and `k8s.cluster.name`, and sends them to Loki's native OTLP endpoint. **traces**: OTLP receiver (Service `otel-collector`), forwarded to Tempo |
| **Loki 3.5** (single binary) | Log storage and LogQL. TSDB index, schema v13, compactor retention (`loki_retention_days`) |
| **Tempo 2.7** (single binary) | Trace storage and TraceQL. Block retention `tempo_retention_hours` |
| **best-bags** (Node.js demo shop) | Prometheus metrics (`http_request_duration_seconds`, `product_views`, ...), OpenTelemetry traces with custom spans, and JSON logs that carry `trace_id`. A `shopper` sidecar generates steady traffic |

## Storage: S3 (default) or local

`logs_traces_storage = "s3"` is the production pattern:

- Two buckets, `<cluster>-loki-*` and `<cluster>-tempo-*`. Both are private (public access blocked,
  BucketOwnerEnforced), encrypted with SSE-S3, TLS-only through a bucket policy, and have a lifecycle rule that
  expires objects a few days after retention.
- Credentials come from **Pod Identity**. Service accounts `monitoring/loki` and `monitoring/tempo` each get a role
  that can access only its own bucket.
- Data **survives** pod restarts, node replacement and stopping/starting the node group.

`logs_traces_storage = "local"` uses an `emptyDir` instead. It's cheaper for a quick test, but data is lost
whenever the pod moves.

> Scaling up: these are single-replica (monolithic) deployments, which suit a lab or a small cluster. For
> production volume, move to the official `grafana/loki` chart in *simple scalable* or *distributed* mode and
> `grafana/tempo-distributed`. Keep the same S3 buckets and Pod Identity roles.

## Verify

```bash
kubectl -n monitoring get pods -l app.kubernetes.io/part-of=eks-foundations   # loki, tempo, otel-collector Running
kubectl get pods -l app=best-bags                                             # 2/2 Running
kubectl logs deploy/best-bags -c best-bags --tail=3                           # JSON lines with trace_id
kubectl -n monitoring logs deploy/loki  | grep -i -E "error|s3" | tail        # no AccessDenied
kubectl -n monitoring logs deploy/tempo | grep -i -E "error|s3" | tail
aws s3 ls s3://$(terraform output -raw loki_bucket) --recursive | head        # index/ and chunk objects
```

Objects show up in the buckets a few minutes after start. Loki and Tempo flush in batches.

## Explore in Grafana

1. **Dashboards > EKS Foundations > best-bags: metrics, logs and traces**: request rate, errors, p95 latency, log
   volume by level, recent and failed traces.
2. **Explore > Loki**:
   `{k8s_namespace_name="default", k8s_container_name="best-bags"} | json | level="error"`.
   Expand a line and click **View trace**. The trace opens in Tempo.
3. **Explore > Tempo > TraceQL**: `{resource.service.name="best-bags" && status=error}`. Open a span and click
   **Logs for this span** to jump back to the matching Loki lines.

## Instrument your own app

Point any OpenTelemetry SDK at the collector:

```yaml
env:
  - { name: OTEL_EXPORTER_OTLP_ENDPOINT, value: "http://otel-collector.monitoring.svc:4318" }
  - { name: OTEL_EXPORTER_OTLP_PROTOCOL, value: http/protobuf }
  - { name: OTEL_SERVICE_NAME, value: my-service }
```

Logs written to stdout are collected automatically. Include `trace_id` in JSON logs to get the log ↔ trace links.
