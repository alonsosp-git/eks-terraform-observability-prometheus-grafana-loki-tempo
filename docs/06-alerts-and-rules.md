# 6. Alerts and recording rules

The rules live in `monitoring/rules/lab-alerts.rules.yaml` and are uploaded to AMP as the rule groups namespace
`eks-foundations`. AMP evaluates them, not the cluster.

| Group | Rule | Fires when |
|---|---|---|
| nodes | `NodeHighCPU` | node CPU busy > 80% for 5 min |
| nodes | `NodeLowMemory` | available memory < 10% for 5 min |
| workloads | `PodRestartingTooOften` | > 3 restarts in 15 min |
| workloads | `DeploymentReplicasMismatch` | available replicas ≠ desired for 10 min |
| nginx | `nginx:http_requests:rate1m` | *recording rule*: nginx requests/s |
| nginx | `NginxDown` | the exporter reports `nginx_up == 0` for 1 min |
| nginx | `NginxHighRequestRate` | > 5 requests/s for 1 min (easy to trigger on purpose) |

## Test the rules

```bash
bash monitoring/test-rules.sh       # promtool check + unit tests (monitoring/tests), run inside the agent pod
```

## Trigger an alert

```bash
bash monitoring/load.sh             # about 20 requests/s to nginx from inside the cluster; Ctrl+C stops it
bash monitoring/query.sh 'ALERTS'   # after about 2 minutes: NginxHighRequestRate, alertstate="firing"
```

In Grafana, the alert appears under **Alerting > Alert rules** (data source-managed). With managed Grafana, AMP's
Alertmanager is also visible under **Alerting > Alertmanager**.

## Send notifications (SNS)

`monitoring/alertmanager.yaml` routes everything to an empty `default` receiver. To get e-mail, Slack (through
AWS Chatbot) or a pager:

1. Create an SNS topic and allow AMP to publish to it: add a topic policy statement for the service principal
   `aps.amazonaws.com` with action `sns:Publish`, and condition `aws:SourceAccount` = your account.
2. Add the receiver:

```yaml
  receivers:
    - name: default
      sns_configs:
        - topic_arn: arn:aws:sns:us-east-1:123456789012:eks-alerts
          sigv4:
            region: us-east-1
          attributes:
            severity: '{{ .CommonLabels.severity }}'
```

3. Run `terraform apply`.
