#!/usr/bin/env bash
# Checks and unit-tests the lab's alerting rules (monitoring/rules) with promtool - the one inside the Prometheus agent
# pod (same Prometheus image), so nothing has to be installed. The same file is the workspace's rule groups namespace.
#   bash monitoring/test-rules.sh
set -euo pipefail
cd "$(dirname "$0")"
POD=$(kubectl -n monitoring get pod -l app.kubernetes.io/name=prometheus-agent -o jsonpath='{.items[0].metadata.name}')
echo "promtool in $POD"
kubectl -n monitoring exec -i "$POD" -c prometheus -- sh -c 'mkdir -p /tmp/rt && cat > /tmp/rt/lab-alerts.rules.yaml' < rules/lab-alerts.rules.yaml
kubectl -n monitoring exec -i "$POD" -c prometheus -- sh -c 'cat > /tmp/rt/lab-alerts.test.yaml' < tests/lab-alerts.test.yaml
kubectl -n monitoring exec "$POD" -c prometheus -- promtool check rules /tmp/rt/lab-alerts.rules.yaml
kubectl -n monitoring exec "$POD" -c prometheus -- sh -c 'cd /tmp/rt && promtool test rules lab-alerts.test.yaml'
